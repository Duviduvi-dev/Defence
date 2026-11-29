extends Node3D
## 3D-prototype av testslagmarken. Samme simulering som 2D-testen (Terrain, UnitEngine, FlowField, Towers),
## bare et nytt visningslag oppå: bakke som 3D-modell, byggebiter i 3D, enhetene med én MultiMeshInstance3D
## per lag, strategikamera, sollys med skygger og et nattlys (N).
##
## Bygg: Z palisade, X steinmur, C trapp, V port, B bueskyttertårn (eller knappene nede).
## Venstre dra = rett linje (palisade/mur), venstreklikk = trapp/port/tårn, klikk på en port = åpne/lukk.
## Høyre dra = riv. G = steinmur over rampen, R = riv alt, K = soldater på murene, N = natt/dag.
## Kamera: WASD/kant/midtre mus = flytt, hjul = zoom, Q/E = roter. Space pause, 1/2/3 fart, PgUp/PgDn enheter.

const MAP_PATH := "res://data/maps/valley_test.json"
const BREAKER_SHARE := 0.04
const SPAWN_RATE := 160.0
const FIELD_BUDGET := 600
const BUILD_MS := 3.0
const TOOLS := [Terrain.P_PALISADE, Terrain.P_STONE, Terrain.P_STAIRS, Terrain.P_GATE, Terrain.P_TOWER]
const TOOL_KEYS := [KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B]
const TOOL_KEY_NAMES := ["Z", "X", "C", "V", "B"]
const BENCH_COUNTS := [2000, 5000, 8000]

var t: Terrain
var no_wall: FlowField
var walkers: FlowField
var breakers: FlowField
var eng: UnitEngine
var towers: Towers
var ground: GroundData
var units: Units3D
var pieces: Pieces3D
var cam: RtsCamera3D
var sun: DirectionalLight3D
var env: Environment

var target_units := 3000
var speed := 1
var paused := false
var tool := Terrain.P_STONE
var night := false
var mesh_ms := 0.0

var _hud: Label
var _tool_buttons: Array[Button] = []
var _hud_timer := 0.0
var _spawn_acc := 0.0
var _drag := 0
var _drag_start := -1
var _last_remove := -1
var _logic_ms := 0.0
var _logic_peak := 0.0
var _view_ms := 0.0
var _sync_fields := false
var _rng := RandomNumberGenerator.new()
var _preview: MeshInstance3D
var _preview_mesh: ImmediateMesh
var _torches: Array[OmniLight3D] = []
var _torch_version := -1
var _route_cells := PackedInt32Array()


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
	eng = UnitEngine.new(t, walkers, breakers)
	towers = Towers.new(t, eng)

	var t0 := Time.get_ticks_usec()
	ground = GroundData.new(t)
	var tm := MeshInstance3D.new()
	tm.mesh = TerrainMesh3D.build(t, ground)
	add_child(tm)
	pieces = Pieces3D.new()
	add_child(pieces)
	pieces.setup(t)
	mesh_ms = (Time.get_ticks_usec() - t0) / 1000.0
	units = Units3D.new()
	add_child(units)
	units.setup(eng, towers, ground, t)

	_preview_mesh = ImmediateMesh.new()
	_preview = MeshInstance3D.new()
	_preview.mesh = _preview_mesh
	_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.vertex_color_use_as_albedo = true
	pm.no_depth_test = true
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_preview.material_override = pm
	add_child(_preview)

	_setup_light()
	cam = RtsCamera3D.new()
	add_child(cam)
	cam.setup(Vector2(t.gw, t.gh))
	cam.make_current()
	cam.look_at_cell(Vector2(70, 47), 60.0)

	for c in t.cells:
		if walkers.dist[c] < 1000000 and c % t.gw >= 48 and t.spawn[c] == 0 and t.keep[c] == 0 and t.chasm[c] == 0:
			_route_cells.append(c)

	_build_ui()
	print("FIELD 3D: map %dx%d, terrain + pieces mesh built in %.0f ms" % [t.gw, t.gh, mesh_ms])
	if Session.shot_dir != "":
		cam.input_enabled = false
		_shot_run()
	elif Session.fps_bench:
		cam.input_enabled = false
		_fps_bench()


# --- Lys -----------------------------------------------------------------------

func _setup_light() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.2
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-35.0), 0.0)
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.0005
	env.ssao_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_apply_light()


func _apply_light() -> void:
	if night:
		sun.light_color = Color(0.55, 0.64, 0.95)
		sun.light_energy = 0.45
		sun.rotation = Vector3(deg_to_rad(-58.0), deg_to_rad(40.0), 0.0)
		env.background_color = Color(0.02, 0.025, 0.05)
		env.ambient_light_color = Color(0.22, 0.27, 0.45)
		env.ambient_light_energy = 0.35
		env.fog_light_color = Color(0.04, 0.05, 0.1)
		env.fog_density = 0.0012
		env.tonemap_exposure = 1.1
		units.set_bright(1.35)
	else:
		sun.light_color = Color(1.0, 0.95, 0.85)
		sun.light_energy = 1.25
		sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-35.0), 0.0)
		env.background_color = Color(0.5, 0.58, 0.68)
		env.ambient_light_color = Color(0.62, 0.68, 0.8)
		env.ambient_light_energy = 0.55
		env.fog_light_color = Color(0.55, 0.62, 0.72)
		env.fog_density = 0.0005
		env.tonemap_exposure = 1.0
		units.set_bright(1.0)
	_update_torches()


# Fakler ved borgen og tårnene om natta (varmt lys rundt forsvaret, kaldt på horden).
func _update_torches() -> void:
	_torch_version = t.walls_version
	for l in _torches:
		l.queue_free()
	_torches.clear()
	if not night:
		return
	var spots: Array[Vector3] = []
	var kr := t.keep_rect
	var ky := float(t.height[kr.position.y * t.gw + kr.position.x]) * GroundData.LEVEL_H
	for p in [Vector2(kr.position.x, kr.position.y), Vector2(kr.end.x, kr.position.y),
			Vector2(kr.position.x, kr.end.y), Vector2(kr.end.x, kr.end.y)]:
		var v: Vector2 = p
		spots.append(Vector3(v.x, ky + 2.4, v.y))
	for a in t.towers:
		spots.append(Vector3(a % t.gw + 1.0, (float(t.eh[a]) + 1.6) * GroundData.LEVEL_H, a / t.gw + 1.0))
	for c in t.cells:
		if t.piece[c] == Terrain.P_GATE and spots.size() < 24:
			spots.append(Vector3(c % t.gw + 0.5, (float(t.height[c]) + 1.6) * GroundData.LEVEL_H, c / t.gw + 0.5))
	for s in spots:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.62, 0.3)
		l.light_energy = 1.3
		l.omni_range = 9.0
		l.omni_attenuation = 1.2
		l.position = s
		add_child(l)
		_torches.append(l)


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
	_set_tool(tool)


func _set_tool(kind: int) -> void:
	tool = kind
	for m in TOOLS.size():
		_tool_buttons[m].set_pressed_no_signal(TOOLS[m] == kind)


# --- Simulering (samme som 2D-testen) -----------------------------------------------------

func _sim_step(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_spawn_acc += dt * SPAWN_RATE
	while _spawn_acc >= 1.0 and _horde_count() < target_units:
		_spawn_acc -= 1.0
		_spawn_one()
	if _horde_count() >= target_units:
		_spawn_acc = 0.0
	eng.step(dt)
	towers.step(dt)
	if _sync_fields:
		_update_fields()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_logic_ms = lerpf(_logic_ms, ms, 0.05)
	_logic_peak = maxf(_logic_peak * 0.999, ms)


func _horde_count() -> int:
	return eng.count_kind[UnitEngine.K_WALKER] + eng.count_kind[UnitEngine.K_BREAKER]


func _update_fields() -> void:
	if t.walls_changed and _drag == 0:
		t.walls_changed = false
		t.opened.clear()
		walkers.request_build()
		breakers.request_build()
		eng.evict_from(t.placed)
		t.placed.clear()
	if t.opened.size() > 0:
		for c in t.opened:
			walkers.wall_removed(c)
			breakers.wall_removed(c)
		t.opened.clear()
		if walkers.building:
			walkers.request_build()
		if breakers.building:
			breakers.request_build()
	if walkers.busy():
		walkers.update_step(FIELD_BUDGET)
	if breakers.busy():
		breakers.update_step(FIELD_BUDGET)
	var budget := 1.0e9 if _sync_fields else BUILD_MS
	walkers.step_build(budget)
	breakers.step_build(budget)
	if walkers.needs_full and not walkers.building:
		walkers.request_build()


func _spawn_one() -> void:
	var r: Rect2i = t.spawns[_rng.randi() % t.spawns.size()]
	var p := Vector2(
		_rng.randf_range(r.position.x + 0.2, r.end.x - 0.2),
		_rng.randf_range(r.position.y + 0.2, r.end.y - 0.2)) * Terrain.TILE
	var k := UnitEngine.K_BREAKER if _rng.randf() < BREAKER_SHARE else UnitEngine.K_WALKER
	eng.spawn(k, p)


# Soldater (plassholdere, står i ro): på murgangene, på tårntoppene og et kompani foran borgen.
func _place_soldiers() -> void:
	for i in eng.n_hi:
		if eng.alive[i] == 1 and eng.kind[i] == UnitEngine.K_SOLDIER:
			eng.remove(i)
	for c in t.cells:
		var p := t.piece[c]
		var n := 0
		if p == Terrain.P_STONE:
			n = 3
		elif p == Terrain.P_TOWER:
			n = 2
		for m in n:
			var q := Vector2(c % t.gw + _rng.randf_range(0.22, 0.78), c / t.gw + _rng.randf_range(0.22, 0.78))
			eng.spawn(UnitEngine.K_SOLDIER, q * Terrain.TILE)
	for row in 6:
		for col in 12:
			var q := Vector2(19.5 + col * 0.8, 45.0 + row * 0.9)
			eng.spawn(UnitEngine.K_SOLDIER, q * Terrain.TILE)


func _process(delta: float) -> void:
	if not paused and not _sync_fields:
		var dt := minf(delta, 0.05)
		for s in speed:
			_sim_step(dt)
	if not _sync_fields:
		_update_fields()
	var v0 := Time.get_ticks_usec()
	ground.refresh()
	units.update()
	if night and _torch_version != t.walls_version:
		_update_torches()
	_draw_preview()
	# Skygger: dekk det kameraet ser (langt unna = grovere, nært = skarpt)
	sun.directional_shadow_max_distance = cam.dist * 2.4 + 30.0
	_view_ms = lerpf(_view_ms, (Time.get_ticks_usec() - v0) / 1000.0, 0.05)
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.25
		_update_hud()


func _update_hud() -> void:
	var lines: Array[String] = []
	lines.append("FIELD TEST 3D    FPS %d    Logic %.1f ms (peak %.1f)    View %.2f ms    Speed %dx%s%s" % [
		Engine.get_frames_per_second(), _logic_ms, _logic_peak, _view_ms, speed,
		"   PAUSED" if paused else "", "   NIGHT" if night else ""])
	lines.append("Horde %d / %d  (walkers %d, breakers %d)   Soldiers %d   Killed by towers %d   Reached the keep %d   Walls broken %d" % [
		_horde_count(), target_units, eng.count_kind[0], eng.count_kind[1], eng.count_kind[2], eng.kills, eng.reached, t.walls_broken])
	lines.append("G: stone wall across the ramp   R: remove everything   K: soldiers on the walls   N: night / day")
	lines.append("WASD/edge/middle drag: pan   Wheel: zoom   Q/E: rotate   Space: pause   1/2/3: speed   PgUp/PgDn: units   Esc: menu")
	_hud.text = "\n".join(lines)


# --- Musa treffer terrenget ---------------------------------------------------------------

## Punktet på kartet (2D-kartpunkter, som simuleringen bruker) under skjermpunktet, eller null.
## Strålen går skrittvis gjennom høydene (også murtopper, palisader og porter) og finjusteres til slutt.
func pick(screen: Vector2) -> Variant:
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	if d.y > -0.0001:
		return null
	var lh := GroundData.LEVEL_H
	var top := 3.6 * lh
	var s := maxf((o.y - top) / -d.y, 0.0)
	var step := 0.15
	var prev := s
	var found := false
	for m in 4000:
		var p := o + d * s
		if p.y < GroundData.CHASM_LEVEL * lh - 0.5:
			break
		if p.y <= ground.pick_level_at(p.x, p.z) * lh:
			found = true
			break
		prev = s
		s += step
	if not found:
		return null
	var a := prev
	var b := s
	for m in 8:
		var mid := (a + b) * 0.5
		var p := o + d * mid
		if p.y <= ground.pick_level_at(p.x, p.z) * lh:
			b = mid
		else:
			a = mid
	var hit := o + d * b
	if hit.x < 0.0 or hit.z < 0.0 or hit.x >= t.gw or hit.z >= t.gh:
		return null
	return Vector2(hit.x, hit.z) * Terrain.TILE


func _mouse_world() -> Variant:
	return pick(get_viewport().get_mouse_position())


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
			return
		var hit: Variant = pick(mb.position)
		var c := -1
		if hit != null:
			c = t.cell_at(hit)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if c < 0:
					return
				if t.piece[c] == Terrain.P_GATE:
					t.toggle_gate(c)
				elif tool == Terrain.P_PALISADE or tool == Terrain.P_STONE:
					_drag = 1
					_drag_start = c
				else:
					t.place_piece(tool, _anchor_for(tool, hit))
			elif _drag == 1:
				if c >= 0:
					for q in _line_cells(_drag_start, c):
						t.place_piece(tool, q)
				_drag = 0
		else:
			if mb.pressed:
				_drag = -1
				_last_remove = -1
				if c >= 0:
					_remove_at(c)
			elif _drag == -1:
				_drag = 0
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _drag == -1:
		var hit: Variant = pick(mm.position)
		if hit != null:
			_remove_at(t.cell_at(hit))
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var ti := TOOL_KEYS.find(key.keycode)
	if ti >= 0:
		_set_tool(TOOLS[ti])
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
		KEY_N:
			night = not night
			_apply_light()
		KEY_K:
			_place_soldiers()
		KEY_G:
			_toggle_test_wall()
		KEY_R:
			for c in t.cells:
				if t.piece[c] != Terrain.P_NONE:
					t.remove_piece(c)
		KEY_PAGEUP:
			target_units = mini(target_units + 500, UnitEngine.MAX_UNITS - 600)
		KEY_PAGEDOWN:
			target_units = maxi(target_units - 500, 500)
			_trim_horde(target_units)
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://main.tscn")


func _trim_horde(n: int) -> void:
	var i := eng.n_hi - 1
	while _horde_count() > n and i >= 0:
		if eng.alive[i] == 1 and eng.team[i] == 1:
			eng.remove(i)
		i -= 1


func _anchor_for(kind: int, wp: Vector2) -> int:
	if Terrain.piece_size(kind) == 2:
		return t.cell_at(wp - Vector2(Terrain.TILE, Terrain.TILE) * 0.5)
	return t.cell_at(wp)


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


func _remove_at(c: int) -> void:
	if _last_remove >= 0 and _last_remove != c:
		var a := t.cell_center(_last_remove)
		var b := t.cell_center(c)
		var steps := int(a.distance_to(b) / (Terrain.TILE * 0.5)) + 1
		for s in steps:
			var q := t.cell_at(a.lerp(b, float(s) / steps))
			if t.piece[q] != Terrain.P_NONE:
				t.remove_piece(q)
	if t.piece[c] != Terrain.P_NONE:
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


# --- Forhåndsvisning av bygging (grønt = kan bygges, rødt = nei) ----------------------------------

func _draw_preview() -> void:
	_preview_mesh.clear_surfaces()
	if _sync_fields or _drag == -1:
		return
	var hit: Variant = _mouse_world()
	if hit == null:
		return
	var mc := t.cell_at(hit)
	var ok_col := Color(0.4, 1.0, 0.5, 0.45)
	var bad_col := Color(1.0, 0.3, 0.25, 0.45)
	_preview_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if _drag == 1:
		for q in _line_cells(_drag_start, mc):
			_cell_quad(q, 1, ok_col if t.can_place(tool, q) >= 0 else bad_col)
	elif t.piece[mc] == Terrain.P_GATE:
		_cell_quad(mc, 1, Color(1, 1, 0.5, 0.6))
	else:
		var a := _anchor_for(tool, hit)
		_cell_quad(a, Terrain.piece_size(tool), ok_col if t.can_place(tool, a) >= 0 else bad_col)
	_preview_mesh.surface_end()


func _cell_quad(c: int, size: int, col: Color) -> void:
	var x := float(c % t.gw)
	var z := float(c / t.gw)
	var y := (ground.level_at(x + 0.5 * size, z + 0.5 * size) + 0.04) * GroundData.LEVEL_H + 0.03
	var a := Vector3(x, y, z)
	var b := Vector3(x + size, y, z)
	var cc := Vector3(x + size, y, z + size)
	var d := Vector3(x, y, z + size)
	for p in [a, b, cc, a, cc, d]:
		_preview_mesh.surface_set_color(col)
		_preview_mesh.surface_add_vertex(p)


# --- Testverktøy -------------------------------------------------------------------

func _fast_forward(seconds: float) -> void:
	var steps := int(seconds / 0.05)
	for s in steps:
		_sim_step(0.05)


func _build_demo_castle() -> void:
	for y in range(30, 66):
		var c := y * t.gw + 95
		t.place_piece(Terrain.P_GATE if y == 47 else Terrain.P_PALISADE, c)
	_toggle_test_wall()
	t.place_piece(Terrain.P_TOWER, 46 * t.gw + 37)
	t.place_piece(Terrain.P_STAIRS, 50 * t.gw + 38)
	t.place_piece(Terrain.P_TOWER, 40 * t.gw + 37)
	# En liten mur ved siden av for å vise murgang + tinder fra flere sider
	for x in range(30, 37):
		t.place_piece(Terrain.P_STONE, 41 * t.gw + x)
	t.place_piece(Terrain.P_STAIRS, 42 * t.gw + 33)


# --shot=<mappe>: skjermbilder langt unna og nært, dag og natt.
func _shot_run() -> void:
	DirAccess.make_dir_recursive_absolute(Session.shot_dir)
	for m in 5:
		await get_tree().process_frame
	_build_demo_castle()
	_update_fields()
	_place_soldiers()
	_fast_forward(75.0)
	cam.fit_all()
	await _shot("1_overview")
	_pick_check("whole map")
	cam.look_at_cell(Vector2(95, 47), 26.0)
	await _shot("2_palisade_gate")
	cam.look_at_cell(Vector2(38, 46), 16.0, 0.5)
	await _shot("3_castle_close")
	_pick_check("castle close")
	cam.look_at_cell(Vector2(38, 45), 9.0, -0.6)
	await _shot("4_wall_walk_closeup")
	t.toggle_gate(47 * t.gw + 95)
	_fast_forward(45.0)
	cam.look_at_cell(Vector2(55, 47), 45.0, 2.6)
	await _shot("5_gate_open_rotated")
	_pick_check("rotated")
	cam.look_at_cell(Vector2(120, 47), 30.0, 0.0)
	await _shot("6_bridge_crowd")
	night = true
	_apply_light()
	cam.fit_all()
	await _shot("7_night_overview")
	cam.look_at_cell(Vector2(40, 46), 20.0, 0.4)
	await _shot("8_night_castle")
	print("SHOTS 3D: horde %d, soldiers %d, killed %d, walls broken %d, logic avg %.2f ms, view %.2f ms" % [
		_horde_count(), eng.count_kind[2], eng.kills, t.walls_broken, _logic_ms, _view_ms])
	print("SHOTS saved to " + Session.shot_dir)
	get_tree().quit(0)


# Sjekker museklikk: tar toppen av mange ruter (bakke, rampe, mur, tårn, palisade), finner hvor de havner på
# skjermen og klikker der. Riktig rute tilbake = ok. (Ruter skjult bak noe høyere telles ikke.)
func _pick_check(label: String) -> void:
	var ok := 0
	var wrong := 0
	var hidden := 0
	var vs := get_viewport().get_visible_rect().size
	for m in 600:
		var span := cam.dist * 0.8
		var x := clampi(int(cam.focus.x + _rng.randf_range(-span, span)), 0, t.gw - 1)
		var z := clampi(int(cam.focus.z + _rng.randf_range(-span, span)), 0, t.gh - 1)
		var c := z * t.gw + x
		var lv := ground.pick_level_at(x + 0.5, z + 0.5)
		var wp := Vector3(x + 0.5, lv * GroundData.LEVEL_H, z + 0.5)
		if cam.is_position_behind(wp):
			continue
		var sp := cam.unproject_position(wp)
		if sp.x < 2 or sp.y < 2 or sp.x > vs.x - 2 or sp.y > vs.y - 2:
			continue
		var hit: Variant = pick(sp)
		if hit != null and t.cell_at(hit) == c:
			ok += 1
		elif hit != null:
			# Truffet noe nærmere kameraet (høyere bit foran)? Da er det riktig å treffe det.
			var hp: Vector2 = hit
			var hw := Vector3(hp.x / Terrain.TILE, 0, hp.y / Terrain.TILE)
			hw.y = ground.pick_level_at(hw.x, hw.z) * GroundData.LEVEL_H
			if cam.global_position.distance_to(hw) < cam.global_position.distance_to(wp) - 0.05:
				hidden += 1
			else:
				wrong += 1
		else:
			wrong += 1
	print("PICK %s: %d right, %d wrong, %d hidden behind something higher" % [label, ok, wrong, hidden])


func _shot(file: String) -> void:
	_update_hud()
	for m in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(Session.shot_dir.path_join(file + ".png"))


# --fpsbench: ekte bilder per sekund med 2000, 5000 og 8000 enheter, zoomet ut (hele kartet) og nært.
# Enhetene spres langs ruten, så de går som i et ekte slag (ikke stablet ved innkomsten).
func _fps_bench() -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for m in 10:
		await get_tree().process_frame
	_build_demo_castle()
	_sync_fields = true
	_update_fields()
	_sync_fields = false
	_place_soldiers()
	var soldiers := eng.count_kind[2]
	print("FPSBENCH 3D: window %s, soldiers %d (on walls, towers, in front of the keep)" % [str(get_window().size), soldiers])
	for n in BENCH_COUNTS:
		var horde: int = n - soldiers
		target_units = horde
		_trim_horde(horde)
		while _horde_count() < horde:
			var c := _route_cells[_rng.randi() % _route_cells.size()]
			var k := UnitEngine.K_BREAKER if _rng.randf() < BREAKER_SHARE else UnitEngine.K_WALKER
			eng.spawn(k, (Vector2(c % t.gw, c / t.gw) + Vector2(_rng.randf(), _rng.randf())) * Terrain.TILE)
		for view in 2:
			if view == 0:
				cam.fit_all()
			else:
				cam.look_at_cell(Vector2(60, 47), 30.0, 0.3)
			var r: Array = await _measure(vp, 2.0, 5.0)
			print("FPSBENCH 3D %d units (%s): %.0f fps, frame %.2f ms, logic %.2f ms, view %.2f ms, render cpu %.2f ms, gpu %.2f ms" % [
				eng.count, "whole map" if view == 0 else "close", r[0], r[1], _logic_ms, _view_ms, r[2], r[3]])
	print("FPSBENCH DONE")
	get_tree().quit(0)


func _measure(vp: RID, warm: float, secs: float) -> Array:
	var t0 := Time.get_ticks_usec()
	while (Time.get_ticks_usec() - t0) / 1e6 < warm:
		await get_tree().process_frame
	var frames := 0
	var cpu := 0.0
	var gpu := 0.0
	t0 = Time.get_ticks_usec()
	while (Time.get_ticks_usec() - t0) / 1e6 < secs:
		await get_tree().process_frame
		frames += 1
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var el := (Time.get_ticks_usec() - t0) / 1e6
	return [frames / el, el * 1000.0 / frames, cpu / frames, gpu / frames]
