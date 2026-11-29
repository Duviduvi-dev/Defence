extends Node2D
## Testscene for slagmarkens grunnmur: kart med høyde, kamera, enhetsmotoren og de to veikartene.
## Noen tusen plassholder-fiender (vandrere + noen få murbrytere) marsjerer fra østenden, gjennom dalen,
## over brua, opp rampen og til borgen. Når de når borgen, kommer de inn igjen i østenden.
##
## Taster: venstreklikk/dra = bygg mur, høyreklikk/dra = riv mur, G = mur over rampen av/på, R = riv alle murer,
## F = vis veikart (av / vandrere / murbrytere), Space = pause, 1/2/3 = fart, Pg Up/Pg Down = flere/færre enheter,
## Esc = tilbake til menyen.

const MAP_PATH := "res://data/maps/valley_test.json"
const BREAKER_SHARE := 0.04
const SPAWN_RATE := 160.0           # nye fiender per sekund til vi har nok
const FIELD_NAMES := ["off", "walkers", "breakers"]
const FIELD_BUDGET := 600           # så mange ruter per bilde i den lokale veikart-oppdateringen

var t: Terrain
var no_wall: FlowField
var walkers: FlowField
var breakers: FlowField
var eng: UnitEngine
var view: TerrainView
var cam: BattleCamera

var target_units := 3000
var speed := 1
var paused := false
var show_field := 0
var rebuild_ms := 0.0
var update_ms_peak := 0.0           # lengste lokale veikart-oppdatering i ett bilde (mur som forsvant)

var _unit_mm: MultiMesh
var _overlay: Node2D
var _hud: Label
var _hud_timer := 0.0
var _spawn_acc := 0.0
var _paint := 0                     # 1 = bygger, -1 = river, 0 = ingenting
var _last_paint := -1
var _logic_ms := 0.0
var _logic_peak := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 12345
	t = Terrain.load_map(MAP_PATH)
	no_wall = FlowField.new(t, FlowField.Mode.NO_WALL)
	walkers = FlowField.new(t, FlowField.Mode.WALKER)
	breakers = FlowField.new(t, FlowField.Mode.BREAKER)
	no_wall.build()
	eng = UnitEngine.new(t, walkers, breakers)
	_rebuild_fields()

	view = TerrainView.new()
	add_child(view)
	view.setup(t)

	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_unit_mm = MultiMesh.new()
	_unit_mm.transform_format = MultiMesh.TRANSFORM_2D
	_unit_mm.use_colors = true
	_unit_mm.mesh = quad
	_unit_mm.instance_count = UnitEngine.MAX_UNITS
	_unit_mm.buffer = eng.ubuf
	# Enhetene kan være hvor som helst på kartet; ellers skjuler Godot alle når startstedet er utenfor bildet
	_unit_mm.custom_aabb = AABB(Vector3(-100, -100, -1), Vector3(t.world_size.x + 200, t.world_size.y + 200, 2))
	_unit_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.multimesh = _unit_mm
	add_child(mmi)

	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	cam = BattleCamera.new()
	add_child(cam)
	cam.setup(t.world_size)
	cam.make_current()
	cam.look_at_point(t.keep_center + Vector2(900, 0), 0.6)

	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(10, 8)
	_hud.add_theme_font_size_override("font_size", 15)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(_hud)

	print("FIELD TEST: map %dx%d tiles, field rebuild %.1f ms (walkers %.1f, breakers %.1f), no-wall map %.1f ms" % [
		t.gw, t.gh, rebuild_ms, walkers.build_ms, breakers.build_ms, no_wall.build_ms])
	if Session.shot_dir != "":
		cam.input_enabled = false
		_shot_run()
	elif Session.autotest:
		cam.input_enabled = false
		_bench_run()


func _rebuild_fields() -> void:
	var t0 := Time.get_ticks_usec()
	walkers.build(no_wall.dist)
	breakers.build()
	t.walls_changed = false
	t.opened.clear()
	eng.evict_from_walls()
	rebuild_ms = (Time.get_ticks_usec() - t0) / 1000.0


# Ett steg i simuleringen: nye fiender inn i østenden, flytt alle, bygg veikart på nytt hvis en mur knuste.
func _sim_step(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_spawn_acc += dt * SPAWN_RATE
	while _spawn_acc >= 1.0 and eng.count < target_units:
		_spawn_acc -= 1.0
		_spawn_one()
	if eng.count >= target_units:
		_spawn_acc = 0.0
	eng.step(dt)
	if Session.shot_dir != "" or Session.autotest:
		_update_fields()   # testmodus: simuleringen kjører uten bilder, så oppdater per steg
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_logic_ms = lerpf(_logic_ms, ms, 0.05)
	_logic_peak = maxf(_logic_peak * 0.999, ms)


# Bygget mur: alt bygges på nytt (når musa slippes). Mur som forsvant: bare lokalt, litt per bilde, så det ikke hakker.
func _update_fields() -> void:
	if t.walls_changed:
		if _paint == 0:
			_rebuild_fields()
		return
	if t.opened.size() > 0:
		for c in t.opened:
			walkers.wall_removed(c)
			breakers.wall_removed(c)
		t.opened.clear()
	var ms := 0.0
	if walkers.busy():
		walkers.update_step(FIELD_BUDGET)
		ms += walkers.update_ms
	if breakers.busy():
		breakers.update_step(FIELD_BUDGET)
		ms += breakers.update_ms
	if ms > 0.0:
		update_ms_peak = maxf(update_ms_peak, ms)
	if walkers.needs_full:
		_rebuild_fields()


func _spawn_one() -> void:
	var r: Rect2i = t.spawns[_rng.randi() % t.spawns.size()]
	var p := Vector2(
		_rng.randf_range(r.position.x + 0.2, r.end.x - 0.2),
		_rng.randf_range(r.position.y + 0.2, r.end.y - 0.2)) * Terrain.TILE
	var k := UnitEngine.K_BREAKER if _rng.randf() < BREAKER_SHARE else UnitEngine.K_WALKER
	eng.spawn(k, p)


func _process(delta: float) -> void:
	if not paused and Session.shot_dir == "" and not Session.autotest:
		var dt := minf(delta, 0.05)
		for s in speed:
			_sim_step(dt)
	# Én gang per bilde (også på 3x og på pause), så den lokale oppdateringen aldri tar mer enn sitt budsjett
	if Session.shot_dir == "" and not Session.autotest:
		var u0 := Time.get_ticks_usec()
		_update_fields()
		_logic_peak = maxf(_logic_peak, (Time.get_ticks_usec() - u0) / 1000.0)
	_unit_mm.visible_instance_count = eng.n_hi
	_unit_mm.buffer = eng.ubuf
	_overlay.queue_redraw()
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.25
		_update_hud()


func _update_hud() -> void:
	var lines: Array[String] = []
	lines.append("FIELD TEST    FPS %d    Logic %.1f ms (peak %.1f)    Speed %dx%s" % [
		Engine.get_frames_per_second(), _logic_ms, _logic_peak, speed, "   PAUSED" if paused else ""])
	lines.append("Units %d / %d  (walkers %d, breakers %d)    Reached the keep %d    Walls broken %d" % [
		eng.count, target_units, eng.count_kind[0], eng.count_kind[1], eng.reached, t.walls_broken])
	var closed := " (keep closed off: walkers crowd at the wall)" if walkers.crowd_best.size() > 0 else ""
	lines.append("Route maps: full rebuild %.0f ms (when a wall is built), wall gone update max %.1f ms per frame    Showing: %s%s" % [
		rebuild_ms, update_ms_peak, FIELD_NAMES[show_field], closed])
	lines.append("Left drag: build wall   Right drag: remove   G: wall across the ramp   R: remove all walls")
	lines.append("F: show route map   Space: pause   1/2/3: speed   PgUp/PgDn: units   WASD/edge/middle drag: pan   Wheel: zoom   Esc: menu")
	_hud.text = "\n".join(lines)


# --- Input -----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_paint = 1 if mb.button_index == MOUSE_BUTTON_LEFT else -1
				_last_paint = -1
				_paint_at(get_global_mouse_position())
			else:
				_paint = 0
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _paint != 0:
		_paint_at(get_global_mouse_position())
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_1:
			speed = 1
		KEY_2:
			speed = 2
		KEY_3:
			speed = 3
		KEY_F:
			show_field = (show_field + 1) % 3
		KEY_G:
			_toggle_test_wall()
		KEY_R:
			for c in t.cells:
				if t.wall[c] > 0.0:
					t.set_wall(c, false)
		KEY_PAGEUP:
			target_units = mini(target_units + 500, UnitEngine.MAX_UNITS)
		KEY_PAGEDOWN:
			target_units = maxi(target_units - 500, 500)
			while eng.count > target_units:
				for i in range(eng.n_hi - 1, -1, -1):
					if eng.alive[i] == 1:
						eng.remove(i)
						break
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://main.tscn")


# Bygg/riv langs musa. Dras det fort, fylles rutene mellom forrige og denne inn.
func _paint_at(wp: Vector2) -> void:
	var c := t.cell_at(wp)
	if _last_paint >= 0 and _last_paint != c:
		var a := t.cell_center(_last_paint)
		var b := t.cell_center(c)
		var steps := int(a.distance_to(b) / (Terrain.TILE * 0.5)) + 1
		for s in steps:
			t.set_wall(t.cell_at(a.lerp(b, float(s) / steps)), _paint > 0)
	t.set_wall(c, _paint > 0)
	_last_paint = c


func _toggle_test_wall() -> void:
	var r := t.test_wall
	var all_on := true
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if t.wall[y * t.gw + x] <= 0.0:
				all_on = false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			t.set_wall(y * t.gw + x, not all_on)


# --- Tegning av veikart (debug) -----------------------------------------------------

func _draw_overlay() -> void:
	# Ruten under musa
	var mc := t.cell_at(get_global_mouse_position())
	_overlay.draw_rect(Rect2(t.cell_center(mc) - Vector2(12, 12), Vector2(24, 24)), Color(1, 1, 1, 0.35), false, 1.5)
	if show_field == 0:
		return
	var f := walkers if show_field == 1 else breakers
	var col := Color(0.45, 0.8, 1.0, 0.8) if show_field == 1 else Color(1.0, 0.62, 0.3, 0.8)
	# Bare rutene som synes, og glisnere når vi har zoomet langt ut
	var vs := get_viewport_rect().size / cam.zoom.x
	var view_r := Rect2(cam.position - vs * 0.5, vs)
	var step := maxi(1, int(ceil(1.0 / (cam.zoom.x * 1.6))))
	var x0 := maxi(int(view_r.position.x / Terrain.TILE), 0)
	var y0 := maxi(int(view_r.position.y / Terrain.TILE), 0)
	var x1 := mini(int(view_r.end.x / Terrain.TILE) + 1, t.gw)
	var y1 := mini(int(view_r.end.y / Terrain.TILE) + 1, t.gh)
	x0 -= x0 % step
	y0 -= y0 % step
	var alen := 9.0 * step
	for y in range(y0, y1, step):
		for x in range(x0, x1, step):
			var c := y * t.gw + x
			var d := f.dir[c]
			if d == Vector2.ZERO:
				continue
			var p := t.cell_center(c)
			var e := p + d * alen
			_overlay.draw_line(p - d * alen * 0.4, e, col, 1.5 * step)
			_overlay.draw_circle(e, 1.8 * step, col)
	# Der vandrerne samles når borgen er stengt inne
	for m in f.crowd_walls.size():
		var w := f.crowd_walls[m]
		_overlay.draw_rect(Rect2(t.cell_center(w) - Vector2(10, 10), Vector2(20, 20)), Color(1, 0.25, 0.2, 0.6), false, 2.0)
	for u in f.crowd_best:
		_overlay.draw_arc(t.cell_center(u), 22.0, 0.0, TAU, 24, Color(1, 0.2, 0.2, 0.95), 3.0)


# --- Testverktøy -------------------------------------------------------------------

# Kjører simuleringen fort (uten å vente på skjermen) i et antall spillsekunder.
func _fast_forward(seconds: float) -> void:
	var steps := int(seconds / 0.05)
	for s in steps:
		_sim_step(0.05)


# --autotest: kjør 3 minutter spilltid uten vindu og skriv ut tall. Bygger muren over rampen etter 100 s.
func _bench_run() -> void:
	var t0 := Time.get_ticks_msec()
	var total := 0.0
	var peak := 0.0
	var peak_late := 0.0
	var steps := 0
	for s in 3600:
		if s == 2000:
			_toggle_test_wall()
		var a := Time.get_ticks_usec()
		_sim_step(0.05)
		var ms := (Time.get_ticks_usec() - a) / 1000.0
		if s >= 400:
			total += ms
			peak = maxf(peak, ms)
			steps += 1
		if s >= 2100:
			peak_late = maxf(peak_late, ms)
		if s % 400 == 399:
			print("FIELD %3d s: %d units (%d breakers), reached keep %d, walls broken %d, crowd points %d, logic avg %.2f ms" % [
				(s + 1) / 20, eng.count, eng.count_kind[1], eng.reached, t.walls_broken, walkers.crowd_best.size(),
				total / maxi(steps, 1)])
	print("FIELD DONE: logic avg %.2f ms peak %.1f ms per step (wall built at 100 s = full rebuild), peak after 105 s %.1f ms, wall-gone update max %.1f ms, full rebuild %.1f ms, real time %d ms" % [
		total / maxi(steps, 1), peak, peak_late, update_ms_peak, rebuild_ms, Time.get_ticks_msec() - t0])
	get_tree().quit(0)


# --shot=<mappe>: skjermbilder av testkartet langt unna og nært, før og etter muren over rampen.
func _shot_run() -> void:
	DirAccess.make_dir_recursive_absolute(Session.shot_dir)
	for m in 5:
		await get_tree().process_frame
	_fast_forward(75.0)
	cam.fit_all()
	await _shot("1_overview")
	cam.look_at_point(Vector2(122.5, 47) * Terrain.TILE, 1.2)
	await _shot("2_bridge_close")
	cam.look_at_point(Vector2(46, 48) * Terrain.TILE, 1.5)
	await _shot("3_ramp_close")
	cam.look_at_point(Vector2(77, 42) * Terrain.TILE, 1.5)
	await _shot("4_mound_ramps")
	_toggle_test_wall()
	_rebuild_fields()
	_fast_forward(14.0)
	show_field = 1
	cam.look_at_point(Vector2(48, 48) * Terrain.TILE, 0.9)
	await _shot("5_walled_walker_field")
	show_field = 2
	await _shot("6_walled_breaker_field")
	show_field = 0
	_fast_forward(35.0)
	cam.look_at_point(Vector2(46, 48) * Terrain.TILE, 1.1)
	await _shot("7_crowd_and_breakers")
	_fast_forward(60.0)
	cam.look_at_point(Vector2(40, 48) * Terrain.TILE, 0.7)
	await _shot("8_breach")
	print("SHOTS: units %d, walls broken %d, reached keep %d, logic avg %.2f ms, route rebuild %.1f ms" % [
		eng.count, t.walls_broken, eng.reached, _logic_ms, rebuild_ms])
	print("SHOTS saved to " + Session.shot_dir)
	get_tree().quit(0)


func _shot(file: String) -> void:
	_update_hud()
	for m in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(Session.shot_dir.path_join(file + ".png"))
