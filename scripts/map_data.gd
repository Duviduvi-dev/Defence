class_name MapData
extends RefCounted
## Kartfilene (data/maps/*.json): terreng, borg, innganger (med første natt), start og daggry-belønning.
## Antall netter og bølgene ligger i kartets bølgefil (data/waves/<kart>.json, feltet "map"), så de kan
## justeres i Laben. Kampanjelengden (Short/Normal/Long) strekker kurven: siste natt er alltid like stor.


static func load_map(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Map not found: " + path)
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		return data
	push_error("Map file is not valid JSON: " + path)
	return {}


## Kartets netter på Normal: fra bølgefila, ellers "nights" i kartfila, ellers 10.
static func base_nights(path: String) -> int:
	var fallback := float(load_map(path).get("nights", 10))
	var wid := WavePlan.wave_id_for_map(path)
	if wid == "":
		return maxi(int(fallback), 1)
	return maxi(int(GameData.num("waves", wid, "nights", fallback)), 1)


## Antall netter med valgt lengde (Short/Normal/Long).
static func night_count(path: String, mult: float) -> int:
	return maxi(1, roundi(float(base_nights(path)) * mult))


## Hvilken natt på kartets egen kurve natt n av total svarer til (1 .. base). Første natt = 1, siste = base.
static func curve_night(n: int, total: int, base: int) -> float:
	if total <= 1:
		return float(base)
	return 1.0 + float(n - 1) / float(total - 1) * float(base - 1)
