class_name ReactiveActionSystem


static func get_triggered_reactions(
		trigger: String,
		mover: Battler,
		old_pos: Vector2i,
		new_pos: Vector2i,
		state: BattleState) -> Array:
	var result := []
	if RescueSystem.shelters(state, mover):
		return result
	for reactor: Battler in state.get_enemies(mover):
		if has_trigger(reactor, trigger):
			result.append_array(reactions_of(reactor, trigger, reaction_ctx(reactor, mover, old_pos, new_pos, state)))
	return result


#Whether a living reactor carries a reactive row for trigger.
static func has_trigger(reactor: Battler, trigger: String) -> bool:
	if not BattleState._is_alive(reactor) or reactor.action_set == null:
		return false
	for action: ActionData in reactor.action_set.actions:
		if action.is_reactive and action.trigger == trigger:
			return true
	return false


#Decision context of one reactor; mover is the creature the trigger names, or null when it names none.
static func reaction_ctx(reactor: Battler, mover: Battler, old_pos: Vector2i, new_pos: Vector2i,
		state: BattleState) -> Dictionary:
	return {
		"mover": mover,
		"old_pos": old_pos,
		"new_pos": new_pos,
		"state": state,
		"allies": state.get_allies(reactor),
		"enemies": state.get_enemies(reactor),
		"valid_targets": [],
		"current_target": mover,
		"movement_blocked": false,
		"attack_base_ap": AutoBattle.ATTACK_BASE_AP,
		"move_base_ap": AutoBattle.MOVE_BASE_AP,
	}


#{"reactor", "reaction"} for each row of the reactor that reacts to trigger, has its EP and passes its decision.
static func reactions_of(reactor: Battler, trigger: String, ctx: Dictionary) -> Array:
	var result := []
	if not BattleState._is_alive(reactor) or reactor.action_set == null:
		return result
	for action: ActionData in reactor.action_set.actions:
		if not action.is_reactive or action.trigger != trigger:
			continue
		if ExcessPool.available_ep(reactor) < action.ep_cost:
			continue
		if not action.can_execute(reactor, ctx):
			continue
		if action.decision.passes(reactor, ctx):
			result.append({"reactor": reactor, "reaction": action})
	return result
