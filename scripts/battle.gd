extends Node2D
## Ett slag på ett kart, på den nye motoren (høyde, byggebiter, feller, regimenter):
## forbered (bygg, legg feller, rekrutter og plasser regimenter) -> natt (horden kommer) -> daggry (belønning,
## feller og murer reparert, regimentene fylt opp) -> neste natt. Borgen faller = tap. Overlev siste natt = seier.
## Netter og bølger fra kartets bølgefil (data/waves/), kart og belønning fra data/maps/.
## Alle enheter ligger i UnitEngine (tabeller, ingen noder per enhet), regimentene i Regiments.
## Kamera: WASD/piltaster/skjermkant/midtre museknapp, hjulet for zoom (BattleCamera).

enum Phase { PREPARE, NIGHT, DAWN, WON, LOST }

const STEP_MAX := 0.05
const FIELD_BUDGET := 600           # ruter per bilde i den lokale veikart-oppdateringen (bit som forsvant)
const BUILD_MS := 3.0               # millisekunder per bilde per veikart til full ombygging (bit bygget)
const DAY_COLOR := Color(1, 1, 1)
const NIGHT_COLOR := Color(0.6, 0.62, 0.8)
const PIECE_TOOLS := [Terrain.P_PALISADE, Terrain.P_STONE, Terrain.P_STAIRS, Terrain.P_GATE, Terrain.P_TOWER]
const PIECE_KEYS := [KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B]
const PIECE_KEY_NAMES := ["Z", "X", "C", "V", "B"]
const DIR_NAMES := ["east", "south", "west", "north"]
const UNIT_CAP := UnitEngine.MAX_UNITS - 400   # plass igjen til soldater som fylles opp

var t: Terrain
var no_wall: FlowField
var walkers: FlowField
var breakers: FlowField
var eng: UnitEngine
var towers: Towers
var traps: Traps
var regs: Regiments
var view: TerrainView
var trap_view: TrapView
var cam: BattleCamera
var hud: BattleHud

var map: Dictionary
var wave_id := ""
var base_nights := 10
var nights := 10
var night := 0
var phase := Phase.PREPARE
var silver := 0
var timber := 0
var stone := 0
var keep_hp := 2000.0
var keep_max := 2000.0
var speed := 1
var paused := false
var tool := BattleHud.TOOL_NONE
var trap_dir := 0
var selected: Array[int] = []

# Natt
var _plan := {}
var _to_spawn := 0
var _spawned := 0
var _spawn_rate := 0.0
var _spawn_acc := 0.0
var _active := PackedInt32Array()   # inngangene som brukes denne natta
var _night_time := 0.0
var _last_spawn := 0.0
var _fled := 0
var _peak := 0
var _n_kills0 := 0
var _n_lost0 := 0
var _n_silver := 0
var _n_keep0 := 0.0
var _n_walls0 := 0
var _n_reach0 := 0
var _n_trapk0 := 0
var _n_dmg0 := PackedFloat32Array()
var _n_kinds := PackedInt32Array()  # fiender av hver type denne natta
var _keep_seen := 0.0
var _trap_silver_seen := 0
var _built := {}                    # byggebit (øvre venstre rute) -> natta den ble bygget
var _trap_built := {}               # felle -> natta den ble bygget

# Mus
var _left_down := false
var _drag_from := Vector2.ZERO
var _drag_from_screen := Vector2.ZERO

# Noder og tegning
var _unit_mm: MultiMesh
var _arrow_mm: MultiMesh
var _overlay: Node2D
var _modulate: CanvasModulate
var _hud_timer := 0.0
var _rng := RandomNumberGenerator.new()

# Ytelse (autotesten)
var _ms_sum := 0.0
var _ms_n := 0
var _ms_peak := 0.0
var _logic_ms := 0.0


func _ready() -> void:
	_rng.seed = 4242
	map = MapData.load_map(Session.map_path)
	wave_id = WavePlan.wave_id_for_map(Session.map_path)
	base_nights = MapData.base_nights(Session.map_path)
	nights = MapData.night_count(Session.map_path, Session.length_mult())
	t = Terrain.load_map(Session.map_path)
	no_wall = FlowField.new(t, FlowField.Mode.NO_WALL)
	walkers = FlowField.new(t, FlowField.Mode.WALKER)
	breakers = FlowField.new(t, FlowField.Mode.BREAKER)
	no_wall.build()
	walkers.no_wall_dist = no_wall.dist
	walkers.build()
	breakers.build()
	eng = UnitEngine.new(t, walkers, breakers)
	towers = Towers.new(t, eng)
	towers.keep_shoots = true
	traps = Traps.new(t, eng)
	regs = Regiments.new(t, eng)
	keep_max = GameData.num("waves", wave_id, "keep_hp", float(map.get("keep_hp", 2000)))
	keep_hp = keep_max
	var st: Dictionary = map.get("start", {})
	silver = int(st.get("silver", 300))
	timber = int(st.get("timber", 400))
	stone = int(st.get("stone", 200))

	view = TerrainView.new()
	add_child(view)
	view.setup(t)
	trap_view = TrapView.new()
	add_child(trap_view)
	trap_view.setup(traps)
	var world_box := AABB(Vector3(-200, -200, -1), Vector3(t.world_size.x + 400, t.world_size.y + 400, 2))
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
	_modulate = CanvasModulate.new()
	_modulate.color = DAY_COLOR
	add_child(_modulate)

	cam = BattleCamera.new()
	add_child(cam)
	cam.setup(t.world_size)
	cam.make_current()
	cam.look_at_point(t.keep_center + Vector2(520, 0), 0.75)

	hud = BattleHud.new()
	add_child(hud)
	hud.setup(t, eng, _hud_info())
	hud.tool_chosen.connect(_set_tool)
	hud.recruit_chosen.connect(_recruit)
	hud.order_chosen.connect(_order)
	hud.start_night_pressed.connect(_start_night)
	hud.speed_chosen.connect(func(s: int) -> void: speed = s)
	hud.pause_pressed.connect(func() -> void: paused = not paused)
	hud.panel_choice.connect(_on_panel)
	hud.minimap.jump.connect(func(w: Vector2) -> void:
		cam.position = w
		cam.clamp_view())

	# Regimentene du starter med står foran borgen, mot øst
	var regs_list: Array = st.get("regiments", [])
	var half := t.keep_rect.size.x * 0.5 * Terrain.TILE
	for m in regs_list.size():
		var at := t.keep_center + Vector2(half + Terrain.TILE * 5.0, (m - (regs_list.size() - 1) * 0.5) * 80.0)
		regs.create(str(regs_list[m]), at, Vector2.RIGHT)
	_n_dmg0.resize(eng.dmg_src.size())
	_n_kinds.resize(eng.kind_count)

	if Session.autotest:
		cam.input_enabled = false
		_autotest_setup()
		if Session.shot_dir != "":
			_shot_run()
	_enter_prepare()


func _hud_info() -> Dictionary:
	var pieces: Array = []
	for m in PIECE_TOOLS.size():
		var k: int = PIECE_TOOLS[m]
		var d := Terrain.piece_def(k)
		pieces.append({"tool": k, "label": Terrain.piece_label(k), "key": PIECE_KEY_NAMES[m],
			"timber": int(d.get("cost_timber", 0)), "stone": int(d.get("cost_stone", 0))})
	var trs: Array = []
	for d in traps.def_count:
		var c := _cost(BattleHud.TOOL_TRAP + d)
		trs.append({"tool": BattleHud.TOOL_TRAP + d, "label": traps.d_label[d], "timber": c.x, "stone": c.y})
	return {"pieces": pieces, "traps": trs, "recruits": Regiments.defs()}


# ------------------------------------------------------------------ faser

func _enter_prepare() -> void:
	phase = Phase.PREPARE
	hud.hide_panel()
	if night == 0:
		hud.show_message("Night 1 of %d approaches. Build defences, lay traps and place your regiments." % nights, 6.0)
	else:
		hud.show_message("Night %d of %d approaches." % [night + 1, nights], 4.0)


func _start_night() -> void:
	if phase != Phase.PREPARE:
		return
	_flush_fields()
	night += 1
	var curve := MapData.curve_night(night, nights, base_nights)
	_plan = WavePlan.plan(eng, wave_id, curve)
	_to_spawn = int(_plan["count"])
	_spawned = 0
	_spawn_acc = 0.0
	_spawn_rate = float(_to_spawn) / maxf(float(_plan["seconds"]), 1.0)
	_active.clear()
	for m in t.spawns.size():
		if float(t.spawn_from[m]) <= curve + 0.01:
			_active.append(m)
	if _active.is_empty() and not t.spawns.is_empty():
		_active.append(0)
	_night_time = 0.0
	_last_spawn = 0.0
	_fled = 0
	_peak = 0
	_n_kills0 = eng.kills
	_n_lost0 = _soldiers_lost()
	_n_silver = 0
	_n_keep0 = keep_hp
	_n_walls0 = t.walls_broken
	_n_reach0 = eng.reached
	_n_trapk0 = traps.kills
	_n_dmg0 = eng.dmg_src.duplicate()
	_n_kinds.fill(0)
	_ms_sum = 0.0
	_ms_n = 0
	_ms_peak = 0.0
	tool = BattleHud.TOOL_NONE
	phase = Phase.NIGHT
	var tw := create_tween()
	tw.tween_property(_modulate, "color", NIGHT_COLOR, 2.0)
	var routes := "one route" if _active.size() == 1 else "%d routes" % _active.size()
	var new_route := ""
	for m in _active:
		if int(t.spawn_from[m]) == night and night > 1:
			new_route = " A new route has opened!"
	hud.show_message("Night %d falls. The Gloam comes by %s.%s" % [night, routes, new_route], 4.0)


func _night_spawn(dt: float) -> void:
	if _spawned >= _to_spawn or _active.is_empty():
		return
	_spawn_acc += _spawn_rate * dt
	while _spawn_acc >= 1.0 and _spawned < _to_spawn:
		if eng.count >= UNIT_CAP:
			_spawn_acc = 1.0
			return           # fullt: vent til noen er drept
		_spawn_acc -= 1.0
		var k := WavePlan.pick_kind(_plan, _rng)
		if k < 0:
			_spawned = _to_spawn
			return
		var r: Rect2i = t.spawns[_active[_rng.randi() % _active.size()]]
		var q := Vector2(_rng.randf_range(r.position.x + 0.2, r.end.x - 0.2), _rng.randf_range(r.position.y + 0.2, r.end.y - 0.2)) * Terrain.TILE
		if eng.spawn(k, q, float(_plan["hp_mult"])) >= 0:
			_n_kinds[k] += 1
		_spawned += 1
		_last_spawn = _night_time


func _soldiers_lost() -> int:
	var n := 0
	for k in eng.kind_count:
		if eng.k_team[k] == 0:
			n += eng.kills_kind[k]
	return n


func _end_night() -> void:
	var dawn: Dictionary = map.get("dawn", {})
	var gain_s := int(dawn.get("silver", 120)) + int(dawn.get("silver_per_night", 20)) * night
	var gain_t := int(dawn.get("timber", 150)) + int(dawn.get("timber_per_night", 25)) * night
	var gain_st := int(dawn.get("stone", 80)) + int(dawn.get("stone_per_night", 15)) * night
	var kills := eng.kills - _n_kills0
	var lost_men := _soldiers_lost() - _n_lost0
	# Daggry: feller og murer som står reparert, pilene borte, regimentene fylt opp
	traps.repair_all()
	for c in t.cells:
		if t.wall[c] > 0.0 and t.wall[c] < t.wall_max[c]:
			t.wall[c] = t.wall_max[c]
	t.wall_hp_version += 1
	towers.clear_arrows()
	var lost_regs := regs.reinforce()
	_prune_selection()
	var tw := create_tween()
	tw.tween_property(_modulate, "color", DAY_COLOR, 2.0)
	if Session.autotest:
		_autotest_report(kills, lost_men, lost_regs)
	if night >= nights:
		phase = Phase.WON
		hud.show_panel("Victory", "%s held through all %d nights.\nThe Gloam pulls back, for now." % [map.get("name", "The keep"), nights],
			[["Play again", "retry"], ["Main menu", "menu"]])
		return
	silver += gain_s
	timber += gain_t
	stone += gain_st
	phase = Phase.DAWN
	var body := "Night %d of %d survived.\n\nCreatures slain: %d   Soldiers lost: %d\nSilver from kills: %d\n\nDawn brings +%d silver, +%d timber and +%d stone.\nTraps and walls are repaired, your regiments are reinforced." % [
		night, nights, kills, lost_men, _n_silver, gain_s, gain_t, gain_st]
	if _fled > 0:
		body += "\n%d creatures fled at first light." % _fled
	if not lost_regs.is_empty():
		body += "\nLost for good: " + ", ".join(lost_regs)
	hud.show_panel("Dawn", body, [["Continue", "continue"]])


func _lose() -> void:
	phase = Phase.LOST
	keep_hp = 0.0
	if Session.autotest:
		_autotest_report(eng.kills - _n_kills0, _soldiers_lost() - _n_lost0, PackedStringArray())
	hud.show_panel("The keep has fallen", "The Gloam took %s on night %d of %d." % [map.get("name", "the keep"), night, nights],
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

func _sim_step(dt: float) -> void:
	if phase == Phase.NIGHT:
		_night_time += dt
		_night_spawn(dt)
	eng.step(dt)
	towers.step(dt)
	traps.step(dt)


func _process(delta: float) -> void:
	if not paused and (phase == Phase.PREPARE or phase == Phase.NIGHT):
		var game_dt := minf(delta, STEP_MAX) * speed
		if Session.autotest:
			game_dt = STEP_MAX * speed
		var steps := maxi(1, ceili(game_dt / STEP_MAX - 0.001))
		var sdt := game_dt / steps
		var t0 := Time.get_ticks_usec()
		for s in steps:
			_sim_step(sdt)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0 / steps
		_logic_ms = lerpf(_logic_ms, ms, 0.05)
		if phase == Phase.NIGHT:
			_ms_sum += ms
			_ms_n += 1
			_ms_peak = maxf(_ms_peak, ms)
			_peak = maxi(_peak, eng.team_count(1))
		_collect()
		if phase == Phase.NIGHT:
			_check_night_end()
	_update_fields()
	regs.update()
	if Session.autotest:
		_autotest_tick()
	_unit_mm.visible_instance_count = eng.n_hi
	_unit_mm.buffer = eng.ubuf
	_arrow_mm.visible_instance_count = towers.pr_count
	_arrow_mm.buffer = towers.pbuf
	_overlay.queue_redraw()
	var vs := get_viewport_rect().size / cam.zoom.x
	hud.minimap.view_rect = Rect2(cam.position - vs * 0.5, vs)
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.15
		_update_hud()


# Sølv fra drap og flerdrap, skade på borgen.
func _collect() -> void:
	var s := int(eng.silver_earned)
	if s > 0:
		eng.silver_earned -= s
		silver += s
		_n_silver += s
	var ts := int(traps.silver_bonus) - _trap_silver_seen
	if ts > 0:
		_trap_silver_seen += ts
		silver += ts
		_n_silver += ts
	var kd := eng.keep_damage - _keep_seen
	if kd > 0.0:
		_keep_seen = eng.keep_damage
		keep_hp -= kd


func _check_night_end() -> void:
	if keep_hp <= 0.0:
		_lose()
		return
	if _spawned < _to_spawn:
		return
	if eng.team_count(1) == 0:
		_end_night()
		return
	# Lenge etter siste ankomst (horden står fast foran en stengt borg uten murbrytere): de flykter ved daggry
	if _night_time - _last_spawn > GameData.num("waves", wave_id, "dawn_after", 180.0):
		_fled = eng.team_count(1)
		eng.clear_team(1)
		_end_night()


# Bit bygget: full ombygging i bakgrunnen, litt per bilde. Bit som forsvant: bare lokalt rundt hullet.
func _update_fields() -> void:
	if t.walls_changed and not _left_down:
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
		if walkers.building:
			walkers.request_build()
		if breakers.building:
			breakers.request_build()
	if walkers.busy():
		walkers.update_step(FIELD_BUDGET)
	if breakers.busy():
		breakers.update_step(FIELD_BUDGET)
	walkers.step_build(BUILD_MS)
	breakers.step_build(BUILD_MS)
	if walkers.needs_full and not walkers.building:
		walkers.request_build()


# Natta starter: alle veikart ferdige først.
func _flush_fields() -> void:
	if t.walls_changed:
		t.walls_changed = false
		t.opened.clear()
		walkers.request_build()
		breakers.request_build()
		eng.evict_from(t.placed)
		t.placed.clear()
	for guard in 1000:
		if not walkers.building and not breakers.building and not walkers.busy() and not breakers.busy():
			break
		walkers.step_build(1.0e9)
		breakers.step_build(1.0e9)
		if walkers.busy():
			walkers.update_step(1 << 30)
		if breakers.busy():
			breakers.update_step(1 << 30)


func _update_hud() -> void:
	var ph := ""
	var horde := ""
	match phase:
		Phase.PREPARE:
			ph = "Night %d of %d - Prepare" % [night + 1, nights]
			horde = "Regiments %d (%d soldiers)" % [regs.count(), regs.soldiers()]
			if tool >= BattleHud.TOOL_TRAP:
				horde += "    Trap faces %s (E to turn)" % DIR_NAMES[trap_dir]
		Phase.NIGHT:
			ph = "Night %d of %d" % [night, nights]
			horde = "Horde: %d on the field, %d still coming" % [eng.team_count(1), _to_spawn - _spawned]
		Phase.DAWN:
			ph = "Dawn after night %d" % night
		Phase.WON:
			ph = "Victory"
		Phase.LOST:
			ph = "Defeat"
	if paused:
		ph += "  (PAUSED)"
	hud.set_status({
		"phase": ph, "silver": silver, "timber": timber, "stone": stone,
		"keep": ceili(maxf(keep_hp, 0.0)), "keep_max": int(keep_max), "horde": horde,
		"speed": speed, "paused": paused, "can_build": phase == Phase.PREPARE, "tool": tool,
		"selection": _selection_text(),
	})


func _selection_text() -> String:
	if selected.is_empty():
		return ""
	if selected.size() == 1:
		var ri := selected[0]
		var s := "#%d %s %d/%d" % [ri + 1, regs.label(ri), regs.r_alive[ri], regs.r_size[ri]]
		if regs.r_hold[ri] == 1:
			s += "  HOLD"
		if regs.r_wall[ri] == 1:
			s += "  on the wall"
		return s
	var n := 0
	for ri in selected:
		n += regs.r_alive[ri]
	return "%d regiments selected (%d soldiers)" % [selected.size(), n]


func _prune_selection() -> void:
	var keep: Array[int] = []
	for ri in selected:
		if regs.r_used[ri] == 1:
			keep.append(ri)
	selected = keep
	regs.set_selected(selected)


# ------------------------------------------------------------------ bygging

## Pris (tømmer, stein) for et verktøy: byggebit eller felle.
func _cost(tl: int) -> Vector2i:
	if tl >= BattleHud.TOOL_TRAP:
		var d := GameData.flat("traps", traps.d_id[tl - BattleHud.TOOL_TRAP])
		return Vector2i(int(d.get("cost_timber", 0)), int(d.get("cost_stone", 0)))
	if tl > 0:
		var p := Terrain.piece_def(tl)
		return Vector2i(int(p.get("cost_timber", 0)), int(p.get("cost_stone", 0)))
	return Vector2i.ZERO


func _afford(c: Vector2i) -> bool:
	return timber >= c.x and stone >= c.y


func _pay(c: Vector2i, sign_v: int) -> void:
	timber -= c.x * sign_v
	stone -= c.y * sign_v


func _set_tool(tl: int) -> void:
	if phase != Phase.PREPARE:
		hud.show_message("You can only build before night falls.", 2.0)
		return
	tool = BattleHud.TOOL_NONE if tool == tl else tl


## Bygger en bit med øvre venstre rute c (betaler). Returnerer true hvis den ble bygget.
func place_piece(kind: int, c: int) -> bool:
	var cost := _cost(kind)
	if not _afford(cost) or t.can_place(kind, c) < 0:
		return false
	if not t.place_piece(kind, c):
		return false
	_pay(cost, 1)
	_built[c] = night
	return true


func place_trap(d: int, c: int, dirn: int) -> bool:
	var cost := _cost(BattleHud.TOOL_TRAP + d)
	if not _afford(cost):
		return false
	var i := traps.place(d, c, dirn)
	if i < 0:
		return false
	_pay(cost, 1)
	_trap_built[i] = night
	return true


# Riv det som står i ruten (felle først). Full pris tilbake for det som ble bygget i denne forberedelsen.
func _demolish(c: int) -> void:
	if c < 0 or c >= t.cells:
		return
	var late := GameData.num("pieces", "_rules", "refund_late", 0.5)
	var tr := traps.cell_trap[c]
	if tr < 0:
		tr = traps.wall_trap[c]
	if tr >= 0:
		var cost := _cost(BattleHud.TOOL_TRAP + traps.tr_def[tr])
		var f := 1.0 if int(_trap_built.get(tr, -1)) == night else late
		traps.remove(tr)
		_trap_built.erase(tr)
		_refund(cost, f)
		return
	var kind := t.piece[c]
	if kind == Terrain.P_NONE:
		return
	var a := t.tower_at[c] if kind == Terrain.P_TOWER else c
	var f2 := 1.0 if int(_built.get(a, -1)) == night else late
	_built.erase(a)
	t.remove_piece(c)
	_refund(_cost(kind), f2)


func _refund(cost: Vector2i, f: float) -> void:
	timber += int(round(cost.x * f))
	stone += int(round(cost.y * f))


func _apply_tool(a: Vector2, b: Vector2) -> void:
	if phase != Phase.PREPARE:
		return
	var ca := t.cell_at(a)
	var cb := t.cell_at(b)
	if tool == BattleHud.TOOL_DEMOLISH:
		for c in _line_cells(ca, cb):
			_demolish(c)
		return
	if tool >= BattleHud.TOOL_TRAP:
		var d := tool - BattleHud.TOOL_TRAP
		if not place_trap(d, _trap_anchor(d, b), trap_dir):
			hud.show_message("Not enough timber or stone." if not _afford(_cost(tool)) else "A trap can't go there.", 2.0)
		return
	if tool == Terrain.P_PALISADE or tool == Terrain.P_STONE:
		var short := false
		for c in _line_cells(ca, cb):
			if t.can_place(tool, c) < 0:
				continue
			if not _afford(_cost(tool)):
				short = true
				break
			place_piece(tool, c)
		if short:
			hud.show_message("Not enough timber or stone.", 2.0)
		return
	var anchor := _piece_anchor(tool, b)
	if not place_piece(tool, anchor):
		if not _afford(_cost(tool)):
			hud.show_message("Not enough timber or stone.", 2.0)
		elif tool == Terrain.P_STAIRS:
			hud.show_message("Stairs go next to a stone wall, tower or cliff one level up.", 2.5)
		else:
			hud.show_message("Can't build there.", 2.0)


# Tårn (2x2) og store feller legges med musa omtrent midt på.
func _piece_anchor(kind: int, wp: Vector2) -> int:
	if Terrain.piece_size(kind) == 2:
		return t.cell_at(wp - Vector2(Terrain.TILE, Terrain.TILE) * 0.5)
	return t.cell_at(wp)


func _trap_anchor(d: int, wp: Vector2) -> int:
	if traps.d_size[d] == 2 and traps.d_wall[d] == 0:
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


# ------------------------------------------------------------------ regimenter

func _recruit(def_id: String) -> void:
	if phase != Phase.PREPARE:
		return
	var cost := int(GameData.num("soldiers", def_id, "cost_silver", 100.0))
	if silver < cost:
		hud.show_message("Not enough silver.", 2.0)
		return
	var cnt := regs.count()
	var half := t.keep_rect.size.x * 0.5 * Terrain.TILE
	var at := t.keep_center + Vector2(half + Terrain.TILE * (3.0 + (cnt % 3) * 3.0), (float(cnt % 5) - 2.0) * 60.0)
	var ri := regs.create(def_id, at, Vector2.RIGHT)
	if ri < 0:
		hud.show_message("No room for more regiments.", 2.0)
		return
	silver -= cost
	selected = [ri]
	regs.set_selected(selected)
	hud.show_message("%s recruited (#%d). Right click to place them." % [regs.label(ri), ri + 1], 3.0)


func _order(o: String) -> void:
	_prune_selection()
	if selected.is_empty():
		hud.show_message("Select a regiment first.", 2.0)
		return
	match o:
		"hold":
			for ri in selected:
				regs.toggle_hold(ri)
			hud.show_message("Holding the line." if regs.r_hold[selected[0]] == 1 else "Released: free to engage.", 2.0)
		"fall_back":
			if regs.fall_back(selected) == 0:
				hud.show_message("They can't get back to the keep.", 2.0)
		"wall":
			if regs.man_nearest_wall(selected, phase == Phase.PREPARE) == 0:
				hud.show_message("No wall walk they can reach. Build a stone wall with stairs up to it.", 3.0)


func _select_number(n: int, add: bool) -> void:
	var ri := n - 1
	if ri < 0 or ri >= Regiments.MAX_REG or regs.r_used[ri] == 0:
		return
	if add:
		if selected.has(ri):
			selected.erase(ri)
		else:
			selected.append(ri)
	else:
		if selected.size() == 1 and selected[0] == ri:
			cam.position = regs.r_center[ri]     # trykk to ganger: kameraet til regimentet
			cam.clamp_view()
		selected = [ri]
	regs.set_selected(selected)


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_left_down = true
				_drag_from = get_global_mouse_position()
				_drag_from_screen = mb.position
			elif _left_down:
				_left_down = false
				_left_release(get_global_mouse_position(), mb.position, mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_right_click(get_global_mouse_position())
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var pi := PIECE_KEYS.find(key.keycode)
	if pi >= 0:
		_set_tool(PIECE_TOOLS[pi])
		return
	if key.keycode >= KEY_1 and key.keycode <= KEY_9:
		_select_number(key.keycode - KEY_0, key.shift_pressed)
		return
	match key.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_F1:
			speed = 1
		KEY_F2:
			speed = 2
		KEY_F3:
			speed = 3
		KEY_ENTER, KEY_KP_ENTER:
			_start_night()
		KEY_T:
			if phase == Phase.PREPARE and traps.def_count > 0:
				if tool < BattleHud.TOOL_TRAP:
					tool = BattleHud.TOOL_TRAP
				else:
					var d := tool - BattleHud.TOOL_TRAP
					d = (d + (traps.def_count - 1 if key.shift_pressed else 1)) % traps.def_count
					tool = BattleHud.TOOL_TRAP + d
		KEY_E:
			trap_dir = (trap_dir + 1) % 4
		KEY_Q:
			_set_tool(BattleHud.TOOL_DEMOLISH)
		KEY_H:
			_order("hold")
		KEY_F:
			_order("fall_back")
		KEY_M:
			_order("wall")
		KEY_ESCAPE:
			if tool != BattleHud.TOOL_NONE:
				tool = BattleHud.TOOL_NONE
			elif not selected.is_empty():
				selected.clear()
				regs.set_selected(selected)
			elif phase == Phase.PREPARE or phase == Phase.NIGHT:
				if hud.panel_open():
					paused = false
					hud.hide_panel()
				else:
					paused = true
					hud.show_panel("Paused", "", [["Resume", "resume"], ["Main menu", "menu"]])


func _left_release(wp: Vector2, screen: Vector2, shift: bool) -> void:
	if phase != Phase.PREPARE and phase != Phase.NIGHT:
		return
	if tool != BattleHud.TOOL_NONE:
		_apply_tool(_drag_from, wp)
		return
	if _drag_from_screen.distance_to(screen) > 8.0:
		# Dra en boks for å velge flere regimenter
		var r := Rect2(_drag_from, Vector2.ZERO).expand(wp)
		if not shift:
			selected.clear()
		for ri in Regiments.MAX_REG:
			if regs.r_used[ri] == 1 and r.has_point(regs.r_center[ri]) and not selected.has(ri):
				selected.append(ri)
	else:
		var ri := regs.regiment_at(wp)
		if ri >= 0:
			if shift:
				if selected.has(ri):
					selected.erase(ri)
				else:
					selected.append(ri)
			else:
				selected = [ri]
		else:
			var c := t.cell_at(wp)
			if t.piece[c] == Terrain.P_GATE:
				t.toggle_gate(c)
				hud.show_message("Gate opened: the horde can pass too." if t.gate_open[c] == 1 else "Gate closed. Your soldiers can still pass.", 2.5)
			elif not shift:
				selected.clear()
	regs.set_selected(selected)


func _right_click(wp: Vector2) -> void:
	if tool != BattleHud.TOOL_NONE:
		tool = BattleHud.TOOL_NONE
		return
	_prune_selection()
	if selected.is_empty() or (phase != Phase.PREPARE and phase != Phase.NIGHT):
		return
	var ok := regs.order_group(selected, wp, phase == Phase.PREPARE)
	if ok == 0:
		if regs.is_wall_walk(t.cell_at(wp)):
			hud.show_message("They can't get up there. Build stairs up to the wall.", 2.5)
		else:
			hud.show_message("They can't get there.", 2.0)


# ------------------------------------------------------------------ tegning

func _draw_overlay() -> void:
	var font := ThemeDB.fallback_font
	# Borgens hp
	var kr := Rect2(Vector2(t.keep_rect.position) * Terrain.TILE, Vector2(t.keep_rect.size) * Terrain.TILE)
	var kf := clampf(keep_hp / maxf(keep_max, 1.0), 0.0, 1.0)
	_overlay.draw_rect(Rect2(kr.position + Vector2(0, -14), Vector2(kr.size.x, 7)), Color(0.15, 0.05, 0.05))
	_overlay.draw_rect(Rect2(kr.position + Vector2(0, -14), Vector2(kr.size.x * kf, 7)), Color(0.9, 0.3, 0.2))
	# Regimentene: flagg med nummer og antall, valgt = ring, linje til målet og retning
	for ri in Regiments.MAX_REG:
		if regs.r_used[ri] == 0:
			continue
		var sel := regs.r_sel[ri] == 1
		var col: Color = eng.k_color[regs.r_kind[ri]]
		var c := regs.r_center[ri]
		if sel:
			var g := regs.r_goal[ri]
			if c.distance_to(g) > 10.0:
				_overlay.draw_line(c, g, Color(1, 1, 1, 0.3), 1.0)
			_overlay.draw_circle(g, 3.0, Color(1, 1, 1, 0.6))
			var f := regs.r_face[ri]
			_overlay.draw_line(g, g + f * 16.0, Color(1, 1, 1, 0.7), 1.5)
			_overlay.draw_arc(c, 26.0, 0.0, TAU, 32, Color(1, 1, 1, 0.65), 1.5)
		_overlay.draw_line(c + Vector2(0, -4), c + Vector2(0, -30), Color(0.25, 0.18, 0.1), 2.0)
		var fr := Rect2(c + Vector2(1, -30), Vector2(18, 11))
		_overlay.draw_rect(fr, col.lerp(Color.WHITE, 0.35) if sel else col.darkened(0.15))
		_overlay.draw_string(font, fr.position + Vector2(2, 9), str(ri + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.05, 0.05, 0.05))
		var info := "%d" % regs.r_alive[ri]
		if regs.r_hold[ri] == 1:
			info += " H"
		_overlay.draw_string(font, c + Vector2(-14, -33), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.85))
	# Byggeverktøy
	if phase == Phase.PREPARE and tool != BattleHud.TOOL_NONE:
		_draw_tool_preview(font)
	elif _left_down and _drag_from_screen.distance_to(get_viewport().get_mouse_position()) > 8.0:
		var r := Rect2(_drag_from, Vector2.ZERO).expand(get_global_mouse_position())
		_overlay.draw_rect(r, Color(1, 1, 1, 0.08))
		_overlay.draw_rect(r, Color(1, 1, 1, 0.6), false, 1.0)


func _draw_tool_preview(font: Font) -> void:
	var ok_col := Color(0.4, 1.0, 0.5, 0.45)
	var bad_col := Color(1.0, 0.3, 0.25, 0.45)
	var mp := get_global_mouse_position()
	var mc := t.cell_at(mp)
	var cost_txt := ""
	if tool == BattleHud.TOOL_DEMOLISH:
		var from := t.cell_at(_drag_from) if _left_down else mc
		for q in _line_cells(from, mc):
			var has := t.piece[q] != Terrain.P_NONE or traps.cell_trap[q] >= 0 or traps.wall_trap[q] >= 0
			_overlay.draw_rect(Rect2(Vector2(q % t.gw, q / t.gw) * Terrain.TILE, Vector2.ONE * Terrain.TILE), Color(1, 0.3, 0.2, 0.45 if has else 0.12))
		return
	if tool >= BattleHud.TOOL_TRAP:
		var d := tool - BattleHud.TOOL_TRAP
		trap_view.draw_preview(_overlay, d, _trap_anchor(d, mp), trap_dir)
		var c := _cost(tool)
		cost_txt = "%s  %dt %ds" % [traps.d_label[d], c.x, c.y]
	elif (tool == Terrain.P_PALISADE or tool == Terrain.P_STONE) and _left_down:
		var spend := Vector2i.ZERO
		var cost := _cost(tool)
		for q in _line_cells(t.cell_at(_drag_from), mc):
			var good := t.can_place(tool, q) >= 0 and timber >= spend.x + cost.x and stone >= spend.y + cost.y
			if good:
				spend += cost
			_overlay.draw_rect(Rect2(Vector2(q % t.gw, q / t.gw) * Terrain.TILE, Vector2.ONE * Terrain.TILE), ok_col if good else bad_col)
		cost_txt = "%dt %ds" % [spend.x, spend.y]
	else:
		var a := _piece_anchor(tool, mp)
		var size := Terrain.piece_size(tool)
		var dirn := t.can_place(tool, a)
		var good := dirn >= 0 and _afford(_cost(tool))
		var r := Rect2(Vector2(a % t.gw, a / t.gw) * Terrain.TILE, Vector2.ONE * Terrain.TILE * size)
		_overlay.draw_rect(r, ok_col if good else bad_col)
		if tool == Terrain.P_STAIRS and dirn >= 0:
			var cc := r.get_center()
			var dv := Vector2(Terrain.DX[dirn], Terrain.DY[dirn])
			_overlay.draw_line(cc - dv * 8.0, cc + dv * 8.0, Color.WHITE, 2.0)
			_overlay.draw_circle(cc + dv * 8.0, 3.0, Color.WHITE)
		if tool == Terrain.P_TOWER and dirn >= 0:
			_overlay.draw_arc(r.get_center(), towers.range_for(2), 0.0, TAU, 64, Color(1, 1, 1, 0.35), 2.0)
		var c2 := _cost(tool)
		cost_txt = "%dt %ds" % [c2.x, c2.y]
	_overlay.draw_string(font, mp + Vector2(14, -6), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 0.8))


# ------------------------------------------------------------------ autotest

# Testmodus (--autotest): spiller et enkelt forsvar gjennom alle nettene på 3x og skriver én NIGHT-linje per natt.
# Forsvaret: steinmur med trapper og to tårn over toppen av østrampen, palisader over nord- og sørrampen
# (borgen er stengt helt inne), piggfelter, tjære og ildrist nedenfor rampene, bueskyttere på muren og tårnene,
# spydmenn innenfor palisadene. Hvert daggry: bygg opp igjen det som er knust, flere feller, flere regimenter.
const _AT_PIECES := [
	# [bit, x, y] i prioritert rekkefølge
	[Terrain.P_STONE, 35, 46], [Terrain.P_STONE, 35, 47], [Terrain.P_STONE, 35, 48], [Terrain.P_STONE, 35, 49],
	[Terrain.P_STONE, 35, 50], [Terrain.P_STONE, 35, 51], [Terrain.P_STONE, 35, 52], [Terrain.P_STONE, 35, 53],
	[Terrain.P_STAIRS, 34, 47], [Terrain.P_STAIRS, 34, 52],
	[Terrain.P_PALISADE, 16, 28], [Terrain.P_PALISADE, 17, 28], [Terrain.P_PALISADE, 18, 28],
	[Terrain.P_PALISADE, 19, 28], [Terrain.P_PALISADE, 20, 28], [Terrain.P_PALISADE, 21, 28],
	[Terrain.P_PALISADE, 16, 71], [Terrain.P_PALISADE, 17, 71], [Terrain.P_PALISADE, 18, 71],
	[Terrain.P_PALISADE, 19, 71], [Terrain.P_PALISADE, 20, 71], [Terrain.P_PALISADE, 21, 71],
	[Terrain.P_STONE, 35, 45], [Terrain.P_STONE, 35, 54],
	[Terrain.P_TOWER, 34, 43], [Terrain.P_TOWER, 34, 55],
]
const _AT_TRAPS := [
	# [felle-id, x, y, retning]
	["spike_field", 40, 47, 0], ["spike_field", 40, 49, 0], ["spike_field", 40, 51, 0], ["spike_field", 40, 53, 0],
	["spike_field", 24, 24, 0], ["spike_field", 24, 26, 0], ["spike_field", 24, 74, 0], ["spike_field", 24, 76, 0],
	["tar_pool", 42, 48, 0], ["fire_grate", 42, 51, 0],
	["tar_pool", 26, 24, 0], ["fire_grate", 28, 25, 0], ["tar_pool", 26, 74, 0], ["fire_grate", 28, 75, 0],
	["spike_field", 41, 46, 0], ["spike_field", 41, 50, 0], ["spike_field", 41, 52, 0],
	["bear_trap", 44, 49, 0], ["bear_trap", 30, 25, 0], ["bear_trap", 30, 75, 0],
]
# Hvor regimentene står: bueskyttere bemanner muren og tårnene (startrute), spydmenn innenfor palisadene
const _AT_WALLS := [[35, 49], [34, 43], [34, 55], [18, 28], [18, 71], [35, 46], [35, 53]]
# Når det er nok stein: palisadene over nord- og sørrampen byttes til steinmur med trapper (bueskyttere kan stå der)
const _AT_UPGRADE := [[28, 29], [71, 70]]   # [murrad, trapperad]
const _AT_SPEARS := [[18, 31, 0, -1], [18, 68, 0, 1], [31, 49, 1, 0], [18, 34, 0, -1], [18, 65, 0, 1]]


func _autotest_setup() -> void:
	print("AUTOTEST: map %s, %d nights (%s), testing %d, start silver %d timber %d stone %d" % [
		map.get("name", "?"), nights, Session.length_id, Session.autotest_nights, silver, timber, stone])
	speed = 3


func _autotest_build() -> void:
	for p in _AT_PIECES:
		var c: int = int(p[2]) * t.gw + int(p[1])
		if t.piece[c] == Terrain.P_NONE:
			place_piece(int(p[0]), c)
	var wall_cost := _cost(Terrain.P_STONE)
	for u in _AT_UPGRADE:
		var wy: int = u[0]
		var sy: int = u[1]
		if t.piece[wy * t.gw + 18] == Terrain.P_STONE or stone < wall_cost.y * 6 + _cost(Terrain.P_STAIRS).y * 2:
			continue
		for x in range(16, 22):
			var c := wy * t.gw + x
			if t.piece[c] == Terrain.P_PALISADE:
				_demolish(c)
			place_piece(Terrain.P_STONE, c)
		place_piece(Terrain.P_STAIRS, sy * t.gw + 17)
		place_piece(Terrain.P_STAIRS, sy * t.gw + 20)
	for tr in _AT_TRAPS:
		var d := traps.def_index(str(tr[0]))
		var c: int = int(tr[2]) * t.gw + int(tr[1])
		if d >= 0 and traps.cell_trap[c] < 0:
			place_trap(d, c, int(tr[3]))
	# Rekrutter: to bueskyttere for hver spydmann
	var n_arch := 0
	var n_spear := 0
	for ri in Regiments.MAX_REG:
		if regs.r_used[ri] == 1:
			if regs.r_def[ri] == "archer":
				n_arch += 1
			else:
				n_spear += 1
	while regs.count() < 18:
		var want := "archer" if n_arch < n_spear * 2 else "spearman"
		var cost := int(GameData.num("soldiers", want, "cost_silver", 100.0))
		if silver < cost:
			break
		_recruit(want)
		if want == "archer":
			n_arch += 1
		else:
			n_spear += 1
	# Plassering
	var taken := {}
	var wi := 0
	var si := 0
	for ri in Regiments.MAX_REG:
		if regs.r_used[ri] == 0:
			continue
		if regs.r_def[ri] == "archer":
			var w: Array = _AT_WALLS[wi % _AT_WALLS.size()]
			wi += 1
			if not regs.man_wall(ri, int(w[1]) * t.gw + int(w[0]), taken, true):
				print("  autotest: archers #%d found no wall" % (ri + 1))
		else:
			var s: Array = _AT_SPEARS[si % _AT_SPEARS.size()]
			si += 1
			regs.order_move(ri, (Vector2(float(s[0]), float(s[1])) + Vector2(0.5, 0.5)) * Terrain.TILE, Vector2(float(s[2]), float(s[3])), true)
	selected.clear()
	regs.set_selected(selected)


func _autotest_tick() -> void:
	if Session.shot_dir != "":
		return  # skjermbildene styres av _shot_run
	match phase:
		Phase.PREPARE:
			if night >= Session.autotest_nights:
				print("AUTOTEST DONE: survived %d nights, keep %d / %d, regiments %d" % [night, ceili(keep_hp), int(keep_max), regs.count()])
				get_tree().quit(0)
				return
			_autotest_build()
			_start_night()
		Phase.DAWN:
			_on_panel("continue")
		Phase.WON, Phase.LOST:
			print("AUTOTEST END: %s on night %d of %d" % ["VICTORY" if phase == Phase.WON else "DEFEAT", night, nights])
			get_tree().quit(0 if phase == Phase.WON else 2)
		Phase.NIGHT:
			if _night_time > 1200.0:
				print("AUTOTEST STUCK: night %d still has %d horde after 1200 s" % [night, eng.team_count(1)])
				get_tree().quit(1)


func _autotest_report(kills: int, lost_men: int, lost_regs: PackedStringArray) -> void:
	var mix: Array[String] = []
	for k in eng.kind_count:
		if eng.k_team[k] == 1 and _n_kinds[k] > 0:
			mix.append("%s %d" % [eng.k_label[k], _n_kinds[k]])
	var dmg: Array[String] = []
	var total := 0.0
	for s in 3:
		total += eng.dmg_src[s] - _n_dmg0[s]
	for s in 3:
		dmg.append("%s %d%%" % [UnitEngine.SRC_NAMES[s], roundi(100.0 * (eng.dmg_src[s] - _n_dmg0[s]) / maxf(total, 1.0))])
	print("NIGHT %d/%d: horde %d (%s), peak %d alive, slain %d, fled %d | damage: %s | trap kills %d | soldiers lost %d, regiments %d%s | keep %d/%d (-%d, %d reached it) | walls broken %d | %.0f s | logic avg %.2f ms peak %.1f ms" % [
		night, nights, _to_spawn, ", ".join(mix), _peak, kills, _fled, ", ".join(dmg), traps.kills - _n_trapk0,
		lost_men, regs.count(), (" (lost: " + ", ".join(lost_regs) + ")") if not lost_regs.is_empty() else "",
		ceili(maxf(keep_hp, 0.0)), int(keep_max), roundi(_n_keep0 - maxf(keep_hp, 0.0)), eng.reached - _n_reach0, t.walls_broken - _n_walls0,
		_night_time, _ms_sum / maxi(_ms_n, 1), _ms_peak])
	print("  resources after night: silver %d timber %d stone %d, traps %d, pieces built %d" % [silver, timber, stone, traps.count, _built.size()])


# --shot=<mappe>: skjermbilder av forberedelse, natt (nær, øst, langt unna), daggry og en senere natt.
func _shot_run() -> void:
	DirAccess.make_dir_recursive_absolute(Session.shot_dir)
	cam.input_enabled = false
	for m in 20:
		await get_tree().process_frame
	_autotest_build()
	_flush_fields()
	selected = [0]
	regs.set_selected(selected)
	cam.look_at_point(Vector2(26, 50) * Terrain.TILE, 0.95)
	await _shot("1_prepare")
	cam.look_at_point(Vector2(36, 49) * Terrain.TILE, 2.0)
	await _shot("1b_wall_close")
	selected.clear()
	regs.set_selected(selected)
	_start_night()
	while phase == Phase.NIGHT and _night_time < 85.0:
		await get_tree().process_frame
	paused = true
	cam.look_at_point(Vector2(38, 49) * Terrain.TILE, 1.2)
	await _shot("2_night_close")
	# Langt øst, borgen utenfor bildet: fanger opp om enhetene blir skjult (culling) når borgen ikke vises
	cam.look_at_point(Vector2(90, 48) * Terrain.TILE, 0.9)
	await _shot("2b_night_east")
	cam.fit_all()
	await _shot("3_night_far")
	paused = false
	while phase == Phase.NIGHT:
		await get_tree().process_frame
	cam.look_at_point(Vector2(30, 50) * Terrain.TILE, 0.8)
	await _shot("4_dawn")
	# En senere natt med flere ruter
	while night < 5 and phase != Phase.LOST and phase != Phase.WON:
		if phase == Phase.DAWN:
			_on_panel("continue")
		elif phase == Phase.PREPARE:
			_autotest_build()
			_start_night()
		await get_tree().process_frame
	while phase == Phase.NIGHT and _night_time < 100.0:
		await get_tree().process_frame
	paused = true
	cam.fit_all()
	await _shot("5_night5_far")
	cam.look_at_point(Vector2(24, 30) * Terrain.TILE, 1.1)
	await _shot("5b_night5_north")
	print("SHOTS: night %d, horde %d, keep %d/%d, regiments %d, logic %.2f ms" % [night, eng.team_count(1), ceili(keep_hp), int(keep_max), regs.count(), _logic_ms])
	print("SHOTS saved to " + Session.shot_dir)
	get_tree().quit(0)


func _shot(file: String) -> void:
	_update_hud()
	for m in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(Session.shot_dir.path_join(file + ".png"))
