class_name SelfDurabilityFacet extends DecisionFacet

#Rounds the merc survives the unseen enemy's attacks, over three rounds.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state")
	if state == null:
		return 0.0
	var found: Array[Dictionary] = UnseenThreat.threats(merc, state)
	if found.is_empty():
		return 0.0
	return HoldbackScore.durability(found[0]["enemy"] as Battler, merc, state)
