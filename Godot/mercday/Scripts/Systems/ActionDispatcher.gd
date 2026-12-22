class_name ActionDispatcher

const INJECTION_POINTS: Dictionary = {
	40: "pre_move",
	60: "pre_aim",
}

const TIER_SNAP_GATES: Dictionary = {
	60: {"has_valid_target": true},
}

const HOLDBACK_ROWS: Array[String] = ["hold_watch", "screen", "hold_back"]
#Walk cells a retreat cell needs beside it to count as leading on.
const RETREAT_EXITS: int = 2

#Action effects that keep their preference while 2 or more enemies stand adjacent.
const AOE_EFFECTS: Array[String] = ["attack_all_adjacent_max_1", "direct_1_all", "attack_up_to_3"]


#The grappler holds the target with a drawn whip: Whip Choke perk, Size 5 or less, still within reach.
static func is_whip_grappler(grappler: Battler, target: Battler, state: BattleState) -> bool:
	if grappler == null or target == null:
		return false
	if not BattleState._is_alive(grappler) or not BattleState._is_alive(target):
		return false
	if ConstStates.get_source(target, ConstStates.GRAPPLED) != grappler:
		return false
	var weapon: WeaponData = grappler.equipped_weapon
	if weapon == null or not grappler.weapon_drawn:
		return false
	if weapon.weapon_type.get_slice(" (", 0).strip_edges() != "Whip":
		return false
	if not WeaponArmorPerkLibrary.has_weapon_perk_prefix(grappler, "on_grapple:"):
		return false
	if int(target.stats.get("size", 1)) > 5:
		return false
	return state.distance_to(grappler, target) <= maxi(1, WeaponArmorPerkLibrary.get_effective_melee_range(grappler))


#Whip Choke: one AP left at the end of the turn buys 1 Direct damage to one whip-grappled enemy.
static func do_whip_choke_ap_spend(merc: Battler, state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	if not state.can_afford(merc, 1) or StateEffects.is_blocked(merc, "spend:ap"):
		return lines
	var whip_target: Battler = null
	for enemy: Battler in state.get_enemies(merc):
		if is_whip_grappler(merc, enemy, state):
			whip_target = enemy
			break
	if whip_target == null:
		return lines
	state.spend_ap(merc, 1)
	lines.append_array(CombatApplicator.apply_damage(merc, whip_target, 1, "Direct", state))
	lines.append("  %s tightens the whip choke for 1 Direct damage!" % BattleState.colored_name(merc, state))
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("WHIP CHOKE: %s spends 1 AP on %s" % [
			merc.merc_name, whip_target.merc_name])
	return lines


#Lowest AP cost any action could still charge this merc; 0 when nothing in reach costs AP.
static func cheapest_action_cost(merc: Battler, state: BattleState) -> int:
	var cheapest := 0
	if merc.action_set != null:
		for action: ActionData in merc.action_set.actions:
			if not action.enabled or action.is_reactive:
				continue
			var base_cost := action.base_ap()
			if base_cost <= 0:
				continue
			var cost := state.move_cost(merc, action.action_name, base_cost) if action.ap_cost_mode == "move_base" \
				else state.get_cost(merc, action.action_name, base_cost)
			#Paces still in the pool buy a walk for nothing, so nothing is unaffordable yet.
			if action.ap_cost_mode == "move_base" and cost <= 0:
				return 0
			if cost > 0 and (cheapest == 0 or cost < cheapest):
				cheapest = cost
	for perk: TraitData in WeaponArmorPerkLibrary.get_weapon_actions(merc):
		var perk_dsl := WeaponArmorPerkLibrary.action_dsl(perk)
		if not perk_dsl.begins_with("action:"):
			continue
		var parts := perk_dsl.split(":")
		var perk_cost := int(parts[1]) if parts.size() > 1 else 0
		if perk_cost > 0 and (cheapest == 0 or perk_cost < cheapest):
			cheapest = perk_cost
	return cheapest


#Every action row of the held weapon is scored; the best feasible one comes back with its score.
#can_attack false means no plain attack is open this turn, so one wile target is enough.
static func choose_perk_action(merc: Battler, target: Battler, state: BattleState,
		can_attack: bool = true) -> Dictionary:
	var best: Dictionary = {}
	var best_is_aoe := false
	var adj_enemy_count := CombatApplicator.get_enemies_within(merc, 1, state).size()
	var candidates: Array[TraitData] = WeaponArmorPerkLibrary.get_weapon_actions(merc)
	candidates.append_array(_holstered_draw_actions(merc))
	for perk: TraitData in candidates:
		var dsl := WeaponArmorPerkLibrary.action_dsl(perk)
		if dsl == "" or not dsl.begins_with("action:"):
			continue
		var info := PerkValuation.parse_action(perk)
		if dsl.contains("wile_check:"):
			if not _wile_action_ready(merc, perk, PerkActionExecutor.wile_spec(info["parts"] as PackedStringArray),
					int(info["ap"]), state, 2 if can_attack else 1):
				continue
		var scored := PerkValuation.action_score(merc, perk, target, state)
		if not bool(scored["ok"]):
			continue
		var is_aoe: bool = str(info["effect"]) in AOE_EFFECTS
		var take := best.is_empty()
		if not take:
			if is_aoe and not best_is_aoe and adj_enemy_count >= 2:
				take = true
			elif not (best_is_aoe and not is_aoe and adj_enemy_count >= 2):
				take = float(scored["score_per_ap"]) > float(best["score_per_ap"])
		if take:
			best = scored
			best_is_aoe = is_aoe
	if not best.is_empty() and EncounterLogger.is_active():
		EncounterLogger.log_verbose("PERK ACTION: %s %s score=%.2f per_ap=%.2f ap=%d" % [
			merc.merc_name, WeaponArmorPerkLibrary.perk_display_name(best["perk"] as TraitData), float(best["score"]),
			float(best["score_per_ap"]), int(best["ap"])])
	return best


#Action perks a holstered weapon can still start: the ones that draw as part of the action.
static func _holstered_draw_actions(merc: Battler) -> Array[TraitData]:
	var result: Array[TraitData] = []
	var weapon: WeaponData = merc.equipped_weapon
	if weapon == null or merc.weapon_drawn or weapon.is_virtual or weapon.weapon_type == "":
		return result
	var key: String = WeaponArmorPerkLibrary.weapon_type_key(weapon)
	for perk: TraitData in WeaponArmorPerkLibrary.owned_for_key(merc.weapon_perks, key):
		var draw_dsl := WeaponArmorPerkLibrary.action_dsl(perk)
		if draw_dsl.begins_with("action:") and draw_dsl.contains(":on_draw:"):
			result.append(perk)
	return result


#What a wile action needs past its AP: the once-per-combat mark, ammo, a payable draw and targets.
static func _wile_action_ready(merc: Battler, perk: TraitData, spec: Dictionary,
		ap_cost: int, state: BattleState, min_targets: int) -> bool:
	if int(spec["radius"]) <= 0 or int(spec["trial"]) <= 0 or str(spec["duration"]) == "":
		return false
	if bool(spec["once"]) and bool(merc.active_states.get(PerkActionExecutor.perk_used_key(perk), false)):
		return false
	if bool(spec["spend_ammo"]) and PerkActionExecutor.bully_bullets(merc.ammo_loaded, 1) < 5:
		return false
	var extra_ap := 0
	if bool(spec["on_draw"]) and not merc.weapon_drawn:
		if merc.equipped_weapon == null:
			return false
		var swap := WeaponActionExecutor.get_swap_cost(merc, merc.equipped_weapon, state)
		if swap < 0:
			return false
		extra_ap = swap
	if not state.can_afford(merc, ap_cost + extra_ap):
		return false
	return PerkActionExecutor.wile_targets(merc, spec, state).size() >= min_targets


static func build_decision_snapshot(
		merc: Battler,
		enemies: Array[Battler],
		valid_targets: Array,
		state: BattleState,
		ctx: Dictionary) -> Dictionary:
	var weapon := merc.equipped_weapon
	var weapon_drawn := weapon != null and merc.weapon_drawn
	var ranged_enemy := not CoverSearch.ranged_enemies(enemies).is_empty()
	var enemy_adjacent := false
	if state.battlefield != null:
		for e: Battler in enemies:
			if BattleState._is_alive(e) and state.distance_to(merc, e) <= 1:
				enemy_adjacent = true
				break
	var max_hp: int = merc.stats.get("maximum_hit_points", 10)
	return {
		"weapon_drawn": weapon_drawn,
		"weapon_is_ranged": weapon != null and merc.weapon_drawn and weapon.is_ranged,
		"has_ammo": merc.ammo_loaded > 0,
		"has_valid_target": not valid_targets.is_empty(),
		"ranged_enemy_present": ranged_enemy,
		"enemy_adjacent": enemy_adjacent,
		"movement_blocked": ctx.get("movement_blocked", false),
		"hp_below_half": merc.current_hp <= max_hp * 0.5,
		"seeking_mode": ctx.get("seeking_mode", false),
		"holds_grapple": holds_grapple(merc, enemies),
		"airborne": merc.is_flying(),
		"has_form_alt": false,
	}


#True when a living enemy is Grappled with the merc as its source.
static func holds_grapple(merc: Battler, enemies: Array[Battler]) -> bool:
	for e: Battler in enemies:
		if BattleState._is_alive(e) and ConstStates.get_source(e, ConstStates.GRAPPLED) == merc:
			return true
	return false


static func snap_passes(snap: Dictionary, requirements: Dictionary) -> bool:
	for key: String in requirements:
		if snap.get(key) != requirements[key]:
			return false
	return true


#The reload injection for an empty chamber, or a loaded one when chamber_empty is false; {} when the merc should not reload.
static func _reload_injection(merc: Battler, enemies: Array[Battler],
		valid_targets: Array[Battler], state: BattleState, note: String, chamber_empty: bool = true) -> Dictionary:
	var ammo_gate: bool = merc.ammo_loaded == 0 if chamber_empty else merc.ammo_loaded > 0
	if not ammo_gate or not ReloadDecision.should_reload(merc, enemies, valid_targets, state):
		return {}
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("INJECTED [reload]: %s (%s)" % [merc.merc_name, note])
	return {"type": "reload", "action_name": "reload", "target": null}


static func _run_pre_move_injection(
		merc: Battler,
		enemies: Array[Battler],
		valid_targets: Array[Battler],
		state: BattleState,
		movement_blocked: bool,
		weapon_action_taken: bool,
		desperate: bool) -> Dictionary:
	var reload_inj := _reload_injection(merc, enemies, valid_targets, state, "chamber empty, pre-40")
	if not reload_inj.is_empty():
		return reload_inj
	if not weapon_action_taken:
		var wp := WeaponSwapDecider.decide_action(merc, enemies, state, AutoBattle.ATTACK_BASE_AP, movement_blocked)
		if wp["type"] != "none":
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("INJECTED [%s]: %s (weapon action, pre-40)" % [
					str(wp.get("action_name", wp["type"])), merc.merc_name])
			return wp
		var pu := PickupDecision.decide_pickup_action(merc, enemies, state, AutoBattle.ATTACK_BASE_AP, AutoBattle.MOVE_BASE_AP)
		if pu["type"] != "none":
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("INJECTED [%s]: %s -> %s" % [
					pu["action_name"], merc.merc_name,
					str(pu.get("weapon_pos", pu.get("weapon_entry", {}).get("weapon", "")))])
			return pu
	if not movement_blocked and not desperate and state.battlefield != null and valid_targets.is_empty() \
			and PickupDecision.wields_pickups(merc):
		var bfw := BreakForWeaponDecision.decide_break_for_weapon(
				merc, enemies, state, AutoBattle.ATTACK_BASE_AP, AutoBattle.MOVE_BASE_AP)
		if bfw["type"] != "none":
			return bfw
	return {"type": "none"}


static func _run_pre_aim_injection(
		merc: Battler,
		enemies: Array[Battler],
		valid_targets: Array[Battler],
		state: BattleState) -> Dictionary:
	var inj := _reload_injection(merc, enemies, valid_targets, state, "pre-attack tactical", false)
	return {"type": "none"} if inj.is_empty() else inj


#Each refused draw raises urgency; the bonus lifts Draw over its threshold and ahead of movement.
static func _draw_urgency_bonus(merc: Battler) -> float:
	var urgency := WeaponActionExecutor.get_draw_urgency(merc)
	if urgency <= 0:
		return 0.0
	var bonus := minf(0.25 * float(urgency), 1.0)
	if EncounterLogger.is_active() and not bool(merc.active_states.get("draw_priority_turn", false)):
		merc.active_states["draw_priority_turn"] = true
		EncounterLogger.log_verbose("DRAW PRIORITY: %s urgency=%d bonus=%.2f" % [merc.merc_name, urgency, bonus])
	return bonus


#True when the merc has stopped making progress, stands alone, or has gone five turns with no target.
static func is_desperate(merc: Battler, state: BattleState) -> bool:
	return (state.no_progress_rounds.get(merc, 0) as int) >= 2 \
			or state.get_allies(merc).is_empty() \
			or (state.no_target_turns.get(merc, 0) as int) >= 5


#Logs the first turn a merc turns desperate and clears the marker once it recovers.
static func _log_escalation(merc: Battler, state: BattleState, desperate: bool) -> void:
	if desperate and EncounterLogger.is_active():
		if not merc.active_states.get("_esc_logged", false):
			merc.active_states["_esc_logged"] = true
			var stuck_rounds := (state.no_progress_rounds.get(merc, 0) as int)
			var reason: String
			if stuck_rounds >= 2:
				reason = "stuck %d rounds" % stuck_rounds
			elif state.get_allies(merc).is_empty():
				reason = "last remaining"
			else:
				reason = "no targets %d turns" % (state.no_target_turns.get(merc, 0) as int)
			EncounterLogger.log_verbose("[escalation] %s - %s" % [merc.merc_name, reason])
	elif merc.active_states.has("_esc_logged"):
		merc.active_states.erase("_esc_logged")


#A desperate merc skips seek_cover unless its drawn ranged weapon has no usable shot.
static func _seek_cover_suppressed(merc: Battler) -> bool:
	var eq := merc.equipped_weapon
	var weapon_ok := not (merc.weapon_drawn and WeaponEvaluator.drawn_ranged_useless(merc, eq, true))
	if weapon_ok and EncounterLogger.is_active():
		EncounterLogger.log_verbose("    seek_cover suppressed by escalation")
	return weapon_ok


#Scores one action with its draw bonus; the verbose path also logs the score and every facet.
static func _action_passes(action: ActionData, merc: Battler, ctx: Dictionary, bonus: float) -> bool:
	var score: float
	var passed: bool
	if EncounterLogger.is_active():
		var verbose: Dictionary = action.decision.evaluate_verbose(merc, ctx)
		score = minf(float(verbose["score"]) + bonus, 1.0)
		passed = bool(verbose["passed"]) or bonus > 0.0
		EncounterLogger.log_verbose("DECISION [%s]: score=%.2f threshold=%.2f -> %s" % [
			action.action_name, score, action.decision.threshold,
			"PASS" if passed and score >= action.decision.threshold else "fail"])
		for fd: Dictionary in verbose["facets"]:
			var weight_str := "req" if fd["required"] else "w=%.1f" % fd["weight"]
			var score_str := "skipped" if fd.get("skipped", false) else "%.2f" % fd["score"]
			EncounterLogger.log_verbose("    %s [%s]: %s" % [fd["name"], weight_str, score_str])
	else:
		var plain: Dictionary = action.decision.run_plain(merc, ctx)
		score = minf(float(plain["score"]) + bonus, 1.0)
		passed = bool(plain["passed"]) or bonus > 0.0
	return passed and score >= action.decision.threshold


#The move or pass a hold-back row picks from its scored cell; empty when the row has no cell to offer.
static func _holdback_decision(merc: Battler, action: ActionData, ctx: Dictionary) -> Dictionary:
	var state: BattleState = ctx["state"]
	var pick: Dictionary
	match action.action_name:
		"hold_watch":
			pick = HoldbackScore.best_watch(merc, state)
		"screen":
			pick = HoldbackScore.best_screen(merc, state)
		_:
			pick = HoldbackScore.best_holdback(merc, state)
	if not pick.has("cell"):
		return {}
	var cell: Vector3i = pick["cell"]
	if cell == state.pos3(merc):
		return {"type": "pass", "action_name": action.action_name, "target": null}
	var attack_ap: int = state.get_cost(merc, "Attack", AutoBattle.ATTACK_BASE_AP)
	var plan: Dictionary = PaceBudget.turn_paces(merc, state, attack_ap)
	return {"type": "move", "action_name": "Move Close", "goal_cell": cell, "watch": true, "target": null,
		"flank_ally": null, "moves_allowed": maxi(1, int(plan["moves"])), "reserve_ap": attack_ap}


static func choose_from_action_set(
		merc: Battler,
		enemies: Array[Battler],
		valid_targets: Array[Battler],
		allies: Array[Battler],
		current_target: Battler,
		state: BattleState,
		movement_blocked: bool,
		weapon_action_taken: bool = false,
		has_moved: bool = false,
		seeking_failed: bool = false,
		blocked_targets: Dictionary = {}) -> Dictionary:
	if merc.action_set == null:
		merc.action_set = ActionSheet.default_set()
	if merc is Monster:
		DiveLanding.take_off(merc, state)

	var ctx := {
		"enemies": enemies, "allies": allies, "valid_targets": valid_targets,
		"state": state, "current_target": current_target,
		"movement_blocked": movement_blocked, "has_moved": has_moved,
		"seeking_mode": (state.no_target_turns.get(merc, 0) as int) >= 1,
		"seeking_failed": seeking_failed,
		"blocked_targets": blocked_targets,
		"attack_base_ap": AutoBattle.ATTACK_BASE_AP, "move_base_ap": AutoBattle.MOVE_BASE_AP
	}
	var snap := build_decision_snapshot(merc, enemies, valid_targets, state, ctx)

	var reload_now := _reload_injection(merc, enemies, valid_targets, state, "chamber empty")
	if not reload_now.is_empty():
		return reload_now

	var repair_now := ReloadDecision.decide_repair_action(merc, enemies, state)
	if repair_now["type"] != "none":
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("INJECTED [repair]: %s (snapped bowstring)" % merc.merc_name)
		return repair_now

	if valid_targets.is_empty() and not CaveInSystem.dig_target(merc, state).is_empty() \
			and state.can_afford(merc, state.get_cost(merc, "attack_obstacle", AutoBattle.ATTACK_BASE_AP)):
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("DIG: %s beside a buried ally" % merc.merc_name)
		return {"type": "special", "action_name": "attack_obstacle", "target": null}

	var _is_desperate := is_desperate(merc, state)
	_log_escalation(merc, state, _is_desperate)
	if _is_desperate and movement_blocked:
		var _obs_result := ObstacleDecision.decide_obstacle_or_flank(merc, enemies, valid_targets, state, movement_blocked)
		if _obs_result.get("type", "") == "attack" and merc is Monster:
			var row_pick := creature_attack(merc, _obs_result.get("target") as Battler, ctx)
			if not row_pick.is_empty():
				_obs_result = row_pick
		if EncounterLogger.is_active():
			var _obs_type: String = _obs_result.get("type", "pass")
			if _obs_type != "pass":
				EncounterLogger.log_verbose("    obstacle/flank: %s selected" % _obs_result.get("action_name", _obs_type))
			else:
				EncounterLogger.log_verbose("    obstacle/flank: no valid target found")
		if _obs_result.get("type", "pass") != "pass":
			return _obs_result

	var sorted_actions: Array = merc.action_set.actions.duplicate()
	sorted_actions.sort_custom(func(a: ActionData, b: ActionData) -> bool: return a.priority < b.priority)

	var draw_bonus := _draw_urgency_bonus(merc)
	if draw_bonus > 0.0:
		for i: int in range(sorted_actions.size()):
			var da: ActionData = sorted_actions[i]
			if da.action_name == "Draw" and not da.is_reactive:
				sorted_actions.remove_at(i)
				sorted_actions.push_front(da)
				break

	var affordable_actions: Array = sorted_actions.filter(
		func(a: ActionData) -> bool: return a.can_execute(merc, ctx))
	if affordable_actions.is_empty():
		return {"type": "pass", "action_name": "", "target": null}

	var injected: Dictionary = {}
	var tier_blocked: Dictionary = {}

	var creature_skip: int = -1
	for action: ActionData in sorted_actions:
		if action.priority == creature_skip:
			continue
		if action.is_reactive:
			continue
		if not action.snap_require.is_empty() and not snap_passes(snap, action.snap_require):
			continue

		var action_tier_blocked := false
		for gate_priority: int in TIER_SNAP_GATES:
			if action.priority >= gate_priority:
				if not tier_blocked.has(gate_priority):
					tier_blocked[gate_priority] = not snap_passes(snap, TIER_SNAP_GATES[gate_priority])
				if tier_blocked[gate_priority]:
					action_tier_blocked = true
					break
		if action_tier_blocked:
			continue

		if _is_desperate and action.action_name == "seek_cover" and _seek_cover_suppressed(merc):
			continue
		if action.action_name == SwallowSystem.ENGINE_NAME and SwallowSystem.target_in_reach(merc, state) == null:
			continue

		for inj_priority: int in INJECTION_POINTS:
			if action.priority >= inj_priority and not injected.has(inj_priority):
				injected[inj_priority] = true
				var inj_result: Dictionary
				if INJECTION_POINTS[inj_priority] == "pre_move":
					inj_result = _run_pre_move_injection(
						merc, enemies, valid_targets, state,
						movement_blocked, weapon_action_taken, _is_desperate)
				else:
					inj_result = _run_pre_aim_injection(merc, enemies, valid_targets, state)
				if inj_result["type"] != "none":
					return inj_result

		var bonus: float = draw_bonus if action.action_name == "Draw" else 0.0
		if action.can_execute(merc, ctx):
			if _action_passes(action, merc, ctx, bonus):
				if action.action_name == "attack_obstacle":
					return ObstacleDecision.decide_obstacle_or_flank(merc, enemies, valid_targets, state, movement_blocked)
				if action.action_name == "aid_ally":
					var aid := StateReliefEvaluator.aid_decision(merc, ctx)
					if str(aid.get("type", "none")) == "none":
						continue
					return aid
				if HOLDBACK_ROWS.has(action.action_name):
					var hold := _holdback_decision(merc, action, ctx)
					if hold.is_empty():
						continue
					return hold
				if merc is Monster and _creature_row(merc, action, state):
					var pick := _creature_pick(merc, action, sorted_actions, ctx)
					if pick.is_empty():
						creature_skip = action.priority
						continue
					ctx["current_target"] = pick["target"]
					return (pick["action"] as ActionData).to_decision_dict(merc, ctx)
				return action.to_decision_dict(merc, ctx)

	var fallback := _fallback_spend_ap(merc, enemies, valid_targets, state, movement_blocked)
	if fallback["type"] != "none":
		return fallback
	return {"type": "pass", "action_name": "", "target": null}


#No action passed and the merc cannot attack: retreat from the nearest enemy when hurt, close in when not.
#A Monster's passing effect and multi rows of one priority, scored by CreatureChoice; a lone row that adds nothing is
#skipped, and a lone row in reach is not traded for an advance.
static func _creature_pick(merc: Battler, first: ActionData, rows: Array, ctx: Dictionary) -> Dictionary:
	var passing: Array = [first]
	for a: ActionData in rows:
		if a == first or a.priority != first.priority or a.is_reactive:
			continue
		if not _creature_row(merc, a, ctx.get("state") as BattleState):
			continue
		if a.can_execute(merc, ctx) and _action_passes(a, merc, ctx, 0.0):
			passing.append(a)
	var lone: bool = passing.size() == 1
	if lone and CreatureValue.wasted(merc, first, ctx):
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("DECISION [%s] SKIP %s: adds nothing" % [merc.merc_name, first.action_name])
		return {}
	var pick: Dictionary = CreatureChoice.pick(merc, passing, ctx, ctx.get("state") as BattleState, not lone)
	if lone and not pick.is_empty() and pick["target"] == null:
		pick["target"] = ctx.get("current_target")
	return pick


#Decision of the best creature row able to strike the target where the creature stands, or {} when none can.
static func creature_attack(merc: Battler, target: Battler, ctx: Dictionary) -> Dictionary:
	var state: BattleState = ctx.get("state") as BattleState
	if merc.action_set == null or target == null or state == null:
		return {}
	var rows: Array = []
	for a: ActionData in merc.action_set.actions:
		if a.is_reactive or not _creature_row(merc, a, state) or not a.can_execute(merc, ctx):
			continue
		if a is MultiAction or CreatureValue.can_hit(merc, a, target, state):
			rows.append(a)
	if rows.is_empty():
		return {}
	ctx["current_target"] = target
	var pick: Dictionary = CreatureChoice.pick(merc, rows, ctx, state)
	if pick.is_empty():
		return {}
	ctx["current_target"] = pick["target"] if pick["target"] != null else target
	return (pick["action"] as ActionData).to_decision_dict(merc, ctx)


#A row CreatureChoice scores: an effect or multi row, or Swallow while a target in reach can be swallowed.
static func _creature_row(merc: Battler, a: ActionData, state: BattleState) -> bool:
	if a is EffectAction or a is MultiAction:
		return true
	return a.action_name == SwallowSystem.ENGINE_NAME and SwallowSystem.target_in_reach(merc, state) != null


static func _fallback_spend_ap(
		merc: Battler,
		enemies: Array[Battler],
		valid_targets: Array[Battler],
		state: BattleState,
		movement_blocked: bool) -> Dictionary:
	if not valid_targets.is_empty() or enemies.is_empty():
		return {"type": "none"}
	if movement_blocked or state.battlefield == null:
		return {"type": "none"}
	if ConstStates.has_state(merc, ConstStates.GRAPPLED):
		return {"type": "none"}
	var hurt := MovementDecider.is_in_danger(merc)
	var action_name := "Move Far" if hurt else "Move Close"
	if not hurt and ConstStates.has_state(merc, ConstStates.TERRIFIED):
		action_name = "Move Far"
		hurt = true
	if not state.can_afford(merc, state.move_cost(merc, action_name, AutoBattle.MOVE_BASE_AP)):
		return {"type": "none"}
	#The slot a walk would spend belongs to the climb or leap the route already planned.
	if MovementArms.move_yields(merc, state, action_name):
		return {"type": "none"}
	var nearest := MovementDecider.closest_enemy(merc, enemies, state)
	if nearest == null:
		return {"type": "none"}
	#A hurt merc with no retreat that gains distance and leads on closes in instead of banking its AP; a creature holds.
	#The merc plans that walk as a plain approach, so it never heads for a blind shooter's sight cell.
	var plan_name := action_name
	var retreat: Vector3i = PathTargeter.NO_CELL
	if action_name == "Move Far" and not ConstStates.has_state(merc, ConstStates.TERRIFIED):
		retreat = _retreat_cell(merc, nearest, enemies, state)
		if retreat == PathTargeter.NO_CELL:
			if merc is Monster:
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("AP FALLBACK: %s holds, no retreat leads on" % merc.merc_name)
				return {"type": "none"}
			action_name = "Move Close"
			plan_name = ""
			if not state.can_afford(merc, state.move_cost(merc, action_name, AutoBattle.MOVE_BASE_AP)):
				return {"type": "none"}
	var plan: Dictionary = MovementDecider.plan_moves(merc, enemies, state, plan_name, nearest)
	var goal: Vector3i = plan["goal_cell"]
	if merc is Monster and retreat != PathTargeter.NO_CELL:
		goal = retreat
	if action_name == "Move Close" and goal == PathTargeter.NO_CELL:
		var pick := _approach_pick(merc, enemies, state, nearest)
		if pick.is_empty():
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("AP FALLBACK: %s holds, no walk brings it nearer an enemy" % merc.merc_name)
			return {"type": "none"}
		nearest = pick["target"]
		goal = pick["goal"]
	if EncounterLogger.is_active():
		var max_hp: float = maxf(1.0, float(merc.stats.get("maximum_hit_points", 1)))
		EncounterLogger.log_verbose("AP FALLBACK: %s cannot attack, %s %s (hp=%.0f%% ap=%d)" % [
			merc.merc_name, action_name, nearest.merc_name,
			100.0 * float(maxi(0, merc.current_hp)) / max_hp, state.spendable_ap(merc)])
	var out := {"type": "move", "action_name": action_name, "target": nearest, "flank_ally": null,
		"moves_allowed": int(plan["moves_allowed"]), "reserve_ap": int(plan["reserve_ap"])}
	if goal != PathTargeter.NO_CELL:
		out["goal_cell"] = goal
	return out


#The enemy a fallback Move Close heads for, nearest first: one whose approach cell puts it in melee reach (any approach
#cell for a shooter), else the first approach cell that is not the mover's own, else a cell nearer the nearest enemy.
#{} when no walk gets nearer. A NO_CELL goal leaves the walk to settle its own goal.
static func _approach_pick(merc: Battler, enemies: Array[Battler], state: BattleState, nearest: Battler) -> Dictionary:
	var here := state.pos3(merc)
	var ordered: Array[Battler] = []
	for e: Battler in enemies:
		if e != nearest and not e.is_dead:
			ordered.append(e)
	ordered.sort_custom(func(a: Battler, b: Battler) -> bool:
		return state.distance_to(merc, a) < state.distance_to(merc, b))
	ordered.push_front(nearest)
	var melee := MoveBlocks._melee_only(merc)
	var reach := WeaponArmorPerkLibrary.melee_reach(merc)
	var nearer: Dictionary = {}
	for enemy: Battler in ordered:
		var goal := MoveGoal.compute_move_position(merc, enemy, "Move Close", state, null, -1, enemies)
		var blocked: Dictionary = state.movement_blocked.get(merc, {}) as Dictionary
		if goal == PathTargeter.NO_CELL or int(blocked.get(enemy, -1)) == state.round_number:
			continue
		var pick := {"target": enemy, "goal": PathTargeter.NO_CELL if enemy == nearest else goal}
		if goal == here:
			#A flyer already in place may still rise to see its target or to bring it into reach.
			if enemy == nearest and merc.is_flying() and (not bool(LineOfSight.check_from(
					state, here, state.get_height(merc), merc.unit_size(), enemy)["visible"])
					or FlyAltitude.reach_goal(merc, state, state.battlefield, here, state.get_height(merc), enemy) >= 0):
				return pick
			continue
		if not melee or state.distance_from(goal, 0, enemy) <= reach:
			return pick
		if nearer.is_empty():
			nearer = {"target": enemy, "goal": goal}
	if not nearer.is_empty():
		PathTargeter._set_goal(merc, nearer["target"] as Battler, nearer["goal"] as Vector3i, state)
		return nearer
	var gap := PathTargeter.nearest_gap_cell(merc, nearest, state, ReachCache.reachable_for(merc, state))
	if gap == PathTargeter.NO_CELL:
		return {}
	return {"target": nearest, "goal": PathTargeter._set_goal(merc, nearest, gap, state)}


#The retreat cell when it is reachable, farther from the nearest enemy than the current cell and not a nook; else NO_CELL.
static func _retreat_cell(merc: Battler, nearest: Battler, enemies: Array[Battler],
		state: BattleState) -> Vector3i:
	var had_goal: bool = state.move_goals.has(merc)
	var prior_goal: Variant = state.move_goals.get(merc)
	var cell: Vector3i = PathTargeter.best_retreat_cell(merc, enemies, state, nearest)
	if had_goal:
		state.move_goals[merc] = prior_goal
	else:
		state.move_goals.erase(merc)
	var reach: Dictionary = ReachCache.reachable_for(merc, state)
	if cell == PathTargeter.NO_CELL or not reach.has(cell):
		return PathTargeter.NO_CELL
	var from: Vector2i = state.get_position(merc)
	var foe: Vector2i = state.get_position(nearest)
	var gap_here: int = maxi(absi(from.x - foe.x), absi(from.y - foe.y))
	var gap_there: int = maxi(absi(cell.x - foe.x), absi(cell.y - foe.y))
	if gap_there <= gap_here or not _has_way_on(cell, reach):
		return PathTargeter.NO_CELL
	return cell


#True when the reach flood holds RETREAT_EXITS walk cells beside cell, so a mover there is not shut in a nook.
static func _has_way_on(cell: Vector3i, reach: Dictionary) -> bool:
	var exits: int = 0
	for key: Variant in reach.keys():
		if not (key is Vector3i) or key == cell or int(reach[key]) >= PathTargeter.JUMP_COST_OFFSET:
			continue
		var k: Vector3i = key
		if absi(k.x - cell.x) <= 1 and absi(k.y - cell.y) <= 1 and absi(k.z - cell.z) <= 1:
			exits += 1
			if exits >= RETREAT_EXITS:
				return true
	return false
