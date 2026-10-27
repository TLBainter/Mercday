class_name MoveCloseAction extends ActionData

func to_decision_dict(merc: MercenaryData, ctx: Dictionary) -> Dictionary:
	var state: BattleState = ctx["state"]
	var result := super.to_decision_dict(merc, ctx)
	#Move Close walks toward the move target, not the nearest enemy the base class picks.
	var pick := TargetSelector.pick_move_target(merc, ctx, state)
	result["target"] = pick["target"]
	result["move_blocks"] = pick["blocked"]
	if ctx.get("seeking_mode", false):
		result["seeking"] = true
	return result
