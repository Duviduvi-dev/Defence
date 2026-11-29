class_name LabPanel
extends PanelContainer
## Sidepanelet i Laben. Bygges helt fra GameData: én fane per kategori, én boks per datafil, én rad per verdi
## (glidebryter + tallfelt, fargevelger eller nedtrekksliste). Ingen kode per verdi: nye filer/verdier dukker opp selv.
## Søk etter navn, "bare endrede", forhåndsoppsett (lagre/laste/slette), tilbake til standard, skriv til
## datafilene (med bekreftelse, bare utviklerversjon) og A/B-sammenligning.

const NAME_W := 150
const CHANGED_COL := Color(1.0, 0.68, 0.3)
const NORMAL_COL := Color(0.88, 0.88, 0.9)

var tabs: TabContainer
var _search: LineEdit
var _only_changed: CheckBox
var _changed_label: Label
var _rows: Array[Dictionary] = []
var _groups: Array[Dictionary] = []          # {box, cat, rows: Array[int]}
var _tab_scroll := {}                        # kategori -> ScrollContainer
var _tab_buttons: Array[Button] = []
var _syncing := false
var _preset_name: LineEdit
var _preset_list: OptionButton
var _msg: Label
var _confirm: ConfirmationDialog
var _ab_a := {}
var _ab_b := {}
var _ab_active := ""                         # "" = ingen A lagret, ellers "A" eller "B"
var _ab_button: Button
var _ab_label: Label


func _ready() -> void:
	custom_minimum_size = Vector2(380, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.07, 0.1, 0.94)
	sb.border_color = Color(0.4, 0.32, 0.6)
	sb.border_width_left = 1
	sb.set_content_margin_all(8)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	add_child(v)

	var title := Label.new()
	title.text = "LAB  -  GAME VALUES"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.85, 0.75, 1.0))
	v.add_child(title)

	var srow := HBoxContainer.new()
	v.add_child(srow)
	_search = LineEdit.new()
	_search.placeholder_text = "Search values (e.g. hp, range)"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.clear_button_enabled = true
	_search.add_theme_font_size_override("font_size", 12)
	_search.text_changed.connect(func(_s: String) -> void: _filter())
	srow.add_child(_search)
	_only_changed = CheckBox.new()
	_only_changed.text = "Changed only"
	_only_changed.focus_mode = Control.FOCUS_NONE
	_only_changed.add_theme_font_size_override("font_size", 12)
	_only_changed.toggled.connect(func(_b: bool) -> void: _filter())
	srow.add_child(_only_changed)

	# Fanene som knapper i to rader (sju faner får ikke plass på én linje)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 3)
	flow.add_theme_constant_override("v_separation", 3)
	v.add_child(flow)
	var group := ButtonGroup.new()
	for i in GameData.CATEGORIES.size():
		var cat: String = GameData.CATEGORIES[i]
		var tb := _button(GameData.TAB_LABELS.get(cat, cat), func() -> void: tabs.current_tab = i)
		tb.toggle_mode = true
		tb.button_group = group
		tb.button_pressed = i == 0
		flow.add_child(tb)
		_tab_buttons.append(tb)
	tabs = TabContainer.new()
	tabs.tabs_visible = false
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_changed.connect(func(i: int) -> void: _tab_buttons[i].button_pressed = true)
	v.add_child(tabs)
	for cat in GameData.CATEGORIES:
		_build_tab(str(cat))

	_changed_label = _small("")
	v.add_child(_changed_label)
	_build_bottom(v)
	GameData.changed.connect(_on_data_changed)
	_refresh_all()


func _small(text: String, fs := 12) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(cb)
	return b


# --- Fanene ---------------------------------------------------------------------

func _build_tab(cat: String) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = GameData.TAB_LABELS.get(cat, cat)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	_tab_scroll[cat] = scroll
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 3)
	scroll.add_child(content)
	var list := GameData.groups(cat)
	if list.is_empty():
		content.add_child(_small("No data files in data/%s/ yet." % cat))
	for g in list:
		var gd: Dictionary = g
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		content.add_child(box)
		var head := Label.new()
		head.text = str(gd.get("label", gd["id"])).to_upper()
		head.add_theme_font_size_override("font_size", 13)
		head.add_theme_color_override("font_color", Color(0.75, 0.65, 1.0))
		box.add_child(head)
		if gd.has("desc"):
			var dl := _small(str(gd["desc"]), 11)
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dl.add_theme_color_override("font_color", Color(0.6, 0.6, 0.66))
			box.add_child(dl)
		var ginfo := {"box": box, "cat": cat, "rows": [] as Array[int], "label": str(gd.get("label", ""))}
		var vals: Dictionary = gd["values"]
		for key in vals:
			var path := "%s/%s/%s" % [cat, gd["id"], key]
			ginfo["rows"].append(_rows.size())
			_rows.append(_build_row(box, path, vals[key], str(gd.get("label", ""))))
		box.add_child(HSeparator.new())
		_groups.append(ginfo)


func _build_row(parent: Control, path: String, m: Dictionary, group_label: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var name_l := Label.new()
	var unit := str(m.get("unit", ""))
	name_l.text = str(m.get("label", path.get_file())) + (" (%s)" % unit if unit != "" else "")
	name_l.custom_minimum_size.x = NAME_W
	name_l.clip_text = true
	name_l.mouse_filter = Control.MOUSE_FILTER_STOP
	name_l.add_theme_font_size_override("font_size", 12)
	row.add_child(name_l)
	var r := {"path": path, "row": row, "name": name_l, "group": group_label,
			"search": (str(m.get("label", "")) + " " + path + " " + group_label).to_lower()}
	if m.get("type", "") == "color":
		var cb := ColorPickerButton.new()
		cb.custom_minimum_size = Vector2(80, 22)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.edit_alpha = false
		cb.focus_mode = Control.FOCUS_NONE
		cb.color_changed.connect(func(c: Color) -> void: _set_val(path, "#" + c.to_html(false)))
		row.add_child(cb)
		r["color"] = cb
	elif m.has("options"):
		var ob := OptionButton.new()
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.focus_mode = Control.FOCUS_NONE
		ob.add_theme_font_size_override("font_size", 12)
		for o in (m["options"] as Array):
			ob.add_item(str(o))
		ob.item_selected.connect(func(idx: int) -> void: _set_val(path, ob.get_item_text(idx)))
		row.add_child(ob)
		r["option"] = ob
	else:
		var sl := HSlider.new()
		# Godot runder til min + n * steg: legg min på et helt antall steg, ellers blir 160 til 161
		var stp := float(m.get("step", 0.01))
		sl.step = stp
		sl.min_value = floorf(float(m.get("min", 0.0)) / stp) * stp
		sl.max_value = float(m.get("max", 100.0))
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.custom_minimum_size.x = 80
		sl.focus_mode = Control.FOCUS_NONE
		row.add_child(sl)
		var sp := SpinBox.new()
		sp.min_value = sl.min_value
		sp.max_value = sl.max_value
		sp.step = 1.0 if stp >= 1.0 else minf(stp, 0.01)   # tallfeltet tar alle tall; pilene går ett steg
		sp.custom_arrow_step = stp
		sp.allow_greater = true
		sp.allow_lesser = true
		sp.custom_minimum_size.x = 74
		sp.select_all_on_focus = true
		sp.get_line_edit().add_theme_font_size_override("font_size", 12)
		row.add_child(sp)
		sl.value_changed.connect(func(x: float) -> void:
			if _syncing:
				return
			_syncing = true
			sp.value = x
			_syncing = false
			_set_val(path, x))
		sp.value_changed.connect(func(x: float) -> void:
			if _syncing:
				return
			_syncing = true
			sl.value = x
			_syncing = false
			_set_val(path, x))
		r["slider"] = sl
		r["spin"] = sp
	var reset := Button.new()
	reset.text = "R"
	reset.tooltip_text = "Back to default"
	reset.focus_mode = Control.FOCUS_NONE
	reset.add_theme_font_size_override("font_size", 11)
	reset.custom_minimum_size = Vector2(20, 0)
	reset.pressed.connect(func() -> void: GameData.set_value(path, GameData.default_of(path)))
	row.add_child(reset)
	r["reset"] = reset
	return r


func _set_val(path: String, v: Variant) -> void:
	if _syncing:
		return
	GameData.set_value(path, v)


# Tar verdiene fra GameData inn i radene (uten å sende endringer tilbake).
func _sync_row(r: Dictionary) -> void:
	var path: String = r["path"]
	var m := GameData.meta(path)
	var v: Variant = m.get("value")
	_syncing = true
	if r.has("slider"):
		(r["slider"] as HSlider).value = float(v)
		(r["spin"] as SpinBox).value = float(v)
	elif r.has("color"):
		(r["color"] as ColorPickerButton).color = Color.html(str(v))
	elif r.has("option"):
		var ob: OptionButton = r["option"]
		for idx in ob.item_count:
			if ob.get_item_text(idx) == str(v):
				ob.select(idx)
	_syncing = false
	var ch := GameData.is_changed(path)
	var nl: Label = r["name"]
	nl.add_theme_color_override("font_color", CHANGED_COL if ch else NORMAL_COL)
	nl.tooltip_text = "%s\n\nDefault: %s\nNow: %s\n(%s)" % [str(m.get("desc", "")), _fmt(GameData.default_of(path)), _fmt(v), path]
	(r["reset"] as Button).modulate.a = 1.0 if ch else 0.15
	(r["reset"] as Button).disabled = not ch


func _fmt(v: Variant) -> String:
	if v is float:
		return str(snappedf(v, 0.0001))
	return str(v)


func _refresh_all() -> void:
	for r in _rows:
		_sync_row(r)
	_update_changed_count()
	_filter()


func _on_data_changed(path: String) -> void:
	if path == "":
		_refresh_all()
		return
	for r in _rows:
		if r["path"] == path:
			_sync_row(r)
	_update_changed_count()
	if _only_changed.button_pressed:
		_filter()


func _update_changed_count() -> void:
	var n := GameData.changed_paths().size()
	_changed_label.text = "%d value%s differ from the game's defaults (orange)." % [n, "" if n == 1 else "s"] if n > 0 else "All values are the game's defaults."
	_changed_label.add_theme_color_override("font_color", CHANGED_COL if n > 0 else Color(0.6, 0.6, 0.66))


# Søk og "bare endrede": skjul rader og tomme bokser, vis antall treff i fanenavnet, hopp til første fane med treff.
func _filter() -> void:
	var q := _search.text.strip_edges().to_lower()
	var only := _only_changed.button_pressed
	var per_cat := {}
	for gi in _groups:
		var any := false
		for ri in (gi["rows"] as Array):
			var r: Dictionary = _rows[ri]
			var show := (q == "" or str(r["search"]).contains(q)) and (not only or GameData.is_changed(str(r["path"])))
			(r["row"] as Control).visible = show
			if show:
				any = true
				per_cat[gi["cat"]] = int(per_cat.get(gi["cat"], 0)) + 1
		(gi["box"] as Control).visible = any or (q == "" and not only)
	var first := -1
	for i in GameData.CATEGORIES.size():
		var cat: String = GameData.CATEGORIES[i]
		var lbl: String = GameData.TAB_LABELS.get(cat, cat)
		if q != "" or only:
			var n := int(per_cat.get(cat, 0))
			_tab_buttons[i].text = "%s (%d)" % [lbl, n]
			if n > 0 and first < 0:
				first = i
		else:
			_tab_buttons[i].text = lbl
	var cur_cat: String = GameData.CATEGORIES[tabs.current_tab]
	if first >= 0 and int(per_cat.get(cur_cat, 0)) == 0:
		tabs.current_tab = first


# --- Nederst: oppsett, standard, skriv til fil, A/B ------------------------------------------

func _build_bottom(v: VBoxContainer) -> void:
	v.add_child(HSeparator.new())
	var r1 := HBoxContainer.new()
	v.add_child(r1)
	_preset_name = LineEdit.new()
	_preset_name.placeholder_text = "Preset name"
	_preset_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_name.add_theme_font_size_override("font_size", 12)
	r1.add_child(_preset_name)
	r1.add_child(_button("Save preset", _save_preset))
	var r2 := HBoxContainer.new()
	v.add_child(r2)
	_preset_list = OptionButton.new()
	_preset_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_list.focus_mode = Control.FOCUS_NONE
	_preset_list.add_theme_font_size_override("font_size", 12)
	r2.add_child(_preset_list)
	r2.add_child(_button("Load", _load_preset))
	r2.add_child(_button("Delete", _delete_preset))
	_fill_presets()
	var r3 := HBoxContainer.new()
	v.add_child(r3)
	r3.add_child(_button("Reset to defaults", func() -> void:
		GameData.reset_all()
		_say("All values back to the game's defaults.")))
	var wb := _button("Write to game data", _ask_write)
	wb.disabled = not OS.is_debug_build()
	wb.tooltip_text = "Save the current values into the data files (dev builds only)."
	r3.add_child(wb)
	var r4 := HBoxContainer.new()
	v.add_child(r4)
	r4.add_child(_button("Store as A", _store_a))
	_ab_button = _button("Showing B", _toggle_ab)
	_ab_button.disabled = true
	r4.add_child(_ab_button)
	_ab_label = _small("A/B: store the current values as A, change things, then switch.", 11)
	_ab_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ab_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_ab_label)
	_msg = _small("", 11)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.add_theme_color_override("font_color", Color(0.6, 1.0, 0.65))
	v.add_child(_msg)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Write to game data"
	_confirm.ok_button_text = "Write"
	_confirm.confirmed.connect(_do_write)
	add_child(_confirm)


func _say(text: String) -> void:
	_msg.text = text


func _fill_presets() -> void:
	_preset_list.clear()
	var names := GameData.list_presets()
	if names.is_empty():
		_preset_list.add_item("(no presets)")
		_preset_list.disabled = true
		return
	_preset_list.disabled = false
	for n in names:
		_preset_list.add_item(n)


func _save_preset() -> void:
	var n := _preset_name.text.strip_edges()
	if n == "":
		_say("Type a name for the preset first.")
		return
	if GameData.save_preset(n):
		_say("Saved preset '%s' (%d changed values)." % [n, GameData.changed_paths().size()])
		_fill_presets()
	else:
		_say("Could not save the preset.")


func _selected_preset() -> String:
	if _preset_list.disabled or _preset_list.selected < 0:
		return ""
	return _preset_list.get_item_text(_preset_list.selected)


func _load_preset() -> void:
	var n := _selected_preset()
	if n != "" and GameData.load_preset(n):
		_say("Loaded preset '%s'." % n)


func _delete_preset() -> void:
	var n := _selected_preset()
	if n == "":
		return
	GameData.delete_preset(n)
	_fill_presets()
	_say("Deleted preset '%s'." % n)


func _ask_write() -> void:
	var n := GameData.changed_paths().size()
	if n == 0:
		_say("Nothing to write: all values are the defaults.")
		return
	_confirm.dialog_text = "Write %d changed value%s into the game's data files (data/)?\nThey become the new defaults for everyone." % [n, "" if n == 1 else "s"]
	_confirm.popup_centered()


func _do_write() -> void:
	var n := GameData.changed_paths().size()
	var files := GameData.write_to_files()
	if files < 0:
		_say("Writing is only allowed in dev builds.")
	else:
		_say("Wrote %d values into %d data files. They are the new defaults." % [n, files])


func _store_a() -> void:
	_ab_a = GameData.snapshot()
	_ab_b = _ab_a.duplicate(true)
	_ab_active = "B"
	_ab_button.disabled = false
	_ab_button.text = "Showing B"
	_ab_label.text = "A stored. Change values now (that is B), then switch between A and B."


func _toggle_ab() -> void:
	if _ab_active == "":
		return
	if _ab_active == "B":
		_ab_b = GameData.snapshot()
		GameData.apply(_ab_a)
		_ab_active = "A"
	else:
		_ab_a = GameData.snapshot()
		GameData.apply(_ab_b)
		_ab_active = "B"
	_ab_button.text = "Showing " + _ab_active
	var diff := 0
	for p in _ab_a:
		if not GameData._same(_ab_a[p], _ab_b.get(p)):
			diff += 1
	_ab_label.text = "Now showing %s. A and B differ in %d value%s." % [_ab_active, diff, "" if diff == 1 else "s"]


## Til skjermbilde-verktøyet: vis en fane og eventuelt et søk.
func show_tab(i: int, query := "") -> void:
	_search.text = query
	_filter()
	tabs.current_tab = i
	for s in _tab_scroll.values():
		(s as ScrollContainer).scroll_vertical = 0
