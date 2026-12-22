class_name LastSeenAvailableFacet extends DecisionFacet

func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var last: Battler = merc.active_states.get("last_target") as Battler
	if last == null:
		return 0.0
	for enemy: Battler in ctx.get("enemies", []):
		if enemy == last and BattleState._is_alive(enemy):
			return 1.0
	return 0.0
