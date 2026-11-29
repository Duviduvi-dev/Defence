class_name Pieces3D
extends MeshInstance3D
## Byggebitene i 3D, laget i kode som én modell (bygges på nytt når noe bygges, rives eller knuses,
## og et par ganger i sekundet mens murer tar skade, så skadede murer blir mørkere).
##  palisade: rad med spisse påler langs linja, med en tverrligger
##  steinmur: blokk ett nivå høy, murgang på toppen, brystvern (tinder) på de åpne sidene
##  trapp:    fire trinn opp mot muren/tårnet
##  port:     stolper og tverrbjelke, dørene stengt på tvers eller slått opp til sidene
##  tårn:     2x2, to nivåer høyt, tinder rundt toppen
## Borgen (ikke en byggebit) tegnes også her: en kraftig borg med fire hjørnetårn.

const WOOD := Color(0.45, 0.31, 0.18)
const WOOD_DARK := Color(0.30, 0.20, 0.12)
const STONE := Color(0.58, 0.57, 0.54)
const STONE_TOP := Color(0.66, 0.64, 0.60)
const TOWER_STONE := Color(0.52, 0.51, 0.49)
const IRON := Color(0.22, 0.22, 0.24)
const ROOF := Color(0.42, 0.18, 0.15)

var t: Terrain
var _mat: StandardMaterial3D
var _version := -1
var _hp_version := -1
var _hp_timer := 0.0


func setup(terrain: Terrain) -> void:
	t = terrain
	_mat = MeshBuilder.vertex_color_material()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	rebuild()


func _process(delta: float) -> void:
	_hp_timer -= delta
	if t.walls_version != _version or (t.wall_hp_version != _hp_version and _hp_timer <= 0.0):
		rebuild()


func rebuild() -> void:
	_version = t.walls_version
	_hp_version = t.wall_hp_version
	_hp_timer = 0.3
	var mb := MeshBuilder.new()
	_keep(mb)
	for c in t.cells:
		var p := t.piece[c]
		if p == Terrain.P_NONE:
			continue
		var x := c % t.gw
		var z := c / t.gw
		var y0 := _base_y(c)
		var hpf := 1.0
		if t.wall_max[c] > 0.0:
			hpf = clampf(t.wall[c] / t.wall_max[c], 0.0, 1.0)
		var dark := (1.0 - hpf) * 0.45   # skadet = mørkere
		match p:
			Terrain.P_PALISADE:
				_palisade(mb, c, x, z, y0, dark)
			Terrain.P_STONE:
				_stone(mb, c, x, z, y0, dark)
			Terrain.P_STAIRS:
				_stairs(mb, c, x, z, y0)
			Terrain.P_GATE:
				_gate(mb, c, x, z, y0, dark)
			Terrain.P_TOWER:
				if t.tower_at[c] == c:
					_tower(mb, c, x, z, y0, dark)
	mesh = mb.commit(_mat)


# Grunnen under biten (laveste punkt i ruten, så biter på ramper ikke svever)
func _base_y(c: int) -> float:
	return float(t.height[c]) * GroundData.LEVEL_H


func _wallish(c: int, k: int) -> bool:
	var x: int = c % t.gw + int(Terrain.DX[k])
	var z: int = c / t.gw + int(Terrain.DY[k])
	if x < 0 or z < 0 or x >= t.gw or z >= t.gh:
		return false
	var p := t.piece[z * t.gw + x]
	return p == Terrain.P_PALISADE or p == Terrain.P_STONE or p == Terrain.P_GATE or p == Terrain.P_TOWER


func _palisade(mb: MeshBuilder, c: int, x: int, z: int, y0: float, dark: float) -> void:
	var lh := GroundData.LEVEL_H
	var top := y0 + lh * 1.15
	if t.ramp[c] != 0:
		top += lh   # på rampe: pålene må nå over den høye enden også
	var ctr := Vector2(x + 0.5, z + 0.5)
	var spots: Array[Vector2] = [ctr]
	var any := false
	for k in 4:
		if _wallish(c, k):
			any = true
			var d := Vector2(Terrain.DX[k], Terrain.DY[k])
			spots.append(ctr + d * 0.25)
			spots.append(ctr + d * 0.45)
			# Tverrligger fra midten mot naboen
			var a := ctr + Vector2(minf(d.x, 0.0), minf(d.y, 0.0)) * 0.5
			var b := ctr + Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)) * 0.5
			var w := Vector2(0.06, 0.06)
			mb.box(Vector3(minf(a.x, b.x) - w.x, y0 + lh * 0.55, minf(a.y, b.y) - w.y),
					Vector3(maxf(a.x, b.x) + w.x, y0 + lh * 0.68, maxf(a.y, b.y) + w.y), WOOD_DARK.darkened(dark), WOOD_DARK.darkened(dark))
	if not any:
		spots.append(ctr + Vector2(0.25, 0.0))
		spots.append(ctr - Vector2(0.25, 0.0))
	for m in spots.size():
		var s: Vector2 = spots[m]
		var r := 0.1
		var hh := top + (TerrainMesh3D._hash(int(s.x * 40.0), int(s.y * 40.0)) - 0.5) * 0.16
		var col := WOOD.lightened((TerrainMesh3D._hash(int(s.x * 17.0), int(s.y * 23.0)) - 0.5) * 0.15).darkened(dark)
		mb.box(Vector3(s.x - r, y0 - 0.05, s.y - r), Vector3(s.x + r, hh, s.y + r), col, col)
		mb.spike(Vector3(s.x - r, hh, s.y - r), Vector2(s.x + r, s.y + r), hh + 0.22, col.lightened(0.08))


func _stone(mb: MeshBuilder, c: int, x: int, z: int, y0: float, dark: float) -> void:
	var lh := GroundData.LEVEL_H
	var top := y0 + lh
	var side := STONE.darkened(dark)
	mb.box(Vector3(x, y0 - 0.05, z), Vector3(x + 1, top, z + 1), side, STONE_TOP.darkened(dark))
	# Fotlist nederst, litt mørkere
	mb.box(Vector3(x - 0.04, y0 - 0.05, z - 0.04), Vector3(x + 1.04, y0 + 0.14, z + 1.04), side.darkened(0.15), side.darkened(0.1))
	# Tinder på sidene som ikke henger sammen med en annen mur/tårn/trapp
	for k in 4:
		var nx: int = x + int(Terrain.DX[k])
		var nz: int = z + int(Terrain.DY[k])
		var open := true
		if nx >= 0 and nz >= 0 and nx < t.gw and nz < t.gh:
			var p := t.piece[nz * t.gw + nx]
			if p == Terrain.P_STONE or p == Terrain.P_TOWER or p == Terrain.P_STAIRS or p == Terrain.P_GATE:
				open = false
		if open:
			_merlons(mb, x, z, k, top, side, 1.0)


# To tinder langs én kant av en rute (k = retning), pluss en lav brystning mellom dem.
func _merlons(mb: MeshBuilder, x: float, z: float, k: int, top: float, col: Color, span: float) -> void:
	var th := 0.14
	var mh := 0.26
	var n := int(round(2.0 * span))
	for m in n:
		var a := (float(m) + 0.15) / n * span
		var b := (float(m) + 0.65) / n * span
		var lo := Vector3()
		var hi := Vector3()
		match k:
			0: lo = Vector3(x + span - th, top, z + a); hi = Vector3(x + span, top + mh, z + b)
			2: lo = Vector3(x, top, z + a); hi = Vector3(x + th, top + mh, z + b)
			1: lo = Vector3(x + a, top, z + span - th); hi = Vector3(x + b, top + mh, z + span)
			3: lo = Vector3(x + a, top, z); hi = Vector3(x + b, top + mh, z + th)
		mb.box(lo, hi, col, col.lightened(0.08))
	# Lav brystning langs hele kanten
	var lo2 := Vector3()
	var hi2 := Vector3()
	match k:
		0: lo2 = Vector3(x + span - th, top, z); hi2 = Vector3(x + span, top + 0.1, z + span)
		2: lo2 = Vector3(x, top, z); hi2 = Vector3(x + th, top + 0.1, z + span)
		1: lo2 = Vector3(x, top, z + span - th); hi2 = Vector3(x + span, top + 0.1, z + span)
		3: lo2 = Vector3(x, top, z); hi2 = Vector3(x + span, top + 0.1, z + th)
	mb.box(lo2, hi2, col, col.lightened(0.05))


func _stairs(mb: MeshBuilder, c: int, x: int, z: int, y0: float) -> void:
	var lh := GroundData.LEVEL_H
	var k := int(t.stair[c]) - 1
	var steps := 4
	for s in steps:
		var f0 := float(s) / steps
		var f1 := 1.0
		var hy := y0 + lh * float(s + 1) / steps
		var lo := Vector3()
		var hi := Vector3()
		# Trinn s dekker fra sin plass langs retningen og helt fram til muren
		match k:
			0: lo = Vector3(x + f0, y0 - 0.05, z + 0.08); hi = Vector3(x + f1, hy, z + 0.92)
			2: lo = Vector3(x + 1 - f1, y0 - 0.05, z + 0.08); hi = Vector3(x + 1 - f0, hy, z + 0.92)
			1: lo = Vector3(x + 0.08, y0 - 0.05, z + f0); hi = Vector3(x + 0.92, hy, z + f1)
			3: lo = Vector3(x + 0.08, y0 - 0.05, z + 1 - f1); hi = Vector3(x + 0.92, hy, z + 1 - f0)
		var col := STONE.lightened(0.04 * s)
		mb.box(lo, hi, col.darkened(0.1), col)


func _gate(mb: MeshBuilder, c: int, x: int, z: int, y0: float, dark: float) -> void:
	var lh := GroundData.LEVEL_H
	# Porten ligger på tvers av veien: henger muren sammen øst/vest, går veien nord/sør
	var along_x := _wallish(c, 0) or _wallish(c, 2)
	var stone := false
	for k in 4:
		var nx: int = x + int(Terrain.DX[k])
		var nz: int = z + int(Terrain.DY[k])
		if nx >= 0 and nz >= 0 and nx < t.gw and nz < t.gh and t.piece[nz * t.gw + nx] == Terrain.P_STONE:
			stone = true
	var post_col := STONE.darkened(dark) if stone else WOOD_DARK.darkened(dark)
	var top := y0 + lh * (1.0 if stone else 1.2)
	var pw := 0.16
	var beam_lo := top - 0.18
	if along_x:
		mb.box(Vector3(x, y0 - 0.05, z + 0.3), Vector3(x + pw, top, z + 0.7), post_col, post_col)
		mb.box(Vector3(x + 1 - pw, y0 - 0.05, z + 0.3), Vector3(x + 1, top, z + 0.7), post_col, post_col)
		mb.box(Vector3(x, beam_lo, z + 0.32), Vector3(x + 1, top + 0.08, z + 0.68), post_col.darkened(0.1), post_col)
	else:
		mb.box(Vector3(x + 0.3, y0 - 0.05, z), Vector3(x + 0.7, top, z + pw), post_col, post_col)
		mb.box(Vector3(x + 0.3, y0 - 0.05, z + 1 - pw), Vector3(x + 0.7, top, z + 1), post_col, post_col)
		mb.box(Vector3(x + 0.32, beam_lo, z), Vector3(x + 0.68, top + 0.08, z + 1), post_col.darkened(0.1), post_col)
	var door := WOOD.darkened(dark)
	var dh := beam_lo - 0.02
	var th := 0.07
	if t.gate_open[c] == 0:
		# Stengt: to dørblader på tvers, med jernbånd
		if along_x:
			mb.box(Vector3(x + pw, y0, z + 0.5 - th), Vector3(x + 0.5 - 0.01, dh, z + 0.5 + th), door, door)
			mb.box(Vector3(x + 0.5 + 0.01, y0, z + 0.5 - th), Vector3(x + 1 - pw, dh, z + 0.5 + th), door, door)
			for hy in [0.25, 0.7]:
				var yy := y0 + (dh - y0) * float(hy)
				mb.box(Vector3(x + pw, yy, z + 0.5 - th - 0.02), Vector3(x + 1 - pw, yy + 0.07, z + 0.5 + th + 0.02), IRON, IRON)
		else:
			mb.box(Vector3(x + 0.5 - th, y0, z + pw), Vector3(x + 0.5 + th, dh, z + 0.5 - 0.01), door, door)
			mb.box(Vector3(x + 0.5 - th, y0, z + 0.5 + 0.01), Vector3(x + 0.5 + th, dh, z + 1 - pw), door, door)
			for hy in [0.25, 0.7]:
				var yy := y0 + (dh - y0) * float(hy)
				mb.box(Vector3(x + 0.5 - th - 0.02, yy, z + pw), Vector3(x + 0.5 + th + 0.02, yy + 0.07, z + 1 - pw), IRON, IRON)
	else:
		# Åpen: dørbladene slått inn langs stolpene
		if along_x:
			mb.box(Vector3(x + pw, y0, z + 0.5), Vector3(x + pw + 2 * th, dh, z + 0.95), door, door)
			mb.box(Vector3(x + 1 - pw - 2 * th, y0, z + 0.5), Vector3(x + 1 - pw, dh, z + 0.95), door, door)
		else:
			mb.box(Vector3(x + 0.5, y0, z + pw), Vector3(x + 0.95, dh, z + pw + 2 * th), door, door)
			mb.box(Vector3(x + 0.5, y0, z + 1 - pw - 2 * th), Vector3(x + 0.95, dh, z + 1 - pw), door, door)


func _tower(mb: MeshBuilder, c: int, x: int, z: int, y0: float, dark: float) -> void:
	var lh := GroundData.LEVEL_H
	var top := y0 + lh * 2.0
	var col := TOWER_STONE.darkened(dark)
	mb.box(Vector3(x + 0.02, y0 - 0.05, z + 0.02), Vector3(x + 1.98, top, z + 1.98), col, STONE_TOP.darkened(dark))
	# Fotlist og et bånd midt på
	mb.box(Vector3(x - 0.06, y0 - 0.05, z - 0.06), Vector3(x + 2.06, y0 + 0.2, z + 2.06), col.darkened(0.15), col.darkened(0.1))
	mb.box(Vector3(x - 0.04, y0 + lh, z - 0.04), Vector3(x + 2.04, y0 + lh + 0.1, z + 2.04), col.darkened(0.1), col)
	# Smale skyteskår
	for k in 4:
		var d := Vector2(Terrain.DX[k], Terrain.DY[k])
		var cx := x + 1.0 + d.x * 0.99
		var cz := z + 1.0 + d.y * 0.99
		var w := Vector2(0.08, 0.02) if d.y != 0.0 else Vector2(0.02, 0.08)
		mb.box(Vector3(cx - w.x, y0 + lh * 1.3, cz - w.y), Vector3(cx + w.x, y0 + lh * 1.7, cz + w.y), IRON, IRON)
	for k in 4:
		_merlons(mb, x, z, k, top, col, 2.0)


# Borgen: plattform, hovedbygning med tak, fire hjørnetårn med tinder og et banner.
func _keep(mb: MeshBuilder) -> void:
	var lh := GroundData.LEVEL_H
	var r := t.keep_rect
	var c0 := r.position.y * t.gw + r.position.x
	var y0 := float(t.height[c0]) * lh
	var x0 := float(r.position.x)
	var z0 := float(r.position.y)
	var x1 := float(r.end.x)
	var z1 := float(r.end.y)
	mb.box(Vector3(x0 + 0.3, y0 - 0.05, z0 + 0.3), Vector3(x1 - 0.3, y0 + lh * 0.9, z1 - 0.3), STONE.darkened(0.08), STONE_TOP)
	_merlons_line(mb, x0 + 0.3, z0 + 0.3, x1 - 0.3, z1 - 0.3, y0 + lh * 0.9, STONE.darkened(0.08))
	# Hovedbygning
	var hy := y0 + lh * 2.6
	mb.box(Vector3(x0 + 2.2, y0, z0 + 2.2), Vector3(x1 - 2.2, hy, z1 - 2.2), TOWER_STONE, STONE_TOP)
	mb.spike(Vector3(x0 + 2.0, hy, z0 + 2.0), Vector2(x1 - 2.0, z1 - 2.0), hy + lh * 1.6, ROOF)
	# Hjørnetårn
	var tw := 1.6
	for corner in [Vector2(x0, z0), Vector2(x1 - tw, z0), Vector2(x0, z1 - tw), Vector2(x1 - tw, z1 - tw)]:
		var p: Vector2 = corner
		var ty := y0 + lh * 2.2
		mb.box(Vector3(p.x, y0 - 0.05, p.y), Vector3(p.x + tw, ty, p.y + tw), TOWER_STONE.darkened(0.05), STONE_TOP)
		mb.spike(Vector3(p.x - 0.1, ty, p.y - 0.1), Vector2(p.x + tw + 0.1, p.y + tw + 0.1), ty + lh * 1.2, ROOF)
	# Banner
	var bx := (x0 + x1) * 0.5
	var bz := (z0 + z1) * 0.5
	var by := hy + lh * 1.6
	mb.box(Vector3(bx - 0.04, by - 0.3, bz - 0.04), Vector3(bx + 0.04, by + 1.2, bz + 0.04), WOOD_DARK, WOOD_DARK)
	mb.box(Vector3(bx + 0.04, by + 0.6, bz - 0.02), Vector3(bx + 0.8, by + 1.15, bz + 0.02), Color(0.75, 0.6, 0.25), Color(0.75, 0.6, 0.25))


func _merlons_line(mb: MeshBuilder, x0: float, z0: float, x1: float, z1: float, top: float, col: Color) -> void:
	var th := 0.16
	var mh := 0.26
	var n := int((x1 - x0) / 0.5)
	for m in n:
		if m % 2 == 1:
			continue
		var a := x0 + m * 0.5
		mb.box(Vector3(a, top, z0), Vector3(a + 0.3, top + mh, z0 + th), col, col)
		mb.box(Vector3(a, top, z1 - th), Vector3(a + 0.3, top + mh, z1), col, col)
	n = int((z1 - z0) / 0.5)
	for m in n:
		if m % 2 == 1:
			continue
		var a := z0 + m * 0.5
		mb.box(Vector3(x0, top, a), Vector3(x0 + th, top + mh, a + 0.3), col, col)
		mb.box(Vector3(x1 - th, top, a), Vector3(x1, top + mh, a + 0.3), col, col)
