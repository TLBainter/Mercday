class_name CreatureDecisionTests

#Covers creature decision choices. Run: godot --headless --path . -- --creature-decision-tests

const LEVEL: int = 8
const HERE: Vector2i = Vector2i(10, 10)
const NEXT: Vector2i = Vector2i(11, 10)
const SINGLE: String = "enemy:1|seen|reach:1"
const THROW: String = "enemy:1|seen|range:8"
const TAIL_WHIP: String = "enemy:1|seen|reach:1|area:cone:3|area_from:self"
const BREATH: String = "point|seen|area:cone:3|area_from:self"
const DIVE_BOMB: String = "point|seen|area:square:2"
const NOXIOUS_CELL: String = "zone:noxious:5:turn_start:level:0:24|zone:noxious:7:turn_end:level:25:38|zone:noxious:12:minutes:1:level:39"
const DARK_CELL: String = "zone:dark:5:minutes:1"
#An armoured target: most of a hit is stopped, so half a hit costs little.
const ARMOURED: Dictionary = {"defend_reduction": 6.0, "dexterity": 10}
const WEAK: Dictionary = {"dexterity": 1, "vigor": 1}
const SHARP: Dictionary = {"dexterity": 8}
#Rows whose state worth on one target peaks at about their pool price, so they are scored but seldom picked alone.
const PRICED_OUT: Array[String] = ["Curse (Slowed)", "Entangle"]
const DANGER: Dictionary = {"dexterity": 10, "vigor": 0, "wile": 0}
const DANGER_SLOW: Dictionary = {"dexterity": 0, "vigor": 10, "cognition": 10}
const SHIFTER: String = "Decision Shifter"
const SHIFTED: String = "Decision Shifter Form"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--creature-decision-tests", "res://Scripts/Tests/CreatureDecisionTests.gd"), "--creature-decision-tests")
	_modes(res)
	_pool_cost(res)
	_flee_odds(res)
	_case_typed_rows(res)
	_case_chuck(res)
	_case_multistrike(res)
	_case_hold_rows(res)
	_case_pulverize(res)
	_case_brute_force(res)
	_case_tail_whip(res)
	_case_dive_bomb(res)
	_case_breath(res)
	_case_charge(res)
	_case_rampage(res)
	_case_shapeshift(res)
	_case_noxious(res)
	_case_dark(res)
	_trade_cases(res)
	_trade_terms(res)
	_trade_kills(res)
	_whip_trade(res)
	_pair_cases(res)
	_target_cases(res)
	_aim_cases(res)
	_charge_cases(res)
	_advance_cases(res)
	_rampage_cases(res)
	_shift_cases(res)
	_cloud_cases(res)
	_form_advance_cases(res)
	_cloud_turn_cases(res)
	_dive_ally_cases(res)
	_aim_pass_cases(res)
	_far_option_cases(res)
	_pace_cases(res)
	_live_typed_rows(res)
	_live_attack_rows(res)
	_live_area_rows(res)
	_live_self_rows(res)
	_live_special_rows(res)
	_live_named_rows(res)
	_spread_cases(res)
	_held_state_cases(res)
	_wasted_cases(res)
	_shock_row_cases(res)
	_take_off_cases(res)
	_miss_cases(res)
	_follow_up_cases(res)
	_pain_cap_cases(res)
	_known_guard_cases(res)
	_in_reach_cases(res)
	_charge_repeat_cases(res)
	_rooted_attack_cases(res)
	_lone_value_cases(res)
	_floor_tie_cases(res)
	_hurt_retreat_cases(res)
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, "CREATURE_DECISION")


static func _row(name: String, index: int, ep: int = 0) -> EffectAction:
	var e := EffectAction.new()
	e.action_name = name
	e.sheet_index = index
	e.ep_cost = ep
	return e


#A 1 AP natural row with the Target cell and Damage given.
static func _attack(name: String, index: int, target_cell: String, damage: String = "dmg:2:Strike", ep: int = 0,
		mp: int = 0) -> EffectAction:
	var e: EffectAction = _row(name, index, ep)
	e.mp_cost = mp
	e.ap_cost = 1
	e.roll_spec = {"mode": "natural", "kind": "ranged" if target_cell.contains("range:") else "melee"}
	e.target_spec = ActionTokens.parse_target(target_cell)
	if damage != "":
		e.damage_packets = ActionTokens.parse_damage(damage)["packets"]
	return e


static func _with_inflict(e: EffectAction, cell: String) -> EffectAction:
	var parsed: Dictionary = ActionTokens.parse_inflict(cell)
	e.inflicts = parsed["inflicts"]
	e.pushes = parsed["pushes"]
	e.zones = parsed["zones"]
	return e


static func _beast(rows: Array, size: int = 4) -> Monster:
	var m: Monster = TestFixtures.monster("Decision Beast", LEVEL)
	_ready_beast(m, rows, size)
	return m


static func _ready_beast(m: Monster, rows: Array, size: int) -> void:
	m.stats["size"] = size
	m.stats["pace"] = 4.0
	m.action_set = MercActionSet.new()
	for r: ActionData in rows:
		m.action_set.actions.append(r)


#The beast at HERE, one merc per cell and one pack ally per ally cell on an open field.
static func _scene(m: Monster, cells: Array, ally_cells: Array = [], extras: Dictionary = {}) -> BattleState:
	var mercs: Array[MercenaryData] = []
	for i: int in range(cells.size()):
		var merc: MercenaryData = TestFixtures.fixed_merc("Target %d" % i, extras, true)
		merc.stats["size"] = int(extras.get("size", 1))
		mercs.append(merc)
	var monsters: Array[Monster] = [m]
	for i: int in range(ally_cells.size()):
		monsters.append(TestFixtures.monster("Pack %d" % i, LEVEL))
	var state: BattleState = BattleState.create(mercs, monsters, TestFixtures.exterior_field())
	state.round_number = 1
	TestFixtures.place(state, m, HERE)
	for i: int in range(cells.size()):
		TestFixtures.place(state, mercs[i], cells[i])
	for i: int in range(ally_cells.size()):
		TestFixtures.place(state, monsters[i + 1], ally_cells[i])
	m.current_ap = 3
	m.excess_ap = 0
	m.current_ep = 3
	m.current_mp = 3
	return state


#A foe no single hit brings near death, so a lasting bonus outweighs one hit.
static func _sturdy(t: Battler) -> void:
	t.stats["maximum_hit_points"] = 60
	t.current_hp = 60


static func _wall(state: BattleState, x: int) -> void:
	for y: int in range(4, 17):
		TestFixtures.put(state.battlefield, Vector3i(x, y, 0), {"cell_type": "wall", "height": 10.0, "size": 10})
	state.battlefield.los_version += 1


static func _usable(m: Battler, row: ActionData, state: BattleState) -> bool:
	return row.can_execute(m, {"state": state})


static func _value(m: Battler, row: ActionData, state: BattleState) -> float:
	CreatureValue.clear_cache()
	return float(CreatureValue.row_value(m, row, state, {})["value"])


#Name of the row CreatureChoice picks among the beast's usable rows, "none" or "advance" otherwise.
static func _pick(m: Battler, state: BattleState) -> String:
	var rows: Array = []
	for a: ActionData in m.action_set.actions:
		if _usable(m, a, state):
			rows.append(a)
	var got: Dictionary = CreatureChoice.pick(m, rows, {}, state)
	return "none" if got.is_empty() else (got["action"] as ActionData).action_name


static func _values(m: Battler, state: BattleState) -> String:
	var parts: Array[String] = []
	for a: ActionData in m.action_set.actions:
		CreatureValue.clear_cache()
		var v: Dictionary = CreatureValue.row_value(m, a, state, {})
		parts.append("%s=%.2f[%s]%s" % [a.action_name, float(v["value"]), v["note"], "" if _usable(m, a, state) else "(x)"])
	return " ".join(parts) + " " + str(CreatureValue.last_trade)


static func _pick_check(res: Dictionary, label: String, m: Battler, state: BattleState, want: String, extra: String = "") -> void:
	var got: String = _pick(m, state)
	TestFixtures.check(res, label, got == want, "%s: %s %s" % [got, _values(m, state), extra])


static func _modes(res: Dictionary) -> void:
	var rows: Array = [_row("Slash", 3), _row("Charge", 7), _row("Chuck", 1)]
	var keep: String = CreatureChoice.mode
	CreatureChoice.mode = "sheet"
	var got: Dictionary = CreatureChoice.pick(null, rows, {}, null)
	TestFixtures.check(res, "sheet mode returns the first row in sheet order",
		(got["action"] as ActionData).action_name == "Chuck", (got["action"] as ActionData).action_name)
	CreatureChoice.mode = "ladder"
	got = CreatureChoice.pick(null, rows, {}, null)
	TestFixtures.check(res, "ladder mode follows the ladder order",
		(got["action"] as ActionData).action_name == "Charge", (got["action"] as ActionData).action_name)
	CreatureChoice.mode = keep


static func _pool_cost(res: Dictionary) -> void:
	var b := Battler.new()
	b.current_ep = 3
	var row := _row("Bite", 0, 1)
	TestFixtures.check(res, "one EP costs the EP weight",
		is_equal_approx(CreatureValue.pool_cost(b, row), 1.5), str(CreatureValue.pool_cost(b, row)))
	b.current_ep = 1
	TestFixtures.check(res, "the last EP costs double",
		is_equal_approx(CreatureValue.pool_cost(b, row), 3.0), str(CreatureValue.pool_cost(b, row)))
	TestFixtures.check(res, "a row with no pool cost costs 0",
		is_equal_approx(CreatureValue.pool_cost(b, _row("Slash", 1)), 0.0), "")


static func _flee_odds(res: Dictionary) -> void:
	var t := Battler.new()
	t.stats["maximum_hit_points"] = 10
	t.current_hp = 2
	TestFixtures.check(res, "flee odds are 0 with no battle state",
		is_equal_approx(CreatureValue.flee_odds(t, null), 0.0), str(CreatureValue.flee_odds(t, null)))
	var m: Monster = _beast([])
	var state: BattleState = _scene(m, [NEXT])
	var merc: Battler = state.get_enemies(m)[0]
	merc.is_dead = true
	TestFixtures.check(res, "flee odds are 0 for a dead target",
		is_equal_approx(CreatureValue.flee_odds(merc, state), 0.0), str(CreatureValue.flee_odds(merc, state)))
	TestFixtures.check(res, "type factor is 1 with no target", is_equal_approx(CreatureValue.type_factor(null, "Strike"), 1.0), "")


static func _typed_rows() -> Array:
	return [_attack("Slash", 0, SINGLE, "dmg:2:Slash"), _attack("Gnash", 1, SINGLE, "dmg:2:Pierce"),
		_attack("Crush", 2, SINGLE, "dmg:2:Strike")]


static func _case_typed_rows(res: Dictionary) -> void:
	var types: Array[String] = ["slash", "pierce", "strike"]
	for i: int in range(3):
		var rows: Array = _typed_rows()
		var m: Monster = _beast(rows)
		var state: BattleState = _scene(m, [NEXT])
		var merc: Battler = state.get_enemies(m)[0]
		for j: int in range(3):
			if j != i:
				merc.passive_effects.append("protected:" + types[j])
		var row: EffectAction = rows[i]
		_pick_check(res, "%s is picked when the target resists the other two types" % row.action_name, m, state, row.action_name)
		TestFixtures.place(state, merc, HERE + Vector2i(4, 0))
		TestFixtures.check(res, "%s is refused out of reach" % row.action_name, not _usable(m, row, state), _values(m, state))
		TestFixtures.place(state, merc, NEXT)
		merc.passive_effects.clear()
		var multi := MultiAction.new()
		multi.action_name = "Multistrike"
		multi.sheet_index = 9
		multi.ap_cost = 1
		multi.ep_cost = 1
		m.action_set.actions.append(multi)
		m.current_ap = 1
		m.current_ep = 2
		_pick_check(res, "%s loses to Multistrike with 1 AP and 2 EP" % row.action_name, m, state, "Multistrike")


static func _case_chuck(res: Dictionary) -> void:
	var slash: EffectAction = _attack("Slash", 0, SINGLE, "dmg:2:Slash")
	var chuck: EffectAction = _attack("Chuck", 1, THROW, "dmg:2:Strike")
	var m: Monster = _beast([slash, chuck])
	var state: BattleState = _scene(m, [HERE + Vector2i(5, 0)])
	var merc: Battler = state.get_enemies(m)[0]
	StateCascade.apply_state(m, ConstStates.ROOTED, null, "", "engine:test")
	_pick_check(res, "Chuck is picked when Rooted with the enemy 5 Paces off", m, state, "Chuck")
	StateCascade.remove_state(m, ConstStates.ROOTED)
	_wall(state, 12)
	TestFixtures.check(res, "Chuck is refused with no line of sight", not _usable(m, chuck, state), _values(m, state))
	var open: Monster = _beast([slash, chuck])
	state = _scene(open, [NEXT])
	merc = state.get_enemies(open)[0]
	merc.passive_effects.append("protected:strike")
	_pick_check(res, "Chuck loses to Slash on an adjacent target", open, state, "Slash")


static func _multi_beast() -> Monster:
	var multi := MultiAction.new()
	multi.action_name = "Multistrike"
	multi.sheet_index = 0
	multi.ap_cost = 1
	multi.ep_cost = 1
	return _beast([multi, _attack("Slash", 1, SINGLE, "dmg:2:Slash"), _attack("Gnash", 2, SINGLE, "dmg:2:Pierce")])


static func _case_multistrike(res: Dictionary) -> void:
	var m: Monster = _multi_beast()
	var state: BattleState = _scene(m, [NEXT])
	m.current_ap = 1
	_pick_check(res, "Multistrike is picked with 1 AP and two components in reach", m, state, "Multistrike")
	m.action_set.actions.remove_at(2)
	TestFixtures.check(res, "Multistrike is refused with one component", not _usable(m, m.action_set.actions[0], state),
		_values(m, state))
	m = _multi_beast()
	state = _scene(m, [NEXT])
	m.current_ep = 0
	TestFixtures.check(res, "Multistrike is refused at 0 EP", not _usable(m, m.action_set.actions[0], state), _values(m, state))


static func _case_hold_rows(res: Dictionary) -> void:
	for name: String in ["Bite", "Grasp"]:
		var hold: EffectAction = _with_inflict(_attack(name, 0, SINGLE, "dmg:2:Pierce", 1), "inflict:Grappled:on:trade")
		var m: Monster = _beast([hold, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
		var state: BattleState = _scene(m, [NEXT], [], ARMOURED)
		var merc: Battler = state.get_enemies(m)[0]
		_pick_check(res, "%s is picked on a healthy target it can hold" % name, m, state, name)
		merc.stats["defend_reduction"] = 2.0
		StateCascade.apply_state(merc, ConstStates.GRAPPLED, null, "", "engine:test")
		_pick_check(res, "%s loses to the plain row on a held target" % name, m, state, "Slash")
		StateCascade.remove_state(merc, ConstStates.GRAPPLED)
		m.current_ep = 0
		TestFixtures.check(res, "%s is refused at 0 EP" % name, not _usable(m, hold, state), _values(m, state))


static func _case_pulverize(res: Dictionary) -> void:
	var pulverize: EffectAction = _with_inflict(_attack("Pulverize", 0, SINGLE, "dmg:2:Strike", 1), "inflict:Deposed:on:trade")
	var m: Monster = _beast([pulverize, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	var state: BattleState = _scene(m, [NEXT], [Vector2i(11, 11), Vector2i(11, 9)], ARMOURED)
	var merc: Battler = state.get_enemies(m)[0]
	_pick_check(res, "Pulverize is picked with two allies still to act", m, state, "Pulverize")
	merc.stats["defend_reduction"] = 2.0
	StateCascade.apply_state(merc, ConstStates.DYING, null, "", "engine:test")
	_pick_check(res, "Pulverize loses to the plain row on a Dying target", m, state, "Slash")
	StateCascade.remove_state(merc, ConstStates.DYING)
	m.current_ep = 0
	TestFixtures.check(res, "Pulverize is refused at 0 EP", not _usable(m, pulverize, state), _values(m, state))


static func _case_brute_force(res: Dictionary) -> void:
	var brute: EffectAction = _with_inflict(_attack("Brute Force", 0, SINGLE, "dmg:2:Strike", 1), "push:size_diff:on:trade")
	var m: Monster = _beast([brute, _attack("Crush", 1, SINGLE, "dmg:2:Strike")])
	var state: BattleState = _scene(m, [NEXT], [], ARMOURED)
	var merc: Battler = state.get_enemies(m)[0]
	state.battlefield.terrain_heights[HERE] = 3.0
	state.battlefield.terrain_heights[NEXT] = 3.0
	_pick_check(res, "Brute Force is picked on a smaller target at a ledge", m, state, "Brute Force")
	state.battlefield.terrain_heights.clear()
	merc.stats["defend_reduction"] = 2.0
	merc.stats["size"] = 4
	_pick_check(res, "Brute Force loses to Crush on an equal Size target", m, state, "Crush")
	merc.stats["size"] = 1
	m.current_ep = 0
	TestFixtures.check(res, "Brute Force is refused at 0 EP", not _usable(m, brute, state), _values(m, state))


static func _case_tail_whip(res: Dictionary) -> void:
	var pulverize: EffectAction = _with_inflict(_attack("Pulverize", 0, SINGLE, "dmg:2:Strike", 1), "inflict:Deposed:on:trade")
	var whip: EffectAction = _attack("Tail Whip", 1, TAIL_WHIP, "dmg:2:Strike", 1)
	var m: Monster = _beast([pulverize, whip])
	var state: BattleState = _scene(m, [NEXT, Vector2i(12, 10)])
	_pick_check(res, "Tail Whip is picked with two enemies in the cone", m, state, "Tail Whip")
	m = _beast([pulverize, whip])
	state = _scene(m, [NEXT])
	_pick_check(res, "Tail Whip loses to Pulverize with one enemy", m, state, "Pulverize")
	m.current_ep = 0
	TestFixtures.check(res, "Tail Whip is refused at 0 EP", not _usable(m, whip, state), _values(m, state))


static func _case_dive_bomb(res: Dictionary) -> void:
	var dive: EffectAction = _attack("Dive Bomb", 0, DIVE_BOMB, "dmg:2:Strike", 1)
	dive.dive = true
	var m: Monster = _beast([dive, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	m.stats["fly"] = 4
	var state: BattleState = _scene(m, [NEXT, Vector2i(12, 10), Vector2i(11, 11)])
	state.set_height(m, 5)
	TestFixtures.check(res, "Dive Bomb on a point is usable airborne", _usable(m, dive, state), _values(m, state))
	_pick_check(res, "Dive Bomb is picked airborne over three enemies in the square", m, state, "Dive Bomb")
	var plan: Dictionary = dive.to_decision_dict(m, {"state": state})
	TestFixtures.check(res, "Dive Bomb on a point strikes an enemy inside the square",
		plan["target"] != null and (plan["hits"] as Array).has(plan["target"]), str(plan.get("hits", [])))
	state.set_height(m, 0)
	TestFixtures.check(res, "Dive Bomb on a point is not usable on the ground", not _usable(m, dive, state), _values(m, state))
	TestFixtures.check(res, "Dive Bomb is refused on the ground", _value(m, dive, state) <= CreatureValue.MIN_VALUE,
		_values(m, state))
	state.set_height(m, 5)
	m.current_ep = 0
	TestFixtures.check(res, "Dive Bomb is refused at 0 EP", not _usable(m, dive, state), _values(m, state))


static func _case_breath(res: Dictionary) -> void:
	for i: int in range(2):
		var name: String = ["Breath Weapon (Elemental)", "Breath Weapon (Esoteric)"][i]
		var breath: EffectAction = _attack(name, 0, BREATH, "dmg:2:Fire", 0, i + 1)
		var m: Monster = _beast([breath, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
		var state: BattleState = _scene(m, [NEXT, Vector2i(12, 10)])
		_pick_check(res, "%s is picked with two enemies in the cone" % name, m, state, name)
		m = _beast([breath])
		state = _scene(m, [Vector2i(12, 10), Vector2i(13, 10)])
		_wall(state, 11)
		TestFixtures.check(res, "%s is refused with every member behind a wall" % name,
			not _usable(m, breath, state) or _value(m, breath, state) <= CreatureValue.MIN_VALUE, _values(m, state))
		state = _scene(m, [NEXT, Vector2i(12, 10)])
		m.current_mp = i
		TestFixtures.check(res, "%s is refused at %d MP" % [name, i], not _usable(m, breath, state), _values(m, state))


static func _case_charge(res: Dictionary) -> void:
	var charge: EffectAction = _attack("Charge", 0, "enemy:1|seen", "dmg:2:Strike", 1)
	charge.charge = true
	var m: Monster = _beast([charge, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	m.stats["pace"] = 8.0
	var state: BattleState = _scene(m, [HERE + Vector2i(4, 0)])
	m.current_ap = 2
	_pick_check(res, "Charge is picked 4 Paces off with 2 AP", m, state, "Charge")
	TestFixtures.place(state, state.get_enemies(m)[0], NEXT)
	TestFixtures.check(res, "Charge is refused on an adjacent target", not _usable(m, charge, state), _values(m, state))
	TestFixtures.place(state, state.get_enemies(m)[0], HERE + Vector2i(4, 0))
	m.current_ep = 0
	TestFixtures.check(res, "Charge is refused at 0 EP", not _usable(m, charge, state), _values(m, state))


static func _case_rampage(res: Dictionary) -> void:
	var rampage: EffectAction = _with_inflict(_attack("Rampage", 0, "self", "", 1), "inflict:Rampaging")
	var m: Monster = _beast([rampage, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	var state: BattleState = _scene(m, [NEXT], [], WEAK)
	_sturdy(state.get_enemies(m)[0])
	m.current_hp = maxi(1, int(m.stats.get("maximum_hit_points", 2)) / 2)
	_pick_check(res, "Rampage is picked at half HP with 3 AP and an enemy in reach", m, state, "Rampage")
	m.current_hp = int(m.stats.get("maximum_hit_points", 2))
	TestFixtures.check(res, "Rampage is refused above half HP", _value(m, rampage, state) <= CreatureValue.MIN_VALUE,
		_values(m, state))
	m.current_hp = maxi(1, int(m.stats.get("maximum_hit_points", 2)) / 2)
	m.current_ep = 0
	TestFixtures.check(res, "Rampage is refused at 0 EP", not _usable(m, rampage, state), _values(m, state))


static func _shift_defs() -> Array[MonsterDef]:
	MonsterSheet.defs()
	var primary := MonsterDef.new()
	primary.kind = SHIFTER
	primary.stat_weights = {"cognition": 1, "dexterity": 2, "vigor": 3, "wile": 1}
	primary.form_kind = "alt"
	primary.form_partner = SHIFTED
	var form := MonsterDef.new()
	form.kind = SHIFTED
	form.display_name = "Drifter"
	form.stat_weights = {"cognition": 3, "dexterity": 1, "vigor": 1, "wile": 2}
	form.form_kind = "of"
	form.form_partner = SHIFTER
	form.form_harmless = true
	var out: Array[MonsterDef] = [primary, form]
	MonsterSheet._defs.append_array(out)
	return out


#A wounded shifter with its foe out of sight behind a wall flees into its harmless form.
static func _case_shapeshift(res: Dictionary) -> void:
	var defs: Array[MonsterDef] = _shift_defs()
	var shift: EffectAction = _attack("Shapeshift", 0, "self", "", 0, 1)
	shift.shapeshift = true
	var m: Monster = MonsterGenerator.generate(MonsterSheet.def_named(SHIFTER), LEVEL)
	m.kind = SHIFTER
	m.true_kind = SHIFTER
	_ready_beast(m, [shift, _attack("Slash", 1, SINGLE, "dmg:2:Slash")], 4)
	m.stats["pace"] = 2.0
	var state: BattleState = _scene(m, [HERE + Vector2i(9, 0)])
	_wall(state, 12)
	m.current_hp = maxi(1, int(m.stats.get("maximum_hit_points", 4)) / 5)
	_pick_check(res, "Shapeshift is picked unseen when the other form is the better one", m, state, "Shapeshift")
	m.shift_round = state.round_number - 1
	TestFixtures.check(res, "Shapeshift is refused 1 round after a shift", _value(m, shift, state) <= CreatureValue.MIN_VALUE,
		_values(m, state))
	m.shift_round = -1
	m.current_mp = 0
	TestFixtures.check(res, "Shapeshift is refused at 0 MP", not _usable(m, shift, state), _values(m, state))
	for def: MonsterDef in defs:
		MonsterSheet._defs.erase(def)


static func _cloud_row(name: String, cell: String) -> EffectAction:
	return _with_inflict(_attack(name, 0, "self", "", 0, 1), cell)


static func _case_noxious(res: Dictionary) -> void:
	var cloud: EffectAction = _cloud_row("Noxious Cloud", NOXIOUS_CELL)
	var m: Monster = _beast([cloud])
	var state: BattleState = _scene(m, [NEXT, Vector2i(9, 10), Vector2i(10, 11)], [Vector2i(10, 9)])
	var ally: Battler = state.get_allies(m)[1] if state.get_allies(m)[0] == m else state.get_allies(m)[0]
	ally.passive_effects.append("immune:poisoned")
	ally.passive_effects.append("immune:toxic")
	_pick_check(res, "Noxious Cloud is picked over three enemies with an immune ally inside", m, state, "Noxious Cloud")
	m = _beast([cloud])
	state = _scene(m, [NEXT], [Vector2i(9, 10), Vector2i(10, 9)])
	TestFixtures.check(res, "Noxious Cloud is refused with two plain allies and one enemy inside",
		_value(m, cloud, state) <= CreatureValue.MIN_VALUE, _values(m, state))
	m.current_mp = 0
	TestFixtures.check(res, "Noxious Cloud is refused at 0 MP", not _usable(m, cloud, state), _values(m, state))


static func _case_dark(res: Dictionary) -> void:
	var cloud: EffectAction = _cloud_row("Dark Cloud", DARK_CELL)
	var m: Monster = _beast([cloud])
	m.passive_effects.append(StateEffects.BLINDSIGHT_TOKEN)
	m.stats["blindsight"] = 16.0
	var state: BattleState = _scene(m, [HERE + Vector2i(12, 0), HERE + Vector2i(12, 2), HERE + Vector2i(12, -2)], [], SHARP)
	var bow := WeaponData.new()
	bow.is_ranged = true
	for e: Battler in state.get_enemies(m):
		e.equipped_weapon = bow
	_pick_check(res, "Dark Cloud is picked by a Blindsight user under bow fire", m, state, "Dark Cloud")
	var lines: Array[String] = []
	BattleZones.spawn(state, m, BattleZones.active_token(m, cloud.zones), "Dark Cloud", lines)
	TestFixtures.check(res, "Dark Cloud is refused when a dark zone already covers the user",
		_value(m, cloud, state) <= CreatureValue.MIN_VALUE, _values(m, state))
	m.current_mp = 0
	TestFixtures.check(res, "Dark Cloud is refused at 0 MP", not _usable(m, cloud, state), _values(m, state))


static func _def(t: Battler) -> int:
	return roundi(PerkValuation.expected_defense(t))


static func _gain(m: Battler, row: EffectAction, t: Battler, amount: int, state: BattleState) -> String:
	CreatureValue.clear_cache()
	return "gain=%.2f %s" % [CreatureValue.trade_gain(m, row, t, amount, state), str(CreatureValue.last_trade)]


#[beast, state, target, row]: a beast with one trade row and a plain Slash beside one target at NEXT.
static func _trade_scene(cell: String, allies: Array = [], extras: Dictionary = ARMOURED) -> Array:
	var row: EffectAction = _with_inflict(_attack("Pulverize", 0, SINGLE, "dmg:2:Strike", 1), cell)
	var m: Monster = _beast([row, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	var state: BattleState = _scene(m, [NEXT], allies, extras)
	return [m, state, state.get_enemies(m)[0], row]


static func _ledge(state: BattleState) -> void:
	state.battlefield.terrain_heights[HERE] = 3.0
	state.battlefield.terrain_heights[NEXT] = 3.0


static func _trade_cases(res: Dictionary) -> void:
	var s: Array = _trade_scene("inflict:Deposed:on:trade", [Vector2i(11, 11), Vector2i(11, 9)])
	var m: Monster = s[0]
	var state: BattleState = s[1]
	var merc: Battler = s[2]
	var row: EffectAction = s[3]
	var d: int = _def(merc)
	TestFixtures.check(res, "a healthy target trades the half hit for the rider",
		RiderChoice.wants(m, row, merc, d + 2, state), _gain(m, row, merc, d + 2, state))
	var hp: int = merc.current_hp
	merc.current_hp = 2
	TestFixtures.check(res, "a hit that kills in full and not at half is taken in full",
		not RiderChoice.wants(m, row, merc, d + 2, state) and float(CreatureValue.last_trade["kill_lost"]) > 0.0,
		_gain(m, row, merc, d + 2, state))
	merc.current_hp = hp
	TestFixtures.check(res, "a hit whose half is 0 is taken in full",
		not RiderChoice.wants(m, row, merc, d + 1, state) and bool(CreatureValue.last_trade["no_injury"]),
		_gain(m, row, merc, d + 1, state))
	m.known_immunities[merc] = ["immune:" + StateTokens.normalize_token(ConstStates.DEPOSED)]
	TestFixtures.check(res, "a rider the target is known immune to is never traded for",
		not RiderChoice.wants(m, row, merc, d + 2, state), str(m.known_immunities[merc]))
	m.known_immunities.clear()
	var worth: float = PerkValuation.state_value(ConstStates.DEPOSED, merc, m, state)
	var loss: int = floori(worth) + 1
	var amount: int = d + 2 * loss - 1
	var with_pack: bool = RiderChoice.wants(m, row, merc, amount, state)
	var note: String = "worth=%.2f loss=%d pack: %s" % [worth, loss, _gain(m, row, merc, amount, state)]
	s = _trade_scene("inflict:Deposed:on:trade")
	m = s[0]
	state = s[1]
	merc = s[2]
	row = s[3]
	m.current_ap = 0
	TestFixtures.check(res, "Deposed trades with two allies to act and not with none",
		with_pack and not RiderChoice.wants(m, row, merc, amount, state), "%s alone: %s" % [note, _gain(m, row, merc, amount, state)])
	s = _trade_scene("push:size_diff:on:trade")
	m = s[0]
	state = s[1]
	merc = s[2]
	row = s[3]
	merc.stats["size"] = 3
	d = _def(merc)
	var flat_take: bool = RiderChoice.wants(m, row, merc, d + 2, state)
	var flat: String = _gain(m, row, merc, d + 2, state)
	_ledge(state)
	TestFixtures.check(res, "a push off a ledge trades where the flat push does not",
		not flat_take and RiderChoice.wants(m, row, merc, d + 2, state), "flat %s ledge %s" % [flat, _gain(m, row, merc, d + 2, state)])


static func _trade_terms(res: Dictionary) -> void:
	var s: Array = _trade_scene("push:size_diff:on:trade")
	var m: Monster = s[0]
	var state: BattleState = s[1]
	var merc: Battler = s[2]
	var row: EffectAction = s[3]
	merc.stats["size"] = 2
	var d: int = _def(merc)
	CreatureValue.clear_cache()
	var tie: float = CreatureValue.trade_gain(m, row, merc, d + 2, state)
	TestFixtures.check(res, "a tie trades", absf(tie) <= CreatureValue.TRADE_EPS and RiderChoice.wants(m, row, merc, d + 2, state),
		_gain(m, row, merc, d + 2, state))
	merc.stats["size"] = 1
	TestFixtures.check(res, "one Pace over the tie trades", RiderChoice.wants(m, row, merc, d + 2, state),
		_gain(m, row, merc, d + 2, state))
	merc.stats["size"] = 3
	var flat_take: bool = RiderChoice.wants(m, row, merc, d + 2, state)
	for x: int in range(5, 18):
		for y: int in range(5, 16):
			state.battlefield.terrain_heights[Vector2i(x, y)] = 2.0
	for x: int in range(12, 15):
		for y: int in range(9, 12):
			state.battlefield.terrain_heights[Vector2i(x, y)] = 0.0
	TestFixtures.check(res, "a shove into a pit trades where the flat shove does not",
		not flat_take and RiderChoice.wants(m, row, merc, d + 2, state), _gain(m, row, merc, d + 2, state))
	var preview: Dictionary = ShoveResolver.preview_push(m, merc, 1, state)
	var from: Vector2i = state.get_position(merc)
	ShoveResolver.forcible_move(m, merc, 1, state)
	var to: Vector2i = state.get_position(merc)
	var moved: int = maxi(absi(to.x - from.x), absi(to.y - from.y))
	TestFixtures.check(res, "the push preview matches the push", moved == int(preview["paces"]) and moved == 1,
		"%s moved=%d" % [str(preview), moved])
	var bite: EffectAction = _with_inflict(_attack("Bite", 0, SINGLE, "dmg:2:Pierce", 1), "inflict:Grappled:on:trade")
	m = _beast([bite, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	state = _scene(m, [NEXT, HERE + Vector2i(6, 0)], [], ARMOURED)
	merc = state.get_enemies(m)[0]
	(state.get_enemies(m)[1] as Battler).current_hp = 1
	state.flee_enabled = true
	d = _def(merc)
	merc.stats["flee"] = -1000.0
	CreatureValue.clear_cache()
	var still: float = CreatureValue.trade_gain(m, bite, merc, d + 2, state) + 1.0
	var loss: int = floori(still) + 1
	var amount: int = d + 2 * loss - 1
	TestFixtures.check(res, "a flee term under the gate does not trade",
		is_equal_approx(CreatureValue.flee_odds(merc, state), 0.0) and not RiderChoice.wants(m, bite, merc, amount, state),
		"worth=%.2f %s" % [still, _gain(m, bite, merc, amount, state)])
	merc.stats["flee"] = 100.0
	var odds: float = CreatureValue.flee_odds(merc, state)
	TestFixtures.check(res, "a flee term over the gate trades", odds > 0.0 and RiderChoice.wants(m, bite, merc, amount, state),
		"odds=%.2f %s" % [odds, _gain(m, bite, merc, amount, state)])
	var want: float = clampf((100.0 + FleeSystem.swing(merc, state) + FleeSystem.spread(merc, state)) / 100.0, 0.0, 1.0)
	TestFixtures.check(res, "flee odds read the flee value, swing and spread", is_equal_approx(odds, want),
		"%.3f vs %.3f" % [odds, want])
	merc.stats["flee"] = -1000.0
	CreatureValue.clear_cache()
	var plain: float = CreatureValue.trade_gain(m, bite, merc, d + 2, state)
	TestFixtures.check(res, "the follow-up term is 0 with no held row",
		is_equal_approx(CreatureValue.held_follow_up(m, bite, merc, state), 0.0), "")
	var squeeze: EffectAction = _with_inflict(_attack("Squeeze", 2, SINGLE, "dmg:2:Strike"), "inflict:Deposed")
	squeeze.target_spec["held"] = true
	m.action_set.actions.append(squeeze)
	CreatureValue.clear_cache()
	var follow: float = CreatureValue.held_follow_up(m, bite, merc, state)
	var raised: float = CreatureValue.trade_gain(m, bite, merc, d + 2, state)
	TestFixtures.check(res, "the follow-up term adds the held row's value",
		follow > 0.0 and is_equal_approx(raised - plain, follow * CreatureValue.HOLD_FACTOR),
		"follow=%.2f %.2f -> %.2f" % [follow, plain, raised])
	CreatureValue.trade_gain(m, bite, merc, d + 5, state)
	TestFixtures.check(res, "the half is taken after defence",
		int(CreatureValue.last_trade["full"]) == 5 and int(CreatureValue.last_trade["half"]) == 2, str(CreatureValue.last_trade))


static func _trade_kills(res: Dictionary) -> void:
	var row: EffectAction = _with_inflict(_attack("Pulverize", 0, SINGLE, "dmg:2:Strike", 1), "inflict:Deposed:on:trade")
	var m: Monster = _beast([row])
	var state: BattleState = _scene(m, [NEXT, HERE + Vector2i(6, 0)], [], ARMOURED)
	var merc: Battler = state.get_enemies(m)[0]
	var d: int = _def(merc)
	merc.current_hp = 2
	CreatureValue.trade_gain(m, row, merc, d + 2, state)
	TestFixtures.check(res, "a sure kill counts the lost kill against the rider",
		is_equal_approx(float(CreatureValue.last_trade["kill_lost"]), PerkValuation.KILL_VALUE), _gain(m, row, merc, d + 2, state))
	(state.get_enemies(m)[1] as Battler).is_dead = true
	TestFixtures.check(res, "a sure kill on the last enemy is never traded",
		not RiderChoice.wants(m, row, merc, d + 2, state) and float(CreatureValue.last_trade["kill_lost"]) > PerkValuation.KILL_VALUE,
		_gain(m, row, merc, d + 2, state))
	var brute: EffectAction = _with_inflict(_attack("Brute Force", 0, SINGLE, "dmg:2:Strike", 1), "push:size_diff:on:trade")
	m = _beast([brute])
	state = _scene(m, [NEXT, HERE + Vector2i(6, 0)], [], ARMOURED)
	merc = state.get_enemies(m)[0]
	merc.stats["size"] = 3
	_ledge(state)
	d = _def(merc)
	merc.current_hp = 3
	TestFixtures.check(res, "a fall that downs the target keeps the kill",
		RiderChoice.wants(m, brute, merc, d + 3, state) and is_equal_approx(float(CreatureValue.last_trade["kill_lost"]), 0.0),
		_gain(m, brute, merc, d + 3, state))


static func _whip_trade(res: Dictionary) -> void:
	var whip: EffectAction = _with_inflict(_attack("Tail Whip", 0, TAIL_WHIP, "dmg:2:Strike", 1), "inflict:Deposed:on:trade")
	var m: Monster = _beast([whip])
	var state: BattleState = _scene(m, [NEXT, Vector2i(12, 10)], [Vector2i(11, 11), Vector2i(11, 9)], ARMOURED)
	var a: Battler = state.get_enemies(m)[0]
	var b: Battler = state.get_enemies(m)[1]
	b.stats["defend_reduction"] = 0.0
	b.stats["dexterity"] = 1
	var amount: int = _def(a) + 2
	b.current_hp = maxi(2, amount - _def(b))
	TestFixtures.check(res, "Tail Whip trades on the healthy member", RiderChoice.wants(m, whip, a, amount, state),
		_gain(m, whip, a, amount, state))
	TestFixtures.check(res, "Tail Whip hits the member it would down in full", not RiderChoice.wants(m, whip, b, amount, state),
		_gain(m, whip, b, amount, state))


static func _pair_note(picks: Array) -> String:
	var parts: Array[String] = []
	for p: Dictionary in picks:
		parts.append("%s->%s=%.2f" % [(p["action"] as ActionData).action_name, (p["target"] as Battler).merc_name, float(p["value"])])
	return " ".join(parts)


static func _pair_cases(res: Dictionary) -> void:
	var slash: EffectAction = _attack("Slash", 1, SINGLE, "dmg:2:Slash")
	var gnash: EffectAction = _attack("Gnash", 2, SINGLE, "dmg:2:Pierce")
	var m: Monster = _beast([slash, gnash])
	var state: BattleState = _scene(m, [NEXT])
	(state.get_enemies(m)[0] as Battler).passive_effects.append("protected:slash")
	CreatureValue.clear_cache()
	var picks: Array = CreatureValue.pair(m, [slash, gnash], state)
	TestFixtures.check(res, "the pair swings the higher damage component first",
		picks.size() == 2 and picks[0]["action"] == gnash, _pair_note(picks))
	state = _scene(m, [NEXT, Vector2i(11, 11)])
	var low: Battler = state.get_enemies(m)[0]
	low.current_hp = 1
	CreatureValue.clear_cache()
	picks = CreatureValue.pair(m, [slash, gnash], state)
	TestFixtures.check(res, "the second component retargets after an expected kill",
		picks.size() == 2 and picks[0]["target"] == low and picks[1]["target"] != low, _pair_note(picks))
	var spread: float = float(picks[0]["value"]) + float(picks[1]["value"]) if picks.size() == 2 else 0.0
	low.is_dead = true
	CreatureValue.clear_cache()
	var same: float = float(picks[0]["value"]) + CreatureValue.member_value(m, picks[1]["action"], low, state, true) \
		if picks.size() == 2 else 0.0
	low.is_dead = false
	TestFixtures.check(res, "a pair on two targets beats a pair on one overkilled target", spread > same + 0.5,
		"%.2f vs %.2f" % [spread, same])
	TestFixtures.check(res, "no pair with one component", CreatureValue.pair(m, [slash], state).is_empty(), "")


static func _best(m: Battler, row: EffectAction, state: BattleState) -> Battler:
	CreatureValue.clear_cache()
	return CreatureValue.best_target(m, row, state)["target"]


static func _scores(m: Battler, row: EffectAction, state: BattleState) -> String:
	CreatureValue.clear_cache()
	var parts: Array[String] = []
	for s: Array in CreatureValue.best_target(m, row, state)["scores"]:
		parts.append("%s=%.2f" % [(s[0] as Battler).merc_name, float(s[1])])
	return " ".join(parts)


static func _target_cases(res: Dictionary) -> void:
	var chuck: EffectAction = _attack("Chuck", 0, THROW, "dmg:2:Strike")
	var m: Monster = _beast([chuck])
	var state: BattleState = _scene(m, [NEXT, HERE + Vector2i(5, 0)])
	var near: Battler = state.get_enemies(m)[0]
	var far: Battler = state.get_enemies(m)[1]
	var hp: int = far.current_hp
	far.current_hp = 1
	TestFixtures.check(res, "a kill beats the nearest target", _best(m, chuck, state) == far, _scores(m, chuck, state))
	far.current_hp = hp
	near.stats["dexterity"] = 1
	far.stats["dexterity"] = 10
	TestFixtures.check(res, "a higher threat beats the nearest target", _best(m, chuck, state) == far,
		"threat %.2f vs %.2f %s" % [PerkValuation.threat_of(far, m, state), PerkValuation.threat_of(near, m, state),
		_scores(m, chuck, state)])
	far.stats["dexterity"] = near.stats["dexterity"]
	StateCascade.apply_state(far, ConstStates.DYING, null, "", "engine:test")
	far.current_hp = 0
	TestFixtures.check(res, "a Dying target is scored like any target and a kill needs 1 damage",
		_best(m, chuck, state) == far, _scores(m, chuck, state))
	var cells: Array = []
	for x: int in range(2, 6):
		for y: int in [-2, 2]:
			cells.append(HERE + Vector2i(x, y))
	state = _scene(m, cells)
	CreatureValue.clear_cache()
	var scores: Array = CreatureValue.best_target(m, chuck, state)["scores"]
	TestFixtures.check(res, "no more than the target cap is scored", scores.size() == CreatureValue.TARGET_CAP,
		"%d of %d" % [scores.size(), cells.size()])


static func _row_value(m: Battler, row: ActionData, state: BattleState) -> Dictionary:
	CreatureValue.clear_cache()
	return CreatureValue.row_value(m, row, state, {})


static func _members(got: Dictionary) -> String:
	var parts: Array[String] = []
	for b: Battler in got["members"]:
		parts.append(b.merc_name)
	return "%s value=%.2f" % [", ".join(parts), float(got["value"])]


static func _aim_cases(res: Dictionary) -> void:
	var breath: EffectAction = _attack("Breath Weapon (Elemental)", 0, BREATH, "dmg:2:Fire", 0, 1)
	var m: Monster = _beast([breath])
	var state: BattleState = _scene(m, [Vector2i(9, 10), Vector2i(8, 10), NEXT, Vector2i(12, 10), Vector2i(11, 11)])
	var enemies: Array = state.get_enemies(m)
	for i: int in range(enemies.size()):
		if i < 2:
			(enemies[i] as Battler).current_hp = 1
		else:
			(enemies[i] as Battler).stats["defend_reduction"] = 20.0
			(enemies[i] as Battler).stats["pain_limit"] = 1
	var got: Dictionary = _row_value(m, breath, state)
	TestFixtures.check(res, "a cone over two wounded beats one over three healthy when it kills",
		(got["members"] as Array).has(enemies[0]) and (got["members"] as Array).has(enemies[1]), _members(got))
	var dive: EffectAction = _attack("Dive Bomb", 0, DIVE_BOMB, "dmg:2:Strike", 1)
	dive.dive = true
	m = _beast([dive])
	m.stats["fly"] = 4
	state = _scene(m, [NEXT, Vector2i(12, 10), Vector2i(11, 11)])
	state.set_height(m, 5)
	var clear: float = _value(m, dive, state)
	m = _beast([dive])
	m.stats["fly"] = 4
	state = _scene(m, [NEXT, Vector2i(12, 10), Vector2i(11, 11)], [Vector2i(12, 11)])
	state.set_height(m, 5)
	var crowded: float = _value(m, dive, state)
	TestFixtures.check(res, "an ally inside lowers the Dive Bomb aim", clear > CreatureValue.MIN_VALUE and crowded < clear,
		"%.2f -> %.2f" % [clear, crowded])
	m = _beast([breath])
	state = _scene(m, [NEXT, Vector2i(13, 10)])
	_wall(state, 12)
	got = _row_value(m, breath, state)
	TestFixtures.check(res, "a member behind cover is not counted", (got["members"] as Array).size() == 1, _members(got))
	var cube: EffectAction = _attack("Stomp", 0, "point|seen|range:8|area:cube:2", "dmg:2:Strike")
	m = _beast([cube], 10)
	state = _scene(m, [HERE + Vector2i(5, 0), HERE + Vector2i(6, 0)])
	got = _row_value(m, cube, state)
	TestFixtures.check(res, "a Size 10 user places a cube over two", (got["members"] as Array).size() == 2, _members(got))


static func _charge_cases(res: Dictionary) -> void:
	var charge: EffectAction = _attack("Charge", 0, "enemy:1|seen", "dmg:2:Strike", 1)
	charge.charge = true
	var slash: EffectAction = _attack("Slash", 1, SINGLE, "dmg:2:Slash")
	var m: Monster = _beast([charge, slash])
	m.stats["pace"] = 8.0
	var state: BattleState = _scene(m, [HERE + Vector2i(3, 0), HERE + Vector2i(0, 5)])
	CreatureValue.clear_cache()
	var run: Dictionary = CreatureValue.charge_value(m, charge, state)
	TestFixtures.check(res, "Charge takes the farther target for the longer run", run["target"] == state.get_enemies(m)[1],
		"%s max=%d" % [str(run), ChargeMover.max_paces(m)])
	m.current_ap = 1
	CreatureValue.clear_cache()
	var bare: float = float(CreatureValue.charge_value(m, charge, state)["value"])
	var snap: EffectAction = _attack("Snap", 2, SINGLE, "dmg:2:Pierce")
	snap.is_reactive = true
	m.action_set.actions.append(snap)
	CreatureValue.clear_cache()
	var held: float = float(CreatureValue.charge_value(m, charge, state)["value"])
	m.action_set.actions.erase(snap)
	TestFixtures.check(res, "with 1 AP a Charge scores 0 unless the user holds a reaction row",
		bare <= CreatureValue.MIN_VALUE and held > CreatureValue.MIN_VALUE, "%.2f %.2f" % [bare, held])
	state = _scene(m, [HERE + Vector2i(12, 0)])
	CreatureValue.clear_cache()
	var short: Dictionary = CreatureValue.charge_value(m, charge, state)
	TestFixtures.check(res, "Charge scores 0 when the stop is short of reach", float(short["value"]) <= CreatureValue.MIN_VALUE,
		str(short))
	state = _scene(m, [NEXT])
	var merc: Battler = state.get_enemies(m)[0]
	var base: float = CreatureValue.amount(m, slash, merc, state)
	StateCascade.apply_state(m, ConstStates.CHARGING, null, "", "engine:test")
	m.state_severity[ConstStates.CHARGING] = 2
	var raised: float = CreatureValue.amount(m, slash, merc, state)
	StateCascade.remove_state(m, ConstStates.CHARGING)
	m.state_severity.erase(ConstStates.CHARGING)
	TestFixtures.check(res, "the follow-up amount adds the Charging severity", is_equal_approx(raised - base, 2.0),
		"%.2f -> %.2f" % [base, raised])


static func _advance_cases(res: Dictionary) -> void:
	var chuck: EffectAction = _attack("Chuck", 1, THROW, "dmg:2:Strike")
	var m: Monster = _beast([_attack("Slash", 0, SINGLE, "dmg:2:Slash"), chuck])
	m.stats["pace"] = 2.0
	var gap: int = CreatureValue.HORIZON_MOVES * maxi(1, PaceBudget.pace_per_move(m))
	var state: BattleState = _scene(m, [HERE + Vector2i(mini(gap, 5), 0)])
	(state.get_enemies(m)[0] as Battler).passive_effects.append("protected:strike")
	CreatureValue.clear_cache()
	var adv: float = CreatureValue.advance_value(m, state, 3)
	TestFixtures.check(res, "the creature closes when the Slash value beats the Chuck value",
		adv > _value(m, chuck, state) and _pick(m, state) == "none", "adv=%.2f %s" % [adv, _values(m, state)])
	StateCascade.apply_state(m, ConstStates.ROOTED, null, "", "engine:test")
	_pick_check(res, "the creature keeps throwing when Rooted", m, state, "Chuck")
	StateCascade.remove_state(m, ConstStates.ROOTED)
	state = _scene(m, [HERE + Vector2i(gap, 0)])
	CreatureValue.clear_cache()
	TestFixtures.check(res, "the creature closes across a gap of 3 Moves",
		CreatureValue.advance_value(m, state, 3) > CreatureValue.MIN_VALUE, "gap=%d %s" % [gap, _values(m, state)])
	state = _scene(m, [HERE + Vector2i(gap + 2, 0)])
	TestFixtures.check(res, "advance scores 0 beyond 3 Moves", is_equal_approx(CreatureValue.advance_value(m, state, 3), 0.0),
		"gap=%d" % (gap + 2))
	state = _scene(m, [HERE + Vector2i(gap, 0)])
	StateCascade.apply_state(m, ConstStates.GRAPPLED, null, "", "engine:test")
	var held: float = CreatureValue.advance_value(m, state, 3)
	StateCascade.remove_state(m, ConstStates.GRAPPLED)
	TestFixtures.check(res, "advance scores 0 while Grappled", is_equal_approx(held, 0.0), "%.2f" % held)
	m.stats["fly"] = 4
	state.set_height(m, 2)
	TestFixtures.check(res, "a flyer stays up against melee-only enemies",
		not CreatureValue.attacks_at_range(state.get_enemies(m)[0]) and is_equal_approx(CreatureValue.advance_value(m, state, 3), 0.0), "")
	m.stats.erase("fly")
	state = _scene(m, [HERE + Vector2i(gap, 0)])
	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			if dx != 0 or dy != 0:
				TestFixtures.put(state.battlefield, Vector3i(HERE.x + dx, HERE.y + dy, 0), {"cell_type": "wall", "height": 10.0, "size": 10})
	state.battlefield.los_version += 1
	TestFixtures.check(res, "advance scores 0 when boxed in",
		CreatureValue.boxed_in(m, state) and is_equal_approx(CreatureValue.advance_value(m, state, 3), 0.0), "")


static func _rampage_cases(res: Dictionary) -> void:
	var rampage: EffectAction = _with_inflict(_attack("Rampage", 0, "self", "", 1), "inflict:Rampaging")
	var m: Monster = _beast([rampage, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	var state: BattleState = _scene(m, [NEXT], [], WEAK)
	m.current_hp = maxi(1, int(m.stats.get("maximum_hit_points", 2)) / 2)
	var first: float = _value(m, rampage, state)
	m.current_ap = 1
	var last: float = _value(m, rampage, state)
	m.current_ap = 3
	TestFixtures.check(res, "Rampage is worth most in the first slot at half HP", first > CreatureValue.MIN_VALUE and first > last,
		"%.2f %.2f" % [first, last])
	state = _scene(m, [HERE + Vector2i(15, 0)], [], WEAK)
	TestFixtures.check(res, "Rampage is held with no enemy within the horizon",
		_value(m, rampage, state) <= CreatureValue.MIN_VALUE, _values(m, state))
	state = _scene(m, [NEXT], [], WEAK)
	(state.get_enemies(m)[0] as Battler).current_hp = 1
	_pick_check(res, "the attack is chosen over Rampage when it kills", m, state, "Slash")


static func _shifter(rows: Array) -> Monster:
	var m: Monster = MonsterGenerator.generate(MonsterSheet.def_named(SHIFTER), LEVEL)
	m.kind = SHIFTER
	m.true_kind = SHIFTER
	_ready_beast(m, rows, 4)
	m.stats["pace"] = 2.0
	return m


static func _shift_cases(res: Dictionary) -> void:
	var defs: Array[MonsterDef] = _shift_defs()
	var shift: EffectAction = _attack("Shapeshift", 0, "self", "", 0, 1)
	shift.shapeshift = true
	var m: Monster = _shifter([shift, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	var state: BattleState = _scene(m, [NEXT])
	m.disguised = true
	_pick_check(res, "a disguised creature holds its disguise and attacks", m, state, "Slash")
	m.disguised = false
	state = _scene(m, [HERE + Vector2i(9, 0)])
	_wall(state, 12)
	m.current_hp = maxi(1, int(m.stats.get("maximum_hit_points", 4)) / 4)
	_pick_check(res, "a creature at a quarter HP flees unseen into its harmless form", m, state, "Shapeshift")
	state = _scene(m, [HERE + Vector2i(9, 0)])
	TestFixtures.check(res, "no shift in sight of an opponent", _value(m, shift, state) <= CreatureValue.MIN_VALUE, _values(m, state))
	var breath: EffectAction = _attack("Breath Weapon (Elemental)", 2, BREATH, "dmg:2:Fire", 0, 1)
	m = _shifter([shift, breath])
	state = _scene(m, [NEXT, Vector2i(12, 10)])
	m.current_mp = 1
	_pick_check(res, "the last MP goes to the breath over Shapeshift", m, state, breath.action_name)
	for def: MonsterDef in defs:
		MonsterSheet._defs.erase(def)


static func _cloud_cases(res: Dictionary) -> void:
	var cloud: EffectAction = _cloud_row("Noxious Cloud", NOXIOUS_CELL)
	var m: Monster = _beast([cloud])
	var state: BattleState = _scene(m, [NEXT, Vector2i(9, 10), Vector2i(10, 11)])
	var lines: Array[String] = []
	BattleZones.spawn(state, m, BattleZones.active_token(m, cloud.zones), "Noxious Cloud", lines)
	TestFixtures.check(res, "a second Noxious Cloud over the same enemies scores 0",
		_value(m, cloud, state) <= CreatureValue.MIN_VALUE, _values(m, state))
	m = _beast([cloud])
	state = _scene(m, [NEXT, Vector2i(9, 10)], [Vector2i(10, 9), Vector2i(10, 11), Vector2i(9, 9)])
	var pack: Array = state.get_allies(m).filter(func(b: Battler) -> bool: return b != m)
	(pack[2] as Battler).passive_effects.append("immune:poisoned")
	(pack[2] as Battler).passive_effects.append("immune:toxic")
	TestFixtures.check(res, "a mixed pack inside refuses Noxious Cloud", _value(m, cloud, state) <= CreatureValue.MIN_VALUE,
		_values(m, state))
	var dark: EffectAction = _cloud_row("Dark Cloud", DARK_CELL)
	m = _beast([dark])
	state = _scene(m, [HERE + Vector2i(12, 0), HERE + Vector2i(12, 2)], [], SHARP)
	var melee_only: float = _value(m, dark, state)
	var bow := WeaponData.new()
	bow.is_ranged = true
	for e: Battler in state.get_enemies(m):
		e.equipped_weapon = bow
	var cover: float = _value(m, dark, state)
	TestFixtures.check(res, "Dark Cloud without Blindsight scores only cover from ranged enemies",
		melee_only <= CreatureValue.MIN_VALUE and cover > CreatureValue.MIN_VALUE, "%.2f %.2f" % [melee_only, cover])
	m = _beast([cloud, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	state = _scene(m, [HERE + Vector2i(2, 0), HERE + Vector2i(-2, 0), HERE + Vector2i(0, 2)], [], ARMOURED)
	for e: Battler in state.get_enemies(m):
		e.passive_effects.append("protected:slash")
	_pick_check(res, "Noxious Cloud is cast with nobody in weapon reach", m, state, "Noxious Cloud")


#A shifter out of reach of every enemy counts the other form's advance; within reach it does not.
static func _form_advance_cases(res: Dictionary) -> void:
	var defs: Array[MonsterDef] = _shift_defs()
	defs[1].size = 8
	var shift: EffectAction = _attack("Shapeshift", 0, "self", "", 0, 1)
	shift.shapeshift = true
	var m: Monster = _shifter([shift, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	var into: MonsterDef = defs[1]
	var reach: int = CreatureValue.HORIZON_MOVES * maxi(1, PaceBudget.pace_per_move(m)) + 1
	var state: BattleState = _scene(m, [HERE + Vector2i(reach + 2, 0)])
	_wall(state, HERE.x + 2)
	CreatureValue.clear_cache()
	var now: float = CreatureValue.best_attack_value(m, state)
	var adv: float = CreatureValue.form_advance_value(m, into, state)
	var gain: float = maxf(0.0, CreatureValue.form_attack_value(m, into, state) - now) * CreatureValue.FORM_HORIZON_TURNS * m.max_ap()
	var with_term: float = CreatureValue.shift_value(m, state)
	TestFixtures.check(res, "the other form's advance adds to Shapeshift when only that form reaches an enemy",
		now <= CreatureValue.MIN_VALUE and adv > 0.0 and absf(with_term - gain - adv) < 0.001,
		"now=%.2f adv=%.2f gain=%.2f shift=%.2f" % [now, adv, gain, with_term])
	state = _scene(m, [HERE + Vector2i(reach - 1, 0)])
	_wall(state, HERE.x + 2)
	CreatureValue.clear_cache()
	now = CreatureValue.best_attack_value(m, state)
	gain = maxf(0.0, CreatureValue.form_attack_value(m, into, state) - now) * CreatureValue.FORM_HORIZON_TURNS * m.max_ap()
	var plain: float = CreatureValue.shift_value(m, state)
	TestFixtures.check(res, "no advance term when the current form reaches an enemy",
		now > CreatureValue.MIN_VALUE and absf(plain - gain) < 0.001, "now=%.2f gain=%.2f shift=%.2f" % [now, gain, plain])
	for def: MonsterDef in defs:
		MonsterSheet._defs.erase(def)


#A cloud counts only enemies that take a turn before it ends; turn order before the user still counts.
static func _cloud_turn_cases(res: Dictionary) -> void:
	var cloud: EffectAction = _cloud_row("Noxious Cloud", NOXIOUS_CELL)
	var m: Monster = _beast([cloud, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	var state: BattleState = _scene(m, [HERE + Vector2i(2, 0), HERE + Vector2i(-2, 0), HERE + Vector2i(0, 2)], [], ARMOURED)
	for e: Battler in state.get_enemies(m):
		e.passive_effects.append("protected:slash")
	var after: Array[Battler] = [m]
	after.append_array(state.get_enemies(m))
	state.turn_queue = after
	var base: float = _value(m, cloud, state)
	var before: Array[Battler] = []
	before.append_array(state.get_enemies(m))
	before.append(m)
	state.turn_queue = before
	var early: float = _value(m, cloud, state)
	TestFixtures.check(res, "enemies acting before the user still take a turn in a turn_start cloud",
		base > CreatureValue.MIN_VALUE and is_equal_approx(base, early), "%.2f %.2f" % [base, early])
	_pick_check(res, "Noxious Cloud is picked while the enemies take turns", m, state, "Noxious Cloud")
	var alone: Array[Battler] = [m]
	state.turn_queue = alone
	TestFixtures.check(res, "enemies with no turn before the cloud ends give it no value",
		_value(m, cloud, state) <= CreatureValue.MIN_VALUE, _values(m, state))
	_pick_check(res, "Noxious Cloud is refused when no enemy takes a turn inside it", m, state, "none")


#A Dive Bomb aim over an ally under half HP is passed over while another aim exists.
static func _dive_ally_cases(res: Dictionary) -> void:
	var dive: EffectAction = _attack("Dive Bomb", 0, DIVE_BOMB, "dmg:2:Strike", 1)
	dive.dive = true
	var m: Monster = _beast([dive])
	m.stats["fly"] = 4
	var state: BattleState = _scene(m, [NEXT, Vector2i(11, 11), Vector2i(12, 11)], [Vector2i(12, 10)])
	state.set_height(m, 5)
	var ally: Battler = state.get_allies(m).filter(func(b: Battler) -> bool: return b != m)[0]
	ally.stats["defend_reduction"] = 40.0
	var healthy: Dictionary = _row_value(m, dive, state)
	TestFixtures.check(res, "a healthy ally inside the best Dive Bomb aim keeps that aim",
		(healthy["allies"] as Array).has(ally) and (healthy["members"] as Array).size() == 3, _members(healthy))
	ally.current_hp = 1
	var weak: Dictionary = _row_value(m, dive, state)
	TestFixtures.check(res, "a Dive Bomb aim over an ally under half HP is passed over",
		not (weak["allies"] as Array).has(ally) and not (weak["members"] as Array).is_empty(), _members(weak))


#The executed Dive Bomb strikes the aim the choice scored, which leaves out an ally under half HP.
static func _aim_pass_cases(res: Dictionary) -> void:
	var dive: EffectAction = _attack("Dive Bomb", 0, DIVE_BOMB, "dmg:2:Strike", 1)
	dive.dive = true
	var m: Monster = _beast([dive])
	m.stats["fly"] = 4
	var state: BattleState = _scene(m, [NEXT, Vector2i(11, 11), Vector2i(12, 11)], [Vector2i(12, 10)])
	state.set_height(m, 5)
	var ally: Battler = state.get_allies(m).filter(func(b: Battler) -> bool: return b != m)[0]
	ally.stats["defend_reduction"] = 40.0
	ally.current_hp = 1
	var pick: Dictionary = CreatureChoice.pick(m, [dive], {}, state)
	var decision: Dictionary = dive.to_decision_dict(m, {"state": state, "current_target": pick.get("target")})
	var fresh_has_ally: bool = (decision["hits"] as Array).has(ally)
	var lines: Array[String] = []
	AutoBattle._run_slot(m, decision, state, 0, AutoBattle.new_turn(m, state), lines)
	var text: String = "\n".join(lines)
	TestFixtures.check(res, "a Dive Bomb runs on the chosen aim, not a fresh aim over the weak ally",
		fresh_has_ally and text.contains("Dive Bomb") and not text.contains(ally.merc_name),
		"fresh=%s %s" % [fresh_has_ally, text])
	var other: EffectAction = _attack("Slash", 1, SINGLE, "dmg:2:Slash")
	CreatureChoice.chosen_aim = {"merc": m, "action": other, "aim": {"rect": Rect2i(0, 0, 1, 1)}}
	var plain: Dictionary = {"type": "effect", "effect": dive, "hits": [ally], "target": ally}
	TestFixtures.check(res, "an aim chosen for another row leaves the decision as built",
		AutoBattle._chosen_aim(m, plain, state) == plain and CreatureChoice.chosen_aim.is_empty(), str(CreatureChoice.chosen_aim))


#has_far_option is true only for a held, non-reactive effect row with something to hit now.
static func _far_option_cases(res: Dictionary) -> void:
	var chuck: EffectAction = _attack("Chuck", 0, THROW, "dmg:2:Strike")
	var m: Monster = _beast([chuck])
	var state: BattleState = _scene(m, [HERE + Vector2i(5, 0)])
	TestFixtures.check(res, "a creature with Chuck and a foe in range has a far option", CreatureChoice.has_far_option(m, state), "")
	var reactive: EffectAction = _attack("Chuck", 0, THROW, "dmg:2:Strike")
	reactive.is_reactive = true
	var r: Monster = _beast([reactive])
	var r_state: BattleState = _scene(r, [HERE + Vector2i(5, 0)])
	TestFixtures.check(res, "a reaction row is no far option", not CreatureChoice.has_far_option(r, r_state), "")
	_wall(state, 12)
	TestFixtures.check(res, "Chuck with no line of sight is no far option", not CreatureChoice.has_far_option(m, state), "")


#A creature that cannot walk scores no advance, so it never gives up a row for a move.
static func _pace_cases(res: Dictionary) -> void:
	var m: Monster = _beast([_attack("Slash", 0, SINGLE, "dmg:2:Slash")])
	var state: BattleState = _scene(m, [NEXT], [], WEAK)
	var open: float = CreatureValue.advance_value(m, state, 3)
	TestFixtures.check(res, "an advance toward a foe in reach scores above 0", open > CreatureValue.MIN_VALUE, str(open))
	StateCascade.apply_state(m, ConstStates.DEBILITATED, null, "", "engine:test")
	var stuck: float = CreatureValue.advance_value(m, state, 3)
	TestFixtures.check(res, "a creature at pace 0 scores no advance", PaceBudget.pace_per_move(m) == 0 and stuck == 0.0,
		"pace %d value %.2f" % [PaceBudget.pace_per_move(m), stuck])


static func _live(name: String) -> ActionData:
	var parsed: Dictionary = ActionSheet.row(name)
	return null if parsed.is_empty() else ActionSheet.build_action(parsed)


static func _live_rows(names: Array) -> Array:
	var out: Array = []
	for n: String in names:
		var a: ActionData = _live(n)
		if a != null:
			out.append(a)
	return out


#Slash, Gnash and Crush from the sheet: the row whose damage type the target does not resist is picked.
static func _live_typed_rows(res: Dictionary) -> void:
	var names: Array = ["Slash", "Gnash", "Crush"]
	var types: Array = []
	for row: Variant in _live_rows(names):
		types.append(String(((row as EffectAction).damage_packets[0] as Dictionary).get("type", "")).to_lower())
	TestFixtures.check(res, "the sheet holds Slash, Gnash and Crush with three damage types",
		types.size() == 3 and types[0] != types[1] and types[1] != types[2] and types[0] != types[2], str(types))
	if types.size() != 3:
		return
	for i: int in range(3):
		var m: Monster = _beast(_live_rows(names))
		var state: BattleState = _scene(m, [NEXT])
		var merc: Battler = state.get_enemies(m)[0]
		for j: int in range(3):
			if j != i:
				merc.passive_effects.append("protected:" + String(types[j]))
		_pick_check(res, "sheet %s is picked when the target resists the other two types" % names[i], m, state, names[i])


#Sheet melee and thrown rows: each is picked where its own cells make it the best row.
static func _live_attack_rows(res: Dictionary) -> void:
	var m: Monster = _beast(_live_rows(["Slash", "Chuck"]))
	var state: BattleState = _scene(m, [HERE + Vector2i(5, 0)])
	StateCascade.apply_state(m, ConstStates.ROOTED, null, "", "engine:test")
	_pick_check(res, "sheet Chuck is picked when Rooted with the enemy 5 Paces off", m, state, "Chuck")
	m = _beast(_live_rows(["Multistrike", "Slash", "Gnash"]))
	state = _scene(m, [NEXT])
	m.current_ap = 1
	_pick_check(res, "sheet Multistrike is picked with 1 AP and two components in reach", m, state, "Multistrike")
	for name: String in ["Bite", "Grasp"]:
		m = _beast(_live_rows([name, "Slash"]))
		state = _scene(m, [NEXT], [], ARMOURED)
		_pick_check(res, "sheet %s is picked on a healthy target it can hold" % name, m, state, name)
		StateCascade.apply_state(state.get_enemies(m)[0], ConstStates.GRAPPLED, null, "", "engine:test")
		_pick_check(res, "sheet %s loses to Slash on a held target" % name, m, state, "Slash")
	m = _beast(_live_rows(["Pulverize", "Slash"]))
	state = _scene(m, [NEXT], [Vector2i(11, 11), Vector2i(11, 9)], ARMOURED)
	_pick_check(res, "sheet Pulverize is picked with two allies still to act", m, state, "Pulverize")
	m = _beast(_live_rows(["Brute Force", "Crush"]))
	state = _scene(m, [NEXT], [], ARMOURED)
	state.battlefield.terrain_heights[HERE] = 3.0
	state.battlefield.terrain_heights[NEXT] = 3.0
	_pick_check(res, "sheet Brute Force is picked on a smaller target at a ledge", m, state, "Brute Force")
	state.battlefield.terrain_heights.clear()
	state.get_enemies(m)[0].stats["defend_reduction"] = 2.0
	state.get_enemies(m)[0].stats["size"] = 4
	_pick_check(res, "sheet Brute Force loses to Crush on an equal Size target", m, state, "Crush")


#Sheet rows with an area band or a dive: the shape the actor's Size selects decides the pick.
static func _live_area_rows(res: Dictionary) -> void:
	var m: Monster = _beast(_live_rows(["Slash", "Tail Whip"]), 6)
	var fp: int = m.footprint_paces()
	var state: BattleState = _scene(m, [HERE + Vector2i(fp, 0), HERE + Vector2i(fp + 1, 0)])
	_pick_check(res, "sheet Tail Whip is picked with two enemies in its cone", m, state, "Tail Whip")
	m = _beast(_live_rows(["Dive Bomb", "Chuck"]), 6)
	m.stats["fly"] = 4
	state = _scene(m, [Vector2i(13, 10), Vector2i(14, 10), Vector2i(13, 11)])
	state.set_height(m, 5)
	_pick_check(res, "sheet Dive Bomb is picked airborne over three enemies in its square", m, state, "Dive Bomb")
	state.set_height(m, 0)
	var dive: ActionData = _live("Dive Bomb")
	TestFixtures.check(res, "sheet Dive Bomb is worth nothing on the ground", _value(m, dive, state) <= CreatureValue.MIN_VALUE,
		_values(m, state))
	for name: String in ["Breath Weapon (Elemental)", "Breath Weapon (Esoteric)"]:
		m = _beast(_live_rows([name, "Slash"]))
		state = _scene(m, [NEXT, Vector2i(12, 10)])
		_pick_check(res, "sheet %s is picked with two enemies in its cone" % name, m, state, name)


#Sheet Charge, Rampage and Shapeshift picks.
static func _live_self_rows(res: Dictionary) -> void:
	var m: Monster = _beast(_live_rows(["Charge", "Slash"]))
	m.stats["pace"] = 8.0
	var state: BattleState = _scene(m, [HERE + Vector2i(4, 0)])
	m.current_ap = 2
	_pick_check(res, "sheet Charge is picked 4 Paces off with 2 AP", m, state, "Charge")
	m = _beast(_live_rows(["Rampage", "Slash"]))
	state = _scene(m, [NEXT], [], WEAK)
	_sturdy(state.get_enemies(m)[0])
	m.current_hp = maxi(1, int(m.stats.get("maximum_hit_points", 2)) / 2)
	_pick_check(res, "sheet Rampage is picked at half HP with 3 AP and an enemy in reach", m, state, "Rampage")
	m.current_hp = int(m.stats.get("maximum_hit_points", 2))
	TestFixtures.check(res, "sheet Rampage is worth nothing above half HP",
		_value(m, _live("Rampage"), state) <= CreatureValue.MIN_VALUE, _values(m, state))
	var defs: Array[MonsterDef] = _shift_defs()
	var s: Monster = MonsterGenerator.generate(MonsterSheet.def_named(SHIFTER), LEVEL)
	s.kind = SHIFTER
	s.true_kind = SHIFTER
	_ready_beast(s, _live_rows(["Shapeshift", "Slash"]), 4)
	s.stats["pace"] = 2.0
	state = _scene(s, [HERE + Vector2i(9, 0)])
	_wall(state, 12)
	s.current_hp = maxi(1, int(s.stats.get("maximum_hit_points", 4)) / 5)
	_pick_check(res, "sheet Shapeshift is picked unseen when the other form is the better one", s, state, "Shapeshift")
	for def: MonsterDef in defs:
		MonsterSheet._defs.erase(def)


static func _default_row(names: Array) -> ActionData:
	for a: ActionData in ActionSheet.default_set().actions:
		if names.has(a.action_name):
			return a
	return null


#Break Free and Get Up from the sheet pass only for the state they end; Advantage Attack costs only its EP.
static func _live_special_rows(res: Dictionary) -> void:
	var m: Monster = _beast([])
	var state: BattleState = _scene(m, [NEXT])
	var ctx: Dictionary = {"state": state}
	var pairs: Array = [[["break_free", "Break Free"], ConstStates.GRAPPLED], [["get_up", "Get Up"], ConstStates.DEPOSED]]
	for pair: Array in pairs:
		var row: ActionData = _default_row(pair[0])
		var label: String = String((pair[0] as Array)[1])
		if row == null or row.decision == null:
			TestFixtures.check(res, "the default set holds %s" % label, false, "")
			continue
		var free: bool = bool(row.decision.run_plain(m, ctx)["passed"])
		StateCascade.apply_state(m, String(pair[1]), null, "", "engine:test")
		var held: bool = bool(row.decision.run_plain(m, ctx)["passed"])
		StateCascade.remove_state(m, String(pair[1]))
		TestFixtures.check(res, "sheet %s passes a creature only while it is %s" % [label, pair[1]], held and not free,
			"with %s, without %s" % [held, free])
	var adv: ActionData = _live("Advantage Attack")
	TestFixtures.check(res, "sheet Advantage Attack costs 0 AP and 1 EP and fires on leaving melee range",
		adv != null and adv.ap_cost == 0 and adv.ep_cost == 1 and adv.is_reactive, str(adv))


#One sheet row alone in the beast's set: picked when it is worth something, given no worth or left unpicked otherwise.
static func _row_check(res: Dictionary, m: Monster, state: BattleState, name: String, worth: bool, why: String) -> void:
	var row: ActionData = null
	for a: ActionData in m.action_set.actions:
		if a.action_name == name:
			row = a
	if row == null:
		TestFixtures.check(res, "the sheet holds %s" % name, false, "")
		return
	var v: float = _value(m, row, state)
	var got: String = _pick(m, state)
	if worth and name in PRICED_OUT:
		var gross: float = v + CreatureValue.pool_cost(m, row) / maxi(1, row.base_ap())
		TestFixtures.check(res, "sheet %s scores worth %s" % [name, why], gross > CreatureValue.MIN_VALUE,
			"%s %.2f gross %.2f" % [got, v, gross])
	elif worth:
		var threat: float = PerkValuation.threat_of(state.get_enemies(m)[0], m, state)
		TestFixtures.check(res, "sheet %s is picked %s" % [name, why], v > CreatureValue.MIN_VALUE and got == name,
			"%s %.2f threat %.2f %s" % [got, v, threat, _values(m, state)])
	else:
		TestFixtures.check(res, "sheet %s scores 0 or is not picked %s" % [name, why],
			v <= CreatureValue.MIN_VALUE or got != name, "%s %.2f %s" % [got, v, _values(m, state)])


#The rows each creature gains by name: worth taken when they help, none when they cannot.
static func _live_named_rows(res: Dictionary) -> void:
	var m: Monster = _beast(_live_rows(["Swallow"]), 12)
	var state: BattleState = _scene(m, [NEXT], [], {"size": 3})
	_row_check(res, m, state, "swallow", false, "with no Grappled target")
	StateCascade.apply_state(state.get_enemies(m)[0], ConstStates.GRAPPLED, m, "", "engine:test")
	state.get_enemies(m)[0].stats["size"] = 3
	_row_check(res, m, state, "swallow", true, "on a Grappled small target in reach")
	for curse: String in ["Slowed", "Debilitated", "Charmed", "Madness", "Fatigued", "Vulnerable"]:
		var name: String = "Curse (%s)" % curse
		m = _beast(_live_rows([name]))
		state = _scene(m, [HERE + Vector2i(4, 0)], [], DANGER)
		m.stats["defend_reduction"] = 0.0
		_row_check(res, m, state, name, true, "on a dangerous fresh target in sight")
		StateCascade.apply_state(state.get_enemies(m)[0], curse, null, "", "engine:test")
		_row_check(res, m, state, name, false, "on a target already %s" % curse)
	m = _beast(_live_rows(["Hide"]))
	state = _scene(m, [HERE + Vector2i(4, 0)], [], DANGER)
	m.stats["defend_reduction"] = 0.0
	_row_check(res, m, state, "Hide", true, "while a dangerous foe sees it")
	StateCascade.apply_state(m, ConstStates.HIDDEN, null, "", "engine:test")
	_row_check(res, m, state, "Hide", false, "while already Hidden")
	m = _beast(_live_rows(["Entangle"]))
	state = _scene(m, [HERE + Vector2i(4, 0)], [], DANGER_SLOW)
	m.stats["defend_reduction"] = 0.0
	_row_check(res, m, state, "Entangle", true, "on a dangerous free target in range")
	StateCascade.apply_state(state.get_enemies(m)[0], ConstStates.HOBBLED, null, "", "engine:test")
	_row_check(res, m, state, "Entangle", false, "on a target already Hobbled")
	m = _beast(_live_rows(["Roar"]))
	state = _scene(m, [NEXT], [], DANGER)
	m.stats["defend_reduction"] = 0.0
	_row_check(res, m, state, "Roar", true, "with a dangerous foe beside it")
	StateCascade.apply_state(state.get_enemies(m)[0], ConstStates.TERRIFIED, null, "", "engine:test")
	_row_check(res, m, state, "Roar", false, "on a foe already Terrified")
	for pair: Array in [["Venom", 1], ["Spit", 8], ["Lash", 2], ["Lash Long", 3], ["Kick", 1]]:
		var name: String = String(pair[0])
		var reach: int = int(pair[1])
		m = _beast(_live_rows([name]), 6)
		state = _scene(m, [HERE + Vector2i(reach, 0)], [], WEAK)
		_row_check(res, m, state, name, true, "on a target %d Paces off" % reach)
		state = _scene(m, [HERE + Vector2i(reach + 1, 0)], [], WEAK)
		_row_check(res, m, state, name, false, "on a target out of its %d Paces" % reach)


#Attack worth over the spread of both rolls: a defence whose mean beats the attack's still leaves worth; a Dying foe dies.
static func _spread_cases(res: Dictionary) -> void:
	var slash: EffectAction = _attack("Slash", 0, SINGLE)
	var m: Monster = _beast([slash])
	var found: bool = false
	for armour: int in range(1, 30):
		var state: BattleState = _scene(m, [NEXT], [], {"defend_reduction": float(armour), "dexterity": 1})
		var t: Battler = state.get_enemies(m)[0]
		var mean_def: float = CheckSystem.expected_successes(t, PerkValuation.defend_check_def(t))
		var mean_att: float = CreatureValue.amount(m, slash, t, state)
		if mean_def < mean_att:
			continue
		found = true
		CreatureValue.clear_cache()
		var through: float = CreatureValue.through(m, slash, t, state)
		TestFixtures.check(res, "an attack whose mean is below the mean defence still scores and is picked",
			through > 0.0 and _value(m, slash, state) > CreatureValue.MIN_VALUE and _pick(m, state) == "Slash",
			"att %.2f def %.2f through %.2f %s" % [mean_att, mean_def, through, _values(m, state)])
		break
	TestFixtures.check(res, "a defence beats the mean attack at some armour", found, "")
	var state: BattleState = _scene(m, [NEXT], [], WEAK)
	var dying: Battler = state.get_enemies(m)[0]
	StateCascade.apply_state(dying, ConstStates.DYING, null, "", "engine:test")
	dying.current_hp = 0
	CreatureValue.clear_cache()
	var land: Dictionary = CreatureValue.landing(m, slash, dying, state)
	TestFixtures.check(res, "an attack on a Dying foe is worth its kill and is picked",
		float(land["kill"]) > 0.0 and _value(m, slash, state) > CreatureValue.MIN_VALUE and _pick(m, state) == "Slash",
		"%s %s" % [land, _values(m, state)])
	state = _scene(m, [NEXT], [], {"defend_reduction": 30.0, "dexterity": 1})
	var wall: Battler = state.get_enemies(m)[0]
	wall.current_hp = 1
	var guarded: float = CreatureValue.through(m, slash, wall, state)
	wall.current_ep = 0
	wall.excess_ep = 0
	var bare: float = CreatureValue.through(m, slash, wall, state)
	TestFixtures.check(res, "a foe with no EP for Defend takes the whole hit",
		bare >= CreatureValue.amount(m, slash, wall, state) - 0.001 and bare > guarded, "bare %.2f guarded %.2f" % [bare, guarded])


#Worth over the turns a state holds or a gain repeats: timed inflicts, Rampage beside a sure kill, Hide over every hit.
static func _held_state_cases(res: Dictionary) -> void:
	var held: Array = []
	for name: String in ["Entangle", "Curse (Charmed)"]:
		var row: ActionData = _live(name)
		if row is EffectAction and not (row as EffectAction).inflicts.is_empty():
			held.append("%s %d" % [name, CreatureValue.state_turns((row as EffectAction).inflicts[0])])
	TestFixtures.check(res, "a 1 Minute inflict counts the turns it holds and a 1 Round one counts one",
		held == ["Entangle %d" % CreatureValue.STATE_HORIZON_TURNS, "Curse (Charmed) %d" % CreatureValue.STATE_HORIZON_TURNS]
		and CreatureValue.state_turns({"duration": "1 Round"}) == 1, str(held))
	var rampage: EffectAction = _with_inflict(_attack("Rampage", 0, "self", "", 1), "inflict:Rampaging")
	var m: Monster = _beast([_attack("Slash", 3, SINGLE, "dmg:6:Strike"), rampage])
	var state: BattleState = _scene(m, [NEXT, HERE + Vector2i(0, 1)], [], WEAK)
	state.get_enemies(m)[0].current_hp = 1
	m.current_hp = maxi(1, int(m.stats.get("maximum_hit_points", 2)) / 2)
	CreatureValue.clear_cache()
	TestFixtures.check(res, "Rampage gains on the foe a hit does not kill beside one it surely kills",
		CreatureValue.hit_gain(m, state) > 0.0 and _value(m, rampage, state) > CreatureValue.MIN_VALUE, _values(m, state))
	m = _beast(_live_rows(["Hide"]))
	state = _scene(m, [HERE + Vector2i(4, 0)], [], DANGER)
	var foe: Battler = state.get_enemies(m)[0]
	foe.stats["action_points"] = 2 * maxi(1, state.get_cost(foe, "Attack", AutoBattle.ATTACK_BASE_AP))
	var hits: int = maxi(1, foe.max_ap() / maxi(1, state.get_cost(foe, "Attack", AutoBattle.ATTACK_BASE_AP)))
	var one: float = PerkValuation.threat_of(foe, m, state) * CreatureValue.HIDE_SHARE
	TestFixtures.check(res, "Hide counts every hit a seeing foe makes in a turn",
		hits > 1 and absf(CreatureValue.hide_value(m, state) - one * hits) < 0.001, "hits %d one %.2f hide %.2f" % [hits, one,
		CreatureValue.hide_value(m, state)])


#A lone row that adds nothing is skipped: Hide while Hidden, an empty cloud, darkness inside darkness, a held state.
static func _wasted_cases(res: Dictionary) -> void:
	var m: Monster = _beast(_live_rows(["Hide"]))
	var state: BattleState = _scene(m, [HERE + Vector2i(4, 0)], [], DANGER)
	var hide: ActionData = m.action_set.actions[0]
	var before: bool = CreatureValue.wasted(m, hide, {"state": state})
	StateCascade.apply_state(m, ConstStates.HIDDEN, null, "", "engine:test")
	TestFixtures.check(res, "Hide is skipped while Hidden and kept otherwise",
		not before and CreatureValue.wasted(m, hide, {"state": state}), "before %s" % before)
	var cloud: EffectAction = _cloud_row("Noxious Cloud", NOXIOUS_CELL)
	m = _beast([cloud])
	state = _scene(m, [NEXT])
	var near: bool = CreatureValue.wasted(m, cloud, {"state": state})
	state = _scene(m, [HERE + Vector2i(8, 0)])
	TestFixtures.check(res, "Noxious Cloud is skipped with no enemy inside and kept with one",
		not near and CreatureValue.wasted(m, cloud, {"state": state}), "near %s" % near)
	var dark: EffectAction = _cloud_row("Dark Cloud", DARK_CELL)
	m = _beast([dark])
	state = _scene(m, [HERE + Vector2i(8, 0)])
	var outside: bool = CreatureValue.wasted(m, dark, {"state": state})
	var lines: Array[String] = []
	BattleZones.spawn(state, m, BattleZones.active_token(m, dark.zones), "Dark Cloud", lines)
	TestFixtures.check(res, "Dark Cloud is skipped inside darkness and kept outside it",
		not outside and CreatureValue.wasted(m, dark, {"state": state}), "outside %s" % outside)
	var snare: EffectAction = _with_inflict(_attack("Snare", 0, SINGLE, "", 1), "inflict:Terrified")
	m = _beast([snare])
	state = _scene(m, [NEXT])
	var t: Battler = state.get_enemies(m)[0]
	var fresh: bool = CreatureValue.wasted(m, snare, {"state": state})
	StateCascade.apply_state(t, ConstStates.TERRIFIED, null, "", "engine:test")
	var other: bool = CreatureValue.wasted(m, snare, {"state": state})
	StateCascade.remove_state(t, ConstStates.TERRIFIED)
	StateCascade.apply_state(t, ConstStates.TERRIFIED, m, "", "engine:test")
	TestFixtures.check(res, "a status row is skipped when the target holds the state from any source",
		not fresh and other and CreatureValue.wasted(m, snare, {"state": state}), "fresh %s other %s" % [fresh, other])
	var hobble: EffectAction = _with_inflict(_attack("Entangle", 0, THROW, "", 1), "inflict:Hobbled")
	m = _beast([hobble])
	state = _scene(m, [HERE + Vector2i(4, 0)])
	t = state.get_enemies(m)[0]
	var free: bool = CreatureValue.wasted(m, hobble, {"state": state})
	StateCascade.apply_state(t, ConstStates.HOBBLED, m, "", "engine:test")
	var held: bool = CreatureValue.wasted(m, hobble, {"state": state})
	var tire: EffectAction = _with_inflict(_attack("Exhaust", 0, THROW, "", 1), "inflict:Fatigued")
	m = _beast([tire])
	state = _scene(m, [HERE + Vector2i(4, 0)])
	StateCascade.apply_state(state.get_enemies(m)[0], ConstStates.FATIGUED, m, "", "engine:test")
	var stacks: bool = CreatureValue.wasted(m, tire, {"state": state})
	TestFixtures.check(res, "a row inflicting a held state with no source kept is skipped; a stacking state is not",
		not free and held and not stacks, "free %s held %s stacks %s" % [free, held, stacks])


#A row inflicting only Shocked is kept while it can take hold; a Shocked or known immune target makes it worth nothing.
static func _shock_row_cases(res: Dictionary) -> void:
	var jolt: EffectAction = _with_inflict(_attack("Jolt", 0, SINGLE, "", 1), "inflict:Shocked")
	var m: Monster = _beast([jolt])
	var state: BattleState = _scene(m, [NEXT])
	var t: Battler = state.get_enemies(m)[0]
	var open: bool = CreatureValue.wasted(m, jolt, {"state": state})
	var open_value: float = CreatureValue._inflict_value(m, jolt, t, state)
	TestFixtures.check(res, "a row inflicting only Shocked is kept against a target that can be Shocked",
		not open and open_value > 0.0, "wasted %s value %.2f" % [open, open_value])
	t.passive_effects.append("immune:shocked")
	var unknown: bool = CreatureValue.wasted(m, jolt, {"state": state})
	state.learn_state_immunity(m, t, ConstStates.SHOCKED)
	var known: bool = CreatureValue.wasted(m, jolt, {"state": state})
	var known_value: float = CreatureValue._inflict_value(m, jolt, t, state)
	TestFixtures.check(res, "a row inflicting only Shocked is still tried against an immunity the creature does not know",
		not unknown, "wasted %s" % unknown)
	TestFixtures.check(res, "a row inflicting only Shocked is skipped and worth nothing against a known immune target",
		known and is_zero_approx(known_value), "wasted %s value %.2f" % [known, known_value])
	m = _beast([jolt])
	state = _scene(m, [NEXT])
	t = state.get_enemies(m)[0]
	StateCascade.apply_state(t, ConstStates.SHOCKED, m, "", "engine:test")
	var held_value: float = CreatureValue._inflict_value(m, jolt, t, state)
	TestFixtures.check(res, "a row inflicting only Shocked is skipped and worth nothing against a Shocked target",
		CreatureValue.wasted(m, jolt, {"state": state}) and is_zero_approx(held_value), "value %.2f" % held_value)


#A flier with a dive row takes off to height 1 on its first turn; one without stays on the ground.
static func _take_off_cases(res: Dictionary) -> void:
	var dive: EffectAction = _attack("Dive Bomb", 0, DIVE_BOMB, "dmg:2:Strike", 1)
	dive.dive = true
	var m: Monster = _beast([dive])
	m.stats["fly"] = 4
	var state: BattleState = _scene(m, [HERE + Vector2i(4, 0)])
	DiveLanding.take_off(m, state)
	var up: int = state.get_height(m)
	state.set_height(m, 0)
	DiveLanding.take_off(m, state)
	TestFixtures.check(res, "a flier with a dive row starts airborne and does not take off again after landing",
		up == 1 and state.get_height(m) == 0, "up %d now %d" % [up, state.get_height(m)])
	var walker: Monster = _beast([dive])
	state = _scene(walker, [HERE + Vector2i(4, 0)])
	DiveLanding.take_off(walker, state)
	var bat: Monster = _beast([_attack("Bite", 0, SINGLE)])
	bat.stats["fly"] = 4
	var state2: BattleState = _scene(bat, [HERE + Vector2i(4, 0)])
	DiveLanding.take_off(bat, state2)
	TestFixtures.check(res, "a walker or a flier with no dive row stays on the ground",
		state.get_height(walker) == 0 and state2.get_height(bat) == 0, "")


#A roll with no success misses: the spread holds no miss entry and the value is not scaled by hit chance again.
static func _miss_cases(res: Dictionary) -> void:
	var slash: EffectAction = _attack("Slash", 0, SINGLE)
	var m: Monster = TestFixtures.monster("Decision Beast", 1)
	_ready_beast(m, [slash], 4)
	for stat: String in ["dexterity", "vigor", "cognition", "wile"]:
		m.stats[stat] = 0
	var state: BattleState = _scene(m, [NEXT], [], WEAK)
	var t: Battler = state.get_enemies(m)[0]
	_sturdy(t)
	CreatureValue.clear_cache()
	var miss: float = float(CheckSystem.success_distribution(m, CreatureValue._check_def(m, t, state))["pmf"][0])
	var total: float = 0.0
	for pair: Array in CreatureValue.spread(m, slash, t, state):
		total += float(pair[1])
	TestFixtures.check(res, "the spread leaves out the miss roll", miss > 0.001 and absf(total - (1.0 - miss)) < 0.001,
		"miss %.3f total %.3f" % [miss, total])
	var land: Dictionary = CreatureValue.landing(m, slash, t, state)
	var want: float = float(land["taken"]) + float(land["kill"]) * PerkValuation.kill_value(t, state)
	CreatureValue.clear_cache()
	var got: float = CreatureValue.member_value(m, slash, t, state, false)
	TestFixtures.check(res, "an attack is worth its landing once, not landing times hit chance", absf(got - want) < 0.001,
		"got %.3f want %.3f" % [got, want])
	state = _scene(m, [NEXT], [], {"defend_reduction": 30.0, "dexterity": 1})
	var wall: Battler = state.get_enemies(m)[0]
	_sturdy(wall)
	wall.current_hp = 1
	wall.current_ep = 0
	wall.excess_ep = 0
	wall.excess_ap = 0
	var bare: float = CreatureValue.through(m, slash, wall, state)
	wall.excess_ap = 5
	var guarded: float = CreatureValue.through(m, slash, wall, state)
	TestFixtures.check(res, "a foe with spare ExAP and no EP still defends", guarded < bare,
		"bare %.2f guarded %.2f" % [bare, guarded])


#A grasp is worth the swallow that follows it when the creature can swallow the target.
static func _follow_up_cases(res: Dictionary) -> void:
	var grasp: EffectAction = _attack("Grasp", 0, SINGLE)
	var m: Monster = _beast([grasp, _row(SwallowSystem.ENGINE_NAME, 1)], SwallowSystem.MIN_SWALLOWER_SIZE)
	var state: BattleState = _scene(m, [NEXT])
	var with_swallow: float = CreatureValue.held_follow_up(m, grasp, state.get_enemies(m)[0], state)
	var small: Monster = _beast([grasp, _row(SwallowSystem.ENGINE_NAME, 1)], 1)
	var state2: BattleState = _scene(small, [NEXT])
	var without: float = CreatureValue.held_follow_up(small, grasp, state2.get_enemies(small)[0], state2)
	TestFixtures.check(res, "a grasp counts the swallow after it only for a creature big enough to swallow",
		with_swallow > 0.0 and without == 0.0, "with %.2f without %.2f" % [with_swallow, without])


#Each hit counts only what the creature's cap on the target lets through, so a big hit ranks by what lands.
static func _pain_cap_cases(res: Dictionary) -> void:
	var maul: EffectAction = _attack("Maul", 0, SINGLE, "dmg:12:Strike")
	var m: Monster = _beast([maul])
	var state: BattleState = _scene(m, [NEXT], [], WEAK)
	m.stats["pain_limit"] = 1
	m.stats["level"] = 4.0
	var t: Battler = state.get_enemies(m)[0]
	_sturdy(t)
	t.current_ep = 0
	t.excess_ep = 0
	CreatureValue.clear_cache()
	var open: float = CreatureValue.through(m, maul, t, state)
	t.stats["pain_limit"] = 2
	CreatureValue.clear_cache()
	var capped: float = CreatureValue.through(m, maul, t, state)
	TestFixtures.check(res, "a level 4 creature hit counts no more than the target's Pain Limit",
		open > 2.0 and capped <= 2.0 + 0.001 and capped > 0.0, "open %.2f capped %.2f" % [open, capped])
	m.stats["pain_limit"] = 40
	CreatureValue.clear_cache()
	var own_limit: float = CreatureValue.through(m, maul, t, state)
	m.stats["level"] = 12.0
	CreatureValue.clear_cache()
	var raised: float = CreatureValue.through(m, maul, t, state)
	TestFixtures.check(res, "a creature's own 40 Pain Limit leaves the cap at the target's 2 until its level raises it",
		own_limit <= 2.0 + 0.001 and raised > own_limit + 0.001 and raised <= 4.0 + 0.001,
		"own limit %.2f raised %.2f" % [own_limit, raised])
	TestFixtures.check(res, "the planner cap matches the cap a creature hit applies",
		CreatureValue.pain_cap(t, m) == float(DefenseSystem.pain_cap(t, m)) and CreatureValue.pain_cap(t, m) == 4.0
		and CreatureValue.pain_cap(t) == 2.0,
		"planner %.1f applied %d" % [CreatureValue.pain_cap(t, m), DefenseSystem.pain_cap(t, m)])


#A lone damaging row against a foe known to be immune to its damage type is scored and dropped, not taken as is.
static func _known_guard_cases(res: Dictionary) -> void:
	var spit: EffectAction = _attack("Fire Spit", 0, THROW, "dmg:4:Fire")
	var m: Monster = _beast([spit])
	var state: BattleState = _scene(m, [HERE + Vector2i(4, 0)], [], WEAK)
	var t: Battler = state.get_enemies(m)[0]
	var ctx: Dictionary = {"state": state, "current_target": t}
	var fresh: Dictionary = ActionDispatcher._creature_pick(m, spit, [spit], ctx)
	t.passive_effects.append("immune:fire")
	CreatureValue.clear_cache()
	var unknown: Dictionary = ActionDispatcher._creature_pick(m, spit, [spit], ctx)
	state.learn_token(m, t, "immune:fire")
	CreatureValue.clear_cache()
	var known: Dictionary = ActionDispatcher._creature_pick(m, spit, [spit], ctx)
	TestFixtures.check(res, "a lone row into a known immunity is dropped and kept before it is learned",
		not fresh.is_empty() and not unknown.is_empty() and known.is_empty(), "fresh %s unknown %s known %s" % [
		not fresh.is_empty(), not unknown.is_empty(), not known.is_empty()])
	t.passive_effects.erase("immune:fire")
	t.passive_effects.append("protected:fire")
	CreatureValue.clear_cache()
	var guarded: float = CreatureValue.through(m, spit, t, state)
	t.passive_effects.erase("protected:fire")
	CreatureValue.clear_cache()
	var bare: float = CreatureValue.through(m, spit, t, state)
	TestFixtures.check(res, "a protected foe is worth what the protection leaves", guarded > 0.0 and guarded < bare,
		"guarded %.2f bare %.2f" % [guarded, bare])


#A damaging row on a foe in reach beats holding even when its pool price exceeds the hit; a cloud with no foe does not.
static func _in_reach_cases(res: Dictionary) -> void:
	var spit: EffectAction = _attack("Acid Spit", 0, THROW, "dmg:1:Acid", 0, 3)
	var m: Monster = _beast([spit])
	var state: BattleState = _scene(m, [HERE + Vector2i(5, 0)], [], ARMOURED)
	CreatureValue.clear_cache()
	var gain: float = CreatureValue.best_target(m, spit, state)["value"]
	TestFixtures.check(res, "a priced damaging row on a foe in reach is picked over holding",
		gain < CreatureValue.pool_cost(m, spit) and _pick(m, state) == "Acid Spit", "gain %.2f %s" % [gain, _values(m, state)])
	var cloud: EffectAction = _cloud_row("Noxious Cloud", NOXIOUS_CELL)
	m = _beast([cloud])
	state = _scene(m, [HERE + Vector2i(8, 0)])
	TestFixtures.check(res, "a cloud with no foe inside still scores 0", _value(m, cloud, state) <= CreatureValue.MIN_VALUE,
		_values(m, state))


#A second Charge with no attack since the first scores 0 and is skipped when it passes alone.
static func _charge_repeat_cases(res: Dictionary) -> void:
	var charge: EffectAction = _attack("Charge", 0, "enemy:1|seen", "dmg:2:Strike", 1)
	charge.charge = true
	var m: Monster = _beast([charge, _attack("Slash", 1, SINGLE, "dmg:2:Slash")])
	m.stats["pace"] = 8.0
	var state: BattleState = _scene(m, [HERE + Vector2i(5, 0)])
	CreatureValue.clear_cache()
	var first: float = float(CreatureValue.charge_value(m, charge, state)["value"])
	var first_wasted: bool = CreatureValue.wasted(m, charge, {"state": state})
	StateCascade.apply_state(m, ConstStates.CHARGING, null, "", "engine:test")
	CreatureValue.clear_cache()
	var again: float = float(CreatureValue.charge_value(m, charge, state)["value"])
	var again_wasted: bool = CreatureValue.wasted(m, charge, {"state": state})
	ChargeMover.clear(m)
	TestFixtures.check(res, "a Charge while Charging scores 0 and is skipped",
		first > CreatureValue.MIN_VALUE and not first_wasted and again == 0.0 and again_wasted,
		"first %.2f %s again %.2f %s" % [first, first_wasted, again, again_wasted])


#A rooted creature stuck beside a foe swings its best creature row at it, not a plain Attack.
static func _rooted_attack_cases(res: Dictionary) -> void:
	var crush: EffectAction = _attack("Crush", 0, SINGLE, "dmg:4:Strike")
	var m: Monster = _beast([crush])
	var state: BattleState = _scene(m, [NEXT], [], WEAK)
	var t: Battler = state.get_enemies(m)[0]
	var foes: Array[Battler] = [t]
	var none: Array[Battler] = []
	var got: Dictionary = ActionDispatcher.choose_from_action_set(m, foes, foes, none, t, state, true)
	TestFixtures.check(res, "a stuck creature beside a foe uses its creature row on it",
		String(got.get("action_name", "")) == "Crush" and got.get("target") == t, str(got))


#A lone row is scored like any other: one worth less than its pool price is passed over, a hurting one is taken.
static func _lone_value_cases(res: Dictionary) -> void:
	var snare: EffectAction = _with_inflict(_attack("Snare", 0, THROW, "", 3), "inflict:Hobbled")
	var m: Monster = _beast([snare])
	var state: BattleState = _scene(m, [HERE + Vector2i(4, 0)], [], WEAK)
	var t: Battler = state.get_enemies(m)[0]
	var worth: float = _value(m, snare, state)
	var priced: Dictionary = ActionDispatcher._creature_pick(m, snare, [snare], {"state": state, "current_target": t})
	var spit: EffectAction = _attack("Frost Spit", 0, THROW, "dmg:2:Strike")
	m = _beast([spit])
	state = _scene(m, [HERE + Vector2i(4, 0)], [], WEAK)
	t = state.get_enemies(m)[0]
	_sturdy(t)
	var open: Dictionary = ActionDispatcher._creature_pick(m, spit, [spit], {"state": state, "current_target": t})
	TestFixtures.check(res, "a lone row worth less than its pool price is not taken and a lone hurting row is",
		worth <= CreatureValue.MIN_VALUE and priced.is_empty() and not open.is_empty() and open.get("target") == t,
		"worth %.2f priced %s open %s" % [worth, str(priced), str(open)])


#Among rows held at the in-reach floor, the row with more raw gain wins over the cheaper one.
static func _floor_tie_cases(res: Dictionary) -> void:
	var spit: EffectAction = _attack("Acid Spit", 0, THROW, "dmg:2:Acid", 0, 6)
	var breath: EffectAction = _attack("Breath Weapon (Elemental)", 1, BREATH, "dmg:2:Fire", 0, 10)
	var m: Monster = _beast([spit, breath])
	var state: BattleState = _scene(m, [NEXT, Vector2i(12, 10), Vector2i(13, 10)])
	m.current_mp = 20
	for t: Battler in state.get_enemies(m):
		_sturdy(t)
	var at_floor: bool = absf(_value(m, spit, state) - CreatureValue.IN_REACH_FLOOR) < 0.001 \
		and absf(_value(m, breath, state) - CreatureValue.IN_REACH_FLOOR) < 0.001
	_pick_check(res, "an area row hitting three beats a cheaper single row when both sit at the floor", m, state,
		breath.action_name if at_floor else "both rows at the floor")


static func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


#A hurt creature retreats to a reachable cell that gains ground, never steps back in the same turn and holds without one.
static func _hurt_retreat_cases(res: Dictionary) -> void:
	var none: Array[Battler] = []
	var m: Monster = _beast([_attack("Bite", 0, SINGLE)])
	var state: BattleState = _scene(m, [Vector2i(16, 10)])
	m.current_hp = 1
	var foes: Array[Battler] = state.get_enemies(m)
	var dec: Dictionary = ActionDispatcher._fallback_spend_ap(m, foes, none, state, false)
	var goal: Vector3i = dec.get("goal_cell", PathTargeter.NO_CELL)
	var foe: Vector2i = state.get_position(foes[0])
	TestFixtures.check(res, "a hurt creature retreats to a reachable cell farther from its foe",
		String(dec.get("action_name", "")) == "Move Far" and goal != PathTargeter.NO_CELL
		and ReachCache.reachable_for(m, state).has(goal) and _chebyshev(Vector2i(goal.x, goal.y), foe) > _chebyshev(HERE, foe),
		str(dec))
	m = _beast([_attack("Bite", 0, SINGLE)])
	state = _scene(m, [Vector2i(16, 10)])
	TestFixtures.place(state, m, Vector2i(23, 10))
	m.current_hp = 1
	foes = state.get_enemies(m)
	dec = ActionDispatcher._fallback_spend_ap(m, foes, none, state, false)
	TestFixtures.check(res, "a hurt creature at the edge with no retreat banks its AP instead of closing in",
		String(dec.get("type", "")) == "none", str(dec))
	m = _beast([_attack("Bite", 0, SINGLE)])
	state = _scene(m, [Vector2i(16, 10)])
	m.current_hp = 1
	foes = state.get_enemies(m)
	var first: Dictionary = ActionDispatcher._fallback_spend_ap(m, foes, none, state, false)
	if String(first.get("type", "")) == "move":
		MovementArms.run_move_arm(m, first, state, 0, AutoBattle.new_turn(m, state))
	var second: Dictionary = ActionDispatcher._fallback_spend_ap(m, foes, none, state, false)
	TestFixtures.check(res, "a retreat is not followed by a step back toward the foe in the same turn",
		String(first.get("action_name", "")) == "Move Far" and String(second.get("action_name", "")) != "Move Close",
		"first %s at %s second %s" % [str(first), str(state.get_position(m)), str(second)])
	var pocket: Dictionary = {Vector3i(5, 5, 0): 2, Vector3i(4, 5, 0): 1}
	var nook: bool = ActionDispatcher._has_way_on(Vector3i(5, 5, 0), pocket)
	pocket[Vector3i(6, 6, 0)] = 3
	TestFixtures.check(res, "a cell entered by its only open side offers no way on; one with a second side does",
		not nook and ActionDispatcher._has_way_on(Vector3i(5, 5, 0), pocket), "nook %s" % nook)
