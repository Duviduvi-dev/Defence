class_name BattleHud
extends CanvasLayer
## Alt på skjermen under et slag: toppfelt, bygge-, felle-, rekrutterings- og ordreknapper, minikart,
## meldinger og vinduer (daggry, seier, tap, pause). Bygges i kode.
## Knappene lages fra datafilene (byggebiter, feller, soldater), så prisene i Laben vises her.
## Sender signaler til battle.gd; battle.gd sender tilstand tilbake med set_status().

signal tool_chosen(tool: int)
signal recruit_chosen(def_id: String)
signal order_chosen(order: String)
signal start_night_pressed
signal speed_chosen(s: int)
signal pause_pressed
signal panel_choice(choice: String)

const TOOL_NONE := 0
const TOOL_DEMOLISH := -1
const TOOL_TRAP := 100              # + felletype (100, 101, ...)

var minimap: Minimap
var _root: Control
var _phase_label: Label
var _res_label: Label
var _keep_label: Label
var _horde_label: Label
var _speed_buttons: Array[Button] = []
var _pause_button: Button
var _tool_buttons := {}             # verktøy -> Button
var _tool_cost := {}                # verktøy -> Vector2i(tømmer, stein)
var _recruit_buttons := {}          # id -> Button
var _recruit_cost := {}
var _order_buttons: Array[Button] = []
var _sel_label: Label
var _start_button: Button
var _msg: Label
var _msg_time := 0.0
var _panel: PanelContainer
var _panel_title: Label
var _panel_body: Label
var _panel_buttons: HBoxContainer


## info: {"pieces": [{tool, label, key, timber, stone}], "traps": [{tool, label, timber, stone}],
##        "recruits": [{id, label, size, cost}]}
func setup(t: Terrain, eng: UnitEngine, info: Dictionary) -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# --- Toppfelt ---
	var top := _make_panel()
	top.anchor_right = 1.0
	_root.add_child(top)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 18)
	top.add_child(th)
	_phase_label = _label(16)
	_phase_label.custom_minimum_size.x = 260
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
	_pause_button.custom_minimum_size.x = 76
	th.add_child(_pause_button)
	for s in [1, 2, 3]:
		var b := _button("%dx" % s, func() -> void: speed_chosen.emit(s))
		b.toggle_mode = true
		b.tooltip_text = "Speed %dx  [F%d]" % [s, s]
		b.custom_minimum_size.x = 40
		th.add_child(b)
		_speed_buttons.append(b)

	# --- Knapper nede til venstre ---
	var bottom := _make_panel()
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.anchor_right = 1.0
	bottom.offset_left = 8
	bottom.offset_right = -292     # minikartet står til høyre
	bottom.offset_top = -8
	bottom.offset_bottom = -8
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(bottom)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	bottom.add_child(bv)

	var build_row := _row()
	bv.add_child(build_row)
	build_row.add_child(_row_title("Build"))
	for p in info.get("pieces", []):
		var pd: Dictionary = p
		_tool_button(build_row, int(pd["tool"]), "%s %s [%s]" % [pd["label"], _cost_text(pd), pd["key"]],
			Vector2i(int(pd["timber"]), int(pd["stone"])))
	_tool_button(build_row, TOOL_DEMOLISH, "Remove [Q]", Vector2i.ZERO)

	var trap_row := _row()
	bv.add_child(trap_row)
	trap_row.add_child(_row_title("Traps [T]"))
	for tr in info.get("traps", []):
		var td: Dictionary = tr
		var b := _tool_button(trap_row, int(td["tool"]), "%s %s" % [td["label"], _cost_text(td)],
			Vector2i(int(td["timber"]), int(td["stone"])))
		b.add_theme_font_size_override("font_size", 12)

	var rec_row := _row()
	bv.add_child(rec_row)
	rec_row.add_child(_row_title("Recruit"))
	for r in info.get("recruits", []):
		var rd: Dictionary = r
		var rid := str(rd["id"])
		var b := _button("%s x%d (%d silver)" % [rd["label"], rd["size"], rd["cost"]], func() -> void: recruit_chosen.emit(rid))
		rec_row.add_child(b)
		_recruit_buttons[rid] = b
		_recruit_cost[rid] = int(rd["cost"])

	var ord_row := _row()
	bv.add_child(ord_row)
	ord_row.add_child(_row_title("Orders"))
	for o in [["Hold [H]", "hold", "Stop and hold the line: spearmen do not chase. Press again to release."],
			["Fall back [F]", "fall_back", "March back to the keep."],
			["Man the wall [M]", "wall", "Line up on the nearest wall walk or tower (needs stairs up). Right click a wall does the same."]]:
		var oid: String = o[1]
		var b := _button(o[0], func() -> void: order_chosen.emit(oid))
		b.tooltip_text = o[2]
		ord_row.add_child(b)
		_order_buttons.append(b)
	_sel_label = _label(13)
	_sel_label.custom_minimum_size.x = 260
	ord_row.add_child(_sel_label)

	_start_button = _button("Start night  [Enter]", func() -> void: start_night_pressed.emit())
	_start_button.add_theme_font_size_override("font_size", 17)
	bv.add_child(_start_button)
	var help := _label(12)
	help.text = "Left: select / build / open gate   Drag: box select   Right: move (on a wall: man it)   1-9: regiment   E: turn trap   WASD: pan   Wheel: zoom   Space: pause   F1-F3: speed"
	help.modulate = Color(1, 1, 1, 0.7)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	minimap.setup(t, eng)

	# --- Melding midt oppe ---
	_msg = _label(20)
	_msg.anchor_left = 0.5
	_msg.anchor_right = 0.5
	_msg.offset_top = 56
	_msg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_msg)

	# --- Vindu midt på skjermen ---
	_panel = _make_panel()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.4
	_panel.anchor_bottom = 0.4
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(440, 0)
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


func _cost_text(d: Dictionary) -> String:
	var parts: Array[String] = []
	if int(d.get("timber", 0)) > 0:
		parts.append("%dt" % int(d["timber"]))
	if int(d.get("stone", 0)) > 0:
		parts.append("%ds" % int(d["stone"]))
	return "(free)" if parts.is_empty() else "(" + " ".join(parts) + ")"


func _tool_button(row: Container, tool: int, text: String, cost: Vector2i) -> Button:
	var b := _button(text, func() -> void: tool_chosen.emit(tool))
	b.toggle_mode = true
	row.add_child(b)
	_tool_buttons[tool] = b
	_tool_cost[tool] = cost
	return b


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


## st: phase, silver, timber, stone, keep, keep_max, horde, speed, paused, can_build, tool, selection
func set_status(st: Dictionary) -> void:
	_phase_label.text = st["phase"]
	var silver: int = st["silver"]
	var timber: int = st["timber"]
	var stone: int = st["stone"]
	_res_label.text = "Silver %d   Timber %d   Stone %d" % [silver, timber, stone]
	_keep_label.text = "Keep %d / %d" % [st["keep"], st["keep_max"]]
	_horde_label.text = st["horde"]
	var spd: int = st["speed"]
	for m in _speed_buttons.size():
		_speed_buttons[m].set_pressed_no_signal(m + 1 == spd)
	_pause_button.text = "Resume" if st["paused"] else "Pause"
	var prep: bool = st["can_build"]
	var tool: int = st["tool"]
	for tl in _tool_buttons:
		var b: Button = _tool_buttons[tl]
		var cost: Vector2i = _tool_cost[tl]
		b.disabled = not prep or timber < cost.x or stone < cost.y
		b.set_pressed_no_signal(tl == tool)
	for id in _recruit_buttons:
		var b: Button = _recruit_buttons[id]
		b.disabled = not prep or silver < int(_recruit_cost[id])
	var sel: String = st["selection"]
	for b in _order_buttons:
		b.disabled = sel == ""
	_sel_label.text = sel if sel != "" else "No regiment selected"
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
	l.custom_minimum_size.x = 72
	l.modulate = Color(0.95, 0.8, 0.55)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(cb)
	return b


# En rad knapper som brytes til neste linje når den blir for bred.
func _row() -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 4)
	r.add_theme_constant_override("v_separation", 3)
	return r
