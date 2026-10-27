class_name AllyThreatFacet extends DecisionFacet

const HP_THRESHOLD := 0.33


func evaluate(_merc: MercenaryData, ctx: Dictionary) -> float:
	var allies: Array = ctx.get("allies", [])
	if allies.is_empty():
		return 0.0
	for ally in allies:
		var ratio: float = ally.hp_ratio()
		if ratio <= HP_THRESHOLD:
			return 1.0
	return 0.0
