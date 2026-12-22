class_name SightGainFacet extends DecisionFacet

#Extra shots the best watch cell sees along the predicted path beyond what walking toward the known cell sees.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state")
	if state == null:
		return 0.0
	var best: float = float(HoldbackScore.best_watch(merc, state).get("shots", 0.0))
	if best < 0.5:
		return 0.0
	var walk: float = float(HoldbackScore.approach_end(merc, state).get("shots", 0.0))
	return clampf((best - walk) / 2.0, 0.0, 1.0)
