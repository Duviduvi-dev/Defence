class_name Regiments
extends RefCounted
## Regimentene: blokker av soldater som får ordre sammen. Soldatene er vanlige rader i UnitEngine (lag 0);
## her ligger bare hvem som hører til hvilket regiment, formasjonen og veikartet til hvert regiment.
##  - Ordre: flytt (formasjon side om side, vendt mot der de går), hold (stå, ikke løp etter fiender),
##    trekk tilbake (til borgen), bemann muren (stiller seg opp langs en murgang eller et tårn).
##  - Ett BFS-veikart per regiment fra målet, regnet ut når ordren gis (og på nytt når murer endres, ett regiment
##    per bilde). BFS-en stopper når den har nådd alle soldatene, så korte flytt er billige.
##  - Soldatene går gjennom egne porter (Terrain.slinks) og opp trapper til murganger og tårn.
## Verdiene (størrelse, pris, avstand i formasjonen ...) ligger i data/soldiers/ og vises i Laben.

const MAX_REG := 24
const INF := 1 << 29
const SEARCH_MAX := 6000            # ruter BFS-en ser gjennom når den leter etter nærmeste mur

var t: Terrain
var eng: UnitEngine
var cells := 0

var r_used := PackedByteArray()
var r_kind := PackedInt32Array()     # enhetstype i UnitEngine
var r_def := PackedStringArray()     # soldat-id i data/soldiers/
var r_size := PackedInt32Array()     # full størrelse
var r_alive := PackedInt32Array()
var r_goal := PackedVector2Array()
var r_face := PackedVector2Array()
var r_center := PackedVector2Array()
var r_march := PackedByteArray()     # 1 = på vei (slåss bare med det som er rett foran)
var r_hold := PackedByteArray()      # 1 = holder linja (nærkamp-soldater løper ikke etter fiender)
var r_wall := PackedByteArray()      # 1 = bemanner en mur / et tårn
var r_near := PackedInt32Array()     # så mange steg fra målet går soldatene rett til plassen sin
var r_dirty := PackedByteArray()     # veikartet må regnes på nytt (murer endret)
var r_bfs_at := PackedInt32Array()   # når veikartet sist ble regnet (bilde)
var r_sel := PackedByteArray()
var r_units: Array = []              # PackedInt32Array per regiment: soldatenes plasser i UnitEngine
var r_dist: Array = []               # PackedInt32Array per regiment: steg til målet (INF = kommer ikke dit)
var r_run: Array = []                # PackedInt32Array per regiment: murgang-rutene det bemanner
var r_run_axis := PackedVector2Array()

var _spacing := 7.0
var _max_cols := 16
var _wall_rows := 2
var _arrive := 0.85
var _data_version := -1
var _walls_v := -1
var _tick := 0
var _q := PackedInt32Array()         # kø til BFS
var _mark := PackedByteArray()       # ruter med soldater (BFS-en stopper når alle er nådd)
var bfs_ms := 0.0                    # tid for siste BFS (testene)


func _init(terrain: Terrain, engine: UnitEngine) -> void:
	t = terrain
	eng = engine
	eng.regs = self
	cells = t.cells
	# (hver for seg: en pakket tabell i en liste er en kopi; nye plasser er 0)
	r_used.resize(MAX_REG)
	r_march.resize(MAX_REG)
	r_hold.resize(MAX_REG)
	r_wall.resize(MAX_REG)
	r_dirty.resize(MAX_REG)
	r_sel.resize(MAX_REG)
	r_kind.resize(MAX_REG)
	r_size.resize(MAX_REG)
	r_alive.resize(MAX_REG)
	r_near.resize(MAX_REG)
	r_bfs_at.resize(MAX_REG)
	r_def.resize(MAX_REG)
	r_goal.resize(MAX_REG)
	r_face.resize(MAX_REG)
	r_center.resize(MAX_REG)
	r_run_axis.resize(MAX_REG)
	r_units.resize(MAX_REG)
	r_dist.resize(MAX_REG)
	r_run.resize(MAX_REG)
	for ri in MAX_REG:
		r_units[ri] = PackedInt32Array()
		r_dist[ri] = PackedInt32Array()
		r_run[ri] = PackedInt32Array()
	_q.resize(cells)
	_mark.resize(cells)
	_mark.fill(0)
	_walls_v = t.walls_version
	_sync()


func _sync() -> void:
	if _data_version == GameData.version:
		return
	_data_version = GameData.version
	_spacing = maxf(GameData.num("soldiers", "_regiments", "spacing", 7.0), 1.0)
	_max_cols = maxi(int(GameData.num("soldiers", "_regiments", "max_columns", 16.0)), 2)
	_wall_rows = clampi(int(GameData.num("soldiers", "_regiments", "wall_rows", 2.0)), 1, 3)
	_arrive = GameData.num("soldiers", "_regiments", "arrive", 0.85)


## Regimentene man kan rekruttere: [{id, label, size, cost}] fra data/soldiers/.
static func defs() -> Array:
	var out: Array = []
	for g in GameData.unit_groups("soldiers"):
		var id := str((g as Dictionary)["id"])
		var d := GameData.flat("soldiers", id)
		out.append({"id": id, "label": str(d.get("regiment", d.get("label", id))),
			"size": int(d.get("regiment_size", 30)), "cost": int(d.get("cost_silver", 100))})
	return out


func label(ri: int) -> String:
	var d := GameData.flat("soldiers", r_def[ri])
	return str(d.get("regiment", d.get("label", r_def[ri])))


func count() -> int:
	var n := 0
	for ri in MAX_REG:
		n += r_used[ri]
	return n


func soldiers() -> int:
	var n := 0
	for ri in MAX_REG:
		if r_used[ri] == 1:
			n += r_alive[ri]
	return n


# --- Ruter -------------------------------------------------------------------------

## Kan en soldat stå her? (ikke kløft, palisade, borgen; ruten må henge sammen med noe)
func standable(c: int) -> bool:
	return c >= 0 and c < cells and t.chasm[c] == 0 and t.piece[c] != Terrain.P_PALISADE \
		and t.keep[c] == 0 and t.slinks[c] != 0


func is_wall_walk(c: int) -> bool:
	return c >= 0 and c < cells and (t.piece[c] == Terrain.P_STONE or t.piece[c] == Terrain.P_TOWER)


## Nærmeste rute det går an å stå på, innen maxr ruter (-1 = ingen).
func nearest_standable(p: Vector2, maxr := 4) -> int:
	var c := t.cell_at(p)
	if standable(c):
		return c
	var cx := c % t.gw
	var cy := c / t.gw
	for rad in range(1, maxr + 1):
		var best := -1
		var bd := INF
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if absi(dx) != rad and absi(dy) != rad:
					continue
				var x := cx + dx
				var y := cy + dy
				if x < 0 or y < 0 or x >= t.gw or y >= t.gh:
					continue
				var q := y * t.gw + x
				var dd := dx * dx + dy * dy
				if standable(q) and dd < bd:
					bd = dd
					best = q
		if best >= 0:
			return best
	return -1


# --- Lage og miste regimenter ------------------------------------------------------------

## Nytt regiment av soldattypen def_id ved punktet at. Returnerer regimentnummeret (0..), eller -1.
func create(def_id: String, at: Vector2, facing: Vector2) -> int:
	_sync()
	var k := eng.kind_index(def_id)
	if k < 0 or eng.k_team[k] != 0:
		return -1
	var ri := r_used.find(0)
	if ri < 0:
		return -1
	var gc := nearest_standable(at, 8)
	if gc < 0:
		return -1
	var n := maxi(int(GameData.num("soldiers", def_id, "regiment_size", 30.0)), 1)
	var units := PackedInt32Array()
	for m in n:
		var i := eng.spawn(k, t.cell_center(gc))
		if i < 0:
			break
		eng.ureg[i] = ri
		units.append(i)
	if units.is_empty():
		return -1
	r_used[ri] = 1
	r_kind[ri] = k
	r_def[ri] = def_id
	r_size[ri] = n
	r_alive[ri] = units.size()
	r_units[ri] = units
	r_goal[ri] = t.cell_center(gc) if gc != t.cell_at(at) else at
	r_face[ri] = facing.normalized() if facing.length_squared() > 0.01 else Vector2.RIGHT
	r_center[ri] = r_goal[ri]
	r_march[ri] = 0
	r_hold[ri] = 0
	r_wall[ri] = 0
	r_sel[ri] = 0
	r_dirty[ri] = 0
	r_run[ri] = PackedInt32Array()
	_assign_slots(ri)
	_bfs(ri)
	_teleport(ri)
	return ri


## Kalles av UnitEngine når en soldat dør.
func unit_lost(ri: int) -> void:
	if ri >= 0 and ri < MAX_REG:
		r_alive[ri] -= 1


func disband(ri: int) -> void:
	if r_used[ri] == 0:
		return
	for i in r_units[ri]:
		if eng.ureg[i] == ri:
			eng.remove(i)
	r_used[ri] = 0
	r_sel[ri] = 0
	r_units[ri] = PackedInt32Array()
	r_dist[ri] = PackedInt32Array()


func clear() -> void:
	for ri in MAX_REG:
		disband(ri)


# Soldatene som fortsatt lever (lista ryddes når noen har dødd).
func _units(ri: int) -> PackedInt32Array:
	var u: PackedInt32Array = r_units[ri]
	if u.size() == r_alive[ri]:
		return u
	var out := PackedInt32Array()
	for i in u:
		if eng.ureg[i] == ri and eng.alive[i] == 1:
			out.append(i)
	r_units[ri] = out
	r_alive[ri] = out.size()
	return out


## Daggry: tomme regimenter er tapt for godt; de andre fylles opp, leges og stiller seg på plassene sine.
## Returnerer navnene på regimentene som er tapt.
func reinforce() -> PackedStringArray:
	_sync()
	var lost := PackedStringArray()
	for ri in MAX_REG:
		if r_used[ri] == 0:
			continue
		var units := _units(ri)
		if units.is_empty():
			lost.append(label(ri))
			disband(ri)
			continue
		var k := r_kind[ri]
		for i in units:
			eng.hp[i] = eng.k_hp[k]
		var want := maxi(int(GameData.num("soldiers", r_def[ri], "regiment_size", float(r_size[ri]))), 1)
		r_size[ri] = want
		while units.size() < want:
			var i := eng.spawn(k, r_goal[ri])
			if i < 0:
				break
			eng.ureg[i] = ri
			units.append(i)
		r_units[ri] = units
		r_alive[ri] = units.size()
		r_march[ri] = 0
		_assign_slots(ri)
		_bfs(ri)
		_teleport(ri)
		_highlight(ri)
	return lost


# --- Ordre --------------------------------------------------------------------------

## Flytt ett regiment til goal, formasjonen vendt mot facing. instant = settes rett på plass (forberedelsen).
## Returnerer false hvis de ikke kan komme dit (da beholder de forrige ordre).
func order_move(ri: int, goal: Vector2, facing: Vector2, instant: bool) -> bool:
	if r_used[ri] == 0:
		return false
	var gc := nearest_standable(goal, 3)
	if gc < 0:
		return false
	var old := _save(ri)
	r_goal[ri] = goal if gc == t.cell_at(goal) else t.cell_center(gc)
	if facing.length_squared() > 0.01:
		r_face[ri] = facing.normalized()
	r_wall[ri] = 0
	r_run[ri] = PackedInt32Array()
	_assign_slots(ri)
	if not _bfs(ri):
		_restore(ri, old)
		return false
	_start(ri, instant)
	return true


## Flere regimenter til ett punkt: side om side på en linje vendt mot der de går (fra midten av gruppen).
## Klikkes det på en murgang eller et tårn, bemanner de muren i stedet. Returnerer hvor mange som adlød.
func order_group(list: Array[int], goal: Vector2, instant: bool) -> int:
	_sync()
	var live: Array[int] = []
	for ri in list:
		if r_used[ri] == 1:
			live.append(ri)
	if live.is_empty():
		return 0
	var gc := t.cell_at(goal)
	if is_wall_walk(gc):
		var taken := {}
		var n_ok := 0
		for ri in live:
			if man_wall(ri, gc, taken, instant):
				n_ok += 1
		return n_ok
	var cen := Vector2.ZERO
	for ri in live:
		cen += r_center[ri]
	cen /= live.size()
	var f := goal - cen
	f = r_face[live[0]] if f.length() < 30.0 else f.normalized()
	var side := Vector2(-f.y, f.x)
	live.sort_custom(func(a: int, b: int) -> bool: return r_center[a].dot(side) < r_center[b].dot(side))
	var total := 0.0
	for ri in live:
		total += width(ri) + 12.0
	var x := -total * 0.5
	var ok := 0
	for ri in live:
		var w := width(ri) + 12.0
		r_hold[ri] = 0
		if order_move(ri, goal + side * (x + w * 0.5), f, instant):
			ok += 1
		x += w
	return ok


## Hold: stopp der de står og hold linja (ingen løping etter fiender). Trykk igjen = løs opp.
func toggle_hold(ri: int) -> void:
	if r_used[ri] == 0:
		return
	if r_hold[ri] == 1:
		r_hold[ri] = 0
		return
	r_hold[ri] = 1
	if r_march[ri] == 1 and r_wall[ri] == 0:
		order_move(ri, r_center[ri], r_face[ri], false)


## Trekk tilbake: marsjer til foran borgen (på samme side som de står), vendt utover.
func fall_back(list: Array[int]) -> int:
	var cen := Vector2.ZERO
	var n := 0
	for ri in list:
		if r_used[ri] == 1:
			cen += r_center[ri]
			n += 1
	if n == 0:
		return 0
	cen /= n
	var d := cen - t.keep_center
	d = Vector2.RIGHT if d.length() < 1.0 else d.normalized()
	var half := Vector2(t.keep_rect.size) * Terrain.TILE * 0.5
	var out := absf(d.x) * half.x + absf(d.y) * half.y + Terrain.TILE * 3.0
	for ri in list:
		r_hold[ri] = 0
	return order_group(list, t.keep_center + d * out, false)


## Bemann muren: finn nærmeste murgang/tårn fra start (som ikke er tatt av et annet regiment i samme ordre)
## og still opp langs den, vendt utover. start = en murrute (klikket) eller ruten regimentet står i.
func man_wall(ri: int, start: int, taken: Dictionary, instant: bool) -> bool:
	if r_used[ri] == 0:
		return false
	_sync()
	var w := _find_wall(start, taken)
	if w < 0:
		return false
	var units := _units(ri)
	var need := ceili(float(units.size()) / float(3 * _wall_rows))
	var run := _wall_run(w, need, taken)
	if run.is_empty():
		return false
	var old := _save(ri)
	r_goal[ri] = t.cell_center(w)
	r_face[ri] = _wall_face
	r_run_axis[ri] = _wall_axis
	r_wall[ri] = 1
	r_hold[ri] = 0
	r_run[ri] = run
	_assign_slots(ri)
	if not _bfs(ri):
		_restore(ri, old)
		return false
	for c in run:
		taken[c] = true
	_start(ri, instant)
	return true


## M-tasten: hvert regiment bemanner muren nærmest seg.
func man_nearest_wall(list: Array[int], instant: bool) -> int:
	var taken := {}
	var ok := 0
	for ri in list:
		if r_used[ri] == 1 and man_wall(ri, t.cell_at(r_center[ri]), taken, instant):
			ok += 1
	return ok


func _save(ri: int) -> Array:
	return [r_goal[ri], r_face[ri], r_wall[ri], r_run[ri], r_run_axis[ri]]


func _restore(ri: int, s: Array) -> void:
	r_goal[ri] = s[0]
	r_face[ri] = s[1]
	r_wall[ri] = s[2]
	r_run[ri] = s[3]
	r_run_axis[ri] = s[4]
	_assign_slots(ri)
	_bfs(ri)


func _start(ri: int, instant: bool) -> void:
	for i in _units(ri):
		eng.tgt[i] = -1
	if instant:
		_teleport(ri)
		r_march[ri] = 0
	else:
		r_march[ri] = 1


func _teleport(ri: int) -> void:
	for i in _units(ri):
		var p := eng.slot[i]
		eng.pos[i] = p
		eng.ubuf[i * 12 + 3] = p.x
		eng.ubuf[i * 12 + 7] = p.y
	r_center[ri] = r_goal[ri]


# --- Formasjon ------------------------------------------------------------------------

func _cols(n: int) -> int:
	return clampi(ceili(sqrt(n * 2.0)), mini(4, _max_cols), _max_cols)


## Bredden på formasjonen (piksler).
func width(ri: int) -> float:
	return _cols(maxi(r_alive[ri], 1)) * _spacing


# Gir hver soldat en plass: rekker på tvers av retningen, bakover fra målet. Plasser som havner utenfor kanten,
# i en mur eller på en annen høyde trekkes inn mot målet (rett linje fra målet skal alltid gå an).
func _assign_slots(ri: int) -> void:
	var units := _units(ri)
	var n := units.size()
	if n == 0:
		return
	if r_wall[ri] == 1 and not (r_run[ri] as PackedInt32Array).is_empty():
		_assign_wall_slots(ri, units)
		return
	var cols := _cols(n)
	var f := r_face[ri]
	var side := Vector2(-f.y, f.x)
	var g := r_goal[ri]
	var gc := t.cell_at(g)
	var maxd := 0
	for m in n:
		var col := m % cols
		var row := m / cols
		var sp := g + side * (col - (cols - 1) * 0.5) * _spacing - f * row * _spacing
		sp = _fit(g, gc, sp)
		eng.slot[units[m]] = sp
		maxd = maxi(maxd, _cheb(gc, t.cell_at(sp)))
	r_near[ri] = maxd + 1


# Går fra målet g mot plassen sp i små steg; stopper før første rute man ikke kan gå til / står på feil høyde.
func _fit(g: Vector2, gc: int, sp: Vector2) -> Vector2:
	var d := sp - g
	var dl := d.length()
	if dl < 0.5:
		return sp
	var steps := int(dl / 6.0) + 1
	var prev := gc
	var last := g
	for s in range(1, steps + 1):
		var q := g + d * (float(s) / steps)
		var c := t.cell_at(q)
		if c != prev:
			if not standable(c) or t.eh[c] != t.eh[gc] or not t.can_move(prev, c, true):
				return last.lerp(g, 0.1)
			prev = c
		last = q
	return sp


func _cheb(a: int, b: int) -> int:
	return maxi(absi(a % t.gw - b % t.gw), absi(a / t.gw - b / t.gw))


# Langs en murgang: 3 soldater per rad og rute, fremste rad (mot fienden) fylles langs hele muren først.
func _assign_wall_slots(ri: int, units: PackedInt32Array) -> void:
	var run: PackedInt32Array = r_run[ri]
	var n := units.size()
	var axis := r_run_axis[ri]
	var face := r_face[ri]
	var sp := minf(_spacing, 7.0)
	var rows := clampi(ceili(float(n) / float(run.size() * 3)), _wall_rows, 3)
	rows = mini(rows, 3)
	var m := 0
	var gc := t.cell_at(r_goal[ri])
	var maxd := 0
	for row in rows:
		for c in run:
			for col in 3:
				if m >= n:
					break
				var p := t.cell_center(c) + axis * (col - 1) * sp + face * (sp - row * sp)
				eng.slot[units[m]] = p
				maxd = maxi(maxd, _cheb(gc, c))
				m += 1
	# Flere enn det er plass til: stå tett ved målet
	while m < n:
		eng.slot[units[m]] = r_goal[ri] + Vector2(float(m % 5) - 2.0, float((m / 5) % 5) - 2.0) * 3.0
		m += 1
	r_near[ri] = maxd + 1


var _wall_face := Vector2.RIGHT
var _wall_axis := Vector2.DOWN


# Nærmeste murgang-rute fra start (bredde først over soldatenes steg), som ikke er tatt.
func _find_wall(start: int, taken: Dictionary) -> int:
	if start < 0 or start >= cells:
		return -1
	if is_wall_walk(start) and not taken.has(start):
		return start
	var seen := {start: true}
	var q := PackedInt32Array([start])
	var head := 0
	while head < q.size() and head < SEARCH_MAX:
		var c := q[head]
		head += 1
		var lk := t.slinks[c]
		if is_wall_walk(start):
			lk = 255          # startet på en mur: se også på naboruter (murganger henger sammen via trapper/tårn)
		for k in 8:
			if (lk & (1 << k)) == 0:
				continue
			var x := c % t.gw + int(Terrain.DX[k])
			var y := c / t.gw + int(Terrain.DY[k])
			if x < 0 or y < 0 or x >= t.gw or y >= t.gh:
				continue
			var n := c + t.nb[k]
			if seen.has(n):
				continue
			seen[n] = true
			if is_wall_walk(n) and not taken.has(n):
				return n
			if t.slinks[n] != 0:
				q.append(n)
	return -1


# En rett bit murgang gjennom w (den lengste retningen), need ruter, nærmest w først. Tårn = de 4 tårnrutene.
# Setter _wall_face (utover, bort fra borgen) og _wall_axis.
func _wall_run(w: int, need: int, taken: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	var wp := t.cell_center(w)
	if t.piece[w] == Terrain.P_TOWER:
		var a := t.tower_at[w]
		for dy in 2:
			for dx in 2:
				out.append(a + dy * t.gw + dx)
		var tc := Towers.center_of(t, a)
		var d := tc - t.keep_center
		_wall_face = Vector2(signf(d.x), 0) if absf(d.x) >= absf(d.y) else Vector2(0, signf(d.y))
		if _wall_face == Vector2.ZERO:
			_wall_face = Vector2.RIGHT
		_wall_axis = Vector2(-_wall_face.y, _wall_face.x)
		return out
	var lh := _run_len(w, 1, 0, taken) + _run_len(w, -1, 0, taken)
	var lv := _run_len(w, 0, 1, taken) + _run_len(w, 0, -1, taken)
	var horiz := lh >= lv
	_wall_axis = Vector2.RIGHT if horiz else Vector2.DOWN
	out.append(w)
	var step := 1 if horiz else t.gw
	var a_ok := true
	var b_ok := true
	var dist := 1
	while out.size() < maxi(need, 1) and (a_ok or b_ok):
		if a_ok:
			a_ok = _run_ok(w, w + step * dist, horiz, dist, taken)
			if a_ok:
				out.append(w + step * dist)
		if b_ok and out.size() < need:
			b_ok = _run_ok(w, w - step * dist, horiz, -dist, taken)
			if b_ok:
				out.append(w - step * dist)
		dist += 1
	# Utover = siden som er lengst fra borgen
	var perp := Vector2(-_wall_axis.y, _wall_axis.x)
	if (wp + perp * Terrain.TILE).distance_squared_to(t.keep_center) < (wp - perp * Terrain.TILE).distance_squared_to(t.keep_center):
		perp = -perp
	_wall_face = perp
	return out


func _run_ok(w: int, c: int, horiz: bool, off: int, taken: Dictionary) -> bool:
	var x := w % t.gw + (off if horiz else 0)
	var y := w / t.gw + (0 if horiz else off)
	if x < 0 or y < 0 or x >= t.gw or y >= t.gh:
		return false
	return t.piece[c] == Terrain.P_STONE and t.eh[c] == t.eh[w] and not taken.has(c)


func _run_len(w: int, dx: int, dy: int, taken: Dictionary) -> int:
	var n := 0
	var x := w % t.gw
	var y := w / t.gw
	for s in 40:
		x += dx
		y += dy
		if x < 0 or y < 0 or x >= t.gw or y >= t.gh:
			break
		var c := y * t.gw + x
		if t.piece[c] != Terrain.P_STONE or t.eh[c] != t.eh[w] or taken.has(c):
			break
		n += 1
	return n


# --- Veikart per regiment ------------------------------------------------------------------

# BFS fra målet over soldatenes steg (slinks, de er like begge veier). Stopper når alle soldatene er nådd
# (og litt til). Returnerer false hvis ingen av soldatene kan komme dit.
func _bfs(ri: int) -> bool:
	var t0 := Time.get_ticks_usec()
	var d := PackedInt32Array()
	d.resize(cells)
	d.fill(INF)
	var gc := t.cell_at(r_goal[ri])
	var units := _units(ri)
	var marked := PackedInt32Array()
	for i in units:
		var c := t.cell_at(eng.pos[i])
		if _mark[c] == 0:
			_mark[c] = 1
			marked.append(c)
	var need := marked.size()
	var found := 0
	var stop_at := INF
	d[gc] = 0
	_q[0] = gc
	var head := 0
	var tail := 1
	var gw := t.gw
	var near := r_near[ri]
	while head < tail:
		var c := _q[head]
		head += 1
		var dc := d[c]
		if dc > stop_at:
			break
		if _mark[c] == 1:
			_mark[c] = 2
			found += 1
			if found == need:
				stop_at = maxi(dc, near) + 3
		var lk := t.slinks[c]
		if lk == 0:
			continue
		var nd := dc + 1
		for k in 8:
			if (lk & (1 << k)) != 0:
				var n := c + t.nb[k]
				if d[n] == INF:
					d[n] = nd
					_q[tail] = n
					tail += 1
	for c in marked:
		_mark[c] = 0
	r_dist[ri] = d
	r_bfs_at[ri] = _tick
	r_dirty[ri] = 0
	bfs_ms = (Time.get_ticks_usec() - t0) / 1000.0
	return found > 0 or need == 0


## Er ruten c så nær målet at soldaten kan gå rett til plassen sin?
func near(ri: int, c: int) -> bool:
	var d: PackedInt32Array = r_dist[ri]
	return d.size() > c and d[c] <= r_near[ri]


## Neste rute mot målet fra c (-1 = er der, eller kommer ikke dit).
func next_cell(ri: int, c: int) -> int:
	var d: PackedInt32Array = r_dist[ri]
	if d.size() <= c:
		return -1
	var best := d[c]
	if best >= INF:
		return -1
	var bn := -1
	var lk := t.slinks[c]
	for k in 8:
		if (lk & (1 << k)) != 0:
			var n := c + t.nb[k]
			if d[n] < best:
				best = d[n]
				bn = n
	return bn


# --- Hvert bilde -------------------------------------------------------------------------

## Kalles én gang per bilde: nye veikart når murene er endret (ett regiment per bilde, de som går først),
## midtpunkt og "framme"-sjekk.
func update() -> void:
	_sync()
	if t.walls_version != _walls_v:
		_walls_v = t.walls_version
		for ri in MAX_REG:
			if r_used[ri] == 1:
				r_dirty[ri] = 1
	var pick := -1
	for ri in MAX_REG:
		if r_used[ri] == 1 and r_dirty[ri] == 1:
			if r_march[ri] == 1:
				pick = ri
				break
			if pick < 0:
				pick = ri
	if pick >= 0:
		_bfs(pick)
	_tick += 1
	if _tick % 4 != 0:
		return
	for ri in MAX_REG:
		if r_used[ri] == 0:
			continue
		var units := _units(ri)
		if units.is_empty():
			continue
		var cen := Vector2.ZERO
		var there := 0
		var d: PackedInt32Array = r_dist[ri]
		var lost := false
		for i in units:
			var p := eng.pos[i]
			cen += p
			if p.distance_squared_to(eng.slot[i]) < 36.0:
				there += 1
			elif d.size() == cells and d[t.cell_at(p)] >= INF:
				lost = true       # utenfor veikartet (flyttet bort av en mur, løpt etter en fiende): regn på nytt
		if lost and _tick - r_bfs_at[ri] > 60:
			r_dirty[ri] = 1
		r_center[ri] = cen / units.size()
		if r_march[ri] == 1 and there >= int(ceil(units.size() * _arrive)):
			r_march[ri] = 0


# --- Valg -------------------------------------------------------------------------------

func set_selected(list: Array[int]) -> void:
	for ri in MAX_REG:
		var s := 1 if list.has(ri) and r_used[ri] == 1 else 0
		if s != r_sel[ri]:
			r_sel[ri] = s
			_highlight(ri)


func _highlight(ri: int) -> void:
	var a := 0.45 if r_sel[ri] == 1 else 0.0
	for i in _units(ri):
		eng.set_highlight(i, a)


## Regimentet ved punktet p (en soldat innen 10 px, eller flagget). -1 = ingen.
func regiment_at(p: Vector2) -> int:
	var j := eng.find_nearest(p, 0, 1, 100.0)
	if j >= 0 and eng.ureg[j] >= 0:
		return eng.ureg[j]
	for ri in MAX_REG:
		if r_used[ri] == 1 and (r_center[ri] + Vector2(8, -24)).distance_to(p) < 12.0:
			return ri
	return -1
