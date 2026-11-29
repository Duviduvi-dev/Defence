class_name BattleHud
extends CanvasLayer
## Alt på skjermen under et slag: toppfelt, bygge- og rekrutteringsknapper, minikart,
## meldinger og vinduer (daggry, seier, tap, pause). Bygges i kode.
## Sender signaler til battle.gd; battle.gd sender tilstand tilbake med set_status().

signal tool_chosen(t: int)
signal recruit_chosen(def_id: String)
signal start_night_pressed
signal speed_chosen(s: int)
signal pause_pressed
signal panel_choice(choice: String)

const TOOL_DEMOLISH := -1

var minimap: Minimap
var _root: Control
var _phase_label: Label
var _res_label: Label
var _keep_label: Label
var _horde_label: Label
var _speed_buttons: Array[Button] = []
var _pause_button: Button
var _tool_buttons := {}
var _recruit_buttons := {}
var _start_button: Button
var _msg: Label
var _msg_time := 0.0
var _panel: PanelContainer
var _panel_title: Label
var _panel_body: Label
var _panel_buttons: HBoxContainer


func setup(sim: BattleSim) -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# --- Toppfelt ---
	var top := _make_panel()
	top.anchor_right = 1.0
	top.offset_left = 0
	top.offset_right = 0
	_root.add_child(top)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 18)
	top.add_child(th)
	_phase_label = _label(16)
	_phase_label.custom_minimum_size.x = 300
	th.add_child(_phase_label)
	_res_label = _label(15)
	th.add_child(_res_label)
	_keep_label = _label(15)
	th.add_child(_keep_label)
	_horde_label = _label(15)
	th.add_child(_horde_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(spacer)
	_pause_button = _button("Pause", func() -> void: pause_pressed.emit())
	_pause_button.custom_minimum_size.x = 80
	th.add_child(_pause_button)
	for s in [1, 2, 3]:
		var b := _button("%dx" % s, func() -> void: speed_chosen.emit(s))
		b.toggle_mode = true
		b.custom_minimum_size.x = 44
		th.add_child(b)
		_speed_buttons.append(b)

	# --- Knapper nede til venstre ---
	var bottom := _make_panel()
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = 8
	bottom.offset_top = -8
	bottom.offset_bottom = -8
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(bottom)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bottom.add_child(bv)
	var build_row := HBoxContainer.new()
	bv.add_child(build_row)
	build_row.add_child(_row_title("Build"))
	for t in [BattleSim.T_PALISADE, BattleSim.T_GATE, BattleSim.T_TOWER]:
		var d: Dictionary = BattleSim.BUILD[t]
		var key: String = {BattleSim.T_PALISADE: "Q", BattleSim.T_GATE: "E", BattleSim.T_TOWER: "T"}[t]
		var b := _button("%s (%d)  [%s]" % [d["label"], d["cost"], key], func() -> void: tool_chosen.emit(t))
		b.toggle_mode = true
		build_row.add_child(b)
		_tool_buttons[t] = b
	var demo := _button("Demolish  [X]", func() -> void: tool_chosen.emit(TOOL_DEMOLISH))
	demo.toggle_mode = true
	build_row.add_child(demo)
	_tool_buttons[TOOL_DEMOLISH] = demo
	var rec_row := HBoxContainer.new()
	bv.add_child(rec_row)
	rec_row.add_child(_row_title("Recruit"))
	for id in BattleSim.REGIMENTS:
		var d: Dictionary = BattleSim.REGIMENTS[id]
		var rid: String = id
		var b := _button("%s x%d (%d silver)" % [d["label"], d["size"], d["cost"]], func() -> void: recruit_chosen.emit(rid))
		rec_row.add_child(b)
		_recruit_buttons[rid] = b
	_start_button = _button("Start night  [Enter]", func() -> void: start_night_pressed.emit())
	_start_button.add_theme_font_size_override("font_size", 17)
	bv.add_child(_start_button)
	var help := _label(12)
	help.text = "Left click: select / build / open gate   Right click: move / cancel   WASD: pan   Wheel: zoom   Space: pause   1-3: speed"
	help.modulate = Color(1, 1, 1, 0.7)
	bv.add_child(help)

	# --- Minikart nede til høyre ---
	var mp := _make_panel()
	mp.anchor_left = 1.0
	mp.anchor_right = 1.0
	mp.anchor_top = 1.0
	mp.anchor_bottom = 1.0
	mp.offset_left = -8
	mp.offset_right = -8
	mp.offset_top = -8
	mp.offset_bottom = -8
	mp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	mp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(mp)
	minimap = Minimap.new()
	mp.add_child(minimap)
	minimap.setup(sim)

	# --- Melding midt oppe ---
	_msg = _label(20)
	_msg.anchor_left = 0.5
	_msg.anchor_right = 0.5
	_msg.offset_top = 60
	_msg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_msg)

	# --- Vindu midt på skjermen ---
	_panel = _make_panel()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(420, 0)
	_root.add_child(_panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	_panel.add_child(pv)
	_panel_title = _label(26)
	_panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(_panel_title)
	_panel_body = _label(15)
	_panel_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(_panel_body)
	_panel_buttons = HBoxContainer.new()
	_panel_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel_buttons.add_theme_constant_override("separation", 12)
	pv.add_child(_panel_buttons)
	_panel.visible = false


func _process(delta: float) -> void:
	if _msg_time > 0.0:
		_msg_time -= delta
		_msg.modulate.a = clampf(_msg_time, 0.0, 1.0)


func show_message(text: String, secs: float = 3.0) -> void:
	_msg.text = text
	_msg_time = secs
	_msg.modulate.a = 1.0


# choices: liste med [knappetekst, valg-id]
func show_panel(title: String, body: String, choices: Array) -> void:
	_panel_title.text = title
	_panel_body.text = body
	for ch in _panel_buttons.get_children():
		ch.queue_free()
	for c in choices:
		var pair: Array = c
		var id: String = pair[1]
		var b := _button(pair[0], func() -> void: panel_choice.emit(id))
		b.custom_minimum_size = Vector2(140, 36)
		_panel_buttons.add_child(b)
	_panel.visible = true


func hide_panel() -> void:
	_panel.visible = false


func panel_open() -> bool:
	return _panel.visible


func set_status(st: Dictionary) -> void:
	_phase_label.text = st["phase"]
	_res_label.text = "Silver %d   Timber %d" % [st["silver"], st["timber"]]
	_keep_label.text = "Keep %d / %d" % [st["keep"], st["keep_max"]]
	_horde_label.text = st["horde"]
	var spd: int = st["speed"]
	for m in _speed_buttons.size():
		_speed_buttons[m].set_pressed_no_signal(m + 1 == spd)
	_pause_button.text = "Resume" if st["paused"] else "Pause"
	var prep: bool = st["can_build"]
	var tool: int = st["tool"]
	for t in _tool_buttons:
		var b: Button = _tool_buttons[t]
		b.disabled = not prep
		b.set_pressed_no_signal(t == tool)
	for id in _recruit_buttons:
		var b: Button = _recruit_buttons[id]
		var d: Dictionary = BattleSim.REGIMENTS[id]
		b.disabled = not prep or int(st["silver"]) < int(d["cost"])
	_start_button.disabled = not prep


func _make_panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.07, 0.09, 0.88)
	sb.border_color = Color(0.45, 0.36, 0.22, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	return p


func _label(fs: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _row_title(text: String) -> Label:
	var l := _label(14)
	l.text = text
	l.custom_minimum_size.x = 64
	l.modulate = Color(0.95, 0.8, 0.55)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(cb)
	return b
