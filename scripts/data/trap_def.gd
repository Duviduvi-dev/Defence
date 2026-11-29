class_name TrapDef
extends RefCounted
## Én felletype fra data/traps/<id>.json (via GameData, så Laben kan justere den mens spillet går).
## Fellene er ikke i spillet ennå; denne klassen er det fellesystemet skal lese fra.
## Faste felter: id, label, placement (floor / wall / overhead / edge), size, branches, desc.
## Justerbare verdier (kostnad, skade, nedkjøling, slitasje, statuser ...) hentes med value().

var id := ""


static func all() -> Array[TrapDef]:
	var out: Array[TrapDef] = []
	for g in GameData.groups("traps"):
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


func size() -> int:
	return int(data().get("size", 1))


func value(key: String, fallback := 0.0) -> float:
	return GameData.num("traps", id, key, fallback)
