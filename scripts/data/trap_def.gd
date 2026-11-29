class_name TrapDef
extends RefCounted
## Én felletype fra data/traps/<id>.json (via GameData, så Laben kan justere den mens spillet går).
## Faste felter: id, label, placement (floor / wall), behaviour (hva fella gjør: spikes, pit, mace, tar, fire,
## net, slits, board, bear), trigger (pressure / sensor / passive), smashable (tunge fiender knuser den),
## size, branches, desc. Justerbare verdier (kostnad, skade, nedkjøling, slitasje, statuser ...) hentes med value().
## "_rules.json" er felles regler for alle feller (ikke en felletype).

var id := ""


static func all() -> Array[TrapDef]:
	var out: Array[TrapDef] = []
	for g in GameData.unit_groups("traps"):
		var d := TrapDef.new()
		d.id = str((g as Dictionary)["id"])
		out.append(d)
	return out


func data() -> Dictionary:
	return GameData.flat("traps", id)


func label() -> String:
	return str(data().get("label", id))


func placement() -> String:
	return str(data().get("placement", "floor"))


func behaviour() -> String:
	return str(data().get("behaviour", ""))


func trigger() -> String:
	return str(data().get("trigger", "pressure"))


func smashable() -> bool:
	return bool(data().get("smashable", true))


func size() -> int:
	return int(data().get("size", 1))


## 0 = ingen gren, 1 = gren A, 2 = gren B (verdien "branch" i fila, kan byttes i Laben).
func branch() -> int:
	var b := str(data().get("branch", "none"))
	return 1 if b == "A" else (2 if b == "B" else 0)


func value(key: String, fallback := 0.0) -> float:
	return GameData.num("traps", id, key, fallback)
