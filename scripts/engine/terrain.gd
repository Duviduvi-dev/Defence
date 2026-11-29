class_name Terrain
extends RefCounted
## Kartet som rutenett. Hver rute har en høyde (0 bakke, 1 forhøyning, 2 høyt), kan være kløft (ingen kan gå der),
## rampe (kobler en høyde til den over), borg eller mur. Leses fra en JSON-fil i data/maps/.
## Ingen noder her, bare tabeller, så både enhetsmotoren og veikartene (FlowField) kan bruke det.
##
## Regel for å gå: samme høyde = ok. Én høyde opp/ned = bare via en rampe som peker riktig vei.
## Ellers er det en klippe. Skrått (diagonalt) bare når alle fire rutene har samme høyde.

const TILE := 24
const MAX_HEIGHT := 2
# Nabo-retninger: 0 Ø, 1 S, 2 V, 3 N, 4 SØ, 5 SV, 6 NV, 7 NØ
const DX := [1, 0, -1, 0, 1, -1, -1, 1]
const DY := [0, 1, 0, -1, 1, 1, -1, -1]
const RAMP_UP := {"e": 0, "s": 1, "w": 2, "n": 3}

var gw := 0
var gh := 0
var cells := 0
var world_size := Vector2.ZERO
var info: Dictionary = {}

var height := PackedByteArray()
var chasm := PackedByteArray()       # 1 = kløft
var ramp := PackedByteArray()        # 0 = ingen rampe, ellers 1 + retningen oppover (0..3)
var keep := PackedByteArray()        # 1 = borgen
var spawn := PackedByteArray()       # 1 = her kommer horden inn
var wall := PackedFloat32Array()     # murens hp, 0 = ingen mur
var links := PackedByteArray()       # bit k = terrenget lar deg gå til nabo k (murer ikke regnet med)
var nb := PackedInt32Array()         # forskyvning i tabellen for hver av de 8 retningene

var keep_rect := Rect2i()
var keep_center := Vector2.ZERO
var spawns: Array[Rect2i] = []
var ramp_rects: Array = []           # [Rect2i, retning oppover, lav høyde] (til tegning)
var test_wall := Rect2i()            # forhåndsmur for testen (tasten G)
var wall_hp := 300.0

var walls_version := 0               # øker når en mur bygges/rives/knuses
var wall_hp_version := 0            # øker når en mur tar skade (bare for tegning)
var walls_changed := false           # en mur ble bygget: veikartene må bygges helt på nytt
var opened := PackedInt32Array()     # murer som forsvant (knust/revet): veikartene oppdateres bare rundt dem
var walls_broken := 0


static func load_map(path: String) -> Terrain:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Terrain: could not open " + path)
		return null
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		push_error("Terrain: bad JSON in " + path)
		return null
	var t := Terrain.new()
	t._build(data)
	return t


func _build(d: Dictionary) -> void:
	info = d
	var sz: Array = d.get("size", [100, 60])
	gw = int(sz[0])
	gh = int(sz[1])
	cells = gw * gh
	world_size = Vector2(gw * TILE, gh * TILE)
	height.resize(cells)
	height.fill(clampi(int(d.get("base_height", 0)), 0, MAX_HEIGHT))
	chasm.resize(cells)
	chasm.fill(0)
	ramp.resize(cells)
	ramp.fill(0)
	keep.resize(cells)
	keep.fill(0)
	spawn.resize(cells)
	spawn.fill(0)
	wall.resize(cells)
	wall.fill(0.0)
	wall_hp = float(d.get("wall_hp", 300.0))
	nb.resize(8)
	for k in 8:
		nb[k] = int(DY[k]) * gw + int(DX[k])

	# Lagene males i rekkefølge: høyde-firkanter og kløfter. Rampene til slutt, fordi de trenger høyden rundt seg.
	var layers: Array = d.get("layers", [])
	for l in layers:
		var layer: Dictionary = l
		if layer.has("height"):
			var r := _rect(layer.get("rect", [0, 0, 0, 0]))
			_fill(height, r, clampi(int(layer["height"]), 0, MAX_HEIGHT))
		elif layer.has("chasm"):
			_fill(chasm, _rect(layer["chasm"]), 1)
	for l in layers:
		var layer: Dictionary = l
		if layer.has("ramp"):
			_add_ramp(_rect(layer["ramp"]), str(layer.get("up", "e")))

	keep_rect = _rect(d.get("keep", [2, 2, 4, 4]))
	_fill(keep, keep_rect, 1)
	keep_center = (Vector2(keep_rect.position) + Vector2(keep_rect.size) * 0.5) * TILE
	for s in d.get("spawns", []):
		var r := _rect(s)
		spawns.append(r)
		_fill(spawn, r, 1)
	test_wall = _rect(d.get("test_wall", [0, 0, 0, 0]))
	_compute_links()


func _rect(a: Array) -> Rect2i:
	var r := Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
	return r.intersection(Rect2i(0, 0, gw, gh))


func _fill(arr: PackedByteArray, r: Rect2i, v: int) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			arr[y * gw + x] = v


# En rampe er lav høyde i hele firkanten og kobler til ruten rett bortenfor den øvre kanten.
func _add_ramp(r: Rect2i, up: String) -> void:
	var dirn: int = RAMP_UP.get(up, 0)
	# Høyden på toppen: ruten midt bortenfor den øvre kanten
	var mid := r.position + r.size / 2
	var top := mid
	match dirn:
		0: top = Vector2i(r.end.x, mid.y)
		1: top = Vector2i(mid.x, r.end.y)
		2: top = Vector2i(r.position.x - 1, mid.y)
		3: top = Vector2i(mid.x, r.position.y - 1)
	top = top.clamp(Vector2i.ZERO, Vector2i(gw - 1, gh - 1))
	var low := maxi(int(height[top.y * gw + top.x]) - 1, 0)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := y * gw + x
			height[c] = low
			ramp[c] = 1 + dirn
			chasm[c] = 0
	ramp_rects.append([r, dirn, low])


# Regner ut hvilke naboer terrenget lar deg gå til fra hver rute (kalles når terrenget endres, ikke for murer).
func _compute_links() -> void:
	links.resize(cells)
	links.fill(0)
	for y in gh:
		for x in gw:
			var c := y * gw + x
			if chasm[c] == 1:
				continue
			var m := 0
			for k in 4:
				var nx: int = x + int(DX[k])
				var ny: int = y + int(DY[k])
				if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
					continue
				if _step_ok(c, c + nb[k], k):
					m |= 1 << k
			for k in range(4, 8):
				var nx: int = x + int(DX[k])
				var ny: int = y + int(DY[k])
				if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
					continue
				var n := c + nb[k]
				var m1 := y * gw + nx
				var m2 := ny * gw + x
				if chasm[n] == 1 or chasm[m1] == 1 or chasm[m2] == 1:
					continue
				var h := height[c]
				if height[n] == h and height[m1] == h and height[m2] == h:
					m |= 1 << k
			links[c] = m


# Rett steg fra a til nabo b i retning k (0..3).
func _step_ok(a: int, b: int, k: int) -> bool:
	if chasm[b] == 1:
		return false
	var dh := int(height[b]) - int(height[a])
	if dh == 0:
		return true
	if dh == 1:
		return ramp[a] == 1 + k                 # a er en rampe som peker opp mot b
	if dh == -1:
		return ramp[b] == 1 + ((k + 2) % 4)     # b er en rampe som peker opp mot a
	return false


# --- Hjelpere -------------------------------------------------------------------

func cell_at(p: Vector2) -> int:
	var x := clampi(int(p.x / TILE), 0, gw - 1)
	var y := clampi(int(p.y / TILE), 0, gh - 1)
	return y * gw + x


func cell_center(c: int) -> Vector2:
	return Vector2((c % gw) + 0.5, (c / gw) + 0.5) * TILE


func dir_index(dx: int, dy: int) -> int:
	for k in 8:
		if int(DX[k]) == dx and int(DY[k]) == dy:
			return k
	return -1


# Kan en enhet gå fra rute a til rute b (naboer, også skrått)? Murer stopper alle.
# Står enheten selv i en mur (muren ble bygget oppå den), får den gå ut.
func can_move(a: int, b: int) -> bool:
	if a == b:
		return true
	var ax := a % gw
	var bx := b % gw
	var dx := bx - ax
	var dy := (b / gw) - (a / gw)
	if dx < -1 or dx > 1 or dy < -1 or dy > 1:
		return false
	if dx == 0 or dy == 0:
		var k := 0 if dx == 1 else (2 if dx == -1 else (1 if dy == 1 else 3))
		return (links[a] & (1 << k)) != 0 and wall[b] <= 0.0
	# Skrått: gå via en av de to rette nabo-rutene
	var m1 := a + dx
	var m2 := a + dy * gw
	return (can_move(a, m1) and can_move(m1, b)) or (can_move(a, m2) and can_move(m2, b))


func can_build_wall(c: int) -> bool:
	return c >= 0 and c < cells and chasm[c] == 0 and keep[c] == 0 and spawn[c] == 0


func set_wall(c: int, on: bool) -> bool:
	if on and not can_build_wall(c):
		return false
	var v := wall_hp if on else 0.0
	if wall[c] == v:
		return false
	wall[c] = v
	walls_version += 1
	if on:
		walls_changed = true
	else:
		opened.append(c)
	return true


# Skade fra en murbryter. Returnerer true hvis muren knuste (da må veikartene bygges på nytt).
func damage_wall(c: int, dmg: float) -> bool:
	if wall[c] <= 0.0:
		return false
	wall[c] -= dmg
	wall_hp_version += 1
	if wall[c] <= 0.0:
		wall[c] = 0.0
		walls_broken += 1
		walls_version += 1
		opened.append(c)
		return true
	return false
