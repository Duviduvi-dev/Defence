class_name Units3D
extends Node3D
## Alle enheter i 3D med én MultiMeshInstance3D for horden og én for dine soldater, pluss én for pilene.
## CPU-en gjør ingenting ekstra per enhet: motorens 2D-buffer (UnitEngine.ubuf, 12 tall per enhet) lastes rett
## opp som den er. Shaderen gjør 2D om til 3D: x/y på kartet blir x/z i 3D, og høyden hentes fra
## GroundData-teksturen (bakke, rampe, trapp, murgang, tårntopp), så enheter på murer står oppå muren.
## Samme buffer går til begge lag; shaderen skjuler det andre laget (alfa < 0.99 = dine soldater).
## Ingen ekte skygger på enhetene (for dyrt med tusenvis), bare en billig mørk skive under hver.

const SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back;
uniform sampler2D ground_tex : filter_nearest;
uniform vec2 grid_size;
uniform float level_h;
uniform float team_def;
uniform float bright = 1.0;
varying vec3 v_col;

float ground_level(vec2 xz) {
	ivec2 cell = clamp(ivec2(floor(xz)), ivec2(0), ivec2(grid_size) - 1);
	vec4 g = texelFetch(ground_tex, cell, 0);
	vec2 f = xz - vec2(cell);
	int d = int(g.b + 0.5);
	float a = d == 1 ? f.x : (d == 2 ? f.y : (d == 3 ? 1.0 - f.x : (d == 4 ? 1.0 - f.y : 0.0)));
	return g.r + g.g * a;
}

void vertex() {
	float is_def = COLOR.a < 0.99 ? 1.0 : 0.0;
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	if (abs(is_def - team_def) > 0.5 || sc < 0.00001) {
		VERTEX = vec3(0.0);
	} else {
		float y = ground_level(o.xz) * level_h;
		VERTEX.z = VERTEX.z * sc - y;
		NORMAL = normalize(vec3(NORMAL.xy, NORMAL.z / sc));
	}
	v_col = pow(COLOR.rgb, vec3(2.2)) * bright;
}

void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 0.85;
}
"""

const BLOB_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D ground_tex : filter_nearest;
uniform vec2 grid_size;
uniform float level_h;
uniform float team_def;
uniform float strength = 0.38;

float ground_level(vec2 xz) {
	ivec2 cell = clamp(ivec2(floor(xz)), ivec2(0), ivec2(grid_size) - 1);
	vec4 g = texelFetch(ground_tex, cell, 0);
	vec2 f = xz - vec2(cell);
	int d = int(g.b + 0.5);
	float a = d == 1 ? f.x : (d == 2 ? f.y : (d == 3 ? 1.0 - f.x : (d == 4 ? 1.0 - f.y : 0.0)));
	return g.r + g.g * a;
}

void vertex() {
	float is_def = COLOR.a < 0.99 ? 1.0 : 0.0;
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	if (abs(is_def - team_def) > 0.5 || sc < 0.00001) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX.z = -ground_level(o.xz) * level_h - 0.035;
	}
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = strength;
}
"""

const ARROW_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform sampler2D ground_tex : filter_nearest;
uniform vec2 grid_size;
uniform float level_h;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	ivec2 cell = clamp(ivec2(floor(o.xz)), ivec2(0), ivec2(grid_size) - 1);
	vec4 g = texelFetch(ground_tex, cell, 0);
	VERTEX.z = VERTEX.z - (g.r + g.g * 0.5) * level_h - 0.55;
}

void fragment() {
	ALBEDO = vec3(1.0, 0.9, 0.55);
}
"""

var eng: UnitEngine
var towers: Towers
var horde_mm: MultiMesh
var def_mm: MultiMesh
var arrow_mm: MultiMesh
var _mats: Array[ShaderMaterial] = []


func setup(engine: UnitEngine, tw: Towers, ground: GroundData, t: Terrain) -> void:
	eng = engine
	towers = tw
	# 2D (kartpunkter) -> 3D: x -> x/TILE, y -> z/TILE, og modellens -z er opp (1 meter per enhet)
	var a := 1.0 / Terrain.TILE
	var xf := Transform3D(Basis(Vector3(a, 0, 0), Vector3(0, 0, a), Vector3(0, -1, 0)), Vector3.ZERO)
	# Enhetene kan være hvor som helst: boksen må dekke hele kartet, ellers skjuler Godot alle
	var box := AABB(Vector3(-200, -200, -12), Vector3(t.world_size.x + 400, t.world_size.y + 400, 24))

	horde_mm = _make_mm(_horde_mesh(ground, t, 0.0), UnitEngine.MAX_UNITS, true, box)
	def_mm = _make_mm(_soldier_mesh(ground, t, 1.0), UnitEngine.MAX_UNITS, true, box)
	for mm in [horde_mm, def_mm]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.transform = xf
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

	var amesh := MeshBuilder.new()
	amesh.box(Vector3(-0.5, -0.5, -0.03), Vector3(0.5, 0.5, 0.03), Color.WHITE, Color.WHITE)
	var amat := _shader_mat(ARROW_SHADER, ground, t)
	arrow_mm = _make_mm(amesh.commit(amat), Towers.PR_MAX, false, box)
	var ami := MultiMeshInstance3D.new()
	ami.multimesh = arrow_mm
	ami.transform = xf
	ami.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ami)


func _make_mm(mesh: Mesh, n: int, colors: bool, box: AABB) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = n
	mm.custom_aabb = box
	mm.visible_instance_count = 0
	return mm


func _shader_mat(code: String, ground: GroundData, t: Terrain) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("ground_tex", ground.tex)
	m.set_shader_parameter("grid_size", Vector2(t.gw, t.gh))
	m.set_shader_parameter("level_h", GroundData.LEVEL_H)
	_mats.append(m)
	return m


## Lysstyrke på enhetene (natt = litt lysere, så horden fortsatt synes).
func set_bright(b: float) -> void:
	for m in _mats:
		if m.shader.code.contains("uniform float bright"):
			m.set_shader_parameter("bright", b)


func update() -> void:
	horde_mm.visible_instance_count = eng.n_hi
	def_mm.visible_instance_count = eng.n_hi
	horde_mm.buffer = eng.ubuf
	def_mm.buffer = eng.ubuf
	arrow_mm.visible_instance_count = towers.pr_count
	arrow_mm.buffer = towers.pbuf


# --- Modeller (x/y = fotavtrykk med diameter 1, -z = opp, i samme mål; skaleres med enhetens størrelse) ---

func _with_blob(mb: MeshBuilder, mat: ShaderMaterial, ground: GroundData, t: Terrain, team_def: float) -> ArrayMesh:
	var mesh := mb.commit(mat)
	# Skyggeskive: egen flate med eget gjennomsiktig materiale
	var blob := MeshBuilder.new()
	var r := 0.62
	for s in 8:
		var a0 := TAU * s / 8.0
		var a1 := TAU * (s + 1) / 8.0
		blob.tri(Vector3.ZERO, Vector3(cos(a0) * r, sin(a0) * r, 0), Vector3(cos(a1) * r, sin(a1) * r, 0), Color.WHITE, Vector3(0, 0, -1))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = blob.verts
	arr[Mesh.ARRAY_NORMAL] = blob.norms
	arr[Mesh.ARRAY_COLOR] = blob.cols
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var bm := _shader_mat(BLOB_SHADER, ground, t)
	bm.set_shader_parameter("team_def", team_def)
	bm.render_priority = -1
	mesh.surface_set_material(1, bm)
	return mesh


# Horden: en krumbøyd skikkelse (sekskantet kropp som smalner oppover, spiss hode med to horn).
func _horde_mesh(ground: GroundData, t: Terrain, team_def: float) -> ArrayMesh:
	var mb := MeshBuilder.new()
	var body := Color(0.78, 0.78, 0.78)
	var head := Color(1.0, 1.0, 1.0)
	_frustum(mb, 6, 0.44, 0.0, 0.30, -1.0, body, body.lightened(0.1))
	_frustum(mb, 5, 0.26, -1.0, 0.04, -1.5, head, head)
	# Horn
	_frustum(mb, 3, 0.07, -1.25, 0.01, -1.75, head, head, Vector2(0.17, 0.0))
	_frustum(mb, 3, 0.07, -1.25, 0.01, -1.75, head, head, Vector2(-0.17, 0.0))
	var mat := _shader_mat(SHADER, ground, t)
	mat.set_shader_parameter("team_def", team_def)
	return _with_blob(mb, mat, ground, t, team_def)


# Dine soldater: firkantet kropp, hjelm, skjold og et høyt spyd (leses godt ovenfra).
func _soldier_mesh(ground: GroundData, t: Terrain, team_def: float) -> ArrayMesh:
	var mb := MeshBuilder.new()
	var body := Color(0.85, 0.85, 0.85)
	_zbox(mb, Vector3(-0.3, -0.25, 0.0), Vector3(0.3, 0.25, -1.1), body)
	_zbox(mb, Vector3(-0.2, -0.2, -1.1), Vector3(0.2, 0.2, -1.5), Color(1, 1, 1))
	_zbox(mb, Vector3(-0.45, -0.3, -0.25), Vector3(-0.33, 0.3, -0.95), Color(0.55, 0.55, 0.6))
	_zbox(mb, Vector3(0.34, -0.05, 0.0), Vector3(0.42, 0.03, -2.5), Color(0.4, 0.33, 0.25))
	var mat := _shader_mat(SHADER, ground, t)
	mat.set_shader_parameter("team_def", team_def)
	return _with_blob(mb, mat, ground, t, team_def)


# Boks i modellrommet der -z er opp.
func _zbox(mb: MeshBuilder, lo: Vector3, hi: Vector3, col: Color) -> void:
	var x0 := lo.x
	var x1 := hi.x
	var y0 := lo.y
	var y1 := hi.y
	var zb := lo.z
	var zt := hi.z
	var ctr := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (zb + zt) * 0.5)
	var p := [Vector3(x0, y0, zb), Vector3(x1, y0, zb), Vector3(x1, y1, zb), Vector3(x0, y1, zb),
			Vector3(x0, y0, zt), Vector3(x1, y0, zt), Vector3(x1, y1, zt), Vector3(x0, y1, zt)]
	var faces := [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
	for f in faces:
		var a: Vector3 = p[f[0]]
		var b: Vector3 = p[f[1]]
		var c: Vector3 = p[f[2]]
		var d: Vector3 = p[f[3]]
		var fc := (a + b + c + d) * 0.25
		var shade := col if f[0] == 4 else col.darkened(0.12)
		mb.quad(a, b, c, d, shade, fc - ctr)


# Avkortet kjegle med n sider fra radius r0 ved z0 til r1 ved z1 (z1 < z0 = høyere).
func _frustum(mb: MeshBuilder, n: int, r0: float, z0: float, r1: float, z1: float, side: Color, top: Color,
		off := Vector2.ZERO) -> void:
	var ctr := Vector3(off.x, off.y, (z0 + z1) * 0.5)
	for s in n:
		var a0 := TAU * (s + 0.5) / n
		var a1 := TAU * (s + 1.5) / n
		var p0 := Vector3(off.x + cos(a0) * r0, off.y + sin(a0) * r0, z0)
		var p1 := Vector3(off.x + cos(a1) * r0, off.y + sin(a1) * r0, z0)
		var q0 := Vector3(off.x + cos(a0) * r1, off.y + sin(a0) * r1, z1)
		var q1 := Vector3(off.x + cos(a1) * r1, off.y + sin(a1) * r1, z1)
		var shade := side.darkened(0.1 * float(s % 2))
		mb.quad(p0, p1, q1, q0, shade, (p0 + p1 + q0 + q1) * 0.25 - ctr)
		if r1 > 0.02:
			mb.tri(Vector3(off.x, off.y, z1), q0, q1, top, Vector3(0, 0, -1))
