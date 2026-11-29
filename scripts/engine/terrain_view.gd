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


# --- Byggebiter -------------------------------------------------------------------------------

func _draw_walls() -> void:
	var gw := t.gw
	# Tegnes rad for rad ovenfra, så høye biter lenger ned dekker over de bak
	for c in t.cells:
		var p := t.piece[c]
		if p == Terrain.P_NONE:
			continue
		var x := c % gw
		var y := c / gw
		var r := Rect2(x * T, y * T, T, T)
		match p:
			Terrain.P_PALISADE:
				_draw_palisade(c, r)
			Terrain.P_STONE:
				_draw_stone(c, r)
			Terrain.P_STAIRS:
				_draw_stairs(c, r)
			Terrain.P_GATE:
				_draw_gate(c, r)
			Terrain.P_TOWER:
				if t.tower_at[c] == c:
					_draw_tower(c)
	# hp-streker til slutt, over alt
	for c in t.cells:
		var hpv := t.wall[c]
		if hpv <= 0.0 or hpv >= t.wall_max[c]:
			continue
		if t.piece[c] == Terrain.P_TOWER and t.tower_at[c] != c:
			continue
		var r := Rect2((c % gw) * T, (c / gw) * T, T, T)
		var f := hpv / t.wall_max[c]
		_walls.draw_rect(Rect2(r.position.x + 2, r.position.y - 9, T - 4, 3), Color(0, 0, 0, 0.6))
		_walls.draw_rect(Rect2(r.position.x + 2, r.position.y - 9, (T - 4) * f, 3), Color(0.9, 0.3, 0.2))


func _same(c: int, k: int, kinds: Array) -> bool:
	var x := c % t.gw + int(Terrain.DX[k])
	var y := c / t.gw + int(Terrain.DY[k])
	if x < 0 or y < 0 or x >= t.gw or y >= t.gh:
		return false
	return kinds.has(int(t.piece[y * t.gw + x]))


const PALISADE := Color(0.45, 0.30, 0.17)
const PALISADE_TIP := Color(0.62, 0.45, 0.27)
const STONE_SIDE := Color(0.36, 0.34, 0.32)
const STONE_EDGE := Color(0.50, 0.48, 0.45)
const WALKWAY := Color(0.60, 0.57, 0.52)
const GATE_WOOD := Color(0.40, 0.26, 0.14)

# Palisade: tett rad med spisse stokker, koblet til naboer av samme slag.
func _draw_palisade(c: int, r: Rect2) -> void:
	var ctr := r.get_center()
	var kinds := [Terrain.P_PALISADE, Terrain.P_GATE, Terrain.P_STONE, Terrain.P_TOWER]
	_walls.draw_circle(ctr + Vector2(4, 5), 7.0, Color(0, 0, 0, 0.25))
	for k in 4:
		if _same(c, k, kinds):
			var e := ctr + Vector2(Terrain.DX[k], Terrain.DY[k]) * (T * 0.5)
			_walls.draw_line(ctr, e, PALISADE, 11.0)
	# To-tre stokker per rute, spisse topper
	_walls.draw_circle(ctr, 6.5, PALISADE)
	_walls.draw_circle(ctr + Vector2(-1.5, -1.5), 3.5, PALISADE_TIP)


# Steinmur: hevet ett nivå. Lys murgang på toppen, mørk vegg mot sør, brystvern langs kanter som ikke er mur.
func _draw_stone(c: int, r: Rect2) -> void:
	var walls := [Terrain.P_STONE, Terrain.P_TOWER, Terrain.P_GATE]
	var face := FACE_PX
	_walls.draw_rect(Rect2(r.position + Vector2(T, 0), Vector2(SHADOW_PX, T)), Color(0, 0, 0, 0.25))
	if not _same(c, 1, walls):
		_walls.draw_rect(Rect2(r.position.x, r.end.y - 4, T, face), STONE_SIDE)
		_walls.draw_rect(Rect2(r.position.x, r.end.y - 4 + face, T, 4), Color(0, 0, 0, 0.25))
		# Steinfuger i veggen
		_walls.draw_line(Vector2(r.position.x + 8, r.end.y - 4), Vector2(r.position.x + 8, r.end.y - 4 + face), Color(0, 0, 0, 0.25), 1.0)
		_walls.draw_line(Vector2(r.position.x + 18, r.end.y - 4), Vector2(r.position.x + 18, r.end.y - 4 + face), Color(0, 0, 0, 0.25), 1.0)
	_walls.draw_rect(Rect2(r.position.x, r.position.y - 4, T, T), WALKWAY)
	# Brystvern (små tinder) på kanter mot det fri
	for k in 4:
		if _same(c, k, walls):
			continue
		var top := Rect2(r.position.x, r.position.y - 4, T, T)
		match k:
			0: _merlons(Vector2(top.end.x - 4, top.position.y), Vector2(0, 1), STONE_EDGE)
			2: _merlons(top.position, Vector2(0, 1), STONE_EDGE)
			3: _merlons(top.position, Vector2(1, 0), STONE_EDGE)
			1: _merlons(Vector2(top.position.x, top.end.y - 4), Vector2(1, 0), STONE_EDGE)


func _merlons(start: Vector2, along: Vector2, col: Color) -> void:
	for m in 3:
		var p := start + along * (m * 8.0 + 1.0)
		_walls.draw_rect(Rect2(p, Vector2(4, 4) if along.x > 0.0 else Vector2(4, 5)), col)


# Trapp: trinn som blir lysere oppover mot muren.
func _draw_stairs(c: int, r: Rect2) -> void:
	var dirn := int(t.stair[c]) - 1
	var lo := WALKWAY.darkened(0.35)
	for s in 4:
		var f := (float(s) + 0.5) / 4.0
		var col := lo.lerp(WALKWAY, f)
		var a := float(s) / 4.0 * T
		var b := float(s + 1) / 4.0 * T
		var seg: Rect2
		match dirn:
			0: seg = Rect2(r.position.x + a, r.position.y, b - a, T)
			2: seg = Rect2(r.end.x - b, r.position.y, b - a, T)
			1: seg = Rect2(r.position.x, r.position.y + a, T, b - a)
			_: seg = Rect2(r.position.x, r.end.y - b, T, b - a)
		_walls.draw_rect(seg, col)
		_walls.draw_rect(seg, Color(0, 0, 0, 0.25), false, 1.0)


# Port: kraftige tømmerdører med jernbånd mellom to stolper. Åpen = dørene slått inn til sidene, åpning i midten.
func _draw_gate(c: int, r: Rect2) -> void:
	var walls := [Terrain.P_PALISADE, Terrain.P_STONE, Terrain.P_GATE, Terrain.P_TOWER]
	var horizontal := _same(c, 0, walls) or _same(c, 2, walls)
	var post := Color(0.22, 0.15, 0.09)
	var iron := Color(0.18, 0.18, 0.2)
	var shut := t.gate_open[c] == 0
	_walls.draw_rect(Rect2(r.position + Vector2(4, 4), r.size), Color(0, 0, 0, 0.3))
	if horizontal:
		_walls.draw_rect(Rect2(r.position.x - 2, r.position.y + 2, 6, T - 4), post)
		_walls.draw_rect(Rect2(r.end.x - 4, r.position.y + 2, 6, T - 4), post)
		if shut:
			_walls.draw_rect(Rect2(r.position.x + 4, r.position.y + 5, T - 8, T - 10), GATE_WOOD)
			_walls.draw_rect(Rect2(r.position.x + 4, r.position.y + 8, T - 8, 2), iron)
			_walls.draw_rect(Rect2(r.position.x + 4, r.end.y - 10, T - 8, 2), iron)
			_walls.draw_line(Vector2(r.get_center().x, r.position.y + 5), Vector2(r.get_center().x, r.end.y - 5), post, 1.5)
		else:
			_walls.draw_rect(Rect2(r.position.x + 4, r.position.y - 4, 4, 12), GATE_WOOD)
			_walls.draw_rect(Rect2(r.end.x - 8, r.position.y - 4, 4, 12), GATE_WOOD)
	else:
		_walls.draw_rect(Rect2(r.position.x + 2, r.position.y - 2, T - 4, 6), post)
		_walls.draw_rect(Rect2(r.position.x + 2, r.end.y - 4, T - 4, 6), post)
		if shut:
			_walls.draw_rect(Rect2(r.position.x + 5, r.position.y + 4, T - 10, T - 8), GATE_WOOD)
			_walls.draw_rect(Rect2(r.position.x + 8, r.position.y + 4, 2, T - 8), iron)
			_walls.draw_rect(Rect2(r.end.x - 10, r.position.y + 4, 2, T - 8), iron)
			_walls.draw_line(Vector2(r.position.x + 5, r.get_center().y), Vector2(r.end.x - 5, r.get_center().y), post, 1.5)
		else:
			_walls.draw_rect(Rect2(r.position.x - 4, r.position.y + 4, 12, 4), GATE_WOOD)
			_walls.draw_rect(Rect2(r.position.x - 4, r.end.y - 8, 12, 4), GATE_WOOD)

# Tårn (2x2): hevet to nivåer, høy vegg mot sør, tinder rundt, en bueskytter på toppen.
func _draw_tower(a: int) -> void:
	var r := Rect2(Vector2(a % t.gw, a / t.gw) * T, Vector2(2 * T, 2 * T))
	var face := FACE_PX * 2.0
	_walls.draw_rect(Rect2(r.position + Vector2(2 * T, 4), Vector2(SHADOW_PX * 1.6, 2 * T)), Color(0, 0, 0, 0.28))
	_walls.draw_rect(Rect2(r.position.x, r.end.y - 8, r.size.x, face), STONE_SIDE.darkened(0.1))
	_walls.draw_rect(Rect2(r.position.x, r.end.y - 8 + face, r.size.x, 5), Color(0, 0, 0, 0.25))
	var top := Rect2(r.position.x - 2, r.position.y - 10, r.size.x + 4, r.size.y + 2)
	_walls.draw_rect(top, WALKWAY.lightened(0.08))
	_walls.draw_rect(top, STONE_SIDE, false, 2.0)
	for m in 4:
		var off := 2.0 + m * 12.0
		_walls.draw_rect(Rect2(top.position.x + off, top.position.y, 6, 5), STONE_EDGE)
		_walls.draw_rect(Rect2(top.position.x + off, top.end.y - 5, 6, 5), STONE_EDGE)
		_walls.draw_rect(Rect2(top.position.x, top.position.y + off, 5, 6), STONE_EDGE)
		_walls.draw_rect(Rect2(top.end.x - 5, top.position.y + off, 5, 6), STONE_EDGE)
	var ctr := top.get_center()
	_walls.draw_circle(ctr, 5.0, Color(0.85, 0.72, 0.35))
	_walls.draw_line(ctr + Vector2(-6, -5), ctr + Vector2(6, -5), Color(0.35, 0.22, 0.1), 2.0)