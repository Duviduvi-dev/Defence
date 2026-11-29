extends Node
## Autoload "GameData": alle spillverdier fra datafilene i data/<kategori>/*.json. Ingenting hardkodet.
## Hver fil er én gruppe (en fiendetype, en byggebit, en felle ...). Verdier man kan justere ligger under "values",
## hver med metadata: {"value", "min", "max", "step", "label", "desc", valgfritt "unit", "type": "color", "options"}.
## Laben bygger skjermbildet sitt fra dette alene, så en ny fil eller en ny verdi dukker opp der uten ny kode.
##
## Spillet leser verdiene ved start. Laben endrer dem mens slaget går (set_value); motoren ser at "version" har
## økt og henter verdiene på nytt. Standardverdiene (slik filene var ved start) huskes, så vi kan vise hva som er
## endret, nullstille, lagre forhåndsoppsett (user://lab_presets/) og skrive tilbake til datafilene.
## Sti til en verdi: "kategori/id/nøkkel", f.eks. "enemies/walker/hp".

signal changed(path: String)

const CATEGORIES := ["enemies", "soldiers", "towers", "pieces", "height", "traps", "waves"]
const TAB_LABELS := {"enemies": "Enemies", "soldiers": "Soldiers", "towers": "Towers", "pieces": "Walls & Pieces",
		"height": "Height", "traps": "Traps", "waves": "Waves"}
const PRESET_DIR := "user://lab_presets"

var version := 0                     # øker ved hver endring (motoren sammenligner med sin egen kopi)
var _groups := {}                    # kategori -> Array av gruppe-ordbøker (hele filinnholdet), sortert
var _by_id := {}                     # "kategori/id" -> gruppe
var _files := {}                     # "kategori/id" -> res://-sti
var _defaults := {}                  # sti -> verdi slik filen var
var _flat := {}                      # "kategori/id" -> {nøkkel: verdi} (hurtigbuffer)
var _flat_version := -1


func _init() -> void:
	load_all()


func load_all() -> void:
	_groups.clear()
	_by_id.clear()
	_files.clear()
	_defaults.clear()
	for cat in CATEGORIES:
		var list: Array = []
		var dir := "res://data/%s" % cat
		for fn in DirAccess.get_files_at(dir):
			if not fn.ends_with(".json"):
				continue
			var path := dir.path_join(fn)
			var f := FileAccess.open(path, FileAccess.READ)
			if f == null:
				continue
			var d: Variant = JSON.parse_string(f.get_as_text())
			if not (d is Dictionary):
				push_error("GameData: bad JSON in " + path)
				continue
			var g: Dictionary = d
			if not g.has("id"):
				g["id"] = fn.get_basename()
			if not g.has("values"):
				g["values"] = {}
			list.append(g)
			_files["%s/%s" % [cat, g["id"]]] = path
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var oa := float(a.get("order", 50))
			var ob := float(b.get("order", 50))
			return oa < ob if oa != ob else str(a["id"]) < str(b["id"]))
		_groups[cat] = list
		for g in list:
			var gd: Dictionary = g
			_by_id["%s/%s" % [cat, gd["id"]]] = gd
			var vals: Dictionary = gd["values"]
			for key in vals:
				_defaults["%s/%s/%s" % [cat, gd["id"], key]] = _copy((vals[key] as Dictionary).get("value"))
	version += 1


# --- Lese -----------------------------------------------------------------------

## Alle grupper i en kategori (sortert etter "order").
func groups(cat: String) -> Array:
	return _groups.get(cat, [])


## Bare enhetstyper (ikke "rules"-filer som _crowd).
func unit_groups(cat: String) -> Array:
	var out: Array = []
	for g in groups(cat):
		if not (g as Dictionary).get("rules", false):
			out.append(g)
	return out


func group(cat: String, id: String) -> Dictionary:
	return _by_id.get("%s/%s" % [cat, id], {})


## {nøkkel: verdi} for en gruppe, med farger som Color. Hurtigbuffret til neste endring.
func flat(cat: String, id: String) -> Dictionary:
	if _flat_version != version:
		_flat.clear()
		_flat_version = version
	var k := "%s/%s" % [cat, id]
	if _flat.has(k):
		return _flat[k]
	var out := {}
	var g: Dictionary = _by_id.get(k, {})
	for key in g:
		if key != "values":
			out[key] = g[key]
	var vals: Dictionary = g.get("values", {})
	for key in vals:
		var m: Dictionary = vals[key]
		var v: Variant = m.get("value")
		if m.get("type", "") == "color":
			v = Color.html(str(v))
		out[key] = v
	_flat[k] = out
	return out


func num(cat: String, id: String, key: String, fallback := 0.0) -> float:
	var v: Variant = flat(cat, id).get(key, fallback)
	if v is float or v is int:
		return float(v)
	return fallback


func meta(path: String) -> Dictionary:
	var p := path.split("/")
	if p.size() != 3:
		return {}
	var g: Dictionary = _by_id.get("%s/%s" % [p[0], p[1]], {})
	var vals: Dictionary = g.get("values", {})
	return vals.get(p[2], {})


func get_value(path: String) -> Variant:
	return meta(path).get("value")


func all_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for cat in CATEGORIES:
		for g in groups(cat):
			var gd: Dictionary = g
			for key in (gd["values"] as Dictionary):
				out.append("%s/%s/%s" % [cat, gd["id"], key])
	return out


# --- Endre ------------------------------------------------------------------------

func set_value(path: String, v: Variant) -> void:
	var m := meta(path)
	if m.is_empty():
		return
	if (v is float or v is int) and (m.get("value") is float or m.get("value") is int):
		v = float(v)
	if _same(m.get("value"), v):
		return
	m["value"] = v
	version += 1
	changed.emit(path)


func default_of(path: String) -> Variant:
	return _defaults.get(path)


func is_changed(path: String) -> bool:
	return not _same(get_value(path), _defaults.get(path))


func changed_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for p in all_paths():
		if is_changed(p):
			out.append(p)
	return out


func reset_all() -> void:
	apply(_defaults)


## Alle verdier nå: {sti: verdi}.
func snapshot() -> Dictionary:
	var out := {}
	for p in all_paths():
		out[p] = _copy(get_value(p))
	return out


## Setter mange verdier på en gang (ukjente stier hoppes over). Ett versjonshopp.
func apply(values: Dictionary) -> void:
	var any := false
	for p in values:
		var m := meta(str(p))
		if m.is_empty() or _same(m.get("value"), values[p]):
			continue
		var v: Variant = values[p]
		if v is int:
			v = float(v)
		m["value"] = _copy(v)
		any = true
	if any:
		version += 1
		changed.emit("")


# --- Forhåndsoppsett (user://lab_presets/<navn>.json) -------------------------------------

func list_presets() -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(PRESET_DIR):
		return out
	for fn in DirAccess.get_files_at(PRESET_DIR):
		if fn.ends_with(".json"):
			out.append(fn.get_basename())
	out.sort()
	return out


## Lagrer bare verdiene som er endret fra standard (så et oppsett er "det du har justert").
func save_preset(preset_name: String) -> bool:
	var clean := preset_name.strip_edges().validate_filename()
	if clean == "":
		return false
	DirAccess.make_dir_recursive_absolute(PRESET_DIR)
	var diff := {}
	for p in changed_paths():
		diff[p] = get_value(p)
	var f := FileAccess.open(PRESET_DIR.path_join(clean + ".json"), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"name": clean, "values": diff}, "\t"))
	return true


func load_preset(preset_name: String) -> bool:
	var f := FileAccess.open(PRESET_DIR.path_join(preset_name + ".json"), FileAccess.READ)
	if f == null:
		return false
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return false
	var all := _defaults.duplicate(true)
	var vals: Dictionary = (d as Dictionary).get("values", {})
	for p in vals:
		all[p] = vals[p]
	apply(all)
	return true


func delete_preset(preset_name: String) -> void:
	DirAccess.remove_absolute(PRESET_DIR.path_join(preset_name + ".json"))


# --- Skrive tilbake til datafilene (bare utviklerversjon) -----------------------------------

## Skriver nåværende verdier inn i data/-filene (samme oppsett: én linje per verdi). Etterpå er de nye
## verdiene standard. Returnerer antall filer skrevet, eller -1 hvis det ikke er lov (ferdig spill).
func write_to_files() -> int:
	if not OS.is_debug_build():
		return -1
	var n := 0
	for key in _files:
		var res_path: String = _files[key]
		var g: Dictionary = _by_id[key]
		var f := FileAccess.open(ProjectSettings.globalize_path(res_path), FileAccess.WRITE)
		if f == null:
			push_error("GameData: could not write " + res_path)
			continue
		f.store_string(_format_group(g))
		n += 1
	for p in all_paths():
		_defaults[p] = _copy(get_value(p))
	version += 1
	changed.emit("")
	return n


func _format_group(g: Dictionary) -> String:
	var lines := PackedStringArray()
	lines.append("{")
	var keys := g.keys()
	for i in keys.size():
		var k: String = keys[i]
		var comma := "," if i < keys.size() - 1 else ""
		if k == "values":
			var vals: Dictionary = g[k]
			lines.append("\t\"values\": {")
			var vk := vals.keys()
			for j in vk.size():
				var c2 := "," if j < vk.size() - 1 else ""
				lines.append("\t\t%s: %s%s" % [JSON.stringify(str(vk[j])), _json(vals[vk[j]]), c2])
			lines.append("\t}" + comma)
		else:
			lines.append("\t%s: %s%s" % [JSON.stringify(k), _json(g[k]), comma])
	lines.append("}")
	return "\n".join(lines) + "\n"


# Kompakt JSON på én linje, hele tall uten ".0".
func _json(v: Variant) -> String:
	if v is Dictionary:
		var parts := PackedStringArray()
		for k in (v as Dictionary):
			parts.append("%s: %s" % [JSON.stringify(str(k)), _json(v[k])])
		return "{" + ", ".join(parts) + "}"
	if v is Array:
		var parts := PackedStringArray()
		for e in (v as Array):
			parts.append(_json(e))
		return "[" + ", ".join(parts) + "]"
	if v is float or v is int:
		var x := float(v)
		if x == floorf(x) and absf(x) < 1e12:
			return str(int(x))
		return str(snappedf(x, 0.0001))
	return JSON.stringify(v)


static func _same(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) < 0.00001
	return str(a) == str(b)


static func _copy(v: Variant) -> Variant:
	if v is Array or v is Dictionary:
		return v.duplicate(true)
	return v
