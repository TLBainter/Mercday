class_name UnseenThreatFacet extends DecisionFacet

#1.0 when an aware, closing enemy is known to the party and nobody sees it.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state")
	if state == null:
		return 0.0
	return 0.0 if UnseenThreat.threats(merc, state).is_empty() else 1.0
