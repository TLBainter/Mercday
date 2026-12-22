class_name MonsterCoreTests

#Mercs against Monster combatants through the battle core. Run: godot --headless --path . -- --monster-core-tests

const SEEDS: Array[int] = [11, 23, 37, 41]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_identity(res)
	await _case_battles(res)
	_case_flee(res)
	_case_infliction(res)
	_case_checks(res)
	_case_critical(res)
	_case_aid_and_turn_end(res)
	_case_encounter_xp(res)
	_case_gear_restore(res)
	_case_rescue_credit(res)
	_case_kills_and_death_test(res)
	_case_traits_and_called_shots(res)
	_case_kind_sets(res)
	_case_battle_ap(res)
	_case_lost_turn_ap(res)
	_case_dodge_dice_cap(res)
	await _case_generated_battles(res)
	return TestFixtures.summarize(res, "MONSTER CORE")


#Two generated level 5 mercs against the given monsters on a flat field, created the way contracts create battles.
static func _state(monsters: Array[Monster]) -> BattleState:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	return BattleState.create(mercs, monsters, TestFixtures.exterior_field())


static func _case_identity(res: Dictionary) -> void:
	var m: Monster = TestFixtures.monster("Grendel", 7)
	TestFixtures.check(res, "monster has no campaign identity", m.campaign_uid() == 0, "uid=%d" % m.campaign_uid())
	TestFixtures.check(res, "monster carries no xp", not ("xp" in m))
	TestFixtures.check(res, "monster level sits only on the stats",
		not ("level" in m) and int(m.stats.get("level", 0)) == 7, "stat=%s" % str(m.stats.get("level")))
	var def: Dictionary = CheckSystem.check_def(["vigor"], [], "vigor")
	def["knowledges"] = ["Survival"]
	def["tools"] = ["Rope"]
	var result: Dictionary = CheckSystem.make_check(m, def)
	var used_gear: bool = false
	for key: Variant in m.use_counts:
		used_gear = used_gear or str(key).begins_with("knowledge:") or str(key).begins_with("tool:")
	TestFixtures.check(res, "a monster check names knowledges and tools but gains no bonus or use",
		int(result["k_bonus"]) == 0 and int(result["t_bonus"]) == 0 and not used_gear, "uses=%s" % str(m.use_counts))
	TestFixtures.check(res, "a new monster carries the default action set", Monster.new().action_set is MercActionSet)
	TestFixtures.check(res, "monster stats come from the sheet", int(m.stats.get("maximum_hit_points", 0)) > 0
		and m.current_hp == int(m.stats.get("maximum_hit_points", 0)), "hp=%d" % m.current_hp)


static func _case_battles(res: Dictionary) -> void:
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	for i: int in range(SEEDS.size()):
		seed(SEEDS[i])
		var monsters: Array[Monster] = [TestFixtures.monster("Grendel", 6, {"size": 2 if i % 2 == 1 else 1})]
		if i >= 2:
			monsters.append(TestFixtures.monster("Wyrm", 4))
		var state: BattleState = _state(monsters)
		var lines: Array[String] = []
		var result: Dictionary = await AutoBattle.run_battle(state, func(l: String) -> void: lines.append(l), "Hunt")
		var label: String = "seed %d" % SEEDS[i]
		TestFixtures.check(res, label + " battle runs to an end", result.has("winner") and int(result["rounds"]) > 0,
			"result=%s" % str(result))
		var touched: bool = false
		for mon: Monster in monsters:
			touched = touched or mon.current_hp < int(mon.stats.get("maximum_hit_points", 0)) \
				or state.damage_dealt_total.has(mon)
		TestFixtures.check(res, label + " the monsters fight", touched, "lines=%d" % lines.size())
		var monster_uids: bool = true
		var default_sets: bool = true
		for mon: Monster in monsters:
			monster_uids = monster_uids and mon.campaign_uid() == 0
			default_sets = default_sets and mon.action_set is MercActionSet
		TestFixtures.check(res, label + " monsters keep no campaign identity", monster_uids)
		TestFixtures.check(res, label + " monsters take the default action set", default_sets)
	EncounterLogger.suppressed = saved


static func _case_flee(res: Dictionary) -> void:
	var hurt: Monster = TestFixtures.monster("Grendel")
	var whole: Monster = TestFixtures.monster("Wyrm")
	var state: BattleState = _state([hurt, whole] as Array[Monster])
	hurt.current_hp = 0
	hurt.is_dead = true
	var missing: float = FleeSystem.missing_percent(state.teams[1] as Array, state)
	TestFixtures.check(res, "monsters count toward the flee average", absf(missing - 50.0) < 0.01, "missing=%.2f" % missing)
	whole.flee_intent = true
	StateCascade.apply_state(whole, ConstStates.TERRIFIED, null, "", "test")
	var spread: float = FleeSystem.spread(hurt, state)
	TestFixtures.check(res, "a fleeing monster counts toward the flee spread", spread > 0.0, "spread=%.2f" % spread)
	var lines: Array[String] = []
	FleeSystem.start_of_turn(whole, state, lines)
	FleeSystem.stop(whole)
	TestFixtures.check(res, "a monster stops fleeing", not whole.flee_intent)


static func _case_infliction(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	var state: BattleState = _state([mon] as Array[Monster])
	var merc: Battler = (state.teams[0] as Array)[0]
	var afflicted: bool = false
	for _i: int in range(20):
		StateInfliction.inflict(mon, ConstStates.BURNING, "Resist:Vigor:99", "3", "Resist:Vigor:1:End Turn", merc, state)
		if ConstStates.has_state(mon, ConstStates.BURNING):
			afflicted = true
			break
	TestFixtures.check(res, "a merc inflicts a state on a monster", afflicted)
	var hit_merc: bool = false
	for _i: int in range(20):
		StateInfliction.inflict(merc, ConstStates.TERRIFIED, "Resist:Vigor:99", "3", "Resist:Vigor:1:End Turn", mon, state)
		if ConstStates.has_state(merc, ConstStates.TERRIFIED):
			hit_merc = true
			break
	TestFixtures.check(res, "a monster inflicts a state on a merc", hit_merc)
	var spec: Dictionary = StateInfliction.parse_resist("Resist:Vigor:1")
	TestFixtures.check(res, "no beau support between a monster and a merc",
		StateInfliction.support_enhancements(mon, merc, spec) == 0 and StateInfliction.support_enhancements(merc, mon, spec) == 0)
	var told: String = StateInfliction.narrate(mon, ConstStates.BURNING, merc, state, "afflict_text")
	var plain: String = StateText.narrate_text(ConstStates.BURNING, "afflict_text", BattleState.colored_name(mon, state),
		BattleState.colored_name(merc, state), "")
	TestFixtures.check(res, "a monster state text names no beau", told == plain, "text=%s" % told)
	var timed: Array = CampaignTimers.get_timed_states(state, mon)
	TestFixtures.check(res, "a monster state timer is tracked", not afflicted or timed.has(ConstStates.BURNING),
		"timed=%s" % str(timed))
	StateInfliction.end_of_turn(mon, state)
	var burning: bool = ConstStates.has_state(mon, ConstStates.BURNING)
	TestFixtures.check(res, "a monster turn end keeps state and timer together",
		burning == not state.get_state_timer(mon, ConstStates.BURNING).is_empty(), "burning=%s" % str(burning))
	StateCascade.remove_state(merc, ConstStates.TERRIFIED)
	var held: bool = StateCascade.apply_state(merc, ConstStates.GRAPPLED, mon, "", "test")
	mon.current_hp = 0
	mon.is_dead = true
	var released: Array[String] = []
	StateInfliction.release_held_by(mon, state, released)
	TestFixtures.check(res, "a dead monster releases the merc it grappled",
		held and not ConstStates.has_state(merc, ConstStates.GRAPPLED) and released.size() == 1,
		"held=%s lines=%s" % [str(held), str(released)])


static func _case_checks(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	var state: BattleState = _state([mon] as Array[Monster])
	var merc: Battler = (state.teams[0] as Array)[0]
	var def: Dictionary = CheckSystem.check_def(["vigor"], [], "vigor")
	var result: Dictionary = CheckSystem.make_check(mon, def)
	TestFixtures.check(res, "a monster makes a check", result.has("successes"), "result=%s" % str(result))
	var resist: Dictionary = StateInfliction.resist_check(mon, StateInfliction.parse_resist("Resist:Vigor:1"))
	TestFixtures.check(res, "a monster makes a resist check", resist.has("passed"))
	var luck: Dictionary = CheckSystem.make_check(mon, CheckSystem.luck_def("luck", []))
	TestFixtures.check(res, "a monster makes a luck check", luck.has("successes"))
	var opposed: Dictionary = CheckSystem.opposed_check(merc, mon, def)
	var reverse: Dictionary = CheckSystem.opposed_check(mon, merc, def)
	TestFixtures.check(res, "a merc and a monster make an opposed check", opposed.has("a_wins") and reverse.has("a_wins"))
	TestFixtures.check(res, "a monster's check chance reads its stats", CheckSystem.expected_success_chance(mon, def, 1) > 0.0)


static func _case_critical(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	var def: Dictionary = CheckSystem.check_def(["vigor"], [], "vigor")
	var result: Dictionary = CheckSystem.make_check(mon, def)
	var was_banking: bool = CriticalSuccessSystem.banking
	CriticalSuccessSystem.banking = true
	var banked: String = CriticalSuccessSystem.on_critical(mon, result, def)
	CriticalSuccessSystem.banking = false
	var applied: String = CriticalSuccessSystem.on_critical(mon, result, def)
	CriticalSuccessSystem.banking = was_banking
	TestFixtures.check(res, "a monster never rolls a critical reward", banked == "" and applied == "",
		"banked=%s applied=%s" % [banked, applied])


static func _case_aid_and_turn_end(res: Dictionary) -> void:
	var helper: Monster = TestFixtures.monster("Grendel")
	var scared: Monster = TestFixtures.monster("Wyrm")
	var state: BattleState = _state([helper, scared] as Array[Monster])
	state.set_pos3(helper, Vector3i(10, 10, 0))
	state.set_pos3(scared, Vector3i(11, 10, 0))
	StateCascade.apply_state(scared, ConstStates.TERRIFIED, null, "", "test")
	helper.current_ap = 6
	var action: Dictionary = {"action_name": "aid_ally", "target": scared, "state_name": ConstStates.TERRIFIED}
	var lines: Array[String] = SpecialActionSystem.execute(action, helper, state, {})
	TestFixtures.check(res, "a monster aids a monster ally", not lines.is_empty(), "lines=%d" % lines.size())
	state.end_of_turn(helper, false)
	var merc: Battler = (state.teams[0] as Array)[0]
	state.end_of_turn(merc, false)
	TestFixtures.check(res, "turn end runs for a monster and a merc", helper.current_ap == 0 and merc.current_ap == 0)


static func _case_encounter_xp(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel", 5)
	var team: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var hunter: MercenaryData = team[0]
	hunter.merc_uid = CampaignKnowledge.next_uid()
	var xp0: int = hunter.xp
	mon.current_hp = 0
	mon.is_dead = true
	var dealt: Dictionary = {hunter: {mon: 10}}
	var lines: Array[String] = ExperienceSystem.award_encounter(team, [mon], dealt, "Hunt")
	TestFixtures.check(res, "a slain monster pays its level's xp", hunter.xp - xp0 == ExperienceSystem.enemy_xp(5, 5),
		"gained=%d lines=%s" % [hunter.xp - xp0, str(lines)])


static func _case_gear_restore(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	var ammo: AmmoData = DataManager.ammo_ordinary_common[0] as AmmoData
	var bow: WeaponData = TestFixtures.weapon(str(ammo.compatible[0]))
	bow.is_ranged = true
	mon.equipped_weapon = bow
	mon.current_hp = 1
	BattleState.restore_pools(mon)
	TestFixtures.check(res, "restoring a monster refills hp and draws starting ammo",
		mon.current_hp == int(mon.stats.get("maximum_hit_points", 0)) and mon.ammo_loaded_type != "",
		"hp=%d ammo=%s" % [mon.current_hp, mon.ammo_loaded_type])
	var suit := ArmorData.new()
	suit.armor_type = "Hide"
	suit.protection = ["Strike"]
	mon.inventory.append({"type": "armor", "data": suit})
	ChestLoot.wear_carried_armor(mon)
	TestFixtures.check(res, "a monster puts on carried armor", mon.equipped_armor == suit
		and mon.inventory.is_empty() and mon.passive_effects.has("protected:strike"), "effects=%s" % str(mon.passive_effects))
	var state: BattleState = _state([TestFixtures.monster("Wyrm")] as Array[Monster])
	var fresh: Monster = (state.teams[1] as Array)[0]
	var cost: int = ActionDispatcher.cheapest_action_cost(fresh, state)
	TestFixtures.check(res, "a monster has an action cost before its first turn", cost > 0, "cost=%d" % cost)


static func _case_rescue_credit(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	var state: BattleState = _state([mon] as Array[Monster])
	state.rescue = {"role_credit": {}}
	LifepathTally.clear()
	RescueSystem.credit_role(state, "picker", mon)
	TestFixtures.check(res, "crediting a monster marks the role and tallies no kill",
		(state.rescue["role_credit"] as Dictionary).has("picker") and LifepathTally._data.is_empty(),
		"tally=%s" % str(LifepathTally._data))
	var merc: MercenaryData = (state.teams[0] as Array)[0] as MercenaryData
	RescueSystem.credit_role(state, "escort", merc)
	TestFixtures.check(res, "crediting a merc tallies a kill", LifepathTally.kill_count(merc) == 1,
		"kills=%d" % LifepathTally.kill_count(merc))
	LifepathTally.clear()


static func _case_kills_and_death_test(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	var state: BattleState = _state([mon] as Array[Monster])
	var merc: MercenaryData = (state.teams[0] as Array)[0] as MercenaryData
	var other: MercenaryData = (state.teams[0] as Array)[1] as MercenaryData
	LifepathTally.clear()
	var lines: Array[String] = CombatApplicator.apply_damage(mon, merc, 3, "Strike", state, 0, true)
	TestFixtures.check(res, "a monster hit tallies damage taken on the merc only",
		LifepathTally.damage_taken_total(merc) > 0 and LifepathTally._data.size() == 1,
		"taken=%d lines=%s" % [LifepathTally.damage_taken_total(merc), str(lines)])
	var kill_lines: Array[String] = []
	BattleStateUpdater.kill(other, mon, state, kill_lines, "dead", "dead")
	TestFixtures.check(res, "a monster kill tallies nothing for the monster",
		other.is_dead and LifepathTally.kill_count(merc) == 0, "kills=%d" % LifepathTally.kill_count(merc))
	BattleStateUpdater.kill(mon, merc, state, kill_lines, "dead", "dead")
	TestFixtures.check(res, "a merc kill on a monster is tallied", mon.is_dead and LifepathTally.kill_count(merc) == 1,
		"kills=%d" % LifepathTally.kill_count(merc))
	var dier: Monster = TestFixtures.monster("Wyrm")
	var state2: BattleState = _state([dier] as Array[Monster])
	dier.stats["cheat_death"] = 100.0
	var size_before: int = LifepathTally._data.size()
	var death_lines: Array[String] = []
	AutoBattle.run_death_test(dier, state2, death_lines)
	TestFixtures.check(res, "a monster cheat death roll passes and tallies nothing",
		not dier.is_dead and LifepathTally._data.size() == size_before, "dead=%s" % str(dier.is_dead))
	AutoBattle._count_action_use(dier, {"action_name": "melee_attack", "type": "attack"})
	TestFixtures.check(res, "a monster keeps no action use tally", not ("action_uses" in dier))
	LifepathTally.clear()


static func _case_traits_and_called_shots(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	var state: BattleState = _state([mon] as Array[Monster])
	var merc: Battler = (state.teams[0] as Array)[0]
	var ctx: Dictionary = {"state": state}
	TestFixtures.check(res, "a monster has no beau target", TraitEffects.resolve_targets("beau", mon, ctx).is_empty())
	TestFixtures.check(res, "a monster has no bonds", TraitRuntime._bond_uid(mon, "beau") == 0
		and not TraitRuntime._condition_passes("beau_present", mon, ctx)
		and not TraitRuntime._condition_passes("beau_absent", mon, ctx)
		and TraitRuntime._condition_passes("buddy_absent", mon, ctx))
	TestFixtures.check(res, "a lifepath called shot is never valid on a monster",
		not CalledShotSystem.is_valid(merc, mon, "face", state))
	LifepathTally.clear()
	var lines: Array[String] = []
	var landed: bool = CalledShotSystem._apply_state(mon, merc, ConstStates.TERRIFIED, 2, state, lines)
	TestFixtures.check(res, "a monster called shot state lands and tallies nothing",
		landed == ConstStates.has_state(merc, ConstStates.TERRIFIED) and LifepathTally._data.is_empty(),
		"landed=%s" % str(landed))


static func _set_names(action_set: MercActionSet) -> Array[String]:
	var out: Array[String] = []
	for a: ActionData in action_set.actions:
		out.append(a.action_name)
	return out


static func _case_kind_sets(res: Dictionary) -> void:
	var def := MonsterDef.new()
	def.kind = "Plain Beast"
	var names: Array[String] = _set_names(def.action_set())
	var want: Array[String] = ["pass", "break_free", "get_up", "seek_cover", "Move Far", "Move Close", "Advantage Attack",
		"Monster Attack"]
	TestFixtures.check(res, "a kind with no rows of its own takes the standard monster set in sheet order", names == want,
		str(names))
	TestFixtures.check(res, "the kind id joins the set lookup", def.action_set_ids() == ["monster", "plain_beast"],
		str(def.action_set_ids()))
	TestFixtures.check(res, "a kind set is one shared instance", def.action_set() == def.action_set())
	def.set_ids = ["Giant Spider", "monster"]
	TestFixtures.check(res, "named set ids replace the kind id", def.action_set_ids() == ["monster", "giant_spider"],
		str(def.action_set_ids()))
	var merc_names: Array[String] = _set_names(ActionSheet.default_set())
	TestFixtures.check(res, "the merc default set holds no monster row", not merc_names.has("Monster Attack")
		and merc_names.has("Move Close") and merc_names.has("pass"), str(merc_names))
	TestFixtures.check(res, "the merc default set keeps the rows it shares with the monster set",
		merc_names.has("break_free") and merc_names.has("get_up") and merc_names.has("Advantage Attack"), str(merc_names))
	var attack: EffectAction = ActionSheet.action("Monster Attack") as EffectAction
	TestFixtures.check(res, "the monster attack is a weapon roll costing 1 AP", attack != null and attack.ap_cost == 1
		and attack.ap_cost_mode == "fixed" and String(attack.roll_spec.get("mode", "")) == "weapon")


static func _case_battle_ap(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	TestFixtures.check(res, "a monster outside battle reads its stat AP", mon.battle_ap == -1
		and mon.max_ap() == int(mon.stats.get("action_points", 5)))
	var state: BattleState = _state([mon] as Array[Monster])
	var merc: Battler = (state.teams[0] as Array)[0]
	TestFixtures.check(res, "monster AP is the opposing mercs plus one", mon.battle_ap == 3 and mon.max_ap() == 3,
		"ap=%d" % mon.battle_ap)
	state.start_of_turn(mon)
	state.start_of_turn(merc)
	TestFixtures.check(res, "a monster turn starts with its battle AP and a merc with its stat AP",
		mon.current_ap == 3 and merc.current_ap == int(merc.stats.get("action_points", 5)),
		"monster=%d merc=%d" % [mon.current_ap, merc.current_ap])
	var attack: EffectAction = ActionSheet.action("Monster Attack") as EffectAction
	var first: int = attack.ap_now(mon, state)
	state.record_action(mon, attack.action_name)
	var second: int = attack.ap_now(mon, state)
	TestFixtures.check(res, "the monster attack costs 1 and climbs by 1 per use", first == 1 and second == 2,
		"first=%d second=%d" % [first, second])
	var move_first: int = state.get_cost(mon, "Move Close", AutoBattle.MOVE_BASE_AP)
	state.record_action(mon, "Move Close")
	var move_second: int = state.get_cost(mon, "Move Close", AutoBattle.MOVE_BASE_AP)
	var merc_move: int = state.get_cost(merc, "Move Close", AutoBattle.MOVE_BASE_AP)
	TestFixtures.check(res, "a monster Move Close costs 1 then 2 while a merc pays the row cost",
		move_first == 1 and move_second == 2 and merc_move == AutoBattle.MOVE_BASE_AP,
		"first=%d second=%d merc=%d" % [move_first, move_second, merc_move])
	mon.ap_debt = 1
	state.start_of_turn(mon)
	TestFixtures.check(res, "ap debt comes off the monster battle AP", mon.current_ap == 2, "ap=%d" % mon.current_ap)
	var dead: Monster = TestFixtures.monster("Wyrm")
	var team: Array[MercenaryData] = TestFixtures.generated_team(3, 5)
	team[2].is_dead = true
	BattleState.create(team, [dead], TestFixtures.exterior_field())
	TestFixtures.check(res, "dead opponents at battle start add no monster AP", dead.battle_ap == 3,
		"ap=%d" % dead.battle_ap)


#A turn lost to Surprised or Shocked banks no AP; AP left after an acting turn, or after a state that blocks nothing, banks.
static func _case_lost_turn_ap(res: Dictionary) -> void:
	var mon: Monster = TestFixtures.monster("Grendel")
	var state: BattleState = _state([mon] as Array[Monster])
	var merc: Battler = (state.teams[0] as Array)[0]
	StateCascade.apply_state(mon, ConstStates.SURPRISED, null, "", "test")
	var surprised := ConstStates.has_state(mon, ConstStates.SURPRISED)
	AutoBattle._execute_turn(mon, state)
	state.start_of_turn(mon)
	TestFixtures.check(res, "a surprised skip banks no AP into the next turn", surprised and mon.excess_ap == 0,
		"held=%s excess=%d" % [surprised, mon.excess_ap])
	StateCascade.apply_state(merc, ConstStates.SHOCKED, null, "", "test")
	var shocked := ConstStates.has_state(merc, ConstStates.SHOCKED)
	AutoBattle._execute_turn(merc, state)
	state.start_of_turn(merc)
	TestFixtures.check(res, "a shocked skip banks no AP into the next turn", shocked and merc.excess_ap == 0,
		"held=%s excess=%d" % [shocked, merc.excess_ap])
	StateCascade.remove_state(merc, ConstStates.SHOCKED)
	state.start_of_turn(merc)
	merc.current_ap = 2
	state.end_of_turn(merc, false)
	TestFixtures.check(res, "AP left after an acting turn still banks", merc.excess_ap == 2, "excess=%d" % merc.excess_ap)
	state.start_of_turn(merc)
	var full_ap: int = merc.current_ap
	StateCascade.apply_state(merc, ConstStates.TERRIFIED, null, "", "test")
	var lines: Array[String] = []
	var blocked: bool = AutoBattle.process_start_of_turn_states(merc, state, lines)
	TestFixtures.check(res, "a state that blocks no turn leaves the turn AP", not blocked and merc.current_ap == full_ap,
		"blocked=%s ap=%d of %d" % [blocked, merc.current_ap, full_ap])


#Generated monsters with the standard monster set fight mercs to an end through their own attack row.
static func _case_generated_battles(res: Dictionary) -> void:
	var def := MonsterDef.new()
	def.kind = "Plain Beast"
	def.display_name = "Brute"
	def.creature_types.append("Beast")
	def.stat_weights = {"cognition": 0, "dexterity": 1, "vigor": 4, "wile": 0}
	def.size = 2
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	var used_attack: bool = false
	var all_ended: bool = true
	for s: int in SEEDS:
		seed(s)
		var req := OpponentRequest.new()
		req.count = 2
		req.fixed_level = 6
		var pack: Array[Monster] = OpponentGenerator.generate_monsters(req, def)
		var state: BattleState = _state(pack)
		var lines: Array[String] = []
		var result: Dictionary = await AutoBattle.run_battle(state, func(l: String) -> void: lines.append(l), "Hunt")
		all_ended = all_ended and result.has("winner") and int(result["rounds"]) > 0
		used_attack = used_attack or lines.any(func(l: String) -> bool: return l.contains("uses Monster Attack"))
	EncounterLogger.suppressed = saved
	TestFixtures.check(res, "generated monster battles run to an end", all_ended)
	TestFixtures.check(res, "generated monsters fight with the monster attack row", used_attack)


#Dodge Reduction from the sheet formula, before any fold or gear bonus.
static func _sheet_dodge_dice(unit: Battler) -> int:
	var s: Dictionary = unit.stats
	return maxi(0, floori(float(s.get("dexterity", 0)) + float(s.get("luck", 0)) / 10.0 - float(s.get("size", 0))))


static func _case_dodge_dice_cap(res: Dictionary) -> void:
	var vampire: Monster = MonsterGenerator.generate(MonsterSheet.def_named("Vampire"), 40, 3.0)
	var cap: int = MonsterStats.defend_reduction(float(vampire.stats.get("size", 0)), 3.0)
	var vampire_dice: int = int(vampire.stats.get("dodge_reduction", -1))
	TestFixtures.check(res, "a high dexterity monster rolls no more dodge dice than its star Defend Reduction",
		_sheet_dodge_dice(vampire) > cap and vampire_dice == cap,
		"sheet %d dice %d cap %d" % [_sheet_dodge_dice(vampire), vampire_dice, cap])
	var rhino: Monster = MonsterGenerator.generate(MonsterSheet.def_named("Rhinoceros"), 9, 5.0)
	var rhino_cap: int = MonsterStats.defend_reduction(float(rhino.stats.get("size", 0)), 5.0)
	var rhino_dice: int = int(rhino.stats.get("dodge_reduction", -1))
	TestFixtures.check(res, "a low dexterity monster keeps its sheet dodge dice under the star cap",
		_sheet_dodge_dice(rhino) <= rhino_cap and rhino_dice == _sheet_dodge_dice(rhino),
		"sheet %d dice %d cap %d" % [_sheet_dodge_dice(rhino), rhino_dice, rhino_cap])
	var merc: MercenaryData = TestFixtures.sheet_merc("Nimble Merc", 5.0, {"max_dexterity": 12, "size": 1})
	var merc_cap: int = MonsterStats.defend_reduction(float(merc.stats.get("size", 0)), 3.0)
	TestFixtures.check(res, "a merc rolls its sheet dodge dice with no star cap",
		int(merc.stats.get("dodge_reduction", -1)) == _sheet_dodge_dice(merc)
		and _sheet_dodge_dice(merc) > merc_cap,
		"sheet %d dice %d" % [_sheet_dodge_dice(merc), int(merc.stats.get("dodge_reduction", -1))])
	var vampire_size: int = int(vampire.stats.get("size", 0))
	var proxy: MercenaryData = TestFixtures.sheet_merc("Vampire Proxy", 5.0,
		{"max_dexterity": 20, "dexterity": 20, "size": vampire_size})
	var proxy_sheet: int = int(proxy.stats.get("dodge_reduction", -1))
	OddsEstimator._defend_as_monster(proxy, 3.0)
	TestFixtures.check(res, "a Vampire odds proxy at 3 stars prices the star capped dodge dice the battle rolls",
		proxy_sheet > cap and int(proxy.stats.get("dodge_reduction", -1)) == cap,
		"sheet %d proxy %d cap %d" % [proxy_sheet, int(proxy.stats.get("dodge_reduction", -1)), cap])
