class_name CreatureValue

#Value of a creature row in damage units: expected through damage, kill, riders and pool cost.

const EP_WEIGHT: float = 1.5
const MP_WEIGHT: float = 2.0
const LAST_POINT_FACTOR: float = 2.0
const ALLY_WEIGHT: float = 1.5
const RIDER_SCALE: float = 1.0
const DEPOSED_ALLY_STEP: float = 0.25
const POISONED_VALUE: float = 1.5
const DARK_FACTOR: float = 0.75
const FLIGHT_VALUE: float = 1.0
const RAMPAGE_HORIZON_TURNS: int = 3
const FORM_HORIZON_TURNS: int = 3
const STATE_HORIZON_TURNS: int = 3
const DISGUISE_VALUE: float = 3.0
const FLEE_HP: float = 0.25
const SHIFT_GAP_ROUNDS: int = 2
const MIN_VALUE: float = 0.05
const TARGET_CAP: int = 6
const HORIZON_MOVES: int = 3
const TRADE_EPS: float = 0.0001
const FLEE_WEIGHT: float = 1.0
const HOLD_FACTOR: float = 1.0
#Curse states the shared state table holds no value for.
const CURSE_STATE_VALUES: Dictionary = {"Debilitated": 1.5, "Charmed": 2.0, "Madness": 2.0, "Fatigued": 1.5}
#Share of each seeing opponent's threat a Hidden creature avoids.
const HIDE_SHARE: float = 0.5
#Turns of the swallowed target's threat the swallow is worth, and the share of its HP.
const SWALLOW_TURNS: float = 2.0
const SWALLOW_HP_SHARE: float = 0.5
#Score at which a defender spends ExAP to Defend; CombatDecision.should_spend_excess_ap uses the same bar.
const EXAP_DEFEND_SCORE: float = 0.40
#Least value a damaging row on a target in reach keeps when its pool price alone sinks it below MIN_VALUE.
const IN_REACH_FLOOR: float = 0.10

#Per-slot cache keyed by actor, row and target; cleared by CreatureChoice.pick.
static var _cache: Dictionary = {}
#Extra amount every hit is scored with; set only while Rampage weighs its gain.
static var _amount_bonus: float = 0.0
#Full and half HP loss and the kill loss of the last trade_gain call, read by the trade log line.
static var last_trade: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


#Damage multiplier of a type against the target: immune 0, protected 0.5, susceptible 2.
#With a viewer, an immunity counts only once the viewer has learned it.
static func type_factor(target: Battler, damage_type: String, viewer: Battler = null) -> float:
	if target == null or damage_type == "":
		return 1.0
	match DefenseSystem.damage_modifier_for(target, damage_type):
		"immune":
			if viewer != null and not BattleState.knows(viewer, target, "immune:" + damage_type.to_lower()):
				return 1.0
			return 0.0
		"protected":
			return 0.5
		"susceptible":
			return 2.0
	return 1.0


static func is_ranged(action: ActionData) -> bool:
	if not (action is EffectAction):
		return false
	return String((action as EffectAction).roll_spec.get("kind", "")) == "ranged"


#A damaging row that strikes within reach, the rows the advance test reads.
static func is_melee(action: ActionData) -> bool:
	if not (action is EffectAction):
		return false
	var e: EffectAction = action as EffectAction
	return not e.is_reactive and not e.damage_packets.is_empty() and String(e.target_spec.get("reach", "")) != ""


static func _damage_type(action: ActionData) -> String:
	if action is EffectAction and not (action as EffectAction).damage_packets.is_empty():
		var p: Variant = (action as EffectAction).damage_packets[0]
		if p is Dictionary:
			return String((p as Dictionary).get("type", ""))
	return ""


static func _check_def(merc: Battler, target: Battler, state: BattleState) -> Dictionary:
	return PerkValuation.attack_check_def(merc, target, DataManager.fight_weapon, 0, 0, state)


#Raw expected amount of the row's hit before defence.
static func amount(merc: Battler, action: ActionData, target: Battler, state: BattleState) -> float:
	if merc == null or target == null:
		return 0.0
	var def: Dictionary = _check_def(merc, target, state)
	return maxf(0.0, CheckSystem.expected_successes(merc, def) + _flat_amount(merc, def))


#Amount every hit adds beside the attack roll's successes: level dice, Charging and Rampaging.
static func _flat_amount(merc: Battler, def: Dictionary) -> float:
	var value: float = level_dice_term(merc, def) + _amount_bonus
	if ConstStates.has_state(merc, ConstStates.CHARGING):
		value += float(merc.state_severity.get(ConstStates.CHARGING, 1))
	if ConstStates.has_state(merc, ConstStates.RAMPAGING):
		value += 1.0
	return value


#Expected level dice successes plus the flat bonus a creature adds to each hit; 0 for any other battler.
static func level_dice_term(merc: Battler, def: Dictionary) -> float:
	if not MonsterDice.applies(merc):
		return 0.0
	var threshold: float = float(CheckSystem._prepare(merc, def)["threshold"])
	return MonsterDice.expected(int(merc.stats.get("level", 0)), threshold, (merc as Monster).level_dice_shift)


static func hit_chance(merc: Battler, target: Battler, state: BattleState) -> float:
	return CheckSystem.expected_success_chance(merc, _check_def(merc, target, state), 1)


#[HP taken, chance] pairs over every attack and Defend roll pair; each entry of a breath series is its own
#calculation with its own type against the same rolls. Empty for a row that deals no damage.
static func spread(merc: Battler, action: ActionData, target: Battler, state: BattleState) -> Array:
	var out: Array = []
	if merc == null or target == null:
		return out
	if action is EffectAction and (action as EffectAction).damage_packets.is_empty() and not (action as EffectAction).charge:
		return out
	var factors: Array[float] = []
	var first_type: String = _damage_type(action)
	if action is EffectAction:
		for p: Dictionary in EffectExecutor.packets_for(merc, action as EffectAction):
			factors.append(type_factor(target, String(p.get("type", "")), merc))
			if factors.size() == 1:
				first_type = String(p.get("type", ""))
	else:
		factors.append(type_factor(target, first_type, merc))
	var def: Dictionary = _check_def(merc, target, state)
	var flat: float = _flat_amount(merc, def)
	var attack: Array = CheckSystem.success_distribution(merc, def)["pmf"]
	var rolled: Array = CheckSystem.success_distribution(target, PerkValuation.defend_check_def(target))["pmf"]
	var bare: Array = [1.0]
	var free: bool = state != null and state.battlefield != null and state.is_covered_from(target, merc, ConstStates.COVERED_PARTIAL)
	free = free or _exap_defends(target, merc, first_type, state)
	var cap: float = pain_cap(target, merc)
	#A roll with no success misses and deals nothing, flat terms too.
	for k: int in range(1, attack.size()):
		if float(attack[k]) <= 0.0:
			continue
		var raw: float = maxf(0.0, float(k) + flat)
		var hit: int = roundi(raw * (factors[0] if not factors.is_empty() else 1.0))
		var defend: Array = rolled if _defends(target, hit, first_type, free) else bare
		for j: int in defend.size():
			var chance: float = float(attack[k]) * float(defend[j])
			if chance <= 0.0:
				continue
			var total: float = 0.0
			for f: float in factors:
				total += minf(maxf(0.0, raw * f - float(j)), cap)
			out.append([total, chance])
	return out


#Most HP one damage application by the actor takes from the target (DefenseSystem.pain_cap), or no cap without one.
static func pain_cap(target: Battler, actor: Battler = null) -> float:
	var limit: int = DefenseSystem.pain_cap(target, actor)
	return float(limit) if limit > 0 else INF


#Row value per AP: the gain less the pool price, kept at IN_REACH_FLOOR for a damaging row whose gain is real.
static func net_value(gain: float, cost: float, ap: int, damages: bool) -> float:
	var net: float = (gain - cost) / maxi(1, ap)
	if damages and gain > MIN_VALUE and net <= MIN_VALUE:
		return minf(gain, IN_REACH_FLOOR)
	return net


#True when the creature has seen the target shrug off or halve the row's damage type.
static func knows_guard(merc: Battler, action: ActionData, target: Battler) -> bool:
	var kind: String = _damage_type(action).to_lower()
	if kind == "" or target == null:
		return false
	return BattleState.knows(merc, target, "protected:" + kind) or BattleState.knows(merc, target, "immune:" + kind)


#True when the row can strike the target from where the creature stands.
static func can_hit(merc: Battler, action: ActionData, target: Battler, state: BattleState) -> bool:
	return target != null and _legal_targets(merc, action, state).has(target)


#True when the target rolls Defend against damage: always from cover, else only when it judges the hit worth its EP.
static func _defends(target: Battler, damage: int, damage_type: String, free: bool) -> bool:
	if free:
		return true
	var cost: int = CombatApplicator.state_ep_cost(target, RuleRows.defense_ep_cost(), "defend")
	if cost < 0 or ExcessPool.available_ep(target) < cost:
		return false
	return CombatDecision.should_attempt_defense(target, damage, damage_type)


#True when the target would spend ExAP to Defend free against merc, as CombatApplicator decides it; the check is not logged.
static func _exap_defends(target: Battler, merc: Battler, damage_type: String, state: BattleState) -> bool:
	if state == null:
		return false
	var need: int = StateEffects.cost_multiplier(target, "ap")
	if target.excess_ap < need or StateEffects.is_blocked(target, "spend:ap"):
		return false
	if not CombatDecision._can_defend(target, damage_type):
		return false
	return float(CombatDecision._excess_ap_score(target, merc, state, need)["score"]) >= EXAP_DEFEND_SCORE


#Mean HP the hit takes after defence over the spread of both rolls.
static func through(merc: Battler, action: ActionData, target: Battler, state: BattleState) -> float:
	var total: float = 0.0
	for pair: Array in spread(merc, action, target, state):
		total += float(pair[0]) * float(pair[1])
	return total


#Mean HP the hit takes, capped at the target's HP, and the chance it brings the target down (any HP on a Dying one).
static func landing(merc: Battler, action: ActionData, target: Battler, state: BattleState) -> Dictionary:
	var hp: float = float(target.current_hp)
	var need: float = maxf(1.0, hp)
	var taken: float = 0.0
	var kill: float = 0.0
	for pair: Array in spread(merc, action, target, state):
		taken += minf(float(pair[0]), maxf(0.0, hp)) * float(pair[1])
		if float(pair[0]) >= need:
			kill += float(pair[1])
	return {"taken": taken, "kill": kill}


static func member_value(merc: Battler, action: ActionData, target: Battler, state: BattleState, with_rider: bool) -> float:
	if target == null or target.is_dead:
		return 0.0
	var key: String = "%d|%s|%d|%s" % [merc.get_instance_id(), action.action_name, target.get_instance_id(), with_rider]
	if _cache.has(key):
		return float(_cache[key])
	var land: Dictionary = landing(merc, action, target, state)
	var value: float = float(land["taken"]) + float(land["kill"]) * PerkValuation.kill_value(target, state)
	if action is EffectAction:
		value += _inflict_value(merc, action as EffectAction, target, state)
		if with_rider and RiderChoice.can_trade(merc, action as EffectAction, target, roundi(amount(merc, action, target, state)), state):
			value += maxf(0.0, trade_gain(merc, action as EffectAction, target, roundi(amount(merc, action, target, state)), state))
	_cache[key] = value
	return value


#Worth of the row's plain (hit) inflicts on one target, scaled by the chance the row lands and the target fails its resist.
static func _inflict_value(merc: Battler, action: EffectAction, target: Battler, state: BattleState) -> float:
	var value: float = 0.0
	var lands: float = 1.0 if String(action.roll_spec.get("mode", "")) == "auto" else hit_chance(merc, target, state)
	for spec: Dictionary in action.inflicts:
		if String(spec.get("on", "")) == "trade":
			continue
		var name: String = String(spec.get("state", ""))
		if name == "" or ConstStates.has_state(target, name) or CombatApplicator.known_immune(merc, target, name, "hit"):
			continue
		value += state_worth(name, target, merc, state) * lands * (1.0 - _resist_odds(spec, target)) * state_turns(spec)
	return value


#Turns of the target a timed inflict holds, at most STATE_HORIZON_TURNS; 1 for a state with no set duration.
static func state_turns(spec: Dictionary) -> int:
	var duration: String = String(spec.get("duration", ""))
	if duration == "" and bool(spec.get("default", false)):
		duration = String(ConstStates.inflict_default(String(spec.get("state", ""))).get("duration", ""))
	var count: int = duration.get_slice(" ", 0).to_int()
	if count < 1:
		return 1
	var rounds: int = count * StateInfliction.ROUNDS_PER_MINUTE if duration.to_lower().contains("minute") else count
	return clampi(rounds, 1, STATE_HORIZON_TURNS)


#State value of name on target: the shared state table, else this table scaled the same way by the target's threat.
static func state_worth(name: String, target: Battler, merc: Battler, state: BattleState) -> float:
	var value: float = PerkValuation.state_value(name, target, merc, state)
	if value > 0.0 or not CURSE_STATE_VALUES.has(name):
		return value
	return float(CURSE_STATE_VALUES[name]) * clampf(PerkValuation.threat_of(target, merc, state) / 3.0, 0.5, 2.0)


#Chance the target resists one inflict spec: its own resist, or the state's default resist for a default spec.
static func _resist_odds(spec: Dictionary, target: Battler) -> float:
	var cell: Dictionary = spec.get("resist", {})
	var name: String = String(spec.get("state", ""))
	var resist: Dictionary = {}
	if cell.has("stat") and cell.has("n"):
		resist = {"type": "resist", "stat": String(cell["stat"]), "trial": int(cell["n"]), "attempt": ""}
	elif bool(spec.get("default", false)):
		resist = StateInfliction.parse_resist(String(ConstStates.inflict_default(name).get("inflict", "")))
	if resist.is_empty():
		return 0.0
	return StateInfliction.resist_chance(target, resist, name)


static func pool_cost(merc: Battler, action: ActionData) -> float:
	var cost: float = 0.0
	if action.ep_cost > 0:
		cost += action.ep_cost * EP_WEIGHT * (LAST_POINT_FACTOR if merc.current_ep - action.ep_cost <= 0 else 1.0)
	if action.mp_cost > 0:
		cost += action.mp_cost * MP_WEIGHT * (LAST_POINT_FACTOR if merc.current_mp - action.mp_cost <= 0 else 1.0)
	return cost


#Highest member value over the TARGET_CAP nearest legal targets of the row.
static func best_target(merc: Battler, action: ActionData, state: BattleState) -> Dictionary:
	var best: Dictionary = {"target": null, "value": 0.0, "scores": []}
	var pool: Array = _legal_targets(merc, action, state)
	pool.sort_custom(func(a: Battler, b: Battler) -> bool: return state.distance_to(merc, a) < state.distance_to(merc, b))
	var scores: Array = []
	var best_kill: bool = false
	var best_threat: float = 0.0
	for i: int in mini(pool.size(), TARGET_CAP):
		var t: Battler = pool[i]
		var v: float = member_value(merc, action, t, state, true)
		scores.append([t, v])
		var thru: float = through(merc, action, t, state)
		var kill: bool = thru >= 1.0 and thru >= float(t.current_hp)
		var threat: float = 0.0 if kill else PerkValuation.threat_of(t, merc, state)
		var better: bool = best["target"] == null
		if not better and kill != best_kill:
			better = kill
		elif not better and kill:
			better = v > float(best["value"])
		elif not better:
			var hurts: bool = v > MIN_VALUE
			var best_hurts: bool = float(best["value"]) > MIN_VALUE
			if hurts != best_hurts:
				better = hurts
			elif absf(threat - best_threat) > TRADE_EPS:
				better = threat > best_threat
			else:
				better = v > float(best["value"])
		if better:
			best["target"] = t
			best["value"] = v
			best_kill = kill
			best_threat = threat
	best["scores"] = scores
	return best


static func _legal_targets(merc: Battler, action: ActionData, state: BattleState) -> Array:
	var out: Array = []
	if not (action is EffectAction):
		return out
	var spec: Dictionary = (action as EffectAction).target_spec
	for e: Battler in state.get_enemies(merc):
		if e.is_dead:
			continue
		var plan: Dictionary = TargetSpec.resolve(merc, spec, state, e)
		if (plan["targets"] as Array).has(e):
			out.append(e)
	return out


#{"value", "target", "aim", "members", "allies", "note"} for one row.
static func row_value(merc: Battler, action: ActionData, state: BattleState, snap: Dictionary) -> Dictionary:
	var out: Dictionary = {"value": 0.0, "gain": 0.0, "target": null, "aim": null, "members": [], "allies": [], "note": ""}
	var ap: int = maxi(1, action.base_ap()) if action.has_method("base_ap") else 1
	if action is MultiAction:
		var picks: Array = pair(merc, MultiExecutor.components(merc, action), state)
		if picks.size() < MultiAction.COMPONENT_COUNT:
			return out
		out["target"] = picks[0]["target"]
		out["gain"] = float(picks[0]["value"]) + float(picks[1]["value"])
		out["value"] = net_value(float(out["gain"]), pool_cost(merc, action), ap, true)
		out["note"] = "pair"
		return out
	if action.action_name == SwallowSystem.ENGINE_NAME:
		var prey: Dictionary = swallow_value(merc, state)
		out["note"] = "swallow"
		out["target"] = prey["target"]
		out["value"] = (float(prey["value"]) - pool_cost(merc, action)) / ap if float(prey["value"]) > 0.0 else 0.0
		return out
	if not (action is EffectAction):
		return out
	var e: EffectAction = action as EffectAction
	if String(e.target_spec.get("pick", "")) == "self" and _inflicts_self(e, ConstStates.HIDDEN):
		var hide: float = hide_value(merc, state)
		out["note"] = "hide"
		out["value"] = (hide - pool_cost(merc, e)) / ap if hide > 0.0 else 0.0
		return out
	if not e.zones.is_empty():
		var token: Dictionary = BattleZones.active_token(merc, e.zones)
		var kind: String = String(token.get("kind", ""))
		var gain: float = noxious_value(merc, token, state) if kind == BattleZones.NOXIOUS else dark_value(merc, token, state)
		out["note"] = kind
		out["value"] = (gain - pool_cost(merc, e)) / ap if gain > 0.0 else 0.0
		var cell: Vector2i = state.get_position(merc)
		_log_aim(merc, e, int(last_cloud.get("enemies", 0)), int(last_cloud.get("allies", 0)), float(out["value"]), cell)
		return out
	if e.shapeshift:
		var shift: float = shift_value(merc, state)
		out["note"] = "shift"
		out["value"] = (shift - pool_cost(merc, e)) / ap if shift > 0.0 else 0.0
		return out
	if _inflicts_self(e, ConstStates.RAMPAGING):
		out["note"] = "rampage"
		out["value"] = rampage_value(merc, e, state, ap)
		return out
	if e.dive and state.get_height(merc) < 1:
		out["note"] = "grounded"
		return out
	if not TargetSpec.shape_of(merc, e.target_spec).is_empty():
		var aim: Dictionary = TargetSpec.best_aim(merc, e.target_spec, state, snap.get("current_target") as Battler)
		var cands: Array[Dictionary] = [{"aim": aim.get("aim"), "members": aim.get("members", [])}]
		var aims: Array = aim.get("aims", [])
		for i: int in range(1, aims.size()):
			var alt: Dictionary = aims[i]
			cands.append({"aim": alt, "members": aim_members(merc, e, state, alt)})
		if e.dive:
			var safe: Array[Dictionary] = []
			for c: Dictionary in cands:
				if not holds_weak_ally(merc, c["members"], state):
					safe.append(c)
			if not safe.is_empty():
				cands = safe
		var scored: Dictionary = _aim_sum(merc, e, cands[0]["members"], state)
		var chosen: Variant = cands[0]["aim"]
		for i: int in range(1, cands.size()):
			var alt_scored: Dictionary = _aim_sum(merc, e, cands[i]["members"], state)
			if float(alt_scored["net"]) > float(scored["net"]) + TRADE_EPS:
				scored = alt_scored
				chosen = cands[i]["aim"]
		var sum: float = float(scored["sum"])
		var harm: float = float(scored["harm"])
		out["members"] = scored["members"]
		out["allies"] = scored["allies"]
		out["aim"] = chosen
		if not (out["members"] as Array).is_empty():
			out["target"] = out["members"][0]
		var side: float = flight_loss(merc, state) if e.dive else 0.0
		if e.dive and (out["target"] == null or DiveLanding.cell_for(merc, out["target"] as Battler, state) == null):
			sum = 0.0
		out["gain"] = sum - harm - side
		out["value"] = net_value(sum - harm - side, pool_cost(merc, e), ap, not e.damage_packets.is_empty()) if sum > 0.0 else 0.0
		var at: Vector3i = aim.get("cell", Vector3i(state.get_position(merc).x, state.get_position(merc).y, 0))
		_log_aim(merc, e, (out["members"] as Array).size(), (out["allies"] as Array).size(), float(out["value"]),
			Vector2i(at.x, at.y))
		return out
	if e.charge:
		var run: Dictionary = charge_value(merc, e, state)
		out["target"] = run["target"]
		out["value"] = run["value"]
		out["note"] = "charge"
		return out
	var best: Dictionary = best_target(merc, e, state)
	out["target"] = best["target"]
	out["note"] = "target"
	var side_cost: float = 0.0
	if e.dive:
		side_cost = flight_loss(merc, state)
		if best["target"] == null or DiveLanding.cell_for(merc, best["target"] as Battler, state) == null:
			return out
	out["gain"] = float(best["value"]) - side_cost
	out["value"] = net_value(float(out["gain"]), pool_cost(merc, e), ap, not e.damage_packets.is_empty())
	return out


#Hide: a share of the threat over one turn of attacks of every opponent that sees the creature now; 0 when it is
#Hidden or cannot be.
static func hide_value(merc: Battler, state: BattleState) -> float:
	if ConstStates.has_state(merc, ConstStates.HIDDEN) or StateEffects.is_immune(merc, ConstStates.HIDDEN):
		return 0.0
	var value: float = 0.0
	for e: Battler in state.get_enemies(merc):
		if BattleState._is_alive(e) and PerkValuation.sees_target(e, merc, state):
			var hits: int = maxi(1, e.max_ap() / maxi(1, state.get_cost(e, "Attack", AutoBattle.ATTACK_BASE_AP)))
			value += PerkValuation.threat_of(e, merc, state) * hits * HIDE_SHARE
	return value


#Swallow: {"target", "value"} of the opponent in reach worth most to take off the field, from its threat and HP left;
#value 0 when no opponent can be swallowed.
static func swallow_value(merc: Battler, state: BattleState) -> Dictionary:
	var best: Dictionary = {"target": null, "value": 0.0}
	for t: Battler in state.get_enemies(merc):
		if not SwallowSystem.in_reach(merc, t, state):
			continue
		var value: float = swallow_worth(merc, t, state)
		if best["target"] == null or value > float(best["value"]):
			best = {"target": t, "value": value}
	return best


static func swallow_worth(merc: Battler, target: Battler, state: BattleState) -> float:
	return PerkValuation.threat_of(target, merc, state) * SWALLOW_TURNS + float(target.current_hp) * SWALLOW_HP_SHARE


#True when merc holds an enabled Swallow row and is big enough to swallow target once it is Grappled.
static func could_swallow(merc: Battler, target: Battler) -> bool:
	if merc.action_set == null or int(merc.stats.get("size", 1)) < SwallowSystem.MIN_SWALLOWER_SIZE \
			or int(target.stats.get("size", 1)) > SwallowSystem.MAX_TARGET_SIZE:
		return false
	for a: Variant in merc.action_set.actions:
		if a is ActionData and (a as ActionData).enabled and (a as ActionData).action_name == SwallowSystem.ENGINE_NAME:
			return true
	return false


#True when a lone passing row would add nothing: Hide while Hidden, Charge while Charging, a Noxious Cloud with no enemy
#inside, a Dark Cloud cast from inside darkness, or a status row whose every target holds its non-stacking states or is known
#immune to them.
static func wasted(merc: Battler, action: ActionData, ctx: Dictionary) -> bool:
	var state: BattleState = ctx.get("state") as BattleState
	if not (action is EffectAction) or state == null:
		return false
	var e: EffectAction = action as EffectAction
	if String(e.target_spec.get("pick", "")) == "self" and _inflicts_self(e, ConstStates.HIDDEN):
		return ConstStates.has_state(merc, ConstStates.HIDDEN)
	if e.charge:
		return ConstStates.has_state(merc, ConstStates.CHARGING)
	if not e.zones.is_empty():
		var token: Dictionary = BattleZones.active_token(merc, e.zones)
		match String(token.get("kind", "")):
			BattleZones.NOXIOUS:
				return (cloud_members(merc, token, state)["enemies"] as Array).is_empty()
			BattleZones.DARK:
				return not BattleZones.zones_holding(state, merc, BattleZones.DARK).is_empty()
		return false
	if not e.damage_packets.is_empty():
		return false
	var names: Array[String] = []
	for spec: Dictionary in e.inflicts:
		if String(spec.get("on", "")) != "trade" and String(spec.get("state", "")) != "":
			names.append(String(spec["state"]))
	if names.is_empty():
		return false
	var targets: Array = e.plan(merc, ctx)["targets"]
	if targets.is_empty():
		return false
	for t: Variant in targets:
		if not (t is Battler):
			return false
		for name: String in names:
			if CombatApplicator.known_immune(merc, t as Battler, name, e.action_name):
				continue
			if name in ConstStates.STACKING_STATES or not ConstStates.has_state(t as Battler, name):
				return false
	return true


#True when an ally of merc under half HP stands among the members.
static func holds_weak_ally(merc: Battler, members: Array, state: BattleState) -> bool:
	for m: Variant in members:
		if m is Battler and m != merc and not state.are_opponents(merc, m as Battler) and (m as Battler).hp_ratio() < 0.5:
			return true
	return false


#Member sum and ally harm of one aim's members; "net" is the sum less the harm.
static func _aim_sum(merc: Battler, e: EffectAction, members: Array, state: BattleState) -> Dictionary:
	var out: Dictionary = {"sum": 0.0, "harm": 0.0, "net": 0.0, "members": [], "allies": []}
	var enemies: Array = state.get_enemies(merc)
	for m: Variant in members:
		if not (m is Battler):
			continue
		if enemies.has(m):
			(out["members"] as Array).append(m)
			out["sum"] = float(out["sum"]) + member_value(merc, e, m as Battler, state, true)
		elif m != merc:
			(out["allies"] as Array).append(m)
			out["harm"] = float(out["harm"]) + member_value(merc, e, m as Battler, state, false) * ALLY_WEIGHT
	out["net"] = float(out["sum"]) - float(out["harm"])
	return out


#Creatures inside one aim of the row's shape, measured from the aim cell or the actor's cell.
static func aim_members(merc: Battler, e: EffectAction, state: BattleState, aim: Dictionary) -> Array[Battler]:
	var at: Vector3i = aim.get("cell", state.pos3(merc))
	return TargetSpec.area_members(merc, e.target_spec, state, Vector3(at.x, at.y, 0.0), aim)


#Charge: the best melee follow-up from the stop cell with the amount raised by the Paces run, over the nearest targets.
static func charge_value(merc: Battler, action: EffectAction, state: BattleState) -> Dictionary:
	var best: Dictionary = {"target": null, "value": 0.0}
	if ConstStates.has_state(merc, ConstStates.CHARGING):
		return best
	var pool: Array = _legal_targets(merc, action, state)
	pool.sort_custom(func(a: Battler, b: Battler) -> bool: return state.distance_to(merc, a) < state.distance_to(merc, b))
	var ap_left: int = state.spendable_ap(merc)
	for i: int in mini(pool.size(), TARGET_CAP):
		var t: Battler = pool[i]
		var run: Dictionary = ChargeMover.plan(merc, t, state)
		var cells: Array = run["cells"]
		if int(run["paces"]) < 1 or cells.is_empty():
			continue
		var follow: float = charge_follow(merc, action, t, cells[cells.size() - 1], int(run["paces"]), state)
		var factor: float = clampf(float(ap_left - 1), 0.0, 1.0)
		if factor < 1.0 and follow > 0.0 and holds_reaction_row(merc):
			factor = 1.0
		var value: float = (follow * factor - pool_cost(merc, action)) / 2.0
		if best["target"] == null or value > float(best["value"]):
			best = {"target": t, "value": value}
	return best


#Best melee row value against the target from the stop cell with the amount raised by paces; 0 out of reach.
static func charge_follow(merc: Battler, charge: EffectAction, target: Battler, stop: Vector3i, paces: int,
		state: BattleState) -> float:
	if merc.action_set == null:
		return 0.0
	var gap: int = state.distance_from(stop, 0, target)
	var best: float = 0.0
	var saved: float = _amount_bonus
	_amount_bonus = saved + float(paces)
	clear_cache()
	for a: Variant in merc.action_set.actions:
		if a == charge or not (a is EffectAction) or not is_melee(a) or (a as EffectAction).charge:
			continue
		var limit: int = TargetSpec.limit_of(merc, (a as EffectAction).target_spec)
		if limit >= 0 and gap > limit:
			continue
		best = maxf(best, member_value(merc, a, target, state, true) - pool_cost(merc, a))
	_amount_bonus = saved
	clear_cache()
	return best


#True when the creature holds a reaction row it can swing as an Advantage Attack.
static func holds_reaction_row(merc: Battler) -> bool:
	if merc.action_set == null:
		return false
	for a: Variant in merc.action_set.actions:
		if a is EffectAction and (a as EffectAction).is_reactive:
			return true
	return false


#Gain of trading half the hit for the row's trade riders; >= -TRADE_EPS trades.
static func trade_gain(merc: Battler, action: EffectAction, target: Battler, hit_amount: int, state: BattleState) -> float:
	var landed: int = maxi(0, hit_amount - roundi(PerkValuation.expected_defense(target)))
	var full: int = int(minf(float(landed), pain_cap(target, merc)))
	var half: int = int(minf(float(landed / 2), pain_cap(target, merc)))
	var hp: int = target.current_hp
	var has_state_rider: bool = false
	var worth: float = 0.0
	for spec: Dictionary in action.inflicts:
		if String(spec.get("on", "")) != "trade":
			continue
		var name: String = String(spec.get("state", ""))
		if not RiderChoice.state_rider_ok(merc, target, name):
			continue
		has_state_rider = true
		var base: float = PerkValuation.state_value(name, target, merc, state) * RIDER_SCALE
		if name == ConstStates.DEPOSED:
			base *= 1.0 + DEPOSED_ALLY_STEP * _strikers(merc, target, state)
		if name == ConstStates.GRAPPLED and full < hp:
			base += flee_odds(target, state) * PerkValuation.kill_value(target, state) * FLEE_WEIGHT
		if name == ConstStates.GRAPPLED:
			base += held_follow_up(merc, action, target, state) * HOLD_FACTOR
		worth += base
	var push_kill: bool = false
	for spec: Dictionary in action.pushes:
		if String(spec.get("on", "")) != "trade" or ShoveResolver.is_rooted(target):
			continue
		var paces: int = RiderChoice.push_paces(merc, target, spec)
		if paces < 1:
			continue
		var preview: Dictionary = ShoveResolver.preview_push(merc, target, paces, state)
		worth += PerkValuation.PUSH_VALUE * int(preview.get("paces", 0))
		var fall: float = _push_fall(merc, target, paces, state) if String(preview.get("hazard", "")) == "drop" else 0.0
		worth += fall
		push_kill = push_kill or half + fall >= hp
	last_trade = {"full": full, "half": half, "kill_lost": 0.0, "no_injury": false}
	if has_state_rider and half <= 0 and action.pushes.is_empty():
		last_trade["no_injury"] = true
		return -1.0
	var kill_lost: float = 0.0
	if full >= hp and half < hp and not push_kill:
		kill_lost = PerkValuation.kill_value(target, state)
	last_trade["kill_lost"] = kill_lost
	return worth - float(mini(full, hp) - mini(half, hp)) - kill_lost


#Best value of another payable row that needs the target held by the user; 0 when the creature has none.
static func held_follow_up(merc: Battler, action: EffectAction, target: Battler, state: BattleState) -> float:
	if merc.action_set == null:
		return 0.0
	var best: float = 0.0
	for a: Variant in merc.action_set.actions:
		if a == action or not (a is EffectAction) or not bool((a as EffectAction).target_spec.get("held", false)):
			continue
		if not CombatApplicator.can_pay_ep_mp(merc, (a as EffectAction).ep_cost, (a as EffectAction).mp_cost, "action"):
			continue
		best = maxf(best, member_value(merc, a, target, state, false))
	if could_swallow(merc, target):
		best = maxf(best, swallow_worth(merc, target, state))
	return best


#True when no single Pace step in any direction is open to the battler.
static func boxed_in(merc: Battler, state: BattleState) -> bool:
	var from: Vector2i = state.get_position(merc)
	for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1),
			Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		if int(ShoveResolver.walk_push(state, from, dir, 1, state.get_floor(merc), merc)["paces"]) >= 1:
			return false
	return true


#Fall damage a push leaves the target with: the Paces between its cell and the cell the push ends on.
static func _push_fall(merc: Battler, target: Battler, paces: int, state: BattleState) -> float:
	var from: Vector2i = state.get_position(target)
	var push: Dictionary = ShoveResolver.walk_push(state, from, ShoveResolver._push_dir(state.get_position(merc), from), paces,
		state.get_floor(target), target)
	return maxf(0.0, floorf(state.battlefield.surface_height(from) - state.battlefield.surface_height(push["cell"])))


#Allies able to strike the target before its next turn, the user's spare AP counting as one; 2 at most.
static func _strikers(merc: Battler, target: Battler, state: BattleState) -> int:
	var n: int = 1 if state.spendable_ap(merc) >= 1 else 0
	for b: Battler in state.get_enemies(target):
		if b != merc and not b.is_dead:
			n += 1
	return mini(n, 2)


#Chance the target breaks and runs at its next turn start, read from the flee check it would roll.
static func flee_odds(target: Battler, state: BattleState) -> float:
	if target == null or state == null or not FleeSystem.enabled or not state.flee_enabled or target.is_dead:
		return 0.0
	if FleeSystem.is_fleeing(target):
		return 1.0
	if StateEffects.is_immune(target, ConstStates.TERRIFIED):
		return 0.0
	var swing: float = FleeSystem.swing(target, state)
	var value: float = float(target.stats.get("flee", 0.0)) + swing
	if swing <= 0.0 or value < FleeSystem.gate(target, state):
		return 0.0
	return clampf((value + FleeSystem.spread(target, state)) / 100.0, 0.0, 1.0)


#Components ordered by expected through damage; the second scored against the next best target after a kill.
static func pair(merc: Battler, components: Array, state: BattleState) -> Array:
	var scored: Array = []
	for c: Variant in components:
		var e: EffectAction = c as EffectAction
		if e == null:
			continue
		var best: Dictionary = best_target(merc, e, state)
		if best["target"] == null:
			continue
		scored.append({"action": e, "target": best["target"], "value": float(best["value"]),
			"through": through(merc, e, best["target"] as Battler, state)})
	if scored.size() < 2:
		return []
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["through"]), float(b["through"])):
			return float(a["through"]) > float(b["through"])
		return (a["action"] as ActionData).sheet_index < (b["action"] as ActionData).sheet_index)
	var first: Dictionary = scored[0]
	var second: Dictionary = scored[1]
	var t: Battler = first["target"]
	if float(first["through"]) >= float(t.current_hp):
		var alt: Dictionary = {"target": null, "value": 0.0}
		for row: Array in best_target(merc, second["action"], state)["scores"]:
			if row[0] != t and float(row[1]) > float(alt["value"]):
				alt = {"target": row[0], "value": float(row[1])}
		if alt["target"] != null:
			second["target"] = alt["target"]
			second["value"] = alt["value"]
	EncounterLogger.log_verbose("DECISION [%s] PAIR Multistrike: %s -> %s, %s -> %s value=%.2f" % [merc.merc_name,
		first["action"].action_name, (first["target"] as Battler).merc_name, second["action"].action_name,
		(second["target"] as Battler).merc_name, float(first["value"]) + float(second["value"])])
	return [first, second]


#One-move value of the best melee row against the nearest enemy within HORIZON_MOVES Moves; 0 when it cannot close.
static func advance_value(merc: Battler, state: BattleState, ap_left: int) -> float:
	if ap_left < 1 or PaceBudget.pace_per_move(merc) <= 0:
		return 0.0
	if ShoveResolver.is_rooted(merc) or ConstStates.has_state(merc, ConstStates.GRAPPLED):
		return 0.0
	if state.get_height(merc) >= 1 or boxed_in(merc, state):
		return 0.0
	var reach: int = HORIZON_MOVES * PaceBudget.pace_per_move(merc) + 1
	var best: float = 0.0
	for e: Battler in state.get_enemies(merc):
		if e.is_dead or state.distance_to(merc, e) > reach:
			continue
		for a: Variant in merc.action_set.actions:
			if a is EffectAction and is_melee(a):
				best = maxf(best, member_value(merc, a, e, state, true) - pool_cost(merc, a))
	return best


static func _inflicts_self(action: EffectAction, state_name: String) -> bool:
	for spec: Dictionary in action.inflicts:
		if String(spec.get("state", "")) == state_name:
			return true
	return false


#True when the battler holds a ranged weapon or a ranged row.
static func attacks_at_range(b: Battler) -> bool:
	if b.equipped_weapon != null and b.equipped_weapon.is_ranged:
		return true
	if b.action_set == null:
		return false
	for a: Variant in b.action_set.actions:
		if a is EffectAction and is_ranged(a) and not (a as EffectAction).is_reactive:
			return true
	return false


#Standing enemies that cannot strike the flyer where it is and could once it lands.
static func flight_loss(merc: Battler, state: BattleState) -> float:
	if state.get_height(merc) < 1:
		return 0.0
	var n: int = 0
	for b: Battler in state.get_enemies(merc):
		if not b.is_dead and not attacks_at_range(b):
			n += 1
	return FLIGHT_VALUE * n


#Best member value of any damaging row against an enemy within HORIZON_MOVES Moves; no pool cost.
static func best_attack_value(merc: Battler, state: BattleState) -> float:
	if merc.action_set == null:
		return 0.0
	var reach: int = HORIZON_MOVES * maxi(1, PaceBudget.pace_per_move(merc)) + 1
	var best: float = 0.0
	for e: Battler in state.get_enemies(merc):
		if e.is_dead or state.distance_to(merc, e) > reach:
			continue
		for a: Variant in merc.action_set.actions:
			if a is EffectAction and not (a as EffectAction).damage_packets.is_empty() and not (a as EffectAction).is_reactive:
				best = maxf(best, member_value(merc, a, e, state, false))
	return best


#Most HP one more success adds to one hit of a damaging row on an enemy within HORIZON_MOVES Moves, kills left out.
static func hit_gain(merc: Battler, state: BattleState) -> float:
	if merc.action_set == null:
		return 0.0
	var reach: int = HORIZON_MOVES * maxi(1, PaceBudget.pace_per_move(merc)) + 1
	var best: float = 0.0
	var saved: float = _amount_bonus
	for e: Battler in state.get_enemies(merc):
		if e.is_dead or state.distance_to(merc, e) > reach:
			continue
		for a: Variant in merc.action_set.actions:
			if not (a is EffectAction) or (a as EffectAction).damage_packets.is_empty() or (a as EffectAction).is_reactive:
				continue
			_amount_bonus = saved
			var base: float = float(landing(merc, a, e, state)["taken"])
			_amount_bonus = saved + 1.0
			var raised: float = float(landing(merc, a, e, state)["taken"])
			best = maxf(best, (raised - base) * hit_chance(merc, e, state))
	_amount_bonus = saved
	return best


#Rampage: the gain of 1 more on every hit over this turn and the turns the creature expects to live.
static func rampage_value(merc: Battler, action: EffectAction, state: BattleState, ap: int) -> float:
	if ConstStates.has_state(merc, ConstStates.RAMPAGING) or merc.hp_ratio() > 0.5:
		return 0.0
	var gain: float = hit_gain(merc, state)
	if gain <= 0.0:
		return 0.0
	var incoming: float = 0.0
	for e: Battler in state.get_enemies(merc):
		if not e.is_dead:
			incoming += PerkValuation.threat_of(e, merc, state)
	var turns: int = RAMPAGE_HORIZON_TURNS
	if incoming > 0.0:
		turns = clampi(ceili(float(merc.current_hp) / incoming) - 1, 0, RAMPAGE_HORIZON_TURNS)
	var uses: int = maxi(0, state.spendable_ap(merc) - 1) + turns * merc.max_ap()
	return (gain * uses - pool_cost(merc, action)) / ap


#Shapeshift: form gain and the flee into a harmless form, both only out of every opponent's sight.
static func shift_value(merc: Battler, state: BattleState) -> float:
	var m := merc as Monster
	if m == null or state == null or not ShapeshiftSystem.can_shift(m):
		return 0.0
	if m.shift_round >= 0 and state.round_number - m.shift_round <= SHIFT_GAP_ROUNDS:
		return 0.0
	if ShapeshiftSystem.is_disguised(m) and m.recognized_by.is_empty():
		return 0.0
	var opponents: int = 0
	for e: Battler in state.get_enemies(m):
		if e.is_dead:
			continue
		if PerkValuation.sees_target(e, m, state):
			return 0.0
		opponents += 1
	var into: MonsterDef = ShapeshiftSystem.partner_def(m)
	var now: float = best_attack_value(m, state)
	var value: float = maxf(0.0, form_attack_value(m, into, state) - now) * FORM_HORIZON_TURNS * m.max_ap()
	if now <= MIN_VALUE:
		value += form_advance_value(m, into, state)
	if m.hp_ratio() <= FLEE_HP and into.form_harmless:
		value += DISGUISE_VALUE * opponents
	return value


#Best attack value of the other form, scored on the creature in that form and then put back.
static func form_attack_value(m: Monster, into: MonsterDef, state: BattleState) -> float:
	return _in_form(m, into, func() -> float: return best_attack_value(m, state))


#Advance value of the other form, scored the same way.
static func form_advance_value(m: Monster, into: MonsterDef, state: BattleState) -> float:
	return _in_form(m, into, func() -> float: return advance_value(m, state, state.spendable_ap(m)))


static func _in_form(m: Monster, into: MonsterDef, measure: Callable) -> float:
	var saved: Dictionary = {}
	for field: StringName in ShapeshiftSystem.FORM_FIELDS:
		var v: Variant = m.get(field)
		saved[field] = v.duplicate(true) if v is Dictionary or v is Array else v
	var pools: Array[int] = [m.current_hp, m.current_ep, m.current_mp]
	var true_kind: String = m.true_kind
	ShapeshiftSystem.apply_form(m, into)
	clear_cache()
	var value: float = float(measure.call())
	for field: StringName in saved:
		m.set(field, saved[field])
	m.true_kind = true_kind
	StatCalculator.refresh(m)
	m.current_hp = pools[0]
	m.current_ep = pools[1]
	m.current_mp = pools[2]
	clear_cache()
	return value


#Enemies and allies a cloud from the token would hold now, the user left out; kept for the aim log line.
static var last_cloud: Dictionary = {}


static func cloud_zone(merc: Battler, token: Dictionary, state: BattleState) -> Dictionary:
	var cells: Array[Vector3i] = []
	var points: Array[Vector3] = []
	var fl: int = state.get_floor(merc)
	for c: Vector2i in BattleFootprint.cells(state, merc):
		cells.append(Vector3i(c.x, c.y, fl))
		points.append(BattleFootprint.cell_point(state, merc, c))
	return {"id": -1, "kind": String(token.get("kind", "")), "owner": merc, "source": "", "cells": cells,
		"points": points, "diameter": float(token.get("diameter", 0)), "height": state.body_height(merc),
		"life": String(token.get("life", "")), "expires_round": 0, "born_round": state.round_number,
		"owner_turn_begun": false, "dark_memo": {}}


static func cloud_members(merc: Battler, token: Dictionary, state: BattleState) -> Dictionary:
	var out: Dictionary = {"enemies": [], "allies": []}
	if state == null or merc == null or token.is_empty():
		return out
	var zone: Dictionary = cloud_zone(merc, token, state)
	for b: Battler in state.get_enemies(merc):
		if not b.is_dead and BattleZones.contains(state, zone, b):
			(out["enemies"] as Array).append(b)
	for b: Battler in state.get_allies(merc):
		if b != merc and not b.is_dead and BattleZones.contains(state, zone, b):
			(out["allies"] as Array).append(b)
	return out


#Noxious Cloud: Poisoned and the Toxic point on enemies that fail the resist, less the same on allies inside.
static func noxious_value(merc: Battler, token: Dictionary, state: BattleState) -> float:
	var inside: Dictionary = cloud_members(merc, token, state)
	var enemies: Array = inside["enemies"]
	last_cloud = {"enemies": enemies.size(), "allies": (inside["allies"] as Array).size()}
	if enemies.is_empty():
		return 0.0
	var covered: bool = true
	for b: Battler in enemies:
		if BattleZones.zones_holding(state, b, BattleZones.NOXIOUS).is_empty():
			covered = false
			break
	if covered:
		return 0.0
	var gain: float = 0.0
	for b: Battler in enemies:
		gain += _poison_term(merc, b, state, true) * cloud_checks(merc, b, token, state)
	var harm: float = 0.0
	for b: Battler in inside["allies"]:
		harm += _poison_term(merc, b, state, false) * cloud_checks(merc, b, token, state)
	return gain - ALLY_WEIGHT * harm


#Noxious checks b takes in a cloud cast now: one per turn of b that starts before the cloud ends, in turn order.
#A creature not held leaves after its first check; a Grappled or Deposed one stays for a second in a minute cloud.
static func cloud_checks(merc: Battler, b: Battler, token: Dictionary, state: BattleState) -> int:
	var queue: Array[Battler] = state.turn_queue
	if queue.is_empty():
		return 1
	if not queue.has(b) or b.off_field:
		return 0
	if String(token.get("life", "")) != "minutes":
		return 1
	var turns: int = maxi(0, int(token.get("minutes", 0)) * StateInfliction.ROUNDS_PER_MINUTE - 1)
	if not queue.has(merc) or queue.find(b) > queue.find(merc):
		turns += 1
	var held: bool = ConstStates.has_state(b, ConstStates.GRAPPLED) or ConstStates.has_state(b, ConstStates.DEPOSED)
	return mini(turns, 2 if held else 1)


static func _poison_term(merc: Battler, b: Battler, state: BattleState, enemy: bool) -> float:
	var poison: String = BattleZones.POISON_STATE
	var immune: bool = CombatApplicator.known_immune(merc, b, poison, "cloud") if enemy else StateEffects.is_immune(b, poison)
	var worth: float = 0.0
	if not immune and not ConstStates.has_state(b, poison):
		worth += POISONED_VALUE * clampf(PerkValuation.threat_of(b, merc, state) / 3.0, 0.5, 2.0)
	if not BattleZones.toxic_immune(b):
		worth += 1.0
	var fail: float = 1.0 - StateInfliction.resist_chance(b, BattleZones.poison_resist(), poison)
	return fail * worth


static func _body(state: BattleState, b: Battler) -> Vector3:
	return BattleFootprint.cell_point(state, b, state.get_position(b))


#True when every sight line from viewer to the battlers in others is dark.
static func _all_dark(state: BattleState, viewer: Battler, others: Array) -> bool:
	for o: Battler in others:
		if not o.is_dead and o != viewer and not BattleZones.line_dark(state, _body(state, viewer), _body(state, o)):
			return false
	return true


#Dark Cloud: threat of ranged enemies left blind to the user's side, less allies left blind to every enemy.
#A user without Blindsight weighs only its own cover and counts itself blinded when it owns ranged rows.
static func dark_value(merc: Battler, token: Dictionary, state: BattleState) -> float:
	last_cloud = {"enemies": 0, "allies": 0}
	if state == null or state.battlefield == null or token.is_empty():
		return 0.0
	if not BattleZones.zones_holding(state, merc, BattleZones.DARK).is_empty():
		return 0.0
	var sighted: bool = StateEffects.blindsight_range(merc) > 0
	var side: Array = state.get_allies(merc) if sighted else [merc]
	if not side.has(merc):
		side.append(merc)
	var enemies: Array = []
	for e: Battler in state.get_enemies(merc):
		if not e.is_dead:
			enemies.append(e)
	if enemies.is_empty():
		return 0.0
	var zone: Dictionary = cloud_zone(merc, token, state)
	state.zones.append(zone)
	state.dark_zone_count += 1
	var gain: float = 0.0
	for e: Battler in enemies:
		if attacks_at_range(e) and _all_dark(state, e, side):
			gain += PerkValuation.threat_of(e, merc, state)
			last_cloud["enemies"] = int(last_cloud["enemies"]) + 1
	var harm: float = 0.0
	var first: Battler = enemies[0]
	for a: Battler in state.get_allies(merc):
		if a.is_dead or (a == merc and sighted) or StateEffects.blindsight_range(a) > 0 or not attacks_at_range(a):
			continue
		if _all_dark(state, a, enemies):
			harm += PerkValuation.threat_of(a, first, state)
			last_cloud["allies"] = int(last_cloud["allies"]) + 1
	state.zones.erase(zone)
	state.dark_zone_count -= 1
	return DARK_FACTOR * gain - ALLY_WEIGHT * DARK_FACTOR * harm


static func _log_aim(merc: Battler, action: ActionData, enemies: int, allies: int, value: float, cell: Vector2i) -> void:
	EncounterLogger.log_verbose("DECISION [%s] AIM %s: enemies=%d allies=%d value=%.2f cell=%d,%d" % [merc.merc_name,
		action.action_name, enemies, allies, value, cell.x, cell.y])
