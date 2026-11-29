class_name UnitEngine
extends RefCounted
## Gjenbrukbar enhetsmotor. Ingen noder per enhet:
##  - alle enheter er rader i pakkede tabeller (posisjon, hp, type, lag ...), med fri-liste for ledige plasser
##  - én MultiMesh tegner alle: ubuf har 12 tall per enhet (8 plassering + 4 farge), skrives direkte
##  - nærhetsrutenett (counting sort) per lag, bygd på nytt hver gang gruppe 0 oppdateres
##  - 30 Hz kamplogikk: TICK_GROUPS = 2, halve hæren per bilde med dobbel dt
## Enhetstypene kommer fra datafilene: data/enemies/*.json (horden, lag 1) og data/soldiers/*.json (dine, lag 0),
## i den rekkefølgen ("order"). En ny fil = en ny type, uten ny kode. Laben kan endre verdiene mens slaget går.
## Fiender følger veikartene (FlowField); har typen murskade > 0, bruker den murbryter-veikartet og slår på murer.
## Kamp: soldater står i ro og slår/skyter nærmeste fiende innen rekkevidde (over 40 px = piler med høydebonus).
## Fiender som har en soldat innen rekkevidde, stopper og slår. Nærkamp bare på samme høyde (ikke opp på murer).

const MAX_UNITS := 12000
const TICK_GROUPS := 2
const HASH_CELL := 40.0
const SEP_SLICES := 4               # hver enhet regner dytting og nye mål hver 4. oppdatering
const TEAMS := 2                    # 0 = dine soldater, 1 = horden
const MELEE_MAX := 40.0             # rekkevidde over dette = skyter

# Horden lastes først i datarekkefølge: walker = 0, breaker = 1 (testene bruker disse)
const K_WALKER := 0
const K_BREAKER := 1

# Hvem som gjorde skaden (statistikk i Laben)
const SRC_TOWER := 0
const SRC_SOLDIER := 1
const SRC_TRAP := 2
const SRC_ENEMY := 3
const SRC_NAMES := ["Towers", "Soldiers", "Traps", "Enemies (on soldiers)"]

# Vektklasser (fra "weight" i fiendefilene): avgjør hvordan feller virker
const W_LIGHT := 0
const W_MEDIUM := 1
const W_HEAVY := 2
const WEIGHT_NAMES := ["light", "medium", "heavy"]

# Statuser (feller gir dem; kombinasjoner kommer av statusene, ikke spesialtilfeller)
const ST_SLOW := 0
const ST_HELD := 1
const ST_SOAK := 2
const ST_BURN := 3
const ST_BLEED := 4
const ST_STUN := 5
const ST_THROWN := 6
const ST_COUNT := 7
const ST_NAMES := ["Slowed", "Held", "Soaked", "Burning", "Bleeding", "Stunned", "Thrown"]

var t: Terrain
var walker_field: FlowField
var breaker_field: FlowField
var towers: Towers                  # settes av Towers (bueskytter-soldater bruker pilene)
var traps: Traps                    # settes av Traps (fiender sjekker fella i ruten sin hver tick)

# Per type (fra GameData)
var kind_count := 0
var k_id := PackedStringArray()
var k_label := PackedStringArray()
var k_cat := PackedStringArray()     # "enemies" / "soldiers"
var k_team := PackedInt32Array()
var k_speed := PackedFloat32Array()
var k_size := PackedFloat32Array()
var k_hp := PackedFloat32Array()
var k_dmg := PackedFloat32Array()
var k_rate := PackedFloat32Array()
var k_reach := PackedFloat32Array()
var k_wall := PackedFloat32Array()
var k_keep := PackedFloat32Array()
var k_color := PackedColorArray()
var k_weight := PackedInt32Array()
var _crowd_cap := 40
# Felleregler (data/traps/_rules.json)
var _throw_med := 0.5
var _throw_heavy := 0.15
var _throw_speed := 240.0
var _fall_dmg := 15.0
var _spread_time := 3.0
var _spread_r2 := 196.0
var _push := 6.0
var _weave := 0.35
var _data_version := -1

# Per enhet
var pos := PackedVector2Array()
var sep := PackedVector2Array()
var hp := PackedFloat32Array()
var kind := PackedInt32Array()
var team := PackedByteArray()
var alive := PackedByteArray()
var hcell := PackedInt32Array()     # rute i nærhetsrutenettet (-1 = ikke med)
var tgt := PackedInt32Array()       # mål i kamp (-1 = ingen)
var cool := PackedFloat32Array()    # nedtelling til neste slag/skudd
var born := PackedFloat32Array()    # når den kom inn (tid til drept)
# Statuser per enhet: nedtelling i sekunder (0 = ingen). s_any = 1 hvis noen er aktive (ellers hoppes alt over).
var s_any := PackedByteArray()
var s_mask := PackedByteArray()     # statusene som sist ble tegnet (fargen skrives bare når de endres)
var s_slow := PackedFloat32Array()  # andel fart borte
var s_slow_t := PackedFloat32Array()
var s_held_t := PackedFloat32Array()
var s_stun_t := PackedFloat32Array()
var s_soak_t := PackedFloat32Array()
var s_burn_t := PackedFloat32Array()
var s_burn_dps := PackedFloat32Array()
var s_bleed_t := PackedFloat32Array()
var s_bleed_dps := PackedFloat32Array()
var s_thr := PackedVector2Array()   # kastefart
var s_thr_t := PackedFloat32Array() # tid igjen i lufta
var s_thr_last := PackedFloat32Array()   # når den sist ble kastet (-1 = aldri)
var s_thr_by := PackedInt32Array()  # fella som kastet den (får drapet hvis den faller i en kløft)
var st_count := PackedInt32Array()  # statuser gitt: [status * 3 + vekt]
var burn_spread := 0                # ganger ild har spredt seg til en tjæret nabo
var falls := 0                      # kastet i en kløft eller utfor en klippe
var free_list := PackedInt32Array()
var n_hi := 0                       # høyeste brukte plass + 1
var count := 0
var count_kind := PackedInt32Array()
var ubuf := PackedFloat32Array()

var frame := 0
var time := 0.0
var reached := 0                    # fiender som nådde borgen
var keep_damage := 0.0              # skade på borgen fra dem
var kills := 0                      # fiender drept
var kills_kind := PackedInt32Array()     # drept per type (for soldater: tapt)
var ttk_sum := PackedFloat32Array()      # sum av levetid for drepte, per type
var dmg_src := PackedFloat32Array([0, 0, 0, 0])

# Nærhetsrutenett: nøkkel = lag * celler + rute
var _hw := 0
var _hh := 0
var _hcells := 0
var _hcount := PackedInt32Array()
var _hstart := PackedInt32Array()
var _hitems := PackedInt32Array()
var qbuf := PackedInt32Array()      # svar fra query_circle / query_rect


func _init(terrain: Terrain, walkers: FlowField, breakers: FlowField) -> void:
	t = terrain
	walker_field = walkers
	breaker_field = breakers
	pos.resize(MAX_UNITS)
	sep.resize(MAX_UNITS)
	hp.resize(MAX_UNITS)
	kind.resize(MAX_UNITS)
	team.resize(MAX_UNITS)
	alive.resize(MAX_UNITS)
	alive.fill(0)
	hcell.resize(MAX_UNITS)
	hcell.fill(-1)
	tgt.resize(MAX_UNITS)
	tgt.fill(-1)
	cool.resize(MAX_UNITS)
	born.resize(MAX_UNITS)
	ubuf.resize(MAX_UNITS * 12)
	ubuf.fill(0.0)
	s_any.resize(MAX_UNITS)
	s_mask.resize(MAX_UNITS)
	s_any.fill(0)
	s_mask.fill(0)
	s_slow.resize(MAX_UNITS)
	s_slow_t.resize(MAX_UNITS)
	s_held_t.resize(MAX_UNITS)
	s_stun_t.resize(MAX_UNITS)
	s_soak_t.resize(MAX_UNITS)
	s_burn_t.resize(MAX_UNITS)
	s_burn_dps.resize(MAX_UNITS)
	s_bleed_t.resize(MAX_UNITS)
	s_bleed_dps.resize(MAX_UNITS)
	s_thr.resize(MAX_UNITS)
	s_thr_t.resize(MAX_UNITS)
	s_thr_last.resize(MAX_UNITS)
	s_thr_by.resize(MAX_UNITS)
	st_count.resize(ST_COUNT * 3)
	st_count.fill(0)
	qbuf.resize(MAX_UNITS)
	_hw = int(ceil(t.world_size.x / HASH_CELL))
	_hh = int(ceil(t.world_size.y / HASH_CELL))
	_hcells = _hw * _hh
	_hcount.resize(_hcells * TEAMS)
	_hstart.resize(_hcells * TEAMS + 1)
	_hitems.resize(MAX_UNITS)
	_load_kinds()


# --- Typene fra datafilene -------------------------------------------------------------

func _load_kinds() -> void:
	k_id.clear()
	k_cat.clear()
	for cat in ["enemies", "soldiers"]:
		for g in GameData.unit_groups(cat):
			k_id.append(str((g as Dictionary)["id"]))
			k_cat.append(cat)
	kind_count = k_id.size()
	for arr in [k_team, k_speed, k_size, k_hp, k_dmg, k_rate, k_reach, k_wall, k_keep]:
		arr.resize(kind_count)
	k_label.resize(kind_count)
	k_color.resize(kind_count)
	k_weight.resize(kind_count)
	count_kind.resize(kind_count)
	count_kind.fill(0)
	kills_kind.resize(kind_count)
	kills_kind.fill(0)
	ttk_sum.resize(kind_count)
	ttk_sum.fill(0.0)
	sync_data()


## Henter verdiene på nytt hvis Laben har endret noe. Farge og størrelse oppdateres også på enheter som lever.
func sync_data() -> void:
	if _data_version == GameData.version:
		return
	_data_version = GameData.version
	var restyle := false
	for k in kind_count:
		var d := GameData.flat(k_cat[k], k_id[k])
		k_label[k] = str(d.get("label", k_id[k]))
		k_team[k] = 1 if k_cat[k] == "enemies" else 0
		k_speed[k] = float(d.get("speed", 40.0))
		var sz := float(d.get("size", 4.0))
		var col: Color = d.get("color", Color.WHITE)
		if k_team[k] == 0:
			col.a = 0.98        # alfa litt under 1 = dine soldater (3D-visningen skiller lagene på det)
		if sz != k_size[k] or col != k_color[k]:
			restyle = true
		k_size[k] = sz
		k_color[k] = col
		k_hp[k] = float(d.get("hp", 10.0))
		k_dmg[k] = float(d.get("damage", 0.0))
		k_rate[k] = maxf(float(d.get("attack_rate", 1.0)), 0.01)
		k_reach[k] = float(d.get("reach", 8.0))
		k_wall[k] = float(d.get("wall_damage", 0.0))
		k_keep[k] = float(d.get("keep_damage", 0.0))
		k_weight[k] = maxi(WEIGHT_NAMES.find(str(d.get("weight", "light"))), 0)
	var tr := GameData.flat("traps", "_rules")
	_throw_med = float(tr.get("throw_medium", 0.5))
	_throw_heavy = float(tr.get("throw_heavy", 0.15))
	_throw_speed = maxf(float(tr.get("throw_speed", 240.0)), 1.0)
	_fall_dmg = float(tr.get("fall_damage", 15.0))
	_spread_time = float(tr.get("spread_time", 3.0))
	var sr := float(tr.get("spread_reach", 14.0))
	_spread_r2 = sr * sr
	_crowd_cap = int(GameData.num("enemies", "_crowd", "crowd_cap", 40.0))
	_push = GameData.num("enemies", "_crowd", "push", 6.0)
	_weave = GameData.num("enemies", "_crowd", "weave", 0.35)
	if restyle:
		for i in n_hi:
			if alive[i] == 1:
				_style(i)


func kind_index(id: String) -> int:
	return k_id.find(id)


func breaks_walls(k: int) -> bool:
	return k_wall[k] > 0.0


func team_count(tm: int) -> int:
	var n := 0
	for k in kind_count:
		if k_team[k] == tm:
			n += count_kind[k]
	return n


# --- Enheter inn og ut ---------------------------------------------------------

func spawn(k: int, p: Vector2, hp_mult := 1.0) -> int:
	if k < 0 or k >= kind_count:
		return -1
	var i := -1
	if free_list.size() > 0:
		i = free_list[free_list.size() - 1]
		free_list.resize(free_list.size() - 1)
	elif n_hi < MAX_UNITS:
		i = n_hi
		n_hi += 1
	else:
		return -1
	pos[i] = p
	sep[i] = Vector2.ZERO
	hp[i] = k_hp[k] * hp_mult
	kind[i] = k
	team[i] = k_team[k]
	alive[i] = 1
	hcell[i] = -1
	tgt[i] = -1
	cool[i] = 0.0
	born[i] = time
	s_any[i] = 0
	s_mask[i] = 0
	s_slow_t[i] = 0.0
	s_held_t[i] = 0.0
	s_stun_t[i] = 0.0
	s_soak_t[i] = 0.0
	s_burn_t[i] = 0.0
	s_bleed_t[i] = 0.0
	s_thr_t[i] = 0.0
	s_thr_last[i] = -1.0
	s_thr_by[i] = -1
	count += 1
	count_kind[k] += 1
	_style(i)
	return i


# Plassering + farge i tegnebufferen.
func _style(i: int) -> void:
	var o := i * 12
	var k := kind[i]
	var s := k_size[k]
	var col := k_color[k]
	ubuf[o] = s
	ubuf[o + 1] = 0.0
	ubuf[o + 2] = 0.0
	ubuf[o + 3] = pos[i].x
	ubuf[o + 4] = 0.0
	ubuf[o + 5] = s
	ubuf[o + 6] = 0.0
	ubuf[o + 7] = pos[i].y
	ubuf[o + 8] = col.r
	ubuf[o + 9] = col.g
	ubuf[o + 10] = col.b
	ubuf[o + 11] = col.a


func remove(i: int) -> void:
	if alive[i] == 0:
		return
	alive[i] = 0
	count -= 1
	count_kind[kind[i]] -= 1
	var o := i * 12
	ubuf[o] = 0.0
	ubuf[o + 5] = 0.0
	free_list.append(i)


## Skade på en enhet fra en kilde (SRC_*). Returnerer true hvis den døde.
func damage(i: int, dmg: float, src := SRC_TOWER) -> bool:
	if alive[i] == 0 or dmg <= 0.0:
		return false
	dmg_src[src] += minf(dmg, hp[i])
	hp[i] -= dmg
	if hp[i] <= 0.0:
		var k := kind[i]
		kills_kind[k] += 1
		if team[i] == 1:
			kills += 1
			ttk_sum[k] += time - born[i]
		remove(i)
		return true
	return false


func clear() -> void:
	for i in n_hi:
		remove(i)


## Fjerner alle enheter på et lag.
func clear_team(tm: int) -> void:
	for i in n_hi:
		if alive[i] == 1 and team[i] == tm:
			remove(i)


func reset_stats() -> void:
	kills = 0
	reached = 0
	keep_damage = 0.0
	kills_kind.fill(0)
	ttk_sum.fill(0.0)
	dmg_src.fill(0.0)
	st_count.fill(0)
	burn_spread = 0
	falls = 0


# --- Hovedløkka ----------------------------------------------------------------

func step(dt: float) -> void:
	sync_data()
	frame += 1
	time += dt
	var g := frame % TICK_GROUPS
	if g == 0:
		_build_hash()
	var udt := dt * TICK_GROUPS
	var fighting := team_count(0) > 0
	var has_traps := traps != null and traps.count > 0
	for i in range(g, n_hi, TICK_GROUPS):
		if alive[i] == 0:
			continue
		if team[i] == 1:
			# Felle i ruten? (trykkplate, tjære, åpen grav, tung fiende som knuser ...)
			if has_traps:
				var tr := traps.cell_trap[t.cell_at(pos[i])]
				if tr >= 0:
					traps.on_enemy(tr, i, udt)
					if alive[i] == 0:
						continue
			var st := 0
			if s_any[i] == 1:
				st = _status_tick(i, udt)
				if st == 1 or st == 3:
					continue          # død, eller i lufta / svimmel: verken slår eller går
			if fighting and _horde_fight(i, udt):
				continue
			if st == 2:
				continue              # holdt fast: kan slå, men ikke gå
			_move_horde(i, udt)
		else:
			_soldier(i, udt)


# --- Statuser -------------------------------------------------------------------

## Gir en status (ST_*) i dur sekunder. amount = andel fart borte (Slowed) eller skade per sekund (Burning, Bleeding).
## Lengste tid og sterkeste verdi vinner. Telles i st_count bare når statusen var av fra før.
func apply_status(i: int, st: int, dur: float, amount := 0.0) -> void:
	if alive[i] == 0 or dur <= 0.0:
		return
	var was := 0.0
	match st:
		ST_SLOW:
			was = s_slow_t[i]
			s_slow[i] = amount if was <= 0.0 else maxf(s_slow[i], amount)
			s_slow_t[i] = maxf(was, dur)
		ST_HELD:
			was = s_held_t[i]
			s_held_t[i] = maxf(was, dur)
		ST_SOAK:
			was = s_soak_t[i]
			s_soak_t[i] = maxf(was, dur)
		ST_BURN:
			was = s_burn_t[i]
			s_burn_dps[i] = amount if was <= 0.0 else maxf(s_burn_dps[i], amount)
			s_burn_t[i] = maxf(was, dur)
		ST_BLEED:
			was = s_bleed_t[i]
			s_bleed_dps[i] = amount if was <= 0.0 else maxf(s_bleed_dps[i], amount)
			s_bleed_t[i] = maxf(was, dur)
		ST_STUN:
			was = s_stun_t[i]
			s_stun_t[i] = maxf(was, dur)
		_:
			return
	if was <= 0.0:
		st_count[st * 3 + k_weight[kind[i]]] += 1
	s_any[i] = 1


## Kaster enheten i retning dirv, dist piksler for en lett fiende (middels og tung kortere, se felleregler).
## by = fella som kastet (får drapet hvis den lander i en kløft). Lander den på en felle, virker fella.
func throw_unit(i: int, dirv: Vector2, dist: float, by := -1) -> void:
	if alive[i] == 0 or dirv == Vector2.ZERO:
		return
	var w := k_weight[kind[i]]
	var d := dist * (_throw_med if w == W_MEDIUM else (_throw_heavy if w == W_HEAVY else 1.0))
	if d < 2.0:
		return
	if s_thr_t[i] <= 0.0:
		st_count[ST_THROWN * 3 + w] += 1
	s_thr[i] = dirv.normalized() * _throw_speed
	s_thr_t[i] = d / _throw_speed
	s_thr_last[i] = time
	s_thr_by[i] = by
	s_any[i] = 1


## Hvor mange som har fått en status (alle vekter, eller én vekt).
func status_total(st: int, w := -1) -> int:
	if w >= 0:
		return st_count[st * 3 + w]
	return st_count[st * 3] + st_count[st * 3 + 1] + st_count[st * 3 + 2]


# Teller ned statusene, gir skade over tid, sprer ild, flytter kastede enheter.
# Returnerer 0 = vanlig, 1 = døde, 2 = holdt fast (kan ikke gå), 3 = i lufta / svimmel (gjør ingenting).
func _status_tick(i: int, dt: float) -> int:
	var res := 0
	if s_burn_t[i] > 0.0:
		s_burn_t[i] -= dt
		if damage(i, s_burn_dps[i] * dt, SRC_TRAP):
			return 1
		if (i + frame) % (SEP_SLICES * TICK_GROUPS) == 0:
			_spread_fire(i)
	if s_bleed_t[i] > 0.0:
		s_bleed_t[i] -= dt
		if damage(i, s_bleed_dps[i] * dt, SRC_TRAP):
			return 1
	if s_soak_t[i] > 0.0:
		s_soak_t[i] -= dt
	if s_slow_t[i] > 0.0:
		s_slow_t[i] -= dt
	if s_thr_t[i] > 0.0:
		s_thr_t[i] -= dt
		if _fly(i, dt):
			return 1
		res = 3
	if s_stun_t[i] > 0.0:
		s_stun_t[i] -= dt
		res = 3
	if s_held_t[i] > 0.0:
		s_held_t[i] -= dt
		if res == 0:
			res = 2
	var m := 0
	if s_burn_t[i] > 0.0:
		m |= 1
	if s_held_t[i] > 0.0:
		m |= 2
	if s_stun_t[i] > 0.0:
		m |= 4
	if s_soak_t[i] > 0.0:
		m |= 8
	if s_bleed_t[i] > 0.0:
		m |= 16
	if s_slow_t[i] > 0.0:
		m |= 32
	if s_thr_t[i] > 0.0:
		m |= 64
	if m == 0:
		s_any[i] = 0
	if m != s_mask[i] or (m & 1) != 0:
		s_mask[i] = m
		_tint(i, m)
	return res


# Brennende enhet: tjærete (Soaked) naboer i samme rute i nærhetsrutenettet tar fyr.
func _spread_fire(i: int) -> void:
	var key := hcell[i]
	if key < 0:
		return
	var s := _hstart[key]
	var cnt := _hstart[key + 1] - s
	var p := pos[i]
	for m in mini(cnt, 16):
		var j := _hitems[s + m]
		if j == i or alive[j] == 0 or s_soak_t[j] <= 0.0 or s_burn_t[j] > 0.0:
			continue
		if p.distance_squared_to(pos[j]) <= _spread_r2:
			apply_status(j, ST_BURN, _spread_time, s_burn_dps[i])
			burn_spread += 1


# Kastet enhet flyr ett steg. Kløft = faller og dør. Utfor en klippe = fallskade. Mot en mur = stopper.
# Returnerer true hvis den døde.
func _fly(i: int, dt: float) -> bool:
	var p := pos[i]
	var c := t.cell_at(p)
	var np := (p + s_thr[i] * dt).clamp(Vector2.ONE, t.world_size - Vector2.ONE)
	var nc := t.cell_at(np)
	if nc != c:
		if t.chasm[nc] == 1:
			falls += 1
			var by := s_thr_by[i]
			if damage(i, hp[i] + 1.0, SRC_TRAP):
				if by >= 0 and traps != null:
					traps.credit_kill(by)
				return true
		elif not t.can_move(c, nc):
			if not t.occupied(nc) and t.eh[nc] < t.eh[c]:
				# Utfor kanten: fallskade per nivå
				falls += 1
				if damage(i, _fall_dmg * float(t.eh[c] - t.eh[nc]), SRC_TRAP):
					if s_thr_by[i] >= 0 and traps != null:
						traps.credit_kill(s_thr_by[i])
					return true
			else:
				s_thr_t[i] = 0.0      # traff en mur eller klippe: blir liggende
				return false
	pos[i] = np
	var o := i * 12
	ubuf[o + 3] = np.x
	ubuf[o + 7] = np.y
	return false


# Farge (og størrelse i lufta) etter statusene, så man ser hva som skjer med fiendene.
func _tint(i: int, m: int) -> void:
	var o := i * 12
	var k := kind[i]
	var col := k_color[k]
	if m & 1:
		col = col.lerp(Color(1.0, 0.5, 0.08) if (frame / 4 + i) % 2 == 0 else Color(1.0, 0.85, 0.3), 0.8)
	elif m & 2:
		col = col.lerp(Color(0.93, 0.95, 1.0), 0.7)
	elif m & 4:
		col = col.lerp(Color(1.0, 1.0, 0.35), 0.65)
	elif m & 8:
		col = col.lerp(Color(0.1, 0.08, 0.05), 0.65)
	elif m & 16:
		col = col.lerp(Color(0.8, 0.04, 0.04), 0.55)
	elif m & 32:
		col = col.darkened(0.25)
	var s := k_size[k] * (1.6 if (m & 64) != 0 else 1.0)
	ubuf[o] = s
	ubuf[o + 5] = s
	ubuf[o + 8] = col.r
	ubuf[o + 9] = col.g
	ubuf[o + 10] = col.b


# Fiende: står det en soldat innen rekkevidde, stopper den og slår. Returnerer true hvis den sloss.
func _horde_fight(i: int, dt: float) -> bool:
	var k := kind[i]
	if k_dmg[k] <= 0.0:
		return false
	var p := pos[i]
	var reach := k_reach[k] + k_size[k] * 0.5
	var ranged := k_reach[k] > MELEE_MAX
	var tg := tgt[i]
	if (i + frame) % (SEP_SLICES * TICK_GROUPS) == 0 or (tg >= 0 and alive[tg] == 0):
		tg = find_nearest(p, 0, int(ceil(reach / HASH_CELL)), reach * reach)
		if tg >= 0 and not ranged and t.eh[t.cell_at(pos[tg])] != t.eh[t.cell_at(p)]:
			tg = -1           # nærkamp når ikke opp på muren
		tgt[i] = tg
	if tg < 0 or alive[tg] == 0:
		return false
	var c := cool[i] - dt
	if c <= 0.0:
		var dmg := k_dmg[k]
		if ranged and t.eh[t.cell_at(pos[tg])] > t.eh[t.cell_at(p)]:
			dmg *= HeightRules.cover_factor()
		damage(tg, dmg, SRC_ENEMY)
		c += 1.0 / k_rate[k]
	cool[i] = c
	return true


# Soldat: står i ro og slår/skyter nærmeste fiende innen rekkevidde.
func _soldier(i: int, dt: float) -> void:
	var k := kind[i]
	var c := cool[i] - dt
	if c > 0.0:
		cool[i] = c
		return
	var p := pos[i]
	var ranged := k_reach[k] > MELEE_MAX
	var max_r := k_reach[k] + k_size[k] * 0.5
	if ranged:
		max_r = HeightRules.range_for(k_reach[k], Terrain.MAX_HEIGHT + 1)
	var tg := tgt[i]
	if tg < 0 or alive[tg] == 0 or (i + frame) % (SEP_SLICES * TICK_GROUPS) == 0:
		tg = find_nearest(p, 1, int(ceil(max_r / HASH_CELL)), max_r * max_r)
		tgt[i] = tg
	if tg < 0:
		cool[i] = 0.0
		return
	var levels := int(t.eh[t.cell_at(p)]) - int(t.eh[t.cell_at(pos[tg])])
	var d2 := p.distance_squared_to(pos[tg])
	if ranged:
		var r := HeightRules.range_for(k_reach[k], levels)
		if d2 > r * r:
			cool[i] = 0.0
			return
		var dmg := HeightRules.damage_for(k_dmg[k], levels)
		if towers != null:
			towers.shoot(p, tg, dmg, SRC_SOLDIER)
		else:
			damage(tg, dmg, SRC_SOLDIER)
	else:
		var r := k_reach[k] + k_size[k] * 0.5 + k_size[kind[tg]] * 0.5
		if d2 > r * r or levels != 0:
			cool[i] = 0.0
			return
		damage(tg, k_dmg[k], SRC_SOLDIER)
	cool[i] = 1.0 / k_rate[k]


func _move_horde(i: int, dt: float) -> void:
	var p := pos[i]
	var c := t.cell_at(p)
	var k := kind[i]
	if t.keep[c] == 1:
		reached += 1
		keep_damage += k_keep[k]
		remove(i)
		return
	var breaker := k_wall[k] > 0.0
	var f := breaker_field if breaker else walker_field
	var nx := f.next[c]
	# Murbryter: står den inntil muren den vil gjennom, slår den på den i stedet for å gå
	if breaker and nx >= 0 and t.breakable(nx):
		if p.distance_squared_to(t.cell_center(nx)) < Terrain.TILE * Terrain.TILE * 0.85:
			t.damage_wall(nx, k_wall[k] * dt)
			return
	var d := f.dir[c]
	if d == Vector2.ZERO and nx >= 0:
		d = (t.cell_center(nx) - p).normalized()
	var spd := k_speed[k]
	if s_any[i] == 1 and s_slow_t[i] > 0.0:
		spd *= 1.0 - s_slow[i]
	# Trengsel: er det fullt rett foran, går vandrerne saktere / stopper. Da bygger køen seg bakover
	# i stedet for at alle stables på samme punkt. Murbrytere presser seg gjennom.
	if not breaker and d != Vector2.ZERO:
		var key := int(team[i]) * _hcells + _hash_index(p + d * (HASH_CELL * 0.6))
		var dens := _hstart[key + 1] - _hstart[key]
		if dens > _crowd_cap:
			spd *= maxf(0.0, 1.0 - float(dens - _crowd_cap) / float(_crowd_cap))
	var v := d * spd
	if d != Vector2.ZERO:
		# Litt sidelengs svai per enhet, så horden går som et bredt band og ikke i rette tog
		v += Vector2(-d.y, d.x) * (sin(time * 0.8 + i * 2.399) * _weave * spd)
	if (i + frame) % (SEP_SLICES * TICK_GROUPS) == 0:
		sep[i] = _separation(i, p)
	v += sep[i]
	if v == Vector2.ZERO:
		return
	var np := _try_move(p, c, p + v * dt)
	if np == p and nx >= 0:
		# Helt stengt (hjørne mot klippe): gå rett mot neste rute
		np = _try_move(p, c, p + (t.cell_center(nx) - p).normalized() * spd * dt)
	if np != p:
		pos[i] = np
		var o := i * 12
		ubuf[o + 3] = np.x
		ubuf[o + 7] = np.y


# Flytter fra p mot np hvis terrenget tillater det; ellers gli langs kanten (bare x eller bare y).
func _try_move(p: Vector2, c: int, np: Vector2) -> Vector2:
	np = np.clamp(Vector2.ONE, t.world_size - Vector2.ONE)
	var nc := t.cell_at(np)
	if nc == c or t.can_move(c, nc):
		return np
	var px := Vector2(np.x, p.y)
	var cx := t.cell_at(px)
	if cx == c or t.can_move(c, cx):
		return px
	var py := Vector2(p.x, np.y)
	var cy := t.cell_at(py)
	if cy == c or t.can_move(c, cy):
		return py
	return p


# --- Nærhetsrutenett --------------------------------------------------------------

func _hash_index(p: Vector2) -> int:
	return clampi(int(p.y / HASH_CELL), 0, _hh - 1) * _hw + clampi(int(p.x / HASH_CELL), 0, _hw - 1)


func _build_hash() -> void:
	_hcount.fill(0)
	for i in n_hi:
		if alive[i] == 0:
			hcell[i] = -1
			continue
		var key := int(team[i]) * _hcells + _hash_index(pos[i])
		hcell[i] = key
		_hcount[key] += 1
	var total := _hcells * TEAMS
	var run := 0
	for c in total:
		_hstart[c] = run
		run += _hcount[c]
	_hstart[total] = run
	# Fyll: bruk _hcount som skrivepeker (teller ned fra slutten av hver rute)
	for i in n_hi:
		var key := hcell[i]
		if key < 0:
			continue
		_hcount[key] -= 1
		_hitems[_hstart[key] + _hcount[key]] = i


# Fiender i samme rute dytter hverandre litt fra hverandre, så de ikke klumper seg til én prikk.
func _separation(i: int, p: Vector2) -> Vector2:
	var key := hcell[i]
	if key < 0:
		return Vector2.ZERO
	var s := _hstart[key]
	var cnt := _hstart[key + 1] - s
	if cnt <= 1:
		return Vector2.ZERO
	var push := Vector2.ZERO
	var r: float = k_size[kind[i]] + 1.0
	var r2 := r * r
	var offset := (i + frame) % cnt
	for m in mini(cnt, 10):
		var j := _hitems[s + (offset + m) % cnt]
		if j == i:
			continue
		var d := p - pos[j]
		var d2 := d.length_squared()
		if d2 < r2 and d2 > 0.0001:
			var dl := sqrt(d2)
			push += d / dl * (r - dl)
	return push * _push


# Nærmeste levende enhet fra et lag innen max_d2 (tårn, soldater, fiender som slåss).
func find_nearest(p: Vector2, on_team: int, r_cells: int, max_d2: float) -> int:
	var cx := clampi(int(p.x / HASH_CELL), 0, _hw - 1)
	var cy := clampi(int(p.y / HASH_CELL), 0, _hh - 1)
	var best := -1
	var bd := max_d2
	var base := on_team * _hcells
	for gy in range(maxi(cy - r_cells, 0), mini(cy + r_cells, _hh - 1) + 1):
		for gx in range(maxi(cx - r_cells, 0), mini(cx + r_cells, _hw - 1) + 1):
			var key := base + gy * _hw + gx
			for kk in range(_hstart[key], _hstart[key + 1]):
				var j := _hitems[kk]
				var d2 := p.distance_squared_to(pos[j])
				if d2 < bd and alive[j] == 1:
					bd = d2
					best = j
	return best


## Alle levende enheter fra et lag innenfor en sirkel. Skrives i qbuf; returnerer antallet.
func query_circle(p: Vector2, r: float, on_team: int) -> int:
	var n := 0
	var r2 := r * r
	var base := on_team * _hcells
	var y0 := clampi(int((p.y - r) / HASH_CELL), 0, _hh - 1)
	var y1 := clampi(int((p.y + r) / HASH_CELL), 0, _hh - 1)
	var x0 := clampi(int((p.x - r) / HASH_CELL), 0, _hw - 1)
	var x1 := clampi(int((p.x + r) / HASH_CELL), 0, _hw - 1)
	for gy in range(y0, y1 + 1):
		for gx in range(x0, x1 + 1):
			var key := base + gy * _hw + gx
			for kk in range(_hstart[key], _hstart[key + 1]):
				var j := _hitems[kk]
				if alive[j] == 1 and p.distance_squared_to(pos[j]) <= r2:
					qbuf[n] = j
					n += 1
	return n


## Alle levende enheter fra et lag innenfor en firkant (verdenskoordinater). Skrives i qbuf; returnerer antallet.
func query_rect(r: Rect2, on_team: int) -> int:
	var n := 0
	var base := on_team * _hcells
	var y0 := clampi(int(r.position.y / HASH_CELL), 0, _hh - 1)
	var y1 := clampi(int(r.end.y / HASH_CELL), 0, _hh - 1)
	var x0 := clampi(int(r.position.x / HASH_CELL), 0, _hw - 1)
	var x1 := clampi(int(r.end.x / HASH_CELL), 0, _hw - 1)
	for gy in range(y0, y1 + 1):
		for gx in range(x0, x1 + 1):
			var key := base + gy * _hw + gx
			for kk in range(_hstart[key], _hstart[key + 1]):
				var j := _hitems[kk]
				if alive[j] == 1 and r.has_point(pos[j]):
					qbuf[n] = j
					n += 1
	return n


# Biter bygget oppå enheter: flytt dem ut til nærmeste ledige naborute. Bare rutene som nettopp ble bygget
# (enheter som har gått opp en trapp og står på en murgang, skal få stå).
func evict_from(placed: PackedInt32Array) -> void:
	if placed.is_empty():
		return
	var mark := {}
	for c in placed:
		mark[c] = true
	for i in n_hi:
		if alive[i] == 0:
			continue
		var c := t.cell_at(pos[i])
		if not mark.has(c) or not t.occupied(c):
			continue
		var best := -1
		for k in 8:
			var n := c + t.nb[k]
			if n >= 0 and n < t.cells and not t.occupied(n) and t.chasm[n] == 0 and (t.links[c] & (1 << k)) != 0:
				if best < 0 or walker_field.dist[n] < walker_field.dist[best]:
					best = n
		if best >= 0:
			pos[i] = t.cell_center(best)
			ubuf[i * 12 + 3] = pos[i].x
			ubuf[i * 12 + 7] = pos[i].y
		else:
			remove(i)
