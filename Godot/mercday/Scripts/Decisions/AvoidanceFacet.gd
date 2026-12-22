class_name AvoidanceFacet extends DecisionFacet

#Share of one enemy swing the merc avoids through defence and dodge.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state")
	if state == null:
		return 0.0
	var found: Array[Dictionary] = UnseenThreat.threats(merc, state)
	if found.is_empty():
		return 0.0
	return clampf(HoldbackScore.avoidance(found[0]["enemy"] as Battler, merc, state), 0.0, 1.0)
