class_name Terrain
extends RefCounted
## Kartet som rutenett. Hver rute har en høyde (0 bakke, 1 forhøyning, 2 høyt), kan være kløft (ingen kan gå der),
## rampe (kobler en høyde til den over), borg eller mur. Leses fra en JSON-fil i data/maps/.
## Ingen noder her, bare tabeller, så både enhetsmotoren og veikartene (FlowField) kan bruke det.
##
## Regel for å gå: samme høyde = ok. Én høyde opp/ned = bare via en rampe som peker riktig vei.
## Ellers er det en klippe. Skrått (diagonalt) bare når alle fire rutene har samme høyde.
##
## Byggebiter (data/pieces.json) ligger oppå terrenget:
##  palisade      stenger veien, ingen kan stå på den
##  stone_wall    hevet 1 nivå: en murgang man kan gå på (opp via trapp), stenger veien fra bakken
##  stairs        en rampe opp til en mur, et tårn eller en klippe ett nivå opp (alle kan bruke den!)
##  gate          stengt = som palisade, åpen = fri vei
##  tower         2x2, hevet 2 nivåer, henger sammen med murganger, skyter (Towers)
## "Effektiv høyde" (eh) = terrenghøyde + bitens løft. plinks = lovlige steg med bitene (vandrere og enheter),
## blinks = for murbrytere: biter kan "gås gjennom" (de slår seg gjennom), ellers som plinks.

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
var links := PackedByteArray()       # bit k = terrenget alene lar deg gå til nabo k (uten byggebiter)
var piece := PackedByteArray()       # byggebit i ruten (P_*)
var wall := PackedFloat32Array()     # hp på biter som kan knuses (alt unntatt trapp), 0 = ingen
var wall_max := PackedFloat32Array() # full hp (til hp-strek)
var stair := PackedByteArray()       # trapp: 1 + retningen oppover
var gate_open := PackedByteArray()
var tower_at := PackedInt32Array()   # tårnrute -> tårnets øvre venstre rute (-1 = ikke tårn)
var towers := PackedInt32Array()     # alle tårn (øvre venstre rute)
var eh := PackedByteArray()          # effektiv høyde (terreng + løft fra bit)
var plinks := PackedByteArray()      # lovlige steg med byggebiter (vandrere, enheter)
var blinks := PackedByteArray()      # lovlige steg for murbrytere (biter kan brytes gjennom)
var slinks := PackedByteArray()      # lovlige steg for dine soldater (som plinks, men de går gjennom egne porter)
var nb := PackedInt32Array()         # forskyvning i tabellen for hver av de 8 retningene

var keep_rect := Rect2i()
var keep_center := Vector2.ZERO
var spawns: Array[Rect2i] = []
var spawn_from := PackedInt32Array() # første natt hver inngang brukes ("from_night" i kartet, 1 = fra start)
var ramp_rects: Array = []           # [Rect2i, retning oppover, lav høyde] (til tegning)
var test_wall := Rect2i()            # forhåndsmur for testen (tasten G)

const P_NONE := 0
const P_PALISADE := 1
const P_STONE := 2
const P_STAIRS := 3
const P_GATE := 4
const P_TOWER := 5
const PIECE_KEYS := ["", "palisade", "stone_wall", "stairs", "gate", "tower"]

var walls_version := 0               # øker når en mur bygges/rives/knuses
var wall_hp_version := 0            # øker når en mur tar skade (bare for tegning)
var walls_changed := false           # en mur ble bygget: veikartene må bygges helt på nytt
var opened := PackedInt32Array()     # murer som forsvant (knust/revet): veikartene oppdateres bare rundt dem
var placed := PackedInt32Array()     # ruter der biter nettopp ble bygget (enheter der må flyttes ut)
var walls_broken := 0
var _lifts := PackedInt32Array([0, 0, 1, 0, 0, 2])   # løft per bittype (fra data/pieces/, se sync_data)
var _data_version := -1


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
	wall_max.resize(cells)
	wall_max.fill(0.0)
	piece.resize(cells)
	piece.fill(P_NONE)
	stair.resize(cells)
	stair.fill(0)
	gate_open.resize(cells)
	gate_open.fill(0)
	tower_at.resize(cells)
	tower_at.fill(-1)
	eh.resize(cells)
	plinks.resize(cells)
	blinks.resize(cells)
	slinks.resize(cells)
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
	# Gamle kart (Thornwick): "rocks" = steinrygger, her som høye klipper (nivå 2) ingen kommer over
	for rk in d.get("rocks", []):
		_fill(height, _rect(rk), MAX_HEIGHT)

	keep_rect = _rect(d.get("keep", [2, 2, 4, 4]))
	_fill(keep, keep_rect, 1)
	keep_center = (Vector2(keep_rect.position) + Vector2(keep_rect.size) * 0.5) * TILE
	for s in d.get("spawns", []):
		# Formater: [x, y, b, h], {"rect": [x, y, b, h], "from_night": n} eller {"at": [x, y]}
		# (gamle kart: en stripe på 2 x 7 ruter rundt punktet)
		var r := Rect2i()
		var from := 1
		if s is Dictionary:
			var sd: Dictionary = s
			from = int(sd.get("from_night", 1))
			if sd.has("rect"):
				r = _rect(sd["rect"])
			else:
				var at: Array = sd.get("at", [0, 0])
				r = _rect([int(at[0]) - 1, int(at[1]) - 3, 2, 7])
		else:
			r = _rect(s)
		spawns.append(r)
		spawn_from.append(from)
		_fill(spawn, r, 1)
	test_wall = _rect(d.get("test_wall", [0, 0, 0, 0]))
	_compute_links()
	for c in cells:
		eh[c] = height[c]
	for c in cells:
		_piece_links(c)
	sync_data()             # byggebitenes høyde fra data/pieces/
	walls_changed = false
	walls_version = 0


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


# --- Byggebiter: data ---------------------------------------------------------------

# Byggebitenes verdier kommer fra data/pieces/<navn>.json via GameData (kan endres i Laben mens slaget går).
static func piece_def(kind: int) -> Dictionary:
	return GameData.flat("pieces", PIECE_KEYS[kind])


static func piece_size(kind: int) -> int:
	return int(piece_def(kind).get("size", 1))


static func piece_label(kind: int) -> String:
	return str(piece_def(kind).get("label", PIECE_KEYS[kind]))


# --- Byggebiter: regler for å gå ---------------------------------------------------------

# Stenger ruten helt (ingen kan stå der): palisade og stengt port.
func blocks(c: int) -> bool:
	var p := piece[c]
	return p == P_PALISADE or (p == P_GATE and gate_open[c] == 0)


# Biter murbrytere må slå seg gjennom (åpen port er fri vei).
func breakable(c: int) -> bool:
	return wall[c] > 0.0 and not (piece[c] == P_GATE and gate_open[c] == 1)


func _lift(c: int) -> int:
	return _lifts[piece[c]]


## Henter byggebitenes høyde fra GameData på nytt hvis Laben har endret noe. Endret høyde = alle ruter
## regnes om og veikartene må bygges på nytt (walls_changed). Returnerer true hvis noe endret seg.
func sync_data() -> bool:
	if GameData.version == _data_version:
		return false
	_data_version = GameData.version
	var nl := PackedInt32Array()
	for k in PIECE_KEYS.size():
		nl.append(0 if k == P_NONE else clampi(int(piece_def(k).get("height", 0)), 0, MAX_HEIGHT))
	if nl == _lifts:
		return false
	_lifts = nl
	_refresh_area(0, 0, gw - 1, gh - 1)
	walls_version += 1
	walls_changed = true
	return true
func _eramp(c: int) -> int:
	return stair[c] if stair[c] != 0 else ramp[c]


# Rett steg a -> b (retning k 0..3) med byggebiter og effektiv høyde.
func _step_eff(a: int, b: int, k: int) -> bool:
	var dh := int(eh[b]) - int(eh[a])
	if dh == 0:
		return true
	if dh == 1:
		return _eramp(a) == 1 + k or (piece[b] == P_TOWER and piece[a] == P_STONE)
	if dh == -1:
		return _eramp(b) == 1 + ((k + 2) % 4) or (piece[a] == P_TOWER and piece[b] == P_STONE)
	return false


# Regner plinks og blinks for én rute (kalles for ruten og naboene når en bit endres).
func _piece_links(c: int) -> void:
	var x := c % gw
	var y := c / gw
	var pm := 0
	var bm := 0
	var sm := 0
	var ok_c := chasm[c] == 0 and not blocks(c)
	var sok_c := chasm[c] == 0 and piece[c] != P_PALISADE
	for k in 4:
		var nx: int = x + int(DX[k])
		var ny: int = y + int(DY[k])
		if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
			continue
		var n := c + nb[k]
		var p_ok := ok_c and chasm[n] == 0 and not blocks(n) and _step_eff(c, n, k)
		if p_ok:
			pm |= 1 << k
		if sok_c and chasm[n] == 0 and piece[n] != P_PALISADE and _step_eff(c, n, k):
			sm |= 1 << k
		if wall[c] > 0.0 or wall[n] > 0.0:
			if (links[c] & (1 << k)) != 0:
				bm |= 1 << k
		elif p_ok:
			bm |= 1 << k
	for k in range(4, 8):
		var nx: int = x + int(DX[k])
		var ny: int = y + int(DY[k])
		if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
			continue
		var n := c + nb[k]
		var m1 := y * gw + nx
		var m2 := ny * gw + x
		if chasm[c] == 1 or chasm[n] == 1 or chasm[m1] == 1 or chasm[m2] == 1:
			continue
		var h := eh[c]
		if eh[n] != h or eh[m1] != h or eh[m2] != h:
			continue
		# Soldater: skrått forbi alt unntatt palisade (portene er deres egne)
		if sok_c and piece[n] != P_PALISADE and piece[m1] != P_PALISADE and piece[m2] != P_PALISADE:
			sm |= 1 << k
		if not ok_c or blocks(n) or blocks(m1) or blocks(m2):
			continue
		pm |= 1 << k
		if wall[c] <= 0.0 and wall[n] <= 0.0 and wall[m1] <= 0.0 and wall[m2] <= 0.0:
			bm |= 1 << k
	plinks[c] = pm
	blinks[c] = bm
	slinks[c] = sm


func _refresh_area(x0: int, y0: int, x1: int, y1: int) -> void:
	for y in range(maxi(y0 - 1, 0), mini(y1 + 2, gh)):
		for x in range(maxi(x0 - 1, 0), mini(x1 + 2, gw)):
			var c := y * gw + x
			eh[c] = height[c] + _lift(c)
	for y in range(maxi(y0 - 1, 0), mini(y1 + 2, gh)):
		for x in range(maxi(x0 - 1, 0), mini(x1 + 2, gw)):
			_piece_links(y * gw + x)


# --- Hjelpere -------------------------------------------------------------------

func cell_at(p: Vector2) -> int:
	var x := clampi(int(p.x / TILE), 0, gw - 1)
	var y := clampi(int(p.y / TILE), 0, gh - 1)
	return y * gw + x


func cell_center(c: int) -> Vector2:
	return Vector2((c % gw) + 0.5, (c / gw) + 0.5) * TILE


# Kan en enhet gå fra rute a til rute b (naboer, også skrått)? Byggebiter og høyde regnes med.
## soldier = dine soldater (slinks: de går gjennom egne porter, også stengte).
func can_move(a: int, b: int, soldier := false) -> bool:
	if a == b:
		return true
	var ax := a % gw
	var bx := b % gw
	var dx := bx - ax
	var dy := (b / gw) - (a / gw)
	if dx < -1 or dx > 1 or dy < -1 or dy > 1:
		return false
	var lk := slinks[a] if soldier else plinks[a]
	if dx == 0 or dy == 0:
		var k := 0 if dx == 1 else (2 if dx == -1 else (1 if dy == 1 else 3))
		return (lk & (1 << k)) != 0
	var kd := 4 if (dx == 1 and dy == 1) else (5 if dx == -1 and dy == 1 else (6 if dx == -1 else 7))
	if (lk & (1 << kd)) != 0:
		return true
	# Skrått: gå via en av de to rette nabo-rutene
	var m1 := a + dx
	var m2 := a + dy * gw
	return (can_move(a, m1, soldier) and can_move(m1, b, soldier)) or (can_move(a, m2, soldier) and can_move(m2, b, soldier))


# Står det en bit her som en fiende på bakken ikke kan være inni? (palisade, stengt port, mur, tårn)
func occupied(c: int) -> bool:
	return blocks(c) or piece[c] == P_STONE or piece[c] == P_TOWER


# --- Bygge og rive -------------------------------------------------------------------

# Kan biten bygges her? Returnerer retningen for trapp (0..3), 0 for andre biter, eller -1 = nei.
# Tårn: c er øvre venstre rute av 2x2.
func can_place(kind: int, c: int) -> int:
	if c < 0 or c >= cells:
		return -1
	var size := piece_size(kind)
	var x0 := c % gw
	var y0 := c / gw
	if x0 + size > gw or y0 + size > gh:
		return -1
	var h := height[c]
	for y in range(y0, y0 + size):
		for x in range(x0, x0 + size):
			var q := y * gw + x
			if chasm[q] == 1 or keep[q] == 1 or spawn[q] == 1:
				return -1
			# En port kan settes inn i en mur eller palisade (erstatter den)
			if piece[q] != P_NONE and not (kind == P_GATE and (piece[q] == P_PALISADE or piece[q] == P_STONE)):
				return -1
			if kind != P_PALISADE and kind != P_GATE and ramp[q] != 0:
				return -1
			if height[q] != h:
				return -1
	if kind == P_STAIRS:
		# Trappa peker mot en nabo ett nivå opp: mur eller tårn først, ellers klippe
		var best := -1
		for k in 4:
			var nx: int = x0 + int(DX[k])
			var ny: int = y0 + int(DY[k])
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
				continue
			var n := c + nb[k]
			if chasm[n] == 1 or blocks(n) or int(eh[n]) != int(h) + 1:
				continue
			if piece[n] == P_STONE or piece[n] == P_TOWER:
				return k
			if best < 0:
				best = k
		return best
	return 0


func place_piece(kind: int, c: int) -> bool:
	var dirn := can_place(kind, c)
	if dirn < 0:
		return false
	var size := piece_size(kind)
	var hp := float(piece_def(kind).get("hp", 0))
	var x0 := c % gw
	var y0 := c / gw
	for y in range(y0, y0 + size):
		for x in range(x0, x0 + size):
			var q := y * gw + x
			piece[q] = kind
			wall[q] = hp
			wall_max[q] = hp
			gate_open[q] = 0
			stair[q] = (1 + dirn) if kind == P_STAIRS else 0
			tower_at[q] = c if kind == P_TOWER else -1
			placed.append(q)
	if kind == P_TOWER:
		towers.append(c)
	_refresh_area(x0, y0, x0 + size - 1, y0 + size - 1)
	walls_version += 1
	walls_changed = true
	return true


# Fjerner biten i ruten (hele tårnet hvis det er et tårn).
func remove_piece(c: int) -> bool:
	var kind := piece[c]
	if kind == P_NONE:
		return false
	var x0 := c % gw
	var y0 := c / gw
	var size := 1
	if kind == P_TOWER:
		var a := tower_at[c]
		x0 = a % gw
		y0 = a / gw
		size = 2
		var ti := towers.find(a)
		if ti >= 0:
			towers.remove_at(ti)
	for y in range(y0, y0 + size):
		for x in range(x0, x0 + size):
			var q := y * gw + x
			piece[q] = P_NONE
			wall[q] = 0.0
			wall_max[q] = 0.0
			stair[q] = 0
			gate_open[q] = 0
			tower_at[q] = -1
			if kind != P_STAIRS:
				opened.append(q)
	_refresh_area(x0, y0, x0 + size - 1, y0 + size - 1)
	walls_version += 1
	if kind == P_STAIRS:
		walls_changed = true    # en trapp borte kan gjøre veier lengre: bygg alt på nytt
	return true


func toggle_gate(c: int) -> bool:
	if piece[c] != P_GATE:
		return false
	gate_open[c] = 1 - gate_open[c]
	_refresh_area(c % gw, c / gw, c % gw, c / gw)
	walls_version += 1
	if gate_open[c] == 1:
		opened.append(c)
	else:
		walls_changed = true
	return true


# Skade fra en murbryter. Returnerer true hvis biten knuste.
func damage_wall(c: int, dmg: float) -> bool:
	if wall[c] <= 0.0:
		return false
	wall[c] -= dmg
	wall_hp_version += 1
	if wall[c] <= 0.0:
		walls_broken += 1
		remove_piece(c)
		return true
	return false
