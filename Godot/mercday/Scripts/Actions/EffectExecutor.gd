class_name EffectExecutor

#Runs one EffectAction decision: pays the cost, rolls, then applies damage packets, inflicts and removes per hit.
#An area rolls once for every creature inside it; a creature pick rolls once per picked creature.
#A run that reaches an enemy marks the turn and the round as attacking for the stalemate counters.


static func run(merc: Battler, decision: Dictionary, state: BattleState, enhancements: int,
		turn: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var action: EffectAction = decision.get("effect") as EffectAction
	if action == null:
		turn["stop"] = true
		return lines
	var hits: Array[Battler] = []
	for b: Variant in decision.get("hits", []):
		if b is Battler and not (b as Battler).is_dead:
			hits.append(b as Battler)
	var dive_cell: Variant = null
	if action.dive and not hits.is_empty():
		var struck: Battler = decision.get("target") as Battler
		if struck == null:
			struck = EffectAction.struck_target(merc, [], hits, state)
		dive_cell = DiveLanding.cell_for(merc, struck, state)
		if dive_cell == null:
			hits.clear()
	if hits.is_empty() or not _pay(merc, action, state):
		turn["stop"] = true
		return lines
	if action.charge:
		lines.append("%s uses %s!" % [BattleState.colored_name(merc, state), action.action_name])
		ChargeMover.execute(merc, decision.get("target", hits[0]) as Battler, state, lines)
		return lines
	if action.shapeshift:
		lines.append("%s uses %s!" % [BattleState.colored_name(merc, state), action.action_name])
		ShapeshiftSystem.shift(merc as Monster, state, lines)
		return lines
	if hits.any(func(b: Battler) -> bool: return state.are_opponents(merc, b)):
		turn["attacked"] = true
		state.effect_attacked = true
	if dive_cell == null:
		return resolve(merc, action, hits, state, enhancements, turn)
	lines = resolve(merc, action, hits, state, enhancements + DiveLanding.momentum_dice(merc, state), turn)
	lines.append_array(DiveLanding.land(merc, dive_cell as Vector3i, state))
	return lines


#A reactive row out of turn: pays only its EP and runs when the row can pick the mover, or for a self or point
#pick when it reaches anything at all. mover is null for a trigger with no mover, such as a fall.
static func react(reactor: Battler, action: EffectAction, mover: Battler, state: BattleState,
		enhancements: int) -> Array[String]:
	var lines: Array[String] = []
	var plan: Dictionary = TargetSpec.resolve(reactor, action.target_spec, state, mover)
	var hits: Array[Battler] = []
	hits.assign(plan["hits"])
	if hits.is_empty():
		return lines
	var pick: String = String(action.target_spec.get("pick", ""))
	if mover != null and ActionTokens.TARGET_PICKS.has(pick) and not (plan["targets"] as Array).has(mover):
		return lines
	if not CombatApplicator.try_pay_ep_mp(reactor, action.ep_cost, action.mp_cost, "reaction"):
		return lines
	var was_in_reaction: bool = bool(reactor.active_states.get("in_reaction", false))
	reactor.active_states["in_reaction"] = true
	state.reaction_depth += 1
	lines = resolve(reactor, action, hits, state, enhancements, {"weapon_action_taken": false})
	state.reaction_depth -= 1
	if not was_in_reaction:
		reactor.active_states.erase("in_reaction")
	return lines


#A creature's chosen row swung out of turn at the mover: pays only ep_cost, then a multi row strikes through
#MultiExecutor and an effect row hits what its Target cell holds around the mover. Empty when the EP cannot be paid.
static func react_row(reactor: Battler, action: ActionData, mover: Battler, state: BattleState, enhancements: int,
		ep_cost: int) -> Array[String]:
	var lines: Array[String] = []
	if reactor == null or mover == null or action == null:
		return lines
	if not CombatApplicator.try_pay_ep_mp(reactor, ep_cost, 0, "reaction"):
		return lines
	if action is MultiAction:
		return _in_reaction(reactor, state, func() -> Array[String]:
			return MultiExecutor.react(reactor, action as MultiAction, mover, state, enhancements))
	var e: EffectAction = action as EffectAction
	if e == null:
		return lines
	var hits: Array[Battler] = []
	for b: Variant in TargetSpec.resolve(reactor, e.target_spec, state, mover)["hits"]:
		if b is Battler and not (b as Battler).is_dead:
			hits.append(b as Battler)
	return _in_reaction(reactor, state, func() -> Array[String]:
		return resolve(reactor, e, hits, state, enhancements, {"weapon_action_taken": false}))


static func _in_reaction(reactor: Battler, state: BattleState, body: Callable) -> Array[String]:
	var was_in_reaction: bool = bool(reactor.active_states.get("in_reaction", false))
	reactor.active_states["in_reaction"] = true
	state.reaction_depth += 1
	var lines: Array[String] = []
	lines.assign(body.call())
	state.reaction_depth -= 1
	if not was_in_reaction:
		reactor.active_states.erase("in_reaction")
	return lines


#True when the row has an area shape for the actor's Size band.
static func area_active(merc: Battler, action: EffectAction) -> bool:
	return not AreaShape.active(merc, action.target_spec).is_empty()


#Rolls and applies a paid row to the creatures it reached.
static func resolve(merc: Battler, action: EffectAction, hits: Array[Battler], state: BattleState, enhancements: int,
		turn: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var name_text: String = BattleState.colored_name(merc, state)
	lines.append("%s uses %s!" % [name_text, action.action_name])
	if attacks(merc, action, hits, state):
		ShapeshiftSystem.on_attack(merc, hits, state, lines)
	var has_area: bool = area_active(merc, action)
	var shared: Dictionary = {}
	var by_knowledge: bool = ["check", "vs"].has(String(action.roll_spec.get("mode", "")))
	var any_hit: bool = false
	for target: Battler in hits:
		var r: Dictionary = {}
		if has_area:
			var known: String = MonsterKnowledge.matched(merc, target) if by_knowledge else ""
			if not shared.has(known):
				shared[known] = roll(merc, action, null, state, enhancements, turn, target)
			r = (shared[known] as Dictionary).duplicate()
		else:
			r = roll(merc, action, target, state, enhancements, turn)
		var hit: bool = _hit_against(merc, action, target, r)
		any_hit = any_hit or hit
		if target != merc:
			lines.append_array(MonsterHunt.on_attacked(merc, target, state, r))
		_log("%s %s -> %s %s successes=%d" % [merc.merc_name, action.action_name, target.merc_name,
			"HIT" if hit else "MISS", int(r.get("successes", 0))])
		if not hit:
			lines.append("  %s avoids %s." % [BattleState.colored_name(target, state), action.action_name])
		lines.append_array(apply_to(merc, action, target, r, hit, has_area, state))
	if any_hit:
		for spec: Dictionary in action.removes:
			if String(spec.get("on", "target")) == "self":
				lines.append_array(remove_state(merc, merc, spec, state))
	spawn_zone(merc, action, state, lines)
	return lines


#True when the row strikes an opponent with a roll or damage; such a use ends the actor's disguise.
static func attacks(merc: Battler, action: EffectAction, hits: Array[Battler], state: BattleState) -> bool:
	var mode: String = String(action.roll_spec.get("mode", ""))
	if action.damage_packets.is_empty() and mode != "weapon" and mode != "natural":
		return false
	return hits.any(func(b: Battler) -> bool: return state.are_opponents(merc, b))


#Releases the row's zone for the actor's Size band; a Noxious cloud ends a disguise first.
static func spawn_zone(merc: Battler, action: EffectAction, state: BattleState, lines: Array[String]) -> void:
	if action.zones.is_empty():
		return
	var token: Dictionary = BattleZones.active_token(merc, action.zones)
	if token.is_empty():
		return
	if String(token.get("kind", "")) == BattleZones.NOXIOUS and merc is Monster:
		ShapeshiftSystem.reveal(merc as Monster, lines)
	BattleZones.spawn(state, merc, token, action.action_name, lines)


#Spends the AP, EP and MP the row costs; false when any cannot be paid.
static func _pay(merc: Battler, action: EffectAction, state: BattleState) -> bool:
	var ap: int = action.ap_now(merc, state)
	if not state.can_afford(merc, ap):
		return false
	if not CombatApplicator.try_pay_ep_mp(merc, action.ep_cost, action.mp_cost, "action"):
		return false
	state.spend_ap(merc, ap)
	state.record_action(merc, action.action_name)
	if action.once_per_respite:
		merc.respite_uses[action.action_name] = true
	return true


#One roll of the row: {"successes", "threshold", "weapon", "hit", "result", "weapon_type"}; target is null for areas.
#known is a creature the area reached; it sets only the knowledge bonus of an area check.
static func roll(merc: Battler, action: EffectAction, target: Battler, state: BattleState, enhancements: int,
		turn: Dictionary, known: Battler = null) -> Dictionary:
	var spec: Dictionary = action.roll_spec
	var mode: String = String(spec.get("mode", ""))
	match mode:
		"weapon":
			turn["weapon_action_taken"] = true
			var atk: Dictionary = AttackSystem.execute_attack(merc, enhancements, 0, target, false, state)
			var landed: bool = not (bool(atk.get("no_los", false)) or bool(atk.get("misfired", false))
				or bool(atk.get("no_ammo", false)))
			return {"successes": int(atk.get("core_successes", 0)), "threshold": float(atk.get("threshold", 100.0)),
				"weapon": int(atk.get("weapon_die_successes", 0)) + int(atk.get("flat_bonus", 0)),
				"hit": landed and int(atk.get("core_successes", 0)) > 0, "result": {},
				"no_los": bool(atk.get("no_los", false)), "no_ammo": bool(atk.get("no_ammo", false)),
				"weapon_type": String(atk.get("damage_type", "Strike"))}
		"natural":
			var nat: Dictionary = AttackSystem.natural_attack(merc, enhancements, target, state,
				String(spec.get("kind", "melee")))
			var nat_hit: bool = not bool(nat["no_los"]) and int(nat["core_successes"]) > 0
			return {"successes": int(nat["core_successes"]), "threshold": float(nat["threshold"]),
				"weapon": int(nat["weapon_die_successes"]) + int(nat["flat_bonus"]), "hit": nat_hit, "result": {},
				"no_los": bool(nat["no_los"]), "no_ammo": false, "weapon_type": String(nat["damage_type"]),
				"bonus": nat["bonus"]}
		"check", "vs":
			var def: Dictionary = check_def(merc, action, target, enhancements, known)
			var result: Dictionary = CheckSystem.make_check(merc, def)
			if not action.damage_packets.is_empty():
				result["successes"] = int(result["successes"]) + AttackSystem.success_bonus(merc,
					TargetSpec.attack_kind(action.target_spec))
			return {"successes": int(result["successes"]), "threshold": float(result.get("threshold", 100.0)),
				"weapon": 0, "hit": int(result["successes"]) > 0, "result": result, "weapon_type": "Strike"}
	return {"successes": 1, "threshold": 100.0, "weapon": 0, "hit": true, "result": {}, "weapon_type": "Strike"}


#The row's check with the attack state modifiers of the actor and, for a picked creature, of the target.
#The knowledge bonus reads the target, or known when the target is null.
static func check_def(merc: Battler, action: EffectAction, target: Battler, enhancements: int,
		known: Battler = null) -> Dictionary:
	var spec: Dictionary = action.roll_spec
	var mods: Vector2i = AttackSystem.state_mods(merc, target, TargetSpec.attack_kind(action.target_spec))
	var def: Dictionary = CheckSystem.check_def(spec.get("stats", []), spec.get("circ", []),
		String(spec.get("formula", "")), enhancements + mods.y, mods.x)
	return MonsterKnowledge.with_bonus(def, merc, target if target != null else known)


#A vs row compares the target's own roll of the same check; every other row hits on its own roll.
static func _hit_against(merc: Battler, action: EffectAction, target: Battler, r: Dictionary) -> bool:
	if String(action.roll_spec.get("mode", "")) != "vs" or target == merc:
		return bool(r.get("hit", false))
	var spec: Dictionary = action.roll_spec
	var their_def: Dictionary = CheckSystem.check_def(spec.get("stats", []), spec.get("circ", []),
		String(spec.get("formula", "")))
	var theirs: Dictionary = CheckSystem.make_check(target, MonsterKnowledge.with_bonus(their_def, target, merc))
	var mine: Dictionary = r.get("result", {})
	r["successes"] = maxi(0, int(mine.get("successes", 0)) - int(theirs.get("successes", 0)))
	return CheckSystem.result_wins(mine, theirs)


#Damage packets, inflicts and target removes for one creature the row reached.
static func apply_to(merc: Battler, action: EffectAction, target: Battler, r: Dictionary, hit: bool,
		has_area: bool, state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	var before: int = target.current_hp + target.excess_hp
	r.erase("loss_before_refund")
	var trade: bool = hit and has_trade(action) and RiderChoice.wants(merc, action, target,
		int(r.get("successes", 0)) + int(r.get("weapon", 0)), state)
	if trade:
		r["halve_loss"] = true
		lines.append("  %s holds back to %s %s." % [BattleState.colored_name(merc, state), _trade_word(action),
			BattleState.colored_name(target, state)])
		_log("EFFECT: %s %s trade" % [merc.merc_name, action.action_name])
	if hit:
		lines.append_array(apply_damage(merc, action, target, r, has_area, state))
	#A traded hit counts as hurting from the loss before its refund.
	var hurt: bool = target.current_hp + target.excess_hp < before or int(r.get("loss_before_refund", 0)) > 0
	var standing: bool = not target.is_dead and not ConstStates.has_state(target, ConstStates.DYING)
	for spec: Dictionary in action.inflicts:
		var on: String = String(spec.get("on", "hit"))
		var lands: bool = (on == "always") or (on == "fail" and not hit) \
			or (on == "hit" and hit and (action.damage_packets.is_empty() or hurt)) \
			or (on == "trade" and trade and hurt and standing)
		if lands:
			lines.append_array(inflict(merc, target, spec, state))
	for spec: Dictionary in action.pushes:
		var on_push: String = String(spec.get("on", "hit"))
		if standing and ((on_push == "trade" and trade) or (on_push == "hit" and hit)):
			var paces: int = RiderChoice.push_paces(merc, target, spec)
			if paces >= 1:
				lines.append_array(ShoveResolver.forcible_move(merc, target, paces, state))
	if hit:
		for spec: Dictionary in action.removes:
			if String(spec.get("on", "target")) == "target":
				lines.append_array(remove_state(merc, target, spec, state))
	return lines


#Each packet in order; the first reducible packet rolls the defence and the rest spend what it left.
#An area target that makes its avoid stat roll (a percent chance) takes half, rounded down.
static func apply_damage(merc: Battler, action: EffectAction, target: Battler, r: Dictionary, has_area: bool,
		state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	var halved: bool = false
	var avoid: String = String(action.roll_spec.get("avoid", ""))
	if has_area and avoid != "":
		var chance: int = int(target.stats.get(avoid, 0))
		halved = chance > 0 and randi_range(1, 100) <= chance
		if halved:
			lines.append("  %s avoids part of the blast!" % BattleState.colored_name(target, state))
	var carry: Dictionary = {"allowed": (action.roll_spec.get("defense", ActionTokens.DEFENSES) as Array).duplicate(),
		"halve_loss": bool(r.get("halve_loss", false))}
	var partial: bool = has_area and AreaCover.cover_of(state, merc, target,
		r.get("cover_origin", {"kind": "actor"}) as Dictionary, false) == "partial"
	for packet: Dictionary in packets_for(merc, action):
		if target.is_dead:
			break
		var amount: int = DamageSpec.evaluate(packet["terms"], merc, r)
		if halved:
			amount = floori(amount / 2.0)
		var damage_type: String = String(packet["type"])
		if damage_type == "weapon":
			damage_type = String(r.get("weapon_type", "Strike"))
		damage_type = struck_type(merc, action, damage_type)
		var extra: int = 0
		if partial:
			if is_direct_on(damage_type, target):
				amount = floori(amount / 2.0)
			else:
				extra = 1
		if amount <= 0:
			continue
		_log("%s %s packet %s = %d %s on %s" % [merc.merc_name, action.action_name, String(packet["expr"]),
			amount, damage_type, target.merc_name])
		lines.append_array(CombatApplicator.apply_damage(merc, target, amount, damage_type, state, extra, false, 0, {},
			carry))
	r["loss_before_refund"] = int(carry.get("loss_before_refund", 0))
	return lines


#Rows whose Strike takes the creature's element when it has the Elemental Strike trait.
const ELEMENT_SWAP_ROWS: Array[String] = ["Crush", "Tail Whip", "Brute Force", "Pulverize", "Dive Bomb"]
const ELEMENTAL_STRIKE_TRAIT: String = "Elemental Strike"


#The row's packets with each breath word packet expanded over the creature's series; Strike when the series is empty.
static func packets_for(merc: Battler, action: EffectAction) -> Array:
	var out: Array = []
	for packet: Dictionary in action.damage_packets:
		var word: String = String(packet["type"]).to_lower()
		if word != "elemental" and word != "esoteric":
			out.append(packet)
			continue
		var expanded: Array[Dictionary] = merc.damage_word_packets(word, packet)
		if expanded.is_empty():
			var plain: Dictionary = packet.duplicate()
			plain["type"] = "Strike"
			out.append(plain)
			continue
		out.append_array(expanded)
	return out


static func series_of(merc: Battler, word: String) -> Array[String]:
	var out: Array[String] = []
	var m := merc as Monster
	if m != null:
		out.assign(m.elemental_series if word == "elemental" else m.esoteric_series)
	return out


#Strike on an element swap row becomes the creature's first element under the Elemental Strike trait.
static func struck_type(merc: Battler, action: EffectAction, damage_type: String) -> String:
	if damage_type != "Strike" or not ELEMENT_SWAP_ROWS.has(action.action_name) or not (merc is Monster):
		return damage_type
	if not (merc as Monster).trait_names.has(ELEMENTAL_STRIKE_TRAIT):
		return damage_type
	var series: Array[String] = series_of(merc, "elemental")
	for entry: String in series:
		if not entry.contains(":"):
			return entry.strip_edges()
	return damage_type


#True when a packet of this type lands direct on the target: a direct type, or Electric on metal armour.
static func is_direct_on(damage_type: String, target: Battler) -> bool:
	if bool(ConstDamageTypes.get_type(damage_type).get("is_direct", false)):
		return true
	return damage_type == "Electric" and target.equipped_armor != null and target.equipped_armor.is_metal


static func has_trade(action: EffectAction) -> bool:
	for spec: Dictionary in action.inflicts + action.pushes:
		if String(spec.get("on", "")) == "trade":
			return true
	return false


static func _trade_word(action: EffectAction) -> String:
	for spec: Dictionary in action.inflicts:
		if String(spec.get("on", "")) == "trade":
			match String(spec.get("state", "")):
				ConstStates.GRAPPLED:
					return "grapple"
				ConstStates.DEPOSED:
					return "knock down"
	return "push"


#One Inflict spec on a creature: resisted with the raised trial, or landed outright when the spec names no resist.
static func inflict(merc: Battler, target: Battler, spec: Dictionary, state: BattleState) -> Array[String]:
	if target.is_dead:
		return [] as Array[String]
	var state_name: String = String(spec["state"])
	var severity: int = DamageSpec.severity(spec.get("sev", []), merc)
	var plan: Dictionary = inflict_plan(spec, severity)
	var removal: Array[String] = StateCascade.until_removal(String(spec.get("until", "")))
	if String(plan["resist"]) == "":
		return land(merc, target, state_name, plan, removal, severity, state)
	var flaws: int = maxi(0, DamageSpec.evaluate(spec.get("flaws", []), merc))
	return StateInfliction.inflict(target, state_name, String(plan["resist"]), String(plan["duration"]),
		String(plan["remove"]), merc, state, flaws, removal, severity)


#The resist, duration and remove texts StateInfliction reads, filled from the state's default where asked.
#The re-attempt rolls retry_check when given, else the resist trial raised by severity.
static func inflict_plan(spec: Dictionary, severity: int) -> Dictionary:
	var d: Dictionary = ConstStates.inflict_default(String(spec["state"])) if bool(spec.get("default", false)) else {}
	var resist_text: String = ""
	var resist: Dictionary = spec.get("resist", {})
	if not resist.is_empty():
		resist_text = "Resist:%s:%d" % [String(resist["stat"]), int(resist["n"])]
	elif not d.is_empty():
		resist_text = String(d.get("inflict", ""))
	var duration: String = String(spec.get("duration", ""))
	if duration == "" and not d.is_empty():
		duration = String(d.get("duration", ""))
	var remove_text: String = ""
	var retry: String = String(spec.get("retry", ""))
	if retry == StateInfliction.ATTEMPT_END_TURN or retry == StateInfliction.ATTEMPT_INTERACT:
		var check: Dictionary = spec.get("retry_check", {})
		if not check.is_empty():
			remove_text = "Resist:%s:%d:%s" % [String(check["stat"]), int(check["n"]), retry]
		else:
			var parsed: Dictionary = StateInfliction.parse_resist(resist_text)
			if not parsed.is_empty():
				remove_text = "Resist:%s:%d:%s" % [String(parsed["stat"]),
					int(parsed["trial"]) + maxi(0, severity - 1), retry]
	elif retry == "" and not d.is_empty():
		remove_text = _raised_remove(String(d.get("remove", "")), severity)
	return {"resist": resist_text, "duration": duration, "remove": remove_text}


#A Resist remove text with its trial raised by severity - 1; any other remove text as given.
static func _raised_remove(remove_text: String, severity: int) -> String:
	var parsed: Dictionary = StateInfliction.parse_resist(remove_text)
	if parsed.is_empty() or severity <= 1:
		return remove_text
	var out: String = "Resist:%s:%d" % [String(parsed["stat"]), int(parsed["trial"]) + severity - 1]
	if String(parsed["attempt"]) != "":
		out += ":" + String(parsed["attempt"])
	return out


#A state with no resist lands unless the creature is immune to it.
static func land(merc: Battler, target: Battler, state_name: String, plan: Dictionary, removal: Array[String],
		severity: int, state: BattleState) -> Array[String]:
	var immune: Array[String] = StateInfliction.immune_lines(target, state_name, merc, state)
	if not immune.is_empty():
		return immune
	var lines: Array[String] = ["  %s is %s!" % [BattleState.colored_name(target, state), state_name]]
	if not StateInfliction.land_state(target, state_name, merc, String(plan["duration"]), String(plan["remove"]),
			removal, severity, state, lines):
		return [] as Array[String]
	_log("%s lands %s on %s sev=%d" % [merc.merc_name, state_name, target.merc_name, severity])
	return lines


#Ends the named state on the bearer; with a check the actor must pass it first.
static func remove_state(actor: Battler, bearer: Battler, spec: Dictionary, state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	var state_name: String = String(spec["state"])
	if not ConstStates.has_state(bearer, state_name):
		return lines
	var check: Dictionary = spec.get("check", {})
	if check.is_empty():
		if StateInfliction.remove_noted(bearer, state_name, state, "action"):
			lines.append("  %s is free of %s." % [BattleState.colored_name(bearer, state), state_name])
		return lines
	var result: Dictionary = StateInfliction.resist_check(actor, {"stat": String(check["stat"]), "trial": int(check["n"])},
		state_name, 0, 0, bearer)
	var detail: String = "Resist %s: %d" % [String(check["stat"]).capitalize(), int(result["successes"])]
	if bool(result["passed"]):
		lines.append_array(StateInfliction.remove_timed(bearer, state_name, state, "action", detail))
	else:
		lines.append("  %s fails to end %s on %s. [%s]" % [BattleState.colored_name(actor, state), state_name,
			BattleState.colored_name(bearer, state), detail])
	return lines


static func _log(text: String) -> void:
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("EFFECT: " + text)
