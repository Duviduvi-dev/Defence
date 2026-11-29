class_name MapData
extends RefCounted
## Leser kartfiler (data/maps/*.json) og regner ut hvor stor hver natt er.
## Alt om netter, hordens størrelse og blanding ligger i kartfilen, ikke i koden.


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


# Antall netter: kartets eget tall ganger valgt lengde (Short/Normal/Long).
static func night_count(map: Dictionary, mult: float) -> int:
	return maxi(3, roundi(float(map.get("nights", 10)) * mult))


# Planen for natt n av total. Kortere/lengre kampanje strekker kurven,
# så siste natt alltid er like stor som kartets siste natt.
static func night_plan(map: Dictionary, n: int, total: int) -> Dictionary:
	var base_n := int(map.get("nights", 10))
	var t := 0.0
	if total > 1:
		t = float(n - 1) / float(total - 1)
	var orig := 1.0 + t * float(base_n - 1)
	var h: Dictionary = map.get("horde", {})
	var count := roundi(float(h.get("base", 150)) * pow(float(h.get("growth", 1.35)), orig - 1.0))
	var runner := 0.0
	if orig >= float(h.get("runners_from_night", 2)):
		runner = minf(0.45, float(h.get("runner_share", 0.08)) + float(h.get("runner_share_per_night", 0.025)) * (orig - 1.0))
	var spawns: Array[Vector2i] = []
	for s in map.get("spawns", []):
		var sd: Dictionary = s
		if float(sd.get("from_night", 1)) <= orig + 0.01:
			var at: Array = sd.get("at", [0, 0])
			spawns.append(Vector2i(int(at[0]), int(at[1])))
	return {
		"count": count,
		"runner_share": runner,
		"hp_mult": 1.0 + float(h.get("hp_growth", 0.04)) * (orig - 1.0),
		"seconds": float(h.get("spawn_seconds", 35)) + float(h.get("spawn_seconds_per_night", 3)) * (orig - 1.0),
		"spawns": spawns,
	}
