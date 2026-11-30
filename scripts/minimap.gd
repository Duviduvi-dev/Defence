class_name Minimap
extends Control
## Lite kart nede i hjørnet: terreng (høyde, kløfter), byggebiter, borgen, innganger, alle enheter som prikker
## (varme = dine, kalde = horden), og hva kameraet ser. Klikk eller dra for å flytte kameraet.

signal jump(world: Vector2)

const H_COL := [Color(0.16, 0.19, 0.12), Color(0.3, 0.32, 0.22), Color(0.48, 0.46, 0.38)]

var t: Terrain
var eng: UnitEngine
var view_rect := Rect2()
var _img: Image
var _tex: ImageTexture
var _base := PackedByteArray()
var _base_version := -1
var _timer := 0.0
var _dragging := false


func setup(terrain: Terrain, engine: UnitEngine) -> void:
	t = terrain
	eng = engine
	var w := 256.0
	custom_minimum_size = Vector2(w, w * float(t.gh) / float(t.gw))
	mouse_filter = Control.MOUSE_FILTER_STOP
	_img = Image.create(t.gw, t.gh, false, Image.FORMAT_RGB8)
	_tex = ImageTexture.create_from_image(_img)
	refresh()


func _process(delta: float) -> void:
	if t == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.25
		refresh()
	queue_redraw()


# Bygger bildet på nytt: bakgrunn (bare når biter har endret seg) og enhetene oppå.
func refresh() -> void:
	if t.walls_version != _base_version:
		_base_version = t.walls_version
		_build_base()
	var data := _base.duplicate()
	var alive := eng.alive
	var pos := eng.pos
	var team := eng.team
	var gw := t.gw
	var tile := float(Terrain.TILE)
	for i in range(eng.n_hi):
		if alive[i] == 0:
			continue
		var p := pos[i]
		var o := (clampi(int(p.y / tile), 0, t.gh - 1) * gw + clampi(int(p.x / tile), 0, gw - 1)) * 3
		if team[i] == 1:
			data[o] = 150
			data[o + 1] = 130
			data[o + 2] = 235
		else:
			data[o] = 255
			data[o + 1] = 200
			data[o + 2] = 80
	_img.set_data(t.gw, t.gh, false, Image.FORMAT_RGB8, data)
	_tex.update(_img)


func _build_base() -> void:
	_base.resize(t.cells * 3)
	for c in t.cells:
		var col: Color = H_COL[t.height[c]]
		if t.chasm[c] == 1:
			col = Color(0.03, 0.03, 0.04)
		elif t.ramp[c] != 0:
			col = col.lightened(0.12)
		match t.piece[c]:
			Terrain.P_PALISADE:
				col = Color(0.55, 0.38, 0.2)
			Terrain.P_STONE:
				col = Color(0.62, 0.6, 0.56)
			Terrain.P_STAIRS:
				col = Color(0.5, 0.48, 0.44)
			Terrain.P_GATE:
				col = Color(0.75, 0.52, 0.25)
			Terrain.P_TOWER:
				col = Color(0.85, 0.8, 0.62)
		if t.keep[c] == 1:
			col = Color(0.8, 0.75, 0.66)
		elif t.spawn[c] == 1:
			col = Color(0.45, 0.22, 0.6)
		_base[c * 3] = col.r8
		_base[c * 3 + 1] = col.g8
		_base[c * 3 + 2] = col.b8


func _draw() -> void:
	if _tex == null:
		return
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
	var sc := size / t.world_size
	var r := Rect2(view_rect.position * sc, view_rect.size * sc).intersection(Rect2(Vector2.ZERO, size))
	draw_rect(r, Color(1, 1, 1, 0.8), false, 1.0)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		if mb.pressed:
			jump.emit(mb.position / size * t.world_size)
		accept_event()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _dragging:
		jump.emit(mm.position.clamp(Vector2.ZERO, size) / size * t.world_size)
		accept_event()
