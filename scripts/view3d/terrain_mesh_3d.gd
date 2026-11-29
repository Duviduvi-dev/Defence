class_name TerrainMesh3D
extends RefCounted
## Bygger bakken som én 3D-modell fra kartdataene (Terrain + GroundData): en flate per rute med farge per
## høyde, ekte klippevegger der høyden faller, kløfter ned i mørket og ramper som skråner.
## Lavpoly-stil: flat skygge per trekant, litt ujevn høyde inne på flate partier (aldri ved kanter, så
## veggene alltid går tett), og litt fargevariasjon per rute.

const H_TOP := [Color(0.33, 0.45, 0.24), Color(0.56, 0.54, 0.34), Color(0.72, 0.66, 0.52)]
const RAMP_COL := Color(0.58, 0.46, 0.30)
const CHASM_COL := Color(0.09, 0.08, 0.10)
const KEEP_COL := Color(0.47, 0.46, 0.43)
const SPAWN_TINT := Color(0.36, 0.18, 0.42)
const ROCK := [Color(0.16, 0.15, 0.17), Color(0.27, 0.25, 0.25), Color(0.43, 0.40, 0.35), Color(0.53, 0.49, 0.42)]
const SKIRT_LEVEL := -2.6
const JITTER := 0.07              # nivåer (opp/ned) på indre hjørner


static func build(t: Terrain, g: GroundData) -> ArrayMesh:
	var lh := GroundData.LEVEL_H
	var gw := t.gw
	var gh := t.gh
	# Hjørnehøyder for hver rute: 4 tall per rute (NV, NØ, SØ, SV), i nivåer, terrenget alene
	var ch := PackedFloat32Array()
	ch.resize(t.cells * 4)
	for c in t.cells:
		var b := g._ramp_base[c]
		var r := g._ramp_rise[c]
		var d := int(t.ramp[c])
		ch[c * 4] = b + r * GroundData._along(d, 0.0, 0.0)
		ch[c * 4 + 1] = b + r * GroundData._along(d, 1.0, 0.0)
		ch[c * 4 + 2] = b + r * GroundData._along(d, 1.0, 1.0)
		ch[c * 4 + 3] = b + r * GroundData._along(d, 0.0, 1.0)
	# Ujevnhet på hjørner der alle fire ruter rundt er flate og like høye
	var jit := PackedFloat32Array()
	jit.resize((gw + 1) * (gh + 1))
	jit.fill(0.0)
	for z in range(1, gh):
		for x in range(1, gw):
			var c := z * gw + x
			var h := t.height[c]
			var flat := true
			for q in [c, c - 1, c - gw, c - gw - 1]:
				var qi: int = q
				if t.height[qi] != h or t.ramp[qi] != 0 or t.chasm[qi] == 1:
					flat = false
					break
			if flat:
				jit[z * (gw + 1) + x] = (_hash(x, z) - 0.5) * 2.0 * JITTER
	var mb := MeshBuilder.new()
	for z in gh:
		for x in gw:
			var c := z * gw + x
			var o := c * 4
			var j0 := jit[z * (gw + 1) + x]
			var j1 := jit[z * (gw + 1) + x + 1]
			var j2 := jit[(z + 1) * (gw + 1) + x + 1]
			var j3 := jit[(z + 1) * (gw + 1) + x]
			var a := Vector3(x, (ch[o] + j0) * lh, z)
			var b := Vector3(x + 1, (ch[o + 1] + j1) * lh, z)
			var cc := Vector3(x + 1, (ch[o + 2] + j2) * lh, z + 1)
			var d := Vector3(x, (ch[o + 3] + j3) * lh, z + 1)
			var col := _top_color(t, c, x, z)
			# Del ruten langs den diagonalen som gir finest knekk (veksler, så det ikke blir stripete)
			if (x + z) % 2 == 0:
				mb.tri(a, b, cc, col, Vector3.UP)
				mb.tri(a, cc, d, col.darkened(0.03), Vector3.UP)
			else:
				mb.tri(a, b, d, col, Vector3.UP)
				mb.tri(b, cc, d, col.darkened(0.03), Vector3.UP)
			# Vegger mot øst og sør (og vest/nord ved kanten av kartet)
			if x + 1 < gw:
				_side(mb, t, Vector3(x + 1, 0, z), Vector3(x + 1, 0, z + 1), ch[o + 1], ch[o + 2],
						ch[(c + 1) * 4], ch[(c + 1) * 4 + 3], Vector3.RIGHT, x, z)
			else:
				_side(mb, t, Vector3(x + 1, 0, z), Vector3(x + 1, 0, z + 1), ch[o + 1], ch[o + 2], SKIRT_LEVEL, SKIRT_LEVEL, Vector3.RIGHT, x, z)
			if z + 1 < gh:
				_side(mb, t, Vector3(x, 0, z + 1), Vector3(x + 1, 0, z + 1), ch[o + 3], ch[o + 2],
						ch[(c + gw) * 4], ch[(c + gw) * 4 + 1], Vector3.BACK, x, z)
			else:
				_side(mb, t, Vector3(x, 0, z + 1), Vector3(x + 1, 0, z + 1), ch[o + 3], ch[o + 2], SKIRT_LEVEL, SKIRT_LEVEL, Vector3.BACK, x, z)
			if x == 0:
				_side(mb, t, Vector3(0, 0, z), Vector3(0, 0, z + 1), ch[o], ch[o + 3], SKIRT_LEVEL, SKIRT_LEVEL, Vector3.LEFT, x, z)
			if z == 0:
				_side(mb, t, Vector3(x, 0, 0), Vector3(x + 1, 0, 0), ch[o], ch[o + 1], SKIRT_LEVEL, SKIRT_LEVEL, Vector3.FORWARD, x, z)
	return mb.commit(MeshBuilder.vertex_color_material())


# Vegg langs en kant fra p1 til p2. a1/a2 = høyden på denne siden, b1/b2 = på naboen (nivåer).
# Den høyeste siden får veggen, vendt mot den lave. Høye vegger deles i bånd per nivå (lagdelt fjell).
static func _side(mb: MeshBuilder, t: Terrain, p1: Vector3, p2: Vector3, a1: float, a2: float, b1: float, b2: float,
		outward: Vector3, x: int, z: int) -> void:
	var lh := GroundData.LEVEL_H
	var e := 0.001
	if absf(a1 - b1) < e and absf(a2 - b2) < e:
		return
	var hi1 := a1
	var hi2 := a2
	var lo1 := b1
	var lo2 := b2
	var out := outward
	if a1 + a2 < b1 + b2:
		hi1 = b1
		hi2 = b2
		lo1 = a1
		lo2 = a2
		out = -outward
	var v := _hash(x * 3 + 7, z * 5 + 1) * 0.08 - 0.04
	# Skrå vegg (rampe) eller lav: én flate
	if absf(hi1 - hi2) > e or absf(lo1 - lo2) > e:
		var col := _rock(maxf(hi1, hi2)).lightened(v)
		mb.quad(Vector3(p1.x, hi1 * lh, p1.z), Vector3(p2.x, hi2 * lh, p2.z),
				Vector3(p2.x, lo2 * lh, p2.z), Vector3(p1.x, lo1 * lh, p1.z), col, out)
		return
	var top := hi1
	var bottom := lo1
	var y := top
	while y > bottom + e:
		var y2 := maxf(minf(ceilf(y - 1.0 - e), y - 0.5), bottom)
		var col := _rock(y).lightened(v)
		if y == top:
			col = col.lightened(0.06)    # lys kant øverst
		mb.quad(Vector3(p1.x, y * lh, p1.z), Vector3(p2.x, y * lh, p2.z),
				Vector3(p2.x, y2 * lh, p2.z), Vector3(p1.x, y2 * lh, p1.z), col, out)
		y = y2


static func _rock(level: float) -> Color:
	if level <= -0.5:
		return ROCK[0]
	if level <= 0.5:
		return ROCK[1]
	if level <= 1.5:
		return ROCK[2]
	return ROCK[3]


static func _top_color(t: Terrain, c: int, x: int, z: int) -> Color:
	var col: Color
	if t.chasm[c] == 1:
		return CHASM_COL
	if t.keep[c] == 1:
		col = KEEP_COL
	elif t.ramp[c] != 0:
		col = RAMP_COL
	else:
		col = H_TOP[clampi(t.height[c], 0, 2)]
	if t.spawn[c] == 1:
		col = col.lerp(SPAWN_TINT, 0.35)
	# Litt variasjon: store flekker + litt per rute
	var big := _hash(x / 6, z / 6) - 0.5
	var small := _hash(x, z + 911) - 0.5
	return col.lightened(big * 0.07 + small * 0.05) if big + small > 0.0 else col.darkened(-(big * 0.07 + small * 0.05))


static func _hash(x: int, z: int) -> float:
	var h := (x * 374761393 + z * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0
