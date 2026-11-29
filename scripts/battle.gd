extends Node2D
## Ett slag på ett kart: forbered (bygg og plasser regimenter), natt (horden kommer),
## daggry (belønning og påfyll). Borgen faller = tap. Overlev siste natt = seier.
## Selve kampen ligger i BattleSim (tabeller, ingen noder per enhet).
## Kamera: WASD/piltaster/skjermkant/midtre museknapp for å flytte, hjulet for zoom.

enum Phase { PREPARE, NIGHT, DAWN, WON, LOST }

const STEP_MAX := 0.05
const ZOOM_MIN := 0.3
const ZOOM_MAX := 2.2
const PAN_SPEED := 900.0
const EDGE := 4.0
const DAY_COLOR := Color(1, 1, 1)
const NIGHT_COLOR := Color(0.58, 0.6, 0.78)

var sim: BattleSim
var map: Dictionary
var hud: BattleHud
var nights := 10
var night := 0
var phase := Phase.PREPARE
var silver := 0
var timber := 0
var speed := 1
var paused := false
var tool := 0
var selected: Array[int] = []

# Natt
var _to_spawn := 0
var _spawned := 0
var _spawn_rate := 0.0
var _spawn_acc := 0.0
var _runner_share := 0.0
var _hp_mult := 1.0
var _active_spawns: Array[Vector2i] = []
var _night_time := 0.0
var _night_kills0 := 0
var _night_losses0 := 0
var _night_silver := 0
var _peak_horde := 0

# Mus
var _left_down := false
var _drag_from := Vector2.ZERO
var _drag_from_screen := Vector2.ZERO
var _mid_drag := false

# Noder
var _cam: Camera2D
var _ground: Node2D
var _structs: Node2D
var _overlay: Node2D
var _unit_mm: MultiMesh
var _proj_mm: MultiMesh
var _modulate: CanvasModulate
var _drawn_struct := -1
var _drawn_hp := -1
var _hp_redraw := 0.0
var _hud_timer := 0.0
var _step_ms := 0.0
var _step_ms_sum := 0.0
var _step_count := 0
var _step_ms_peak := 0.0


func _ready() -> void:
	map = MapData.load_map(Session.map_path)
	nights = MapData.night_count(map, Session.length_mult())
	sim = BattleSim.new(map)
	var st: Dictionary = map.get("start", {})
	silver = int(st.get("silver", 300))
	timber = int(st.get("timber", 400))

	_ground = Node2D.new()
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	_structs = Node2D.new()
	_structs.draw.connect(_draw_structs)
	add_child(_structs)

	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_unit_mm = MultiMesh.new()
	_unit_mm.transform_format = MultiMesh.TRANSFORM_2D
	_unit_mm.use_colors = true
	_unit_mm.mesh = quad
	_unit_mm.instance_count = BattleSim.MAX_UNITS
	_unit_mm.buffer = sim.ubuf
	# Godot regner ut "hvor er enhetene" bare én gang og skjuler alt når det stedet er utenfor bildet.
	# Vi sier at de kan være hvor som helst på kartet, så de alltid tegnes.
	var world_box := AABB(Vector3(-200.0, -200.0, -1.0), Vector3(sim.world_size.x + 400.0, sim.world_size.y + 400.0, 2.0))
	_unit_mm.custom_aabb = world_box
	var un := MultiMeshInstance2D.new()
	un.multimesh = _unit_mm
	add_child(un)
	_proj_mm = MultiMesh.new()
	_proj_mm.transform_format = MultiMesh.TRANSFORM_2D
	_proj_mm.mesh = quad
	_proj_mm.instance_count = BattleSim.PR_MAX
	_proj_mm.buffer = sim.pbuf
	_proj_mm.custom_aabb = world_box
	_proj_mm.visible_instance_count = 0
	var pn := MultiMeshInstance2D.new()
	pn.multimesh = _proj_mm
	pn.modulate = Color(1.0, 0.92, 0.6)
	add_child(pn)

	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_modulate = CanvasModulate.new()
	_modulate.color = DAY_COLOR
	add_child(_modulate)

	_cam = Camera2D.new()
	add_child(_cam)
	_cam.position = sim.keep_center + Vector2(420, 0)
	_cam.zoom = Vector2(0.8, 0.8)
	_cam.make_current()

	hud = BattleHud.new()
	add_child(hud)
	hud.setup(sim)
	hud.tool_chosen.connect(_set_tool)
	hud.recruit_chosen.connect(_recruit)
	hud.start_night_pressed.connect(_start_night)
	hud.speed_chosen.connect(func(s: int) -> void: speed = s)
	hud.pause_pressed.connect(func() -> void: paused = not paused)
	hud.panel_choice.connect(_on_panel)
	hud.minimap.jump.connect(func(w: Vector2) -> void: _cam.position = w)

	# Regimentene du starter med står foran borgen
	var regs: Array = st.get("regiments", [])
	for m in regs.size():
		var at := sim.keep_center + Vector2(BattleSim.TILE * 6.0, (m - (regs.size() - 1) * 0.5) * 70.0)
		sim.create_regiment(str(regs[m]), at)

	if Session.autotest:
		_autotest_setup()
		if Session.shot_dir != "":
			_shot_run()
	_enter_prepare()


# ------------------------------------------------------------------ faser

func _enter_prepare() -> void:
	phase = Phase.PREPARE
	hud.hide_panel()
	hud.show_message("Night %d of %d approaches. Build defences and place your regiments." % [night + 1, nights], 5.0)


func _start_night() -> void:
	if phase != Phase.PREPARE:
		return
	sim.flush()
	night += 1
	var plan := MapData.night_plan(map, night, nights)
	_to_spawn = plan["count"]
	_spawned = 0
	_spawn_acc = 0.0
	_spawn_rate = float(_to_spawn) / maxf(float(plan["seconds"]), 1.0)
	_runner_share = plan["runner_share"]
	_hp_mult = plan["hp_mult"]
	_active_spawns = plan["spawns"]
	if _active_spawns.is_empty():
		_active_spawns = [Vector2i(sim.gw - 1, int(sim.gh * 0.5))]
	_night_time = 0.0
	_night_kills0 = sim.kills
	_night_losses0 = sim.losses
	_night_silver = 0
	_peak_horde = 0
	_step_ms_sum = 0.0
	_step_count = 0
	_step_ms_peak = 0.0
	tool = 0
	phase = Phase.NIGHT
	_update_hud()
	var tw := create_tween()
	tw.tween_property(_modulate, "color", NIGHT_COLOR, 2.0)
	var routes := "one route" if _active_spawns.size() == 1 else "%d routes" % _active_spawns.size()
	hud.show_message("Night %d falls. The Gloam comes by %s." % [night, routes], 4.0)


func _night_spawn(dt: float) -> void:
	if _spawned >= _to_spawn or sim.horde_alive > 9000:
		return
	_spawn_acc += _spawn_rate * dt
	while _spawn_acc >= 1.0 and _spawned < _to_spawn:
		_spawn_acc -= 1.0
		var sc: Vector2i = _active_spawns[randi() % _active_spawns.size()]
		var k := BattleSim.U_RUNNER if randf() < _runner_share else BattleSim.U_HUSK
		if sim.spawn_horde(k, sim.random_spawn_point(sc), _hp_mult) < 0:
			break
		_spawned += 1


func _end_night() -> void:
	var dawn: Dictionary = map.get("dawn", {})
	var gain_s := int(dawn.get("silver", 120)) + int(dawn.get("silver_per_night", 20)) * night
	var gain_t := int(dawn.get("timber", 150)) + int(dawn.get("timber_per_night", 25)) * night
	var kills := sim.kills - _night_kills0
	var lost_men := sim.losses - _night_losses0
	var lost_regs := sim.dawn_reinforce()
	_proj_mm.visible_instance_count = 0
	selected.assign(selected.filter(func(ri: int) -> bool: return sim.regiments[ri] != null))
	sim.set_selected(selected)
	var tw := create_tween()
	tw.tween_property(_modulate, "color", DAY_COLOR, 2.0)
	if Session.autotest:
		_autotest_report(kills, lost_men)
	if night >= nights:
		phase = Phase.WON
		hud.show_panel("Victory", "Thornwick held through all %d nights.\nThe Gloam pulls back, for now." % nights,
			[["Play again", "retry"], ["Main menu", "menu"]])
		return
	silver += gain_s
	timber += gain_t
	phase = Phase.DAWN
	var body := "Night %d of %d survived.\n\nCreatures slain: %d   Soldiers lost: %d\nSilver from kills: %d\n\nDawn brings +%d silver and +%d timber.\nYour regiments are reinforced." % [
		night, nights, kills, lost_men, _night_silver, gain_s, gain_t]
	if not lost_regs.is_empty():
		body += "\nLost for good: " + ", ".join(lost_regs)
	hud.show_panel("Dawn", body, [["Continue", "continue"]])
	_update_hud()


func _lose() -> void:
	phase = Phase.LOST
	if Session.autotest:
		_autotest_report(sim.kills - _night_kills0, sim.losses - _night_losses0)
	hud.show_panel("The keep has fallen", "The Gloam took Thornwick on night %d of %d." % [night, nights],
		[["Try again", "retry"], ["Main menu", "menu"]])


func _on_panel(choice: String) -> void:
	match choice:
		"continue":
			_enter_prepare()
		"resume":
			paused = false
			hud.hide_panel()
		"retry":
			get_tree().reload_current_scene()
		"menu":
			get_tree().change_scene_to_file("res://main.tscn")


# ------------------------------------------------------------------ hvert bilde

func _process(delta: float) -> void:
	_camera_input(delta)
	if not paused and (phase == Phase.PREPARE or phase == Phase.NIGHT):
		var game_dt := minf(delta, 0.05) * speed
		if Session.autotest:
			game_dt = STEP_MAX
		var steps := maxi(1, ceili(game_dt / STEP_MAX - 0.001))
		var sdt := game_dt / steps
		var t0 := Time.get_ticks_usec()
		for s in steps:
			if phase == Phase.NIGHT:
				_night_time += sdt
				_night_spawn(sdt)
			sim.step(sdt)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		_step_ms = lerpf(_step_ms, ms, 0.05)
		if phase == Phase.NIGHT:
			_step_ms_sum += ms
			_step_count += 1
			_step_ms_peak = maxf(_step_ms_peak, ms)
			if Session.autotest and ms > 8.0:
				print("  slow step %.1f ms at %.1f s, horde %d, struct v%d, towers %d" % [ms, _night_time, sim.horde_alive, sim.struct_version, sim.tw_cells.size()])
			_peak_horde = maxi(_peak_horde, sim.horde_alive)
		var earned := sim.take_silver()
		silver += earned
		_night_silver += earned
		if phase == Phase.NIGHT:
			if sim.keep_fallen:
				_lose()
			elif _spawned >= _to_spawn and sim.horde_alive <= 0:
				_end_night()
			elif Session.autotest and _night_time > 600.0:
				print("AUTOTEST STUCK: night %d still has %d horde after 600 s" % [night, sim.horde_alive])
				get_tree().quit(1)
	if Session.autotest:
		_autotest_tick()

	_unit_mm.visible_instance_count = sim.n_hi
	_unit_mm.buffer = sim.ubuf
	_proj_mm.visible_instance_count = sim.pr_count
	_proj_mm.buffer = sim.pbuf
	if sim.struct_version != _drawn_struct:
		_drawn_struct = sim.struct_version
		_drawn_hp = sim.hp_version
		_structs.queue_redraw()
	_hp_redraw -= delta
	if sim.hp_version != _drawn_hp and _hp_redraw <= 0.0:
		_hp_redraw = 0.2
		_drawn_hp = sim.hp_version
		_structs.queue_redraw()
	_overlay.queue_redraw()
	var vs := get_viewport_rect().size / _cam.zoom
	hud.minimap.view_rect = Rect2(_cam.position - vs * 0.5, vs)
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.15
		_update_hud()


func _update_hud() -> void:
	var ph := ""
	var horde := ""
	match phase:
		Phase.PREPARE:
			ph = "Night %d of %d - Prepare" % [night + 1, nights]
			horde = "Regiments: %d" % _regiment_count()
		Phase.NIGHT:
			ph = "Night %d of %d" % [night, nights]
			horde = "Horde: %d on the field, %d still coming" % [sim.horde_alive, _to_spawn - _spawned]
		Phase.DAWN:
			ph = "Dawn after night %d" % night
		Phase.WON:
			ph = "Victory"
		Phase.LOST:
			ph = "Defeat"
	if paused:
		ph += "  (PAUSED)"
	hud.set_status({
		"phase": ph, "silver": silver, "timber": timber,
		"keep": ceili(sim.keep_hp), "keep_max": int(sim.keep_max), "horde": horde,
		"speed": speed, "paused": paused, "can_build": phase == Phase.PREPARE, "tool": tool,
	})


func _regiment_count() -> int:
	var c := 0
	for r in sim.regiments:
		if r != null:
			c += 1
	return c


# ------------------------------------------------------------------ kamera

func _camera_input(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1
	if not Session.autotest and DisplayServer.window_is_focused():
		var mp := get_viewport().get_mouse_position()
		var vs := get_viewport_rect().size
		if Rect2(Vector2.ZERO, vs).has_point(mp):
			if mp.x <= EDGE:
				dir.x -= 1
			elif mp.x >= vs.x - EDGE:
				dir.x += 1
			if mp.y <= EDGE:
				dir.y -= 1
			elif mp.y >= vs.y - EDGE:
				dir.y += 1
	if dir != Vector2.ZERO:
		_cam.position += dir.normalized() * PAN_SPEED * delta / _cam.zoom.x
	_clamp_camera()


func _clamp_camera() -> void:
	_cam.position = _cam.position.clamp(Vector2.ZERO, sim.world_size)


func _zoom_at(factor: float) -> void:
	var vs := get_viewport_rect().size
	var mp := get_viewport().get_mouse_position()
	var before := _cam.position + (mp - vs * 0.5) / _cam.zoom.x
	var z := clampf(_cam.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	_cam.zoom = Vector2(z, z)
	_cam.position = before - (mp - vs * 0.5) / z
	_clamp_camera()


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom_at(1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_at(1.0 / 1.12)
			MOUSE_BUTTON_MIDDLE:
				_mid_drag = mb.pressed
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_left_down = true
					_drag_from = get_global_mouse_position()
					_drag_from_screen = mb.position
				elif _left_down:
					_left_down = false
					_left_release(get_global_mouse_position(), mb.position, mb.shift_pressed)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_right_click(get_global_mouse_position())
		return
	var mm := event as InputEventMouseMotion
	if mm != null:
		if _mid_drag:
			_cam.position -= mm.relative / _cam.zoom.x
			_clamp_camera()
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
		KEY_ENTER, KEY_KP_ENTER:
			_start_night()
		KEY_Q:
			_set_tool(BattleSim.T_PALISADE)
		KEY_E:
			_set_tool(BattleSim.T_GATE)
		KEY_T:
			_set_tool(BattleSim.T_TOWER)
		KEY_X:
			_set_tool(BattleHud.TOOL_DEMOLISH)
		KEY_ESCAPE:
			if tool != 0:
				tool = 0
			elif not selected.is_empty():
				selected.clear()
				sim.set_selected(selected)
			elif phase == Phase.PREPARE or phase == Phase.NIGHT:
				if hud.panel_open():
					paused = false
					hud.hide_panel()
				else:
					paused = true
					hud.show_panel("Paused", "", [["Resume", "resume"], ["Main menu", "menu"]])


func _set_tool(t: int) -> void:
	if phase != Phase.PREPARE:
		hud.show_message("You can only build before night falls.")
		return
	tool = 0 if tool == t else t


func _left_release(wp: Vector2, screen: Vector2, shift: bool) -> void:
	if phase != Phase.PREPARE and phase != Phase.NIGHT:
		return
	if tool != 0:
		_apply_tool(_drag_from, wp)
		return
	if _drag_from_screen.distance_to(screen) > 8.0:
		# Dra en boks for å velge flere regimenter
		var r := Rect2(_drag_from, Vector2.ZERO).expand(wp)
		if not shift:
			selected.clear()
		for ri in BattleSim.MAX_REGIMENTS:
			var reg: BattleSim.Regiment = sim.regiments[ri]
			if reg != null and r.has_point(reg.center) and not selected.has(ri):
				selected.append(ri)
	else:
		var ri := sim.regiment_at(wp)
		if ri >= 0:
			if shift:
				if selected.has(ri):
					selected.erase(ri)
				else:
					selected.append(ri)
			else:
				selected.assign([ri])
		else:
			var c := sim.cell_at(wp)
			if c >= 0 and sim.tile[c] == BattleSim.T_GATE:
				var opened := sim.toggle_gate(c)
				hud.show_message("Gate opened: the horde can pass too." if opened else "Gate closed.", 2.0)
			elif not shift:
				selected.clear()
	sim.set_selected(selected)


func _right_click(wp: Vector2) -> void:
	if tool != 0:
		tool = 0
		return
	if selected.is_empty() or (phase != Phase.PREPARE and phase != Phase.NIGHT):
		return
	# Flere regimenter stiller seg opp side om side, vendt mot der de går
	var cen := Vector2.ZERO
	for ri in selected:
		var reg: BattleSim.Regiment = sim.regiments[ri]
		cen += reg.center
	cen /= selected.size()
	var f := wp - cen
	var first: BattleSim.Regiment = sim.regiments[selected[0]]
	f = first.facing if f.length() < 30.0 else f.normalized()
	var side := Vector2(-f.y, f.x)
	var order := selected.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool:
		var ra: BattleSim.Regiment = sim.regiments[a]
		var rb: BattleSim.Regiment = sim.regiments[b]
		return ra.center.dot(side) < rb.center.dot(side))
	var total := 0.0
	for ri in order:
		total += sim.regiment_width(ri) + 12.0
	var x := -total * 0.5
	for ri in order:
		var w := sim.regiment_width(ri) + 12.0
		sim.order_move(ri, wp + side * (x + w * 0.5), f)
		x += w


# Ruter på en rett linje uten skrå hopp (så en mur alltid blir tett).
func _line_cells(a: Vector2, b: Vector2) -> PackedInt32Array:
	var out := PackedInt32Array()
	var x0 := int(a.x / BattleSim.TILE)
	var y0 := int(a.y / BattleSim.TILE)
	var x1 := int(b.x / BattleSim.TILE)
	var y1 := int(b.y / BattleSim.TILE)
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	for guard in 400:
		if x0 >= 0 and y0 >= 0 and x0 < sim.gw and y0 < sim.gh:
			out.append(y0 * sim.gw + x0)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		elif e2 <= dx:
			err += dx
			y0 += sy
	return out


func _tool_cells(a: Vector2, b: Vector2) -> PackedInt32Array:
	if tool == BattleSim.T_TOWER:
		var c := sim.cell_at(b)
		return PackedInt32Array([c]) if c >= 0 else PackedInt32Array()
	return _line_cells(a, b)


func _apply_tool(a: Vector2, b: Vector2) -> void:
	if phase != Phase.PREPARE:
		return
	var short := false
	for c in _tool_cells(a, b):
		if tool == BattleHud.TOOL_DEMOLISH:
			timber += sim.demolish(c)
			continue
		var cost: int = BattleSim.BUILD[tool]["cost"]
		if not sim.can_build(c):
			continue
		if timber < cost:
			short = true
			break
		sim.place(tool, c)
		timber -= cost
	if short:
		hud.show_message("Not enough timber.", 2.0)


func _recruit(def_id: String) -> void:
	if phase != Phase.PREPARE:
		return
	var d: Dictionary = BattleSim.REGIMENTS[def_id]
	var cost: int = d["cost"]
	if silver < cost:
		hud.show_message("Not enough silver.", 2.0)
		return
	var cnt := _regiment_count()
	var at := sim.keep_center + Vector2(BattleSim.TILE * (4.0 + (cnt % 3) * 3.0), (float(cnt % 5) - 2.0) * 60.0)
	var ri := sim.create_regiment(def_id, at)
	if ri < 0:
		hud.show_message("No room for more regiments.", 2.0)
		return
	silver -= cost
	selected.assign([ri])
	sim.set_selected(selected)
	hud.show_message("%s recruited. Right click to move them." % d["label"], 2.5)


# ------------------------------------------------------------------ tegning

func _draw_ground() -> void:
	var ws := sim.world_size
	_ground.draw_rect(Rect2(Vector2(-2000, -2000), ws + Vector2(4000, 4000)), Color(0.05, 0.05, 0.06))
	_ground.draw_rect(Rect2(Vector2.ZERO, ws), Color(0.15, 0.17, 0.12))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for m in 500:
		var p := Vector2(rng.randf() * ws.x, rng.randf() * ws.y)
		var s := Vector2(rng.randf_range(30, 140), rng.randf_range(20, 90))
		var shade := rng.randf_range(-0.025, 0.025)
		_ground.draw_rect(Rect2(p, s), Color(0.15 + shade, 0.17 + shade, 0.12 + shade * 0.5))
	var t := BattleSim.TILE
	for c in sim.cells:
		if sim.tile[c] == BattleSim.T_ROCK:
			var r := sim.cell_rect(c)
			_ground.draw_rect(r, Color(0.3, 0.29, 0.31))
			_ground.draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(t - 9, t - 9)), Color(0.36, 0.35, 0.37))
	# Gloam-dis der horden kommer inn
	for s in sim.spawns:
		var sc: Vector2i = s["cell"]
		var p := (Vector2(sc) + Vector2(0.5, 0.5)) * t
		for m in 4:
			_ground.draw_circle(p, t * (7.0 - m * 1.5), Color(0.3, 0.12, 0.4, 0.12))


func _draw_structs() -> void:
	var t := BattleSim.TILE
	var tile := sim.tile
	for c in sim.cells:
		var tk := int(tile[c])
		if tk < BattleSim.T_PALISADE or tk == BattleSim.T_KEEP:
			continue
		var r := sim.cell_rect(c)
		match tk:
			BattleSim.T_PALISADE:
				_structs.draw_rect(r.grow(-1.0), Color(0.42, 0.28, 0.15))
				for m in 3:
					var x := r.position.x + 5.0 + m * 7.0
					_structs.draw_line(Vector2(x, r.position.y + 2), Vector2(x, r.end.y - 2), Color(0.3, 0.19, 0.1), 2.0)
			BattleSim.T_GATE:
				if sim.topen[c] == 1:
					_structs.draw_rect(r.grow(-1.0), Color(0.55, 0.38, 0.18), false, 3.0)
				else:
					_structs.draw_rect(r.grow(-1.0), Color(0.5, 0.33, 0.16))
					_structs.draw_line(Vector2(r.position.x + 2, r.position.y + 7), Vector2(r.end.x - 2, r.position.y + 7), Color(0.2, 0.2, 0.22), 3.0)
					_structs.draw_line(Vector2(r.position.x + 2, r.end.y - 7), Vector2(r.end.x - 2, r.end.y - 7), Color(0.2, 0.2, 0.22), 3.0)
			BattleSim.T_TOWER:
				_structs.draw_rect(r.grow(1.0), Color(0.45, 0.44, 0.42))
				_structs.draw_rect(r.grow(-5.0), Color(0.6, 0.58, 0.54))
				_structs.draw_circle(r.get_center(), 3.5, Color(1.0, 0.7, 0.3))
		var mx := sim.max_hp_of(c)
		if sim.thp[c] < mx:
			var f := clampf(sim.thp[c] / mx, 0.0, 1.0)
			_structs.draw_rect(Rect2(r.position + Vector2(2, t - 5), Vector2((t - 4) * f, 3)), Color(0.9, 0.25, 0.2))
	# Borgen
	var kr := Rect2(Vector2(sim.keep_rect.position) * t, Vector2(sim.keep_rect.size) * t)
	_structs.draw_rect(kr, Color(0.38, 0.36, 0.33))
	_structs.draw_rect(kr.grow(-8.0), Color(0.5, 0.47, 0.42))
	_structs.draw_rect(Rect2(kr.get_center() - Vector2(14, 14), Vector2(28, 28)), Color(0.3, 0.28, 0.26))
	_structs.draw_line(kr.get_center(), kr.get_center() + Vector2(0, -40), Color(0.2, 0.15, 0.1), 2.0)
	_structs.draw_rect(Rect2(kr.get_center() + Vector2(0, -40), Vector2(20, 12)), Color(0.75, 0.2, 0.15))
	var kf := clampf(sim.keep_hp / sim.keep_max, 0.0, 1.0)
	_structs.draw_rect(Rect2(kr.position + Vector2(0, -12), Vector2(kr.size.x, 6)), Color(0.15, 0.05, 0.05))
	_structs.draw_rect(Rect2(kr.position + Vector2(0, -12), Vector2(kr.size.x * kf, 6)), Color(0.9, 0.3, 0.2))


func _draw_overlay() -> void:
	var font := ThemeDB.fallback_font
	var t := BattleSim.TILE
	for ri in BattleSim.MAX_REGIMENTS:
		var r: BattleSim.Regiment = sim.regiments[ri]
		if r == null:
			continue
		var sel := selected.has(ri)
		var col: Color = sim.u_color[r.unit_kind]
		var c := r.center
		if sel:
			_overlay.draw_line(c, r.goal, Color(1, 1, 1, 0.25), 1.0)
			_overlay.draw_circle(r.goal, 4.0, Color(1, 1, 1, 0.5))
			_overlay.draw_arc(c, 30.0, 0.0, TAU, 32, Color(1, 1, 1, 0.6), 1.5)
		_overlay.draw_line(c + Vector2(0, -6), c + Vector2(0, -28), Color(0.25, 0.18, 0.1), 2.0)
		_overlay.draw_rect(Rect2(c + Vector2(1, -28), Vector2(14, 8)), col.lerp(Color.WHITE, 0.3) if sel else col)
		_overlay.draw_string(font, c + Vector2(-10, -31), "%d" % r.alive, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.85))
	# Byggeverktøy: vis hvor det havner og hva det koster
	if tool != 0 and phase == Phase.PREPARE:
		var mp := get_global_mouse_position()
		var from := _drag_from if _left_down else mp
		var cells := _tool_cells(from, mp)
		var spend := 0
		for c in cells:
			var r := sim.cell_rect(c)
			if tool == BattleHud.TOOL_DEMOLISH:
				var has := BattleSim.BUILD.has(int(sim.tile[c]))
				_overlay.draw_rect(r, Color(1, 0.3, 0.2, 0.45 if has else 0.12))
				continue
			var cost: int = BattleSim.BUILD[tool]["cost"]
			var ok := sim.can_build(c) and spend + cost <= timber
			if ok:
				spend += cost
			_overlay.draw_rect(r, Color(0.4, 1, 0.4, 0.4) if ok else Color(1, 0.3, 0.3, 0.35))
		if tool == BattleSim.T_TOWER:
			_overlay.draw_arc(sim.cell_center(sim.cell_at(mp)) if sim.cell_at(mp) >= 0 else mp, BattleSim.TOWER_RANGE, 0, TAU, 48, Color(1, 1, 1, 0.3), 1.0)
		if tool != BattleHud.TOOL_DEMOLISH:
			_overlay.draw_string(font, mp + Vector2(14, -6), "%d timber" % spend, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 0.8))
		# Ruter du ikke kan bygge på nær inngangene
		for s in sim.spawns:
			var sc: Vector2i = s["cell"]
			_overlay.draw_rect(Rect2((Vector2(sc) - Vector2(7, 7)) * t, Vector2(15, 15) * t), Color(1, 0.2, 0.2, 0.06))
	elif _left_down and _drag_from_screen.distance_to(get_viewport().get_mouse_position()) > 8.0:
		var r := Rect2(_drag_from, Vector2.ZERO).expand(get_global_mouse_position())
		_overlay.draw_rect(r, Color(1, 1, 1, 0.08))
		_overlay.draw_rect(r, Color(1, 1, 1, 0.6), false, 1.0)


# ------------------------------------------------------------------ autotest

# Testmodus: bygger en palisade rundt borgen med port og tårn, spiller nettene på 3x
# og skriver resultatet. Ved hvert daggry repareres ringen og nye tårn og bueskyttere kjøpes.
const _AT_TOWERS := [Vector2i(21, 44), Vector2i(21, 55), Vector2i(21, 49), Vector2i(8, 44), Vector2i(8, 55),
	Vector2i(12, 42), Vector2i(17, 42), Vector2i(12, 57), Vector2i(17, 57), Vector2i(21, 52), Vector2i(21, 46)]
const _AT_SPOTS := [Vector2i(20, 47), Vector2i(20, 53), Vector2i(18, 50), Vector2i(18, 44), Vector2i(18, 56),
	Vector2i(10, 50), Vector2i(14, 44), Vector2i(14, 56), Vector2i(19, 50), Vector2i(10, 44), Vector2i(10, 56)]


func _autotest_setup() -> void:
	print("AUTOTEST: map %s, %d nights, testing %d" % [map.get("name", "?"), nights, Session.autotest_nights])
	_autotest_build()
	speed = 3


func _autotest_build() -> void:
	var kr := sim.keep_rect
	var x0 := kr.position.x - 5
	var x1 := kr.end.x + 5
	var y0 := kr.position.y - 5
	var y1 := kr.end.y + 4
	var gy := kr.position.y + int(kr.size.y * 0.5)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if x != x0 and x != x1 and y != y0 and y != y1:
				continue
			var c := y * sim.gw + x
			var tk := BattleSim.T_GATE if (x == x1 and y == gy) else BattleSim.T_PALISADE
			var cost: int = BattleSim.BUILD[tk]["cost"]
			if sim.can_build(c) and timber >= cost:
				sim.place(tk, c)
				timber -= cost
	for v in _AT_TOWERS:
		var tv: Vector2i = v
		var c := tv.y * sim.gw + tv.x
		if timber >= 60 and sim.can_build(c):
			sim.place(BattleSim.T_TOWER, c)
			timber -= 60
	while silver >= 120:
		silver -= 120
		if sim.create_regiment("archer", sim.keep_center) < 0:
			silver += 120
			break
	var m := 0
	for ri in BattleSim.MAX_REGIMENTS:
		var r: BattleSim.Regiment = sim.regiments[ri]
		if r == null:
			continue
		var sv: Vector2i = _AT_SPOTS[m % _AT_SPOTS.size()]
		sim.order_move(ri, (Vector2(sv) + Vector2(0.5, 0.5)) * BattleSim.TILE, Vector2.RIGHT)
		m += 1


func _autotest_tick() -> void:
	if Session.shot_dir != "":
		return  # skjermbildene styres av _shot_run
	if phase == Phase.PREPARE:
		if night >= Session.autotest_nights:
			print("AUTOTEST DONE: survived %d nights, keep %d / %d" % [night, ceili(sim.keep_hp), int(sim.keep_max)])
			get_tree().quit(0)
			return
		_start_night()
	elif phase == Phase.DAWN:
		_enter_prepare()
		_autotest_build()
	elif phase == Phase.WON or phase == Phase.LOST:
		print("AUTOTEST END: %s on night %d" % ["VICTORY" if phase == Phase.WON else "DEFEAT", night])
		get_tree().quit(0 if phase == Phase.WON else 2)


func _autotest_report(kills: int, lost_men: int) -> void:
	var avg := _step_ms_sum / maxi(_step_count, 1)
	print("NIGHT %d/%d: %d horde (%.0f%% runners), peak %d alive, slain %d, soldiers lost %d, keep %d/%d, %.0f s, logic avg %.2f ms peak %.1f ms, full route rebuilds %d (last %.1f ms)" % [
		night, nights, _to_spawn, _runner_share * 100.0, _peak_horde, kills, lost_men,
		ceili(sim.keep_hp), int(sim.keep_max), _night_time, avg, _step_ms_peak, sim.full_rebuilds, sim.flow_ms])


# --shot=<mappe>: tar skjermbilder av forberedelse, natt (nær og langt unna) og daggry, så avslutter.
func _shot_run() -> void:
	DirAccess.make_dir_recursive_absolute(Session.shot_dir)
	for m in 30:
		await get_tree().process_frame
	await _shot("1_prepare")
	_start_night()
	while phase == Phase.NIGHT and _night_time < 105.0:
		await get_tree().process_frame
	paused = true
	_cam.position = sim.keep_center + Vector2(260, 0)
	_cam.zoom = Vector2(1.1, 1.1)
	await _shot("2_night_close")
	# Langt øst, borgen utenfor bildet: fanger opp om enhetene blir skjult (culling) når borgen ikke vises
	_cam.position = sim.keep_center + Vector2(1500, 0)
	_cam.zoom = Vector2(0.9, 0.9)
	await _shot("2b_night_east")
	_cam.position = sim.world_size * 0.5
	_cam.zoom = Vector2(0.34, 0.34)
	await _shot("3_night_far")
	paused = false
	while phase == Phase.NIGHT:
		await get_tree().process_frame
	await _shot("4_dawn")
	print("SHOTS saved to " + Session.shot_dir)
	get_tree().quit(0)


func _shot(file: String) -> void:
	for m in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(Session.shot_dir.path_join(file + ".png"))
