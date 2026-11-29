extends Node2D
## Testscene for slagmarken: kart med høyde, kamera, enhetsmotoren, de to veikartene og byggebitene.
## Noen tusen plassholder-fiender (vandrere + noen få murbrytere) marsjerer fra østenden, gjennom dalen,
## over brua, opp rampen og til borgen. Når de når borgen, kommer de inn igjen i østenden.
##
## Bygg: Z palisade, X steinmur, C trapp, V port, B bueskyttertårn (eller knappene nede).
## Venstre dra = bygg en rett linje (palisade/mur), venstreklikk = trapp/port/tårn, klikk på en port = åpne/lukk.
## Høyre dra = riv (feller også). G = steinmur over rampen av/på, R = riv alt. F = vis veikart (av / vandrere / murbrytere).
## Feller: T = felleverktøy / neste felle (Shift+T forrige), E = snu retning, Y = reparer alle (som ved daggry),
## eller knappene i raden over. Gratis å bygge og rive her.
## Space = pause, 1/2/3 = fart, Pg Up/Pg Down = flere/færre enheter, Esc = menyen.

const MAP_PATH := "res://data/maps/valley_test.json"
const BREAKER_SHARE := 0.04
const SPAWN_RATE := 160.0           # nye fiender per sekund til vi har nok
const FIELD_NAMES := ["off", "walkers", "breakers"]
const FIELD_BUDGET := 600           # ruter per bilde i den lokale veikart-oppdateringen (bit som forsvant)
const BUILD_MS := 3.0               # millisekunder per bilde per veikart til full ombygging (bit bygget)
const TOOLS := [Terrain.P_PALISADE, Terrain.P_STONE, Terrain.P_STAIRS, Terrain.P_GATE, Terrain.P_TOWER]
const TOOL_KEYS := [KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B]
const TOOL_KEY_NAMES := ["Z", "X", "C", "V", "B"]
const T_TRAP := -2
const DIR_NAMES := ["east", "south", "west", "north"]

var t: Terrain
var no_wall: FlowField
var walkers: FlowField
var breakers: FlowField
var eng: UnitEngine
var towers: Towers
var traps: Traps
var view: TerrainView
var trap_view: TrapView
var cam: BattleCamera
var trap_pick := 0
var trap_dir := 0
var _trap_buttons: Array[Button] = []

var target_units := 3000
var speed := 1
var paused := false
var show_field := 0
var tool := Terrain.P_STONE
var rebuild_ms := 0.0               # siste fulle ombygging (begge veikart), samlet tid
var rebuild_frames := 0             # ... fordelt over så mange bilder
var update_ms_peak := 0.0           # lengste lokale veikart-oppdatering i ett bilde
var field_frame_peak := 0.0         # lengste veikart-arbeid i ett bilde, alt regnet med

var _unit_mm: MultiMesh
var _arrow_mm: MultiMesh
var _overlay: Node2D
var _hud: Label
var _tool_buttons: Array[Button] = []
var _hud_timer := 0.0
var _spawn_acc := 0.0
var _drag := 0                      # 1 = drar en linje, -1 = river, 0 = ingenting
var _drag_start := -1
var _last_remove := -1
var _logic_ms := 0.0
var _logic_peak := 0.0
var _sync_fields := false           # testmodus: bygg veikart ferdig med en gang
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 12345
	_sync_fields = Session.shot_dir != ""
	t = Terrain.load_map(MAP_PATH)
	no_wall = FlowField.new(t, FlowField.Mode.NO_WALL)
	walkers = FlowField.new(t, FlowField.Mode.WALKER)
	breakers = FlowField.new(t, FlowField.Mode.BREAKER)
	no_wall.build()
	walkers.no_wall_dist = no_wall.dist
	walkers.build()
	breakers.build()
	rebuild_ms = walkers.build_ms + breakers.build_ms
	eng = UnitEngine.new(t, walkers, breakers)
	towers = Towers.new(t, eng)
	traps = Traps.new(t, eng)

	view = TerrainView.new()
	add_child(view)
	view.setup(t)
	trap_view = TrapView.new()
	add_child(trap_view)
	trap_view.setup(traps)

	var world_box := AABB(Vector3(-100, -100, -1), Vector3(t.world_size.x + 200, t.world_size.y + 200, 2))
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_unit_mm = MultiMesh.new()
	_unit_mm.transform_format = MultiMesh.TRANSFORM_2D
	_unit_mm.use_colors = true
	_unit_mm.mesh = quad
	_unit_mm.instance_count = UnitEngine.MAX_UNITS
	_unit_mm.buffer = eng.ubuf
	# Enhetene kan være hvor som helst på kartet; ellers skjuler Godot alle når startstedet er utenfor bildet
	_unit_mm.custom_aabb = world_box
	_unit_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.multimesh = _unit_mm
	add_child(mmi)
	_arrow_mm = MultiMesh.new()
	_arrow_mm.transform_format = MultiMesh.TRANSFORM_2D
	_arrow_mm.mesh = quad
	_arrow_mm.instance_count = Towers.PR_MAX
	_arrow_mm.buffer = towers.pbuf
	_arrow_mm.custom_aabb = world_box
	_arrow_mm.visible_instance_count = 0
	var ami := MultiMeshInstance2D.new()
	ami.multimesh = _arrow_mm
	ami.modulate = Color(1.0, 0.92, 0.6)
	add_child(ami)

	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	cam = BattleCamera.new()
	add_child(cam)
	cam.setup(t.world_size)
	cam.make_current()
	cam.look_at_point(t.keep_center + Vector2(700, 0), 0.7)

	_build_ui()
	print("FIELD TEST: map %dx%d tiles, full route rebuild %.1f ms (walkers %.1f, breakers %.1f), no-wall map %.1f ms" % [
		t.gw, t.gh, rebuild_ms, walkers.build_ms, breakers.build_ms, no_wall.build_ms])
	if Session.shot_dir != "":
		cam.input_enabled = false
		_shot_run()
	elif Session.autotest:
		cam.input_enabled = false
		_bench_run()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(10, 8)
	_hud.add_theme_font_size_override("font_size", 15)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(_hud)
	var bar := HBoxContainer.new()
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 10
	bar.offset_top = -46
	bar.offset_bottom = -10
	bar.add_theme_constant_override("separation", 6)
	layer.add_child(bar)
	for m in TOOLS.size():
		var kind: int = TOOLS[m]
		var b := Button.new()
		b.text = "%s [%s]" % [Terrain.piece_label(kind), TOOL_KEY_NAMES[m]]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(func() -> void: _set_tool(kind))
		bar.add_child(b)
		_tool_buttons.append(b)
	var hint := Label.new()
	hint.text = "   Right drag: remove   Click a gate: open / close"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 4)
	bar.add_child(hint)
	# Feller: én knapp per felletype (fra data/traps/)
	var tbar := HBoxContainer.new()
	tbar.anchor_top = 1.0
	tbar.anchor_bottom = 1.0
	tbar.offset_left = 10
	tbar.offset_top = -84
	tbar.offset_bottom = -52
	tbar.add_theme_constant_override("separation", 4)
	layer.add_child(tbar)
	var tl := Label.new()
	tl.text = "TRAPS [T]"
	tl.add_theme_font_size_override("font_size", 14)
	tl.add_theme_color_override("font_outline_color", Color.BLACK)
	tl.add_theme_constant_override("outline_size", 4)
	tbar.add_child(tl)
	for d in traps.def_count:
		var b := Button.new()
		b.text = traps.d_label[d]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void: _pick_trap(d))
		tbar.add_child(b)
		_trap_buttons.append(b)
	var rb := Button.new()
	rb.text = "Repair all [Y]"
	rb.focus_mode = Control.FOCUS_NONE
	rb.add_theme_font_size_override("font_size", 13)
	rb.pressed.connect(func() -> void: traps.repair_all())
	tbar.add_child(rb)
	_set_tool(tool)


func _set_tool(kind: int) -> void:
	tool = kind
	for m in TOOLS.size():
		_tool_buttons[m].set_pressed_no_signal(TOOLS[m] == kind)
	for d in _trap_buttons.size():
		_trap_buttons[d].set_pressed_no_signal(kind == T_TRAP and d == trap_pick)


func _pick_trap(d: int) -> void:
	trap_pick = clampi(d, 0, traps.def_count - 1)
	_set_tool(T_TRAP)


# Gulvfeller på 2x2 legges med musa omtrent midt på.
func _trap_anchor(wp: Vector2) -> int:
	if traps.d_size[trap_pick] == 2 and traps.d_wall[trap_pick] == 0:
		return t.cell_at(wp - Vector2(Terrain.TILE, Terrain.TILE) * 0.5)
	return t.cell_at(wp)


# --- Simulering ----------------------------------------------------------------------

# Ett steg: nye fiender inn i østenden, flytt alle, tårnene skyter.
func _sim_step(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_spawn_acc += dt * SPAWN_RATE
	while _spawn_acc >= 1.0 and eng.count < target_units:
		_spawn_acc -= 1.0
		_spawn_one()
	if eng.count >= target_units:
		_spawn_acc = 0.0
	eng.step(dt)
	towers.step(dt)
	traps.step(dt)
	if _sync_fields:
		_update_fields()   # testmodus: simuleringen kjører uten bilder, så oppdater per steg
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_logic_ms = lerpf(_logic_ms, ms, 0.05)
	_logic_peak = maxf(_logic_peak * 0.999, ms)


# Bit bygget: full ombygging i bakgrunnen, litt per bilde (enhetene bruker det gamle kartet så lenge).
# Bit som forsvant: bare lokalt rundt hullet, også litt per bilde. Ingen av delene skal gi hakk.
func _update_fields() -> void:
	var t0 := Time.get_ticks_usec()
	if t.walls_changed and _drag == 0:
		t.walls_changed = false
		t.opened.clear()            # tas med i ombyggingen
		walkers.request_build()
		breakers.request_build()
		eng.evict_from(t.placed)
		t.placed.clear()
	if t.opened.size() > 0:
		for c in t.opened:
			walkers.wall_removed(c)
			breakers.wall_removed(c)
		t.opened.clear()
		# En ombygging som var i gang, har kanskje regnet med biten som nå er borte: start den på nytt
		if walkers.building:
			walkers.request_build()
		if breakers.building:
			breakers.request_build()
	var ms := 0.0
	if walkers.busy():
		walkers.update_step(FIELD_BUDGET)
		ms += walkers.update_ms
	if breakers.busy():
		breakers.update_step(FIELD_BUDGET)
		ms += breakers.update_ms
	if ms > 0.0:
		update_ms_peak = maxf(update_ms_peak, ms)
	var budget := 1.0e9 if _sync_fields else BUILD_MS
	var was_building := walkers.building or breakers.building
	walkers.step_build(budget)
	breakers.step_build(budget)
	if was_building and not walkers.building and not breakers.building:
		rebuild_ms = walkers.build_ms + breakers.build_ms
		rebuild_frames = maxi(walkers.build_frames, breakers.build_frames)
	if walkers.needs_full and not walkers.building:
		walkers.request_build()
	if not _sync_fields:
		field_frame_peak = maxf(field_frame_peak, (Time.get_ticks_usec() - t0) / 1000.0)


func _spawn_one() -> void:
	var r: Rect2i = t.spawns[_rng.randi() % t.spawns.size()]
	var p := Vector2(
		_rng.randf_range(r.position.x + 0.2, r.end.x - 0.2),
		_rng.randf_range(r.position.y + 0.2, r.end.y - 0.2)) * Terrain.TILE
	var k := UnitEngine.K_BREAKER if _rng.randf() < BREAKER_SHARE else UnitEngine.K_WALKER
	eng.spawn(k, p)


func _process(delta: float) -> void:
	if not paused and not _sync_fields:
		var dt := minf(delta, 0.05)
		for s in speed:
			_sim_step(dt)
	# Én gang per bilde (også på 3x og på pause), så veikart-arbeidet aldri tar mer enn sitt budsjett
	if not _sync_fields:
		_update_fields()
	_unit_mm.visible_instance_count = eng.n_hi
	_unit_mm.buffer = eng.ubuf
	_arrow_mm.visible_instance_count = towers.pr_count
	_arrow_mm.buffer = towers.pbuf
	_overlay.queue_redraw()
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.25
		_update_hud()


func _update_hud() -> void:
	var lines: Array[String] = []
	lines.append("FIELD TEST    FPS %d    Logic %.1f ms (peak %.1f)    Speed %dx%s" % [
		Engine.get_frames_per_second(), _logic_ms, _logic_peak, speed, "   PAUSED" if paused else ""])
	lines.append("Units %d / %d  (walkers %d, breakers %d)    Killed by towers %d    Reached the keep %d    Walls broken %d" % [
		eng.count, target_units, eng.count_kind[0], eng.count_kind[1], eng.kills, eng.reached, t.walls_broken])
	var closed := "   Keep closed off: walkers crowd at the wall" if walkers.crowd_best.size() > 0 else ""
	var busy := "   (updating...)" if walkers.building or breakers.building else ""
	lines.append("Route maps: rebuild %.0f ms spread over %d frames, max %.1f ms in one frame%s    Showing: %s%s" % [
		rebuild_ms, rebuild_frames, field_frame_peak, busy, FIELD_NAMES[show_field], closed])
	var tool_s := ""
	if tool == T_TRAP:
		tool_s = "    Building: %s, facing %s (E to turn)" % [traps.d_label[trap_pick], DIR_NAMES[trap_dir]]
	lines.append("Traps %d    Trap kills %d    Multi-kills %d (+%d silver)    Smashed by heavy %d    Worn out %d%s" % [
		traps.count, traps.kills, traps.multi_kills, roundi(traps.silver_bonus), traps.smashed, traps.worn_out, tool_s])
	lines.append("G: stone wall across the ramp   R: remove everything   F: show route map   Space: pause   1/2/3: speed")
	lines.append("T: trap tool / next trap   E: turn trap   Y: repair traps   PgUp/PgDn: units   WASD/edge/middle drag: pan   Wheel: zoom   Esc: menu")
	_hud.text = "\n".join(lines)


# --- Input -----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		var c := t.cell_at(get_global_mouse_position())
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if tool == T_TRAP:
					traps.place(trap_pick, _trap_anchor(get_global_mouse_position()), trap_dir)
				elif t.piece[c] == Terrain.P_GATE:
					t.toggle_gate(c)
				elif tool == Terrain.P_PALISADE or tool == Terrain.P_STONE:
					_drag = 1
					_drag_start = c
				else:
					t.place_piece(tool, _anchor_for(tool, get_global_mouse_position()))
			elif _drag == 1:
				for q in _line_cells(_drag_start, c):
					t.place_piece(tool, q)
				_drag = 0
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_drag = -1
				_last_remove = -1
				_remove_at(c)
			elif _drag == -1:
				_drag = 0
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _drag == -1:
		_remove_at(t.cell_at(get_global_mouse_position()))
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var ti := TOOL_KEYS.find(key.keycode)
	if ti >= 0:
		_set_tool(TOOLS[ti])
		return
	match key.keycode:
		KEY_T:
			if tool != T_TRAP:
				_pick_trap(trap_pick)
			else:
				_pick_trap((trap_pick + (traps.def_count - 1 if key.shift_pressed else 1)) % traps.def_count)
		KEY_E:
			trap_dir = (trap_dir + 1) % 4
		KEY_Y:
			traps.repair_all()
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
			traps.clear()
			for c in t.cells:
				if t.piece[c] != Terrain.P_NONE:
					t.remove_piece(c)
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


# Tårnet (2x2) legges med musa omtrent midt på.
func _anchor_for(kind: int, wp: Vector2) -> int:
	if Terrain.piece_size(kind) == 2:
		return t.cell_at(wp - Vector2(Terrain.TILE, Terrain.TILE) * 0.5)
	return t.cell_at(wp)


# Rett linje fra a til b, låst til den lengste retningen (vannrett eller loddrett).
func _line_cells(a: int, b: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var ax := a % t.gw
	var ay := a / t.gw
	var bx := b % t.gw
	var by := b / t.gw
	if absi(bx - ax) >= absi(by - ay):
		by = ay
	else:
		bx = ax
	var n := maxi(absi(bx - ax), absi(by - ay))
	var sx := signi(bx - ax)
	var sy := signi(by - ay)
	for s in n + 1:
		out.append((ay + sy * s) * t.gw + ax + sx * s)
	return out


# Riv langs musa. Dras det fort, fylles rutene mellom forrige og denne inn.
func _remove_at(c: int) -> void:
	if _last_remove >= 0 and _last_remove != c:
		var a := t.cell_center(_last_remove)
		var b := t.cell_center(c)
		var steps := int(a.distance_to(b) / (Terrain.TILE * 0.5)) + 1
		for s in steps:
			var q := t.cell_at(a.lerp(b, float(s) / steps))
			if not traps.remove_at(q) and t.piece[q] != Terrain.P_NONE:
				t.remove_piece(q)
	if not traps.remove_at(c) and t.piece[c] != Terrain.P_NONE:
		t.remove_piece(c)
	_last_remove = c


func _toggle_test_wall() -> void:
	var r := t.test_wall
	var all_on := true
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if t.piece[y * t.gw + x] != Terrain.P_STONE:
				all_on = false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := y * t.gw + x
			if all_on:
				t.remove_piece(c)
			else:
				t.place_piece(Terrain.P_STONE, c)


# --- Tegning: forhåndsvisning av bygging og veikart (debug) ---------------------------------------

func _draw_overlay() -> void:
	var mp := get_global_mouse_position()
	var mc := t.cell_at(mp)
	if not _sync_fields:
		_draw_build_preview(mp, mc)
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


func _draw_build_preview(mp: Vector2, mc: int) -> void:
	var ok_col := Color(0.4, 1.0, 0.5, 0.45)
	var bad_col := Color(1.0, 0.3, 0.25, 0.45)
	if _drag == 1:
		for q in _line_cells(_drag_start, mc):
			var good := t.can_place(tool, q) >= 0
			_overlay.draw_rect(Rect2(Vector2(q % t.gw, q / t.gw) * Terrain.TILE, Vector2.ONE * Terrain.TILE), ok_col if good else bad_col)
		return
	if _drag == -1:
		return
	if tool == T_TRAP:
		trap_view.draw_preview(_overlay, trap_pick, _trap_anchor(mp), trap_dir)
		return
	if t.piece[mc] == Terrain.P_GATE:
		_overlay.draw_rect(Rect2(Vector2(mc % t.gw, mc / t.gw) * Terrain.TILE, Vector2.ONE * Terrain.TILE), Color(1, 1, 0.5, 0.8), false, 2.0)
		return
	var a := _anchor_for(tool, mp)
	var size := Terrain.piece_size(tool)
	var dirn := t.can_place(tool, a)
	var r := Rect2(Vector2(a % t.gw, a / t.gw) * Terrain.TILE, Vector2.ONE * Terrain.TILE * size)
	_overlay.draw_rect(r, ok_col if dirn >= 0 else bad_col)
	if tool == Terrain.P_STAIRS and dirn >= 0:
		var c := r.get_center()
		var d := Vector2(Terrain.DX[dirn], Terrain.DY[dirn])
		_overlay.draw_line(c - d * 8.0, c + d * 8.0, Color.WHITE, 2.0)
		_overlay.draw_circle(c + d * 8.0, 3.0, Color.WHITE)
	if tool == Terrain.P_TOWER and dirn >= 0:
		# Rekkevidde mot fiender på bakken (nivå 0): høyere tårn = lengre
		var levels := int(t.height[a]) + 2
		_overlay.draw_arc(r.get_center(), towers.range_for(levels), 0.0, TAU, 64, Color(1, 1, 1, 0.35), 2.0)


# --- Testverktøy -------------------------------------------------------------------

# Kjører simuleringen fort (uten å vente på skjermen) i et antall spillsekunder.
func _fast_forward(seconds: float) -> void:
	var steps := int(seconds / 0.05)
	for s in steps:
		_sim_step(0.05)


# Et lite forsvar for testene: palisade med port over dalen, og en steinborg øverst på rampen
# (mur, tårn, trapp innenfra opp på muren).
func _build_demo_castle() -> void:
	for y in range(30, 66):
		var c := y * t.gw + 95
		t.place_piece(Terrain.P_GATE if y == 47 else Terrain.P_PALISADE, c)
	_toggle_test_wall()
	t.place_piece(Terrain.P_TOWER, 46 * t.gw + 37)
	t.place_piece(Terrain.P_STAIRS, 50 * t.gw + 38)
	t.place_piece(Terrain.P_TOWER, 40 * t.gw + 37)


# --autotest: 3 minutter spilltid uten vindu. Bygger forsvaret etter 60 s, åpner porten etter 120 s.
func _bench_run() -> void:
	var t0 := Time.get_ticks_msec()
	var total := 0.0
	var peak := 0.0
	var steps := 0
	for s in 3600:
		if s == 1200:
			_build_demo_castle()
		if s == 2400:
			t.toggle_gate(47 * t.gw + 95)
		var a := Time.get_ticks_usec()
		_sim_step(0.05)
		_update_fields()   # som i spillet: veikart-arbeid én gang per "bilde", spredt utover
		var ms := (Time.get_ticks_usec() - a) / 1000.0
		if s >= 400:
			total += ms
			peak = maxf(peak, ms)
			steps += 1
		if s % 400 == 399:
			print("FIELD %3d s: %d units (%d breakers), killed %d, reached keep %d, walls broken %d, crowd points %d, logic avg %.2f ms" % [
				(s + 1) / 20, eng.count, eng.count_kind[1], eng.kills, eng.reached, t.walls_broken,
				walkers.crowd_best.size(), total / maxi(steps, 1)])
	print("FIELD DONE: logic avg %.2f ms, peak %.1f ms in one frame (units + towers + route maps), full rebuild %.1f ms over %d frames, route work max %.1f ms in one frame, real time %d ms" % [
		total / maxi(steps, 1), peak, rebuild_ms, rebuild_frames, field_frame_peak, Time.get_ticks_msec() - t0])
	get_tree().quit(0)


# --shot=<mappe>: skjermbilder av testkartet med et lite forsvar, langt unna og nært.
func _shot_run() -> void:
	DirAccess.make_dir_recursive_absolute(Session.shot_dir)
	for m in 5:
		await get_tree().process_frame
	_build_demo_castle()
	_update_fields()
	_fast_forward(75.0)
	cam.fit_all()
	await _shot("1_overview")
	cam.look_at_point(Vector2(95, 47) * Terrain.TILE, 1.3)
	await _shot("2_palisade_gate")
	cam.look_at_point(Vector2(40, 47) * Terrain.TILE, 1.6)
	await _shot("3_castle_close")
	t.toggle_gate(47 * t.gw + 95)
	_fast_forward(45.0)
	cam.look_at_point(Vector2(44, 47) * Terrain.TILE, 1.1)
	await _shot("4_gate_open_castle")
	show_field = 1
	cam.look_at_point(Vector2(42, 47) * Terrain.TILE, 0.9)
	await _shot("5_walker_field")
	show_field = 2
	await _shot("6_breaker_field")
	show_field = 0
	_fast_forward(60.0)
	cam.look_at_point(Vector2(40, 47) * Terrain.TILE, 0.9)
	await _shot("7_later")
	print("SHOTS: units %d, killed %d, walls broken %d, reached keep %d, logic avg %.2f ms, route rebuild %.1f ms" % [
		eng.count, eng.kills, t.walls_broken, eng.reached, _logic_ms, rebuild_ms])
	print("SHOTS saved to " + Session.shot_dir)
	get_tree().quit(0)


func _shot(file: String) -> void:
	_update_hud()
	for m in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(Session.shot_dir.path_join(file + ".png"))
