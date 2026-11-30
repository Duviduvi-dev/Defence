class_name WavePlan
extends RefCounted
## Bølge N på et kart, fra data/waves/<kart>.json og fiendetypenes "Share of waves" / "First night".
## Størrelse = start x vekst^(N-1). Hver fiendetype får sin andel (av typene som er med fra den natta).


## Finner bølgefila for et kart (feltet "map" i fila). Tom streng hvis kartet ikke har noen.
static func wave_id_for_map(map_path: String) -> String:
	for g in GameData.groups("waves"):
		var gd: Dictionary = g
		if str(gd.get("map", "")) == map_path:
			return str(gd["id"])
	return ""


## {"count", "hp_mult", "seconds", "kinds": PackedInt32Array, "weights": PackedFloat32Array}
## n kan være et desimaltall (kampanjelengden strekker kurven, se MapData.curve_night).
static func plan(eng: UnitEngine, wave_id: String, n: float) -> Dictionary:
	var w := GameData.flat("waves", wave_id)
	var base := float(w.get("base", 150.0))
	var growth := float(w.get("growth", 1.35))
	var kinds := PackedInt32Array()
	var weights := PackedFloat32Array()
	for k in eng.kind_count:
		if eng.k_team[k] != 1:
			continue
		var d := GameData.flat("enemies", eng.k_id[k])
		if float(d.get("from_night", 1.0)) > n + 0.01:
			continue
		var share := float(d.get("wave_share", 0.0))
		if share > 0.0:
			kinds.append(k)
			weights.append(share)
	return {
		"count": roundi(base * pow(growth, n - 1)),
		"hp_mult": 1.0 + float(w.get("hp_growth", 0.0)) * (n - 1),
		"seconds": float(w.get("spawn_seconds", 30.0)) + float(w.get("spawn_seconds_per_night", 0.0)) * (n - 1),
		"kinds": kinds,
		"weights": weights,
	}


## Trekker en fiendetype etter andelene.
static func pick_kind(p: Dictionary, rng: RandomNumberGenerator) -> int:
	var kinds: PackedInt32Array = p["kinds"]
	var weights: PackedFloat32Array = p["weights"]
	if kinds.is_empty():
		return -1
	var total := 0.0
	for w in weights:
		total += w
	var r := rng.randf() * total
	for m in kinds.size():
		r -= weights[m]
		if r <= 0.0:
			return kinds[m]
	return kinds[kinds.size() - 1]
