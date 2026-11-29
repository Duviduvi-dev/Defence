class_name Traps
extends RefCounted
## Fellene i simuleringen (ingen noder). Alle feller er rader i pakkede tabeller, som enhetene.
## Felletypene kommer fra data/traps/*.json (TrapDef): plassering (floor / wall), hva den gjør ("behaviour"),
## utløser (pressure = noen tråkker på den, sensor = noen er i området, passive = virker hele tiden),
## nedkjøling, slitasje (wear: brukes opp, en utslitt felle stopper, repareres ved daggry) og alle tall.
##
## Gulvfeller ligger i cell_trap (rute -> felle). Fiender sjekker ruten sin hver tick (UnitEngine kaller on_enemy):
## det gir trykkplater, tjære, åpne graver, bjørnefeller og tunge fiender som knuser feller nesten gratis.
## Murfeller (mace, skyteskår) henger på en steinmur (wall_trap) og ser ut i en retning; de sjekker området sitt
## gjennom nærhetsrutenettet (query_circle / query_rect) noen ganger i sekundet, forskjøvet per felle.
## Kombinasjoner kommer av statusene (UnitEngine.ST_*): tjære gir Soaked, ild tenner Soaked, kast lander i graver.

const MAX_TRAPS := 4000
const TILE := float(Terrain.TILE)

const B_SPIKES := 0
const B_PIT := 1
const B_MACE := 2
const B_TAR := 3
const B_FIRE := 4
const B_NET := 5
const B_SLITS := 6
const B_BOARD := 7
const B_BEAR := 8
const BEHAVIOURS := ["spikes", "pit", "mace", "tar", "fire", "net", "slits", "board", "bear"]

const TG_PRESSURE := 0
const TG_SENSOR := 1
const TG_PASSIVE := 2
const SENSOR_EVERY := 3              # sensorfeller ser etter fiender hvert 3. bilde (forskjøvet)
const ANIM_TIME := [0.45, 0.4, 0.6, 0.0, 0.7, 0.5, 0.25, 0.45, 0.3]   # bare til tegning

var t: Terrain
var eng: UnitEngine

# Felletypene
var def_count := 0
var d_id := PackedStringArray()
var d_label := PackedStringArray()
var d_beh := PackedInt32Array()
var d_trig := PackedInt32Array()
var d_wall := PackedByteArray()      # 1 = henger på en steinmur
var d_size := PackedInt32Array()
var d_smash := PackedByteArray()
var d_branch := PackedInt32Array()
var d_cool := PackedFloat32Array()
var d_wear := PackedFloat32Array()
var d_dmg := PackedFloat32Array()
var d_v: Array[Dictionary] = []      # alle verdier (til avfyring)
var _smash_rate := 1.5
var _multi_min := 5
var _multi_silver := 1.0
var _data_version := -1

# Per felle
var n_hi := 0
var count := 0
var free_list := PackedInt32Array()
var tr_alive := PackedByteArray()
var tr_def := PackedInt32Array()
var tr_cell := PackedInt32Array()    # øvre venstre rute (gulv) / murruten (mur)
var tr_dir := PackedByteArray()      # 0 Ø, 1 S, 2 V, 3 N (murfeller: ut fra muren; vippebrett: kasteretning)
var tr_cool := PackedFloat32Array()
var tr_wear := PackedFloat32Array()
var tr_anim := PackedFloat32Array()  # sekunder siden den slo til (-1 = i ro)
var tr_trig := PackedByteArray()     # noen tråkket på den denne ticken
var tr_state := PackedFloat32Array() # grav åpen / tjære brenner / nett ligger / kjeft lukket: tid igjen
var tr_count := PackedInt32Array()   # ofre i graven denne gangen
var tr_fires := PackedInt32Array()
var tr_kills := PackedInt32Array()
var tr_dmg := PackedFloat32Array()
var tr_win_k := PackedInt32Array()   # drap i flerdrap-vinduet
var tr_win_t := PackedFloat32Array()
var tr_aim := PackedVector2Array()   # skyteskår: hvor bolten traff (tegning)
var tr_smashed := PackedByteArray()  # 1 = knust av en tung fiende (ikke bare slitt ut)
var tr_last := PackedFloat32Array()   # når den sist slo til (sjekk av nedkjølingen)

var cell_trap := PackedInt32Array()  # gulvfelle i ruten (-1 = ingen)
var wall_trap := PackedInt32Array()  # murfelle på ruten (-1 = ingen)

# Statistikk
var frame := 0
var version := 0                     # øker når feller bygges / rives / endrer utseende i ro (tegning)
var kills := 0
var multi_kills := 0
var silver_bonus := 0.0
var smashed := 0                     # feller knust av tunge fiender
var worn_out := 0                    # feller som ble slitt ut
var pit_falls := 0
var pit_falls_thrown := 0            # falt i en grav like etter et kast (vippebrett / mace -> grav)
var bear_bites := PackedInt32Array([0, 0, 0])   # bjørnefelle-bitt per vekt
var tar_lit := 0                     # tjære tent
var cool_violations := 0             # slo til før nedkjølingen var ferdig (skal alltid være 0)
var time := 0.0
var _walls_version := -1


func _init(terrain: Terrain, engine: UnitEngine) -> void:
	t = terrain
	eng = engine
	engine.traps = self
	tr_alive.resize(MAX_TRAPS)
	tr_alive.fill(0)
	tr_def.resize(MAX_TRAPS)
	tr_cell.resize(MAX_TRAPS)
	tr_dir.resize(MAX_TRAPS)
	tr_cool.resize(MAX_TRAPS)
	tr_wear.resize(MAX_TRAPS)
	tr_anim.resize(MAX_TRAPS)
	tr_trig.resize(MAX_TRAPS)
	tr_state.resize(MAX_TRAPS)
	tr_count.resize(MAX_TRAPS)
	tr_fires.resize(MAX_TRAPS)
	tr_kills.resize(MAX_TRAPS)
	tr_dmg.resize(MAX_TRAPS)
	tr_win_k.resize(MAX_TRAPS)
	tr_win_t.resize(MAX_TRAPS)
	tr_aim.resize(MAX_TRAPS)
	tr_smashed.resize(MAX_TRAPS)
	tr_last.resize(MAX_TRAPS)
	cell_trap.resize(t.cells)
	cell_trap.fill(-1)
	wall_trap.resize(t.cells)
	wall_trap.fill(-1)
	_load_defs()
	_walls_version = t.walls_version


# --- Felletypene fra datafilene -------------------------------------------------------

func _load_defs() -> void:
	d_id.clear()
	for d in TrapDef.all():
		d_id.append(d.id)
	def_count = d_id.size()
	d_label.resize(def_count)
	d_beh.resize(def_count)
	d_trig.resize(def_count)
	d_wall.resize(def_count)
	d_size.resize(def_count)
	d_smash.resize(def_count)
	d_branch.resize(def_count)
	d_cool.resize(def_count)
	d_wear.resize(def_count)
	d_dmg.resize(def_count)
	d_v.resize(def_count)
	sync_data()


## Henter verdiene på nytt hvis Laben har endret noe.
func sync_data() -> void:
	if _data_version == GameData.version:
		return
	_data_version = GameData.version
	for d in def_count:
		var v := GameData.flat("traps", d_id[d])
		d_v[d] = v
		d_label[d] = str(v.get("label", d_id[d]))
		d_beh[d] = maxi(BEHAVIOURS.find(str(v.get("behaviour", "spikes"))), 0)
		var tg := str(v.get("trigger", "pressure"))
		d_trig[d] = TG_SENSOR if tg == "sensor" else (TG_PASSIVE if tg == "passive" else TG_PRESSURE)
		d_wall[d] = 1 if str(v.get("placement", "floor")) == "wall" else 0
		d_size[d] = clampi(int(v.get("size", 1)), 1, 4)
		d_smash[d] = 1 if bool(v.get("smashable", true)) else 0
		var b := str(v.get("branch", "none"))
		d_branch[d] = 1 if b == "A" else (2 if b == "B" else 0)
		d_cool[d] = float(v.get("cooldown", 1.0))
		d_wear[d] = maxf(float(v.get("wear", 10.0)), 1.0)
		d_dmg[d] = float(v.get("damage", 0.0))
	var r := GameData.flat("traps", "_rules")
	_smash_rate = float(r.get("smash_rate", 1.5))
	_multi_min = int(r.get("multi_kill_min", 5))
	_multi_silver = float(r.get("multi_kill_silver", 1.0))
	version += 1


func def_index(id: String) -> int:
	return d_id.find(id)


func _val(d: int, key: String, fallback := 0.0) -> float:
	var x: Variant = d_v[d].get(key, fallback)
	return float(x) if (x is float or x is int) else fallback


# --- Bygge og rive -----------------------------------------------------------------

## Kan felletype d bygges med øvre venstre rute c (gulv) / på murruten c (mur)? Returnerer retningen den får
## (ønsket retning dirn hvis den går, ellers første lovlige for murfeller), eller -1 = nei.
## Gulv: ikke på kløft, rampe, trapp, byggebit, borg, inngang eller en annen felle; samme høyde under hele.
## Mur: bare på en steinmur, og ruten den ser ut mot må være åpen bakke lavere enn muren.
func can_build(d: int, c: int, dirn := 0) -> int:
	if d < 0 or d >= def_count or c < 0 or c >= t.cells:
		return -1
	if d_wall[d] == 1:
		if t.piece[c] != Terrain.P_STONE or wall_trap[c] >= 0:
			return -1
		if _wall_dir_ok(c, dirn):
			return dirn
		for k in 4:
			if _wall_dir_ok(c, k):
				return k
		return -1
	var size := d_size[d]
	var x0 := c % t.gw
	var y0 := c / t.gw
	if x0 + size > t.gw or y0 + size > t.gh:
		return -1
	var h := t.height[c]
	for y in range(y0, y0 + size):
		for x in range(x0, x0 + size):
			var q := y * t.gw + x
			if t.chasm[q] == 1 or t.keep[q] == 1 or t.spawn[q] == 1 or t.ramp[q] != 0:
				return -1
			if t.piece[q] != Terrain.P_NONE or cell_trap[q] >= 0 or t.height[q] != h:
				return -1
	return dirn


func _wall_dir_ok(c: int, k: int) -> bool:
	var x := c % t.gw + int(Terrain.DX[k])
	var y := c / t.gw + int(Terrain.DY[k])
	if x < 0 or y < 0 or x >= t.gw or y >= t.gh:
		return false
	var n := y * t.gw + x
	return t.chasm[n] == 0 and not t.occupied(n) and t.eh[n] < t.eh[c]


## Bygger en felle. Returnerer fellens nummer, eller -1.
func place(d: int, c: int, dirn := 0) -> int:
	var dd := can_build(d, c, dirn)
	if dd < 0:
		return -1
	var i := -1
	if free_list.size() > 0:
		i = free_list[free_list.size() - 1]
		free_list.resize(free_list.size() - 1)
	elif n_hi < MAX_TRAPS:
		i = n_hi
		n_hi += 1
	else:
		return -1
	tr_alive[i] = 1
	tr_def[i] = d
	tr_cell[i] = c
	tr_dir[i] = dd
	tr_cool[i] = 0.0
	tr_wear[i] = d_wear[d]
	tr_anim[i] = -1.0
	tr_trig[i] = 0
	tr_state[i] = 0.0
	tr_count[i] = 0
	tr_fires[i] = 0
	tr_kills[i] = 0
	tr_dmg[i] = 0.0
	tr_win_k[i] = 0
	tr_win_t[i] = 0.0
	tr_smashed[i] = 0
	tr_last[i] = -1000.0
	if d_wall[d] == 1:
		wall_trap[c] = i
	else:
		for q in footprint(i):
			cell_trap[q] = i
	count += 1
	version += 1
	return i


## Rutene en gulvfelle dekker.
func footprint(i: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c := tr_cell[i]
	var size := d_size[tr_def[i]]
	for y in size:
		for x in size:
			out.append(c + y * t.gw + x)
	return out


func remove(i: int) -> void:
	if i < 0 or tr_alive[i] == 0:
		return
	tr_alive[i] = 0
	var d := tr_def[i]
	if d_wall[d] == 1:
		if wall_trap[tr_cell[i]] == i:
			wall_trap[tr_cell[i]] = -1
	else:
		for q in footprint(i):
			if cell_trap[q] == i:
				cell_trap[q] = -1
	free_list.append(i)
	count -= 1
	version += 1


## Fjerner fella i ruten (gulv eller mur). Returnerer true hvis det var en.
func remove_at(c: int) -> bool:
	if c < 0 or c >= t.cells:
		return false
	var i := cell_trap[c]
	if i < 0:
		i = wall_trap[c]
	if i < 0:
		return false
	remove(i)
	return true


func clear() -> void:
	for i in n_hi:
		if tr_alive[i] == 1:
			remove(i)


## Daggry: alle feller reparert og klare (også de knuste).
func repair_all() -> void:
	for i in n_hi:
		if tr_alive[i] == 1:
			tr_wear[i] = d_wear[tr_def[i]]
			tr_cool[i] = 0.0
			tr_state[i] = 0.0
			tr_count[i] = 0
			tr_smashed[i] = 0
	version += 1


func reset_stats() -> void:
	kills = 0
	multi_kills = 0
	silver_bonus = 0.0
	smashed = 0
	worn_out = 0
	pit_falls = 0
	pit_falls_thrown = 0
	bear_bites.fill(0)
	tar_lit = 0
	cool_violations = 0
	for i in n_hi:
		tr_fires[i] = 0
		tr_kills[i] = 0
		tr_dmg[i] = 0.0


# Murer bygget eller revet: gulvfeller under nye biter forsvinner, murfeller uten mur forsvinner.
func _validate() -> void:
	for i in n_hi:
		if tr_alive[i] == 0:
			continue
		var d := tr_def[i]
		if d_wall[d] == 1:
			if t.piece[tr_cell[i]] != Terrain.P_STONE:
				remove(i)
		else:
			for q in footprint(i):
				if t.piece[q] != Terrain.P_NONE:
					remove(i)
					break


# --- Hver tick -----------------------------------------------------------------------

func step(dt: float) -> void:
	sync_data()
	frame += 1
	time += dt
	if t.walls_version != _walls_version:
		_walls_version = t.walls_version
		_validate()
	for i in n_hi:
		if tr_alive[i] == 0:
			continue
		var d := tr_def[i]
		if tr_anim[i] >= 0.0:
			tr_anim[i] += dt
			if tr_anim[i] > ANIM_TIME[d_beh[d]]:
				tr_anim[i] = -1.0
		if tr_win_t[i] > 0.0:
			tr_win_t[i] -= dt
			if tr_win_t[i] <= 0.0:
				if tr_win_k[i] >= _multi_min:
					multi_kills += 1
					silver_bonus += tr_win_k[i] * _multi_silver
				tr_win_k[i] = 0
		if tr_cool[i] > 0.0:
			tr_cool[i] -= dt
		if tr_state[i] > 0.0:
			tr_state[i] -= dt
			if tr_state[i] <= 0.0:
				_state_ended(i, d)
		if tr_wear[i] <= 0.0:
			tr_trig[i] = 0
			continue
		match d_trig[d]:
			TG_PRESSURE:
				if tr_trig[i] == 1 and tr_cool[i] <= 0.0:
					_fire(i, d)
			TG_SENSOR:
				if tr_cool[i] <= 0.0 and (i + frame) % SENSOR_EVERY == 0 and _sensed(i, d):
					_fire(i, d)
		tr_trig[i] = 0


# Når grav / brennende tjære / nett / kjeft er ferdig.
func _state_ended(i: int, d: int) -> void:
	match d_beh[d]:
		B_PIT:
			# Lemmen lukkes: én slitasje, så nedkjøling før den kan åpnes igjen
			tr_cool[i] = d_cool[d]
			tr_count[i] = 0
			_wear(i, 1.0)
			version += 1
		B_TAR:
			version += 1
		B_BEAR:
			tr_cool[i] = d_cool[d] * (0.5 if d_branch[d] == 2 else 1.0)
			version += 1


## En fiende står på gulvfella tr (UnitEngine kaller dette for hver fiende, hver tick).
func on_enemy(tr: int, i: int, dt: float) -> void:
	var d := tr_def[tr]
	if tr_wear[tr] <= 0.0:
		return
	var w := eng.k_weight[eng.kind[i]]
	# Tunge fiender knuser feller de går over (ikke bjørnefella eller tjære)
	if w == UnitEngine.W_HEAVY and d_smash[d] == 1:
		_wear(tr, _smash_rate * d_wear[d] * dt)
		if tr_wear[tr] <= 0.0:
			smashed += 1
			tr_smashed[tr] = 1
			version += 1
			return
	match d_beh[d]:
		B_TAR:
			var bog := d_branch[d] == 2
			eng.apply_status(i, UnitEngine.ST_SLOW, 0.25, 0.75 if bog else _val(d, "slow", 0.45))
			eng.apply_status(i, UnitEngine.ST_SOAK, _val(d, "soak_time", 6.0))
			if tr_state[tr] > 0.0:
				var pitch := 1.5 if d_branch[d] == 1 else 1.0
				eng.apply_status(i, UnitEngine.ST_BURN, _val(d, "burn_after", 3.0), _val(d, "burn_dps", 6.0) * pitch)
			elif eng.s_burn_t[i] > 0.0:
				ignite_tar(tr)        # en brennende fiende går ut i tjæra
		B_PIT:
			if tr_state[tr] > 0.0:
				_pit_victim(tr, d, i, w, dt)
			elif tr_cool[tr] <= 0.0 and w != UnitEngine.W_HEAVY:
				# Lemmen åpnes under den
				tr_state[tr] = _val(d, "open_time", 4.0)
				tr_count[tr] = 0
				tr_anim[tr] = 0.0
				tr_fires[tr] += 1
				version += 1
				_pit_victim(tr, d, i, w, dt)
		B_BEAR:
			if tr_cool[tr] <= 0.0 and tr_state[tr] <= 0.0:
				_bear_bite(tr, d, i, w)
		_:
			if d_trig[d] == TG_PRESSURE:
				tr_trig[tr] = 1


func _pit_victim(tr: int, d: int, i: int, w: int, dt: float) -> void:
	if w == UnitEngine.W_LIGHT:
		pit_falls += 1
		if eng.s_thr_last[i] >= 0.0 and eng.time - eng.s_thr_last[i] < 1.5:
			pit_falls_thrown += 1
		_hit(tr, i, eng.hp[i] + 1.0)
		tr_count[tr] += 1
		var cap := int(_val(d, "victims", 8.0)) * (2 if d_branch[d] == 2 else 1)
		if tr_count[tr] >= cap:
			tr_state[tr] = 0.0
			_state_ended(tr, d)
	elif w == UnitEngine.W_MEDIUM:
		if eng.s_held_t[i] <= 0.0:
			eng.apply_status(i, UnitEngine.ST_HELD, _val(d, "held_time", 2.0))
	elif d_branch[d] == 1:
		_hit(tr, i, _val(d, "heavy_damage", 25.0) * dt)


# Bjørnefelle: biter fienden som tråkket på den (den største i ruten hvis flere).
func _bear_bite(tr: int, d: int, i: int, w: int) -> void:
	var victim := i
	var n := eng.query_rect(_cell_rect(tr_cell[tr], 1), 1)
	for m in n:
		var j := eng.qbuf[m]
		if eng.k_weight[eng.kind[j]] > eng.k_weight[eng.kind[victim]]:
			victim = j
	w = eng.k_weight[eng.kind[victim]]
	var hold := _val(d, "held_time", 5.0) * (1.5 if d_branch[d] == 2 else 1.0)
	tr_state[tr] = hold
	tr_anim[tr] = 0.0
	tr_fires[tr] += 1
	bear_bites[w] += 1
	_wear(tr, 1.0)
	version += 1
	if _hit(tr, victim, d_dmg[d]):
		return
	eng.apply_status(victim, UnitEngine.ST_HELD, hold)
	if d_branch[d] == 1:
		eng.apply_status(victim, UnitEngine.ST_BLEED, _val(d, "bleed_time", 5.0), _val(d, "bleed_dps", 4.0))


## Tenner en tjæredam (brennende fiende, ildrist eller brennende bolt). Én slitasje per gang.
func ignite_tar(tr: int) -> void:
	var d := tr_def[tr]
	if d_beh[d] != B_TAR or tr_state[tr] > 0.0 or tr_wear[tr] <= 0.0:
		return
	tr_state[tr] = _val(d, "burn_time", 8.0) * (1.5 if d_branch[d] == 1 else 1.0)
	tr_fires[tr] += 1
	tar_lit += 1
	_wear(tr, 1.0)
	version += 1


# --- Avfyring -----------------------------------------------------------------------

func _fire(i: int, d: int) -> void:
	if time - tr_last[i] < d_cool[d] - 0.001:
		cool_violations += 1
	tr_last[i] = time
	tr_cool[i] = d_cool[d]
	tr_anim[i] = 0.0
	tr_fires[i] += 1
	_wear(i, 1.0)
	match d_beh[d]:
		B_SPIKES:
			var n := eng.query_rect(_cell_rect(tr_cell[i], d_size[d]), 1)
			var q := eng.qbuf
			for m in n:
				var j := q[m]
				if _hit(i, j, d_dmg[d]):
					continue
				if d_branch[d] == 1:
					eng.apply_status(j, UnitEngine.ST_BLEED, _val(d, "bleed_time", 4.0), _val(d, "bleed_dps", 2.0))
				elif d_branch[d] == 2:
					eng.apply_status(j, UnitEngine.ST_HELD, _val(d, "held_time", 1.0))
		B_NET:
			var r := _val(d, "radius", 1.5) * TILE * (1.5 if d_branch[d] == 2 else 1.0)
			var hold := _val(d, "held_time", 3.0)
			tr_state[i] = hold
			var n := eng.query_circle(center(i), r, 1)
			var q := eng.qbuf
			for m in n:
				var j := q[m]
				if eng.k_weight[eng.kind[j]] == UnitEngine.W_HEAVY and d_branch[d] != 1:
					continue        # tunge river seg løs med en gang
				eng.apply_status(j, UnitEngine.ST_HELD, hold)
		B_BOARD:
			var dirv := Vector2(Terrain.DX[tr_dir[i]], Terrain.DY[tr_dir[i]])
			var dist := _val(d, "throw_dist", 3.0) * TILE * (1.5 if d_branch[d] == 1 else 1.0)
			var n := eng.query_rect(_cell_rect(tr_cell[i], 1), 1)
			var q := eng.qbuf
			for m in n:
				var j := q[m]
				if _hit(i, j, d_dmg[d]):
					continue
				eng.throw_unit(j, dirv, dist, i)
		B_MACE:
			var pv := pivot(i)
			var out := wall_dir(i)
			var r := _val(d, "reach", 3.0) * TILE
			var dist := _val(d, "throw_dist", 2.0) * TILE
			var n := eng.query_circle(pv, r, 1)
			var q := eng.qbuf
			for m in n:
				var j := q[m]
				var rel := eng.pos[j] - pv
				if rel.dot(out) < -2.0:
					continue
				if _hit(i, j, d_dmg[d]):
					continue
				if d_branch[d] == 1:
					eng.apply_status(j, UnitEngine.ST_BLEED, _val(d, "bleed_time", 4.0), _val(d, "bleed_dps", 3.0))
				# Kastet bort fra muren (litt ut til siden fra der den sto)
				var away := (rel.normalized() + out).normalized()
				eng.throw_unit(j, away, dist, i)
		B_SLITS:
			_slits_fire(i, d)
		B_FIRE:
			var r := (_val(d, "radius", 1.0) + (1.0 if d_branch[d] == 1 else 0.0)) * TILE
			var c := center(i)
			var n := eng.query_circle(c, r, 1)
			var q := eng.qbuf
			for m in n:
				var j := q[m]
				if _hit(i, j, d_dmg[d]):
					continue
				eng.apply_status(j, UnitEngine.ST_BURN, _val(d, "burn_time", 3.0), _val(d, "burn_dps", 4.0))
			_ignite_cells(c, r)


# Skyteskår: bolt langs linja ut fra muren; treffer den nærmeste (gren B: flere på rad).
func _slits_fire(i: int, d: int) -> void:
	var out := wall_dir(i)
	var start := pivot(i)
	var ln := slit_length(i)
	var r := _line_rect(start, out, ln)
	var n := eng.query_rect(r, 1)
	var q := eng.qbuf
	var pierce := int(_val(d, "pierce", 3.0)) if d_branch[d] == 2 else 1
	var hit := PackedInt32Array()
	var aim := start + out * ln
	for h in pierce:
		var best := -1
		var bd := 1.0e9
		for m in n:
			var j := q[m]
			if hit.has(j) or eng.alive[j] == 0:
				continue
			var dd := (eng.pos[j] - start).dot(out)
			if dd < bd:
				bd = dd
				best = j
		if best < 0:
			break
		hit.append(best)
		aim = eng.pos[best]
	tr_aim[i] = aim
	for j in hit:
		if _hit(i, j, d_dmg[d]):
			continue
		if d_branch[d] == 1:
			eng.apply_status(j, UnitEngine.ST_BURN, _val(d, "burn_time", 3.0), _val(d, "burn_dps", 3.0))
			var tr := cell_trap[t.cell_at(eng.pos[j])]
			if tr >= 0:
				ignite_tar(tr)


func _sensed(i: int, d: int) -> bool:
	match d_beh[d]:
		B_MACE:
			var pv := pivot(i)
			var out := wall_dir(i)
			var n := eng.query_circle(pv, _val(d, "reach", 3.0) * TILE, 1)
			for m in n:
				if (eng.pos[eng.qbuf[m]] - pv).dot(out) >= -2.0:
					return true
			return false
		B_SLITS:
			return eng.query_rect(_line_rect(pivot(i), wall_dir(i), slit_length(i)), 1) > 0
		B_FIRE:
			var r := (_val(d, "radius", 1.0) + (1.0 if d_branch[d] == 1 else 0.0)) * TILE
			return eng.query_circle(center(i), r, 1) > 0
	return false


# Ildstøt: tenner tjæredammer det treffer.
func _ignite_cells(c: Vector2, r: float) -> void:
	var x0 := maxi(int((c.x - r) / TILE), 0)
	var x1 := mini(int((c.x + r) / TILE), t.gw - 1)
	var y0 := maxi(int((c.y - r) / TILE), 0)
	var y1 := mini(int((c.y + r) / TILE), t.gh - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var tr := cell_trap[y * t.gw + x]
			if tr >= 0 and d_beh[tr_def[tr]] == B_TAR:
				if t.cell_center(y * t.gw + x).distance_to(c) <= r + TILE * 0.5:
					ignite_tar(tr)


# Skade fra felle tr. Drap telles på fella (flerdrap-bonus). Returnerer true hvis den døde.
func _hit(tr: int, j: int, dmg: float) -> bool:
	var before := eng.hp[j]
	var died := eng.damage(j, dmg, UnitEngine.SRC_TRAP)
	tr_dmg[tr] += minf(dmg, maxf(before, 0.0))
	if died:
		credit_kill(tr)
	return died


## Et drap fra fella tr (også når en kastet fiende faller i en kløft).
func credit_kill(tr: int) -> void:
	if tr < 0 or tr >= n_hi or tr_alive[tr] == 0:
		return
	tr_kills[tr] += 1
	kills += 1
	if tr_win_t[tr] <= 0.0:
		tr_win_t[tr] = 1.0
		tr_win_k[tr] = 0
	tr_win_k[tr] += 1


func _wear(i: int, amount: float) -> void:
	if tr_wear[i] <= 0.0:
		return
	tr_wear[i] -= amount
	if tr_wear[i] <= 0.0:
		tr_wear[i] = 0.0
		worn_out += 1
		version += 1


# --- Geometri (også til tegning og forhåndsvisning) -------------------------------------

## Midten av en gulvfelle.
func center(i: int) -> Vector2:
	var c := tr_cell[i]
	var s := float(d_size[tr_def[i]])
	return (Vector2(c % t.gw, c / t.gw) + Vector2(s, s) * 0.5) * TILE


## Retningen en murfelle ser (ut fra muren).
func wall_dir(i: int) -> Vector2:
	return Vector2(Terrain.DX[tr_dir[i]], Terrain.DY[tr_dir[i]])


## Murfellens feste: midt på murflaten den ser ut fra.
func pivot(i: int) -> Vector2:
	return t.cell_center(tr_cell[i]) + wall_dir(i) * TILE * 0.5


## Hvor langt skyteskåret ser (stopper ved første mur eller byggebit).
func slit_length(i: int) -> float:
	return slit_length_at(tr_cell[i], tr_dir[i], int(_val(tr_def[i], "range", 8.0)))


func slit_length_at(c: int, dirn: int, cells_n: int) -> float:
	var x := c % t.gw
	var y := c / t.gw
	var n := 0
	for k in cells_n:
		x += int(Terrain.DX[dirn])
		y += int(Terrain.DY[dirn])
		if x < 0 or y < 0 or x >= t.gw or y >= t.gh or t.occupied(y * t.gw + x):
			break
		n += 1
	return n * TILE


func _cell_rect(c: int, size: int) -> Rect2:
	return Rect2(Vector2(c % t.gw, c / t.gw) * TILE, Vector2(size, size) * TILE)


func _line_rect(start: Vector2, out: Vector2, ln: float) -> Rect2:
	var a := start - Vector2(out.y, out.x).abs() * TILE * 0.5
	var b := start + out * ln + Vector2(out.y, out.x).abs() * TILE * 0.5
	return Rect2(a, Vector2.ZERO).expand(b)


# --- Statistikk per felletype (Laben, testene) -------------------------------------------

## [{label, built, fires, kills, damage, worn}] per felletype som finnes på kartet.
func stats_by_def() -> Array:
	var out: Array = []
	for d in def_count:
		var built := 0
		var fires := 0
		var k := 0
		var dmg := 0.0
		var worn := 0
		for i in n_hi:
			if tr_alive[i] == 1 and tr_def[i] == d:
				built += 1
				fires += tr_fires[i]
				k += tr_kills[i]
				dmg += tr_dmg[i]
				if tr_wear[i] <= 0.0:
					worn += 1
		if built > 0:
			out.append({"label": d_label[d], "built": built, "fires": fires, "kills": k, "damage": dmg, "worn": worn})
	return out
