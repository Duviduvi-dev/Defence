extends Control
## Hovedmeny: start slaget, velg lengde på kampanjen, stresstest, credits (Godot-lisensen), avslutt.

var _length_buttons := {}
var _credits: PanelContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.06, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)

	var title := _label("DEFENCE", 54)
	title.add_theme_color_override("font_color", Color(0.95, 0.75, 0.45))
	v.add_child(title)
	v.add_child(_label("Hold the last towns of Vellmark against the Gloam.", 17))
	v.add_child(_label("(working title, prototype)", 12))

	var map := MapData.load_map(Session.map_path)
	var mname: String = map.get("name", "?")
	var mdesc: String = map.get("desc", "")
	var info := _label("Map: %s\n%s" % [mname, mdesc], 14)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 460
	v.add_child(info)

	var lrow := HBoxContainer.new()
	lrow.alignment = BoxContainer.ALIGNMENT_CENTER
	lrow.add_theme_constant_override("separation", 8)
	v.add_child(lrow)
	lrow.add_child(_label("Campaign length:", 15))
	for id in Session.LENGTHS:
		var lid: String = id
		var nights := MapData.night_count(Session.map_path, float(Session.LENGTHS[lid]))
		var b := _button("%s (%d nights)" % [Session.LENGTH_LABELS[lid], nights], func() -> void: _pick_length(lid))
		b.toggle_mode = true
		lrow.add_child(b)
		_length_buttons[lid] = b
	_pick_length(Session.length_id)

	v.add_child(_button("Start battle", func() -> void: get_tree().change_scene_to_file("res://battle.tscn")))
	v.add_child(_button("Field test (dev)", func() -> void: get_tree().change_scene_to_file("res://field_test.tscn")))
	if OS.is_debug_build():
		v.add_child(_button("Lab (dev)", func() -> void: get_tree().change_scene_to_file("res://lab.tscn")))
	v.add_child(_button("Stress test", func() -> void: get_tree().change_scene_to_file("res://stress_test.tscn")))
	v.add_child(_button("Credits", func() -> void: _credits.visible = true))
	v.add_child(_button("Quit", func() -> void: get_tree().quit()))

	# Credits: Godot-lisensen må være med
	_credits = PanelContainer.new()
	_credits.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits.offset_left = 120
	_credits.offset_right = -120
	_credits.offset_top = 60
	_credits.offset_bottom = -60
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.1, 0.97)
	sb.border_color = Color(0.45, 0.36, 0.22)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(16)
	_credits.add_theme_stylebox_override("panel", sb)
	add_child(_credits)
	var cv := VBoxContainer.new()
	_credits.add_child(cv)
	cv.add_child(_label("Credits", 26))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(scroll)
	var txt := Label.new()
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_theme_font_size_override("font_size", 13)
	txt.text = "Game design and code: made for this project.\n\nThis game uses Godot Engine, available under the following license:\n\n" + Engine.get_license_text()
	scroll.add_child(txt)
	cv.add_child(_button("Back", func() -> void: _credits.visible = false))
	_credits.visible = false
	if Session.shot_dir != "":
		_shot_menu()


func _pick_length(id: String) -> void:
	Session.length_id = id
	for k in _length_buttons:
		var b: Button = _length_buttons[k]
		b.set_pressed_no_signal(k == id)


func _label(text: String, fs: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(220, 36)
	b.pressed.connect(cb)
	return b


# --shot=<mappe> (tools/run.ps1 main): skjermbilde av menyen, så avslutt.
func _shot_menu() -> void:
	DirAccess.make_dir_recursive_absolute(Session.shot_dir)
	for m in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(Session.shot_dir.path_join("0_menu.png"))
	get_tree().quit(0)
