class_name RootedTests

#Covers the Rooted state. Run: godot --headless --path . -- --rooted-tests


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--rooted-tests", "res://Scripts/Tests/RootedTests.gd"), "--rooted-tests")
	_case_row(res)
	_case_blocks(res)
	_case_get_up(res)
	_case_get_up_gate(res)
	_case_spawn(res)
	_case_deposed_cascade(res)
	_case_direct_get_up(res)
	_case_placement(res)
	_case_rooted_move(res)
	return TestFixtures.summarize(res, "ROOTED")


static func _plant() -> Monster:
	var m: Monster = TestFixtures.monster("Grasping Vine", 3)
	m.stats["pace"] = 8.0
	return m


static func _case_row(res: Dictionary) -> void:
	TestFixtures.check(res, "the Rooted row loads", ConstStates.DATA.has(ConstStates.ROOTED), "")
	var effects: Array = ConstStates.DATA[ConstStates.ROOTED]["effects"] if ConstStates.DATA.has(ConstStates.ROOTED) else []
	TestFixtures.check(res, "the Rooted row holds its three tokens",
		TestFixtures.same_text(effects, ["block:action:move", "move:max_paces:0", "block:forced_move"]), str(effects))
	TestFixtures.check(res, "Rooted has no removal method", ConstStates.removal_methods(ConstStates.ROOTED).is_empty(),
		str(ConstStates.removal_methods(ConstStates.ROOTED)))


static func _case_blocks(res: Dictionary) -> void:
	var m: Monster = _plant()
	var before: int = ChargeMover.max_paces(m)
	TestFixtures.check(res, "a plant without the state may move", not StateEffects.is_blocked(m, "action:move") and before > 0,
		str(before))
	StateCascade.apply_state(m, ConstStates.ROOTED, null, "", "engine:test")
	TestFixtures.check(res, "Rooted blocks the move action", StateEffects.is_blocked(m, "action:move"), "")
	TestFixtures.check(res, "Rooted blocks forced moves", StateEffects.is_blocked(m, "forced_move"), "")
	TestFixtures.check(res, "Rooted leaves no Pace", PaceBudget.pace_per_move(m) == 0, str(PaceBudget.pace_per_move(m)))
	TestFixtures.check(res, "Rooted leaves no charge", ChargeMover.max_paces(m) == 0, str(ChargeMover.max_paces(m)))
	StateCascade.apply_state(m, ConstStates.DEPOSED, null, ConstStates.ROOTED, "engine:test")
	TestFixtures.check(res, "a rooted creature can still be Deposed", ConstStates.has_state(m, ConstStates.DEPOSED), "")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	TestFixtures.check(res, "a merc without the state is not blocked", not StateEffects.is_blocked(merc, "action:move")
		and not StateEffects.is_blocked(merc, "forced_move"), "")


static func _case_get_up(res: Dictionary) -> void:
	var f := FileAccess.open("res://TSVs/Actions.tsv", FileAccess.READ)
	var cell: String = ""
	while f != null and not f.eof_reached():
		var cols: PackedStringArray = f.get_line().split("\t")
		if cols.size() > 1 and cols[1] == "get_up":
			cell = "\t".join(cols)
			break
	TestFixtures.check(res, "the Get Up row needs Deposed", cell.contains("AnyState:req:states=Deposed"), cell)
	TestFixtures.check(res, "the Get Up row is closed to a rooted creature", cell.contains("AnyState:req:inv:states=Rooted"), cell)


static func _get_up_row() -> ActionData:
	for a: ActionData in ActionSheet.default_set().actions:
		if a.action_name == "get_up":
			return a
	return null


#The built Get Up decision passes a Deposed merc and refuses a Deposed creature that is also Rooted.
static func _case_get_up_gate(res: Dictionary) -> void:
	var row: ActionData = _get_up_row()
	TestFixtures.check(res, "the default set holds Get Up", row != null and row.decision != null, "")
	if row == null or row.decision == null:
		return
	var gate: DecisionFacet = null
	for f: DecisionFacet in row.decision.facets:
		if f is AnyStateFacet and f.invert and f.is_required:
			gate = f
	TestFixtures.check(res, "the Get Up decision holds a required inverted Rooted facet",
		gate != null and (gate as AnyStateFacet).states == PackedStringArray([ConstStates.ROOTED]), "")
	if gate == null:
		return
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	StateCascade.apply_state(merc, ConstStates.DEPOSED, null, "", "engine:test")
	var plant: Monster = _plant()
	StateCascade.apply_state(plant, ConstStates.ROOTED, null, "", "engine:test")
	StateCascade.apply_state(plant, ConstStates.DEPOSED, null, ConstStates.ROOTED, "engine:test")
	TestFixtures.check(res, "the gate passes a Deposed merc", gate.score(merc, {}) > 0.0, str(gate.score(merc, {})))
	TestFixtures.check(res, "the gate refuses a Rooted creature", gate.score(plant, {}) == 0.0, str(gate.score(plant, {})))
	TestFixtures.check(res, "a Rooted creature cannot pick Get Up", not bool(row.decision.run_plain(plant, {})["passed"]), "")


static func _case_spawn(res: Dictionary) -> void:
	var def := MonsterDef.new()
	def.kind = "Probe Vine"
	def.spawn_states.assign([ConstStates.ROOTED, ConstStates.HIDDEN])
	var m: Monster = _plant()
	var held: Array[String] = Monster.apply_spawn_states(m, def)
	TestFixtures.check(res, "spawn states apply Rooted and Hidden", held == [ConstStates.ROOTED, ConstStates.HIDDEN], str(held))
	TestFixtures.check(res, "a spawned plant has no Pace", PaceBudget.pace_per_move(m) == 0, str(PaceBudget.pace_per_move(m)))
	var bare: Monster = _plant()
	TestFixtures.check(res, "a def without spawn states applies none", Monster.apply_spawn_states(bare, MonsterDef.new()).is_empty()
		and not ConstStates.has_state(bare, ConstStates.ROOTED), "")
	var rooted_def := MonsterDef.new()
	rooted_def.spawn_states.assign([ConstStates.ROOTED])
	var plant: Monster = _plant()
	Monster.apply_spawn_states(plant, rooted_def)
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	BattleState.create([merc], [plant])
	TestFixtures.check(res, "a spawned plant is still Rooted once the battle starts",
		ConstStates.has_state(plant, ConstStates.ROOTED) and StateEffects.is_blocked(plant, "action:move"),
		str(plant.active_states.keys()))
	BattleState.create([merc], [plant])
	TestFixtures.check(res, "a second battle start keeps one Rooted", ConstStates.has_state(plant, ConstStates.ROOTED)
		and plant.reapply_spawn_states() == [ConstStates.ROOTED], str(plant.active_states.keys()))


#A plant immune to Deposed refuses a direct Deposed but takes it as a child of Rooted, and keeps it while Rooted holds.
static func _case_deposed_cascade(res: Dictionary) -> void:
	var m: Monster = _plant()
	m.passive_effects.append("immune:" + StateTokens.normalize_token(ConstStates.DEPOSED))
	StateCascade.apply_state(m, ConstStates.ROOTED, null, "", "engine:test")
	StateCascade.apply_state(m, ConstStates.DEPOSED, null, "", "engine:test")
	TestFixtures.check(res, "an immune plant refuses a direct Deposed", not ConstStates.has_state(m, ConstStates.DEPOSED), "")
	StateCascade.apply_state(m, ConstStates.DEPOSED, null, ConstStates.ROOTED, "engine:test")
	TestFixtures.check(res, "Deposed applies as a child of Rooted past the immunity", ConstStates.has_state(m, ConstStates.DEPOSED), "")
	TestFixtures.check(res, "the child records Rooted as its root",
		StateCascade.applied_roots(m, ConstStates.DEPOSED) == [ConstStates.ROOTED], str(StateCascade.applied_roots(m, ConstStates.DEPOSED)))
	var r: Dictionary = StateCascade.remove_state(m, ConstStates.DEPOSED)
	TestFixtures.check(res, "Deposed stays while Rooted holds", not bool(r["removed"]) and ConstStates.has_state(m, ConstStates.DEPOSED),
		str(r))
	StateCascade.apply_state(m, ConstStates.DEPOSED, null, ConstStates.ROOTED, "engine:test")
	TestFixtures.check(res, "a second Deposed on a Deposed plant keeps one state", ConstStates.has_state(m, ConstStates.DEPOSED)
		and ConstStates.has_state(m, ConstStates.ROOTED), "")


#A direct get_up call pays its AP and logs the get up while Deposed stays on the plant.
static func _case_direct_get_up(res: Dictionary) -> void:
	var m: Monster = _plant()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var team_b: Array[Monster] = [m]
	var state: BattleState = BattleState.create([merc] as Array[MercenaryData], team_b, null)
	StateCascade.apply_state(m, ConstStates.ROOTED, null, "", "engine:test")
	StateCascade.apply_state(m, ConstStates.DEPOSED, null, ConstStates.ROOTED, "engine:test")
	m.current_ap = 5
	m.excess_ap = 0
	var cost: int = state.get_cost(m, "get_up", SpecialActionSystem.row_ap(m, "get_up"))
	var lines: Array[String] = SpecialActionSystem.execute({"action_name": "get_up"}, m, state, {})
	TestFixtures.check(res, "a direct get up pays its AP", cost > 0 and m.current_ap == 5 - cost, "%d paid of %d" % [5 - m.current_ap, cost])
	TestFixtures.check(res, "a direct get up logs the get up", TestFixtures.count_hits(lines, "gets up") == 1, str(lines))
	TestFixtures.check(res, "Deposed stays on the rooted plant", ConstStates.has_state(m, ConstStates.DEPOSED)
		and ConstStates.has_state(m, ConstStates.ROOTED), "")


static func _case_placement(res: Dictionary) -> void:
	var m: Monster = _plant()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var field: BattlefieldArea = TestFixtures.exterior_field()
	var state := BattleState.create([merc] as Array[MercenaryData], [m] as Array[Monster], field)
	StateCascade.apply_state(m, ConstStates.ROOTED)
	var far := Vector3i(20, 20, 0)
	var pos: Vector3i = SpawnPlacer._place_one(state, field, {}, m, Vector3i(5, 5, 0), 0, {far: true}, {})
	TestFixtures.check(res, "a Rooted creature with no legal pick stands on the nearest legal cell", pos == far, str(pos))
	TestFixtures.check(res, "a Rooted creature keeps Rooted after the failed picks", ConstStates.has_state(m, ConstStates.ROOTED))
	TestFixtures.check(res, "the failed picks are logged", TestFixtures.count_hits(field.generation_log, "no rooted cell in 20 picks") == 1,
		str(field.generation_log))
	var free: Monster = _plant()
	var near: Vector3i = SpawnPlacer._place_one(state, field, {}, free, Vector3i(5, 5, 0), 0, {}, {})
	TestFixtures.check(res, "a creature without Rooted is placed near the centre", absi(near.x - 5) <= 4 and absi(near.y - 5) <= 4,
		str(near))


#A plant four cells from a merc tries Move Close with 6 AP; rooted it keeps its cell, AP and pool.
static func _walk_probe(rooted: bool) -> Dictionary:
	var m: Monster = _plant()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var field: BattlefieldArea = TestFixtures.exterior_field()
	var state := BattleState.create([merc] as Array[MercenaryData], [m] as Array[Monster], field)
	TestFixtures.place(state, merc, Vector2i(6, 10))
	TestFixtures.place(state, m, Vector2i(10, 10))
	if rooted:
		StateCascade.apply_state(m, ConstStates.ROOTED, null, "", "engine:test")
	m.current_ap = 6
	m.excess_ap = 0
	state.set_pace_pool(m, 0)
	var turn: Dictionary = AutoBattle.new_turn(m, state)
	var lines: Array[String] = MovementExecutor.execute_move(m, "Move Close", merc, state)
	return {"cell": state.get_position(m), "ap": m.current_ap, "lines": lines, "blocked": bool(turn["movement_blocked"])}


static func _case_rooted_move(res: Dictionary) -> void:
	var free: Dictionary = _walk_probe(false)
	TestFixtures.check(res, "a plant without Rooted walks toward the merc and pays AP",
		free["cell"] != Vector2i(10, 10) and int(free["ap"]) < 6, "%s ap=%d" % [str(free["cell"]), int(free["ap"])])
	TestFixtures.check(res, "a plant without Rooted starts its turn free to move", not bool(free["blocked"]), "")
	var held: Dictionary = _walk_probe(true)
	TestFixtures.check(res, "a rooted plant keeps its cell on Move Close", held["cell"] == Vector2i(10, 10)
		and (held["lines"] as Array).is_empty(), "%s %s" % [str(held["cell"]), str(held["lines"])])
	TestFixtures.check(res, "a rooted plant spends no AP on the refused Move", int(held["ap"]) == 6, str(held["ap"]))
	TestFixtures.check(res, "a rooted plant starts its turn with movement blocked", bool(held["blocked"]), "")
