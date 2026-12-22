class_name FlyTests

#Deterministic flight cases. Run: godot --headless --path . -- --fly-tests
#No randomness: every field is built cell by cell and asserted against a hand computed cost.

const TABLE_H := 1.0


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_table_cost(res)
	_case_band_budget(res)
	_case_absolute_height(res)
	_case_reach_climb(res)
	_case_perch_reach(res)
	_case_own_cell_unreachable(res)
	_case_dive_take_off_again(res)
	_case_retreat_no_reach_climb(res)
	_case_fallback_rise(res)
	return TestFixtures.summarize(res, "FLY")


#A wolf at (5, 5) and a merc on a cliff cell (6, 5) rising cliff_h paces; fly > 0 makes the wolf a flyer.
static func _cliff_scene(cliff_h: float, fly: int) -> Array:
	var wolf: Monster = CreatureAttackTests._creature("Wolf")
	wolf.stats["fly"] = fly
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var team_b: Array[Monster] = [wolf]
	var state: BattleState = BattleState.create([merc] as Array[MercenaryData], team_b, null)
	var f := TestFixtures.exterior_field()
	f.terrain_heights[Vector2i(6, 5)] = cliff_h
	FootprintTests._bump(f)
	state.battlefield = f
	TestFixtures.place(state, wolf, Vector2i(5, 5))
	TestFixtures.place(state, merc, Vector2i(6, 5))
	return [wolf, merc, state]


static func _walk_ctx(mover: Battler, target: Battler, state: BattleState, seeking: bool) -> MovementExecutor.WalkContext:
	var ctx := MovementExecutor.WalkContext.new()
	ctx.merc = mover
	ctx.state = state
	ctx.action_name = "Move Close"
	ctx.move_target = target
	ctx.seeking = seeking
	return ctx


#A melee flyer on the ground with no EP under a merc on a cliff rises within reach on its own cell, paying pace.
static func _case_reach_climb(res: Dictionary) -> void:
	var scene := _cliff_scene(8.0, 4)
	var wolf: Monster = scene[0]
	var merc: MercenaryData = scene[1]
	var state: BattleState = scene[2]
	wolf.current_ep = 0
	state.set_pace_pool(wolf, 12)
	var before := state.distance_to(wolf, merc)
	MoveGoal._move_goal(_walk_ctx(wolf, merc, state, false), null, -1, [merc] as Array[Battler], state.pos3(wolf))
	var reach := WeaponArmorPerkLibrary.melee_reach(wolf)
	var after := state.distance_to(wolf, merc)
	TestFixtures.check(res, "a melee flyer under a cliff rises until the merc on top is in reach",
		before > reach and after <= reach and state.get_height(wolf) >= 1 and state.get_pace_pool(wolf) < 12,
		"dist %d -> %d reach %d h%d pool %d" % [before, after, reach, state.get_height(wolf), state.get_pace_pool(wolf)])


#Leftover pace after a Move Close lifts a melee flyer toward the merc on the cliff; after a Move Far it stays low.
static func _case_retreat_no_reach_climb(res: Dictionary) -> void:
	var heights: Array[int] = []
	for action: String in ["Move Close", "Move Far"]:
		var scene := _cliff_scene(8.0, 4)
		var wolf: Monster = scene[0]
		var merc: MercenaryData = scene[1]
		var state: BattleState = scene[2]
		state.set_pace_pool(wolf, 12)
		var ctx := _walk_ctx(wolf, merc, state, false)
		ctx.action_name = action
		ctx.field = state.battlefield
		ctx.flying = true
		ctx.pace_left = 6
		FlyAltitude.settle_after_move(ctx, state.pos3(wolf))
		heights.append(state.get_height(wolf))
	TestFixtures.check(res, "a melee flyer retreating from a merc on a cliff does not spend pace rising toward it",
		heights[0] >= 1 and heights[1] == 0, "close h%d far h%d" % [heights[0], heights[1]])


#A melee flyer on its own best cell with a clear view of a merc above its reach still walks, so it can rise.
static func _case_fallback_rise(res: Dictionary) -> void:
	var scene := _cliff_scene(8.0, 4)
	var wolf: Monster = scene[0]
	var merc: MercenaryData = scene[1]
	var state: BattleState = scene[2]
	var enemies: Array[Battler] = [merc]
	var visible := bool(LineOfSight.check_from(state, state.pos3(wolf), state.get_height(wolf), wolf.unit_size(), merc)["visible"])
	var pick := ActionDispatcher._approach_pick(wolf, enemies, state, merc)
	TestFixtures.check(res, "a melee flyer in sight of a merc above its reach picks a walk to rise toward it",
		visible and pick.get("target") == merc, "visible %s pick %s" % [str(visible), str(pick)])


#A melee merc beside a cliff no walking enemy reaches does not climb it; a low ledge the walker reaches is climbed.
static func _case_perch_reach(res: Dictionary) -> void:
	var high := _cliff_scene(10.0, 0)
	var hstate: BattleState = high[2]
	TestFixtures.place(hstate, high[1] as Battler, Vector2i(7, 6))
	TestFixtures.place(hstate, high[0] as Battler, Vector2i(2, 2))
	var tall := ClimbAction.find_climb_target(high[1] as Battler, hstate)
	var low := _cliff_scene(1.0, 0)
	var lstate: BattleState = low[2]
	TestFixtures.place(lstate, low[1] as Battler, Vector2i(7, 6))
	TestFixtures.place(lstate, low[0] as Battler, Vector2i(2, 2))
	var ledge := ClimbAction.find_climb_target(low[1] as Battler, lstate)
	TestFixtures.check(res, "a melee merc climbs a ledge a walker reaches but not a cliff above every enemy",
		tall == Vector2i(-1, -1) and ledge == Vector2i(6, 5), "tall %s ledge %s" % [str(tall), str(ledge)])


#A walker searching for a merc on a cliff above its reach, whose best cell is its own, marks the merc unreachable.
static func _case_own_cell_unreachable(res: Dictionary) -> void:
	var scene := _cliff_scene(10.0, 0)
	var wolf: Monster = scene[0]
	var merc: MercenaryData = scene[1]
	var state: BattleState = scene[2]
	var ctx := _walk_ctx(wolf, merc, state, true)
	var moved := MoveGoal._move_goal(ctx, null, -1, [merc] as Array[Battler], PathTargeter.NO_CELL)
	var blocked: Dictionary = state.movement_blocked.get(wolf, {}) as Dictionary
	TestFixtures.check(res, "a searching walker at its own best cell marks a merc above its reach unreachable",
		not moved and blocked.has(merc), "goal %s blocked %s" % [str(ctx.goal), str(blocked.keys())])


#A dive flyer that lands from a dive takes off again at its next decision.
static func _case_dive_take_off_again(res: Dictionary) -> void:
	var dive: EffectAction = CreatureDecisionTests._attack("Dive Bomb", 0, CreatureDecisionTests.DIVE_BOMB, "dmg:2:Strike", 1)
	dive.dive = true
	var m: Monster = CreatureDecisionTests._beast([dive], 1)
	m.stats["fly"] = 4
	var state: BattleState = CreatureDecisionTests._scene(m, [CreatureDecisionTests.HERE + Vector2i(4, 0)])
	DiveLanding.take_off(m, state)
	var first := state.get_height(m)
	state.set_height(m, 4)
	var foe: Battler = state.get_enemies(m)[0]
	DiveLanding.land(m, state.pos3(foe), state)
	var landed := state.get_height(m)
	DiveLanding.take_off(m, state)
	TestFixtures.check(res, "a flyer that lands from a dive rises again at its next decision",
		first == 1 and landed == 0 and state.get_height(m) == 1,
		"first %d landed %d again %d" % [first, landed, state.get_height(m)])


#Pace cost of a fixed route for a Size 1 flyer, altitude carried from cell to cell.
static func _route_cost(f: BattlefieldArea, cells: Array[Vector3i], altitude: int) -> int:
	var total := 0
	var alt := altitude
	for i: int in range(1, cells.size()):
		var c := PathCost.cell_pace_cost(cells[i - 1], cells[i], f, {}, 1.0, true, true, 1, alt)
		if c < 0:
			return -1
		total += c
		alt = PathCost.fly_arrival_altitude(cells[i - 1], cells[i], f, alt)
	return total


static func _case_table_cost(res: Dictionary) -> void:
	var f := TestFixtures.exterior_field()
	TestFixtures.put(f, Vector3i(1, 0, 0), {"cell_type": "furniture", "height": TABLE_H})
	TestFixtures.put(f, Vector3i(2, 0, 0), {"cell_type": "furniture", "height": TABLE_H})
	var route: Array[Vector3i] = [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]
	var c0 := _route_cost(f, route, 0)
	var c1 := _route_cost(f, route, 1)
	var arrival := PathCost.fly_arrival_altitude(Vector3i(0, 0, 0), Vector3i(1, 0, 0), f, 0)
	TestFixtures.check(res, "table 1 high 2 long costs 3 from the ground", c0 == 3, "cost=%d" % c0)
	TestFixtures.check(res, "the same table costs 2 from altitude 1", c1 == 2, "cost=%d" % c1)
	TestFixtures.check(res, "altitude rises to the table top on entry", arrival == 1, "alt=%d" % arrival)


static func _case_band_budget(res: Dictionary) -> void:
	var f := TestFixtures.exterior_field()
	for x: int in [2, 3, 4]:
		TestFixtures.put(f, Vector3i(x, 0, 0), {"cell_type": "furniture", "height": TABLE_H})
	var path: Array[Vector3i] = [
		Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0),
		Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0),
	]
	var free := func(_c: Vector3i) -> bool: return true
	var entry := PathCost.cell_pace_cost(path[1], path[2], f, {}, 1.0, true, true, 1, 0)
	var need := FlyAltitude.fly_band_paces(path, 2, entry, f, {}, 1.0, true, 1, 0, free)
	TestFixtures.check(res, "band of 3 needs 5 paces to clear", need == 5, "need=%d entry=%d" % [need, entry])
	TestFixtures.check(res, "a budget of 1 cannot enter the band", need > 1, "need=%d budget=1" % need)
	TestFixtures.check(res, "a budget of 5 clears the band", need <= 5, "need=%d budget=5" % need)
	var halt: Vector3i = path[1]
	var halt_ok: bool = PathHelper.is_standable(halt, f, 1) and halt != path[0]
	TestFixtures.check(res, "the halt cell before the band is standable and not the start", halt_ok,
		"halt=(%d,%d)" % [halt.x, halt.y])


static func _case_absolute_height(res: Dictionary) -> void:
	var f := TestFixtures.interior_field({-1: 0, 0: 3})
	var st := BattleState.new()
	st.battlefield = f
	var m := MercenaryData.new()
	st.positions[m] = Vector2i(5, 5)
	st.floors[m] = -1
	var basement := st.absolute_height(m)
	st.floors[m] = 0
	var ground := st.absolute_height(m)
	st.set_height(m, 2)
	var raised := st.absolute_height(m)
	var g := TestFixtures.exterior_field()
	g.terrain_heights[Vector2i(4, 4)] = 2.0
	var st2 := BattleState.new()
	st2.battlefield = g
	var m2 := MercenaryData.new()
	st2.positions[m2] = Vector2i(4, 4)
	var ridge := st2.absolute_height(m2)
	TestFixtures.check(res, "basement F-1 prints -3", basement == -3, "h=%d" % basement)
	TestFixtures.check(res, "ground floor prints 0", ground == 0, "h=%d" % ground)
	TestFixtures.check(res, "ground floor at altitude 2 prints 2", raised == 2, "h=%d" % raised)
	TestFixtures.check(res, "a 2 pace terrain cell prints 2", ridge == 2, "h=%d" % ridge)
