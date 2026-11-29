class_name HeightRules
extends RefCounted
## Høydebonus (data/height/height.json): rekkevidde og skade etter hvor mange nivåer skytteren står over målet.
## Brukes av tårn og bueskyttere. levels > 0 = skyter ned, < 0 = skyter opp.


static func range_for(base: float, levels: int) -> float:
	return base * (1.0 + GameData.num("height", "height", "range_per_level", 0.15) * maxf(float(levels), 0.0))


static func damage_for(base: float, levels: int) -> float:
	if levels >= 0:
		return base * (1.0 + GameData.num("height", "height", "damage_per_level", 0.1) * levels)
	var up := GameData.num("height", "height", "damage_up_per_level", -0.1)
	var lowest := GameData.num("height", "height", "min_damage", 0.25)
	return maxf(base * (1.0 + up * -levels), base * lowest)


## Skade mot en soldat på murgang/tårn fra en fiende som står lavere og skyter (dekning bak brystvernet).
static func cover_factor() -> float:
	return 1.0 - GameData.num("height", "height", "wall_walk_cover", 0.25)
