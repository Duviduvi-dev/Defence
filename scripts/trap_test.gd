extends Node2D
## Utviklerverktøy for fellene (kjøres med tools/run.ps1, i bakgrunnen, lagrer aldri noe).
## Kart: data/maps/trap_corridor.json, en lang korridor med steinmurer langs begge sider og borgen i vest.
## For hver felle alene og for kombinasjonene i docs/traps.md: bygg fellene, send en bølge med lette, middels og
## tunge fiender gjennom, og skriv én TRAP-linje (drap per vekt, statuser, avfyringer, slitasje igjen).
## Deretter CHECK-linjer som må være sanne, og til slutt fartsprøven: 300 feller og 5000 fiender i dalkartet.
##   tools\run.ps1 trap_test -Headless --autotest        (sjekker + fart)
##   tools\run.ps1 trap_test --shot=<mappe>              (skjermbilde av hver test midt i animasjonen)

const MAP := "res://data/maps/trap_corridor.json"
const PERF_MAP := "res://data/maps/valley_test.json"
const DT := 0.05
const X0 := 8                         # murene langs korridoren går fra x 8 ...
const X1 := 82                        # ... til x 82
const ROW_N := 11                     # nordmuren
const ROW_S := 18                     # sørmuren
const ROWS := [12, 13, 14, 15, 16, 17]   # gulvet i korridoren
const SPAWN_X := 62.0
const CASES := ["spike_field", "spike_worn", "heavy_smash", "pitfall", "swinging_mace", "tar_pool", "fire_grate",
		"snare_net", "arrow_slits", "tipping_board", "bear_trap",
		"combo_tar_fire", "combo_soak_spread", "combo_net_mace", "combo_board_pit", "combo_board_ravine", "combo_bear_mace"]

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

var _unit_mm: MultiMesh
var _arrow_mm: MultiMesh
var _overlay: Node2D
var _queue := PackedInt32Array()      # fiendetyper som skal inn
var _rng := RandomNumberGenerator.new()
var _kind_w := PackedInt32Array([-1, -1, -1])   # én fiendetype per vekt (lett, middels, tung)
var _sent := PackedInt32Array([0, 0, 0])
var _checks: Array[String] = []
var _passed := 0
var _results := {}                    # tilfelle -> {nøkkel: tall}
var _preview_on := false
var _shooting := false


func _ready() -> void:
	_rng.seed = 4242
	_shooting = Session.shot_dir != ""
	t = Terrain.load_map(MAP)
	no_wall = FlowField.new(t, FlowField.Mode.NO_WALL)
	walkers = FlowField.new(t, FlowField.Mode.WALKER)
	breakers = FlowField.new(t, FlowField.Mode.BREAKER)
	no_wall.build()
	walkers.no_wall_dist = no_wall.dist
	eng = UnitEngine.new(t, walkers, breakers)
	towers = Towers.new(t, eng)
	traps = Traps.new(t, eng)
	for k in eng.kind_count:
		if eng.k_team[k] == 1 and _kind_w[eng.k_weight[k]] < 0:
			_kind_w[eng.k_weight[k]] = k
	# Steinmurer langs begge sider av korridoren
	for x in range(X0, X1 + 1):
		t.place_piece(Terrain.P_STONE, ROW_N * t.gw + x)
		t.place_piece(Terrain.P_STONE, ROW_S * t.gw + x)
	_fields_now()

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
	_unit_mm.custom_aabb = world_box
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
	add_child(ami)
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	cam = BattleCamera.new()
	add_child(cam)
	cam.setup(t.world_size)
	cam.make_current()
	cam.input_enabled = false
	_run()


func _process(_delta: float) -> void:
	_unit_mm.visible_instance_count = eng.n_hi
	_unit_mm.buffer = eng.ubuf
	_arrow_mm.visible_instance_count = towers.pr_count
	_arrow_mm.buffer = towers.pbuf
	_overlay.queue_redraw()


# Veikartene ferdig med en gang (testen venter ikke på bilder).
func _fields_now() -> void:
	if t.walls_changed:
		t.walls_changed = false
		t.opened.clear()
		t.placed.clear()
		walkers.build()
		breakers.build()


func _step(dt: float) -> void:
	var n := 0
	while _queue.size() > 0 and n < 1:
		var k := _queue[_queue.size() - 1]
		_queue.resize(_queue.size() - 1)
		var p := Vector2(SPAWN_X + _rng.randf_range(0.0, 5.0), _rng.randf_range(12.2, 17.8)) * Terrain.TILE
		eng.spawn(k, p)
		n += 1
	eng.step(dt)
	towers.step(dt)
	traps.step(dt)


# --- Hele kjøringen ------------------------------------------------------------------

func _run() -> void:
	if _shooting:
		DirAccess.make_dir_recursive_absolute(Session.shot_dir)
		for m in 4:
			await get_tree().process_frame
		await _preview_shot()
	var idx := 0
	for cs in CASES:
		idx += 1
		await _run_case(cs, idx)
	_final_checks()
	if not _shooting:
		_perf()
	print("TRAP DONE %d/%d checks passed" % [_passed, _checks.size()])
	if _shooting:
		print("TRAP SHOTS saved to " + Session.shot_dir)
	get_tree().quit(0)


func _reset() -> void:
	GameData.reset_all()
	eng.sync_data()
	eng.clear()
	eng.reset_stats()
	towers.clear_arrows()
	traps.clear()
	traps.sync_data()
	traps.reset_stats()
	_queue.clear()
	_sent.fill(0)


# Bølge: antall lette, middels og tunge (stokket).
func _wave(light: int, medium: int, heavy: int) -> void:
	var list: Array[int] = []
	var nums := [light, medium, heavy]
	for w in 3:
		if _kind_w[w] < 0:
			continue
		for m in int(nums[w]):
			list.append(_kind_w[w])
		_sent[w] += int(nums[w])
	for m in range(list.size() - 1, 0, -1):
		var o := _rng.randi_range(0, m)
		var tmp := list[m]
		list[m] = list[o]
		list[o] = tmp
	for k in list:
		_queue.append(k)


func _trap(id: String, x: int, y: int, dirn := 0) -> int:
	var d := traps.def_index(id)
	var i := traps.place(d, y * t.gw + x, dirn)
	if i < 0:
		push_error("TRAP TEST: could not place %s at %d,%d" % [id, x, y])
	return i


# En rad feller tvers over korridoren (2x2-feller: hver andre rad).
func _line(id: String, x: int, dirn := 0) -> void:
	var size := traps.d_size[traps.def_index(id)]
	var y := 12
	while y + size - 1 <= 17:
		_trap(id, x, y, dirn)
		y += size


func _wall_traps(id: String, xs_north: Array, xs_south: Array) -> void:
	for x in xs_north:
		_trap(id, int(x), ROW_N, 1)
	for x in xs_south:
		_trap(id, int(x), ROW_S, 3)


func _setup(cs: String) -> float:
	match cs:
		"spike_field":
			_line("spike_field", 45)
			_wave(40, 12, 0)
		"spike_worn":
			GameData.set_value("traps/spike_field/wear", 3.0)
			traps.sync_data()
			_line("spike_field", 45)
			_wave(150, 0, 0)
		"heavy_smash":
			_line("spike_field", 45)
			_wave(0, 0, 8)
		"pitfall":
			_line("pitfall", 45)
			_wave(40, 10, 3)
		"swinging_mace":
			_wall_traps("swinging_mace", [40, 44, 48], [42, 46])
			_wave(40, 12, 2)
		"tar_pool":
			_line("tar_pool", 46)
			_wave(40, 10, 0)
		"fire_grate":
			_line("fire_grate", 45)
			_wave(40, 10, 0)
		"snare_net":
			_line("snare_net", 46)
			_wave(30, 15, 3)
		"arrow_slits":
			_wall_traps("arrow_slits", [36, 40, 44, 48, 52], [38, 42, 46, 54, 58])
			_wave(40, 12, 2)
		"tipping_board":
			_line("tipping_board", 45, 1)
			_wave(30, 10, 3)
		"bear_trap":
			_line("bear_trap", 45)
			_wave(0, 4, 6)
		"combo_tar_fire":
			_line("tar_pool", 47)
			_line("fire_grate", 46)
			_wave(60, 10, 0)
		"combo_soak_spread":
			# Tjære først (blir ikke tent), litt senere en ildrist bare midt i korridoren: ilden sprer seg til tjærete naboer
			_line("tar_pool", 55)
			_trap("fire_grate", 50, 14)
			_trap("fire_grate", 50, 15)
			_wave(80, 0, 0)
		"combo_net_mace":
			_line("snare_net", 44)
			_wall_traps("swinging_mace", [44], [45])
			_wave(40, 15, 0)
		"combo_board_pit":
			for y in [12, 13, 14]:
				_trap("tipping_board", 45, y, 1)
			for y in [15, 16, 17]:
				_trap("pitfall", 45, y)
			_wave(50, 0, 0)
		"combo_board_ravine":
			for y in [12, 13, 14, 15, 16]:
				_trap("tipping_board", 50, y, 1)
				_trap("tipping_board", 51, y, 1)
			_wave(50, 0, 0)
		"combo_bear_mace":
			_line("bear_trap", 44)
			_wall_traps("swinging_mace", [44], [45])
			_wave(0, 0, 6)
	return 120.0


func _run_case(cs: String, idx: int) -> void:
	_reset()
	var max_s := _setup(cs)
	var shot_done := false
	var first_fire := -1.0
	var steps := int(max_s / DT)
	var s := 0
	while s < steps:
		_step(DT)
		s += 1
		if first_fire < 0.0 and _any_fired():
			first_fire = s * DT
		if _shooting and not shot_done and first_fire >= 0.0 and s * DT > first_fire + 3.0 and _interesting():
			cam.look_at_point(Vector2(46.0, 14.5) * Terrain.TILE, 2.3)
			await _shot("%02d_%s" % [idx, cs])
			shot_done = true
		if _queue.is_empty() and eng.team_count(1) == 0:
			break
	if _shooting and not shot_done:
		cam.look_at_point(Vector2(46.0, 14.5) * Terrain.TILE, 2.3)
		await _shot("%02d_%s" % [idx, cs])
	_report(cs, s * DT)


func _any_fired() -> bool:
	for i in traps.n_hi:
		if traps.tr_alive[i] == 1 and traps.tr_fires[i] > 0:
			return true
	return false


# Noe å se på: en felle midt i animasjonen, eller en åpen grav / brennende tjære / nett / lukket kjeft.
func _interesting() -> bool:
	for i in traps.n_hi:
		if traps.tr_alive[i] == 0:
			continue
		var b := traps.d_beh[traps.tr_def[i]]
		var at: float = Traps.ANIM_TIME[b]
		if traps.tr_anim[i] >= at * 0.3 and traps.tr_anim[i] <= at * 0.7:
			return true
		if (b == Traps.B_TAR or b == Traps.B_NET or b == Traps.B_BEAR or b == Traps.B_PIT) and traps.tr_state[i] > 0.5:
			return true
	return false


func _report(cs: String, secs: float) -> void:
	var r := {}
	var kw := PackedInt32Array([0, 0, 0])
	for w in 3:
		if _kind_w[w] >= 0:
			kw[w] = eng.kills_kind[_kind_w[w]]
	var fires := 0
	var max_fires := 0
	var wear_min := 1.0e9
	var wear_max := 0.0
	var n := 0
	for i in traps.n_hi:
		if traps.tr_alive[i] == 1:
			n += 1
			fires += traps.tr_fires[i]
			max_fires = maxi(max_fires, traps.tr_fires[i])
			wear_min = minf(wear_min, traps.tr_wear[i])
			wear_max = maxf(wear_max, traps.tr_wear[i])
	var st: Array[String] = []
	for k in UnitEngine.ST_COUNT:
		var tot := eng.status_total(k)
		if tot > 0:
			st.append("%s %d (L%d M%d H%d)" % [UnitEngine.ST_NAMES[k], tot, eng.status_total(k, 0), eng.status_total(k, 1), eng.status_total(k, 2)])
	r["kills_l"] = kw[0]
	r["kills_m"] = kw[1]
	r["kills_h"] = kw[2]
	r["reached"] = eng.reached
	r["fires"] = fires
	r["max_fires"] = max_fires
	r["traps"] = n
	r["worn"] = traps.worn_out
	r["smashed"] = traps.smashed
	r["trap_kills"] = traps.kills
	r["pit_falls"] = traps.pit_falls
	r["pit_thrown"] = traps.pit_falls_thrown
	r["falls"] = eng.falls
	r["spread"] = eng.burn_spread
	r["tar_lit"] = traps.tar_lit
	r["bear_h"] = traps.bear_bites[2]
	r["multi"] = traps.multi_kills
	r["cool_bad"] = traps.cool_violations
	for k in UnitEngine.ST_COUNT:
		r["st_%d" % k] = eng.status_total(k)
		r["st_%d_h" % k] = eng.status_total(k, 2)
		r["st_%d_m" % k] = eng.status_total(k, 1)
	_results[cs] = r
	print("TRAP %-18s %4.0f s  killed L %d/%d  M %d/%d  H %d/%d  reached keep %d  | traps %d fired %d (max %d each) wear left %.0f-%.0f  worn %d smashed %d  trap kills %d  multi %d | %s" % [
		cs, secs, kw[0], _sent[0], kw[1], _sent[1], kw[2], _sent[2], eng.reached, n, fires, max_fires,
		0.0 if n == 0 else wear_min, wear_max, traps.worn_out, traps.smashed, traps.kills, traps.multi_kills,
		", ".join(st) if st.size() > 0 else "no statuses"])
	if traps.pit_falls > 0 or eng.falls > 0 or eng.burn_spread > 0 or traps.tar_lit > 0:
		print("     pit falls %d (%d right after a throw), thrown into ravine/off edge %d, tar lit %d, fire spread %d, bear bites on heavy %d" % [
			traps.pit_falls, traps.pit_falls_thrown, eng.falls, traps.tar_lit, eng.burn_spread, traps.bear_bites[2]])


func _check(label: String, ok: bool, detail := "") -> void:
	_checks.append(label)
	if ok:
		_passed += 1
	print("CHECK %-48s %s%s" % [label, "true" if ok else "FALSE", ("   (" + detail + ")") if detail != "" else ""])


func _r(cs: String, key: String) -> int:
	var d: Dictionary = _results.get(cs, {})
	return int(d.get(key, 0))


func _final_checks() -> void:
	_check("spike field kills light enemies", _r("spike_field", "kills_l") > 0, "%d killed" % _r("spike_field", "kills_l"))
	# Slitasje 3: ingen felle får slå til mer enn 3 ganger, og fiendene går fritt over de utslitte
	_check("worn-out trap stops", _r("spike_worn", "worn") > 0 and _r("spike_worn", "max_fires") <= 3 and _r("spike_worn", "reached") > 0,
			"%d/%d worn, max %d fires each, %d got past" % [_r("spike_worn", "worn"), _r("spike_worn", "traps"), _r("spike_worn", "max_fires"), _r("spike_worn", "reached")])
	_check("heavy smashes floor traps", _r("heavy_smash", "smashed") > 0, "%d smashed" % _r("heavy_smash", "smashed"))
	_check("pitfall swallows light enemies", _r("pitfall", "pit_falls") > 0, "%d fell" % _r("pitfall", "pit_falls"))
	_check("open pit holds medium enemies", _r("pitfall", "st_%d_m" % UnitEngine.ST_HELD) > 0)
	_check("swinging mace throws enemies", _r("swinging_mace", "st_%d" % UnitEngine.ST_THROWN) > 0 and _r("swinging_mace", "trap_kills") > 0,
			"%d thrown, %d kills" % [_r("swinging_mace", "st_%d" % UnitEngine.ST_THROWN), _r("swinging_mace", "trap_kills")])
	_check("tar slows and soaks", _r("tar_pool", "st_%d" % UnitEngine.ST_SLOW) > 0 and _r("tar_pool", "st_%d" % UnitEngine.ST_SOAK) > 0)
	_check("fire grate sets enemies burning", _r("fire_grate", "st_%d" % UnitEngine.ST_BURN) > 0)
	_check("snare net holds light and medium", _r("snare_net", "st_%d" % UnitEngine.ST_HELD) > 0 and _r("snare_net", "st_%d_h" % UnitEngine.ST_HELD) == 0,
			"held %d, heavy held %d" % [_r("snare_net", "st_%d" % UnitEngine.ST_HELD), _r("snare_net", "st_%d_h" % UnitEngine.ST_HELD)])
	_check("arrow slits kill", _r("arrow_slits", "trap_kills") > 0, "%d kills" % _r("arrow_slits", "trap_kills"))
	_check("tipping board throws", _r("tipping_board", "st_%d" % UnitEngine.ST_THROWN) > 0)
	_check("bear trap holds a heavy (and is not smashed)", _r("bear_trap", "bear_h") > 0 and _r("bear_trap", "st_%d_h" % UnitEngine.ST_HELD) > 0 and _r("bear_trap", "smashed") == 0,
			"%d bites on heavy, smashed %d" % [_r("bear_trap", "bear_h"), _r("bear_trap", "smashed")])
	_check("tar + fire: tar is lit", _r("combo_tar_fire", "tar_lit") > 0)
	_check("burning spreads to soaked neighbours", _r("combo_soak_spread", "spread") > 0, "%d spread" % _r("combo_soak_spread", "spread"))
	_check("tar + fire kills more than fire alone", _r("combo_tar_fire", "kills_l") * 40 > _r("fire_grate", "kills_l") * 60,
			"combo %d of 60, fire alone %d of 40" % [_r("combo_tar_fire", "kills_l"), _r("fire_grate", "kills_l")])
	_check("net + mace: held enemies get hit", _r("combo_net_mace", "st_%d" % UnitEngine.ST_HELD) > 0 and _r("combo_net_mace", "trap_kills") > 0)
	_check("thrown enemy lands in the pit and dies", _r("combo_board_pit", "pit_thrown") > 0, "%d" % _r("combo_board_pit", "pit_thrown"))
	_check("thrown into the ravine dies", _r("combo_board_ravine", "falls") > 0, "%d" % _r("combo_board_ravine", "falls"))
	_check("bear + mace: held heavy gets hit by the mace", _r("combo_bear_mace", "st_%d_h" % UnitEngine.ST_HELD) > 0 and _r("combo_bear_mace", "st_%d_h" % UnitEngine.ST_THROWN) > 0,
			"%d heavy held, %d heavy hit, %d of 6 killed" % [_r("combo_bear_mace", "st_%d_h" % UnitEngine.ST_HELD), _r("combo_bear_mace", "st_%d_h" % UnitEngine.ST_THROWN), _r("combo_bear_mace", "kills_h")])
	var bad := 0
	var multi := 0
	for cs in _results:
		bad += _r(cs, "cool_bad")
		multi += _r(cs, "multi")
	_check("cooldowns respected (no trap fired early)", bad == 0, "%d early fires" % bad)
	_check("multi-kill bonus happens", multi > 0, "%d multi-kills" % multi)


# --- Fart: 300 feller og 5000 fiender i dalkartet -----------------------------------------

func _perf() -> void:
	GameData.reset_all()
	var pt := Terrain.load_map(PERF_MAP)
	var pn := FlowField.new(pt, FlowField.Mode.NO_WALL)
	var pw := FlowField.new(pt, FlowField.Mode.WALKER)
	var pb := FlowField.new(pt, FlowField.Mode.BREAKER)
	pn.build()
	pw.no_wall_dist = pn.dist
	pw.build()
	pb.build()
	var pe := UnitEngine.new(pt, pw, pb)
	var ptw := Towers.new(pt, pe)
	var ptr := Traps.new(pt, pe)
	var floor_defs := PackedInt32Array()
	for d in ptr.def_count:
		if ptr.d_wall[d] == 0:
			floor_defs.append(d)
	var tries := 0
	while ptr.count < 300 and tries < 20000:
		tries += 1
		var c := _rng.randi_range(30, 65) * pt.gw + _rng.randi_range(45, 228)
		if pt.height[c] != 0 or pw.dist[c] >= FlowField.CROWD_BASE:
			continue               # bare på bakken der horden går
		ptr.place(floor_defs[_rng.randi() % floor_defs.size()], c, _rng.randi() % 4)
	var walker := pe.kind_index("walker")
	var brawler := pe.kind_index("brawler")
	var breaker := pe.kind_index("breaker")
	var r: Rect2i = pt.spawns[0]
	var total := 0.0
	var peak := 0.0
	var n := 0
	var unit_sum := 0
	var trap_ms := 0.0
	for s in 2400:
		var add := 0
		while pe.count < 5000 and add < 200:
			add += 1
			var roll := _rng.randf()
			var k := breaker if roll < 0.04 else (brawler if roll < 0.1 else walker)
			pe.spawn(k, Vector2(_rng.randf_range(r.position.x + 0.2, r.end.x - 0.2), _rng.randf_range(r.position.y + 0.2, r.end.y - 0.2)) * Terrain.TILE)
		if s % 600 == 0:
			ptr.repair_all()
		var a := Time.get_ticks_usec()
		pe.step(DT)
		ptw.step(DT)
		var b := Time.get_ticks_usec()
		ptr.step(DT)
		var ms := (Time.get_ticks_usec() - a) / 1000.0
		if s >= 600:
			total += ms
			peak = maxf(peak, ms)
			n += 1
			unit_sum += pe.count
			trap_ms += (Time.get_ticks_usec() - b) / 1000.0
	var avg := total / maxi(n, 1)
	print("PERF %d traps, %d enemies on average: logic avg %.2f ms, peak %.1f ms per frame (trap step alone %.2f ms avg), trap kills %d, smashed %d, statuses: burning %d held %d thrown %d" % [
		ptr.count, unit_sum / maxi(n, 1), avg, peak, trap_ms / maxi(n, 1), ptr.kills, ptr.smashed,
		pe.status_total(UnitEngine.ST_BURN), pe.status_total(UnitEngine.ST_HELD), pe.status_total(UnitEngine.ST_THROWN)])
	_check("300 traps + 5000 enemies under 8 ms logic avg (debug)", avg < 8.0, "%.2f ms" % avg)


# --- Skjermbilder --------------------------------------------------------------------

# Forhåndsvisning av alle felletypene (området de treffer), i tom korridor.
func _preview_shot() -> void:
	_reset()
	_preview_on = true
	cam.look_at_point(Vector2(45.0, 14.5) * Terrain.TILE, 1.5)
	await _shot("00_placement_preview")
	_preview_on = false


func _draw_overlay() -> void:
	if not _preview_on:
		return
	var spots := [["spike_field", 30, 13, 0], ["pitfall", 33, 15, 0], ["tar_pool", 36, 13, 0], ["fire_grate", 40, 15, 0],
			["snare_net", 43, 13, 0], ["tipping_board", 47, 13, 1], ["bear_trap", 50, 15, 0],
			["swinging_mace", 54, ROW_N, 1], ["arrow_slits", 60, ROW_S, 3], ["spike_field", 57, ROW_S, 0]]
	for sp in spots:
		var a: Array = sp
		trap_view.draw_preview(_overlay, traps.def_index(str(a[0])), int(a[2]) * t.gw + int(a[1]), int(a[3]))


func _shot(file: String) -> void:
	for m in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(Session.shot_dir.path_join(file + ".png"))
