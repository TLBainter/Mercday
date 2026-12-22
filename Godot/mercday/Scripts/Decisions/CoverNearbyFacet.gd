class_name CoverNearbyFacet extends DecisionFacet

func evaluate(merc: Battler, ctx: Dictionary) -> float:
	return CoverSearch.cover_scan_score(merc, ctx)
