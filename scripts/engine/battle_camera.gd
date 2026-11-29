class_name BattleCamera
extends Camera2D
## Kamera for store kart: WASD / piltaster / musa mot skjermkanten / hold midtre museknapp for å flytte,
## musehjulet zoomer mot musepekeren. Holdes alltid innenfor kartet. Virker også når spillet står på pause.

var world_size := Vector2(1000, 1000)
var input_enabled := true
var pan_speed := 900.0          # skjermpunkter per sekund
var edge_px := 6.0              # så nær kanten må musa være for å flytte
var zoom_max := 2.5
var _drag := false


func setup(ws: Vector2) -> void:
	world_size = ws
	process_mode = Node.PROCESS_MODE_ALWAYS


func min_zoom() -> float:
	var vs := get_viewport_rect().size
	return minf(vs.x / world_size.x, vs.y / world_size.y)


func fit_all() -> void:
	zoom = Vector2.ONE * min_zoom()
	position = world_size * 0.5
	clamp_view()


func look_at_point(p: Vector2, z: float) -> void:
	zoom = Vector2.ONE * z
	position = p
	clamp_view()


func _process(delta: float) -> void:
	if not input_enabled:
		return
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		v.y += 1.0
	if not _drag and get_window().has_focus():
		var vp := get_viewport()
		var m := vp.get_mouse_position()
		var vs := get_viewport_rect().size
		if Rect2(Vector2.ZERO, vs).has_point(m):
			if m.x <= edge_px:
				v.x -= 1.0
			elif m.x >= vs.x - edge_px:
				v.x += 1.0
			if m.y <= edge_px:
				v.y -= 1.0
			elif m.y >= vs.y - edge_px:
				v.y += 1.0
	if v != Vector2.ZERO:
		position += v.normalized() * pan_speed * delta / zoom.x
		clamp_view()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = mb.pressed
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var f := 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
			_zoom_at(mb.position, zoom.x * f)
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _drag:
		position -= mm.relative / zoom.x
		clamp_view()


# Zoom mot et punkt på skjermen, så punktet under musa blir liggende i ro.
func _zoom_at(screen_p: Vector2, z: float) -> void:
	var vs := get_viewport_rect().size
	var off := screen_p - vs * 0.5
	var world_p := position + off / zoom.x
	zoom = Vector2.ONE * clampf(z, min_zoom(), zoom_max)
	position = world_p - off / zoom.x
	clamp_view()


func clamp_view() -> void:
	var z := clampf(zoom.x, min_zoom(), zoom_max)
	zoom = Vector2(z, z)
	var half := get_viewport_rect().size * 0.5 / z
	for a in 2:
		if half[a] * 2.0 >= world_size[a]:
			position[a] = world_size[a] * 0.5
		else:
			position[a] = clampf(position[a], half[a], world_size[a] - half[a])
