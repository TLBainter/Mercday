class_name ThreatLevelFacet extends DecisionFacet

#Two rounds of the enemy's damage against the average party member's current health.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state")
	if state == null:
		return 0.0
	var found: Array[Dictionary] = UnseenThreat.threats(merc, state)
	if found.is_empty():
		return 0.0
	var enemy := found[0]["enemy"] as Battler
	var party: Array[Battler] = [merc]
	for ally: Battler in ctx.get("allies", []):
		if ally != merc and BattleState._is_alive(ally):
			party.append(ally)
	var dmg := 0.0
	var hp := 0.0
	for m: Battler in party:
		dmg += HoldbackScore.dpr(enemy, m, state)
		hp += float(m.current_hp)
	return clampf(dmg * 2.0 / maxf(1.0, hp), 0.0, 1.0)
