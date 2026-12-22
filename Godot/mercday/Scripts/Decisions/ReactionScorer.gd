class_name ReactionScorer

#A creature's Advantage Attack: each held melee row is scored against the mover and the best one swings.
#Only the reaction's EP is paid; the row's own cost is waived. Ranged, dive, charge and out of turn rows never swing.


#True for a held row a creature may swing at a mover out of turn.
static func eligible(a: Variant) -> bool:
	if a is MultiAction:
		return true
	if not (a is EffectAction):
		return false
	var e: EffectAction = a as EffectAction
	if e.is_reactive or e.dive or e.charge or e.damage_packets.is_empty():
		return false
	return ["natural", "weapon"].has(String(e.roll_spec.get("mode", ""))) \
		and TargetSpec.attack_kind(e.target_spec) == "melee"


#Worth of swinging a at the mover: every opponent its shape holds, riders through the trade choice;
#a multi row counts its two best components against the mover. 0 when the row does not reach the mover.
static func score(reactor: Battler, a: ActionData, mover: Battler, state: BattleState) -> float:
	if a is MultiAction:
		var parts: Array[EffectAction] = MultiExecutor.ordered(reactor, a, state, mover)
		if parts.size() < MultiAction.COMPONENT_COUNT or not _reaches(reactor, parts[0], mover, state):
			return 0.0
		var values: Array[float] = []
		for c: EffectAction in parts:
			values.append(CreatureValue.member_value(reactor, c, mover, state, true))
		values.sort()
		values.reverse()
		return values[0] + values[1]
	var e: EffectAction = a as EffectAction
	var plan: Dictionary = TargetSpec.resolve(reactor, e.target_spec, state, mover)
	if not (plan["targets"] as Array).has(mover):
		return 0.0
	var value: float = 0.0
	for b: Variant in plan["hits"]:
		if b is Battler and not (b as Battler).is_dead and state.are_opponents(reactor, b as Battler):
			value += CreatureValue.member_value(reactor, e, b as Battler, state, true)
	return value


#{"action", "value"} of the best eligible row against the mover, or {} for a non-creature or no reaching row.
static func best(reactor: Battler, mover: Battler, state: BattleState) -> Dictionary:
	if not (reactor is Monster) or mover == null or reactor.action_set == null:
		return {}
	CreatureValue.clear_cache()
	var out: Dictionary = {}
	for a: Variant in reactor.action_set.actions:
		if not eligible(a):
			continue
		var value: float = score(reactor, a as ActionData, mover, state)
		if value > CreatureValue.MIN_VALUE and (out.is_empty() or value > float(out["value"]) + CreatureValue.TRADE_EPS):
			out = {"action": a, "value": value}
	return out


#Swings the best row at the mover after paying ep_cost; empty when no row reaches or the EP cannot be paid.
static func react(reactor: Battler, mover: Battler, state: BattleState, enhancements: int, ep_cost: int) -> Array[String]:
	var pick: Dictionary = best(reactor, mover, state)
	if pick.is_empty():
		var none: Array[String] = []
		return none
	return EffectExecutor.react_row(reactor, pick["action"] as ActionData, mover, state, enhancements, ep_cost)


static func _reaches(reactor: Battler, e: EffectAction, mover: Battler, state: BattleState) -> bool:
	return (TargetSpec.resolve(reactor, e.target_spec, state, mover)["targets"] as Array).has(mover)
