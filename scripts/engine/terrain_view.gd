class_name TerrainView
extends Node2D
## Tegner terrenget: høyere = lysere topp, mørk klippevegg på sørsiden, skygge mot øst/sør, lys kant på toppen.
## Kløfter er nesten svarte med vegger. Ramper er trinn fra lav til høy farge. Murer og borgen tegnes på toppen.
## Bakken tegnes bare én gang; murene bare når de endres.

const T := Terrain.TILE
const H_COL := [Color(0.16, 0.19, 0.12), Color(0.34, 0.36, 0.24), Color(0.54, 0.52, 0.42)]
const ROCK := Color(0.25, 0.21, 0.17)   # klippevegg
const CHASM_COL := Color(0.035, 0.035, 0.045)
const FACE_PX := 14.0           # høyden på klippeveggen per høydenivå
const SHADOW_PX := 10.0
const WALL_TOP := Color(0.62, 0.60, 0.56)
const WALL_FACE := Color(0.33, 0.31, 0.29)
const KEEP_TOP := Color(0.55, 0.50, 0.44)

var t: Terrain
var _ground: Node2D
var _walls: Node2D
var _drawn_walls := -1
var _drawn_hp := -1
var _hp_timer := 0.0


func setup(terrain: Terrain) -> void:
	t = terrain
	_ground = Node2D.new()
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	_walls = Node2D.new()
	_walls.draw.connect(_draw_walls)
	add_child(_walls)


func _process(delta: float) -> void:
	_hp_timer -= delta
	if t.walls_version != _drawn_walls or (t.wall_hp_version != _drawn_hp and _hp_timer <= 0.0):
		_drawn_walls = t.walls_version
		_drawn_hp = t.wall_hp_version
		_hp_timer = 0.25
		_walls.queue_redraw()


# Høyde brukt til tegning: kløft regnes som veldig lavt.
func _eh(c: int) -> float:
	if t.chasm[c] == 1:
		return -2.0
	return float(t.height[c])


func _top_color(x: int, y: int) -> Color:
	var c := y * t.gw + x
	if t.chasm[c] == 1:
		return CHASM_COL
	var col: Color = H_COL[t.height[c]]
	# Litt variasjon i flater på 4x4 ruter, så bakken ikke er helt flat
	var n := ((x / 6) * 73856093) ^ ((y / 6) * 19349663)
	var v := float((n >> 3) & 15) / 15.0 - 0.5
	return col.lightened(v * 0.035) if v > 0.0 else col.darkened(-v * 0.035)


func _draw_ground() -> void:
	var gw := t.gw
	var gh := t.gh
	# 1) Toppene, slått sammen til lange striper med samme farge
	for y in gh:
		var x := 0
		while x < gw:
			var col := _top_color(x, y)
			var x2 := x + 1
			while x2 < gw and t.ramp[y * gw + x2] == 0 and t.ramp[y * gw + x] == 0 and _top_color(x2, y) == col:
				x2 += 1
			_ground.draw_rect(Rect2(x * T, y * T, (x2 - x) * T, T), col)
			x = x2
	# 2) Ramper: trinn fra lav til høy farge i retning oppover
	for rr in t.ramp_rects:
		_draw_ramp(rr[0], int(rr[1]), int(rr[2]))
	# 3) Klippevegger, skygger og lyse kanter der høyden skifter
	for y in gh:
		for x in gw:
			var c := y * gw + x
			var h := _eh(c)
			var px := float(x * T)
			var py := float(y * T)
			# Sør: lavere rute under -> vegg (mørk versjon av toppen) + skygge under den
			if y + 1 < gh:
				var s := c + gw
				var hs := _eh(s)
				if hs < h and not _ramp_joins(s, c, 3):
					var fh := minf(float(T), FACE_PX * (h - hs)) if hs >= 0.0 else float(T)
					var top_col: Color = H_COL[t.height[c]] if t.chasm[c] == 0 else CHASM_COL
					var face := ROCK.lerp(top_col, 0.25).darkened(0.1 * (h - maxf(hs, 0.0)))
					if hs < 0.0:
						# Ned i kløfta: vegg som går over i mørke
						_ground.draw_rect(Rect2(px, py + T, T, T * 0.45), face)
						_ground.draw_rect(Rect2(px, py + T * 1.45, T, T * 0.25), face.darkened(0.5))
					else:
						_ground.draw_rect(Rect2(px, py + T, T, fh), face)
						_ground.draw_rect(Rect2(px, py + T + fh - 2.0, T, 2.0), face.darkened(0.4))
						_ground.draw_rect(Rect2(px, py + T + fh, T, SHADOW_PX * 0.6), Color(0, 0, 0, 0.22))
			# Øst: lavere rute til høyre -> skygge på den
			if x + 1 < gw:
				var e := c + 1
				var he := _eh(e)
				if he < h and not _ramp_joins(e, c, 2):
					var w := SHADOW_PX * minf(h - he, 2.0)
					_ground.draw_rect(Rect2(px + T, py, w, T), Color(0, 0, 0, 0.32))
			# Vest: lavere rute til venstre -> mørk kantlinje
			if x > 0:
				var wc := c - 1
				if _eh(wc) < h and not _ramp_joins(wc, c, 0):
					_ground.draw_rect(Rect2(px - 3.0, py, 3.0, T), Color(0, 0, 0, 0.45))
			# Nord: lavere rute over -> lys kant på toppen av denne
			if y > 0:
				var nc := c - gw
				if _eh(nc) < h and t.chasm[c] == 0 and not _ramp_joins(nc, c, 1):
					_ground.draw_rect(Rect2(px, py, T, 3.0), (H_COL[t.height[c]] as Color).lightened(0.3))
	# 4) Der horden kommer inn
	for r in t.spawns:
		_ground.draw_rect(Rect2(Vector2(r.position) * T, Vector2(r.size) * T), Color(0.5, 0.3, 0.8, 0.10))
	# 5) Borgen
	var kr := Rect2(Vector2(t.keep_rect.position) * T, Vector2(t.keep_rect.size) * T)
	_ground.draw_rect(Rect2(kr.position + Vector2(8, 8), kr.size), Color(0, 0, 0, 0.35))
	_ground.draw_rect(Rect2(kr.position.x, kr.end.y - 4, kr.size.x, 14), KEEP_TOP.darkened(0.5))
	_ground.draw_rect(Rect2(kr.position.x, kr.position.y - 10, kr.size.x, kr.size.y + 6), KEEP_TOP)
	_ground.draw_rect(Rect2(kr.position.x + 14, kr.position.y + 4, kr.size.x - 28, kr.size.y - 28), KEEP_TOP.darkened(0.2))
	var fp := kr.get_center() + Vector2(0, -20)
	_ground.draw_line(fp, fp + Vector2(0, -36), Color(0.15, 0.12, 0.1), 3.0)
	_ground.draw_rect(Rect2(fp + Vector2(1, -36), Vector2(20, 12)), Color(0.75, 0.15, 0.12))


# Er rute a en rampe som går opp mot b (b ligger i retning k fra a)? Da skal det ikke være klippe mellom dem.
func _ramp_joins(a: int, _b: int, k: int) -> bool:
	return t.ramp[a] == 1 + k


func _draw_ramp(r: Rect2i, dirn: int, low: int) -> void:
	var lo: Color = H_COL[low]
	var hi: Color = H_COL[mini(low + 1, Terrain.MAX_HEIGHT)]
	var rect := Rect2(Vector2(r.position) * T, Vector2(r.size) * T)
	var horizontal := dirn == 0 or dirn == 2
	var length := rect.size.x if horizontal else rect.size.y
	var steps := maxi(int(length / 12.0), 3)
	for s in steps:
		var f := float(s) / float(steps)
		var g := (float(s) + 0.5) / float(steps)
		# f = 0 i den lave enden
		var col := lo.lerp(hi, g)
		var a := f * length
		var b := float(s + 1) / float(steps) * length
		var seg: Rect2
		match dirn:
			0: seg = Rect2(rect.position.x + a, rect.position.y, b - a, rect.size.y)
			2: seg = Rect2(rect.end.x - b, rect.position.y, b - a, rect.size.y)
			1: seg = Rect2(rect.position.x, rect.position.y + a, rect.size.x, b - a)
			_: seg = Rect2(rect.position.x, rect.end.y - b, rect.size.x, b - a)
		_ground.draw_rect(seg, col)
		# Trinnkant
		var edge := Color(0, 0, 0, 0.18)
		match dirn:
			0: _ground.draw_line(Vector2(seg.position.x, seg.position.y), Vector2(seg.position.x, seg.end.y), edge, 1.0)
			2: _ground.draw_line(Vector2(seg.end.x, seg.position.y), Vector2(seg.end.x, seg.end.y), edge, 1.0)
			1: _ground.draw_line(Vector2(seg.position.x, seg.position.y), Vector2(seg.end.x, seg.position.y), edge, 1.0)
			_: _ground.draw_line(Vector2(seg.position.x, seg.end.y), Vector2(seg.end.x, seg.end.y), edge, 1.0)
	# Sidekanter, så rampen leses som en egen bit
	var side := Color(0, 0, 0, 0.35)
	if horizontal:
		_ground.draw_line(rect.position, Vector2(rect.end.x, rect.position.y), side, 2.0)
		_ground.draw_line(Vector2(rect.position.x, rect.end.y), rect.end, side, 2.0)
	else:
		_ground.draw_line(rect.position, Vector2(rect.position.x, rect.end.y), side, 2.0)
		_ground.draw_line(Vector2(rect.end.x, rect.position.y), rect.end, side, 2.0)


func _draw_walls() -> void:
	var gw := t.gw
	for c in t.cells:
		var hpv := t.wall[c]
		if hpv <= 0.0:
			continue
		var x := c % gw
		var y := c / gw
		var r := Rect2(x * T, y * T, T, T)
		var s_wall := y + 1 < t.gh and t.wall[c + gw] > 0.0
		_walls.draw_rect(Rect2(r.position + Vector2(5, 5), r.size), Color(0, 0, 0, 0.3))
		if not s_wall:
			_walls.draw_rect(Rect2(r.position.x, r.end.y - 6, T, 10), WALL_FACE)
		_walls.draw_rect(Rect2(r.position.x, r.position.y - 4, T, T - 2), WALL_TOP)
		# Steinfuger
		_walls.draw_line(Vector2(r.position.x, r.position.y + 7), Vector2(r.end.x, r.position.y + 7), WALL_FACE, 1.0)
		_walls.draw_line(Vector2(r.position.x + 12, r.position.y - 4), Vector2(r.position.x + 12, r.position.y + 7), WALL_FACE, 1.0)
		if hpv < t.wall_hp:
			var f := hpv / t.wall_hp
			_walls.draw_rect(Rect2(r.position.x + 2, r.position.y - 9, T - 4, 3), Color(0, 0, 0, 0.6))
			_walls.draw_rect(Rect2(r.position.x + 2, r.position.y - 9, (T - 4) * f, 3), Color(0.9, 0.3, 0.2))
