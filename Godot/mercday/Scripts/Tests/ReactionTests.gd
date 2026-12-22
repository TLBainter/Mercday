class_name ReactionTests

#React To triggers parsed from the sheet and fired at their engine sites by ReactionHooks.
#Run: godot --headless --path . -- --reaction-tests

const HIT_SET: String = "reacthit"
const ALLY_SET: String = "reactally"
const MEND_SET: String = "reactmend"
const REACH_SET: String = "reactreach"
const TURN_SET: String = "reactturn"
const SNAP_SET: String = "reactsnap"
const NEW_TRIGGERS: Array[String] = ["takes_damage", "ally_takes_damage", "enemy_enters_reach", "turn_start"]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	_case_parse(res)
	var sheet: Array[Dictionary] = TsvReader.load_header_rows(ActionSheet.PATH)
	sheet.append_array(_rows())
	var loaded: bool = ActionSheet.load_rows(ActionSheet.COLUMNS, sheet, "reaction fixture", false)
	TestFixtures.check(res, "reaction rows load clean", loaded, str(ActionSheet.errors()))
	if loaded:
		_case_built(res)
		_case_merc_set(res)
		_case_takes_damage(res)
		_case_self_damage(res)
		_case_dying_reactor(res)
		_case_reaction_damage(res)
		_case_attack_row(res)
		_case_ally_takes_damage(res)
		_case_ally_pick(res)
		_case_enters_reach(res)
		_case_enters_reach_move(res)
		_case_enters_reach_execute_move(res)
		_case_enters_reach_jump(res)
		_case_enters_reach_rescue_walk(res)
		_case_turn_start(res)
		await _case_turn_start_engine(res)
	_case_scorer_best(res)
	_case_scorer_pays(res)
	_case_scorer_multi(res)
	_case_scorer_merc(res)
	_case_scorer_move(res)
	ActionSheet.reset()
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, "REACTION")


static func _rows() -> Array[Dictionary]:
	return [
		{"Action": "Spite", "Sets": HIT_SET, "Kind": "effect", "Target": "enemy:1|reach:1", "Roll": "auto|defense:none",
			"Damage": "dmg:1:Impale", "React To": "takes_damage", "_row": 2},
		{"Action": "Avenge", "Sets": ALLY_SET, "Kind": "effect", "Target": "enemy:1|reach:1", "Roll": "auto|defense:none",
			"Damage": "dmg:1:Impale", "React To": "Ally Takes Damage", "_row": 3},
		{"Action": "Mend", "Sets": MEND_SET, "Kind": "effect", "Target": "ally:1|range:6", "Roll": "auto",
			"Remove": "remove:Poisoned", "React To": "ally_takes_damage", "_row": 4},
		{"Action": "Lunge", "Sets": REACH_SET, "Kind": "effect", "Target": "enemy:1|reach:1", "Roll": "auto|defense:none",
			"Damage": "dmg:1:Impale", "React To": "enemy_enters_reach", "_row": 5},
		{"Action": "Brace", "Sets": TURN_SET, "Kind": "effect", "Target": "self", "Roll": "auto",
			"Remove": "remove:Poisoned:on:self", "React To": "turn_start", "_row": 6},
		{"Action": "Snap", "Sets": SNAP_SET, "Kind": "attack", "Cost": "ep:2", "Target": "mode:mover", "Roll": "weapon",
			"Damage": "dmg:weapon:weapon", "Threshold": "0.0", "React To": "takes_damage", "_row": 7},
	]


static func _effect(key: String) -> EffectAction:
	return ActionSheet.action(key) as EffectAction


#A flat field; the first monster stands at (2,5), each merc and each further monster at its cell.
static func _field(monsters: Array[Monster], monster_cells: Array[Vector2i], mercs: Array[MercenaryData],
		cells: Array[Vector2i]) -> BattleState:
	var state: BattleState = BattleState.create(mercs, monsters, null)
	state.battlefield = TestFixtures.exterior_field()
	for i: int in range(monsters.size()):
		TestFixtures.place(state, monsters[i], monster_cells[i])
	for i: int in range(mercs.size()):
		TestFixtures.place(state, mercs[i], cells[i])
	return state


static func _case_parse(res: Dictionary) -> void:
	var all_known: bool = true
	for trigger: String in NEW_TRIGGERS:
		var parsed: Dictionary = ActionTokens.parse_react(trigger)
		all_known = all_known and (parsed["errors"] as Array).is_empty() and parsed["trigger"] == trigger
	TestFixtures.check(res, "new triggers parse", all_known)
	var spaced: Dictionary = ActionTokens.parse_react("Enemy Enters Reach")
	TestFixtures.check(res, "a trigger name normalises", spaced["trigger"] == "enemy_enters_reach"
		and (spaced["errors"] as Array).is_empty(), str(spaced))
	var unknown: Dictionary = ActionTokens.parse_react("enemy_close")
	TestFixtures.check(res, "an unknown trigger is an error", (unknown["errors"] as Array).size() == 1, str(unknown))
	var rule: Dictionary = ActionSheet.parse_row({"Action": "Guard", "Kind": "rule", "React To": "take_damage"})
	TestFixtures.check(res, "a rule row keeps its rule trigger", not _has_react_error(rule), str(rule["errors"]))
	var built: Dictionary = ActionSheet.parse_row({"Action": "Guard", "Kind": "effect", "Target": "self", "Roll": "auto",
		"React To": "take_damage"})
	TestFixtures.check(res, "a built row cannot take a rule trigger", _has_react_error(built), str(built["errors"]))
	var move_row: Dictionary = ActionSheet.parse_row({"Action": "Shove", "Kind": "move", "React To": "takes_damage"})
	TestFixtures.check(res, "a damage trigger refuses a move row", _has_react_error(move_row), str(move_row["errors"]))
	var turn_attack: Dictionary = ActionSheet.parse_row({"Action": "Snap", "Kind": "attack", "React To": "turn_start"})
	TestFixtures.check(res, "turn_start refuses an attack row", _has_react_error(turn_attack),
		str(turn_attack["errors"]))
	var hit_attack: Dictionary = ActionSheet.parse_row({"Action": "Snap", "Kind": "attack", "React To": "takes_damage"})
	TestFixtures.check(res, "takes_damage runs an attack row", not _has_react_error(hit_attack),
		str(hit_attack["errors"]))


static func _has_react_error(parsed: Dictionary) -> bool:
	return (parsed["errors"] as Array).any(func(e: String) -> bool: return e.begins_with("React To"))


static func _case_built(res: Dictionary) -> void:
	var expected: Dictionary = {"Spite": "takes_damage", "Avenge": "ally_takes_damage", "Mend": "ally_takes_damage",
		"Lunge": "enemy_enters_reach", "Brace": "turn_start"}
	var ok: bool = true
	for key: String in expected:
		var action: EffectAction = _effect(key)
		ok = ok and action != null and action.is_reactive and action.trigger == expected[key]
	TestFixtures.check(res, "reactive rows carry their triggers", ok)


static func _case_merc_set(res: Dictionary) -> void:
	var listed: Array[String] = []
	for action: ActionData in ActionSheet.default_set().actions:
		if NEW_TRIGGERS.has(action.trigger):
			listed.append(action.action_name)
	TestFixtures.check(res, "the merc set lists none of the new triggers", listed.is_empty(), str(listed))


static func _case_takes_damage(res: Dictionary) -> void:
	var wolf: Monster = TestFixtures.monster("Wolf", 5)
	wolf.action_set = ActionSheet.build_set(HIT_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([wolf] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(3, 5)])
	var lines: Array[String] = CombatApplicator.apply_damage(mercs[0], wolf, 2, "Impale", state, 0, true)
	TestFixtures.check(res, "takes_damage fires on the struck creature", TestFixtures.has_line(lines, "uses Spite"),
		str(lines))
	TestFixtures.place(state, mercs[0], Vector2i(9, 5))
	var far: Array[String] = CombatApplicator.apply_damage(mercs[0], wolf, 1, "Impale", state, 0, true)
	TestFixtures.check(res, "takes_damage needs the attacker in the row's reach",
		not TestFixtures.has_line(far, "uses Spite"), str(far))
	var none: Array[String] = ReactionHooks.takes_damage(mercs[0], wolf, 0, state)
	TestFixtures.check(res, "no damage fires nothing", none.is_empty())


static func _case_reaction_damage(res: Dictionary) -> void:
	var wolf: Monster = TestFixtures.monster("Wolf", 5)
	wolf.action_set = ActionSheet.build_set(HIT_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([wolf] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(3, 5)])
	mercs[0].active_states["in_reaction"] = true
	var lines: Array[String] = CombatApplicator.apply_damage(mercs[0], wolf, 2, "Impale", state, 0, true)
	mercs[0].active_states.erase("in_reaction")
	TestFixtures.check(res, "damage dealt inside a reaction fires nothing", not TestFixtures.has_line(lines,
		"uses Spite"), str(lines))
	mercs[0].action_set = ActionSheet.build_set(HIT_SET)
	var chain: Array[String] = CombatApplicator.apply_damage(mercs[0], wolf, 2, "Impale", state, 0, true)
	TestFixtures.check(res, "a reaction's own damage starts no chain",
		chain.filter(func(l: String) -> bool: return l.contains("uses Spite")).size() == 1, str(chain))


static func _case_ally_takes_damage(res: Dictionary) -> void:
	var struck: Monster = TestFixtures.monster("Struck", 5)
	var avenger: Monster = TestFixtures.monster("Avenger", 5)
	avenger.action_set = ActionSheet.build_set(ALLY_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([struck, avenger] as Array[Monster], [Vector2i(2, 5), Vector2i(4, 5)], mercs,
		[Vector2i(3, 5)])
	var lines: Array[String] = CombatApplicator.apply_damage(mercs[0], struck, 2, "Impale", state, 0, true)
	TestFixtures.check(res, "ally_takes_damage fires on the struck creature's ally",
		TestFixtures.has_line(lines, "uses Avenge"), str(lines))
	var own: Array[String] = CombatApplicator.apply_damage(mercs[0], avenger, 2, "Impale", state, 0, true)
	TestFixtures.check(res, "ally_takes_damage skips the struck creature itself",
		not TestFixtures.has_line(own, "uses Avenge"), str(own))


static func _case_ally_pick(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "an ally pick aims at the struck creature", "States.tsv not loaded")
		return
	var struck: Monster = TestFixtures.monster("Struck", 5)
	var healer: Monster = TestFixtures.monster("Healer", 5)
	var other: Monster = TestFixtures.monster("Other", 5)
	healer.action_set = ActionSheet.build_set(MEND_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([struck, healer, other] as Array[Monster],
		[Vector2i(2, 5), Vector2i(2, 7), Vector2i(2, 3)], mercs, [Vector2i(9, 5)])
	StateCascade.apply_state(struck, ConstStates.POISONED)
	StateCascade.apply_state(other, ConstStates.POISONED)
	var lines: Array[String] = CombatApplicator.apply_damage(mercs[0], struck, 2, "Impale", state, 0, true)
	TestFixtures.check(res, "an ally pick aims at the struck creature", TestFixtures.has_line(lines, "uses Mend")
		and not ConstStates.has_state(struck, ConstStates.POISONED)
		and ConstStates.has_state(other, ConstStates.POISONED), str(lines))


static func _case_enters_reach(res: Dictionary) -> void:
	var boar: Monster = TestFixtures.monster("Boar", 5)
	boar.action_set = ActionSheet.build_set(REACH_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([boar] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(3, 5)])
	var lines: Array[String] = ReactionHooks.enemy_enters_reach(mercs[0], Vector3i(7, 5, 0), 0, state, 0)
	TestFixtures.check(res, "enemy_enters_reach fires when the mover steps into reach",
		TestFixtures.has_line(lines, "uses Lunge"), str(lines))
	var inside: Array[String] = ReactionHooks.enemy_enters_reach(mercs[0], Vector3i(3, 6, 0), 0, state, 0)
	TestFixtures.check(res, "a mover already in reach fires nothing", inside.is_empty(), str(inside))
	TestFixtures.place(state, mercs[0], Vector2i(6, 5))
	var short: Array[String] = ReactionHooks.enemy_enters_reach(mercs[0], Vector3i(9, 5, 0), 0, state, 0)
	TestFixtures.check(res, "a mover that stops outside reach fires nothing", short.is_empty(), str(short))


static func _case_enters_reach_move(res: Dictionary) -> void:
	var boar: Monster = TestFixtures.monster("Boar", 5)
	boar.action_set = ActionSheet.build_set(REACH_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([boar] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(5, 5)])
	state.start_of_turn(mercs[0])
	var lines: Array[String] = MovementExecutor.execute_move_to_pos(mercs[0], Vector2i(3, 5), state)
	TestFixtures.check(res, "a walk into reach fires enemy_enters_reach", state.get_position(mercs[0]) == Vector2i(3, 5)
		and TestFixtures.has_line(lines, "uses Lunge"), str(lines))


static func _case_turn_start(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "turn_start fires on the acting creature", "States.tsv not loaded")
		return
	var toad: Monster = TestFixtures.monster("Toad", 5)
	toad.action_set = ActionSheet.build_set(TURN_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([toad] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(20, 20)])
	StateCascade.apply_state(toad, ConstStates.POISONED)
	var lines: Array[String] = ReactionHooks.turn_start(toad, state, 0)
	TestFixtures.check(res, "turn_start fires on the acting creature", TestFixtures.has_line(lines, "uses Brace")
		and not ConstStates.has_state(toad, ConstStates.POISONED), str(lines))


static func _case_self_damage(res: Dictionary) -> void:
	var wolf: Monster = TestFixtures.monster("Wolf", 5)
	wolf.action_set = ActionSheet.build_set(HIT_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([wolf] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(3, 5)])
	var fall: Array[String] = CombatApplicator.apply_damage(wolf, wolf, 2, "Fall", state, 0, true)
	TestFixtures.check(res, "self damage gives an enemy pick no one to strike", not TestFixtures.has_line(fall,
		"uses Spite"), str(fall))
	var crush: Array[String] = CombatApplicator.apply_damage(null, wolf, 2, "Crush", state, 0, true)
	TestFixtures.check(res, "damage with no attacker gives an enemy pick no one to strike",
		not TestFixtures.has_line(crush, "uses Spite"), str(crush))


static func _case_dying_reactor(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "a Dying creature does not react", "States.tsv not loaded")
		return
	var wolf: Monster = TestFixtures.monster("Wolf", 5)
	wolf.action_set = ActionSheet.build_set(HIT_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([wolf] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(3, 5)])
	StateCascade.apply_state(wolf, ConstStates.DYING)
	var lines: Array[String] = ReactionHooks.takes_damage(mercs[0], wolf, 2, state)
	TestFixtures.check(res, "a Dying creature does not react", not TestFixtures.has_line(lines, "uses Spite"),
		str(lines))


static func _case_attack_row(res: Dictionary) -> void:
	var snapper: Monster = TestFixtures.monster("Snapper", 5)
	snapper.action_set = ActionSheet.build_set(SNAP_SET)
	var helper: Monster = TestFixtures.monster("Helper", 5)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([snapper, helper] as Array[Monster], [Vector2i(2, 5), Vector2i(2, 6)], mercs,
		[Vector2i(3, 5)])
	var ep_before: int = ExcessPool.available_ep(snapper)
	var lines: Array[String] = CombatApplicator.apply_damage(mercs[0], snapper, 1, "Impale", state, 0, true)
	TestFixtures.check(res, "an attack row strikes the attacker under its own name",
		TestFixtures.has_line(lines, "takes a Snap against") and not TestFixtures.has_line(lines, "Advantage Attack"),
		str(lines))
	TestFixtures.check(res, "an attack row pays its Cost EP", ep_before - ExcessPool.available_ep(snapper) == 2,
		"%d to %d" % [ep_before, ExcessPool.available_ep(snapper)])
	var own: Array[String] = CombatApplicator.apply_damage(helper, snapper, 1, "Impale", state, 0, true)
	TestFixtures.check(res, "an attack row never strikes an ally", not TestFixtures.has_line(own, "takes a Snap"), str(own))
	TestFixtures.place(state, mercs[0], Vector2i(12, 5))
	var far: Array[String] = CombatApplicator.apply_damage(mercs[0], snapper, 1, "Impale", state, 0, true)
	TestFixtures.check(res, "an attack row needs the attacker in reach", not TestFixtures.has_line(far, "takes a Snap"),
		str(far))
	TestFixtures.place(state, mercs[0], Vector2i(3, 5))
	state.reaction_depth = 1
	var nested: Array[String] = CombatApplicator.apply_damage(mercs[0], snapper, 1, "Impale", state, 0, true)
	state.reaction_depth = 0
	TestFixtures.check(res, "damage while a reaction resolves fires nothing", not TestFixtures.has_line(nested,
		"takes a Snap"), str(nested))


static func _case_enters_reach_execute_move(res: Dictionary) -> void:
	var boar: Monster = TestFixtures.monster("Boar", 5)
	boar.action_set = ActionSheet.build_set(REACH_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([boar] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(4, 5)])
	state.start_of_turn(mercs[0])
	var none: Array[Battler] = []
	var lines: Array[String] = MovementExecutor.execute_move(mercs[0], "Move Close", boar, state, null, 0, -1, false,
		none)
	var dist: int = state.distance_to(mercs[0], boar)
	TestFixtures.check(res, "a Move into reach fires enemy_enters_reach", dist <= 1
		and TestFixtures.has_line(lines, "uses Lunge"), "dist %d %s" % [dist, str(lines)])


static func _case_enters_reach_jump(res: Dictionary) -> void:
	var boar: Monster = TestFixtures.monster("Boar", 5)
	boar.action_set = ActionSheet.build_set(REACH_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([boar] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(5, 5)])
	state.start_of_turn(mercs[0])
	var lines: Array[String] = JumpExecutor.execute_jump(mercs[0], Vector2i(3, 5), 0, "Jump", state, 0, "test")
	TestFixtures.check(res, "a jump into reach fires enemy_enters_reach",
		state.get_position(mercs[0]) == Vector2i(3, 5) and TestFixtures.has_line(lines, "uses Lunge"), str(lines))
	var high: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var st2: BattleState = _field([boar] as Array[Monster], [Vector2i(2, 5)], high, [Vector2i(3, 6)])
	st2.heights[high[0]] = 2
	st2.start_of_turn(high[0])
	var drop: Array[String] = JumpExecutor.execute_jump(high[0], Vector2i(3, 5), 0, "Jump", st2, 0, "test")
	TestFixtures.check(res, "the jump reads reach from the start height",
		st2.get_position(high[0]) == Vector2i(3, 5) and TestFixtures.has_line(drop, "uses Lunge"), str(drop))


static func _case_enters_reach_rescue_walk(res: Dictionary) -> void:
	var boar: Monster = TestFixtures.monster("Boar", 5)
	boar.action_set = ActionSheet.build_set(REACH_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([boar] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(5, 5)])
	state.start_of_turn(mercs[0])
	state.set_pace_pool(mercs[0], 3)
	var path: Array[Vector3i] = [Vector3i(5, 5, 0), Vector3i(4, 5, 0), Vector3i(3, 5, 0)]
	var lines: Array[String] = []
	RescueWalk.walk(mercs[0], state, path, 3, lines)
	TestFixtures.check(res, "a rescue walk into reach fires enemy_enters_reach",
		state.get_position(mercs[0]) == Vector2i(3, 5) and TestFixtures.has_line(lines, "uses Lunge"), str(lines))


#The turn path fires turn_start before any action, and not at all for a creature whose actions are skipped.
static func _case_turn_start_engine(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "a turn fires turn_start", "States.tsv not loaded")
		return
	var toad: Monster = TestFixtures.monster("Toad", 5)
	toad.action_set = ActionSheet.build_set(TURN_SET)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = _field([toad] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(20, 20)])
	StateCascade.apply_state(toad, ConstStates.POISONED)
	var lines: Array[String] = await AutoBattle._execute_turn(toad, state)
	TestFixtures.check(res, "a turn fires turn_start", TestFixtures.has_line(lines, "uses Brace"), str(lines))
	var buried: Monster = TestFixtures.monster("Toad", 5)
	buried.action_set = ActionSheet.build_set(TURN_SET)
	var st2: BattleState = _field([buried] as Array[Monster], [Vector2i(2, 5)], mercs, [Vector2i(20, 20)])
	StateCascade.apply_state(buried, ConstStates.POISONED)
	st2.cave_in_buried[buried] = Vector2i(2, 5)
	var skipped: Array[String] = await AutoBattle._execute_turn(buried, st2)
	TestFixtures.check(res, "a skipped turn fires no turn_start", not TestFixtures.has_line(skipped, "uses Brace"),
		str(skipped))


static func _melee(name: String, damage: String, target: String = "enemy:1|reach:1", ep: int = 0) -> EffectAction:
	var e := EffectAction.new()
	e.action_name = name
	e.ap_cost = 1
	e.ep_cost = ep
	e.roll_spec = {"mode": "natural", "kind": "ranged" if target.contains("range:") else "melee"}
	e.target_spec = ActionTokens.parse_target(target)
	e.damage_packets = ActionTokens.parse_damage(damage)["packets"]
	return e


#A creature holding an Advantage Attack row that passes whenever a mover leaves its reach, then the given rows.
static func _scorer_beast(rows: Array) -> Monster:
	var m: Monster = TestFixtures.monster("Scorer Beast", 8)
	var act := ActionData.new()
	act.action_name = "Advantage Attack"
	act.is_reactive = true
	act.trigger = "enemy_leaves_melee_range"
	act.ep_cost = 1
	act.execution_type = "attack"
	act.target_mode = "mover"
	act.decision = DecisionData.new()
	act.decision.threshold = 0.0
	m.action_set = MercActionSet.new()
	m.action_set.actions.append(act)
	for r: ActionData in rows:
		m.action_set.actions.append(r)
	m.current_ep = 3
	return m


static func _scorer_field(m: Monster, merc_count: int) -> BattleState:
	var mercs: Array[MercenaryData] = []
	var cells: Array[Vector2i] = []
	for i: int in range(merc_count):
		mercs.append(TestFixtures.fixed_merc(["Arno", "Bram"][i], {"dexterity": 1, "vigor": 1}, true))
		cells.append(Vector2i(3, 5 + i))
	return _field([m] as Array[Monster], [Vector2i(2, 5)] as Array[Vector2i], mercs, cells)


static func _best_name(m: Monster, mover: Battler, state: BattleState) -> String:
	var got: Dictionary = ReactionScorer.best(m, mover, state)
	return "none" if got.is_empty() else (got["action"] as ActionData).action_name


#The scorer swings the best reaching melee row, not the first in sheet order; dive and ranged rows never swing.
static func _case_scorer_best(res: Dictionary) -> void:
	var dive: EffectAction = _melee("Plunge", "dmg:9:Strike")
	dive.dive = true
	var m: Monster = _scorer_beast([_melee("Nip", "dmg:1:Strike"), _melee("Maul", "dmg:1:Slash"), dive,
		_melee("Hurl", "dmg:9:Strike", "enemy:1|seen|range:8")])
	var state: BattleState = _scorer_field(m, 1)
	var mover: Battler = state.get_enemies(m)[0]
	mover.passive_effects.append("protected:strike")
	TestFixtures.check(res, "the reaction scorer takes the strongest melee row over sheet order", _best_name(m, mover, state) == "Maul",
		_best_name(m, mover, state))
	TestFixtures.check(res, "a dive row is never an Advantage Attack", not ReactionScorer.eligible(dive), "")
	TestFixtures.check(res, "a ranged row is never an Advantage Attack",
		not ReactionScorer.eligible(m.action_set.actions[4]), "")
	TestFixtures.place(state, mover, Vector2i(6, 5))
	TestFixtures.check(res, "no row scores against a mover out of reach", _best_name(m, mover, state) == "none",
		_best_name(m, mover, state))


#Only the reaction's 1 EP is paid; the swung row's own EP is waived.
static func _case_scorer_pays(res: Dictionary) -> void:
	var m: Monster = _scorer_beast([_melee("Maul", "dmg:4:Strike", "enemy:1|reach:1", 2)])
	var state: BattleState = _scorer_field(m, 1)
	var lines: Array[String] = ReactionScorer.react(m, state.get_enemies(m)[0], state, 0, 1)
	TestFixtures.check(res, "an Advantage Attack pays only its 1 EP", TestFixtures.has_line(lines, "uses Maul") and m.current_ep == 2,
		"ep %d %s" % [m.current_ep, str(lines)])
	m.current_ep = 0
	TestFixtures.check(res, "no swing when the reaction EP cannot be paid",
		ReactionScorer.react(m, state.get_enemies(m)[0], state, 0, 1).is_empty(), "")


#Multistrike swings both components at the mover; the second turns to another foe once the mover is down.
static func _case_scorer_multi(res: Dictionary) -> void:
	var multi := MultiAction.new()
	multi.action_name = "Multistrike"
	multi.ap_cost = 1
	multi.ep_cost = 1
	var m: Monster = _scorer_beast([multi, _melee("Slash", "dmg:3:Slash"), _melee("Crush", "dmg:3:Strike"),
		_melee("Maul", "dmg:4:Strike", "enemy:1|reach:1", 1)])
	var state: BattleState = _scorer_field(m, 2)
	var mover: Battler = state.get_enemies(m)[0]
	TestFixtures.check(res, "two components outscore one stronger row", _best_name(m, mover, state) == "Multistrike",
		_best_name(m, mover, state))
	mover.stats["defend_reduction"] = 0.0
	var other: Battler = state.get_enemies(m)[1]
	var lines: Array[String] = MultiExecutor.react(m, multi, mover, state, 0)
	TestFixtures.check(res, "Multistrike swings both components while the mover lives",
		TestFixtures.has_line(lines, "uses Slash") and TestFixtures.has_line(lines, "uses Crush"), str(lines))
	mover.is_dead = true
	lines = MultiExecutor.react(m, multi, mover, state, 0)
	TestFixtures.check(res, "a component turns to another foe when the mover is down",
		TestFixtures.has_line(lines, other.merc_name) and not TestFixtures.has_line(lines, "v [color=white]" + mover.merc_name), str(lines))


#A merc's reaction does not use the scorer, and scoring draws no random roll.
static func _case_scorer_merc(res: Dictionary) -> void:
	var m: Monster = _scorer_beast([_melee("Maul", "dmg:4:Strike")])
	var state: BattleState = _scorer_field(m, 1)
	var merc: Battler = state.get_enemies(m)[0]
	TestFixtures.check(res, "a merc reactor gets no scored row", ReactionScorer.best(merc, m, state).is_empty(), "")
	var ep: int = merc.current_ep
	seed(4242)
	var plain: int = randi()
	seed(4242)
	var lines: Array[String] = ReactionScorer.react(merc, m, state, 0, 1)
	TestFixtures.check(res, "a merc reactor draws no random roll from the scorer",
		randi() == plain and merc.current_ep == ep and lines.is_empty(), "ep %d %s" % [merc.current_ep, str(lines)])


#A mover stepping out of a creature's reach draws the scored row through the movement entry.
static func _case_scorer_move(res: Dictionary) -> void:
	var m: Monster = _scorer_beast([_melee("Nip", "dmg:1:Strike"), _melee("Maul", "dmg:1:Slash", "enemy:1|reach:1", 2)])
	var state: BattleState = _scorer_field(m, 1)
	var mover: Battler = state.get_enemies(m)[0]
	mover.passive_effects.append("protected:strike")
	var lines: Array[String] = MovementExecutor.advantage_attacks(mover, state, Vector2i(3, 5), Vector2i(5, 5), 0)
	TestFixtures.check(res, "a mover leaving reach draws the scored row for 1 EP",
		TestFixtures.has_line(lines, "uses Maul") and m.current_ep == 2, "ep %d %s" % [m.current_ep, str(lines)])
