class_name FlowField
extends RefCounted
## Ett veikart for horden: hver rute vet hvor langt det er til borgen og hvilken vei den skal gå.
## Regnet ut med Dijkstra (vektet, 8 retninger) fra borgen og utover, med høyde-reglene i Terrain.
## Bygges bare på nytt når kartet endres (mur bygget, revet eller knust).
##
## Tre slags:
##  WALKER  vanlige fiender. Murer er massive. Hvis borgen er stengt helt inne, leder kartet hver innestengt
##          del til den murbiten som ligger nærmest borgen, så de samler seg der og presser.
##  BREAKER murbrytere. Murer kan passeres, men koster etter hvor sterke de er, så de går mot det billigste
##          stedet å slå hull, og slår på muren foran seg.
##  NO_WALL bare terrenget (murer ignoreres). Brukes til å finne "murbiten nærmest borgen".

enum Mode { WALKER, BREAKER, NO_WALL }

const INF := 1 << 30
const CROWD_BASE := 1 << 22          # avstand for innestengte ruter (så de skilles fra de som når borgen)
const CROWD_SPREAD := 100            # murbiter inntil 10 ruter dårligere enn den beste er også samlingspunkter
const CROWD_SPREAD_COST := 2         # ... men koster litt mer, så de nærmest borgen fylles først
const STEP := 10                     # rett steg
const STEP_DIAG := 14                # skrått steg
const WALL_COST_DIV := 20.0          # murbryter: en mur med 300 hp koster 1 + 300/20 = 16 vanlige steg
const WALL_COST_MAX := 100
const BUCKETS := 2048                # må være større enn det dyreste enkeltsteget (14 * (1 + 100))

var mode := Mode.WALKER
var t: Terrain
var dist := PackedInt32Array()
var dir := PackedVector2Array()       # retning å gå (myk, ikke bare 8 retninger)
var next := PackedInt32Array()        # beste naborute (-1 = ingen)
var crowd_cells := PackedInt32Array() # WALKER: rutene der innestengte fiender samles
var crowd_walls := PackedInt32Array() # ... og murbiten hver av dem presser mot
var crowd_best := PackedInt32Array()  # én per innestengt del: ruten nærmest borgen (der presset er størst)
var build_ms := 0.0
var unreached := 0                    # ruter som ikke når borgen (WALKER)

var update_ms := 0.0                  # tid brukt i siste update_step
var needs_full := false               # lokal oppdatering holdt ikke: bygg alt på nytt

const UNIT_DIRS: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1),
	Vector2(0.7071068, 0.7071068), Vector2(-0.7071068, 0.7071068), Vector2(-0.7071068, -0.7071068), Vector2(0.7071068, -0.7071068)]

var _heap_k := PackedInt32Array()
var _heap_c := PackedInt32Array()
var _hn := 0
var _pop_key := 0
var _touched := PackedInt32Array()
var _touch_mark := PackedByteArray()
var _dirty_dirs := PackedInt32Array()
var _dir_flag := PackedByteArray()
var _done := PackedByteArray()
var _bhead := PackedInt32Array()
var _pcell := PackedInt32Array()
var _pnext := PackedInt32Array()
var _pn := 0


func _init(terrain: Terrain, m: Mode) -> void:
	t = terrain
	mode = m
	dist.resize(t.cells)
	dir.resize(t.cells)
	next.resize(t.cells)
	_done.resize(t.cells)
	_touch_mark.resize(t.cells)
	_touch_mark.fill(0)
	_dir_flag.resize(t.cells)
	_dir_flag.fill(0)
	_bhead.resize(BUCKETS)
	_pcell.resize(t.cells * 9 + 64)
	_pnext.resize(t.cells * 9 + 64)


# no_wall_dist: avstandene fra et NO_WALL-kart (trengs bare for WALKER, for å finne murbiten nærmest borgen).
func build(no_wall_dist: PackedInt32Array = PackedInt32Array()) -> void:
	var t0 := Time.get_ticks_usec()
	# Full ombygging: glem eventuell halvferdig lokal oppdatering
	_hn = 0
	for c in _touched:
		_touch_mark[c] = 0
	_touched.clear()
	needs_full = false
	dist.fill(INF)
	_done.fill(0)
	var seeds := PackedInt32Array()
	for c in t.cells:
		if t.keep[c] == 1:
			seeds.append(c)
	_run(seeds, 0)
	crowd_cells.clear()
	crowd_walls.clear()
	crowd_best.clear()
	unreached = 0
	if mode == Mode.WALKER and no_wall_dist.size() == t.cells:
		_lead_to_walls(no_wall_dist)
	_compute_dirs()
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0


# Dijkstra med bøtte-kø (Dial): avstandene er heltall, så vi kan sortere i "bøtter" i stedet for en heap.
# seed_extra: ekstra startavstand per frø (tom = alle starter på base).
func _run(seeds: PackedInt32Array, base: int, seed_extra: PackedInt32Array = PackedInt32Array()) -> void:
	_bhead.fill(-1)
	_pn = 0
	var pending := 0
	for m in seeds.size():
		var s := seeds[m]
		var sd := base + (seed_extra[m] if m < seed_extra.size() else 0)
		if sd < dist[s]:
			dist[s] = sd
			pending += _push(s, sd)
	var cur := base
	var gw := t.gw
	var links := t.links
	var wall := t.wall
	var nb := t.nb
	var walker := mode == Mode.WALKER
	var breaker := mode == Mode.BREAKER
	var use_walls := mode != Mode.NO_WALL
	while pending > 0:
		var b := cur & (BUCKETS - 1)
		var e := _bhead[b]
		if e < 0:
			cur += 1
			continue
		_bhead[b] = _pnext[e]
		pending -= 1
		var c := _pcell[e]
		if _done[c] == 1 or dist[c] != cur:
			continue
		_done[c] = 1
		# Enheten går fra naboen n inn i c. Den betaler for å gå inn i c (en mur koster mer for murbrytere).
		var mult := 1
		if breaker and wall[c] > 0.0:
			mult = 1 + mini(int(wall[c] / WALL_COST_DIV), WALL_COST_MAX)
		var lk := links[c]
		for k in 8:
			if (lk & (1 << k)) == 0:
				continue
			var n := c + nb[k]
			if _done[n] == 1:
				continue
			if use_walls:
				if walker and wall[n] > 0.0:
					continue
				if k >= 4:
					# Ikke skjær hjørner forbi murer på skrå
					var cx := c % gw
					var nx := n % gw
					if wall[c - cx + nx] > 0.0 or wall[n - nx + cx] > 0.0:
						continue
			var nd := cur + (STEP if k < 4 else STEP_DIAG) * mult
			if nd < dist[n]:
				dist[n] = nd
				pending += _push(n, nd)


func _push(c: int, d: int) -> int:
	if _pn >= _pcell.size():
		_pcell.resize(_pcell.size() * 2)
		_pnext.resize(_pnext.size() * 2)
	var b := d & (BUCKETS - 1)
	_pcell[_pn] = c
	_pnext[_pn] = _bhead[b]
	_bhead[b] = _pn
	_pn += 1
	return 1


# Borgen er stengt inne (for noen): finn hver innestengt del, og murbiten i kanten av den som ligger
# nærmest borgen (målt uten murer). Den ruten foran muren blir målet; resten av delen leder dit.
func _lead_to_walls(ndist: PackedInt32Array) -> void:
	var region := PackedInt32Array()
	region.resize(t.cells)
	region.fill(-1)
	var stack := PackedInt32Array()
	var members := PackedInt32Array()
	var rid := 0
	for start in t.cells:
		if dist[start] != INF or region[start] != -1 or t.chasm[start] == 1 or t.wall[start] > 0.0:
			continue
		# Fyll hele den innestengte delen
		members.clear()
		stack.clear()
		stack.append(start)
		region[start] = rid
		var best_u := -1
		var best_w := -1
		var best_score := INF
		var best_tie := INF
		while stack.size() > 0:
			var c := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			members.append(c)
			var lk := t.links[c]
			for k in 8:
				if (lk & (1 << k)) == 0:
					continue
				var n := c + t.nb[k]
				if t.wall[n] > 0.0:
					# Murbit i kanten: hvor nær borgen er den?
					if k < 4:
						var s := ndist[n]
						if s < best_score or (s == best_score and ndist[c] < best_tie):
							best_score = s
							best_tie = ndist[c]
							best_u = c
							best_w = n
					continue
				if k >= 4:
					var cx := c % t.gw
					var nx := n % t.gw
					if t.wall[c - cx + nx] > 0.0 or t.wall[n - nx + cx] > 0.0:
						continue
				if region[n] == -1 and dist[n] == INF:
					region[n] = rid
					stack.append(n)
		rid += 1
		unreached += members.size()
		if best_u < 0 or best_score >= INF:
			continue   # naturlig innestengt (f.eks. høyt fjell uten rampe): ingen vei, ingen mur å presse mot
		# Målet er ruten foran den beste murbiten, men murbiter litt lenger unna (inntil CROWD_SPREAD) er også
		# mål med litt høyere startavstand. Da fylles muren fra det beste punktet og utover, og de som kommer
		# inn fra siden stiller seg der de treffer muren, i stedet for at alle stables på én rute.
		crowd_best.append(best_u)
		var seeds := PackedInt32Array()
		var extra := PackedInt32Array()
		for c in members:
			var lk := t.links[c]
			var bw := -1
			for k in 4:
				if (lk & (1 << k)) == 0:
					continue
				var n := c + t.nb[k]
				if t.wall[n] > 0.0 and ndist[n] <= best_score + CROWD_SPREAD and (bw < 0 or ndist[n] < ndist[bw]):
					bw = n
			if bw >= 0:
				seeds.append(c)
				extra.append((ndist[bw] - best_score) * CROWD_SPREAD_COST)
				crowd_cells.append(c)
				crowd_walls.append(bw)
		_run(seeds, CROWD_BASE, extra)


# Retningen i hver rute: en myk blanding mot alle naboer som er nærmere borgen (gir bred front, ikke tog),
# pluss den beste naboen i "next".
func _compute_dirs() -> void:
	for c in t.cells:
		_dir_at(c)
	_apply_crowd_dirs()


func _dir_at(c: int) -> void:
	var dc := dist[c]
	next[c] = -1
	dir[c] = Vector2.ZERO
	if dc >= INF:
		return
	if t.keep[c] == 1:
		dir[c] = (t.keep_center - t.cell_center(c)).normalized()
		return
	var gw := t.gw
	var wall := t.wall
	var walker := mode == Mode.WALKER
	var use_walls := mode != Mode.NO_WALL
	var lk := t.links[c]
	var best := dc
	var bestn := -1
	var g := Vector2.ZERO
	for k in 8:
		if (lk & (1 << k)) == 0:
			continue
		var n := c + t.nb[k]
		var dn := dist[n]
		if dn >= dc:
			continue
		if use_walls:
			if walker and wall[n] > 0.0:
				continue
			if k >= 4:
				var cx := c % gw
				var nx := n % gw
				if wall[c - cx + nx] > 0.0 or wall[n - nx + cx] > 0.0:
					continue
		var w := float(dc - dn) / (1.0 if k < 4 else 1.41)
		g += UNIT_DIRS[k] * w
		if dn < best:
			best = dn
			bestn = n
	next[c] = bestn
	if g != Vector2.ZERO:
		dir[c] = g.normalized()


# Innestengte: målrutene peker rett inn i muren de presser mot
func _apply_crowd_dirs() -> void:
	for m in crowd_cells.size():
		var u := crowd_cells[m]
		var w := crowd_walls[m]
		next[u] = w
		dir[u] = (t.cell_center(w) - t.cell_center(u)).normalized()


# --- Lokal oppdatering når en mur forsvinner (knust eller revet) ----------------------------
# En mur som forsvinner kan bare gjøre veier kortere. Da trenger vi ikke regne ut hele kartet på nytt:
# vi senker avstandene utover fra hullet, litt per bilde (update_step), og regner retning bare der noe endret seg.
# Murer som bygges, krever fortsatt full ombygging (build).

func wall_removed(c: int) -> void:
	if mode == Mode.NO_WALL:
		return
	var gw := t.gw
	if mode == Mode.WALKER:
		# Ruten var stengt for vandrere; finn beste avstand via naboene
		var best := dist[c]
		var lk := t.links[c]
		for k in 8:
			if (lk & (1 << k)) == 0:
				continue
			var n := c + t.nb[k]
			if t.wall[n] > 0.0 or dist[n] >= INF:
				continue
			if k >= 4:
				var cx := c % gw
				var nx := n % gw
				if t.wall[c - cx + nx] > 0.0 or t.wall[n - nx + cx] > 0.0:
					continue
			var nd := dist[n] + (STEP if k < 4 else STEP_DIAG)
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
		if (t.links[c] & (1 << k)) != 0 and dist[n] < INF:
			_hpush(dist[n], n)
		_touch(n)


func busy() -> bool:
	return _hn > 0 or _touched.size() > 0


# Gjør inntil budget steg av spredningen, og oppdaterer retningene der avstandene endret seg.
func update_step(budget: int) -> void:
	var t0 := Time.get_ticks_usec()
	var gw := t.gw
	var wall := t.wall
	var walker := mode == Mode.WALKER
	var breaker := mode == Mode.BREAKER
	var pops := 0
	while _hn > 0 and pops < budget:
		var x := _hpop()
		var d := _pop_key
		pops += 1
		if d != dist[x]:
			continue
		var mult := 1
		if breaker and wall[x] > 0.0:
			mult = 1 + mini(int(wall[x] / WALL_COST_DIV), WALL_COST_MAX)
		var lk := t.links[x]
		for k in 8:
			if (lk & (1 << k)) == 0:
				continue
			var n := x + t.nb[k]
			if walker and wall[n] > 0.0:
				continue
			if k >= 4:
				var cx := x % gw
				var nx := n % gw
				if wall[x - cx + nx] > 0.0 or wall[n - nx + cx] > 0.0:
					continue
			var nd := d + (STEP if k < 4 else STEP_DIAG) * mult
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
# Står noen fortsatt og presser mot en mur som er borte (tykk mur), må hele kartet bygges på nytt.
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


# Liten binær heap (min-heap) for den lokale spredningen: startavstandene kan ligge langt fra hverandre,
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