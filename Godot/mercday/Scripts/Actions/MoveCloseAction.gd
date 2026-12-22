class_name MoveCloseAction extends ActionData

func to_decision_dict(merc: Battler, ctx: Dictionary) -> Dictionary:
	var state: BattleState = ctx["state"]
	#Move Close walks toward the move target, not the nearest enemy the base class picks, and is priced against it.
	var pick := TargetSelector.pick_move_target(merc, ctx, state)
	var result := {"type": execution_type, "action_name": action_name, "target": pick["target"],
		"move_blocks": pick["blocked"]}
	if execution_type == "move":
		result["flank_ally"] = null
		_add_move_plan(result, merc, ctx, action_name)
	if ctx.get("seeking_mode", false):
		result["seeking"] = true
	return result
