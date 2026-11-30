class_name Towers
extends RefCounted
## Bueskyttertårn: skyter av seg selv på nærmeste fiende, med høydebonus (HeightRules):
## høyere enn målet = lengre rekkevidde og mer skade, lavere = mindre skade.
## Verdiene (rekkevidde, tid mellom skudd, skade, pilfart) kommer fra data/towers/archer_tower.json.
## Pilene ligger i tabeller og tegnes med én MultiMesh (pbuf: 8 tall per pil). Bueskytter-soldater bruker
## de samme pilene (shoot), og hver pil husker hvem som skjøt (til statistikken i Laben).

const PR_MAX := 4000
const TOWER_ID := "archer_tower"

var t: Terrain
var eng: UnitEngine
var shots := 0

var _range := 190.0
var _cool_time := 0.45
var _dmg := 6.0
var _speed := 460.0
var _data_version := -1
var _cool := {}                       # tårn (øvre venstre rute) -> nedtelling
# Borgen skyter også (bare når keep_shoots er på: i slaget, ikke i testene). Verdier i data/towers/keep.json.
var keep_shoots := false
var _keep_range := 0.0
var _keep_cool_time := 0.35
var _keep_dmg := 7.0
var _keep_roof := 2
var _keep_cool := 0.0

var pr_count := 0
var pbuf := PackedFloat32Array()
var _pr_from := PackedVector2Array()
var _pr_to := PackedVector2Array()
var _pr_tgt := PackedInt32Array()
var _pr_t := PackedFloat32Array()
var _pr_dur := PackedFloat32Array()
var _pr_dmg := PackedFloat32Array()
var _pr_src := PackedByteArray()


func _init(terrain: Terrain, engine: UnitEngine) -> void:
	t = terrain
	eng = engine
	engine.towers = self
	pbuf.resize(PR_MAX * 8)
	pbuf.fill(0.0)
	_pr_from.resize(PR_MAX)
	_pr_to.resize(PR_MAX)
	_pr_tgt.resize(PR_MAX)
	_pr_t.resize(PR_MAX)
	_pr_dur.resize(PR_MAX)
	_pr_dmg.resize(PR_MAX)
	_pr_src.resize(PR_MAX)
	_sync()


func _sync() -> void:
	if _data_version == GameData.version:
		return
	_data_version = GameData.version
	_range = GameData.num("towers", TOWER_ID, "range", 190.0)
	_cool_time = GameData.num("towers", TOWER_ID, "cooldown", 0.45)
	_dmg = GameData.num("towers", TOWER_ID, "damage", 6.0)
	_speed = maxf(GameData.num("towers", TOWER_ID, "arrow_speed", 460.0), 1.0)
	_keep_range = GameData.num("towers", "keep", "range", 0.0)
	_keep_cool_time = maxf(GameData.num("towers", "keep", "cooldown", 0.35), 0.05)
	_keep_dmg = GameData.num("towers", "keep", "damage", 7.0)
	_keep_roof = int(GameData.num("towers", "keep", "roof", 2.0))


# Borgen skyter fra midten av taket mot nærmeste fiende (høydebonus fra taket).
func _keep_step(dt: float) -> void:
	_keep_cool -= dt
	if _keep_cool > 0.0 or _keep_range <= 0.0:
		return
	var p := t.keep_center
	var top := int(t.height[t.cell_at(p)]) + _keep_roof
	var max_r := HeightRules.range_for(_keep_range, top)
	var tg := eng.find_nearest(p, 1, int(ceil(max_r / UnitEngine.HASH_CELL)), max_r * max_r)
	if tg < 0:
		_keep_cool = 0.1
		return
	var levels := top - int(t.eh[t.cell_at(eng.pos[tg])])
	var r := HeightRules.range_for(_keep_range, levels)
	if p.distance_squared_to(eng.pos[tg]) > r * r:
		_keep_cool = 0.1
		return
	_keep_cool = _keep_cool_time
	shoot(p, tg, HeightRules.damage_for(_keep_dmg, levels), UnitEngine.SRC_TOWER)


static func center_of(terrain: Terrain, anchor: int) -> Vector2:
	return (Vector2(anchor % terrain.gw, anchor / terrain.gw) + Vector2.ONE) * Terrain.TILE


# Rekkevidde fra et tårn mot et mål "levels" nivåer lavere (negativt = målet står høyere).
func range_for(levels: int) -> float:
	return HeightRules.range_for(_range, levels)


func damage_for(levels: int) -> float:
	return HeightRules.damage_for(_dmg, levels)


func step(dt: float) -> void:
	_sync()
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
		shoot(p, tg, damage_for(levels), UnitEngine.SRC_TOWER)
	if keep_shoots:
		_keep_step(dt)
	_move_arrows(dt)


## En pil mot enhet tg. src = hvem som skjøt (UnitEngine.SRC_*).
func shoot(from: Vector2, tg: int, dmg: float, src: int) -> void:
	if pr_count >= PR_MAX:
		return
	var c := pr_count
	_pr_from[c] = from
	_pr_to[c] = eng.pos[tg]
	_pr_tgt[c] = tg
	_pr_t[c] = 0.0
	_pr_dur[c] = maxf(from.distance_to(eng.pos[tg]) / _speed, 0.05)
	_pr_dmg[c] = dmg
	_pr_src[c] = src
	pr_count += 1
	shots += 1


func _move_arrows(dt: float) -> void:
	var i := 0
	while i < pr_count:
		var tg := _pr_tgt[i]
		var alive := eng.alive[tg] == 1 and eng.team[tg] == 1   # pilene skytes bare mot horden (plassen kan være gjenbrukt)
		if alive:
			_pr_to[i] = eng.pos[tg]
		var tt := _pr_t[i] + dt
		if tt >= _pr_dur[i]:
			if alive:
				eng.damage(tg, _pr_dmg[i], _pr_src[i])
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
				_pr_src[i] = _pr_src[last]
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


func clear_arrows() -> void:
	pr_count = 0
