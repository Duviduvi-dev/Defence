extends Node2D
## Stresstest for forsvarsspillet: hvor mange enheter tåler Godot samtidig?
## Alle enheter ligger i store tabeller (arrays) i stedet for å være egne noder,
## og de tegnes alle på én gang med en MultiMesh. Det er dette som gjør tusenvis mulig.
##
## Testen starter med 2000 enheter og legger til 1000 hvert ~7. sekund
## så lenge spillet holder minst 57 bilder i sekundet. Så viser den resultatet.
## Taster: Opp/Ned = +/- 1000 enheter, R = mål på nytt, Space = pause, Esc = avslutt.

# --- Verden ---
const WORLD_W := 1280.0
const WORLD_H := 720.0
const FLOW_CELL := 16.0     # rutestørrelse for veikartet fiendene følger mot borgen
const HASH_CELL := 32.0     # rutestørrelse for "hvem er i nærheten"-oppslag
const GOAL_X := 48.0        # borgen: når en fiende hit, har den sluppet gjennom

# --- Enhetstyper ---
const DEF_MELEE := 0
const DEF_RANGED := 1
const ATTACKER := 2

const RETARGET_SLICES := 8  # hver enhet leter etter nytt mål hvert 8. bilde (fordelt utover)
const SEP_SLICES := 4       # angripere dytter hverandre fra hverandre hvert 4. bilde
# Kamplogikken kjører 30 ganger i sekundet per enhet: halve hæren oppdateres hvert bilde,
# den andre halvdelen neste bilde. Da blir arbeidet jevnt fordelt og det hakker ikke.
const TICK_GROUPS := 2

# --- Tårn ---
const TOWER_RANGE := 150.0
const TOWER_COOLDOWN := 0.15
const TOWER_DMG := 6.0

# --- Prosjektiler (piler) ---
const PR_MAX := 8000
const PR_SPEED := 420.0

# --- Måling ---
const BENCH_START := 2000
const BENCH_STEP := 1000
const BENCH_MAX := 30000
const BENCH_WARMUP := 3.0
const BENCH_MEASURE := 4.0
const BENCH_FPS := 57.0

# Verdier per type: [nærkamp-forsvarer, bueskytter, angriper]
var _max_hp := PackedFloat32Array([20.0, 8.0, 10.0])
var _dmg := PackedFloat32Array([3.0, 2.0, 2.0])
var _speed := PackedFloat32Array([40.0, 0.0, 30.0])
var _range2 := PackedFloat32Array([7.0 * 7.0, 140.0 * 140.0, 7.0 * 7.0])
var _aggro2 := PackedFloat32Array([48.0 * 48.0, 140.0 * 140.0, 32.0 * 32.0])
var _search_r := PackedInt32Array([2, 5, 1])
var _cooldown := PackedFloat32Array([0.8, 1.2, 0.9])
var _size := PackedFloat32Array([4.0, 3.0, 3.5])
var _colors: Array[Color] = [Color(0.35, 0.65, 1.0), Color(0.65, 0.95, 1.0), Color(1.0, 0.32, 0.25)]

# Murer med tre åpninger (flaskehalser) og tårn bak muren
var _walls: Array[Rect2] = [
	Rect2(368, 0, 16, 96), Rect2(368, 144, 16, 192),
	Rect2(368, 384, 16, 192), Rect2(368, 624, 16, 96),
]
var _towers: Array[Vector2] = [
	Vector2(340, 80), Vector2(340, 160), Vector2(340, 320),
	Vector2(340, 400), Vector2(340, 560), Vector2(340, 640),
]

# --- Enhetene (én plass per enhet i hver tabell) ---
var n := 0
var n_def := 0
var pos := PackedVector2Array()
var home := PackedVector2Array()
var sep := PackedVector2Array()
var hp := PackedFloat32Array()
var cool := PackedFloat32Array()
var respawn := PackedFloat32Array()
var kind := PackedInt32Array()
var target := PackedInt32Array()

# --- Veikart (flow field) ---
var _fw := 0
var _fh := 0
var _blocked := PackedByteArray()
var _dist := PackedInt32Array()
var _flow := PackedVector2Array()

# --- Nærhetsrutenett: ett for angripere og ett for forsvarere ---
var _hw := 0
var _hh := 0
var _cell := PackedInt32Array()
var _a_count := PackedInt32Array()
var _d_count := PackedInt32Array()
var _a_start := PackedInt32Array()
var _d_start := PackedInt32Array()
var _a_items := PackedInt32Array()
var _d_items := PackedInt32Array()

# --- Tårn-tilstand ---
var _tw_cool := PackedFloat32Array()
var _tw_tgt := PackedInt32Array()

# --- Prosjektiler ---
var _pr_count := 0
var _pr_from := PackedVector2Array()
var _pr_to := PackedVector2Array()
var _pr_tgt := PackedInt32Array()
var _pr_t := PackedFloat32Array()
var _pr_dur := PackedFloat32Array()
var _pr_dmg := PackedFloat32Array()

# --- Tegning ---
var _unit_mm: MultiMesh
var _proj_mm: MultiMesh
var _ubuf := PackedFloat32Array()   # 12 tall per enhet: 8 for plassering, 4 for farge
var _pbuf := PackedFloat32Array()   # 8 tall per pil: bare plassering

# --- Teller og måling ---
var _frame := 0
var _paused := false
var _kills := 0
var _losses := 0
var _leaked := 0
var _sim_ms := 0.0
var _hud: Label
var _hud_timer := 0.0
var _bench_on := true
var _bench_best := 0
var _bench_clock := 0.0
var _bench_frames := 0
var _bench_time := 0.0
var _bench_sim := 0.0
var _bench_log: Array[String] = []
var _result := ""


func _ready() -> void:
	randomize()
	_build_flow()
	_hw = int(ceil(WORLD_W / HASH_CELL))
	_hh = int(ceil(WORLD_H / HASH_CELL))
	var cells := _hw * _hh
	_a_count.resize(cells)
	_d_count.resize(cells)
	_a_start.resize(cells + 1)
	_d_start.resize(cells + 1)
	_tw_cool.resize(_towers.size())
	_tw_cool.fill(0.0)
	_tw_tgt.resize(_towers.size())
	_tw_tgt.fill(-1)

	# Én tegning for alle enheter
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_unit_mm = MultiMesh.new()
	_unit_mm.transform_format = MultiMesh.TRANSFORM_2D
	_unit_mm.use_colors = true
	_unit_mm.mesh = quad
	var unit_node := MultiMeshInstance2D.new()
	unit_node.multimesh = _unit_mm
	add_child(unit_node)

	# Én tegning for alle piler (gule prikker)
	_proj_mm = MultiMesh.new()
	_proj_mm.transform_format = MultiMesh.TRANSFORM_2D
	_proj_mm.mesh = quad
	_proj_mm.instance_count = PR_MAX
	_pbuf.resize(PR_MAX * 8)
	_pbuf.fill(0.0)
	for i in range(PR_MAX):
		_pbuf[i * 8] = 2.0
		_pbuf[i * 8 + 5] = 2.0
	_proj_mm.buffer = _pbuf
	_proj_mm.visible_instance_count = 0
	var proj_node := MultiMeshInstance2D.new()
	proj_node.multimesh = _proj_mm
	proj_node.modulate = Color(1.0, 0.9, 0.5)
	add_child(proj_node)

	_pr_from.resize(PR_MAX)
	_pr_to.resize(PR_MAX)
	_pr_tgt.resize(PR_MAX)
	_pr_t.resize(PR_MAX)
	_pr_dur.resize(PR_MAX)
	_pr_dmg.resize(PR_MAX)

	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(400, 8)
	_hud.add_theme_font_size_override("font_size", 14)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 4)
	layer.add_child(_hud)

	print("Defence stress test started")
	_reset(BENCH_START)
	queue_redraw()


# Bygger veikartet: hver rute vet hvilken vei som er kortest til borgen, rundt murene.
func _build_flow() -> void:
	_fw = int(WORLD_W / FLOW_CELL)
	_fh = int(WORLD_H / FLOW_CELL)
	var cells := _fw * _fh
	_blocked.resize(cells)
	_blocked.fill(0)
	for r in _walls:
		for cy in range(_fh):
			for cx in range(_fw):
				var cr := Rect2(cx * FLOW_CELL, cy * FLOW_CELL, FLOW_CELL, FLOW_CELL)
				if cr.intersects(r):
					_blocked[cy * _fw + cx] = 1

	_dist.resize(cells)
	_dist.fill(1 << 30)
	var queue := PackedInt32Array()
	var goal_cols := int(GOAL_X / FLOW_CELL)
	for cy in range(_fh):
		for cx in range(goal_cols):
			var c := cy * _fw + cx
			if _blocked[c] == 0:
				_dist[c] = 0
				queue.append(c)
	var dx4 := PackedInt32Array([1, -1, 0, 0])
	var dy4 := PackedInt32Array([0, 0, 1, -1])
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		var cx := c % _fw
		var cy := floori(float(c) / _fw)
		for k in range(4):
			var nx := cx + dx4[k]
			var ny := cy + dy4[k]
			if nx < 0 or ny < 0 or nx >= _fw or ny >= _fh:
				continue
			var nc := ny * _fw + nx
			if _blocked[nc] == 1 or _dist[nc] <= _dist[c] + 1:
				continue
			_dist[nc] = _dist[c] + 1
			queue.append(nc)

	var dx8 := PackedInt32Array([1, -1, 0, 0, 1, 1, -1, -1])
	var dy8 := PackedInt32Array([0, 0, 1, -1, 1, -1, 1, -1])
	_flow.resize(cells)
	for cy in range(_fh):
		for cx in range(_fw):
			var c := cy * _fw + cx
			if _dist[c] == 0 and _blocked[c] == 0:
				_flow[c] = Vector2(-1, 0)
				continue
			var best := _dist[c]
			var bdir := Vector2.ZERO
			for k in range(8):
				var nx := cx + dx8[k]
				var ny := cy + dy8[k]
				if nx < 0 or ny < 0 or nx >= _fw or ny >= _fh:
					continue
				var nc := ny * _fw + nx
				if _blocked[nc] == 1:
					continue
				# Ikke skjær hjørner på murene på skrå
				if dx8[k] != 0 and dy8[k] != 0:
					if _blocked[cy * _fw + nx] == 1 or _blocked[ny * _fw + cx] == 1:
						continue
				if _dist[nc] < best:
					best = _dist[nc]
					bdir = Vector2(dx8[k], dy8[k]).normalized()
			_flow[c] = bdir


func _flow_index(p: Vector2) -> int:
	var cx := clampi(int(p.x / FLOW_CELL), 0, _fw - 1)
	var cy := clampi(int(p.y / FLOW_CELL), 0, _fh - 1)
	return cy * _fw + cx


func _blocked_at(p: Vector2) -> bool:
	if p.x < 0.0 or p.y < 0.0 or p.x >= WORLD_W or p.y >= WORLD_H:
		return true
	return _blocked[_flow_index(p)] == 1


func _wall_between(a: Vector2, b: Vector2) -> bool:
	return _blocked_at(a.lerp(b, 0.5)) or _blocked_at(a.lerp(b, 0.25)) or _blocked_at(a.lerp(b, 0.75))


# Plass i formasjonen bak muren. Nærkamp foran, bueskyttere bak.
func _slot(ranged: bool, idx: int) -> Vector2:
	var rows := 144
	var col := floori(float(idx) / rows)
	var row := idx % rows
	var y := 2.5 + row * 5.0
	if ranged:
		return Vector2(288.0 - (col % 18) * 5.0 - floori(col / 18.0) * 2.5, y)
	return Vector2(362.0 - (col % 13) * 5.0 - floori(col / 13.0) * 2.5, y)


func _attacker_spawn() -> Vector2:
	return Vector2(randf_range(1220.0, 1276.0), randf_range(4.0, WORLD_H - 4.0))


# Starter et nytt slag med et gitt antall enheter (60 % angripere, 40 % forsvarere).
func _reset(total: int) -> void:
	n = total
	var n_att := int(total * 0.6)
	n_def = n - n_att
	pos.resize(n)
	home.resize(n)
	sep.resize(n)
	hp.resize(n)
	cool.resize(n)
	respawn.resize(n)
	kind.resize(n)
	target.resize(n)
	_cell.resize(n)
	_a_items.resize(n)
	_d_items.resize(n)
	var melee_i := 0
	var ranged_i := 0
	for i in range(n):
		var k := ATTACKER
		if i < n_def:
			if i % 5 < 2:
				k = DEF_RANGED
				home[i] = _slot(true, ranged_i)
				ranged_i += 1
			else:
				k = DEF_MELEE
				home[i] = _slot(false, melee_i)
				melee_i += 1
			pos[i] = home[i]
		else:
			# Første bølge er spredt utover, så kampen starter raskt
			pos[i] = Vector2(randf_range(430.0, 1276.0), randf_range(4.0, WORLD_H - 4.0))
			home[i] = pos[i]
		kind[i] = k
		hp[i] = _max_hp[k]
		cool[i] = randf() * _cooldown[k]
		respawn[i] = 0.0
		target[i] = -1
		sep[i] = Vector2.ZERO

	_ubuf.resize(n * 12)
	for i in range(n):
		var o := i * 12
		var s := _size[kind[i]]
		var c: Color = _colors[kind[i]]
		var p := pos[i]
		_ubuf[o] = s
		_ubuf[o + 1] = 0.0
		_ubuf[o + 2] = 0.0
		_ubuf[o + 3] = p.x
		_ubuf[o + 4] = 0.0
		_ubuf[o + 5] = s
		_ubuf[o + 6] = 0.0
		_ubuf[o + 7] = p.y
		_ubuf[o + 8] = c.r
		_ubuf[o + 9] = c.g
		_ubuf[o + 10] = c.b
		_ubuf[o + 11] = c.a
	_unit_mm.instance_count = n
	_unit_mm.buffer = _ubuf

	_pr_count = 0
	_tw_tgt.fill(-1)
	# Bygg nærhetsrutenettet på nytt med en gang, så det aldri peker på enheter som ikke finnes lenger
	_build_hash()
	_kills = 0
	_losses = 0
	_leaked = 0
	_bench_clock = 0.0
	_bench_frames = 0
	_bench_time = 0.0
	_bench_sim = 0.0


func _process(delta: float) -> void:
	_frame += 1
	var t0 := Time.get_ticks_usec()
	if not _paused:
		var dt := minf(delta, 0.05)
		# Rutenettet bygges på nytt hver gang gruppe 0 skal oppdateres
		var group := _frame % TICK_GROUPS
		if group == 0:
			_build_hash()
		_update_units(group, dt * TICK_GROUPS)
		_update_towers(dt)
		_update_projectiles(dt)
		_unit_mm.buffer = _ubuf
		_proj_mm.visible_instance_count = _pr_count
		_proj_mm.buffer = _pbuf
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_sim_ms = lerpf(_sim_ms, ms, 0.05)
	if not _paused:
		_bench(delta, ms)
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.25
		_update_hud()


# Sorterer alle levende enheter inn i ruter, så vi bare trenger å se på naboruter.
func _build_hash() -> void:
	_a_count.fill(0)
	_d_count.fill(0)
	for i in range(n):
		if hp[i] <= 0.0:
			_cell[i] = -1
			continue
		var p := pos[i]
		var c := clampi(int(p.y / HASH_CELL), 0, _hh - 1) * _hw + clampi(int(p.x / HASH_CELL), 0, _hw - 1)
		_cell[i] = c
		if kind[i] == ATTACKER:
			_a_count[c] += 1
		else:
			_d_count[c] += 1
	var cells := _hw * _hh
	_a_start[0] = 0
	_d_start[0] = 0
	for c in range(cells):
		_a_start[c + 1] = _a_start[c] + _a_count[c]
		_d_start[c + 1] = _d_start[c] + _d_count[c]
	var a_fill := _a_start.duplicate()
	var d_fill := _d_start.duplicate()
	for i in range(n):
		var c := _cell[i]
		if c < 0:
			continue
		if kind[i] == ATTACKER:
			_a_items[a_fill[c]] = i
			a_fill[c] += 1
		else:
			_d_items[d_fill[c]] = i
			d_fill[c] += 1


# Finner nærmeste fiende innen max_d2. want_attacker = let blant angriperne.
func _find(p: Vector2, want_attacker: bool, r: int, max_d2: float, los: bool) -> int:
	var cx := clampi(int(p.x / HASH_CELL), 0, _hw - 1)
	var cy := clampi(int(p.y / HASH_CELL), 0, _hh - 1)
	var x0 := maxi(cx - r, 0)
	var x1 := mini(cx + r, _hw - 1)
	var y0 := maxi(cy - r, 0)
	var y1 := mini(cy + r, _hh - 1)
	var best := -1
	var bd := max_d2
	for gy in range(y0, y1 + 1):
		var row := gy * _hw
		for gx in range(x0, x1 + 1):
			var c := row + gx
			var s: int
			var e: int
			if want_attacker:
				s = _a_start[c]
				e = _a_start[c + 1]
			else:
				s = _d_start[c]
				e = _d_start[c + 1]
			for kk in range(s, e):
				var j: int = _a_items[kk] if want_attacker else _d_items[kk]
				var q := pos[j]
				var d2 := p.distance_squared_to(q)
				if d2 < bd:
					if los and _wall_between(p, q):
						continue
					bd = d2
					best = j
					if d2 < 36.0:
						return best
	return best


# Angripere dytter hverandre litt fra hverandre, så de ikke klumper seg til én prikk.
func _separation(i: int, p: Vector2) -> Vector2:
	var c := _cell[i]
	if c < 0:
		return Vector2.ZERO
	var s := _a_start[c]
	var cnt := _a_start[c + 1] - s
	if cnt <= 1:
		return Vector2.ZERO
	var push := Vector2.ZERO
	var offset := (i + _frame) % cnt
	for m in range(mini(cnt, 10)):
		var j := _a_items[s + (offset + m) % cnt]
		if j == i:
			continue
		var d := p - pos[j]
		var d2 := d.length_squared()
		if d2 < 16.0 and d2 > 0.0001:
			var dl := sqrt(d2)
			push += d / dl * (4.0 - dl)
	return push * 6.0


func _update_units(group: int, dt: float) -> void:
	for i in range(group, n, TICK_GROUPS):
		var k := kind[i]
		if hp[i] <= 0.0:
			respawn[i] -= dt
			if respawn[i] <= 0.0:
				_revive(i)
			continue
		var p := pos[i]
		var tg := target[i]
		if tg >= 0 and hp[tg] <= 0.0:
			tg = -1
		if tg >= 0:
			var anchor := home[i] if k == DEF_MELEE else p
			if anchor.distance_squared_to(pos[tg]) > _aggro2[k]:
				tg = -1
		if tg < 0 and (i + _frame) % RETARGET_SLICES == 0:
			if k == ATTACKER:
				tg = _find(p, false, _search_r[k], _aggro2[k], true)
			else:
				tg = _find(p, true, _search_r[k], _aggro2[k], k == DEF_MELEE)
		target[i] = tg

		cool[i] -= dt
		var v := Vector2.ZERO
		if tg >= 0:
			var tp := pos[tg]
			if p.distance_squared_to(tp) <= _range2[k]:
				if cool[i] <= 0.0:
					cool[i] = _cooldown[k]
					if k == DEF_RANGED:
						_shoot(p, tg, _dmg[k])
					else:
						hp[tg] -= _dmg[k]
						if hp[tg] <= 0.0:
							_kill(tg)
			elif _speed[k] > 0.0:
				v = (tp - p).normalized() * _speed[k]
		elif k == ATTACKER:
			v = _flow[_flow_index(p)] * _speed[k]
		elif k == DEF_MELEE:
			var to_h := home[i] - p
			var dl := to_h.length()
			if dl > 0.5:
				v = to_h / dl * minf(_speed[k], dl / dt)

		if k == ATTACKER:
			if (i + _frame) % SEP_SLICES == 0:
				sep[i] = _separation(i, p)
			v += sep[i]

		if v != Vector2.ZERO:
			var np := p + v * dt
			if not _blocked_at(np):
				p = np
			else:
				# Gli langs muren i stedet for å sette seg fast
				var nx := Vector2(np.x, p.y)
				var ny := Vector2(p.x, np.y)
				if not _blocked_at(nx):
					p = nx
				elif not _blocked_at(ny):
					p = ny
			pos[i] = p
			var o := i * 12
			_ubuf[o + 3] = p.x
			_ubuf[o + 7] = p.y

		if k == ATTACKER and p.x < GOAL_X:
			_leaked += 1
			_kill(i)
			_kills -= 1


func _update_towers(dt: float) -> void:
	for t in range(_towers.size()):
		var tp: Vector2 = _towers[t]
		_tw_cool[t] -= dt
		var tg := _tw_tgt[t]
		if tg >= 0 and (hp[tg] <= 0.0 or tp.distance_squared_to(pos[tg]) > TOWER_RANGE * TOWER_RANGE):
			tg = -1
		if tg < 0 and (t + _frame) % 6 == 0:
			tg = _find(tp, true, 5, TOWER_RANGE * TOWER_RANGE, false)
		_tw_tgt[t] = tg
		if tg >= 0 and _tw_cool[t] <= 0.0:
			_tw_cool[t] = TOWER_COOLDOWN
			_shoot(tp, tg, TOWER_DMG)


func _shoot(from: Vector2, tg: int, dmg: float) -> void:
	if _pr_count >= PR_MAX:
		return
	var c := _pr_count
	_pr_from[c] = from
	_pr_to[c] = pos[tg]
	_pr_tgt[c] = tg
	_pr_t[c] = 0.0
	_pr_dur[c] = maxf(from.distance_to(pos[tg]) / PR_SPEED, 0.05)
	_pr_dmg[c] = dmg
	_pr_count += 1


func _update_projectiles(dt: float) -> void:
	var i := 0
	while i < _pr_count:
		var tg := _pr_tgt[i]
		var alive := hp[tg] > 0.0
		if alive:
			_pr_to[i] = pos[tg]
		var t := _pr_t[i] + dt
		if t >= _pr_dur[i]:
			if alive:
				hp[tg] -= _pr_dmg[i]
				if hp[tg] <= 0.0:
					_kill(tg)
			# Fjern pilen: flytt den siste inn på denne plassen
			_pr_count -= 1
			var last := _pr_count
			if i != last:
				_pr_from[i] = _pr_from[last]
				_pr_to[i] = _pr_to[last]
				_pr_tgt[i] = _pr_tgt[last]
				_pr_t[i] = _pr_t[last]
				_pr_dur[i] = _pr_dur[last]
				_pr_dmg[i] = _pr_dmg[last]
			continue
		_pr_t[i] = t
		var q := _pr_from[i].lerp(_pr_to[i], t / _pr_dur[i])
		_pbuf[i * 8 + 3] = q.x
		_pbuf[i * 8 + 7] = q.y
		i += 1


func _kill(j: int) -> void:
	hp[j] = 0.0
	target[j] = -1
	if kind[j] == ATTACKER:
		respawn[j] = randf_range(0.3, 1.5)
		_kills += 1
	else:
		respawn[j] = 4.0
		_losses += 1
	var o := j * 12
	_ubuf[o] = 0.0
	_ubuf[o + 5] = 0.0


func _revive(j: int) -> void:
	var k := kind[j]
	hp[j] = _max_hp[k]
	cool[j] = randf() * _cooldown[k]
	target[j] = -1
	sep[j] = Vector2.ZERO
	var p := _attacker_spawn() if k == ATTACKER else home[j]
	pos[j] = p
	var o := j * 12
	var s := _size[k]
	_ubuf[o] = s
	_ubuf[o + 5] = s
	_ubuf[o + 3] = p.x
	_ubuf[o + 7] = p.y


# Øker antallet så lenge spillet holder 57+ bilder i sekundet.
func _bench(delta: float, ms: float) -> void:
	if not _bench_on:
		return
	_bench_clock += delta
	if _bench_clock < BENCH_WARMUP:
		return
	_bench_frames += 1
	_bench_time += delta
	_bench_sim += ms
	if _bench_time < BENCH_MEASURE:
		return
	var fps := _bench_frames / _bench_time
	var sim := _bench_sim / _bench_frames
	var line := "%d units: %.0f fps, game logic %.1f ms per frame" % [n, fps, sim]
	_bench_log.append(line)
	print("STEP " + line)
	if fps >= BENCH_FPS and n + BENCH_STEP <= BENCH_MAX:
		_bench_best = n
		_reset(n + BENCH_STEP)
	else:
		if fps >= BENCH_FPS:
			_bench_best = n
		_bench_on = false
		if _bench_best > 0:
			_result = "RESULT: about %d units at 60 fps" % _bench_best
		else:
			_result = "RESULT: under %d units at 60 fps" % BENCH_START
		print(_result)
		_reset(maxi(_bench_best, BENCH_START))


func _update_hud() -> void:
	var lines: Array[String] = []
	lines.append("DEFENCE STRESS TEST")
	lines.append("FPS: %d    Game logic: %.1f ms per frame" % [Engine.get_frames_per_second(), _sim_ms])
	lines.append("Units: %d (%d defenders, %d attackers)    Arrows in flight: %d" % [n, n_def, n - n_def, _pr_count])
	lines.append("Attackers killed: %d    Defenders lost: %d    Broke through: %d" % [_kills, _losses, _leaked])
	if _bench_on:
		lines.append("Measuring... (adds 1000 units every ~7 s while fps stays above 57)")
	else:
		lines.append(_result)
	for l in _bench_log:
		lines.append("  " + l)
	lines.append("Up/Down: +/- 1000 units   R: measure again   Space: pause   Esc: quit")
	_hud.text = "\n".join(lines)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_UP:
			_bench_on = false
			_reset(mini(n + 1000, BENCH_MAX))
		KEY_DOWN:
			_bench_on = false
			_reset(maxi(n - 1000, 1000))
		KEY_R:
			_bench_on = true
			_bench_best = 0
			_bench_log.clear()
			_result = ""
			_reset(BENCH_START)
		KEY_SPACE:
			_paused = not _paused
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://main.tscn")


# Tegner borgen, murene og tårnene (én gang).
func _draw() -> void:
	draw_rect(Rect2(0, 0, GOAL_X, WORLD_H), Color(0.22, 0.18, 0.1))
	for r in _walls:
		draw_rect(r, Color(0.55, 0.55, 0.6))
	for t in _towers:
		draw_arc(t, TOWER_RANGE, 0.0, TAU, 48, Color(1, 1, 1, 0.05), 1.0)
		draw_rect(Rect2(t - Vector2(6, 6), Vector2(12, 12)), Color(0.9, 0.8, 0.4))
