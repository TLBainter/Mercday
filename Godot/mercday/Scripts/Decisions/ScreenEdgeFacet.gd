class_name ScreenEdgeFacet extends DecisionFacet

#Above 0.5 when the merc outlasts the weakest shooter against the unseen enemy.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state")
	if state == null:
		return 0.0
	var found: Array[Dictionary] = UnseenThreat.threats(merc, state)
	if found.is_empty():
		return 0.0
	var enemy := found[0]["enemy"] as Battler
	var weakest := INF
	for ally: Battler in ShooterRiskFacet.shooters(merc, ctx):
		weakest = minf(weakest, HoldbackScore.rounds_to_fall(enemy, ally, state))
	if weakest == INF:
		return 0.0
	return clampf(0.5 + (HoldbackScore.rounds_to_fall(enemy, merc, state) - weakest) / 6.0, 0.0, 1.0)
