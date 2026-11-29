class_name FlowField
extends RefCounted
## Ett veikart for horden: hver rute vet hvor langt det er til borgen og hvilken vei den skal gå.
## Regnet ut med Dijkstra (vektet, 8 retninger) fra borgen og utover, med høyde-reglene og byggebitene i Terrain.
##
## Tre slags:
##  WALKER  vanlige fiender. Følger plinks: murer stenger fra bakken, men murganger, trapper og tårn kan gås på.
##          Hvis borgen er stengt helt inne, leder kartet hver innestengt del til murbitene nærmest borgen.
##  BREAKER murbrytere. Følger blinks: biter kan "gås gjennom", men koster etter hvor sterke de er, så de går mot
##          det billigste stedet å slå hull, og slår på biten foran seg.
##  NO_WALL bare terrenget (biter ignoreres). Brukes til å finne "murbiten nærmest borgen".
##
## To kopier av kartet: "front" (det enhetene bruker) og "back" (det som bygges). En full ombygging (ny bit bygget)
## gjøres litt per bilde i back (step_build), og byttes inn når den er ferdig, så det ikke hakker.
## En bit som forsvinner (knust, revet, port åpnet) kan bare gjøre veier kortere: da senkes avstandene i front
## lokalt rundt hullet (wall_removed + update_step), også litt per bilde.

enum Mode { WALKER, BREAKER, NO_WALL }

const INF := 1 << 30
const CROWD_BASE := 1 << 22          # avstand for innestengte ruter (så de skilles fra de som når borgen)
const CROWD_SPREAD := 100            # murbiter inntil 10 ruter dårligere enn den beste er også samlingspunkter
const CROWD_SPREAD_COST := 2         # ... men koster litt mer, så de nærmest borgen fylles først
const STEP := 10                     # rett steg
const STEP_DIAG := 14                # skrått steg
# Murbryter: en bit koster 1 + hp / _wall_div vanlige steg (data/pieces/_rules.json, "breaker_hp_per_step")
const WALL_COST_MAX := 100
var _wall_div := 20.0
const BUCKETS := 2048                # må være større enn det dyreste enkeltsteget (14 * (1 + 100))
const UNIT_DIRS: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1),
	Vector2(0.7071068, 0.7071068), Vector2(-0.7071068, 0.7071068), Vector2(-0.7071068, -0.7071068), Vector2(0.7071068, -0.7071068)]


var mode := Mode.WALKER
var t: Terrain
# Front: det enhetene bruker
var dist := PackedInt32Array()
var dir := PackedVector2Array()       # retning å gå (myk, ikke bare 8 retninger)
var next := PackedInt32Array()        # beste naborute (-1 = ingen)
var crowd_cells := PackedInt32Array() # WALKER: rutene der innestengte fiender samles
var crowd_walls := PackedInt32Array() # ... og murbiten hver av dem presser mot
var crowd_best := PackedInt32Array()  # én per innestengt del: ruten nærmest borgen
var unreached := 0
# Back: det som bygges (samme tabeller). Byttes med front når ombyggingen er ferdig.
# (Tabellene er medlemmer her og skrives direkte; tabeller inni et annet objekt ville blitt kopiert ved hver skriving.)
var _bdist := PackedInt32Array()
var _bdir := PackedVector2Array()
var _bnext := PackedInt32Array()
var _bcrowd_cells := PackedInt32Array()
var _bcrowd_walls := PackedInt32Array()
var _bcrowd_best := PackedInt32Array()
var _bunreached := 0
var no_wall_dist := PackedInt32Array()  # WALKER: avstander fra et NO_WALL-kart
var building := false
var build_ms := 0.0                     # samlet tid for siste fulle ombygging
var build_frames := 0                   # ... fordelt over så mange bilder
var update_ms := 0.0                    # tid brukt i siste update_step
var needs_full := false                 # lokal oppdatering holdt ikke: bygg alt på nytt

# Tilstand for ombyggingen i back (fortsetter der den slapp neste bilde)
enum Phase { RUN_KEEP, FLOOD, RUN_CROWD, DIRS, SWAP }
var _phase := Phase.RUN_KEEP
var _done := PackedByteArray()
var _bhead := PackedInt32Array()
var _pcell := PackedInt32Array()
var _pnext := PackedInt32Array()
var _pn := 0
var _pending := 0
var _cur := 0
var _region := PackedInt32Array()
var _fl_start := 0
var _fl_rid := 0
var _fl_stack := PackedInt32Array()
var _fl_members := PackedInt32Array()
var _fl_best_u := -1
var _fl_best_w := -1
var _fl_best := INF
var _fl_tie := INF
var _crowd_seeds := PackedInt32Array()
var _crowd_extra := PackedInt32Array()
var _dir_i := 0

# Tilstand for den lokale senkingen i front
var _heap_k := PackedInt32Array()
var _heap_c := PackedInt32Array()
var _hn := 0
var _pop_key := 0
var _touched := PackedInt32Array()
var _touch_mark := PackedByteArray()
var _dirty_dirs := PackedInt32Array()
var _dir_flag := PackedByteArray()


func _init(terrain: Terrain, m: Mode) -> void:
	t = terrain
	mode = m
	dist.resize(t.cells)
	dist.fill(INF)
	dir.resize(t.cells)
	next.resize(t.cells)
	next.fill(-1)
	_bdist.resize(t.cells)
	_bdir.resize(t.cells)
	_bnext.resize(t.cells)
	_done.resize(t.cells)
	_bhead.resize(BUCKETS)
	_pcell.resize(t.cells * 9 + 64)
	_pnext.resize(t.cells * 9 + 64)
	_region.resize(t.cells)
	_touch_mark.resize(t.cells)
	_touch_mark.fill(0)
	_dir_flag.resize(t.cells)
	_dir_flag.fill(0)


func _links() -> PackedByteArray:
	if mode == Mode.WALKER:
		return t.plinks
	if mode == Mode.BREAKER:
		return t.blinks
	return t.links


# Hva det koster å gå inn i ruten c (murbrytere betaler for biter de må knuse).
func _mult(c: int) -> int:
	if mode == Mode.BREAKER and t.breakable(c):
		return 1 + mini(int(t.wall[c] / _wall_div), WALL_COST_MAX)
	return 1


# --- Full ombygging ---------------------------------------------------------------------

## Bygg alt nå (ved start og i tester).
func build() -> void:
	_wall_div = maxf(GameData.num("pieces", "_rules", "breaker_hp_per_step", 20.0), 1.0)
	request_build()
	step_build(1.0e9)


## Start en ny full ombygging i back. Startes den mens en annen pågår, begynner den på nytt.
func request_build() -> void:
	_wall_div = maxf(GameData.num("pieces", "_rules", "breaker_hp_per_step", 20.0), 1.0)
	building = true
	build_ms = 0.0
	build_frames = 0
	_bdist.fill(INF)
	_bcrowd_cells.clear()
	_bcrowd_walls.clear()
	_bcrowd_best.clear()
	_bunreached = 0
	_done.fill(0)
	var seeds := PackedInt32Array()
	for c in t.cells:
		if t.keep[c] == 1:
			seeds.append(c)
	_run_start(seeds, 0, PackedInt32Array())
	_phase = Phase.RUN_KEEP


## Jobb med ombyggingen i inntil max_ms millisekunder. Returnerer true når den er ferdig og byttet inn.
func step_build(max_ms: float) -> bool:
	if not building:
		return true
	var t0 := Time.get_ticks_usec()
	var deadline := t0 + int(max_ms * 1000.0)
	while true:
		var finished := false
		match _phase:
			Phase.RUN_KEEP:
				if _run_step(deadline):
					if mode == Mode.WALKER and no_wall_dist.size() == t.cells:
						_flood_start()
						_phase = Phase.FLOOD
					else:
						_dir_i = 0
						_phase = Phase.DIRS
			Phase.FLOOD:
				if _flood_step(deadline):
					_run_start(_crowd_seeds, CROWD_BASE, _crowd_extra)
					_phase = Phase.RUN_CROWD
			Phase.RUN_CROWD:
				if _run_step(deadline):
					_dir_i = 0
					_phase = Phase.DIRS
			Phase.DIRS:
				if _dirs_step(deadline):
					_phase = Phase.SWAP
			Phase.SWAP:
				_swap()
				finished = true
		if finished or Time.get_ticks_usec() >= deadline:
			break
	build_ms += (Time.get_ticks_usec() - t0) / 1000.0
	build_frames += 1
	return not building


func _swap() -> void:
	var td := dist
	dist = _bdist
	_bdist = td
	var tv := dir
	dir = _bdir
	_bdir = tv
	var tn := next
	next = _bnext
	_bnext = tn
	var tc := crowd_cells
	crowd_cells = _bcrowd_cells
	_bcrowd_cells = tc
	var tw := crowd_walls
	crowd_walls = _bcrowd_walls
	_bcrowd_walls = tw
	var tb := crowd_best
	crowd_best = _bcrowd_best
	_bcrowd_best = tb
	unreached = _bunreached
	td = PackedInt32Array()
	tv = PackedVector2Array()
	tn = PackedInt32Array()
	tc = PackedInt32Array()
	tw = PackedInt32Array()
	tb = PackedInt32Array()
	building = false
	needs_full = false
	# Lokal senking som var i gang gjaldt det gamle kartet
	_hn = 0
	for c in _touched:
		_touch_mark[c] = 0
	_touched.clear()
	for c in _dirty_dirs:
		_dir_flag[c] = 0
	_dirty_dirs.clear()


# Dijkstra med bøtte-kø (Dial) i back, som kan stoppes og fortsette.
func _run_start(seeds: PackedInt32Array, base: int, extra: PackedInt32Array) -> void:
	_bhead.fill(-1)
	_pn = 0
	_pending = 0
	_cur = base
	for m in seeds.size():
		var s := seeds[m]
		var sd := base + (extra[m] if m < extra.size() else 0)
		if sd < _bdist[s]:
			_bdist[s] = sd
			_push(s, sd)


func _run_step(deadline: int) -> bool:
	var lks := _links()
	var nb := t.nb
	var count := 0
	while _pending > 0:
		count += 1
		if (count & 255) == 0 and Time.get_ticks_usec() >= deadline:
			return false
		var b := _cur & (BUCKETS - 1)
		var e := _bhead[b]
		if e < 0:
			_cur += 1
			continue
		_bhead[b] = _pnext[e]
		_pending -= 1
		var c := _pcell[e]
		if _done[c] == 1 or _bdist[c] != _cur:
			continue
		_done[c] = 1
		# Enheten går fra naboen n inn i c, og betaler for å gå inn i c
		var cost_mult := _mult(c)
		var lk := lks[c]
		for k in 8:
			if (lk & (1 << k)) == 0:
				continue
			var n := c + nb[k]
			if _done[n] == 1:
				continue
			var nd := _cur + (STEP if k < 4 else STEP_DIAG) * cost_mult
			if nd < _bdist[n]:
				_bdist[n] = nd
				_push(n, nd)
	return true


func _push(c: int, d: int) -> void:
	if _pn >= _pcell.size():
		_pcell.resize(_pcell.size() * 2)
		_pnext.resize(_pnext.size() * 2)
	var b := d & (BUCKETS - 1)
	_pcell[_pn] = c
	_pnext[_pn] = _bhead[b]
	_bhead[b] = _pn
	_pn += 1
	_pending += 1


# --- Innestengte deler (WALKER) ------------------------------------------------------------
# Finn hver innestengt del, og murbitene i kanten av den som ligger nærmest borgen (målt uten murer).
# Rutene foran dem blir mål; den beste fylles først.

func _flood_start() -> void:
	_region.fill(-1)
	_fl_start = 0
	_fl_rid = 0
	_fl_stack.clear()
	_fl_members.clear()
	_crowd_seeds.clear()
	_crowd_extra.clear()


func _flood_step(deadline: int) -> bool:
	var count := 0
	while true:
		if _fl_stack.size() == 0:
			if _fl_members.size() > 0:
				_flood_finish_region()
			# Neste innestengte startrute
			while _fl_start < t.cells:
				var s := _fl_start
				_fl_start += 1
				if _bdist[s] == INF and _region[s] == -1 and t.chasm[s] == 0 and not t.occupied(s):
					_region[s] = _fl_rid
					_fl_stack.append(s)
					_fl_best_u = -1
					_fl_best_w = -1
					_fl_best = INF
					_fl_tie = INF
					break
			if _fl_stack.size() == 0:
				return true
		count += 1
		if (count & 255) == 0 and Time.get_ticks_usec() >= deadline:
			return false
		var c := _fl_stack[_fl_stack.size() - 1]
		_fl_stack.resize(_fl_stack.size() - 1)
		_fl_members.append(c)
		var lk := t.plinks[c]
		var gl := t.links[c]
		for k in 8:
			var n := c + t.nb[k]
			if k < 4 and (gl & (1 << k)) != 0 and (lk & (1 << k)) == 0 and t.wall[n] > 0.0:
				# Murbit i kanten: hvor nær borgen er den?
				var sc := no_wall_dist[n]
				if sc < _fl_best or (sc == _fl_best and no_wall_dist[c] < _fl_tie):
					_fl_best = sc
					_fl_tie = no_wall_dist[c]
					_fl_best_u = c
					_fl_best_w = n
				continue
			if (lk & (1 << k)) == 0:
				continue
			if _region[n] == -1 and _bdist[n] == INF:
				_region[n] = _fl_rid
				_fl_stack.append(n)
	return true


func _flood_finish_region() -> void:
	_fl_rid += 1
	_bunreached += _fl_members.size()
	if _fl_best_u >= 0 and _fl_best < INF:
		_bcrowd_best.append(_fl_best_u)
		for c in _fl_members:
			var lk := t.plinks[c]
			var gl := t.links[c]
			var bw := -1
			for k in 4:
				var n := c + t.nb[k]
				if (gl & (1 << k)) == 0 or (lk & (1 << k)) != 0 or t.wall[n] <= 0.0:
					continue
				if no_wall_dist[n] <= _fl_best + CROWD_SPREAD and (bw < 0 or no_wall_dist[n] < no_wall_dist[bw]):
					bw = n
			if bw >= 0:
				_crowd_seeds.append(c)
				_crowd_extra.append((no_wall_dist[bw] - _fl_best) * CROWD_SPREAD_COST)
				_bcrowd_cells.append(c)
				_bcrowd_walls.append(bw)
	# Ellers: naturlig innestengt (f.eks. høyt fjell uten rampe): ingen vei, ingen mur å presse mot
	_fl_members.clear()


# --- Retninger ----------------------------------------------------------------------------------

func _dirs_step(deadline: int) -> bool:
	while _dir_i < t.cells:
		var stop := mini(_dir_i + 512, t.cells)
		for c in range(_dir_i, stop):
			_dir_at_back(c)
		_dir_i = stop
		if Time.get_ticks_usec() >= deadline:
			break
	if _dir_i < t.cells:
		return false
	for m in _bcrowd_cells.size():
		var u := _bcrowd_cells[m]
		var w := _bcrowd_walls[m]
		_bnext[u] = w
		_bdir[u] = (t.cell_center(w) - t.cell_center(u)).normalized()
	return true


# Retningen i en rute: en myk blanding mot alle naboer som er nærmere borgen (gir bred front, ikke tog),
# pluss den beste naboen i "next". _dir_at skriver i front, _dir_at_back i back (samme regning).
func _dir_at(c: int) -> void:
	var r := _dir_calc(dist, c)
	next[c] = _calc_next
	dir[c] = r


func _dir_at_back(c: int) -> void:
	var r := _dir_calc(_bdist, c)
	_bnext[c] = _calc_next
	_bdir[c] = r


var _calc_next := -1

func _dir_calc(dd: PackedInt32Array, c: int) -> Vector2:
	_calc_next = -1
	var dc := dd[c]
	if dc >= INF:
		return Vector2.ZERO
	if t.keep[c] == 1:
		return (t.keep_center - t.cell_center(c)).normalized()
	var lk := _links()[c]
	var best := dc
	var g := Vector2.ZERO
	for k in 8:
		if (lk & (1 << k)) == 0:
			continue
		var n := c + t.nb[k]
		var dn := dd[n]
		if dn >= dc:
			continue
		var w := float(dc - dn) / (1.0 if k < 4 else 1.41)
		g += UNIT_DIRS[k] * w
		if dn < best:
			best = dn
			_calc_next = n
	return g.normalized() if g != Vector2.ZERO else Vector2.ZERO

# Innestengte: målrutene peker rett inn i muren de presser mot
func _apply_crowd_dirs() -> void:
	for m in crowd_cells.size():
		var u := crowd_cells[m]
		var w := crowd_walls[m]
		next[u] = w
		dir[u] = (t.cell_center(w) - t.cell_center(u)).normalized()


# --- Lokal senking når en bit forsvinner (knust, revet, port åpnet) -------------------------------

func wall_removed(c: int) -> void:
	if mode == Mode.NO_WALL:
		return
	var lks := _links()
	# Ruten kan ha vært stengt; finn beste avstand via naboene den nå kan gå til
	var best := dist[c]
	var lk := lks[c]
	for k in 8:
		if (lk & (1 << k)) == 0:
			continue
		var n := c + t.nb[k]
		if dist[n] >= INF:
			continue
		var nd := dist[n] + (STEP if k < 4 else STEP_DIAG) * _mult(n)
		if nd < best:
			best = nd
	if best < dist[c]:
		dist[c] = best
	_touch(c)
	# Hullet og naboene sprer seg på nytt (også skrå steg forbi hjørnet som nå er åpent)
	if dist[c] < INF:
		_hpush(dist[c], c)
	for k in 8:
		var n := c + t.nb[k]
		if n < 0 or n >= t.cells:
			continue
		if dist[n] < INF:
			_hpush(dist[n], n)
		_touch(n)


func busy() -> bool:
	return _hn > 0 or _touched.size() > 0


## Gjør inntil budget steg av den lokale senkingen, og oppdaterer retningene der avstandene endret seg.
func update_step(budget: int) -> void:
	var t0 := Time.get_ticks_usec()
	var lks := _links()
	var pops := 0
	while _hn > 0 and pops < budget:
		var x := _hpop()
		var d := _pop_key
		pops += 1
		if d != dist[x]:
			continue
		var cost_mult := _mult(x)
		var lk := lks[x]
		for k in 8:
			if (lk & (1 << k)) == 0:
				continue
			var n := x + t.nb[k]
			var nd := d + (STEP if k < 4 else STEP_DIAG) * cost_mult
			if nd < dist[n]:
				dist[n] = nd
				_touch(n)
				_hpush(nd, n)
	# Retninger: endrede ruter og naboene deres (naboenes retning avhenger av avstanden her)
	var todo := mini(_touched.size(), budget)
	if todo > 0:
		var start := _touched.size() - todo
		for m in range(start, _touched.size()):
			var c := _touched[m]
			_touch_mark[c] = 0
			_dir_mark(c)
			for k in 8:
				var n := c + t.nb[k]
				if n >= 0 and n < t.cells:
					_dir_mark(n)
		_touched.resize(start)
		for c in _dirty_dirs:
			_dir_at(c)
			_dir_flag[c] = 0
		_dirty_dirs.clear()
	if _hn == 0 and _touched.size() == 0:
		_finish_crowd()
	update_ms = (Time.get_ticks_usec() - t0) / 1000.0


# Når spredningen er ferdig: innestengte deler som nå når borgen, er ikke innestengt lenger.
# Står noen fortsatt og presser mot en bit som er borte (tykk mur), må hele kartet bygges på nytt.
func _finish_crowd() -> void:
	if crowd_cells.size() == 0:
		return
	var keep_c := PackedInt32Array()
	var keep_w := PackedInt32Array()
	for m in crowd_cells.size():
		var u := crowd_cells[m]
		if dist[u] < CROWD_BASE:
			continue
		if t.wall[crowd_walls[m]] <= 0.0:
			needs_full = true
		keep_c.append(u)
		keep_w.append(crowd_walls[m])
	crowd_cells = keep_c
	crowd_walls = keep_w
	var kb := PackedInt32Array()
	for u in crowd_best:
		if dist[u] >= CROWD_BASE:
			kb.append(u)
	crowd_best = kb
	_apply_crowd_dirs()


func _touch(c: int) -> void:
	if _touch_mark[c] == 0:
		_touch_mark[c] = 1
		_touched.append(c)


func _dir_mark(c: int) -> void:
	if _dir_flag[c] == 0:
		_dir_flag[c] = 1
		_dirty_dirs.append(c)


# Liten binær heap (min-heap) for den lokale senkingen: startavstandene kan ligge langt fra hverandre,
# så bøtte-køen fra full ombygging passer ikke her.
func _hpush(k: int, c: int) -> void:
	if _hn >= _heap_k.size():
		_heap_k.resize(maxi(_heap_k.size() * 2, 1024))
		_heap_c.resize(_heap_k.size())
	var i := _hn
	_hn += 1
	while i > 0:
		var p := (i - 1) >> 1
		if _heap_k[p] <= k:
			break
		_heap_k[i] = _heap_k[p]
		_heap_c[i] = _heap_c[p]
		i = p
	_heap_k[i] = k
	_heap_c[i] = c


func _hpop() -> int:
	var c := _heap_c[0]
	_pop_key = _heap_k[0]
	_hn -= 1
	if _hn > 0:
		var lk := _heap_k[_hn]
		var lc := _heap_c[_hn]
		var i := 0
		while true:
			var l := 2 * i + 1
			if l >= _hn:
				break
			var r := l + 1
			var m := r if (r < _hn and _heap_k[r] < _heap_k[l]) else l
			if _heap_k[m] >= lk:
				break
			_heap_k[i] = _heap_k[m]
			_heap_c[i] = _heap_c[m]
			i = m
		_heap_k[i] = lk
		_heap_c[i] = lc
	return c
