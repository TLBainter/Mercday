class_name HpRatioFacet extends DecisionFacet

func evaluate(merc: Battler, _ctx: Dictionary) -> float:
	return merc.hp_ratio()
