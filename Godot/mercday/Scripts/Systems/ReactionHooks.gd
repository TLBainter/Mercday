class_name ReactionHooks

#Engine sites of the takes_damage, ally_takes_damage, enemy_enters_reach and turn_start triggers. Each hook picks
#the reactors its trigger names, takes the rows ReactiveActionSystem passes and runs them out of turn.
#Damage dealt while any reaction resolves triggers no further reactions. A Dying or action-blocked creature
#does not react.


#The struck creature reacts to a hit that marked damage; the attacker is the creature its row aims at.
static func takes_damage(attacker: Battler, defender: Battler, damage: int, state: BattleState) -> Array[String]:
	if not _damage_fires(attacker, damage, state) or not can_react(defender) \
			or not ReactiveActionSystem.has_trigger(defender, "takes_damage"):
		return [] as Array[String]
	var subject: Battler = attacker if attacker != defender else null
	return _fire(defender, "takes_damage", subject, defender, damage, state, round_enhancements(state))


#Each living ally of the struck creature reacts; an ally pick aims at the struck creature, any other at the attacker.
static func ally_takes_damage(attacker: Battler, defender: Battler, damage: int,
		state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	if not _damage_fires(attacker, damage, state):
		return lines
	var subject: Battler = attacker if attacker != defender else null
	for ally: Battler in state.get_allies(defender):
		if can_react(ally) and ReactiveActionSystem.has_trigger(ally, "ally_takes_damage"):
			lines.append_array(_fire(ally, "ally_takes_damage", subject, defender, damage, state,
				round_enhancements(state)))
	return lines


#Enemies whose weapon reach covers the mover where it stands now but did not at from, a stance at from_height.
#A merc's move first rolls the hunt Notice contests; a monster that has not spotted the party does not react.
static func enemy_enters_reach(mover: Battler, from: Vector3i, from_height: int, state: BattleState,
		enhancements: int) -> Array[String]:
	var lines: Array[String] = []
	if state.battlefield == null or not BattleState._is_alive(mover):
		return lines
	HuntNotice.check_end(mover, state, lines)
	if RescueSystem.shelters(state, mover):
		return lines
	var unspotted: bool = MonsterHunt.is_unspotted(state)
	var here: Vector3i = state.pos3(mover)
	var here_height: int = state.get_height(mover)
	for reactor: Battler in state.get_enemies(mover):
		if not can_react(reactor) or not ReactiveActionSystem.has_trigger(reactor, "enemy_enters_reach"):
			continue
		if unspotted and MonsterHunt.is_hunted(state, reactor):
			continue
		if not ShapeshiftSystem.recognizes(reactor, mover):
			continue
		var reach: int = WeaponArmorPerkLibrary.get_effective_melee_range(reactor)
		if state.distance_from(here, here_height, reactor) > reach \
				or state.distance_from(from, from_height, reactor) <= reach:
			continue
		var ctx: Dictionary = ReactiveActionSystem.reaction_ctx(reactor, mover, Vector2i(from.x, from.y),
			Vector2i(here.x, here.y), state)
		lines.append_array(_run(ReactiveActionSystem.reactions_of(reactor, "enemy_enters_reach", ctx), mover, null,
			state, enhancements))
	return lines


#The creature whose turn begins reacts with no creature named.
static func turn_start(merc: Battler, state: BattleState, enhancements: int) -> Array[String]:
	if not can_react(merc) or not ReactiveActionSystem.has_trigger(merc, "turn_start"):
		return [] as Array[String]
	var pos: Vector2i = state.get_position(merc)
	var ctx: Dictionary = ReactiveActionSystem.reaction_ctx(merc, null, pos, pos, state)
	return _run(ReactiveActionSystem.reactions_of(merc, "turn_start", ctx), null, null, state, enhancements)


#Enhancements a reaction outside the actor's own turn rolls with.
static func round_enhancements(state: BattleState) -> int:
	return maxi(0, state.round_number - 1)


static func _damage_fires(attacker: Battler, damage: int, state: BattleState) -> bool:
	if state == null or damage <= 0 or state.reaction_depth > 0:
		return false
	return attacker == null or not bool(attacker.active_states.get("in_reaction", false))


#Whether the reactor is on the field, not Dying and free to act.
static func can_react(reactor: Battler) -> bool:
	return BattleState._is_alive(reactor) and not ConstStates.has_state(reactor, ConstStates.DYING) \
		and not StateEffects.is_blocked(reactor, "action:all")


static func _fire(reactor: Battler, trigger: String, subject: Battler, victim: Battler, damage: int,
		state: BattleState, enhancements: int) -> Array[String]:
	var pos: Vector2i = state.get_position(victim)
	var ctx: Dictionary = ReactiveActionSystem.reaction_ctx(reactor, subject, pos, pos, state)
	ctx["victim"] = victim
	ctx["damage"] = damage
	return _run(ReactiveActionSystem.reactions_of(reactor, trigger, ctx), subject, victim, state, enhancements)


#An effect row runs through EffectExecutor.react; a creature pick on a damage trigger with no attacker, such as a
#fall, has no one to aim at and is skipped. An attack row strikes the subject when it is an opponent in reach.
#Only a reaction that resolved reaches the use listener.
static func _run(entries: Array, subject: Battler, victim: Battler, state: BattleState,
		enhancements: int) -> Array[String]:
	var lines: Array[String] = []
	for entry: Dictionary in entries:
		var reactor: Battler = entry["reactor"]
		var action: ActionData = entry["reaction"]
		if not can_react(reactor):
			continue
		var ran: Array[String] = []
		if action is EffectAction:
			var effect := action as EffectAction
			var pick: String = String(effect.target_spec.get("pick", ""))
			var aim: Battler = subject
			if pick == "ally" and victim != null and victim != reactor:
				aim = victim
			if aim == null and victim != null and ActionTokens.TARGET_PICKS.has(pick):
				continue
			ran = EffectExecutor.react(reactor, effect, aim, state, enhancements)
		elif action.execution_type == "attack" and subject != null and state.are_opponents(reactor, subject) \
				and _in_strike_reach(reactor, subject, state):
			ran = CombatApplicator.reaction_attack(reactor, subject, state, enhancements, 0,
				action.action_name, action.ep_cost)
		ran = revealed(reactor, ran)
		if not ran.is_empty() and AutoBattle.use_listener.is_valid():
			AutoBattle.use_listener.call(reactor, action.action_name)
		lines.append_array(ran)
	return lines


#A reaction that ran from a disguised creature reveals it; the reveal line leads the reaction lines.
static func revealed(reactor: Battler, ran: Array[String]) -> Array[String]:
	var m := reactor as Monster
	if ran.is_empty() or m == null or not ShapeshiftSystem.is_disguised(m):
		return ran
	var out: Array[String] = []
	ShapeshiftSystem.reveal(m, out)
	out.append_array(ran)
	return out


#Whether the reactor's held weapon reaches the target: melee reach, or a ranged weapon's extended range and sight.
static func _in_strike_reach(reactor: Battler, target: Battler, state: BattleState) -> bool:
	if state.battlefield == null:
		return true
	var dist: int = state.distance_to(reactor, target)
	var weapon: WeaponData = reactor.equipped_weapon
	if weapon != null and weapon.is_ranged:
		var ranges: Dictionary = WeaponArmorPerkLibrary.ranged_ranges(reactor, weapon)
		var max_range: int = maxi(int(ranges["intended"]), int(ranges["extended"]))
		return dist <= max_range and bool(LineOfSight.check(state, reactor, target)["visible"])
	return dist <= WeaponArmorPerkLibrary.get_effective_melee_range(reactor)
