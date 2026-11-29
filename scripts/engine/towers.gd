class_name Towers
extends RefCounted
## Bueskyttertårn: skyter av seg selv på nærmeste fiende, med høydebonus fra data/pieces.json:
## høyere enn målet = lengre rekkevidde og mer skade, lavere = mindre skade.
## Pilene ligger i tabeller og tegnes med én MultiMesh (pbuf: 8 tall per pil).

const PR_MAX := 4000
const PR_SPEED := 460.0

var t: Terrain
var eng: UnitEngine
var shots := 0

var _range := 190.0
var _cool_time := 0.45
var _dmg := 6.0
var _r_per := 0.15
var _d_per := 0.10
var _d_up := -0.10
var _cool := {}                       # tårn (øvre venstre rute) -> nedtelling

var pr_count := 0
var pbuf := PackedFloat32Array()
var _pr_from := PackedVector2Array()
var _pr_to := PackedVector2Array()
var _pr_tgt := PackedInt32Array()
var _pr_t := PackedFloat32Array()
var _pr_dur := PackedFloat32Array()
var _pr_dmg := PackedFloat32Array()


func _init(terrain: Terrain, engine: UnitEngine) -> void:
	t = terrain
	eng = engine
	var d := Terrain.piece_def(Terrain.P_TOWER)
	_range = float(d.get("range", _range))
	_cool_time = float(d.get("cooldown", _cool_time))
	_dmg = float(d.get("damage", _dmg))
	var hb: Dictionary = Terrain.defs().get("height_bonus", {})
	_r_per = float(hb.get("range_per_level", _r_per))
	_d_per = float(hb.get("damage_per_level", _d_per))
	_d_up = float(hb.get("damage_up_per_level", _d_up))
	pbuf.resize(PR_MAX * 8)
	pbuf.fill(0.0)
	_pr_from.resize(PR_MAX)
	_pr_to.resize(PR_MAX)
	_pr_tgt.resize(PR_MAX)
	_pr_t.resize(PR_MAX)
	_pr_dur.resize(PR_MAX)
	_pr_dmg.resize(PR_MAX)


static func center_of(terrain: Terrain, anchor: int) -> Vector2:
	return (Vector2(anchor % terrain.gw, anchor / terrain.gw) + Vector2.ONE) * Terrain.TILE


# Rekkevidde fra et tårn mot et mål "levels" nivåer lavere (negativt = målet står høyere).
func range_for(levels: int) -> float:
	return _range * (1.0 + _r_per * maxf(float(levels), 0.0))


func damage_for(levels: int) -> float:
	if levels >= 0:
		return _dmg * (1.0 + _d_per * levels)
	return maxf(_dmg * (1.0 + _d_up * -levels), _dmg * 0.25)


func step(dt: float) -> void:
	var max_r := range_for(Terrain.MAX_HEIGHT + 2)
	var r_cells := int(ceil(max_r / UnitEngine.HASH_CELL))
	for a in t.towers:
		var cd: float = _cool.get(a, 0.0) - dt
		if cd > 0.0:
			_cool[a] = cd
			continue
		var p := center_of(t, a)
		var tg := eng.find_nearest(p, 1, r_cells, max_r * max_r)
		if tg < 0:
			_cool[a] = 0.1
			continue
		var levels := int(t.eh[a]) - int(t.eh[t.cell_at(eng.pos[tg])])
		var r := range_for(levels)
		if p.distance_squared_to(eng.pos[tg]) > r * r:
			_cool[a] = 0.1
			continue
		_cool[a] = _cool_time
		_shoot(p, tg, damage_for(levels))
	_move_arrows(dt)


func _shoot(from: Vector2, tg: int, dmg: float) -> void:
	if pr_count >= PR_MAX:
		return
	var c := pr_count
	_pr_from[c] = from
	_pr_to[c] = eng.pos[tg]
	_pr_tgt[c] = tg
	_pr_t[c] = 0.0
	_pr_dur[c] = maxf(from.distance_to(eng.pos[tg]) / PR_SPEED, 0.05)
	_pr_dmg[c] = dmg
	pr_count += 1
	shots += 1


func _move_arrows(dt: float) -> void:
	var i := 0
	while i < pr_count:
		var tg := _pr_tgt[i]
		var alive := eng.alive[tg] == 1
		if alive:
			_pr_to[i] = eng.pos[tg]
		var tt := _pr_t[i] + dt
		if tt >= _pr_dur[i]:
			if alive:
				eng.damage(tg, _pr_dmg[i])
			# Fjern pilen: flytt den siste inn på denne plassen
			pr_count -= 1
			var last := pr_count
			if i != last:
				_pr_from[i] = _pr_from[last]
				_pr_to[i] = _pr_to[last]
				_pr_tgt[i] = _pr_tgt[last]
				_pr_t[i] = _pr_t[last]
				_pr_dur[i] = _pr_dur[last]
				_pr_dmg[i] = _pr_dmg[last]
			continue
		_pr_t[i] = tt
		var q := _pr_from[i].lerp(_pr_to[i], tt / _pr_dur[i])
		var d := (_pr_to[i] - _pr_from[i]).normalized()
		# Pilen: en tynn strek i fartsretningen (rotert firkant: 7 x 1.5)
		var o := i * 8
		pbuf[o] = d.x * 7.0
		pbuf[o + 1] = -d.y * 1.5
		pbuf[o + 2] = 0.0
		pbuf[o + 3] = q.x
		pbuf[o + 4] = d.y * 7.0
		pbuf[o + 5] = d.x * 1.5
		pbuf[o + 6] = 0.0
		pbuf[o + 7] = q.y
		i += 1


func forget(anchor: int) -> void:
	_cool.erase(anchor)
