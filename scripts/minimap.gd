class_name Minimap
extends Control
## Lite kart nede i hjørnet: terreng, bygninger, alle enheter som prikker, og hva kameraet ser.
## Klikk eller dra for å flytte kameraet.

signal jump(world: Vector2)

var sim: BattleSim
var view_rect := Rect2()
var _img: Image
var _tex: ImageTexture
var _base := PackedByteArray()
var _base_version := -1
var _timer := 0.0
var _dragging := false


func setup(s: BattleSim) -> void:
	sim = s
	custom_minimum_size = Vector2(256, 160)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_img = Image.create(sim.gw, sim.gh, false, Image.FORMAT_RGB8)
	_tex = ImageTexture.create_from_image(_img)
	refresh()


func _process(delta: float) -> void:
	if sim == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.25
		refresh()
	queue_redraw()


# Bygger bildet på nytt: bakgrunn (bare når bygninger har endret seg) og enhetene oppå.
func refresh() -> void:
	if sim.struct_version != _base_version:
		_base_version = sim.struct_version
		_build_base()
	var data := _base.duplicate()
	var hp := sim.hp
	var pos := sim.pos
	var kind := sim.kind
	var gw := sim.gw
	var t := BattleSim.TILE
	for i in range(sim.n_hi):
		if hp[i] <= 0.0:
			continue
		var p := pos[i]
		var cx := clampi(int(p.x / t), 0, gw - 1)
		var cy := clampi(int(p.y / t), 0, sim.gh - 1)
		var o := (cy * gw + cx) * 3
		if kind[i] >= BattleSim.U_HUSK:
			data[o] = 150
			data[o + 1] = 130
			data[o + 2] = 235
		else:
			data[o] = 255
			data[o + 1] = 185
			data[o + 2] = 70
	_img.set_data(sim.gw, sim.gh, false, Image.FORMAT_RGB8, data)
	_tex.update(_img)


func _build_base() -> void:
	_base.resize(sim.cells * 3)
	var tile := sim.tile
	for c in sim.cells:
		var col := Color(0.16, 0.18, 0.13)
		match int(tile[c]):
			BattleSim.T_ROCK:
				col = Color(0.36, 0.35, 0.38)
			BattleSim.T_PALISADE:
				col = Color(0.55, 0.38, 0.2)
			BattleSim.T_GATE:
				col = Color(0.7, 0.5, 0.25)
			BattleSim.T_TOWER:
				col = Color(0.85, 0.8, 0.6)
			BattleSim.T_KEEP:
				col = Color(0.75, 0.72, 0.65)
		_base[c * 3] = col.r8
		_base[c * 3 + 1] = col.g8
		_base[c * 3 + 2] = col.b8
	for s in sim.spawns:
		var sc: Vector2i = s["cell"]
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var x := clampi(sc.x + dx, 0, sim.gw - 1)
				var y := clampi(sc.y + dy, 0, sim.gh - 1)
				var o := (y * sim.gw + x) * 3
				_base[o] = 120
				_base[o + 1] = 60
				_base[o + 2] = 170


func _draw() -> void:
	if _tex == null:
		return
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
	var sc := size / sim.world_size
	var r := Rect2(view_rect.position * sc, view_rect.size * sc).intersection(Rect2(Vector2.ZERO, size))
	draw_rect(r, Color(1, 1, 1, 0.8), false, 1.0)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		if mb.pressed:
			jump.emit(mb.position / size * sim.world_size)
		accept_event()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _dragging:
		jump.emit(mm.position.clamp(Vector2.ZERO, size) / size * sim.world_size)
		accept_event()
