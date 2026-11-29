class_name GroundData
extends RefCounted
## Høyden der enhetene står, per rute, for 3D-visningen. Ligger i en liten tekstur (én piksel per rute)
## som enhets-shaderen leser, så CPU-en aldri regner høyde per enhet:
##   r = høyden (i nivåer) i ruten der den er lavest, g = stigning over ruten, b = 1 + retningen oppover (0 = flat)
## Ramper stiger jevnt over hele rampen, trapper stiger ett nivå over én rute, murganger og tårntopper
## ligger på effektiv høyde (terreng + løft). Oppdateres når byggebiter endres (bare rutene som endret seg).
## Brukes også til museklikk: pick_level() er toppen av det du ser (også palisade og port).

const LEVEL_H := 0.8          # meter per høydenivå i 3D (én rute = 1 meter bred)
const CHASM_LEVEL := -2.0     # bunnen i kløftene (nivåer)

var t: Terrain
var base := PackedFloat32Array()
var rise := PackedFloat32Array()
var dirn := PackedByteArray()
var pick := PackedFloat32Array()     # toppen av det man ser (nivåer), til museklikk
var tex: ImageTexture
var _img: Image
var _data := PackedFloat32Array()
var _ramp_base := PackedFloat32Array()   # terrenget alene (ramper), regnet én gang
var _ramp_rise := PackedFloat32Array()
var _seen_version := -1


func _init(terrain: Terrain) -> void:
	t = terrain
	var n := t.cells
	base.resize(n)
	rise.resize(n)
	dirn.resize(n)
	pick.resize(n)
	_ramp_base.resize(n)
	_ramp_rise.resize(n)
	for c in n:
		_ramp_base[c] = float(t.height[c])
		_ramp_rise[c] = 0.0
		if t.chasm[c] == 1:
			_ramp_base[c] = CHASM_LEVEL
	for rr in t.ramp_rects:
		var r: Rect2i = rr[0]
		var k: int = rr[1]
		var low: int = rr[2]
		var alen := r.size.x if (k == 0 or k == 2) else r.size.y
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var i := 0
				match k:
					0: i = x - r.position.x
					1: i = y - r.position.y
					2: i = r.end.x - 1 - x
					3: i = r.end.y - 1 - y
				var c := y * t.gw + x
				_ramp_base[c] = float(low) + float(i) / alen
				_ramp_rise[c] = 1.0 / alen
	_data.resize(n * 4)
	_data.fill(0.0)
	for c in n:
		_write(c)
	_img = Image.create_from_data(t.gw, t.gh, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	tex = ImageTexture.create_from_image(_img)
	_seen_version = t.walls_version


# Regner én rute. Returnerer true hvis noe endret seg.
func _write(c: int) -> bool:
	var b := _ramp_base[c]
	var r := _ramp_rise[c]
	var d := int(t.ramp[c])
	var p := t.piece[c]
	if p == Terrain.P_STAIRS:
		b = float(t.height[c])
		r = 1.0
		d = int(t.stair[c])
	elif p == Terrain.P_STONE or p == Terrain.P_TOWER:
		b = float(t.eh[c])
		r = 0.0
		d = 0
	var top := b + r
	if p == Terrain.P_PALISADE or p == Terrain.P_GATE and t.gate_open[c] == 0:
		top = b + r + 1.25
	pick[c] = top
	if base[c] == b and rise[c] == r and dirn[c] == d:
		return false
	base[c] = b
	rise[c] = r
	dirn[c] = d
	var o := c * 4
	_data[o] = b
	_data[o + 1] = r
	_data[o + 2] = float(d)
	_data[o + 3] = 1.0
	return true


## Kalles hvert bilde: oppdaterer teksturen hvis byggebiter er endret.
func refresh() -> void:
	if t.walls_version == _seen_version:
		return
	_seen_version = t.walls_version
	var changed := false
	for c in t.cells:
		if _write(c):
			changed = true
	if changed:
		_img.set_data(t.gw, t.gh, false, Image.FORMAT_RGBAF, _data.to_byte_array())
		tex.update(_img)


## Høyde (nivåer) der en enhet står, i 3D-punkt (x, z) i ruter.
func level_at(x: float, z: float) -> float:
	var cx := clampi(int(floor(x)), 0, t.gw - 1)
	var cz := clampi(int(floor(z)), 0, t.gh - 1)
	var c := cz * t.gw + cx
	return base[c] + rise[c] * _along(dirn[c], x - cx, z - cz)


func pick_level_at(x: float, z: float) -> float:
	if x < 0.0 or z < 0.0 or x >= t.gw or z >= t.gh:
		return CHASM_LEVEL
	var cx := int(x)
	var cz := int(z)
	var c := cz * t.gw + cx
	if rise[c] > 0.0:
		return base[c] + rise[c] * _along(dirn[c], x - cx, z - cz)
	return pick[c]


static func _along(d: int, fx: float, fz: float) -> float:
	match d:
		1: return fx
		2: return fz
		3: return 1.0 - fx
		4: return 1.0 - fz
	return 0.0
