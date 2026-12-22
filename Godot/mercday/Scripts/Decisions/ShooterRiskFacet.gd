class_name ShooterRiskFacet extends DecisionFacet

#Worst case over ranged allies of two rounds of enemy damage against their current health.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state")
	if state == null:
		return 0.0
	var found: Array[Dictionary] = UnseenThreat.threats(merc, state)
	if found.is_empty():
		return 0.0
	var enemy := found[0]["enemy"] as Battler
	var worst := 0.0
	for ally: Battler in ShooterRiskFacet.shooters(merc, ctx):
		worst = maxf(worst, clampf(HoldbackScore.dpr(enemy, ally, state) * 2.0 / maxf(1.0, float(ally.current_hp)), 0.0, 1.0))
	return worst


#Living allies other than the merc that carry a usable ranged weapon.
static func shooters(merc: Battler, ctx: Dictionary) -> Array[Battler]:
	var out: Array[Battler] = []
	for ally: Battler in ctx.get("allies", []):
		if ally == merc or not BattleState._is_alive(ally):
			continue
		if WeaponEvaluator.is_ranged_usable(ally, ally.equipped_weapon):
			out.append(ally)
	return out
