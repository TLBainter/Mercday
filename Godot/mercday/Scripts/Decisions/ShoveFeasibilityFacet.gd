class_name ShoveFeasibilityFacet extends DecisionFacet

func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var target: Battler = ctx.get("current_target")
	if target == null:
		return 0.0
	var size_delta := int(merc.stats.get("size", 1)) - int(target.stats.get("size", 1))
	return 0.0 if size_delta <= -3 else 1.0
