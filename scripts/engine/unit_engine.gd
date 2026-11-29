class_name UnitEngine
extends RefCounted
## Gjenbrukbar enhetsmotor (flyttet ut av stresstesten). Ingen noder per enhet:
##  - alle enheter er rader i pakkede tabeller (posisjon, hp, type, lag ...), med fri-liste for ledige plasser
##  - én MultiMesh tegner alle: ubuf har 12 tall per enhet (8 plassering + 4 farge), skrives direkte
##  - nærhetsrutenett (counting sort) per lag, bygd på nytt hver gang gruppe 0 oppdateres
##  - 30 Hz kamplogikk: TICK_GROUPS = 2, halve hæren per bilde med dobbel dt
## Enhetene følger veikartene (FlowField) og høyde-reglene i Terrain: opp ramper, aldri utfor klipper.
## Murbrytere slår på muren foran seg; knuses den, merkes terrenget og veikartene bygges på nytt.

const MAX_UNITS := 12000
const TICK_GROUPS := 2
const HASH_CELL := 40.0
const SEP_SLICES := 4               # hver enhet regner dytting fra naboer hver 4. oppdatering
const TEAMS := 2                    # 0 = dine soldater (senere), 1 = horden
const CROWD_CAP := 40               # så mange fiender før en rute i nærhetsrutenettet regnes som full

# Enhetstyper. Senere: fra datafiler.
const K_WALKER := 0
const K_BREAKER := 1
const K_SOLDIER := 2                # plassholder for dine soldater (står i ro foreløpig, ingen kamp ennå)
const KIND_NAMES := ["Walker", "Breaker", "Soldier"]
const SPEED := [46.0, 30.0, 0.0]
const SIZE := [4.0, 7.5, 5.0]
const MAX_HP := [10.0, 120.0, 30.0]
const WALL_DPS := [0.0, 20.0, 0.0]  # skade per sekund på murer
const TEAM_OF := [1, 1, 0]
# Alfa litt under 1 = dine soldater (3D-visningen skiller lagene i samme buffer på den)
const COLORS := [Color(0.62, 0.52, 1.0), Color(0.95, 0.38, 0.72), Color(0.95, 0.78, 0.4, 0.98)]

var t: Terrain
var walker_field: FlowField
var breaker_field: FlowField

var pos := PackedVector2Array()
var sep := PackedVector2Array()
var hp := PackedFloat32Array()
var kind := PackedInt32Array()
var team := PackedByteArray()
var alive := PackedByteArray()
var hcell := PackedInt32Array()     # rute i nærhetsrutenettet (-1 = ikke med)
var free_list := PackedInt32Array()
var n_hi := 0                       # høyeste brukte plass + 1
var count := 0
var count_kind := PackedInt32Array([0, 0, 0])
var ubuf := PackedFloat32Array()

var frame := 0
var time := 0.0
var reached := 0                    # fiender som nådde borgen
var kills := 0                      # fiender drept (tårn, senere soldater og feller)

# Nærhetsrutenett: nøkkel = lag * celler + rute
var _hw := 0
var _hh := 0
var _hcells := 0
var _hcount := PackedInt32Array()
var _hstart := PackedInt32Array()
var _hitems := PackedInt32Array()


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
	ubuf.resize(MAX_UNITS * 12)
	ubuf.fill(0.0)
	_hw = int(ceil(t.world_size.x / HASH_CELL))
	_hh = int(ceil(t.world_size.y / HASH_CELL))
	_hcells = _hw * _hh
	_hcount.resize(_hcells * TEAMS)
	_hstart.resize(_hcells * TEAMS + 1)
	_hitems.resize(MAX_UNITS)


# --- Enheter inn og ut ---------------------------------------------------------

func spawn(k: int, p: Vector2) -> int:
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
	hp[i] = MAX_HP[k]
	kind[i] = k
	team[i] = TEAM_OF[k]
	alive[i] = 1
	hcell[i] = -1
	count += 1
	count_kind[k] += 1
	var o := i * 12
	var s: float = SIZE[k]
	var col: Color = COLORS[k]
	ubuf[o] = s
	ubuf[o + 1] = 0.0
	ubuf[o + 2] = 0.0
	ubuf[o + 3] = p.x
	ubuf[o + 4] = 0.0
	ubuf[o + 5] = s
	ubuf[o + 6] = 0.0
	ubuf[o + 7] = p.y
	ubuf[o + 8] = col.r
	ubuf[o + 9] = col.g
	ubuf[o + 10] = col.b
	ubuf[o + 11] = col.a
	return i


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


## Skade på en enhet. Returnerer true hvis den døde.
func damage(i: int, dmg: float) -> bool:
	if alive[i] == 0:
		return false
	hp[i] -= dmg
	if hp[i] <= 0.0:
		kills += 1
		remove(i)
		return true
	return false


func clear() -> void:
	for i in n_hi:
		remove(i)


# --- Hovedløkka ----------------------------------------------------------------

func step(dt: float) -> void:
	frame += 1
	time += dt
	var g := frame % TICK_GROUPS
	if g == 0:
		_build_hash()
	var udt := dt * TICK_GROUPS
	for i in range(g, n_hi, TICK_GROUPS):
		if alive[i] == 1 and team[i] == 1:
			_move_horde(i, udt)


func _move_horde(i: int, dt: float) -> void:
	var p := pos[i]
	var c := t.cell_at(p)
	if t.keep[c] == 1:
		reached += 1
		remove(i)
		return
	var k := kind[i]
	var f := breaker_field if k == K_BREAKER else walker_field
	var nx := f.next[c]
	# Murbryter: står den inntil muren den vil gjennom, slår den på den i stedet for å gå
	if k == K_BREAKER and nx >= 0 and t.breakable(nx):
		if p.distance_squared_to(t.cell_center(nx)) < Terrain.TILE * Terrain.TILE * 0.85:
			t.damage_wall(nx, float(WALL_DPS[k]) * dt)
			return
	var d := f.dir[c]
	if d == Vector2.ZERO and nx >= 0:
		d = (t.cell_center(nx) - p).normalized()
	var spd: float = SPEED[k]
	# Trengsel: er det fullt rett foran, går vandrerne saktere / stopper. Da bygger køen seg bakover
	# i stedet for at alle stables på samme punkt. Murbrytere presser seg gjennom.
	if k == K_WALKER and d != Vector2.ZERO:
		var key := int(team[i]) * _hcells + _hash_index(p + d * (HASH_CELL * 0.6))
		var dens := _hstart[key + 1] - _hstart[key]
		if dens > CROWD_CAP:
			spd *= maxf(0.0, 1.0 - float(dens - CROWD_CAP) / float(CROWD_CAP))
	var v := d * spd
	if d != Vector2.ZERO:
		# Litt sidelengs svai per enhet, så horden går som et bredt band og ikke i rette tog
		v += Vector2(-d.y, d.x) * (sin(time * 0.8 + i * 2.399) * 0.35 * spd)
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
	var r: float = SIZE[kind[i]] + 1.0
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
	return push * 6.0


# Nærmeste enhet fra et gitt lag innen max_d2 (for kamp senere: tårn, bueskyttere).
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
