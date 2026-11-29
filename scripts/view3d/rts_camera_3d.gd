class_name RtsCamera3D
extends Camera3D
## Strategikamera for 3D: ser skrått ned på et punkt på bakken.
##  flytt: WASD / piltaster / musa mot skjermkanten / hold midtre museknapp og dra
##  zoom: musehjulet (mot musepekeren), roter: Q / E
## Nært = flatere vinkel (ser mer av murene fra siden), langt unna = brattere (oversikt).
## Holdes innenfor kartet og virker også på pause.

var map_size := Vector2(100, 100)     # i ruter (= meter i 3D)
var input_enabled := true
var focus := Vector3.ZERO             # punktet kameraet ser på
var dist := 40.0
var yaw := 0.0                        # 0 = ser mot nord
var dist_min := 7.0
var dist_max := 200.0
var edge_px := 6.0
var _drag := false
var _ground_y := 0.8


func setup(size_cells: Vector2) -> void:
	map_size = size_cells
	process_mode = Node.PROCESS_MODE_ALWAYS
	fov = 40.0
	near = 0.3
	far = 900.0
	dist_max = maxf(size_cells.x, size_cells.y) * 1.05
	_apply()


func pitch() -> float:
	var f := clampf((dist - dist_min) / (dist_max - dist_min), 0.0, 1.0)
	return deg_to_rad(lerpf(42.0, 57.0, sqrt(f)))


func look_at_cell(p: Vector2, d: float, new_yaw := 0.0) -> void:
	focus = Vector3(p.x, _ground_y, p.y)
	dist = clampf(d, dist_min, dist_max)
	yaw = new_yaw
	_apply()


func fit_all() -> void:
	look_at_cell(map_size * 0.5 + Vector2(0, 4), dist_max, 0.0)


func _apply() -> void:
	focus.x = clampf(focus.x, 0.0, map_size.x)
	focus.z = clampf(focus.z, 0.0, map_size.y)
	var p := pitch()
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	position = focus + back * cos(p) * dist + Vector3.UP * sin(p) * dist
	look_at(focus, Vector3.UP)


func _process(delta: float) -> void:
	if not input_enabled:
		return
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		v.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		v.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		v.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		v.y += 1
	var win := get_window()
	if win.has_focus():
		var mp := get_viewport().get_mouse_position()
		var vs := get_viewport().get_visible_rect().size
		if mp.x >= 0 and mp.y >= 0 and mp.x <= vs.x and mp.y <= vs.y:
			if mp.x < edge_px:
				v.x -= 1
			elif mp.x > vs.x - edge_px:
				v.x += 1
			if mp.y < edge_px:
				v.y -= 1
			elif mp.y > vs.y - edge_px:
				v.y += 1
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		turn -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		turn += 1.0
	if v == Vector2.ZERO and turn == 0.0:
		return
	yaw += turn * delta * 1.8
	_pan(v.normalized() * dist * 0.9 * delta)
	_apply()


# Flytter fokuspunktet i skjermretning (x = høyre, y = ned på skjermen = mot kameraet).
func _pan(v: Vector2) -> void:
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	focus += right * v.x + back * v.y


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = mb.pressed
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var hit: Variant = ground_point(mb.position)
			var old := dist
			dist = clampf(dist * (0.87 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.15), dist_min, dist_max)
			# Zoom mot musepekeren: flytt fokus en del av veien mot punktet under musa
			if hit != null and dist < old:
				var h: Vector3 = hit
				focus = focus.lerp(Vector3(h.x, focus.y, h.z), 1.0 - dist / old)
			_apply()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _drag:
		var k := dist * 0.0016
		_pan(-mm.relative * k)
		_apply()


# Grovt punkt på et flatt plan i bakkehøyde (til zoom). Ekte treff på terrenget: Field3D.pick().
func ground_point(screen: Vector2) -> Variant:
	var o := project_ray_origin(screen)
	var d := project_ray_normal(screen)
	if absf(d.y) < 0.0001:
		return null
	var tt := (_ground_y - o.y) / d.y
	if tt < 0.0:
		return null
	return o + d * tt
