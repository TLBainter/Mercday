class_name SpecialActionSystem


static func execute(action: Dictionary, merc: Battler, state: BattleState, ctx: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var action_name: String = action.get("action_name", "")
	var enhancements: int = ctx.get("enhancements", 0)
	var target: Battler = action.get("target")
	var target_obs: Dictionary = action.get("target_obs", {})
	match action_name:
		"get_up":
			_pay(state, merc, "get_up")
			StateInfliction.remove_noted(merc, ConstStates.DEPOSED, state, "action")
			lines.append("  %s gets up!" % BattleState.colored_name(merc, state))
		"end_burning":
			_pay(state, merc, "end_burning", "Interact")
			lines.append("  %s tries to put out the flames!" % BattleState.colored_name(merc, state))
			lines.append_array(StateInfliction.attempt_interact(merc, ConstStates.BURNING, state))
		"aid_ally":
			var aid_state := str(action.get("state_name", ""))
			if target != null and not target.is_dead and aid_state != "" \
					and ConstStates.has_state(target, aid_state) \
					and state.distance_to(merc, target) <= 1:
				_pay(state, merc, "aid_ally", "Interact")
				lines.append_array(StateInfliction.attempt_interact(target, aid_state, state, merc))
				if aid_state == ConstStates.TERRIFIED and target.flee_intent \
						and not ConstStates.has_state(target, ConstStates.TERRIFIED):
					lines.append_array(FleeSystem.stop(target))
				if merc.campaign_uid() > 0 and target.campaign_uid() > 0:
					RelationshipSystem.record_aid(merc as MercenaryData, target as MercenaryData)
		"seek_cover":
			_do_seek_cover(merc, state, enhancements, lines)
		"break_free":
			_pay(state, merc, "break_free")
			_do_break_free(merc, state, enhancements, lines)
		"grapple":
			return do_grapple(merc, target, state)
		"swallow":
			var prey: Battler = target if SwallowSystem.in_reach(merc, target, state) \
				else SwallowSystem.target_in_reach(merc, state)
			if prey != null:
				_pay(state, merc, SwallowSystem.ENGINE_NAME)
				SwallowSystem.swallow(merc, prey, state, lines)
		"aim":
			_pay(state, merc, "aim", "Aim")
			merc.aim_active = true
			lines.append("  %s aims." % BattleState.colored_name(merc, state))
		"Interact":
			_do_interact(merc, state, lines)
		"shove":
			_pay(state, merc, "shove")
			if target != null:
				lines.append_array(ShoveResolver.shove(merc, target, state, enhancements))
			elif not target_obs.is_empty():
				ShoveResolver.shove_obstacle(merc, target_obs, state, lines)
		"attack_obstacle":
			_pay(state, merc, "attack_obstacle")
			lines.append_array(_do_attack_obstacle(merc, state, enhancements))
		"withdraw":
			_do_withdraw(merc, target, state, enhancements, lines)
	return lines


#Charges the escalating cost of the arm's row under cost_key (blank: the engine name) and records the use.
static func _pay(state: BattleState, merc: Battler, engine_name: String, cost_key: String = "") -> void:
	var key := engine_name if cost_key == "" else cost_key
	state.spend_ap(merc, state.get_cost(merc, key, row_ap(merc, engine_name)))
	state.record_action(merc, key)


#Base AP of the special row with this engine name in the battler's set, else in the default set; 0 when neither has it.
static func row_ap(merc: Battler, engine_name: String) -> int:
	var row := _special_row(merc.action_set, engine_name)
	if row == null:
		row = _special_row(ActionSheet.default_set(), engine_name)
	if row == null:
		push_warning("SpecialActionSystem: no special row named %s" % engine_name)
		return 0
	return row.base_ap()


static func _special_row(action_set: MercActionSet, engine_name: String) -> ActionData:
	if action_set == null:
		return null
	for action: ActionData in action_set.actions:
		if action.action_name == engine_name and action.execution_type == "special":
			return action
	return null


static func _do_withdraw(merc: Battler, target: Battler, state: BattleState, enhancements: int,
		lines: Array[String]) -> void:
	_pay(state, merc, "withdraw")
	merc.advantage_immune = true
	FleeSystem.withdraws += 1
	lines.append("  %s withdraws!" % BattleState.colored_name(merc, state))
	var cap := StateEffects.max_paces(merc)
	var paces := 2 if cap < 0 else mini(2, cap)
	var goal: Vector3i = PathTargeter.NO_CELL
	if FleeSystem.is_fleeing(merc):
		goal = FleeGoal.escape_goal(merc, state)
	elif state.battlefield != null and target != null:
		goal = MoveGoal.compute_move_position(merc, target, "Move Far", state, null, -1,
				state.get_enemies(merc))
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("WITHDRAW: %s paces %d goal (%d,%d,%d)"
				% [merc.merc_name, paces, goal.x, goal.y, goal.z])
	if paces > 0 and goal != PathTargeter.NO_CELL and goal != state.pos3(merc):
		var saved := state.get_pace_pool(merc)
		state.set_pace_pool(merc, paces)
		state.move_plan[merc] = {"moves_allowed": 1, "reserve_ap": 999}
		lines.append_array(MovementExecutor.execute_move(merc, "Move Far", target, state, null,
				enhancements, -1, false, [], goal))
		state.move_plan.erase(merc)
		state.set_pace_pool(merc, saved)


static func _do_seek_cover(merc: Battler, state: BattleState, enhancements: int, lines: Array[String]) -> void:
	if state.battlefield == null:
		return
	var enemies := state.get_enemies(merc)
	var ranged := CoverSearch.ranged_enemies(enemies)
	var merc_size: int = merc.unit_size()
	var pace: int = maxi(1, int(merc.stats.get("pace", 1)))
	var seek_cost := state.get_cost(merc, "seek_cover", row_ap(merc, "seek_cover"))
	var dest := CoverSearch.find_cover_cell(merc, enemies, state)
	if dest == PathTargeter.NO_CELL:
		var cur := CoverSearch.cover_score(state.pos3(merc), merc_size, ranged, state)
		if int(cur["full"]) > 0 or int(cur["partial"]) > 0:
			lines.append("  %s is already in cover." % BattleState.colored_name(merc, state))
		else:
			lines.append("  %s finds no reachable cover (pace=%d)." % [BattleState.colored_name(merc, state), pace])
		return
	var move_cost := state.get_cost(merc, "Move Close", AutoBattle.MOVE_BASE_AP)
	if not state.can_afford(merc, move_cost + seek_cost):
		lines.append("  %s cannot afford to reach cover." % BattleState.colored_name(merc, state))
		return
	state.spend_ap(merc, move_cost)
	state.record_action(merc, "Move Close")
	var from: Vector3i = state.pos3(merc)
	var from_height: int = state.get_height(merc)
	state.set_pos3(merc, dest)
	merc.aim_active = false
	state.spend_ap(merc, seek_cost)
	state.record_action(merc, "seek_cover")
	var sc_final := CoverSearch.cover_score(dest, merc_size, ranged, state)
	lines.append("  %s moves to cover at (%d,%d) F%d: full from %d, partial from %d." % [
		BattleState.colored_name(merc, state), dest.x, dest.y, dest.z, int(sc_final["full"]), int(sc_final["partial"])])
	lines.append_array(ReactionHooks.enemy_enters_reach(merc, from, from_height, state, enhancements))


static func _do_interact(merc: Battler, state: BattleState, lines: Array[String]) -> void:
	if state.battlefield == null:
		return
	var cell := InteractTargetFacet.find_target(merc, state)
	if cell == PathTargeter.NO_CELL:
		return
	var obs: Dictionary = state.battlefield.get_obs(Vector2i(cell.x, cell.y), cell.z)
	if obs.is_empty():
		return
	InteractionSystem.perform(merc, obs, cell, state, lines)


static func _do_attack_obstacle(merc: Battler, state: BattleState, enhancements: int) -> Array[String]:
	var target_obs := ObstacleAttack.pick_obstacle(merc, state)
	if target_obs.is_empty():
		return [] as Array[String]
	return ObstacleAttack.attack_obstacle_at(merc, state, target_obs, enhancements)


#Break Free contest def: a vigor luck roll with Athletics or Power; both sides roll it.
static func break_free_def() -> Dictionary:
	return CheckSystem.luck_def("vigor", [ConstCircumstances.ATHLETICS_VIGOR, ConstCircumstances.POWER_VIGOR])


#The Grapple action roll: a vigor luck roll carrying the Power circumstance.
static func grapple_def() -> Dictionary:
	return CheckSystem.luck_def("vigor", [ConstCircumstances.POWER_VIGOR])


#Resist spec of the state's inflict default, or {} when it has none; break free rolls it when no opponent holds.
static func break_free_resist(state_name: String) -> Dictionary:
	var default_spec := ConstStates.inflict_default(state_name)
	if default_spec.is_empty():
		return {}
	return StateInfliction.parse_resist(str(default_spec["inflict"]))


#The source that contests the roll: alive, still on the field and holding the state; null when nobody does.
static func break_free_opponent(target: Battler, state_name: String,
		state: BattleState) -> Battler:
	var source: Battler = ConstStates.get_source(target, state_name)
	if source == null or source.is_dead:
		return null
	if state != null and (not BattleState._is_alive(source) or source.off_field):
		return null
	return source


static func _do_break_free(merc: Battler, state: BattleState, enhancements: int, lines: Array[String]) -> void:
	var state_name := ""
	if ConstStates.has_state(merc, ConstStates.SUFFOCATING):
		state_name = ConstStates.SUFFOCATING
	elif ConstStates.has_state(merc, ConstStates.GRAPPLED):
		state_name = ConstStates.GRAPPLED
	elif ConstStates.has_state(merc, ConstStates.INHIBITED):
		state_name = ConstStates.INHIBITED
	if state_name == "":
		return
	var check_def := break_free_def()
	check_def["enhancements"] = enhancements
	var freed := false
	var source := break_free_opponent(merc, state_name, state)
	if source != null:
		var holder_def := break_free_def()
		#Flail Grappled: the grappler's drawn flail steadies the hold.
		if WeaponArmorPerkLibrary.has_weapon_passive(source, "weapon_passive:grapple_check:+1_enhanced"):
			holder_def["enhancements"] = 1
		var duel := CheckSystem.opposed_check(merc, source, MonsterKnowledge.with_bonus(check_def, merc, source),
			MonsterKnowledge.with_bonus(holder_def, source, merc))
		freed = bool(duel["a_wins"])
		var mine: Dictionary = duel["a"]
		var theirs: Dictionary = duel["b"]
		lines.append("  BREAK FREE: %s %d successes vs %s %d -> %s" % [
			BattleState.colored_name(merc, state), int(mine["successes"]),
			BattleState.colored_name(source, state), int(theirs["successes"]),
			"breaks free" if freed else "stays held"])
	else:
		var spec := break_free_resist(state_name)
		if not spec.is_empty():
			var resisted := StateInfliction.resist_check(merc, spec, state_name, 0, enhancements)
			freed = bool(resisted["passed"])
			lines.append("  BREAK FREE: %s Resist %d successes vs trial %d -> %s" % [
				BattleState.colored_name(merc, state), int(resisted["successes"]),
				int(spec["trial"]), "breaks free" if freed else "stays held"])
		else:
			var plain := CheckSystem.make_check(merc, check_def)
			freed = int(plain["successes"]) > 0 or bool(plain.get("critical", false))
			lines.append("  BREAK FREE: %s %d successes, nobody holds -> %s" % [
				BattleState.colored_name(merc, state), int(plain["successes"]),
				"breaks free" if freed else "stays held"])
	if freed:
		StateInfliction.remove_noted(merc, state_name, state, "action")
		if state_name == ConstStates.SUFFOCATING and ConstStates.has_state(merc, ConstStates.GRAPPLED):
			StateInfliction.remove_noted(merc, ConstStates.GRAPPLED, state, "action")
		lines.append("  %s breaks free!" % BattleState.colored_name(merc, state))
	else:
		lines.append("  %s fails to break free!" % BattleState.colored_name(merc, state))
		var grappler: Battler = ConstStates.get_source(merc, ConstStates.GRAPPLED)
		if grappler != null and ActionDispatcher.is_whip_grappler(grappler, merc, state):
			lines.append_array(CombatApplicator.deal_direct(grappler, merc, 1,
				AttackSystem.damage_type_of(grappler.equipped_weapon), state, "Whip Choke"))
			lines.append("  %s is choked by the whip!" % BattleState.colored_name(merc, state))
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("WHIP CHOKE: %s fails to escape %s" % [
					merc.merc_name, grappler.merc_name])


#Most Size a held creature may stand above its holder for a creature hold rider.
const GRAPPLE_SIZE_REACH: int = 4


#True when the target is small enough for the holder to leave it Grappled.
static func grapple_size_ok(holder: Battler, target: Battler) -> bool:
	return int(target.stats.get("size", 1)) <= int(holder.stats.get("size", 1)) + GRAPPLE_SIZE_REACH


#Grapple check: a vigor luck roll that puts an adjacent target into Grappled.
static func do_grapple(merc: Battler, target: Battler, state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	if target == null or state == null:
		return lines
	if state.distance_to(merc, target) > 1:
		return lines
	lines.append_array(MonsterHunt.on_attacked(merc, target, state))
	var result := CheckSystem.make_check(merc, MonsterKnowledge.with_bonus(grapple_def(), merc, target))
	var holds: bool = int(result["successes"]) > 0 or bool(result.get("critical", false))
	lines.append("  GRAPPLE: %s vs %s -> %s" % [merc.merc_name, target.merc_name,
		"holds" if holds else "fails"])
	if holds:
		lines.append_array(StateInfliction.inflict_default(target, ConstStates.GRAPPLED, merc, state))
	return lines


#Special arm of the turn slot loop; a special that spends nothing ends the turn.
static func run_special_arm(merc: Battler, decision: Dictionary, state: BattleState,
		enhancements: int, turn: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var _spec_ctx := {"enhancements": enhancements}
	var _spec_ap := state.spendable_ap(merc)
	var _spec_pool := state.get_pace_pool(merc)
	var _spec_pos := state.pos3(merc)
	var spec_lines := execute(decision, merc, state, _spec_ctx)
	lines.append_array(spec_lines)
	if spec_lines.is_empty():
		turn["stop"] = true
		return lines
	if state.spendable_ap(merc) == _spec_ap and state.get_pace_pool(merc) == _spec_pool \
			and state.pos3(merc) == _spec_pos:
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("SLOT %d: %s spent nothing, ending turn" % [
				int(turn["action_slot"]), str(decision["action_name"])])
		turn["stop"] = true
		return lines
	if decision["action_name"] == "aim":
		turn["weapon_action_taken"] = true
	return lines
