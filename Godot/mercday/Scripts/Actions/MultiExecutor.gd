class_name MultiExecutor

#Runs a multi row: one payment and one recorded use, then two component rows in sheet order.
#A component that reaches the current target goes first; each component picks its own target again.


#Held rows a multi row may swing: natural rolls with damage, no own EP or MP, out of turn rows left out, names distinct.
static func components(merc: Battler, multi: ActionData) -> Array[EffectAction]:
	var out: Array[EffectAction] = []
	if merc == null or merc.action_set == null:
		return out
	var names: Array[String] = []
	for a: Variant in merc.action_set.actions:
		if not (a is EffectAction) or a == multi:
			continue
		var e: EffectAction = a as EffectAction
		if e.is_reactive or e.dive or String(e.roll_spec.get("mode", "")) != "natural" or e.damage_packets.is_empty():
			continue
		if e.ep_cost != 0 or e.mp_cost != 0 or names.has(e.action_name):
			continue
		names.append(e.action_name)
		out.append(e)
	return out


#Components with a non-empty plan, those reaching target first.
static func ordered(merc: Battler, multi: ActionData, state: BattleState, target: Battler) -> Array[EffectAction]:
	var first: Array[EffectAction] = []
	var rest: Array[EffectAction] = []
	for e: EffectAction in components(merc, multi):
		var plan: Dictionary = TargetSpec.resolve(merc, e.target_spec, state, target)
		if (plan["hits"] as Array).is_empty():
			continue
		if target != null and (plan["targets"] as Array).has(target):
			first.append(e)
		else:
			rest.append(e)
	first.append_array(rest)
	if merc is Monster and first.size() >= MultiAction.COMPONENT_COUNT:
		var out: Array[EffectAction] = []
		for p: Dictionary in CreatureValue.pair(merc, first, state):
			out.append(p["action"] as EffectAction)
		if out.size() >= MultiAction.COMPONENT_COUNT:
			return out
	return first


static func run(merc: Battler, decision: Dictionary, state: BattleState, enhancements: int,
		turn: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var multi: MultiAction = decision.get("multi") as MultiAction
	if multi == null or not _pay(merc, multi, state):
		turn["stop"] = true
		return lines
	turn["attacked"] = true
	state.effect_attacked = true
	lines.append("%s uses %s!" % [BattleState.colored_name(merc, state), multi.action_name])
	lines.append_array(swing(merc, multi, state, enhancements, turn, decision.get("target") as Battler))
	return lines


#Two components against target while it stands; a later component picks again when it falls.
static func swing(merc: Battler, multi: ActionData, state: BattleState, enhancements: int, turn: Dictionary,
		target: Battler) -> Array[String]:
	var lines: Array[String] = []
	var done: int = 0
	for e: EffectAction in ordered(merc, multi, state, target):
		if done >= MultiAction.COMPONENT_COUNT:
			break
		var aim: Battler = target if target != null and not target.is_dead else null
		var plan: Dictionary = TargetSpec.resolve(merc, e.target_spec, state, aim)
		var hits: Array[Battler] = []
		for b: Variant in plan["hits"]:
			if b is Battler and not (b as Battler).is_dead:
				hits.append(b as Battler)
		if hits.is_empty():
			continue
		lines.append_array(EffectExecutor.resolve(merc, e, hits, state, enhancements, turn))
		done += 1
	return lines


#Out of turn swing at the mover; the caller has paid the reaction.
static func react(reactor: Battler, multi: ActionData, mover: Battler, state: BattleState,
		enhancements: int) -> Array[String]:
	return swing(reactor, multi, state, enhancements, {"weapon_action_taken": false}, mover)


static func _pay(merc: Battler, multi: MultiAction, state: BattleState) -> bool:
	var ap: int = multi.ap_now(merc, state)
	if not state.can_afford(merc, ap) or not CombatApplicator.try_pay_ep_mp(merc, multi.ep_cost, multi.mp_cost, "action"):
		return false
	state.spend_ap(merc, ap)
	state.record_action(merc, multi.action_name)
	return true
