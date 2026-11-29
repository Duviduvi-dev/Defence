extends Node2D
## Laben: sandkasse for å justere alle spillverdier mens et slag går (bare utviklerversjon).
## Samme motor som slaget (Terrain, UnitEngine, FlowField, Towers), et kart fra listen, fri bygging,
## en "spawner" for fiender og soldater, bølger fra kartdata, pause, ett steg av gangen og fart 0.25x-4x.
## Panelet til høyre (LabPanel) har alle verdiene; endringer virker med en gang.
##
## Taster: Space pause, . (punktum) = ett steg, Q = spawn-verktøy, Z X C V B = bygg, høyre dra = riv,
## Feller: T = felleverktøy / neste felle (Shift+T forrige), E = snu fella, Y = reparer feller.
## WASD/kant/midtre mus = kamera, hjul = zoom, Esc = menyen.

const FIELD_BUDGET := 600
const BUILD_MS := 3.0
const MAPS_DIR := "res://data/maps"
const T_SPAWN := -1
const TOOLS := [T_SPAWN, Terrain.P_PALISADE, Terrain.P_STONE, Terrain.P_STAIRS, Terrain.P_GATE, Terrain.P_TOWER]
const TOOL_KEYS := [KEY_Q, KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B]
const TOOL_KEY_NAMES := ["Q", "Z", "X", "C", "V", "B"]
const SPEEDS := [0.25, 0.5, 1.0, 2.0, 3.0, 4.0]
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
var panel: LabPanel
var trap_pick := 0
var trap_dir := 0
var _trap_buttons: Array[Button] = []

var paused := false
var speed := 1.0
var tool := T_SPAWN
var wave_id := ""

var _unit_mm: MultiMesh
var _arrow_mm: MultiMesh
var _overlay: Node2D
var _stats: Label
var _tool_buttons: Array[Button] = []
var _speed_label: Label
var _pause_btn: Button
var _kind_pick: OptionButton
var _count: SpinBox
var _wave_n: SpinBox
var _maps: PackedStringArray = []
var _drag := 0                      # 1 = bygger linje, -1 = river, 2 = spawner
var _drag_start := -1
var _last_remove := -1
var _spawn_timer := 0.0
var _logic_ms := 0.0
var _stats_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _wave_left := 0
var _wave_rate := 0.0
var _wave_acc := 0.0
var _wave_plan := {}
var _wave_no := 0


func _ready() -> void:
	_rng.seed = 777
	t = Terrain.load_map(Session.lab_map)
	no_wall = FlowField.new(t, FlowField.Mode.NO_WALL)
	walkers = FlowField.new(t, FlowField.Mode.WALKER)
	breakers = FlowField.new(t, FlowField.Mode.BREAKER)
	no_wall.build()
	walkers.no_wall_dist = no_wall.dist
	walkers.build()
	breakers.build()
	eng = UnitEngine.new(t, walkers, breakers)
	towers = Towers.new(t, eng)
	traps = Traps.new(t, eng)
	wave_id = WavePlan.wave_id_for_map(Session.lab_map)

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
	_unit_mm.custom_aabb = world_box     # ellers skjuler Godot alle enhetene når den første er utenfor bildet
	_unit_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.multimesh = _unit_mm
	add_child(mmi)
	_arrow_mm = MultiMesh.new()
	_arrow_mm.transform_format = MultiMesh.TRANSFORM_2D
	_arrow_mm.mesh = quad
	_arrow_mm.instance_count = Towers.PR_MAX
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
	cam.look_at_point(t.keep_center + Vector2(500, 0), 0.8)

	_build_ui()
	if Session.shot_dir != "":
		cam.input_enabled = false
		_shot_run()


# --- Skjermen ---------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	panel = LabPanel.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -390
	root.add_child(panel)

	var left := VBoxContainer.new()
	left.position = Vector2(8, 6)
	left.add_theme_constant_override("separation", 4)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left)

	# Rad 1: kart, pause, ett steg, fart
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 4)
	left.add_child(r1)
	r1.add_child(_label("MAP"))
	var mp := OptionButton.new()
	mp.focus_mode = Control.FOCUS_NONE
	mp.add_theme_font_size_override("font_size", 12)
	for fn in DirAccess.get_files_at(MAPS_DIR):
		if fn.ends_with(".json"):
			var path := MAPS_DIR.path_join(fn)
			_maps.append(path)
			mp.add_item(str(MapData.load_map(path).get("name", fn.get_basename())))
			if path == Session.lab_map:
				mp.select(mp.item_count - 1)
	mp.item_selected.connect(func(idx: int) -> void:
		Session.lab_map = _maps[idx]
		get_tree().reload_current_scene())
	r1.add_child(mp)
	_pause_btn = _button("Pause [Space]", _toggle_pause)
	r1.add_child(_pause_btn)
	r1.add_child(_button("Step [.]", _step_once))
	r1.add_child(_label("  Speed"))
	var sp := HSlider.new()
	sp.min_value = 0
	sp.max_value = SPEEDS.size() - 1
	sp.step = 1
	sp.value = SPEEDS.find(1.0)
	sp.custom_minimum_size = Vector2(90, 0)
	sp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sp.focus_mode = Control.FOCUS_NONE
	sp.value_changed.connect(func(x: float) -> void:
		speed = SPEEDS[int(x)]
		_speed_label.text = "%sx" % str(speed))
	r1.add_child(sp)
	_speed_label = _label("1x")
	r1.add_child(_speed_label)

	# Rad 2: verktøy
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 4)
	left.add_child(r2)
	for m in TOOLS.size():
		var kind: int = TOOLS[m]
		var name_s := "Spawn" if kind == T_SPAWN else Terrain.piece_label(kind)
		var b := _button("%s [%s]" % [name_s, TOOL_KEY_NAMES[m]], func() -> void: _set_tool(kind))
		b.toggle_mode = true
		r2.add_child(b)
		_tool_buttons.append(b)

	# Rad 2b: feller (én knapp per felletype i data/traps/)
	var r2b := HBoxContainer.new()
	r2b.add_theme_constant_override("separation", 3)
	left.add_child(r2b)
	r2b.add_child(_label("TRAPS [T]"))
	for d in traps.def_count:
		var b := _button(traps.d_label[d], func() -> void: _pick_trap(d))
		b.toggle_mode = true
		r2b.add_child(b)
		_trap_buttons.append(b)

	# Rad 3: spawner
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 4)
	left.add_child(r3)
	r3.add_child(_label("SPAWN"))
	_kind_pick = OptionButton.new()
	_kind_pick.focus_mode = Control.FOCUS_NONE
	_kind_pick.add_theme_font_size_override("font_size", 12)
	for k in eng.kind_count:
		_kind_pick.add_item("%s (%s)" % [eng.k_label[k], "enemy" if eng.k_team[k] == 1 else "soldier"])
	r3.add_child(_kind_pick)
	r3.add_child(_label("x"))
	_count = SpinBox.new()
	_count.min_value = 1
	_count.max_value = 2000
	_count.value = 20
	_count.custom_minimum_size.x = 70
	_count.get_line_edit().add_theme_font_size_override("font_size", 12)
	r3.add_child(_count)
	r3.add_child(_label("(click or drag on the map)"))

	# Rad 4: bølger og rydding
	var r4 := HBoxContainer.new()
	r4.add_theme_constant_override("separation", 4)
	left.add_child(r4)
	r4.add_child(_label("WAVE"))
	_wave_n = SpinBox.new()
	_wave_n.min_value = 1
	_wave_n.max_value = 40
	_wave_n.value = 1
	_wave_n.custom_minimum_size.x = 60
	_wave_n.get_line_edit().add_theme_font_size_override("font_size", 12)
	r4.add_child(_wave_n)
	var wb := _button("Spawn wave", func() -> void: start_wave(int(_wave_n.value)))
	wb.disabled = wave_id == ""
	if wave_id == "":
		wb.tooltip_text = "This map has no wave data (data/waves/)."
	r4.add_child(wb)
	r4.add_child(_button("Clear enemies", func() -> void:
		eng.clear_team(1)
		_wave_left = 0))
	r4.add_child(_button("Clear soldiers", func() -> void: eng.clear_team(0)))
	r4.add_child(_button("Clear stats", func() -> void:
		eng.reset_stats()
		traps.reset_stats()))
	r4.add_child(_button("Remove pieces", _remove_all_pieces))
	r4.add_child(_button("Repair traps [Y]", func() -> void: traps.repair_all()))
	r4.add_child(_button("Remove traps", func() -> void: traps.clear()))

	_stats = Label.new()
	_stats.anchor_top = 1.0
	_stats.anchor_bottom = 1.0
	_stats.offset_left = 10
	_stats.offset_top = -280
	_stats.offset_bottom = -8
	_stats.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_stats.add_theme_font_size_override("font_size", 12)
	_stats.add_theme_color_override("font_outline_color", Color.BLACK)
	_stats.add_theme_constant_override("outline_size", 4)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_stats)
	_set_tool(tool)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(cb)
	return b


func _set_tool(kind: int) -> void:
	tool = kind
	for m in TOOLS.size():
		_tool_buttons[m].set_pressed_no_signal(TOOLS[m] == kind)
	for d in _trap_buttons.size():
		_trap_buttons[d].set_pressed_no_signal(kind == T_TRAP and d == trap_pick)


func _pick_trap(d: int) -> void:
	trap_pick = clampi(d, 0, traps.def_count - 1)
	_set_tool(T_TRAP)


func _trap_anchor(wp: Vector2) -> int:
	if traps.d_size[trap_pick] == 2 and traps.d_wall[trap_pick] == 0:
		return t.cell_at(wp - Vector2(Terrain.TILE, Terrain.TILE) * 0.5)
	return t.cell_at(wp)


func _toggle_pause() -> void:
	paused = not paused
	_pause_btn.text = "Play [Space]" if paused else "Pause [Space]"


# Ett steg = én hel kamptick (alle enheter har tenkt én gang: 2 bilder à 1/60 s). Setter på pause.
func _step_once() -> void:
	if not paused:
		_toggle_pause()
	for s in UnitEngine.TICK_GROUPS:
		_sim_step(1.0 / 60.0)
	_update_fields()


# --- Simulering ----------------------------------------------------------------------

func _sim_step(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	t.sync_data()
	_wave_tick(dt)
	eng.step(dt)
	towers.step(dt)
	traps.step(dt)
	_logic_ms = lerpf(_logic_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.05)


func _update_fields(sync := false) -> void:
	if t.walls_changed and _drag != 1:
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
	var budget := 1.0e9 if sync else BUILD_MS
	walkers.step_build(budget)
	breakers.step_build(budget)
	if walkers.needs_full and not walkers.building:
		walkers.request_build()


func _process(delta: float) -> void:
	# Ikke flytt kameraet mens man skriver i et tekstfelt
	var fo := get_viewport().gui_get_focus_owner()
	cam.input_enabled = Session.shot_dir == "" and not (fo is LineEdit)
	if not paused and Session.shot_dir == "":
		var left := minf(delta, 0.05) * speed
		while left > 0.00001:
			var dt := minf(left, 0.05)
			_sim_step(dt)
			left -= dt
	t.sync_data()
	_update_fields()
	if _drag == 2:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer = 0.2
			_spawn_at(get_global_mouse_position())
	_unit_mm.visible_instance_count = eng.n_hi
	_unit_mm.buffer = eng.ubuf
	_arrow_mm.visible_instance_count = towers.pr_count
	_arrow_mm.buffer = towers.pbuf
	_overlay.queue_redraw()
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.25
		_update_stats()


# --- Spawner og bølger ---------------------------------------------------------------

func _spawn_ok(c: int) -> bool:
	return t.chasm[c] == 0 and not t.blocks(c) and t.keep[c] == 0


## Setter ut valgt type og antall i en flekk rundt punktet (soldater kan stå på murganger og tårn).
func _spawn_at(p: Vector2) -> void:
	var k := _kind_pick.selected
	var n := int(_count.value)
	var r := sqrt(float(n)) * eng.k_size[k] * 1.1 + 4.0
	var placed := 0
	var tries := 0
	while placed < n and tries < n * 6:
		tries += 1
		var a := _rng.randf() * TAU
		var q := p + Vector2(cos(a), sin(a)) * sqrt(_rng.randf()) * r
		q = q.clamp(Vector2.ONE, t.world_size - Vector2.ONE)
		if _spawn_ok(t.cell_at(q)) and eng.spawn(k, q) >= 0:
			placed += 1


## Bølge N fra kartets bølgedata: kommer inn ved kartets innganger over "Arrival time".
func start_wave(n: int) -> void:
	if wave_id == "":
		return
	_wave_plan = WavePlan.plan(eng, wave_id, n)
	_wave_left = int(_wave_plan["count"])
	_wave_rate = _wave_left / maxf(float(_wave_plan["seconds"]), 0.1)
	_wave_acc = 0.0
	_wave_no = n


func _wave_tick(dt: float) -> void:
	if _wave_left <= 0 or t.spawns.is_empty():
		return
	_wave_acc += dt * _wave_rate
	while _wave_acc >= 1.0 and _wave_left > 0:
		_wave_acc -= 1.0
		_wave_left -= 1
		var k := WavePlan.pick_kind(_wave_plan, _rng)
		if k < 0:
			_wave_left = 0
			return
		var r: Rect2i = t.spawns[_rng.randi() % t.spawns.size()]
		var q := Vector2(_rng.randf_range(r.position.x + 0.2, r.end.x - 0.2), _rng.randf_range(r.position.y + 0.2, r.end.y - 0.2)) * Terrain.TILE
		eng.spawn(k, q, float(_wave_plan["hp_mult"]))


# --- Statistikk -------------------------------------------------------------------

func _update_stats() -> void:
	var lines: Array[String] = []
	lines.append("FPS %d    Logic %.2f ms    Speed %sx%s    Enemies %d    Soldiers %d" % [
		Engine.get_frames_per_second(), _logic_ms, str(speed), "  PAUSED" if paused else "",
		eng.team_count(1), eng.team_count(0)])
	for k in eng.kind_count:
		if eng.k_team[k] == 1:
			var kk := eng.kills_kind[k]
			var ttk := "-" if kk == 0 else "%.1f s" % (eng.ttk_sum[k] / kk)
			lines.append("  %s: alive %d, killed %d, avg time to kill %s" % [eng.k_label[k], eng.count_kind[k], kk, ttk])
		else:
			lines.append("  %s: alive %d, lost %d" % [eng.k_label[k], eng.count_kind[k], eng.kills_kind[k]])
	var parts: Array[String] = []
	for s in UnitEngine.SRC_NAMES.size():
		parts.append("%s %d" % [UnitEngine.SRC_NAMES[s], roundi(eng.dmg_src[s])])
	lines.append("Damage done: " + ",  ".join(parts))
	var keep_hp := GameData.num("waves", wave_id, "keep_hp", 2000.0) if wave_id != "" else 2000.0
	var left := maxf(keep_hp - eng.keep_damage, 0.0)
	lines.append("Keep %d / %d hp (%d reached it)%s    Walls broken %d" % [
		roundi(left), roundi(keep_hp), eng.reached, "  KEEP FELL" if left <= 0.0 else "", t.walls_broken])
	if traps.count > 0:
		var tp: Array[String] = []
		for s in traps.stats_by_def():
			var sd: Dictionary = s
			tp.append("%s x%d: fired %d, kills %d, dmg %d%s" % [sd["label"], sd["built"], sd["fires"], sd["kills"],
					roundi(float(sd["damage"])), (", %d worn out" % sd["worn"]) if int(sd["worn"]) > 0 else ""])
		lines.append("Traps: " + ";  ".join(tp))
		lines.append("  Multi-kills %d (+%d silver), smashed by heavy %d, pit falls %d (%d thrown in), tar lit %d, fire spread %d, thrown into ravines %d" % [
			traps.multi_kills, roundi(traps.silver_bonus), traps.smashed, traps.pit_falls, traps.pit_falls_thrown,
			traps.tar_lit, eng.burn_spread, eng.falls])
		var sp: Array[String] = []
		for st in UnitEngine.ST_COUNT:
			sp.append("%s %d" % [UnitEngine.ST_NAMES[st], eng.status_total(st)])
		lines.append("  Statuses given: " + ", ".join(sp))
	if tool == T_TRAP:
		lines.append("Building: %s, facing %s" % [traps.d_label[trap_pick], DIR_NAMES[trap_dir]])
	if _wave_left > 0:
		lines.append("Wave %d arriving: %d to come" % [_wave_no, _wave_left])
	_stats.text = "\n".join(lines)


# --- Mus og taster ------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		var wp := get_global_mouse_position()
		var c := t.cell_at(wp)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if tool == T_TRAP:
					traps.place(trap_pick, _trap_anchor(wp), trap_dir)
				elif tool == T_SPAWN:
					_drag = 2
					_spawn_timer = 0.2
					_spawn_at(wp)
				elif t.piece[c] == Terrain.P_GATE:
					t.toggle_gate(c)
				elif tool == Terrain.P_PALISADE or tool == Terrain.P_STONE:
					_drag = 1
					_drag_start = c
				else:
					t.place_piece(tool, _anchor_for(tool, wp))
			else:
				if _drag == 1:
					for q in _line_cells(_drag_start, c):
						t.place_piece(tool, q)
				if _drag > 0:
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
			_toggle_pause()
		KEY_PERIOD:
			_step_once()
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://main.tscn")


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
			if not traps.remove_at(q) and t.piece[q] != Terrain.P_NONE:
				t.remove_piece(q)
	if not traps.remove_at(c) and t.piece[c] != Terrain.P_NONE:
		t.remove_piece(c)
	_last_remove = c


func _remove_all_pieces() -> void:
	for c in t.cells:
		if t.piece[c] != Terrain.P_NONE:
			t.remove_piece(c)


# --- Tegning: forhåndsvisning ------------------------------------------------------------

func _draw_overlay() -> void:
	if Session.shot_dir != "":
		return
	var mp := get_global_mouse_position()
	var mc := t.cell_at(mp)
	if tool == T_SPAWN:
		var k := _kind_pick.selected
		var r := sqrt(float(_count.value)) * eng.k_size[k] * 1.1 + 4.0
		_overlay.draw_arc(mp, r, 0.0, TAU, 32, eng.k_color[k], 1.5)
		return
	var ok_col := Color(0.4, 1.0, 0.5, 0.45)
	var bad_col := Color(1.0, 0.3, 0.25, 0.45)
	if _drag == 1:
		for q in _line_cells(_drag_start, mc):
			_overlay.draw_rect(Rect2(Vector2(q % t.gw, q / t.gw) * Terrain.TILE, Vector2.ONE * Terrain.TILE),
					ok_col if t.can_place(tool, q) >= 0 else bad_col)
		return
	if _drag == -1:
		return
	if tool == T_TRAP:
		trap_view.draw_preview(_overlay, trap_pick, _trap_anchor(mp), trap_dir)
		return
	var a := _anchor_for(tool, mp)
	var size := Terrain.piece_size(tool)
	var r2 := Rect2(Vector2(a % t.gw, a / t.gw) * Terrain.TILE, Vector2.ONE * Terrain.TILE * size)
	_overlay.draw_rect(r2, ok_col if t.can_place(tool, a) >= 0 else bad_col)
	if tool == Terrain.P_TOWER:
		_overlay.draw_arc(r2.get_center(), towers.range_for(int(t.height[a]) + 2), 0.0, TAU, 64, Color(1, 1, 1, 0.35), 2.0)


# --- Testverktøy: skjermbilde av hver fane (lagrer aldri verdier eller oppsett) ------------------

func _shot_run() -> void:
	DirAccess.make_dir_recursive_absolute(Session.shot_dir)
	for m in 5:
		await get_tree().process_frame
	# Et lite forsvar og en bølge, så statistikken har tall
	for y in range(30, 66):
		t.place_piece(Terrain.P_GATE if y == 47 else Terrain.P_PALISADE, y * t.gw + 95)
	for y in range(44, 52):
		t.place_piece(Terrain.P_STONE, y * t.gw + 39)
	t.place_piece(Terrain.P_TOWER, 46 * t.gw + 37)
	t.place_piece(Terrain.P_STAIRS, 50 * t.gw + 38)
	_update_fields(true)
	_kind_pick.select(eng.kind_index("archer"))
	_count.value = 24
	_spawn_at(Vector2(39.5, 47.5) * Terrain.TILE)
	_kind_pick.select(eng.kind_index("spearman"))
	_count.value = 40
	_spawn_at(Vector2(105, 47) * Terrain.TILE)
	start_wave(3)
	for s in 2600:
		_sim_step(0.05)
		if s % 20 == 0:
			_update_fields(true)
	cam.look_at_point(Vector2(84, 47) * Terrain.TILE, 0.75)
	_update_stats()
	var res := "%dx%d" % [get_window().size.x, get_window().size.y]
	for i in GameData.CATEGORIES.size():
		panel.show_tab(i)
		await _shot("lab_%d_%s_%s" % [i + 1, GameData.CATEGORIES[i], res])
	panel.show_tab(0, "hp")
	await _shot("lab_8_search_hp_%s" % res)
	print("LAB SHOTS: %s, enemies %d, soldiers %d, kills %d, damage %s" % [res, eng.team_count(1), eng.team_count(0), eng.kills, str(eng.dmg_src)])
	print("LAB SHOTS saved to " + Session.shot_dir)
	_self_check()


# Sjekker verdisystemet uten å lagre noe: endre, virker i motoren, tilbake til standard, snapshot/A-B,
# og at "skriv til datafilene"-formatet leses tilbake likt (bare i minnet).
func _self_check() -> void:
	var p := "enemies/walker/hp"
	GameData.set_value(p, 25.0)
	eng.sync_data()
	var i := eng.spawn(UnitEngine.K_WALKER, t.keep_center + Vector2(300, 0))
	var live_ok := i >= 0 and is_equal_approx(eng.hp[i], 25.0) and GameData.is_changed(p)
	var snap := GameData.snapshot()
	GameData.reset_all()
	var reset_ok := GameData.changed_paths().is_empty()
	GameData.apply(snap)
	var ab_ok := is_equal_approx(float(GameData.get_value(p)), 25.0)
	GameData.reset_all()
	var fmt_ok := 0
	var total := 0
	for cat in GameData.CATEGORIES:
		for g in GameData.groups(cat):
			total += 1
			var back: Variant = JSON.parse_string(GameData._format_group(g))
			if back is Dictionary and JSON.stringify(back) == JSON.stringify(g):
				fmt_ok += 1
	print("LAB CHECK: values %d, live change %s, reset %s, snapshot/A-B %s, write format %d/%d files read back the same" % [
		GameData.all_paths().size(), live_ok, reset_ok, ab_ok, fmt_ok, total])
	get_tree().quit(0)


func _shot(file: String) -> void:
	for m in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(Session.shot_dir.path_join(file + ".png"))
