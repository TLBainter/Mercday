class_name EffectTests

#Effect rows built through the sheet parser and run by EffectExecutor. Run: godot --headless --path . -- --effect-tests

const SET_ID: String = "effecttest"
const REACT_SET: String = "effectreact"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	var sheet: Array[Dictionary] = TsvReader.load_header_rows(ActionSheet.PATH)
	sheet.append_array(_rows())
	var loaded: bool = ActionSheet.load_rows(ActionSheet.COLUMNS, sheet, "effect fixture", false)
	TestFixtures.check(res, "effect rows load clean", loaded, str(ActionSheet.errors()))
	if loaded:
		_case_built(res)
		_case_targets(res)
		_case_area(res)
		_case_damage_terms(res)
		_case_severity(res)
		_case_inflict_plan(res)
		_case_remove(res)
		_case_defence_carry(res)
		_case_facets(res)
		_case_arm(res)
		_case_blank_decide(res)
		_case_lacks_picked(res)
		_case_hover_sphere(res)
		_case_vs(res)
		_case_avoid_halving(res)
		_case_inflict_gates(res)
		_case_self_remove(res)
		_case_weapon_mode(res)
		_case_venom_run(res)
		_case_reaction(res)
		_case_trade_push(res)
		_case_pain_cap(res)
		_case_pain_cap_dot(res)
		_case_pain_cap_trait(res)
		_case_pain_cap_monster(res)
		_case_dart_awareness(res)
	ActionSheet.reset()
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, "EFFECT")


static func _rows() -> Array[Dictionary]:
	return [
		{"Action": "Claw Attack", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1", "Target": "enemy:1|seen|reach:1",
			"Roll": "check:dexterity,vigor:melee_accuracy|defense:defend,dodge", "Damage": "dmg:success+1d6:Lacerate",
			"Decide": "CtxFlag:req:key=valid_targets | ActionRange:req | KillLikelihood:w=0.5", "_row": 2},
		{"Action": "Fireball", "Sets": SET_ID, "Kind": "effect", "Class": "Effect", "Cost": "ap:1|ep:1",
			"Target": "point|seen|range:12|area:sphere:4|allies_hit:yes", "Threshold": "0.6",
			"Roll": "check:cognition:ranged_accuracy|avoid:avoid_aoe|defense:none", "Damage": "dmg:3d6+max(CGN,WIL):Fire",
			"Inflict": "inflict:Burning:resist:dexterity:2:retry:interact:for:3:round:on:hit",
			"Decide": "ActionRange:req | AreaPayoff:req:w=2.0", "_row": 3},
		{"Action": "Venom Bite", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1", "Target": "enemy:1|reach:1",
			"Roll": "check:dexterity:melee_accuracy", "Damage": "dmg:success:Impale",
			"Inflict": "inflict:Poisoned:resist:vigor:2:retry:end_turn:for:1:minute:sev:LVL/10",
			"Decide": "CtxFlag:req:key=valid_targets | ActionRange:req | TargetLacksState:states=Poisoned:w=1.5", "_row": 4},
		{"Action": "Purge Venom", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1", "Target": "ally:1|range:6",
			"Roll": "auto", "Remove": "remove:Poisoned", "_row": 5},
		{"Action": "Spit Venom", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1", "Target": "enemy:1|seen|range:8",
			"Roll": "auto", "Damage": "dmg:1:Impale", "_row": 6},
		{"Action": "Mind Clash", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1", "Target": "enemy:1|range:6",
			"Roll": "vs:cognition:15", "Damage": "dmg:success:Impale", "_row": 7},
		{"Action": "Sting", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1", "Target": "enemy:1|reach:1",
			"Roll": "auto|defense:none", "Damage": "dmg:3d6:Impale",
			"Inflict": "inflict:Burning:for:3:round | inflict:Poisoned:for:1:minute:on:fail", "_row": 8},
		{"Action": "Hex Cloud", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1", "Target": "enemy:1|range:6",
			"Roll": "auto", "Inflict": "inflict:Poisoned:for:1:minute:on:always", "_row": 9},
		{"Action": "Shake Off", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1", "Target": "self", "Roll": "auto",
			"Remove": "remove:Poisoned:on:self", "_row": 10},
		{"Action": "Weapon Strike", "Sets": SET_ID, "Kind": "effect", "Cost": "ap:1:attack",
			"Target": "enemy:1|reach:weapon", "Roll": "weapon", "Damage": "dmg:weapon:weapon", "_row": 11},
		{"Action": "Snap Back", "Sets": REACT_SET, "Kind": "effect", "Target": "enemy:1|reach:1", "Roll": "auto",
			"Damage": "dmg:1:Impale", "React To": "enemy_leaves_melee_range", "_row": 12},
	]


static func _effect(key: String) -> EffectAction:
	return ActionSheet.action(key) as EffectAction


#Hand-statted mercs, so no generated ancestry, size, trait or immunity varies a case between runs.
static func _mercs(count: int) -> Array[MercenaryData]:
	var team: Array[MercenaryData] = []
	for i: int in range(count):
		team.append(TestFixtures.fixed_merc("Merc %d" % i, {}, true))
	return team


#A flat field with the monster at the origin side and the given mercs placed at the cells.
static func _field(monster: Monster, mercs: Array[MercenaryData], cells: Array[Vector2i],
		allies: Array[Monster] = [], ally_cells: Array[Vector2i] = []) -> BattleState:
	var team_b: Array[Monster] = [monster]
	team_b.append_array(allies)
	var state: BattleState = BattleState.create(mercs, team_b, null)
	state.battlefield = TestFixtures.exterior_field()
	TestFixtures.place(state, monster, Vector2i(2, 5))
	for i: int in range(mercs.size()):
		TestFixtures.place(state, mercs[i], cells[i])
	for i: int in range(allies.size()):
		TestFixtures.place(state, allies[i], ally_cells[i])
	return state


static func _case_built(res: Dictionary) -> void:
	var claw: EffectAction = _effect("Claw Attack")
	var fire: EffectAction = _effect("Fireball")
	var purge: EffectAction = _effect("Purge Venom")
	TestFixtures.check(res, "effect rows build effect actions", claw != null and fire != null and purge != null
		and claw.execution_type == "effect" and fire.ep_cost == 1 and fire.ap_cost == 1)
	if claw == null or fire == null or purge == null:
		return
	TestFixtures.check(res, "effect row keeps its cells", claw.target_spec["reach"] == "1" and bool(claw.target_spec["seen"])
		and claw.roll_spec["mode"] == "check" and claw.damage_packets.size() == 1
		and String(claw.damage_packets[0]["type"]) == "Lacerate" and not claw.target_spec.has("errors"))
	var range_facet: ActionRangeFacet = fire.decision.facets[0] as ActionRangeFacet
	var area_facet: AreaPayoffFacet = fire.decision.facets[1] as AreaPayoffFacet
	TestFixtures.check(res, "range and area facets read the Target cell", range_facet != null and area_facet != null
		and range_facet.pick == "point" and range_facet.max_range == 12 and range_facet.seen
		and is_equal_approx(area_facet.diameter, 4.0) and area_facet.max_range == 12 and area_facet.allies_hit
		and is_equal_approx(area_facet.weight, 2.0))
	TestFixtures.check(res, "blank Decide on an ally pick adds only the range facet",
		purge.decision.facets.size() == 1 and purge.decision.facets[0] is ActionRangeFacet
		and purge.decision.facets[0].is_required)
	var wrong: Dictionary = ActionSheet.parse_row({"Action": "Bad", "Kind": "attack", "Class": "Effect"})
	TestFixtures.check(res, "Effect class needs kind effect", (wrong["errors"] as Array).size() == 1, str(wrong["errors"]))
	var set_names: Array[String] = []
	for a: ActionData in ActionSheet.build_set(SET_ID).actions:
		set_names.append(a.action_name)
	TestFixtures.check(res, "effect rows join their set", set_names.size() == _rows().size() - 1, str(set_names))
	var merc_effects: bool = ActionSheet.default_set().actions.any(func(a: ActionData) -> bool: return a is EffectAction)
	TestFixtures.check(res, "default set holds no effect rows", not merc_effects)


static func _case_targets(res: Dictionary) -> void:
	var claw: EffectAction = _effect("Claw Attack")
	var wolf: Monster = TestFixtures.monster("Wolf", 5)
	var mercs: Array[MercenaryData] = _mercs(2)
	var near_cells: Array[Vector2i] = [Vector2i(3, 5), Vector2i(12, 12)]
	var state: BattleState = _field(wolf, mercs, near_cells)
	var ctx: Dictionary = {"state": state}
	var plan: Dictionary = claw.plan(wolf, ctx)
	TestFixtures.check(res, "reach pick takes the adjacent enemy", (plan["hits"] as Array).size() == 1
		and plan["hits"][0] == mercs[0] and plan["targets"][0] == mercs[0], str(plan))
	wolf.current_ap = 4
	TestFixtures.check(res, "effect can execute in reach", claw.can_execute(wolf, ctx))
	TestFixtures.place(state, mercs[0], Vector2i(8, 5))
	TestFixtures.check(res, "effect cannot execute out of reach", not claw.can_execute(wolf, ctx)
		and (claw.plan(wolf, ctx)["hits"] as Array).is_empty())
	TestFixtures.place(state, mercs[0], Vector2i(3, 5))
	wolf.current_ap = 0
	wolf.excess_ap = 0
	TestFixtures.check(res, "effect cannot execute without AP", not claw.can_execute(wolf, ctx))


static func _case_area(res: Dictionary) -> void:
	var fire: EffectAction = _effect("Fireball")
	var mage: Monster = TestFixtures.monster("Mage", 5)
	var pack: Monster = TestFixtures.monster("Packmate", 5)
	var mercs: Array[MercenaryData] = _mercs(3)
	var cells: Array[Vector2i] = [Vector2i(10, 5), Vector2i(11, 5), Vector2i(20, 20)]
	var allies: Array[Monster] = [pack]
	var ally_cells: Array[Vector2i] = [Vector2i(10, 6)]
	var state: BattleState = _field(mage, mercs, cells, allies, ally_cells)
	var plan: Dictionary = TargetSpec.resolve(mage, fire.target_spec, state)
	var hits: Array = plan["hits"]
	TestFixtures.check(res, "sphere takes both close enemies and the caught ally", hits.size() == 3
		and hits.has(mercs[0]) and hits.has(mercs[1]) and hits.has(pack) and not hits.has(mercs[2]), str(hits.size()))
	TestFixtures.check(res, "sphere point is an enemy cell", plan["point"] is Vector3i)
	var floor_z: float = state.battlefield.cell_base_elevation(Vector2i(10, 5), 0) if state.battlefield != null else 0.0
	var center: Vector3 = Vector3(10, 5, floor_z)
	var spec_no_allies: Dictionary = fire.target_spec.duplicate(true)
	spec_no_allies["allies_hit"] = false
	var members: Array[Battler] = TargetSpec.area_members(mage, spec_no_allies, state, center)
	TestFixtures.check(res, "allies_hit no leaves allies out", not members.has(pack) and members.has(mercs[0]))
	TestFixtures.check(res, "area score is enemies less allies",
		TargetSpec.area_score(mage, TargetSpec.area_members(mage, fire.target_spec, state, center), state) == 1)
	TestFixtures.place(state, mercs[0], Vector2i(25, 25))
	TestFixtures.place(state, mercs[1], Vector2i(26, 25))
	TestFixtures.check(res, "no point out of range", (TargetSpec.resolve(mage, fire.target_spec, state)["hits"]
		as Array).is_empty())


static func _terms(expr: String) -> Array:
	return ActionTokens.parse_expr(expr)["terms"]


static func _case_damage_terms(res: Dictionary) -> void:
	var m: Monster = TestFixtures.monster("Caster", 25)
	m.stats["cognition"] = 4
	m.stats["wile"] = 7
	var sure: Dictionary = {"successes": 2, "threshold": 100.0, "weapon": 3}
	var never: Dictionary = {"successes": 2, "threshold": 0.0, "weapon": 3}
	TestFixtures.check(res, "dice count every die at a sure threshold", DamageSpec.evaluate(_terms("3d6"), m, sure) == 3)
	TestFixtures.check(res, "dice count none at a zero threshold", DamageSpec.evaluate(_terms("3d6"), m, never) == 0)
	TestFixtures.check(res, "max of two stats", DamageSpec.evaluate(_terms("max(CGN,WIL)"), m, sure) == 7)
	TestFixtures.check(res, "a stat over a stat is the higher", DamageSpec.evaluate(_terms("CGN/WIL"), m, sure) == 7)
	TestFixtures.check(res, "other divisors round down", DamageSpec.evaluate(_terms("LVL/10"), m, sure) == 2)
	TestFixtures.check(res, "success and weapon terms add", DamageSpec.evaluate(_terms("success+weapon-1"), m, sure) == 4)
	TestFixtures.check(res, "severity floors at 1", DamageSpec.severity(_terms("LVL/100"), m) == 1
		and DamageSpec.severity([], m) == 1 and DamageSpec.severity(_terms("LVL/10"), m) == 2)


static func _case_severity(res: Dictionary) -> void:
	var parts: PackedStringArray = StateEffects.scale_parts(PackedStringArray(["check", "all", "-5"]), 3)
	TestFixtures.check(res, "severity scales a plain number", parts[2] == "-15", str(parts))
	parts = StateEffects.scale_parts(PackedStringArray(["attack", "melee", "flaw", "+1"]), 2)
	TestFixtures.check(res, "severity keeps the plus sign", parts[3] == "+2", str(parts))
	parts = StateEffects.scale_parts(PackedStringArray(["cost", "ap", "x2"]), 3)
	TestFixtures.check(res, "severity leaves unlisted verbs", parts[2] == "x2", str(parts))
	parts = StateEffects.scale_parts(PackedStringArray(["stat", "speed", "=0"]), 3)
	TestFixtures.check(res, "severity leaves set values", parts[2] == "=0", str(parts))
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "severity on a held state", "States.tsv not loaded")
		return
	var m: Monster = TestFixtures.monster("Bearer", 5)
	StateCascade.apply_state(m, ConstStates.POISONED)
	var base: float = float(StateEffects.check_modifier(m, "vigor")["threshold"])
	StateInfliction.set_severity(m, ConstStates.POISONED, 2)
	var raised: float = float(StateEffects.check_modifier(m, "vigor")["threshold"])
	TestFixtures.check(res, "a severity 2 state doubles its check modifier", is_equal_approx(raised, base * 2.0)
		and base < 0.0, "%s vs %s" % [base, raised])
	StateCascade.remove_state(m, ConstStates.POISONED)
	TestFixtures.check(res, "removing the state clears its severity", not m.state_severity.has(ConstStates.POISONED))
	var applied: bool = false
	var held_sev: int = 0
	var state: BattleState = _field(TestFixtures.monster("Snake", 5), _mercs(1), [Vector2i(3, 5)])
	for i: int in range(6):
		var target: Monster = TestFixtures.monster("Target %d" % i, 5)
		StateInfliction.inflict(target, ConstStates.POISONED, "Resist:Vigor:40", "1 Minute", "", null, state, 0,
			[] as Array[String], 2)
		if ConstStates.has_state(target, ConstStates.POISONED):
			applied = true
			held_sev = int(target.state_severity.get(ConstStates.POISONED, 0))
			break
	TestFixtures.check(res, "a failed resist stores the severity", applied and held_sev == 2, "sev=%d" % held_sev)


static func _case_inflict_plan(res: Dictionary) -> void:
	var venom: EffectAction = _effect("Venom Bite")
	var fire: EffectAction = _effect("Fireball")
	var plan: Dictionary = EffectExecutor.inflict_plan(venom.inflicts[0], 3)
	TestFixtures.check(res, "inflict resist text", plan["resist"] == "Resist:vigor:2" and plan["duration"] == "1 Minute",
		str(plan))
	TestFixtures.check(res, "end turn retry rolls the raised trial", plan["remove"] == "Resist:vigor:4:end_turn", str(plan))
	plan = EffectExecutor.inflict_plan(fire.inflicts[0], 1)
	TestFixtures.check(res, "interact retry", plan["remove"] == "Resist:dexterity:2:interact"
		and plan["duration"] == "3 Round", str(plan))
	var spec: Dictionary = (ActionTokens.parse_inflict("inflict:Burning:resist:dexterity:2:retry:none")["inflicts"]
		as Array)[0]
	TestFixtures.check(res, "retry none leaves no re-attempt", EffectExecutor.inflict_plan(spec, 1)["remove"] == "")
	spec = (ActionTokens.parse_inflict("inflict:Poisoned:resist:vigor:2:retry:end_turn:retry_check:vigor:1:sev:3")
		["inflicts"] as Array)[0]
	TestFixtures.check(res, "retry_check keeps its own trial",
		EffectExecutor.inflict_plan(spec, 3)["remove"] == "Resist:vigor:1:end_turn")
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "default inflict plan", "States.tsv not loaded")
		return
	spec = (ActionTokens.parse_inflict("inflict:Poisoned:default")["inflicts"] as Array)[0]
	var d: Dictionary = ConstStates.inflict_default(ConstStates.POISONED)
	plan = EffectExecutor.inflict_plan(spec, 1)
	TestFixtures.check(res, "default fills from the state row", plan["resist"] == String(d["inflict"])
		and plan["duration"] == String(d["duration"]) and plan["remove"] == String(d["remove"]), str(plan))
	var base: Dictionary = StateInfliction.parse_resist(String(d["remove"]))
	var raised: Dictionary = StateInfliction.parse_resist(String(EffectExecutor.inflict_plan(spec, 3)["remove"]))
	TestFixtures.check(res, "default re-attempt rolls the trial raised by severity", not base.is_empty()
		and not raised.is_empty() and int(raised["trial"]) == int(base["trial"]) + 2 and raised["stat"] == base["stat"]
		and raised["attempt"] == base["attempt"], "%s -> %s" % [str(base), str(raised)])


static func _case_remove(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "effect removes", "States.tsv not loaded")
		return
	var purge: EffectAction = _effect("Purge Venom")
	var healer: Monster = TestFixtures.monster("Healer", 5)
	var sick: Monster = TestFixtures.monster("Sick", 5)
	var allies: Array[Monster] = [sick]
	var ally_cells: Array[Vector2i] = [Vector2i(4, 5)]
	var state: BattleState = _field(healer, _mercs(1), [Vector2i(20, 20)], allies, ally_cells)
	StateCascade.apply_state(sick, ConstStates.POISONED)
	healer.current_ap = 4
	var ctx: Dictionary = {"state": state}
	var decision: Dictionary = purge.to_decision_dict(healer, ctx)
	var turn: Dictionary = {"stop": false, "weapon_action_taken": false}
	EffectExecutor.run(healer, decision, state, 0, turn)
	TestFixtures.check(res, "remove row ends the state on the ally", not ConstStates.has_state(sick, ConstStates.POISONED)
		and healer.current_ap == 3, "ap=%d" % healer.current_ap)
	StateCascade.apply_state(sick, ConstStates.POISONED)
	EffectExecutor.remove_state(healer, sick, {"state": ConstStates.POISONED, "on": "target",
		"check": {"stat": "vigor", "n": 0}}, state)
	TestFixtures.check(res, "a checked remove passes a zero trial", not ConstStates.has_state(sick, ConstStates.POISONED))
	var failed: Array[String] = []
	var kept: bool = false
	for i: int in range(6):
		StateCascade.apply_state(sick, ConstStates.POISONED)
		failed = EffectExecutor.remove_state(healer, sick, {"state": ConstStates.POISONED, "on": "target",
			"check": {"stat": "vigor", "n": 99}}, state)
		if TestFixtures.has_line(failed, "fails to end"):
			kept = ConstStates.has_state(sick, ConstStates.POISONED)
			break
	TestFixtures.check(res, "a checked remove the actor fails leaves the state", kept, str(failed))


static func _case_defence_carry(res: Dictionary) -> void:
	var m: Monster = TestFixtures.monster("Target", 5)
	m.current_ep = 10
	var ep_before: int = m.current_ep
	var open: Dictionary = {"allowed": []}
	var out: Dictionary = DefenseSystem.resolve(m, 6, "Lacerate", 0, false, false, false, 0, open)
	TestFixtures.check(res, "defense none takes the full hit with no EP", int(out["final_damage"]) == 6
		and m.current_ep == ep_before and int(open["left"]) == 0, str(out["final_damage"]))
	var carry: Dictionary = {"left": 3, "source": "dodge"}
	out = DefenseSystem.resolve(m, 5, "Lacerate", 0, false, false, false, 0, carry)
	TestFixtures.check(res, "a later packet spends the reduction left", int(out["final_damage"]) == 2
		and int(carry["left"]) == 0 and m.current_ep == ep_before, str(out["final_damage"]))
	carry = {"left": 4, "source": "defend"}
	out = DefenseSystem.resolve(m, 1, "Lacerate", 0, false, false, false, 0, carry)
	TestFixtures.check(res, "an unspent reduction carries on", int(out["final_damage"]) == 0 and int(carry["left"]) == 3)


static func _case_facets(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "effect facets", "States.tsv not loaded")
		return
	var venom: EffectAction = _effect("Venom Bite")
	var snake: Monster = TestFixtures.monster("Snake", 5)
	var mercs: Array[MercenaryData] = _mercs(1)
	var state: BattleState = _field(snake, mercs, [Vector2i(3, 5)])
	var valid: Array = [mercs[0]]
	var ctx: Dictionary = {"state": state, "valid_targets": valid, "current_target": mercs[0]}
	var lacks: TargetLacksStateFacet = venom.decision.facets[2] as TargetLacksStateFacet
	var in_range: ActionRangeFacet = venom.decision.facets[1] as ActionRangeFacet
	TestFixtures.check(res, "target lacks state scores 1 on a clean target", lacks != null
		and is_equal_approx(lacks.evaluate(snake, ctx), 1.0))
	StateCascade.apply_state(mercs[0], ConstStates.POISONED)
	TestFixtures.check(res, "target lacks state scores 0 once poisoned", lacks != null
		and is_equal_approx(lacks.evaluate(snake, ctx), 0.0))
	TestFixtures.check(res, "action range scores the adjacent enemy", in_range != null and in_range.max_range == -1
		and in_range.reach == "1" and is_equal_approx(in_range.evaluate(snake, ctx), 1.0))
	TestFixtures.place(state, mercs[0], Vector2i(9, 5))
	TestFixtures.check(res, "action range scores 0 out of reach", in_range != null
		and is_equal_approx(in_range.evaluate(snake, ctx), 0.0))
	var payoff := AreaPayoffFacet.new()
	payoff.diameter = 4.0
	payoff.max_range = 12
	TestFixtures.check(res, "area payoff scores the lone enemy", is_equal_approx(payoff.evaluate(snake, ctx), 1.0))


static func _case_arm(res: Dictionary) -> void:
	var claw: EffectAction = _effect("Claw Attack")
	var fire: EffectAction = _effect("Fireball")
	var wolf: Monster = TestFixtures.monster("Wolf", 5)
	var mercs: Array[MercenaryData] = _mercs(2)
	var state: BattleState = _field(wolf, mercs, [Vector2i(3, 5), Vector2i(4, 5)])
	wolf.current_ap = 4
	var ctx: Dictionary = {"state": state}
	var decision: Dictionary = claw.to_decision_dict(wolf, ctx)
	var turn: Dictionary = {"stop": false, "weapon_action_taken": false}
	var lines: Array[String] = []
	var ran: bool = AutoBattle._run_slot(wolf, decision, state, 0, turn, lines)
	TestFixtures.check(res, "the effect arm runs the row", ran and decision["type"] == "effect"
		and wolf.current_ap == 3 and TestFixtures.has_line(lines, "uses Claw Attack"), str(lines))
	var mage: Monster = TestFixtures.monster("Mage", 5)
	var far: Array[MercenaryData] = _mercs(2)
	var cast_state: BattleState = _field(mage, far, [Vector2i(9, 5), Vector2i(10, 5)])
	mage.current_ap = 4
	mage.current_ep = 6
	var hp_before: int = far[0].current_hp + far[0].excess_hp + far[1].current_hp + far[1].excess_hp
	var hurt: bool = false
	var ep_paid: bool = false
	for i: int in range(8):
		var cast: Dictionary = fire.to_decision_dict(mage, {"state": cast_state})
		if (cast["hits"] as Array).is_empty():
			break
		var ep_before: int = mage.current_ep + mage.excess_ep
		mage.current_ap = 4
		EffectExecutor.run(mage, cast, cast_state, 0, {"stop": false, "weapon_action_taken": false})
		ep_paid = ep_paid or mage.current_ep + mage.excess_ep < ep_before
		mage.current_ep = 6
		hurt = far[0].current_hp + far[0].excess_hp + far[1].current_hp + far[1].excess_hp < hp_before
		if hurt:
			break
	TestFixtures.check(res, "the area row pays EP and hurts the enemies inside", hurt and ep_paid)
	var empty: Dictionary = {"type": "effect", "effect": claw, "hits": []}
	var stop_turn: Dictionary = {"stop": false, "weapon_action_taken": false}
	EffectExecutor.run(wolf, empty, state, 0, stop_turn)
	TestFixtures.check(res, "a decision with nothing left to hit ends the turn", bool(stop_turn["stop"]))


static func _case_blank_decide(res: Dictionary) -> void:
	var spit: EffectAction = _effect("Spit Venom")
	var cobra: Monster = TestFixtures.monster("Cobra", 5)
	cobra.equipped_weapon = null
	var mercs: Array[MercenaryData] = _mercs(1)
	var state: BattleState = _field(cobra, mercs, [Vector2i(7, 5)])
	cobra.current_ap = 4
	var ctx: Dictionary = {"state": state, "valid_targets": [], "current_target": null}
	TestFixtures.check(res, "blank Decide on an enemy pick holds only the range facet", spit.decision.facets.size() == 1
		and spit.decision.facets[0] is ActionRangeFacet)
	TestFixtures.check(res, "a ranged row fires with no weapon target", spit.can_execute(cobra, ctx)
		and spit.decision.passes(cobra, ctx))


static func _case_lacks_picked(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "target lacks state on the picked creature", "States.tsv not loaded")
		return
	var venom: EffectAction = _effect("Venom Bite")
	var snake: Monster = TestFixtures.monster("Snake", 5)
	var mercs: Array[MercenaryData] = _mercs(2)
	var state: BattleState = _field(snake, mercs, [Vector2i(3, 5), Vector2i(4, 5)])
	StateCascade.apply_state(mercs[0], ConstStates.POISONED)
	var ctx: Dictionary = {"state": state, "valid_targets": [mercs[1], mercs[0]], "current_target": null}
	var lacks: TargetLacksStateFacet = venom.decision.facets[2] as TargetLacksStateFacet
	TestFixtures.check(res, "target lacks state judges the creature the row would bite", lacks != null
		and is_equal_approx(lacks.evaluate(snake, ctx), 0.0))


static func _case_hover_sphere(res: Dictionary) -> void:
	var fire: EffectAction = _effect("Fireball")
	var mage: Monster = TestFixtures.monster("Mage", 5)
	var mercs: Array[MercenaryData] = _mercs(1)
	var state: BattleState = _field(mage, mercs, [Vector2i(9, 5)])
	state.heights[mercs[0]] = 3
	var best: Dictionary = TargetSpec.best_point(mage, fire.target_spec, state)
	TestFixtures.check(res, "a sphere aimed at a raised enemy holds it", not best.is_empty()
		and (best.get("members", []) as Array).has(mercs[0]), str(best.keys()))


static func _case_vs(res: Dictionary) -> void:
	var clash: EffectAction = _effect("Mind Clash")
	var seer: Monster = TestFixtures.monster("Seer", 5)
	var mercs: Array[MercenaryData] = _mercs(1)
	var state: BattleState = _field(seer, mercs, [Vector2i(5, 5)])
	var shared: Dictionary = EffectExecutor.roll(seer, clash, null, state, 0, {})
	var own: int = int(shared["successes"])
	var against: Dictionary = shared.duplicate()
	EffectExecutor._hit_against(seer, clash, mercs[0], against)
	TestFixtures.check(res, "a vs row nets the target's successes on a copy", int(against["successes"]) <= own
		and int(shared["successes"]) == own, "%d of %d" % [int(against["successes"]), own])
	var self_copy: Dictionary = shared.duplicate()
	var self_hit: bool = EffectExecutor._hit_against(seer, clash, seer, self_copy)
	TestFixtures.check(res, "the caster reads its own roll", int(self_copy["successes"]) == own
		and self_hit == bool(shared["hit"]))


static func _case_avoid_halving(res: Dictionary) -> void:
	var fire: EffectAction = _effect("Fireball")
	var mage: Monster = TestFixtures.monster("Mage", 5)
	var mercs: Array[MercenaryData] = _mercs(1)
	var state: BattleState = _field(mage, mercs, [Vector2i(9, 5)])
	mercs[0].stats["avoid_aoe"] = 100
	var sure: Dictionary = {"successes": 2, "threshold": 100.0, "weapon": 0, "weapon_type": "Strike"}
	var lines: Array[String] = EffectExecutor.apply_damage(mage, fire, mercs[0], sure, true, state)
	TestFixtures.check(res, "an area target that makes its avoid roll takes half", TestFixtures.has_line(lines,
		"avoids part of the blast"), str(lines))
	lines = EffectExecutor.apply_damage(mage, fire, mercs[0], sure, false, state)
	TestFixtures.check(res, "a picked target never rolls avoid", not TestFixtures.has_line(lines,
		"avoids part of the blast"), str(lines))


static func _case_inflict_gates(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "inflict gates", "States.tsv not loaded")
		return
	var sting: EffectAction = _effect("Sting")
	var hex: EffectAction = _effect("Hex Cloud")
	var mercs: Array[MercenaryData] = _mercs(1)
	var wasp: Monster = TestFixtures.monster("Wasp", 5)
	var moth: Monster = TestFixtures.monster("Moth", 5)
	var gnat: Monster = TestFixtures.monster("Gnat", 5)
	var golem: Monster = TestFixtures.monster("Golem", 5)
	var allies: Array[Monster] = [moth, gnat, golem]
	var ally_cells: Array[Vector2i] = [Vector2i(3, 6), Vector2i(3, 7), Vector2i(3, 8)]
	var state: BattleState = _field(wasp, mercs, [Vector2i(3, 5)], allies, ally_cells)
	var blank: Dictionary = {"successes": 1, "threshold": 0.0, "weapon": 0, "weapon_type": "Strike"}
	EffectExecutor.apply_to(wasp, sting, moth, blank, true, false, state)
	TestFixtures.check(res, "an on hit inflict needs the packets to wound", not ConstStates.has_state(moth,
		ConstStates.BURNING))
	var sure: Dictionary = {"successes": 1, "threshold": 100.0, "weapon": 0, "weapon_type": "Strike"}
	var before: int = moth.current_hp + moth.excess_hp
	var lines: Array[String] = EffectExecutor.apply_to(wasp, sting, moth, sure, true, false, state)
	TestFixtures.check(res, "a wounding hit lands a state with no resist", moth.current_hp + moth.excess_hp < before
		and ConstStates.has_state(moth, ConstStates.BURNING) and not ConstStates.has_state(moth, ConstStates.POISONED)
		and TestFixtures.has_line(lines, "is Burning"), str(lines))
	EffectExecutor.apply_to(wasp, sting, gnat, sure, false, false, state)
	TestFixtures.check(res, "an on fail inflict lands on a miss", ConstStates.has_state(gnat, ConstStates.POISONED)
		and not ConstStates.has_state(gnat, ConstStates.BURNING))
	StateCascade.remove_state(gnat, ConstStates.POISONED)
	EffectExecutor.apply_to(wasp, hex, gnat, sure, false, false, state)
	TestFixtures.check(res, "an on always inflict lands on a miss", ConstStates.has_state(gnat, ConstStates.POISONED))
	var token: String = "immune:" + StateTokens.normalize_token(ConstStates.BURNING)
	golem.passive_effects.append(token)
	lines = EffectExecutor.land(mercs[0], golem, ConstStates.BURNING, {"duration": "3 Round", "remove": ""},
		[] as Array[String], 1, state)
	TestFixtures.check(res, "a no resist inflict stops at an immunity the actor then knows", not ConstStates.has_state(
		golem, ConstStates.BURNING) and TestFixtures.has_line(lines, "is immune to")
		and (mercs[0].known_immunities.get(golem, []) as Array).has(token), str(lines))


static func _case_self_remove(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "remove on self", "States.tsv not loaded")
		return
	var shake: EffectAction = _effect("Shake Off")
	var toad: Monster = TestFixtures.monster("Toad", 5)
	var state: BattleState = _field(toad, _mercs(1), [Vector2i(20, 20)])
	StateCascade.apply_state(toad, ConstStates.POISONED)
	toad.current_ap = 4
	var decision: Dictionary = shake.to_decision_dict(toad, {"state": state})
	var turn: Dictionary = {"stop": false, "weapon_action_taken": false}
	EffectExecutor.run(toad, decision, state, 0, turn)
	TestFixtures.check(res, "a remove on self ends the actor's state", not ConstStates.has_state(toad,
		ConstStates.POISONED) and not bool(turn.get("attacked", false)))


static func _case_weapon_mode(res: Dictionary) -> void:
	var strike: EffectAction = _effect("Weapon Strike")
	var mercs: Array[MercenaryData] = _mercs(1)
	var boar: Monster = TestFixtures.monster("Boar", 5)
	var state: BattleState = _field(boar, mercs, [Vector2i(3, 5)])
	var turn: Dictionary = {"stop": false, "weapon_action_taken": false}
	var r: Dictionary = EffectExecutor.roll(mercs[0], strike, boar, state, 0, turn)
	TestFixtures.check(res, "a weapon row takes the weapon action", bool(turn["weapon_action_taken"])
		and r.has("weapon_type"), str(r))
	TestFixtures.check(res, "an attack based row costs the attack base",
		strike.ap_now(mercs[0], state) == state.get_cost(mercs[0], strike.action_name, AutoBattle.ATTACK_BASE_AP))


static func _case_venom_run(res: Dictionary) -> void:
	var venom: EffectAction = _effect("Venom Bite")
	var snake: Monster = TestFixtures.monster("Snake", 5)
	var mercs: Array[MercenaryData] = _mercs(1)
	var state: BattleState = _field(snake, mercs, [Vector2i(3, 5)])
	snake.current_ap = 4
	state.effect_attacked = false
	var decision: Dictionary = venom.to_decision_dict(snake, {"state": state})
	var turn: Dictionary = {"stop": false, "weapon_action_taken": false}
	var lines: Array[String] = EffectExecutor.run(snake, decision, state, 0, turn)
	TestFixtures.check(res, "an effect row on an enemy counts as an attack", TestFixtures.has_line(lines,
		"uses Venom Bite") and snake.current_ap == 3 and bool(turn.get("attacked", false)) and state.effect_attacked,
		str(lines))


static func _case_reaction(res: Dictionary) -> void:
	var react_set: MercActionSet = ActionSheet.build_set(REACT_SET)
	var snap: EffectAction = null
	if react_set != null and not react_set.actions.is_empty():
		snap = react_set.actions[0] as EffectAction
	TestFixtures.check(res, "a React To effect row is reactive", snap != null and snap.is_reactive
		and snap.trigger == "enemy_leaves_melee_range")
	if snap == null:
		return
	var croc: Monster = TestFixtures.monster("Croc", 5)
	var mercs: Array[MercenaryData] = _mercs(1)
	var state: BattleState = _field(croc, mercs, [Vector2i(3, 5)])
	croc.action_set = react_set
	croc.current_ap = 0
	croc.excess_ap = 0
	var lines: Array[String] = MovementExecutor.advantage_attacks(mercs[0], state, Vector2i(3, 5), Vector2i(5, 5), 0)
	TestFixtures.check(res, "a reactive effect row runs with no AP", TestFixtures.has_line(lines, "uses Snap Back"),
		str(lines))
	TestFixtures.place(state, mercs[0], Vector2i(9, 5))
	TestFixtures.check(res, "a reaction needs the mover in its reach",
		EffectExecutor.react(croc, snap, mercs[0], state, 0).is_empty())


#A trade push moves the target by the Size difference only when the user holds back on a hit of amount 2 or more.
static func _case_trade_push(res: Dictionary) -> void:
	var row := EffectAction.new()
	row.action_name = "Shoulder"
	row.roll_spec = {"mode": "natural", "kind": "melee"}
	row.damage_packets = ActionTokens.parse_damage("dmg:4:Strike")["packets"]
	row.pushes = ActionTokens.parse_inflict("push:size_diff:on:trade")["pushes"]
	TestFixtures.check(res, "a push on trade marks the row as a trade row", EffectExecutor.has_trade(row))
	for amount: int in [1, 3]:
		var brute: Monster = TestFixtures.monster("Brute", 5)
		brute.stats["size"] = 4
		var mercs: Array[MercenaryData] = _mercs(1)
		mercs[0].stats["size"] = 1
		var state: BattleState = _field(brute, mercs, [Vector2i(3, 5)])
		var before: int = mercs[0].current_hp + mercs[0].excess_hp
		CheckSystem.forced_rolls.clear()
		TestFixtures.force_rolls(100, 200)
		EffectExecutor.apply_to(brute, row, mercs[0], {"successes": amount, "weapon": 0}, true, false, state)
		CheckSystem.forced_rolls.clear()
		var at: Vector2i = state.get_position(mercs[0])
		if amount < 2:
			TestFixtures.check(res, "a hit below amount 2 pushes nothing", at == Vector2i(3, 5), str(at))
		else:
			TestFixtures.check(res, "a traded hit pushes the target the Size difference away", at == Vector2i(6, 5), str(at))
		TestFixtures.check(res, "the hit still deals damage at amount %d" % amount,
			mercs[0].current_hp + mercs[0].excess_hp < before, "hp=%d before=%d" % [mercs[0].current_hp, before])


#A hit takes at most the target's Pain Limit; the pain checks still count from the full damage.
static func _case_pain_cap(res: Dictionary) -> void:
	var hitter: MercenaryData = TestFixtures.sheet_merc("Hitter")
	var target: MercenaryData = TestFixtures.sheet_merc("Pained")
	var state: BattleState = TestFixtures.duel(hitter, target)
	for pain_limit: int in [3, 0]:
		target.stats["pain_limit"] = pain_limit
		target.stats["tolerance"] = 0.0
		target.current_hp = 30
		target.excess_hp = 0
		target.excess_ap = 50
		var lines: Array[String] = CombatApplicator.apply_damage(hitter, target, 9, "Strike", state, 0, true)
		var checks: int = 50 - target.excess_ap
		if pain_limit > 0:
			TestFixtures.check(res, "a 3 pain limit target hit for 9 loses 3 HP and takes 7 pain checks",
				target.current_hp == 27 and checks == 7 and TestFixtures.has_line(lines, "(-3 capped)"),
				"hp %d checks %d lines %s" % [target.current_hp, checks, " | ".join(lines)])
		else:
			TestFixtures.check(res, "a 0 pain limit target takes the full hit", target.current_hp == 21
				and checks == 0 and not TestFixtures.has_line(lines, "capped"),
				"hp %d checks %d" % [target.current_hp, checks])
	target.stats["pain_limit"] = 3
	var out: Dictionary = DefenseSystem.resolve(target, 8, "Strike", 0, false, true, true)
	TestFixtures.check(res, "the defence result keeps the full damage and the capped amount apart",
		int(out["final_damage"]) == 8 and int(out["applied_damage"]) == 3 and bool(out["pain_capped"]),
		str(out["applied_damage"]))


#Damage over time takes at most the target's Pain Limit per tick and marks the capped amount.
static func _case_pain_cap_dot(res: Dictionary) -> void:
	var target: MercenaryData = TestFixtures.sheet_merc("Scorched")
	var state: BattleState = TestFixtures.duel(TestFixtures.sheet_merc("Torch"), target)
	target.stats["pain_limit"] = 3
	target.current_hp = 30
	target.excess_hp = 0
	StateCascade.apply_state(target, ConstStates.BURNING)
	target.state_severity[ConstStates.BURNING] = 9
	var lines: Array[String] = BattleStateUpdater.apply_dot_effects(target, state)
	TestFixtures.check(res, "a 3 pain limit target burning for 9 loses 3 HP",
		target.current_hp == 27 and TestFixtures.has_line(lines, "3 (capped)"),
		"hp %d lines %s" % [target.current_hp, " | ".join(lines)])


#A damage_taken trait that raises a hit is capped again at the target's Pain Limit.
static func _case_pain_cap_trait(res: Dictionary) -> void:
	TraitRuntime.clear_all()
	var hitter: MercenaryData = TestFixtures.sheet_merc("Hitter")
	var target: MercenaryData = TestFixtures.sheet_merc("Brittle")
	var state: BattleState = TestFixtures.duel(hitter, target)
	var td := TraitData.new()
	td.trait_name = "TEST Brittle"
	td.trait_type = "Perk"
	td.effect_dsl = "on:damage_taken:always:damage_taken:+5"
	target.perks.append(td)
	target.stats["pain_limit"] = 3
	target.stats["tolerance"] = 0.0
	target.current_hp = 30
	target.excess_hp = 0
	target.excess_ap = 50
	var lines: Array[String] = CombatApplicator.apply_damage(hitter, target, 2, "Strike", state, 0, true)
	TestFixtures.check(res, "a 3 pain limit target raised from 2 to 7 by a trait loses 3 HP",
		target.current_hp == 27 and TestFixtures.has_line(lines, "(-3 capped)"),
		"hp %d lines %s" % [target.current_hp, " | ".join(lines)])
	TraitRuntime.clear_all()


#A monster's hit takes HP up to the target's Pain Limit plus one per five monster levels and counts its pain checks
#from the target's own Pain Limit; a merc's hit counts them from the full hit.
static func _case_pain_cap_monster(res: Dictionary) -> void:
	var biter: Monster = TestFixtures.monster("Biter", 5)
	biter.stats["pain_limit"] = 40
	var target: MercenaryData = TestFixtures.sheet_merc("Bitten")
	var mercs: Array[MercenaryData] = [target]
	var state: BattleState = BattleState.create(mercs, [biter] as Array[Monster], TestFixtures.exterior_field())
	TestFixtures.place(state, target, Vector2i(4, 4))
	TestFixtures.place(state, biter, Vector2i(5, 4))
	var checks: Array[int] = []
	var hp: Array[int] = []
	for via_direct: bool in [false, true]:
		target.stats["pain_limit"] = 3
		target.stats["tolerance"] = 0.0
		target.current_hp = 30
		target.excess_hp = 0
		target.excess_ap = 50
		target.active_states.erase("pain_fired")
		if via_direct:
			CombatApplicator.deal_direct(biter, target, 9, "Strike", state, "Bite")
		else:
			CombatApplicator.apply_damage(biter, target, 9, "Strike", state, 0, true)
		checks.append(50 - target.excess_ap)
		hp.append(target.current_hp)
	TestFixtures.check(res, "a level 5 monster hit of 9 on a 3 pain limit takes 4 HP and 1 pain check",
		checks == [1, 1] and hp == [26, 26] and bool(target.active_states.get("pain_fired", false)),
		"checks %s hp %s" % [str(checks), str(hp)])
	TestFixtures.check(res, "pain check damage is capped only for a monster attacker",
		CombatApplicator.pain_check_damage(biter, target, 9) == 3
		and CombatApplicator.pain_check_damage(TestFixtures.sheet_merc("Puncher"), target, 9) == 9
		and CombatApplicator.pain_check_damage(null, target, 9) == 9)
	target.stats["pain_limit"] = 3
	target.current_hp = 30
	target.excess_ap = 0
	target.current_ap = 10
	target.current_ep = 0
	target.excess_ep = 0
	target.active_states.erase("pain_fired")
	CombatApplicator.apply_damage(biter, target, 9, "Strike", state)
	TestFixtures.check(res, "a defended level 5 monster hit of 9 on a 3 pain limit takes 4 HP and 1 pain check",
		10 - target.current_ap == 1 and target.current_hp == 26 and bool(target.active_states.get("pain_fired", false)),
		"ap lost %d hp %d" % [10 - target.current_ap, target.current_hp])
	target.current_hp = 30
	target.excess_ap = 50
	target.active_states.erase("pain_fired")
	CombatApplicator.apply_damage(biter, target, 2, "Strike", state, 0, true)
	TestFixtures.check(res, "a monster hit of 2 under a 3 pain limit takes no pain check",
		target.excess_ap == 50 and target.current_hp == 28 and not target.active_states.has("pain_fired"),
		"excess ap %d hp %d" % [target.excess_ap, target.current_hp])
	var puncher: MercenaryData = TestFixtures.sheet_merc("Puncher")
	var lost: Array[int] = []
	var out: Dictionary = {}
	for hitter: Battler in [biter, puncher, null]:
		target.current_hp = 30
		out = DefenseSystem.resolve(target, 9, "Strike", 0, false, true, true, 0, {}, hitter)
		lost.append(30 - target.current_hp)
	TestFixtures.check(res, "a hit of 9 on a 3 pain limit takes 4 from a level 5 monster with a 40 pain limit, "
		+ "3 from a merc and 3 with no attacker", lost == [4, 3, 3] and bool(out["pain_capped"]), "lost %s" % str(lost))
	var caps: Array[int] = []
	for level: int in [4, 5, 12, 25]:
		biter.stats["level"] = float(level)
		caps.append(DefenseSystem.pain_cap(target, biter))
	TestFixtures.check(res, "monster levels 4, 5, 12 and 25 raise a 3 pain limit cap to 3, 4, 5 and 8",
		caps == [3, 4, 5, 8], "caps %s" % str(caps))
	puncher.stats["level"] = 25.0
	TestFixtures.check(res, "a level 25 merc and no attacker keep a 3 pain limit cap while a level 25 monster raises it",
		DefenseSystem.pain_cap(target, puncher) == 3 and DefenseSystem.pain_cap(target) == 3
		and DefenseSystem.capped_damage(target, 9, puncher) == 3 and DefenseSystem.capped_damage(target, 9) == 3
		and DefenseSystem.pain_cap(target, biter) == 8,
		"merc %d none %d monster %d" % [DefenseSystem.pain_cap(target, puncher), DefenseSystem.pain_cap(target),
			DefenseSystem.pain_cap(target, biter)])
	biter.stats["pain_limit"] = 1
	target.current_hp = 30
	target.excess_ap = 50
	target.active_states.erase("pain_fired")
	var lines: Array[String] = CombatApplicator.apply_damage(biter, target, 6, "Strike", state, 0, true)
	TestFixtures.check(res, "a level 25 monster hit of 6 under its raised cap of 8 takes the full 6",
		target.current_hp == 24 and not TestFixtures.has_line(lines, "capped"),
		"hp %d lines %s" % [target.current_hp, " | ".join(lines)])
	target.current_hp = 30
	target.excess_ap = 50
	target.active_states.erase("pain_fired")
	lines = CombatApplicator.apply_damage(biter, target, 20, "Strike", state, 0, true)
	TestFixtures.check(res, "a level 25 monster hit of 20 on a 3 pain limit takes 8 HP and 1 pain check",
		target.current_hp == 22 and 50 - target.excess_ap == 1 and TestFixtures.has_line(lines, "(-8 capped)"),
		"hp %d checks %d lines %s" % [target.current_hp, 50 - target.excess_ap, " | ".join(lines)])
	var capped_on_3: int = DefenseSystem.capped_damage(target, 20, biter)
	target.stats["pain_limit"] = 0
	TestFixtures.check(res, "a level 25 monster hit of 20 takes 20 on a 0 pain limit and 8 on a 3 pain limit",
		DefenseSystem.capped_damage(target, 20, biter) == 20 and capped_on_3 == 8,
		"uncapped %d capped %d" % [DefenseSystem.capped_damage(target, 20, biter), capped_on_3])
	target.stats["pain_limit"] = 3
	target.current_hp = 30
	target.excess_hp = 0
	StateCascade.apply_state(target, ConstStates.BURNING)
	target.state_severity[ConstStates.BURNING] = 9
	BattleStateUpdater.apply_dot_effects(target, state)
	TestFixtures.check(res, "a burning tick of 9 on a 3 pain limit takes 3 while a level 25 monster hit of 9 takes 8",
		target.current_hp == 27 and DefenseSystem.capped_damage(target, 9, biter) == 8,
		"hp %d monster %d" % [target.current_hp, DefenseSystem.capped_damage(target, 9, biter)])


#The Fang Dart Surprised rider lands only on a target that does not know the darter.
static func _case_dart_awareness(res: Dictionary) -> void:
	var darter: MercenaryData = TestFixtures.sheet_merc("Darter")
	var gun := WeaponData.new()
	gun.is_ranged = true
	darter.equipped_weapon = gun
	var shot := {"damage_type": "Impale", "ammo_name": "Fang Dart"}
	var mercs: Array[MercenaryData] = [darter]
	var surprised: Dictionary = {}
	for setup: String in ["unaware", "seen", "known_cell", "hidden", "hunt_unspotted", "hunt_spotted"]:
		var target: Monster = TestFixtures.monster("Dart Target", 5)
		target.stats["cognition"] = 0
		var state: BattleState = _field(target, mercs, [Vector2i(6, 5)] as Array[Vector2i])
		match setup:
			"seen":
				UnseenThreat.record_sighting(darter, state)
			"known_cell":
				target.last_known_enemy_positions[darter] = state.pos3(darter)
			"hidden":
				UnseenThreat.record_sighting(darter, state)
				var removal: Array[String] = []
				StateCascade.apply_state(darter, ConstStates.HIDDEN, null, "", MonsterHunt.ORIGIN, removal, true)
			"hunt_unspotted":
				UnseenThreat.record_sighting(darter, state)
				state.hunt = {"active": true, "spotted": false}
			"hunt_spotted":
				state.hunt = {"active": true, "spotted": true}
		#Every resist die rolls 100, so Surprised lands whenever the target does not know the darter.
		CheckSystem.forced_rolls.clear()
		TestFixtures.force_rolls(100, 50)
		CombatApplicator.apply_item_inflicts(darter, target, shot, ExcessPool.hp_total(target) + 1, state)
		CheckSystem.forced_rolls.clear()
		surprised[setup] = ConstStates.has_state(target, ConstStates.SURPRISED)
		if ConstStates.has_state(darter, ConstStates.HIDDEN):
			StateCascade.remove_state(darter, ConstStates.HIDDEN)
	var got := str(surprised)
	TestFixtures.check(res, "a Fang Dart surprises an unaware target but not one whose side has seen the darter",
		bool(surprised["unaware"]) and not bool(surprised["seen"]), got)
	TestFixtures.check(res, "a Fang Dart does not surprise a target that knows where the darter is",
		bool(surprised["unaware"]) and not bool(surprised["known_cell"]), got)
	TestFixtures.check(res, "a Hidden darter surprises a target that has seen it before but an open one does not",
		bool(surprised["hidden"]) and not bool(surprised["seen"]), got)
	TestFixtures.check(res, "a Fang Dart surprises a hunted monster only before the party is spotted",
		bool(surprised["hunt_unspotted"]) and not bool(surprised["hunt_spotted"]), got)
