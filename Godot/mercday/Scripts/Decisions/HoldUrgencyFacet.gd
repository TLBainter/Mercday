class_name HoldUrgencyFacet extends DecisionFacet

#Rises with the rounds the enemy has stayed unseen, scaled by the arrival time predicted when the hold began.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state")
	if state == null:
		return 0.0
	var found: Array[Dictionary] = UnseenThreat.threats(merc, state)
	if found.is_empty():
		return 0.0
	return HoldbackScore.urgency_for(found[0], state)
