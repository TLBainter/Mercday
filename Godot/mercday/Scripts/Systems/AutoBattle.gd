class_name AutoBattle

const _CONFIG := preload("res://Scripts/Actions/Resources/BattleConfig.tres")
static var ATTACK_BASE_AP: int:
	get: return _CONFIG.attack_base_ap
static var MOVE_BASE_AP: int:
	get: return _CONFIG.move_base_ap
static var MELEE_RANGE: int:
	get: return _CONFIG.melee_range
static var MAX_ROUNDS: int:
	get: return _CONFIG.max_rounds

static var _stale_rounds: int = 0
static var _no_target_rounds: int = 0
#Rounds in a row with no attack; flee and closing hold _no_target_rounds but never this one.
static var _no_attack_rounds: int = 0
const NO_TARGET_ROUNDS := 10
#Recorded action keys that count as an attack for the stalemate rules.
const PROGRESS_KEYS: Array[String] = ["Attack", "CalledShot", "grapple", "shove", SwallowSystem.ENGINE_NAME,
	CaveInSystem.DIG_KEY]
#Turns in a row with no target before a battler breaks the obstacle between it and the nearest enemy.
const BREACH_TURNS := 2
#True once a battler struck an obstacle toward an enemy this round; it counts as an attack for the stalemate rules.
static var _breach_hit: bool = false
static var _last_yield_msec: int = 0
#The stalemate rule that ended the battle, or "" when it ended another way.
static var _stalemate_end: String = ""
#When set, called with (battler, action name) for every counted action use and reaction, monsters included.
static var use_listener: Callable = Callable()

#The 3D level viewer is a development tool left out of exports, so it is loaded by path and skipped when absent.
const _VIEWER_PATH := "res://Scripts/Systems/HtmlWireframeGenerator.gd"


#"end" names how the battle ended: kill, escape, stalemate_no_target, stalemate_idle or round_cap.
static func run_battle(state: BattleState, line_fn: Callable = Callable(), encounter_type: String = "encounter") -> Dictionary:
	setup(state, line_fn, encounter_type)
	await FrameSlicer.checkpoint()
	while await step_round(state, line_fn):
		pass
	return {"winner": state.get_winner(), "rounds": state.round_number, "end": end_reason(state)}


static func end_reason(state: BattleState) -> String:
	if _stalemate_end != "":
		return _stalemate_end
	if state.round_number >= MAX_ROUNDS and not state.is_battle_over():
		return "round_cap"
	if state.is_battle_over() and _losing_team_escaped(state):
		return "escape"
	return "kill"


#True when the beaten team still has a living battler that left the field.
static func _losing_team_escaped(state: BattleState) -> bool:
	var winner: int = state.get_winner()
	for i: int in range(state.teams.size()):
		if i == winner:
			continue
		for m: Battler in state.teams[i]:
			if m.off_field and not m.is_dead \
					and (m.current_hp > 0 or ConstStates.has_state(m, ConstStates.DYING)):
				return true
	return false


static func _save_viewer(field: BattlefieldArea, path: String) -> void:
	if ResourceLoader.exists(_VIEWER_PATH):
		(load(_VIEWER_PATH) as Script).call("save_to", field, path)


#Emits the battlefield header/visual and begins the encounter logger.
static func setup(state: BattleState, line_fn: Callable = Callable(), encounter_type: String = "encounter") -> void:
	_stale_rounds = 0
	_no_target_rounds = 0
	_no_attack_rounds = 0
	_stalemate_end = ""
	StalemateProgress.reset()
	_read_choice_mode()
	_last_yield_msec = Time.get_ticks_msec()
	CriticalSuccessSystem.banking = true
	CoverSearch.clear_scan_cache()
	MovementExecutor.clear_caches()
	FleeSystem.begin_battle()
	EncounterLogger.begin(encounter_type, state)
	var map_stem: String = EncounterLogger.map_stem()
	if map_stem != "" and state.battlefield != null:
		_save_viewer(state.battlefield, map_stem + "_3d.html")
	for l: String in CaveInSystem.on_battle_start(state):
		_emit(line_fn, l)
	for l: String in MonsterHunt.on_battle_start(state):
		_emit(line_fn, l)
	if state.campaign_seeded > 0 and EncounterLogger.is_active():
		EncounterLogger.log_verbose("CAMPAIGN KNOWLEDGE: %d tokens seeded" % state.campaign_seeded)
	if state.battlefield != null:
		_emit(line_fn, "[color=gray]%s[/color]" % BattlefieldRender.to_header_string(state.battlefield))
		if EncounterLogger.is_active():
			EncounterLogger.log_line(BattlefieldRender.to_visual_string(state.battlefield))
		EncounterLogger.log_generation(state.battlefield)
		if map_stem != "":
			LevelDumpWriter.save(state.battlefield, map_stem)
		_log_spawns(state)
		_log_sight(state)
	if EncounterLogger.is_active():
		for pre_line: String in state.pre_battle_lines:
			EncounterLogger.log_line(pre_line)
	TraitRuntime.begin_encounter(state)


#Yields one frame only when the configured wall-time slice has passed since the last yield, or on the FrameSlicer
#budget while the slicer is armed and enabled; tick timing sections stop across the yield.
static func _yield_if_due() -> void:
	if FrameSlicer.is_armed() and FrameSlicer.enabled:
		await FrameSlicer.checkpoint()
		return
	var slice: int = _CONFIG.battle_yield_msec
	if slice > 0 and Time.get_ticks_msec() - _last_yield_msec < slice:
		return
	MapTickTiming.suspend()
	await Engine.get_main_loop().process_frame
	MapTickTiming.resume()
	_last_yield_msec = Time.get_ticks_msec()


#One line per merc naming the team, floor and cell it starts the battle on.
static func _log_spawns(state: BattleState) -> void:
	if not EncounterLogger.is_active():
		return
	for i: int in state.teams.size():
		for m: Battler in state.teams[i]:
			var sp := state.get_position(m)
			EncounterLogger.log_verbose("SPAWN: Team %d F%d (%d,%d) %s" % [
				i, state.get_floor(m), sp.x, sp.y, m.merc_name])
	EncounterLogger.log_spawn_map(state)


#The approach sight run from the party to the nearest monster, when the enemy side holds one.
static func _log_sight(state: BattleState) -> void:
	if not EncounterLogger.is_active():
		return
	var line: String = ApproachSight.log_line(state)
	if line != "":
		EncounterLogger.log_verbose(line)


#Processes exactly one round and emits its lines.
#Returns true if the battle is still ongoing; false when it ends (also finalizes).
static func step_round(state: BattleState, line_fn: Callable = Callable()) -> bool:
	if state.is_battle_over() or state.round_number >= MAX_ROUNDS:
		finalize(state, line_fn)
		return false
	state.round_number += 1
	var round_lines: Array[String] = []
	TraitRuntime.on_round_start(state, round_lines)
	SwallowSystem.on_round_start(state, round_lines)
	MonsterHunt.on_round_start(state)
	CaveInSystem.start_of_round(state, round_lines)
	state.rotate_round_damage()
	for round_line: String in round_lines:
		_emit(line_fn, round_line)
	_emit(line_fn, "[color=gray]=== Round %d ===[/color]" % state.round_number)
	var _any_attacked := false
	var any_acted := false
	state.effect_attacked = false
	_breach_hit = false
	for merc: Battler in state.turn_queue:
		if merc.off_field:
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("Skipping off-field merc %s" % merc.merc_name)
			continue
		if not BattleState._is_alive(merc):
			if EncounterLogger.is_active():
				if not merc.is_dead and merc.current_hp == 0 and not ConstStates.has_state(merc, ConstStates.DYING):
					EncounterLogger.log_verbose("Skipping dead merc %s (hp=0, no Dying state - cheat death was not triggered)" % merc.merc_name)
				else:
					EncounterLogger.log_verbose("Skipping dead merc %s (hp=%d)" % [merc.merc_name, maxi(0, merc.current_hp)])
			continue
		if state.is_battle_over():
			break
		var turn_lines: Array[String]
		if ConstStates.has_state(merc, ConstStates.DYING):
			turn_lines = _execute_dying_turn(merc, state)
		else:
			turn_lines = await _execute_turn(merc, state)
			var _esc := state.escalation.get(merc, {}) as Dictionary
			if attacked_in(_esc):
				_any_attacked = true
			if not _esc.is_empty():
				any_acted = true
		for line: String in turn_lines:
			EncounterLogger.log_line(line)
		if line_fn.is_valid() and not turn_lines.is_empty():
			line_fn.call("\n".join(turn_lines))
		EncounterLogger.flush()
		await _yield_if_due()
	for l: String in CaveInSystem.end_of_round(state):
		_emit(line_fn, l)
	if not state.zones.is_empty():
		var zone_lines: Array[String] = []
		BattleZones.on_round_end(state, zone_lines)
		for zone_line: String in zone_lines:
			_emit(line_fn, zone_line)
	MonsterHunt.end_of_round(state)
	EncounterLogger.flush()
	_any_attacked = _any_attacked or _breach_hit
	if not state.is_battle_over() and state.round_number >= MAX_ROUNDS \
			and not (_any_attacked or state.effect_attacked) and _no_attack_rounds + 1 >= NO_TARGET_ROUNDS \
			and not RescueSystem.suspends_stalemate(state) and not MonsterHunt.suspends_stalemate(state) \
			and not ShapeshiftSystem.suspends_stalemate(state):
		_stalemate_end = "stalemate_no_target"
		_end_by_stalemate(state, line_fn, "[color=red]Stalemate: no attack before the round cap.[/color]")
		return false
	if state.is_battle_over() or state.round_number >= MAX_ROUNDS:
		finalize(state, line_fn)
		return false
	#A rescue still under way is progress even while nobody attacks.
	if RescueSystem.suspends_stalemate(state):
		_no_target_rounds = 0
		_stale_rounds = 0
	#An unspotted hunt is progress too; its search rounds count toward no stalemate rule.
	if MonsterHunt.suspends_stalemate(state) or ShapeshiftSystem.suspends_stalemate(state):
		_no_target_rounds = 0
		_no_attack_rounds = 0
		_stale_rounds = 0
	if no_target_tick(state, _any_attacked or state.effect_attacked):
		_stalemate_end = "stalemate_no_target"
		_end_by_stalemate(state, line_fn, "[color=red]Stalemate: no target found for 10 consecutive rounds.[/color]")
		return false
	if not any_acted and not state.any_timed_state_pending():
		_stale_rounds += 1
		if _stale_rounds >= 2:
			_stalemate_end = "stalemate_idle"
			_end_by_stalemate(state, line_fn, "[color=red]Stalemate: no actions for 2 consecutive rounds.[/color]")
			return false
	else:
		_stale_rounds = 0
	return true


#spend:ep:1:ap_cost_attack:-1:until_turn_end (Longbow Quick-Shot)
static func _try_quick_shot(merc: Battler, state: BattleState, lines: Array[String]) -> void:
	for perk: TraitData in WeaponArmorPerkLibrary.get_weapon_passive_perks(merc):
		if "ap_cost_attack:-1:until_turn_end" in perk.effect_dsl:
			var cost := CombatApplicator.payable_ep_cost(merc, 1, "reaction")
			var amount := 2 if WeaponArmorPerkLibrary.is_level_20(merc) else 1
			if cost > 0 and PerkValuation.quick_shot_worth(merc, state, amount, cost):
				ExcessPool.pay_ep(merc, cost)
				merc.active_states["attack_ap_reduction"] = amount
				lines.append("  %s activates Quick-Shot (-%d AP attacks)." % [
					BattleState.colored_name(merc, state), amount])
			break


#True when a turn's recorded actions hold a strike at an enemy or a dig out of rubble; either resets both stalemates.
static func attacked_in(esc: Dictionary) -> bool:
	for key: String in PROGRESS_KEYS:
		if int(esc.get(key, 0)) > 0:
			return true
	return false


#Counts one round toward the no-target stalemate; true once NO_TARGET_ROUNDS pass with no attack, no battler
#closing on an enemy and no runner holding a reachable flee goal.
static func no_target_tick(state: BattleState, attacked: bool) -> bool:
	if attacked:
		_no_target_rounds = 0
		_no_attack_rounds = 0
		StalemateProgress.rebase(state)
		return false
	_no_attack_rounds += 1
	if StalemateProgress.closed_in(state):
		_no_target_rounds = 0
		return false
	if StalemateProgress.flee_under_way(state):
		return false
	_no_target_rounds += 1
	return _no_target_rounds >= NO_TARGET_ROUNDS


#Emits the stalemate reason and finalizes. No target found against creatures ends as a party withdrawal (an escape);
#otherwise it is a draw. The other stalemates award a default win when one side has the advantage.
static func _end_by_stalemate(state: BattleState, line_fn: Callable, reason_line: String) -> void:
	_emit(line_fn, reason_line)
	if _stalemate_end == "stalemate_no_target" and _party_withdraws(state, line_fn):
		_stalemate_end = ""
		finalize(state, line_fn)
		return
	if _stalemate_end == "stalemate_no_target":
		state.set_winner(-1)
		_emit(line_fn, "[color=orange]Draw: neither side could reach the other.[/color]")
		finalize(state, line_fn)
		return
	var winner: int = _stalemate_winner(state)
	if winner >= 0:
		state.set_winner(winner)
		_emit(line_fn, "[color=orange]Win by default: Team %d (HP/skill advantage).[/color]" % winner)
	finalize(state, line_fn)


#Takes every party battler still on the field off it as fled and gives the field to the creature side.
#False when the foe side holds no creature or no party battler is left to leave.
static func _party_withdraws(state: BattleState, line_fn: Callable) -> bool:
	if state.teams.size() < 2 or not state.teams[1].any(func(b: Battler) -> bool: return b is Monster):
		return false
	var lines: Array[String] = []
	for m: Battler in state.teams[0]:
		if BattleState._is_alive(m):
			state.remove_from_field(m, "fled", lines)
	if lines.is_empty():
		return false
	for line: String in lines:
		_emit(line_fn, line)
	state.set_winner(1)
	_emit(line_fn, "[color=orange]Withdrawal: the party leaves a foe neither side can reach.[/color]")
	return true


static func finalize(state: BattleState, line_fn: Callable) -> void:
	if RescueSystem.is_active(state):
		var rescue_lines: Array[String] = []
		RescueOutcome.on_battle_end(state, rescue_lines)
		for rescue_line: String in rescue_lines:
			_emit(line_fn, rescue_line)
	CampaignTimers.export_campaign_timers(state)
	var release_lines: Array[String] = []
	SwallowSystem.release_all(state, release_lines)
	for release_line: String in release_lines:
		_emit(line_fn, release_line)
	TraitRuntime.end_encounter(state)
	_clear_rampaging(state)
	state.clear_encounter_cache()
	if not state.dropped_weapons.is_empty():
		for team in state.teams:
			for merc: Battler in team:
				if DroppedItemStore.retrieve_dropped_weapons_for(state, merc) > 0:
					StatCalculator.refresh(merc)
	for team in state.teams:
		for merc: Battler in team:
			for line: String in LoadoutSettler.settle(merc):
				_emit(line_fn, line)
	if state.get_winner() < 0 and state._cached_winner == -2 and _stalemate_end != "stalemate_no_target":
		var _dw: int = _stalemate_winner(state)
		if _dw >= 0:
			state.set_winner(_dw)
	var result := {"winner": state.get_winner(), "rounds": state.round_number}
	state.set_winner(result["winner"])
	_apply_banked_crit_rewards(state)
	var log_stem: String = EncounterLogger.map_stem()
	EncounterLogger.end(result)
	if log_stem != "" and state.battlefield != null:
		_save_viewer(state.battlefield, log_stem + "_end.html")
	state.casualties.clear()
	for team in state.teams:
		for merc: Battler in team:
			if merc.is_dead:
				state.casualties.append(merc)


#Applies the crit rewards banked during the encounter, then turns banking back off.
#Rampaging lasts for one encounter; a surviving holder loses it when the battle ends.
static func _clear_rampaging(state: BattleState) -> void:
	for team in state.teams:
		for b: Battler in team:
			if ConstStates.has_state(b, ConstStates.RAMPAGING):
				StateCascade.remove_state(b, ConstStates.RAMPAGING)


#Reads "--creature-choice=<value|sheet|ladder>" for comparison runs; without it the mode stays as set.
static func _read_choice_mode() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--creature-choice="):
			CreatureChoice.mode = arg.get_slice("=", 1)


static func _apply_banked_crit_rewards(state: BattleState) -> void:
	for team: Array in state.teams:
		for merc: Battler in team:
			if not (merc is MercenaryData):
				continue
			for line: String in CriticalSuccessSystem.apply_pending(merc):
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("CRIT REWARD APPLIED: %s %s" % [merc.merc_name, line])
	CriticalSuccessSystem.banking = false


static func _stalemate_winner(state: BattleState) -> int:
	var team_hp: Array[int] = []
	var team_accuracy: Array[float] = []
	var team_pace: Array[float] = []
	for i: int in range(state.teams.size()):
		var hp := 0
		var acc := 0.0
		var spd := 0.0
		var alive := 0
		for m: Battler in state.teams[i]:
			if m.current_hp > 0 and not m.off_field:
				hp += m.current_hp
				acc += maxf(float(m.stats.get("melee_accuracy", 0)), float(m.stats.get("ranged_accuracy", 0)))
				spd += float(m.stats.get("pace", 1))
				alive += 1
		team_hp.append(hp)
		team_accuracy.append(acc / maxf(1.0, float(alive)))
		team_pace.append(spd / maxf(1.0, float(alive)))
	if state.teams.size() < 2:
		return 0
	if team_hp[0] != team_hp[1]:
		return 0 if team_hp[0] > team_hp[1] else 1
	if not is_equal_approx(team_accuracy[0], team_accuracy[1]):
		return 0 if team_accuracy[0] > team_accuracy[1] else 1
	if not is_equal_approx(team_pace[0], team_pace[1]):
		return 0 if team_pace[0] > team_pace[1] else 1
	return -1


static func _emit(line_fn: Callable, line: String) -> void:
	if line_fn.is_valid():
		line_fn.call(line)
	EncounterLogger.log_line(line)


static func _execute_dying_turn(merc: Battler, state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	run_death_test(merc, state, lines)
	lines.append("")
	return lines


#Every flag an action arm may read or write during this turn; a block holds only for its own round.
static func new_turn(merc: Battler, state: BattleState) -> Dictionary:
	var mb_r: int = merc.active_states.get("_move_blocked_round", -1) as int
	var turn: Dictionary = {
		"current_target": null,
		"movement_blocked": mb_r == state.round_number or PaceBudget.pace_per_move(merc) <= 0,
		"has_moved": false,
		"seeking_failed": false,
		"weapon_action_taken": false,
		"blocked_targets": {},
		"pool_move_cell": Vector3i(-9999, -9999, -9999),
		"action_slot": 0,
		"stop": false,
	}
	StateReliefEvaluator.clear_aid_cache()
	if state.battlefield != null:
		state.turn_ally_passable.erase(merc)
		state.turn_path_dist.clear()
		state.ally_passable_3d(merc)
		MovePathSelect._turn_path_cache.erase(merc)
	return turn


static func _execute_turn(merc: Battler, state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	var enhancements := _begin_turn(merc, state, lines)
	var skip_actions := process_start_of_turn_states(merc, state, lines)
	if not skip_actions and state.cave_in_buried.has(merc):
		lines.append_array(CaveInSystem.buried_turn(merc, state, enhancements))
		skip_actions = true
	if not skip_actions and KidnapSystem.start_of_turn(merc, state, lines):
		KidnapSystem.run_turn(merc, state, lines, enhancements)
		skip_actions = true
	if not skip_actions and FleeSystem.start_of_turn(merc, state, lines):
		FleeMover.run_turn(merc, state, lines, enhancements)
		skip_actions = true
	if not skip_actions and RescueSystem.start_of_turn(merc, state, lines):
		skip_actions = RescueSystem.run_turn(merc, state, lines, enhancements)
	if not skip_actions and MonsterHunt.start_of_turn(merc, state, lines):
		skip_actions = true
		if ConstStates.has_state(merc, ConstStates.SURPRISED):
			merc.current_ap = 0
	if not skip_actions:
		ShapeshiftSystem.notice_rolls(merc, state, lines)

	merc.active_states.erase("attack_ap_reduction")
	if not skip_actions:
		lines.append_array(ReactionHooks.turn_start(merc, state, enhancements))
		_try_quick_shot(merc, state, lines)

	var weapon_action_taken := false
	if not skip_actions:
		var turn: Dictionary = new_turn(merc, state)
		var had_valid_targets := false
		var _action_slot := 0

		while true:
			if merc.off_field:
				break
			_action_slot += 1
			if _action_slot > 50:
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("WARNING: action slot cap reached - ending turn")
				break
			if merc.current_ap <= 0 and merc.excess_ap <= 0 and state.get_pace_pool(merc) <= 0:
				break
			var _cheapest := ActionDispatcher.cheapest_action_cost(merc, state)
			if _cheapest > 0 and state.get_pace_pool(merc) <= 0 and not state.can_afford(merc, _cheapest):
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("SLOT %d: AP %d below cheapest affordable action (cost %d), banking" % [
						_action_slot, state.spendable_ap(merc), _cheapest])
				break
			await _yield_if_due()
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("-- ACTION SLOT %d (AP=%d ExAP=%d pool=%d) --" % [
					_action_slot, merc.current_ap, merc.excess_ap, state.get_pace_pool(merc)])
			#Threatened and Flanked follow the positions as they stand before each action.
			lines.append_array(BattleStateUpdater.update_auto_states(merc, state))
			var enemies := state.get_enemies(merc)
			if enemies.is_empty():
				break

			var current_target: Battler = turn["current_target"]
			if current_target != null and not enemies.has(current_target):
				merc.last_seen_position = Vector3i(-1, -1, -1)
				current_target = null
				turn["current_target"] = null

			var valid_targets: Array[Battler] = []
			for e: Battler in enemies:
				if can_attack_target(merc, e, state):
					valid_targets.append(e)

			if not valid_targets.is_empty():
				had_valid_targets = true

			if state.battlefield != null:
				for k: Battler in merc.last_known_enemy_positions.keys():
					if not enemies.has(k):
						merc.last_known_enemy_positions.erase(k)
				for e: Battler in valid_targets:
					merc.last_known_enemy_positions[e] = state.pos3(e)
				UnseenThreat.note_sightings(merc, enemies, state)

			if EncounterLogger.is_active() and valid_targets.is_empty() and not enemies.is_empty():
				_log_no_valid_targets(merc, enemies, state)

			var allies := state.get_allies(merc)

			#All enemies proven unreachable this turn and nothing in attack range; end turn
			var _stuck_alone: bool = ActionDispatcher.is_desperate(merc, state)
			var blocked_targets: Dictionary = turn["blocked_targets"]
			if valid_targets.is_empty() and (
					(not blocked_targets.is_empty() and blocked_targets.size() >= enemies.size())
					or (bool(turn["movement_blocked"]) and not _stuck_alone)) \
					and not (is_creature(merc) and CreatureChoice.has_far_option(merc, state)):
				var cut_off := breach_decision(merc, enemies, valid_targets, state, bool(turn["movement_blocked"]))
				if cut_off.is_empty():
					break
				turn["action_slot"] = _action_slot
				_count_action_use(merc, cut_off)
				_run_slot(merc, cut_off, state, enhancements, turn, lines)
				continue

			var perk_action := ActionDispatcher.choose_perk_action(merc, current_target, state, not valid_targets.is_empty())
			if not perk_action.is_empty():
				#The perk action has to beat what the same AP would buy as a plain attack.
				var _plain_target: Battler = current_target if valid_targets.has(current_target) else null
				if PerkValuation.beats_attack(merc, perk_action, _plain_target, state, enhancements,
						int(merc.active_states.get("attack_ap_reduction", 0))):
					var perk_lines := PerkActionExecutor.execute_perk_action(
						merc, perk_action["perk"] as TraitData, current_target, state, enhancements)
					if not perk_lines.is_empty():
						_count_action_use(merc, {
							"action_name": (perk_action["perk"] as TraitData).trait_name,
							"type": "perk"})
						lines.append_array(perk_lines)
						continue
				elif EncounterLogger.is_active():
					EncounterLogger.log_verbose("PERK ACTION SKIP: %s per_ap=%.2f below a plain attack" % [
						merc.merc_name, float(perk_action["score_per_ap"])])

			CreatureChoice.chosen_aim = {}
			var decision := ActionDispatcher.choose_from_action_set(
				merc, enemies, valid_targets, allies, current_target, state, bool(turn["movement_blocked"]),
				bool(turn["weapon_action_taken"]), bool(turn["has_moved"]), bool(turn["seeking_failed"]), blocked_targets)
			_apply_decision_state(merc, decision, state, turn)

			decision = RescueSystem.adjust_decision(merc, decision, state, turn, lines)
			decision = HuntGoal.adjust_decision(merc, decision, state, turn, lines)
			if is_creature(merc):
				decision = _forced_close(merc, decision, enemies, state, turn)
			decision = breach_over(merc, decision, enemies, valid_targets, state, bool(turn["movement_blocked"]))
			_count_action_use(merc, decision)

			turn["action_slot"] = _action_slot
			var mark := slot_mark(merc, state)
			var slot_ran: bool = _run_slot(merc, decision, state, enhancements, turn, lines)
			_after_slot(merc, decision, turn)
			if not slot_ran:
				break
			if bool(turn["stop"]):
				break
			if hold_stalled(merc, decision, state, mark):
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("HOLD STALLED: %s %s spent no AP and kept its cell, ending turn" % [
						merc.merc_name, str(decision.get("action_name", ""))])
				break

		weapon_action_taken = turn["weapon_action_taken"]
		if had_valid_targets or bool(turn.get("attacked", false)):
			state.no_target_turns.erase(merc)
		else:
			state.no_target_turns[merc] = state.no_target_turns.get(merc, 0) + 1

	_end_turn(merc, state, lines, weapon_action_taken)
	return lines


#Turn-start resets, deferred effects, perk window expiry and the turn header; returns the enhancements.
static func _begin_turn(merc: Battler, state: BattleState, lines: Array[String]) -> int:
	state.start_of_turn(merc)
	TraitRuntime.on_turn_start(merc, state, lines)
	merc.combat_idle_rounds += 1
	#Drain deferred effects queued for this merc's turn start (e.g. Dagger Bleedout)
	var _remaining_effects: Array = []
	for _eff in merc.deferred_effects:
		if _eff["timing"] == "self_turn_start":
			var _tgt := _eff["target"] as Battler
			if BattleState._is_alive(_tgt):
				lines.append_array(CombatApplicator.apply_damage(merc, _tgt, _eff["damage"], _eff["type"], state))
		else:
			_remaining_effects.append(_eff)
	merc.deferred_effects = _remaining_effects
	if merc.weapon_misfired and EncounterLogger.is_active():
		EncounterLogger.log_verbose("  [MISFIRE RESET] %s: weapon_misfired cleared at turn start" % merc.merc_name)
	merc.weapon_misfired = false
	if StateEffects.is_blocked(merc, "spend:ap"):
		merc.current_ap = 0
		merc.excess_ap = 0
		merc.ap_debt = 0
	merc.active_states.erase("blocked_pickup_pos")
	if not state.zones.is_empty():
		BattleZones.on_turn_begin(state, merc, lines)
	_close_perk_windows(merc, state)
	RescueSystem.on_turn_reset(merc, state)
	merc.turn_attacks.clear()
	merc.turn_attack_total = 0
	merc.turn_weapon_attacks.clear()
	_prune_last_target(merc, state)
	var enhancements: int = maxi(0, state.round_number - 1)
	_log_turn_header(merc, state, enhancements)
	return enhancements


#Perk windows that say "until the start of your next turn" close here.
static func _close_perk_windows(merc: Battler, state: BattleState) -> void:
	if state.round_number >= int(merc.active_states.get("reach_bonus_until_round", 99999)):
		merc.active_states.erase("reach_bonus_until_round")
		var _reach_left := int(merc.active_states.get("weapon_stat_melee_range_bonus", 0)) - 1
		if _reach_left > 0:
			merc.active_states["weapon_stat_melee_range_bonus"] = _reach_left
		else:
			merc.active_states.erase("weapon_stat_melee_range_bonus")
	if state.round_number >= int(merc.active_states.get("weapon_extend_until_round", 99999)):
		merc.active_states.erase("weapon_extend_until_round")
		merc.active_states.erase("weapon_extend_active")
	if state.round_number >= int(merc.active_states.get("rampage_until_round", 99999)):
		merc.active_states.erase("rampage_until_round")
		merc.active_states.erase("rampage_bonus")
	merc.active_states.erase("oppress_target")
	merc.active_states.erase("oppress_until_round")


static func _log_turn_header(merc: Battler, state: BattleState, enhancements: int) -> void:
	var excess_str := "  ExAP:[color=purple]%d[/color]" % merc.excess_ap if merc.excess_ap > 0 else ""
	excess_str += ExcessPool.header(merc)
	var enh_str := "  Enh:[color=cyan]%d[/color]" % enhancements if enhancements > 0 else ""
	var pos_str := ""
	if state.battlefield != null:
		var p := state.get_position(merc)
		var h := state.absolute_height(merc)
		pos_str = "  [color=orange](%d,%d h%d F%d)[/color]" % [p.x, p.y, h, state.get_floor(merc)]
	EncounterLogger.log_line("%s  HP:[color=red]%d[/color]  EP:[color=green]%d[/color]%s%s%s" % [
		BattleState.colored_name(merc, state), maxi(0, merc.current_hp), merc.current_ep, excess_str, enh_str, pos_str])

	if EncounterLogger.is_active():
		var _log_w := merc.equipped_weapon
		if _log_w != null:
			var _log_wtype := "ranged" if _log_w.is_ranged else ("throwable" if _log_w.is_throwable else "melee")
			var _log_ammo := " [%dc+%dr %s]" % [merc.ammo_loaded, merc.ammo_inventory.get(merc.ammo_loaded_type, 0), merc.ammo_loaded_type] if _log_w.is_ranged else ""
			var _log_oh := " offhand=%s" % merc.offhand_weapon.item_name if merc.offhand_weapon != null else ""
			EncounterLogger.log_verbose("WEAPON: %s (%s) range=%d dmg=%s%s%s" % [
				_log_w.item_name, _log_wtype,
				_log_w.ranged_intended_range if _log_w.is_ranged else _log_w.melee_range,
				_log_w.damage_formula_1, _log_ammo, _log_oh])
		else:
			EncounterLogger.log_verbose("WEAPON: unarmed")
		EncounterLogger.log_verbose("STATS: melee_acc=%.0f%% ranged_acc=%.0f%% pace=%d pain_limit=%d" % [
			float(merc.stats.get("melee_accuracy", 0.0)),
			float(merc.stats.get("ranged_accuracy", 0.0)),
			int(merc.stats.get("pace", 1)),
			int(merc.stats.get("pain_limit", 0))])


#Runs the arm the decision names; false when no action passed its threshold and the turn ends.
static func _run_slot(merc: Battler, decision: Dictionary, state: BattleState, enhancements: int,
		turn: Dictionary, lines: Array[String]) -> bool:
	match decision["type"]:
		"move":
			lines.append_array(MovementArms.run_move_arm(merc, decision, state, enhancements, turn))
		"jump":
			lines.append_array(MovementArms.run_jump_arm(merc, decision, state, enhancements, turn))
		"climb":
			lines.append_array(MovementArms.run_climb_arm(merc, decision, state, turn))
		"special":
			lines.append_array(SpecialActionSystem.run_special_arm(merc, decision, state, enhancements, turn))
		"reload":
			lines.append_array(WeaponActionExecutor.run_reload_arm(merc, state, enhancements, turn))
		"repair":
			lines.append_array(WeaponActionExecutor.run_repair_arm(merc, state, turn))
		"attack":
			decision = CalledShotOdds.upgrade(merc, decision, state, enhancements)
			lines.append_array(AttackArm.run_attack_arm(merc, decision, state, enhancements,
				int(merc.active_states.get("attack_ap_reduction", 0)), turn))
		"draw":
			lines.append_array(WeaponActionExecutor.run_draw_arm(merc, decision, state, enhancements, turn))
		"holster":
			lines.append_array(WeaponActionExecutor.run_holster_arm(merc, state, turn))
		"drop":
			lines.append_array(WeaponActionExecutor.run_drop_arm(merc, decision, state, enhancements, turn))
		"pickup":
			lines.append_array(WeaponActionExecutor.run_pickup_arm(merc, decision, state, turn))
		"move_to_pickup":
			lines.append_array(MovementArms.run_move_to_cell_arm(merc, decision, state, enhancements, turn,
				"weapon_pos", true))
		"move_to_obstacle":
			lines.append_array(MovementArms.run_move_to_cell_arm(merc, decision, state, enhancements, turn,
				"obstacle_pos", false))
		"effect":
			lines.append_array(EffectExecutor.run(merc, _chosen_aim(merc, decision, state), state, enhancements, turn))
		"multi":
			lines.append_array(MultiExecutor.run(merc, decision, state, enhancements, turn))
		"rescue_retry":
			pass
		"breach":
			lines.append_array(_strike_breach(merc, decision, state, enhancements))
		"pass":
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("HOLD: %s %s banks %d AP" % [
					merc.merc_name, str(decision.get("action_name", "")), state.spendable_ap(merc)])
			return false
		_:
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("SLOT %d: no action passed its threshold, banking %d AP" % [
					int(turn["action_slot"]), state.spendable_ap(merc)])
			return false
	return true


#AP, Excess AP, paces, EP and cell before a slot; a slot that leaves all of them as they were changed nothing.
static func slot_mark(merc: Battler, state: BattleState) -> Dictionary:
	return {"ap": merc.current_ap, "excess": merc.excess_ap, "pool": state.get_pace_pool(merc),
		"ep": merc.current_ep, "cell": state.pos3(merc)}


#True when a hold row's walk spent nothing and left the merc on its cell: the next slot would choose the same hold.
static func hold_stalled(merc: Battler, decision: Dictionary, state: BattleState, mark: Dictionary) -> bool:
	return bool(decision.get("watch", false)) and slot_mark(merc, state) == mark


#A plain pass or a hold-back row gives way to a breach strike when the merc has been cut off long enough.
static func breach_over(merc: Battler, decision: Dictionary, enemies: Array[Battler], valid_targets: Array[Battler],
		state: BattleState, movement_blocked: bool) -> Dictionary:
	var plain_pass: bool = (decision["type"] == "pass" or decision["type"] == "none") \
		and str(decision.get("action_name", "")) == ""
	if not plain_pass and not is_hold_decision(decision):
		return decision
	var breach := breach_decision(merc, enemies, valid_targets, state, movement_blocked)
	return decision if breach.is_empty() else breach


#True for a hold-back row's decision: its watch walk or its pass on the held cell.
static func is_hold_decision(decision: Dictionary) -> bool:
	return bool(decision.get("watch", false)) or (str(decision.get("type", "")) == "pass"
		and ActionDispatcher.HOLDBACK_ROWS.has(str(decision.get("action_name", ""))))


#AP to strike an obstacle: the attack_obstacle row's cost, else an Attack's.
static func breach_cost(merc: Battler, state: BattleState) -> int:
	var base: int = SpecialActionSystem.row_ap(merc, "attack_obstacle")
	return state.get_cost(merc, "attack_obstacle", base if base > 0 else ATTACK_BASE_AP)


#A battler with no target for BREACH_TURNS turns strikes the obstacle beside it that stands nearer the closest
#enemy than it does, so a sealed tunnel or lair opens; when the rubble on the route is further off it walks to it.
#{} when it has a target, no such obstacle or too little AP.
static func breach_decision(merc: Battler, enemies: Array[Battler], valid_targets: Array[Battler],
		state: BattleState, movement_blocked: bool = false) -> Dictionary:
	if state.battlefield == null or not valid_targets.is_empty() or enemies.is_empty():
		return {}
	if int(state.no_target_turns.get(merc, 0)) < BREACH_TURNS or not state.can_afford(merc, breach_cost(merc, state)):
		return {}
	var foe: Battler = MovementDecider.closest_enemy(merc, enemies, state)
	if foe == null:
		return {}
	var at: Vector2i = state.get_position(merc)
	var obs: Dictionary = CaveInSystem.breach_target(state, merc)
	if obs.is_empty():
		obs = breach_obstacle(state, at, state.get_floor(merc), state.get_position(foe))
	if not obs.is_empty():
		return {"type": "breach", "action_name": "attack_obstacle", "target": null, "obs": obs}
	if movement_blocked or state.get_floor(merc) != 0:
		return {}
	var route: Array[Vector2i] = CaveInSystem.breach_cells(state.battlefield, at, state.get_position(foe))
	if route.is_empty():
		return {}
	var first: Vector2i = route[0]
	var stand := PathHelper.nearest_passable_to(Vector3i(first.x, first.y, 0), state.battlefield,
		{"merc_size": int(merc.stats.get("size", 1)), "state": state, "merc": merc})
	if Vector2i(stand.x, stand.y) == at:
		return {}
	return {"type": "move_to_obstacle", "action_name": "Move Close", "target": null,
		"obstacle_pos": Vector2i(stand.x, stand.y)}


#The first breakable obstacle beside at that stands nearer goal than at; {} when there is none.
static func breach_obstacle(state: BattleState, at: Vector2i, floor_no: int, goal: Vector2i) -> Dictionary:
	var near: int = Pathfinder.chebyshev2(at, goal)
	for d8: Vector2i in PathCost.DIRS8:
		var cell: Vector2i = at + d8
		if Pathfinder.chebyshev2(cell, goal) >= near:
			continue
		var obs: Dictionary = state.battlefield.get_obs(cell, floor_no)
		if obs.is_empty() or str(obs.get("cell_type", "")) == "wall":
			continue
		var data: ObstacleData = obs.get("data") as ObstacleData
		if data == null or data.passthrough or data.ramp or data.health == 0:
			continue
		if PathCost.is_shut_door(state.battlefield, Vector3i(cell.x, cell.y, floor_no)) or DungeonLocks.is_locked(obs):
			continue
		return obs
	return {}


static func _strike_breach(merc: Battler, decision: Dictionary, state: BattleState, enhancements: int) -> Array[String]:
	state.spend_ap(merc, breach_cost(merc, state))
	state.record_action(merc, "attack_obstacle")
	_breach_hit = true
	if EncounterLogger.is_active():
		var data: ObstacleData = (decision["obs"] as Dictionary).get("data") as ObstacleData
		EncounterLogger.log_verbose("BREACH: %s strikes %s toward the nearest enemy" % [merc.merc_name,
			data.obstacle_name if data != null else "an obstacle"])
	return ObstacleAttack.attack_obstacle_at(merc, state, decision["obs"] as Dictionary, enhancements)


#A creature's area or dive row runs on the aim its choice scored; any other decision passes through unchanged.
static func _chosen_aim(merc: Battler, decision: Dictionary, state: BattleState) -> Dictionary:
	var action: EffectAction = decision.get("effect") as EffectAction
	var aim: Dictionary = CreatureChoice.take_aim(merc, action)
	if action == null or not (aim.has("cells") or aim.has("rect")):
		return decision
	var hits: Array[Battler] = CreatureValue.aim_members(merc, action, state, aim)
	if hits.is_empty():
		return decision
	var out: Dictionary = decision.duplicate()
	out["aim"] = aim
	out["hits"] = hits
	if action.dive:
		out["target"] = EffectAction.struck_target(merc, [], hits, state)
	return out


#True for a Monster holding a multi row or an effect row that rolls other than with its weapon.
static func is_creature(merc: Battler) -> bool:
	if not (merc is Monster) or merc.action_set == null:
		return false
	for a: ActionData in merc.action_set.actions:
		if a is MultiAction:
			return true
		if a is EffectAction and String((a as EffectAction).roll_spec.get("mode", "")) != "weapon":
			return true
	return false


#A creature with nothing worth doing walks toward the nearest enemy once a turn; a creature that cannot move waits.
static func _forced_close(merc: Battler, decision: Dictionary, enemies: Array[Battler], state: BattleState,
		turn: Dictionary) -> Dictionary:
	var kind: String = String(decision.get("type", ""))
	if not (kind == "pass" or kind == "none") or String(decision.get("action_name", "")) != "":
		return decision
	if bool(turn.get("forced_close", false)) or bool(turn["movement_blocked"]) or state.battlefield == null:
		return decision
	if ConstStates.has_state(merc, ConstStates.GRAPPLED) or PaceBudget.pace_per_move(merc) <= 0:
		return decision
	if not state.can_afford(merc, state.move_cost(merc, "Move Close", MOVE_BASE_AP)):
		return decision
	var nearest: Battler = MovementDecider.closest_enemy(merc, enemies, state)
	if nearest == null or state.distance_to(merc, nearest) <= 1:
		return decision
	var plan: Dictionary = MovementDecider.plan_moves(merc, enemies, state, "Move Close", nearest)
	if int(plan["moves_allowed"]) <= 0:
		return decision
	turn["forced_close"] = true
	var out := {"type": "move", "action_name": "Move Close", "target": nearest, "flank_ally": null,
		"moves_allowed": int(plan["moves_allowed"]), "reserve_ap": int(plan["reserve_ap"])}
	if plan["goal_cell"] != PathTargeter.NO_CELL:
		out["goal_cell"] = plan["goal_cell"]
	return out


#A charge keeps its target for the next slot; any other action ends Charging.
static func _after_slot(merc: Battler, decision: Dictionary, turn: Dictionary) -> void:
	var action: ActionData = decision.get("effect", decision.get("multi")) as ActionData
	if action != null and action.charge and decision.get("target") is Battler:
		turn["current_target"] = decision["target"]
	ChargeMover.after_action(merc, action)


#Whip Choke and the end-of-turn bookkeeping that close the merc's turn.
static func _end_turn(merc: Battler, state: BattleState, lines: Array[String],
		weapon_action_taken: bool) -> void:
	#Whip Choke: spend:ap:1:direct:1:grappled_target; spend 1 AP for 1 Direct damage to whip-grappled target
	lines.append_array(ActionDispatcher.do_whip_choke_ap_spend(merc, state))

	merc.active_states.erase("attack_ap_reduction")
	#Great Axe Overextension holds its pace of reach open until the merc's next turn start.
	if not merc.active_states.has("reach_bonus_until_round"):
		merc.active_states.erase("weapon_stat_melee_range_bonus")
	merc.active_states.erase("thrown_extended_range_bonus")
	if merc.temp_rep > 0:
		merc.current_rep -= mini(merc.current_rep, merc.temp_rep)
		merc.temp_rep = 0
	FleeSystem.hold(merc, state)
	lines.append_array(StateInfliction.end_of_turn(merc, state))
	if not state.zones.is_empty():
		BattleZones.on_turn_end(state, merc, lines)
	ChargeMover.clear(merc)
	state.end_of_turn(merc, weapon_action_taken)
	if merc.excess_ap > 0:
		lines.append("  %s +[color=purple]%d[/color] ExAP" % [BattleState.colored_name(merc, state), merc.excess_ap])
	lines.append("")


#Verbose only: names why each enemy failed the attack test when nothing could be targeted.
static func _log_no_valid_targets(merc: Battler, enemies: Array[Battler],
		state: BattleState) -> void:
	for e: Battler in enemies:
		EncounterLogger.log_verbose("NO_VALID_TARGET: %s rejected %s - %s" % [
			merc.merc_name, e.merc_name, _attack_block_reason(merc, e, state)])


#Records what the chosen decision carries: move blocks, the door to open and the weapon cell to walk to.
static func _apply_decision_state(merc: Battler, decision: Dictionary, state: BattleState, turn: Dictionary) -> void:
	if decision.has("move_blocks"):
		(turn["blocked_targets"] as Dictionary).merge(decision["move_blocks"] as Dictionary, true)
	if decision.has("interact_cell"):
		state.pending_interact[merc] = decision["interact_cell"]
	if str(decision.get("type", "")) == "move_to_pickup":
		merc.active_states["target_weapon_pos"] = decision["weapon_pos"]


#Tallies the action the merc chose by its action_name, for the Merc Viewer's times used column. The use listener
#also hears pass and none picks; the viewer tally does not.
static func _count_action_use(merc: Battler, decision: Dictionary) -> void:
	var name: String = String(decision.get("action_name", ""))
	var type: String = String(decision.get("type", ""))
	if name == "" or type == "rescue_retry":
		return
	if use_listener.is_valid():
		use_listener.call(merc, name)
	if type == "pass" or type == "none" or not (merc is MercenaryData):
		return
	var m: MercenaryData = merc as MercenaryData
	m.action_uses[name] = int(m.action_uses.get(name, 0)) + 1


#A turn lost to a state banks none of its AP: the skip branches zero current_ap before the turn ends.
static func process_start_of_turn_states(merc: Battler, state: BattleState, lines: Array[String]) -> bool:
	merc.advantage_immune = false
	if not state.zones.is_empty():
		BattleZones.on_turn_start(state, merc, lines)
	var skip_states: Array[String] = _skip_turn_states(merc)
	if not skip_states.is_empty():
		lines.append("  %s is %s and cannot act!" % [
			BattleState.colored_name(merc, state), skip_states[0].to_lower()])
		for skip_name: String in skip_states:
			if state.get_state_timer(merc, skip_name).is_empty():
				StateCascade.remove_state(merc, skip_name)
				StateInfliction.note_removed(merc, skip_name, state, "time")
		merc.current_ap = 0
		return true

	if ConstStates.has_state(merc, ConstStates.DYING):
		run_death_test(merc, state, lines)
		var lost := ConstStates.has_state(merc, ConstStates.DYING) or merc.is_dead
		if lost:
			merc.current_ap = 0
		return lost

	lines.append_array(CavernRules.breath_turn_start(merc, state))
	lines.append_array(BattleStateUpdater.apply_dot_effects(merc, state))
	if ConstStates.has_state(merc, ConstStates.REGENERATING) \
			or ConstStates.has_state(merc, ConstStates.REGENERATING_GREATER):
		ConstStates.apply_regen(merc, lines)

	if not merc.off_field and StateEffects.is_blocked(merc, "action:all"):
		lines.append("  %s is %s and cannot act!" % [
			BattleState.colored_name(merc, state), _all_block_state(merc).to_lower()])
		merc.current_ap = 0
		return true
	return merc.off_field


#The held state whose block token stops every action; "shocked" when none names itself.
static func _all_block_state(merc: Battler) -> String:
	for effect: Dictionary in StateEffects.active_effects(merc, "block"):
		var token: String = str(effect["token"])
		if token.begins_with("block:action:all"):
			return str(effect["state"])
	return "shocked"


#Names of the held states that carry skip_turn, in the order the merc holds them.
static func _skip_turn_states(merc: Battler) -> Array[String]:
	var out: Array[String] = []
	for effect: Dictionary in StateEffects.active_effects(merc, "skip_turn"):
		var state_name: String = str(effect["state"])
		if not out.has(state_name):
			out.append(state_name)
	return out


static func run_death_test(merc: Battler, state: BattleState, lines: Array[String]) -> void:
	var max_hp := int(merc.stats.get("maximum_hit_points", 1))
	var effective_max: int = max_hp - merc.death_test_hp_loss - merc.rot_hp_loss - merc.suffocation_hp_loss
	var killer: Battler = state.dying_source.get(merc, null)
	if effective_max <= 0:
		BattleStateUpdater.kill(merc, killer, state, lines, "  %s dies!" % BattleState.colored_name(merc, state),
			"DEATH CONFIRMED: %s - max HP exhausted by death test failures" % merc.merc_name, false)
		return
	var cheat_death := floorf(float(merc.stats.get("cheat_death", 0.0)))
	var any_success := false
	var new_failures := 0
	var rolls: Array[int] = []
	for _i: int in range(effective_max):
		var roll := randi_range(1, 100)
		rolls.append(roll)
		if float(roll) <= cheat_death:
			any_success = true
		else:
			new_failures += 1
	var successes := effective_max - new_failures
	if merc.campaign_uid() > 0:
		LifepathTally.record_cheat_death(merc as MercenaryData, successes, any_success)
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("CHEAT DEATH ROLL (%s): rolls=%s vs %.0f%% -> %d success %d fail -> %s" % [
			BattleState.colored_name(merc, state), str(rolls), cheat_death,
			successes, new_failures,
			"PASS" if any_success else "FAIL"])
	merc.death_test_hp_loss += new_failures
	if any_success:
		merc.current_hp = 1
		StateCascade.remove_state(merc, ConstStates.DYING)
		StateInfliction.note_removed(merc, ConstStates.DYING, state, "death_test")
		state.dying_source.erase(merc)
		lines.append("  %s makes a miraculous recovery!" % BattleState.colored_name(merc, state))
	else:
		var new_effective: int = max_hp - merc.death_test_hp_loss - merc.rot_hp_loss - merc.suffocation_hp_loss
		if new_effective <= 0:
			BattleStateUpdater.kill(merc, killer, state, lines, "  %s dies!" % BattleState.colored_name(merc, state),
				"DEATH CONFIRMED: %s - cheat death failed, max HP exhausted (total failures=%d)" % [
					merc.merc_name, merc.death_test_hp_loss], false)
		else:
			lines.append("  %s is still dying! (Max HP reduced to %d)" % [BattleState.colored_name(merc, state), new_effective])


static func can_attack_target(
		attacker: Battler,
		target: Battler,
		state: BattleState) -> bool:
	return _attack_block_reason(attacker, target, state, true) == ""


#True when the battler's action set holds an enabled AttackThrow row; a battler without one fights in melee only.
static func can_throw(battler: Battler) -> bool:
	if battler.action_set == null:
		return true
	for action: ActionData in battler.action_set.actions:
		if action.enabled and not action.is_reactive and action.action_name == "AttackThrow":
			return true
	return false


#Why attacker cannot attack target now, empty when it can; log_checks writes the RANGE CHECK verbose line.
static func _attack_block_reason(attacker: Battler, target: Battler, state: BattleState,
		log_checks: bool = false) -> String:
	if RescueSystem.shelters(state, target):
		return "sheltered"
	if HuntNotice.hides(state, attacker, target):
		return "hidden"
	if not ShapeshiftSystem.recognizes(attacker, target):
		return "unrecognized"
	if state.battlefield == null:
		return ""
	var weapon := attacker.equipped_weapon
	var dist := state.distance_to(attacker, target)
	var melee_range := WeaponArmorPerkLibrary.melee_reach(attacker)
	var throws := can_throw(attacker)
	var mode := "melee"
	if weapon != null and weapon.is_ranged:
		mode = "ranged" if attacker.ammo_loaded > 0 else "no_ammo_melee"
	elif weapon != null and weapon.is_throwable and throws and dist > melee_range:
		mode = "thrown"
	var los: Dictionary = LineOfSight.check(state, attacker, target)
	if not (los["visible"] as bool):
		_log_range_check(log_checks, attacker, target, dist, 0, mode, "no_los")
		var floors := ""
		if state.get_floor(attacker) != state.get_floor(target):
			floors = " floor a=%d t=%d" % [state.get_floor(attacker), state.get_floor(target)]
		return "no_los blocker=%s%s" % [str(los["blocker"]), floors]
	if weapon == null:
		_log_range_check(log_checks, attacker, target, dist, MELEE_RANGE, "melee",
			"OK" if dist <= MELEE_RANGE else "out_of_range")
		if dist <= MELEE_RANGE:
			return ""
		return "out_of_range dist=%d range=%d" % [dist, MELEE_RANGE]
	if weapon.string_snapped:
		_log_range_check(log_checks, attacker, target, dist, 0, mode, "string_snapped")
		return "string_snapped"
	if weapon.is_ranged:
		if attacker.ammo_loaded <= 0:
			_log_range_check(log_checks, attacker, target, dist, melee_range, "no_ammo_melee",
				"OK" if dist <= melee_range else "out_of_range")
			return "" if dist <= melee_range else "no_ammo"
		if attacker.weapon_misfired:
			_log_range_check(log_checks, attacker, target, dist, 0, "ranged", "misfired")
			return "misfired"
		var r_bands := WeaponArmorPerkLibrary.ranged_ranges(attacker, weapon)
		var ranged_range: int = int(r_bands["extended"])
		#An overcharged shell cannot reach past the intended band.
		if bool(attacker.active_states.get("shotgun_overcharged", false)):
			ranged_range = int(r_bands["intended"])
		var ranged_ok: bool = ranged_range <= 0 or dist <= ranged_range
		_log_range_check(log_checks, attacker, target, dist, maxi(0, ranged_range), "ranged",
			"OK" if ranged_ok else "out_of_range")
		if ranged_ok:
			return ""
		return "out_of_range dist=%d intended=%d max=%d" % [dist, int(r_bands["intended"]), ranged_range]
	if weapon.is_throwable and throws:
		if dist <= melee_range:
			_log_range_check(log_checks, attacker, target, dist, melee_range, "melee", "OK")
			return ""
		var t_ranges := ThrownWeaponRules.thrown_ranges(attacker, weapon)
		var throw_ext: int = int(t_ranges["extended"])
		var throw_max: int = throw_ext
		if throw_max > 0:
			throw_max += WeaponArmorPerkLibrary.perk_throw_bonus(attacker)
		var throw_ok: bool = throw_max > 0 and dist <= throw_max
		_log_range_check(log_checks, attacker, target, dist, maxi(0, throw_max), "thrown",
			"OK" if throw_ok else "out_of_range")
		if throw_ok:
			return ""
		if throw_ext > 0:
			return "out_of_throw_range dist=%d intended=%d max=%d" % [dist, int(t_ranges["intended"]), throw_ext]
		return "no_throw_plan dist=%d max=%d" % [dist, throw_ext]
	if dist > melee_range and throws and ThrownWeaponRules.object_throw_allowed(attacker, weapon, target, state) \
			and bool(ThrownWeaponRules.should_throw(
				attacker, weapon, target, state.get_enemies(attacker), state, false)["throw"]):
		_log_range_check(log_checks, attacker, target, dist,
			int(ThrownWeaponRules.thrown_ranges(attacker, weapon)["extended"]), "object_throw", "OK")
		return ""
	_log_range_check(log_checks, attacker, target, dist, melee_range, "melee",
		"OK" if dist <= melee_range else "out_of_range")
	if dist <= melee_range:
		return ""
	return "out_of_range dist=%d range=%d" % [dist, melee_range]


static func _log_range_check(enabled: bool, attacker: Battler, target: Battler, dist: int,
		range_paces: int, mode: String, result: String) -> void:
	if not enabled or not EncounterLogger.is_active():
		return
	EncounterLogger.log_verbose("RANGE CHECK: %s->%s dist=%d vs range=%d mode=%s - %s" % [
		attacker.merc_name, target.merc_name, dist, range_paces, mode, result])


#Drops last_target at turn start once that merc is gone from the live enemy list.
static func _prune_last_target(merc: Battler, state: BattleState) -> void:
	var last: Battler = merc.active_states.get("last_target") as Battler
	if last == null:
		return
	for enemy: Battler in state.get_enemies(merc):
		if enemy == last and BattleState._is_alive(enemy):
			return
	merc.active_states.erase("last_target")
