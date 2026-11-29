class_name MeshBuilder
extends RefCounted
## Lager lavpoly-modeller i kode: flater med egen normal (flat skygge, "lavpoly"-stilen) og farge per flate.
## face() snur rekkefølgen selv, så flaten alltid vender den veien man ber om.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, outward: Vector3) -> void:
	# Godot: forsiden er med klokka sett forfra
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	if n.dot(outward) < 0.0:
		var tmp := b
		b = c
		c = tmp
		n = -n
	n = n.normalized()
	verts.append(a)
	verts.append(b)
	verts.append(c)
	for m in 3:
		norms.append(n)
		cols.append(col)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, outward: Vector3) -> void:
	tri(a, b, c, col, outward)
	tri(a, c, d, col, outward)


## Boks fra lo til hi (uten bunn). side_col for sidene, top_col for toppen.
func box(lo: Vector3, hi: Vector3, side_col: Color, top_col: Color) -> void:
	quad(Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z), top_col, Vector3.UP)
	quad(Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z), side_col, Vector3.BACK)
	quad(Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z), side_col.darkened(0.12), Vector3.FORWARD)
	quad(Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, hi.y, lo.z), side_col.darkened(0.06), Vector3.RIGHT)
	quad(Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, hi.y, lo.z), side_col.darkened(0.06), Vector3.LEFT)


## Spiss (pyramide) oppå et rektangel: til palisadepåler og tak.
func spike(lo: Vector3, hi_xz: Vector2, top_y: float, col: Color) -> void:
	var a := Vector3(lo.x, lo.y, lo.z)
	var b := Vector3(hi_xz.x, lo.y, lo.z)
	var c := Vector3(hi_xz.x, lo.y, hi_xz.y)
	var d := Vector3(lo.x, lo.y, hi_xz.y)
	var tip := Vector3((lo.x + hi_xz.x) * 0.5, top_y, (lo.z + hi_xz.y) * 0.5)
	tri(a, b, tip, col.darkened(0.1), Vector3.FORWARD)
	tri(b, c, tip, col, Vector3.RIGHT)
	tri(c, d, tip, col.lightened(0.05), Vector3.BACK)
	tri(d, a, tip, col, Vector3.LEFT)


## Tom modell? (ArrayMesh kan ikke få en tom flate)
func is_empty() -> bool:
	return verts.is_empty()


func commit(mat: Material) -> ArrayMesh:
	var am := ArrayMesh.new()
	if verts.is_empty():
		return am
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(0, mat)
	return am


static func vertex_color_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	m.metallic_specular = 0.2
	return m
