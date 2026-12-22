class_name CavernMoveTests

#Movement out of cavern dead spots: wide bodies closing on a target they cannot ring, climbers on rock,
#shooters stepping out of a blind spot to a cell that sees their target, and hunt Notice stops on the walk.
#Run: godot --headless --path . -- --cavern-move-tests

const DIM: int = 24
const TALL: float = 40.0
const WALL_FIELDS := 6
const WALL_CELLS := 14
const _CONFIG := preload("res://Scripts/Actions/Resources/BattleConfig.tres")


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	MoverRouting.water_cost = 2
	MoverRouting.sunk_depth = 0
	var fields := TestFixtures.seeded_caverns(WALL_FIELDS)
	_case_wall_climb(res, fields)
	_case_wall_top_descent(res, fields)
	_case_tunnel_close(res)
	_case_sight_band(res)
	_case_sight_pays_turn(res)
	_case_sight_ring_cheaper(res)
	_case_sight_ranking(res)
	_case_sight_filters(res)
	_case_sight_scope(res)
	_case_sight_move_target(res)
	_case_sight_fallback(res)
	_case_sighted_shooter(res)
	_case_blind_melee(res)
	_case_hunt_spot_stop(res)
	_case_hunt_unseen_walk(res)
	_case_fallback_reachable(res)
	_case_fallback_no_bank(res)
	_case_fallback_boxed_hold(res)
	_case_creature_pickup(res)
	_case_pickup_scan_reachable(res)
	_case_pickup_walk_refused_keeps_turn(res)
	_case_second_pickup_refusal_blocks(res)
	_case_failed_walk_no_escalation(res)
	_case_spent_route_no_jump(res)
	MoverRouting.set_door_penalty(0)
	MoverRouting.footprint = 1
	randomize()
	return TestFixtures.summarize(res, "CAVERN MOVE")


static func _monster(size: int) -> Monster:
	var def := MonsterDef.new()
	def.kind = "Tunnel Beast"
	def.display_name = "Beast"
	def.creature_types.append("Beast")
	def.stat_weights = {"cognition": 1, "dexterity": 1, "vigor": 2, "wile": 1}
	def.size = size
	def.level_max = 20
	def.movement = {"walk": true, "swim": false, "fly": false, "climb": false, "burrow": false}
	return MonsterGenerator.generate(def, 6)


static func _merc(merc_name: String) -> MercenaryData:
	return TestFixtures.flat_merc(merc_name, {"size": 1, "vigor": 3})


#Open dry cells of f beside a rock cell that carries a wall, in a fixed order.
static func _rock_side_cells(f: BattlefieldArea) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var keys: Array = f.ground_heights.keys()
	keys.sort()
	for key: Variant in keys:
		var cell: Vector2i = key as Vector2i
		if f.is_water(cell) or f.rock_cells.has(cell):
			continue
		for d: Vector2i in PathCost.DIRS8:
			var nb := cell + d
			if f.rock_cells.has(nb) and not f.get_obs(nb, 0).is_empty():
				out.append(cell)
				break
	return out


#Runs a started climb to its end on a full pool.
static func _finish_climb(m: Battler, st: BattleState, pick: Dictionary) -> void:
	st.set_pace_pool(m, 60)
	var decision: Dictionary = {"climb_target_pos": pick["pos"], "climb_link": pick["link"],
		"climb_down": pick["down"]}
	ClimbExecutor.execute_climb(m, decision, "Climb", st)
	var guard := 0
	while ConstStates.has_state(m, ConstStates.CLIMBING) and guard < 8:
		guard += 1
		st.set_pace_pool(m, 60)
		ClimbExecutor.execute_climb(m, {}, "Climb", st)


#A climber beside cavern rock never ends its climb on a cell it cannot walk off.
static func _case_wall_climb(res: Dictionary, fields: Array[BattlefieldArea]) -> void:
	var tried := 0
	var climbs := 0
	var stranded := 0
	var first := ""
	for f: BattlefieldArea in fields:
		var cells := _rock_side_cells(f)
		for i: int in range(mini(WALL_CELLS, cells.size())):
			var cell: Vector2i = cells[i * cells.size() / mini(WALL_CELLS, cells.size())]
			tried += 1
			var m := _merc("Ledge")
			var crew: Array[MercenaryData] = [m]
			var st := TestFixtures.field_state(f, crew)
			TestFixtures.place(st, m, cell)
			ReachCache.clear_caches()
			var pick := ClimbAction.find_target(m, st)
			if pick.is_empty():
				continue
			climbs += 1
			_finish_climb(m, st, pick)
			ReachCache.clear_caches()
			var reach: Dictionary = ReachCache.reachable_for(m, st)
			if reach.size() <= 1:
				stranded += 1
				if first == "":
					var top := st.get_position(m)
					first = "(%d,%d)->(%d,%d) rock %s" % [cell.x, cell.y, top.x, top.y, str(f.rock_cells.has(top))]
	TestFixtures.check(res, "a cavern climb never ends on a cell the climber cannot walk off", tried > 0 and stranded == 0,
		"%d of %d climbs stranded from %d cells %s" % [stranded, climbs, tried, first])


#A walker stranded on a rock top climbs down toward its enemy and can walk on from where it lands.
static func _case_wall_top_descent(res: Dictionary, fields: Array[BattlefieldArea]) -> void:
	var tried := 0
	var bad := 0
	var first := ""
	for f: BattlefieldArea in fields:
		var cells := _rock_side_cells(f)
		if cells.size() < 2:
			continue
		var foot: Vector2i = cells[0]
		var top := Vector2i(-1, -1)
		for d: Vector2i in PathCost.DIRS8:
			var nb := foot + d
			if f.rock_cells.has(nb) and not f.get_obs(nb, 0).is_empty():
				top = nb
				break
		var m := _merc("Perch")
		var foe := _merc("Foe")
		var crew: Array[MercenaryData] = [m]
		var foes: Array[MercenaryData] = [foe]
		var st := BattleState.create(crew, foes, null)
		st.battlefield = f
		TestFixtures.place(st, m, top)
		TestFixtures.place(st, foe, cells[cells.size() - 1])
		ReachCache.clear_caches()
		if ReachCache.reachable_for(m, st).size() > ClimbAction.STRANDED_REACH:
			continue
		tried += 1
		var pick := ClimbAction.find_target(m, st)
		var ok := not pick.is_empty() and bool(pick["down"])
		if ok:
			_finish_climb(m, st, pick)
			ReachCache.clear_caches()
			var landed := st.get_position(m)
			ok = not f.rock_cells.has(landed) and ReachCache.reachable_for(m, st).size() > 1 \
				and not ConstStates.has_state(m, ConstStates.CLIMBING) and st.get_height(m) == 0
		if not ok:
			bad += 1
			if first == "":
				first = "top (%d,%d) pick %s" % [top.x, top.y, str(pick)]
	TestFixtures.check(res, "a walker stranded on a rock top climbs down onto ground it can walk on", tried > 0 and bad == 0,
		"%d of %d failed %s" % [bad, tried, first])


#A 10-pace body that cannot ring a merc down a 1-wide tunnel still closes to the open anchor nearest its edge.
static func _case_tunnel_close(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for y: int in range(DIM):
		for x: int in range(DIM):
			var room: bool = x <= 11 and y >= 4 and y <= 19
			var tunnel: bool = x > 11 and y == 11
			if not room and not tunnel:
				TestFixtures.put(f, Vector3i(x, y, 0), {"cell_type": "wall", "height": TALL})
	f.los_version += 1
	f.bump_path_version()
	var crew: Array[MercenaryData] = [_merc("Runner")]
	var titan := _monster(26)
	var st := BattleState.create(crew, [titan] as Array[Monster], null)
	st.battlefield = f
	var merc: Battler = crew[0]
	st.set_pos3(merc, Vector3i(20, 11, 0))
	st.set_pos3(titan, Vector3i(4, 11, 0))
	ReachCache.clear_caches()
	MoverRouting.set_mover_doors(titan, st)
	var goal: Vector3i = MoveGoal.compute_move_position(titan, merc, "Move", st)
	var reach: Dictionary = ReachCache.reachable_for(titan, st)
	var paces := titan.footprint_paces()
	var mpos := st.get_position(merc)
	var best_gap: int = 1 << 30
	for key: Variant in reach.keys():
		var c: Vector3i = key as Vector3i
		if (reach[c] as int) < PathTargeter.JUMP_COST_OFFSET and c != Vector3i(4, 11, 0):
			best_gap = mini(best_gap, BattleFootprint.edge_gap(Vector2i(c.x, c.y), paces, mpos, 1))
	MoverRouting.set_door_penalty(0)
	MoverRouting.footprint = 1
	var start_gap := BattleFootprint.edge_gap(Vector2i(4, 11), paces, mpos, 1)
	var gap: int = 1 << 30
	if goal != PathTargeter.NO_CELL:
		gap = BattleFootprint.edge_gap(Vector2i(goal.x, goal.y), paces, mpos, 1)
	TestFixtures.check(res, "a wide body with no ring cell moves to the open anchor nearest the target",
		goal != PathTargeter.NO_CELL and gap == best_gap and gap < start_gap,
		"goal %s gap %d best %d start %d" % [str(goal), gap, best_gap, start_gap])


#A wall from the top edge down to row 8 at x 10 hides the right half of the field from the left half.
static func _screen_field() -> BattlefieldArea:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for y: int in range(9):
		TestFixtures.put(f, Vector3i(10, y, 0), {"cell_type": "wall", "height": TALL})
	f.los_version += 1
	f.bump_path_version()
	return f


static func _armed(m: MercenaryData, ranged: bool) -> void:
	var w := TestFixtures.weapon("Recurve Bow" if ranged else "Dagger")
	w.is_ranged = ranged
	w.melee_range = 1
	if ranged:
		w.ranged_intended_range = 15
		w.ranged_extended_range = 30
		m.ammo_loaded = 1
	m.equipped_weapon = w


#{"state", "merc", "foe"} for one armed merc and one small monster on f.
static func _duel(f: BattlefieldArea, ranged: bool, at: Vector3i, foe_at: Vector3i) -> Dictionary:
	var crew: Array[MercenaryData] = [_merc("Shooter")]
	_armed(crew[0], ranged)
	var foe := _monster(1)
	var st := BattleState.create(crew, [foe] as Array[Monster], null)
	st.battlefield = f
	st.set_pos3(crew[0], at)
	st.set_pos3(foe, foe_at)
	st.start_of_turn(crew[0])
	crew[0].current_ap = 8
	crew[0].excess_ap = 0
	ReachCache.clear_caches()
	MoverRouting.set_mover_doors(crew[0], st)
	return {"state": st, "merc": crew[0], "foe": foe}


#The plain approach goal for merc, with no goal carried over from an earlier pick.
static func _approach_goal(merc: Battler, foe: Battler, st: BattleState) -> Vector3i:
	st.move_goals.erase(merc)
	return PathTargeter.best_approach_cell(merc, foe, st, null, -1, true)


#A blind duel behind the screen wall with a slow target, so its strike zone stays small.
static func _blind_duel() -> Dictionary:
	var duel := _duel(_screen_field(), true, Vector3i(6, 4, 0), Vector3i(16, 4, 0))
	(duel["foe"] as Battler).stats["pace"] = 2
	return duel


#Cheapest reach cost of a cell that sees foe within max_range, or -1; the mover's cell and occupied cells skipped.
static func _cheapest_sight_cost(merc: Battler, foe: Battler, st: BattleState, max_range: int) -> int:
	var reach: Dictionary = ReachCache.reachable_for(merc, st)
	var best := -1
	for key: Variant in reach.keys():
		var c: Vector3i = key as Vector3i
		var cost: int = reach[c] as int
		if c == st.pos3(merc) or cost >= PathTargeter.JUMP_COST_OFFSET or (best >= 0 and cost >= best):
			continue
		if st.distance_from(c, 0, foe) > max_range or st.is_position_occupied(Vector2i(c.x, c.y), merc, c.z):
			continue
		if bool(LineOfSight.check_from(st, c, 0, merc.unit_size(), foe)["visible"]):
			best = cost
	return best


#The blind shot range is the weapon's no-penalty band, and the sight goal lies inside it.
static func _case_sight_band(res: Dictionary) -> void:
	var duel := _blind_duel()
	var st: BattleState = duel["state"]
	var merc: Battler = duel["merc"]
	var foe: Battler = duel["foe"]
	var shot := MovementDecider.blind_shot_range(merc, foe, st)
	TestFixtures.check(res, "a blind shooter measures its sight cell by the intended range, not the extended one",
		shot == merc.equipped_weapon.ranged_intended_range, "shot %d" % shot)
	var plan: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move Close", foe)
	var goal: Vector3i = plan["goal_cell"]
	var dist := st.distance_from(goal, 0, foe) if goal != PathTargeter.NO_CELL else -1
	TestFixtures.check(res, "a blind shooter's sight goal sees its target inside the intended range",
		goal != PathTargeter.NO_CELL and dist <= shot
		and bool(LineOfSight.check_from(st, goal, 0, merc.unit_size(), foe)["visible"]),
		"goal %s dist %d shot %d" % [str(goal), dist, shot])
	merc.equipped_weapon.ranged_intended_range = 0
	var open_shot := MovementDecider.blind_shot_range(merc, foe, st)
	merc.equipped_weapon.ranged_intended_range = 15
	TestFixtures.check(res, "a weapon with no intended band measures the sight cell by its extended range",
		open_shot == merc.equipped_weapon.ranged_extended_range, "shot %d" % open_shot)


#The sight goal holds the Attack AP only when reachable with that AP held; otherwise the ring approach is planned.
static func _case_sight_pays_turn(res: Dictionary) -> void:
	var duel := _blind_duel()
	var st: BattleState = duel["state"]
	var merc: Battler = duel["merc"]
	var foe: Battler = duel["foe"]
	var attack_ap := st.get_cost(merc, "Attack", _CONFIG.attack_base_ap)
	var held := int(PaceBudget.turn_paces(merc, st, attack_ap)["paces"])
	var plan: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move Close", foe)
	var goal: Vector3i = plan["goal_cell"]
	var cost := int(ReachCache.reachable_for(merc, st).get(goal, -1))
	var ring := PathTargeter.ring_cost(merc, foe, st)
	TestFixtures.check(res, "a sight goal in reach this turn holds the Attack AP and is cheaper than the ring",
		goal != PathTargeter.NO_CELL and cost <= held and (ring < 0 or cost < ring)
		and int(plan["reserve_ap"]) == attack_ap,
		"goal %s cost %d held %d ring %d reserve %d" % [str(goal), cost, held, ring, int(plan["reserve_ap"])])
	merc.current_ap = attack_ap
	st.move_goals.erase(merc)
	var short_held := int(PaceBudget.turn_paces(merc, st, attack_ap)["paces"])
	var pick: Dictionary = PathTargeter.best_sight_cell(merc, foe, st, MovementDecider.blind_shot_range(merc, foe, st))
	var short: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move Close", foe)
	var plain := _approach_goal(merc, foe, st)
	st.move_goals.erase(merc)
	var walked: Vector3i = MoveGoal.compute_move_position(merc, foe, "Move Close", st)
	TestFixtures.check(res, "a sight cell beyond the paces left after the Attack AP falls back to the ring approach",
		int(pick["cost"]) > short_held and short["goal_cell"] == PathTargeter.NO_CELL and walked == plain,
		"cost %d held %d goal %s walked %s plain %s" % [int(pick["cost"]), short_held, str(short["goal_cell"]),
			str(walked), str(plain)])


#A target just past a wall whose ring is cheaper than any safe sight cell is approached by the ring.
static func _case_sight_ring_cheaper(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for x: int in range(10, 15):
		TestFixtures.put(f, Vector3i(x, 13, 0), {"cell_type": "wall", "height": TALL})
	f.los_version += 1
	f.bump_path_version()
	var duel := _duel(f, true, Vector3i(12, 12, 0), Vector3i(12, 14, 0))
	var st: BattleState = duel["state"]
	var merc: Battler = duel["merc"]
	var foe: Battler = duel["foe"]
	foe.stats["pace"] = 4
	merc.stats["pace"] = 20
	ReachCache.clear_caches()
	MoverRouting.set_mover_doors(merc, st)
	var blind := not bool(LineOfSight.check(st, merc, foe)["visible"])
	var attack_ap := st.get_cost(merc, "Attack", _CONFIG.attack_base_ap)
	var held := int(PaceBudget.turn_paces(merc, st, attack_ap)["paces"])
	var pick: Dictionary = PathTargeter.best_sight_cell(merc, foe, st, MovementDecider.blind_shot_range(merc, foe, st))
	var ring := PathTargeter.ring_cost(merc, foe, st)
	var plan: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move Close", foe)
	TestFixtures.check(res, "a sight cell no cheaper than the ring leaves the shooter on the ring approach",
		blind and pick["cell"] != PathTargeter.NO_CELL and int(pick["cost"]) <= held and ring >= 0
		and int(pick["cost"]) >= ring and plan["goal_cell"] == PathTargeter.NO_CELL,
		"blind %s cost %d held %d ring %d goal %s" % [str(blind), int(pick["cost"]), held, ring,
			str(plan["goal_cell"])])


#Visible cells within two paces of the cheapest are ranked by the Move Close weights, out of the target's strike zone.
static func _case_sight_ranking(res: Dictionary) -> void:
	var duel := _blind_duel()
	var st: BattleState = duel["state"]
	var merc: Battler = duel["merc"]
	var foe: Battler = duel["foe"]
	var shot := MovementDecider.blind_shot_range(merc, foe, st)
	var pick: Dictionary = PathTargeter.best_sight_cell(merc, foe, st, shot)
	var cell: Vector3i = pick["cell"]
	var cheapest := _cheapest_sight_cost(merc, foe, st, shot)
	var threat := WeaponArmorPerkLibrary.melee_reach(foe) + PaceBudget.pace_per_move(foe)
	var reach: Dictionary = ReachCache.reachable_for(merc, st)
	var want := PathTargeter.score_candidate(cell, st.pos3(merc), merc, st, reach,
		merc.last_known_enemy_positions.duplicate(), PathTargeter.MOVE_CLOSE_WEIGHTS)
	want += PathTargeter._ally_score(cell, st.pos3(merc), merc, foe, st, PathTargeter.MOVE_CLOSE_WEIGHTS)
	TestFixtures.check(res, "the sight cell is a scored pick within two paces of the cheapest visible cell",
		cell != PathTargeter.NO_CELL and int(pick["cost"]) <= cheapest + PathTargeter.SIGHT_CELL_SLACK
		and is_equal_approx(float(pick["score"]), want),
		"cell %s cost %d cheapest %d score %.2f want %.2f" % [str(cell), int(pick["cost"]), cheapest,
			float(pick["score"]), want])
	TestFixtures.check(res, "the sight cell lies past the target's melee reach plus one Move",
		cell != PathTargeter.NO_CELL and st.distance_from(cell, 0, foe) > threat,
		"dist %d threat %d" % [st.distance_from(cell, 0, foe), threat])
	foe.stats["pace"] = 30
	var none: Dictionary = PathTargeter.best_sight_cell(merc, foe, st, shot)
	TestFixtures.check(res, "no sight cell is taken when every visible cell is inside the target's strike zone",
		none["cell"] == PathTargeter.NO_CELL, "cell %s" % str(none["cell"]))


#Cells another ally heads for and cells beside a second enemy are never the sight cell.
static func _case_sight_filters(res: Dictionary) -> void:
	var crew: Array[MercenaryData] = [_merc("Shooter"), _merc("Mate")]
	_armed(crew[0], true)
	var foe := _monster(1)
	var other := _monster(1)
	foe.stats["pace"] = 2
	var st := BattleState.create(crew, [foe, other] as Array[Monster], null)
	st.battlefield = _screen_field()
	var merc: Battler = crew[0]
	st.set_pos3(merc, Vector3i(6, 4, 0))
	st.set_pos3(crew[1], Vector3i(1, 22, 0))
	st.set_pos3(foe, Vector3i(16, 4, 0))
	st.set_pos3(other, Vector3i(22, 1, 0))
	st.start_of_turn(merc)
	merc.current_ap = 8
	merc.excess_ap = 0
	ReachCache.clear_caches()
	MoverRouting.set_mover_doors(merc, st)
	var shot := MovementDecider.blind_shot_range(merc, foe, st)
	var first: Vector3i = PathTargeter.best_sight_cell(merc, foe, st, shot)["cell"]
	st.move_goals[crew[1]] = first
	var shared: Vector3i = PathTargeter.best_sight_cell(merc, foe, st, shot)["cell"]
	st.move_goals.erase(crew[1])
	TestFixtures.check(res, "a cell an ally already heads for is not taken as the sight cell",
		first != PathTargeter.NO_CELL and shared != PathTargeter.NO_CELL and shared != first,
		"first %s shared %s" % [str(first), str(shared)])
	var beside := PathTargeter.NO_CELL
	for d: Vector2i in PathCost.DIRS8:
		var n := Vector3i(first.x + d.x, first.y + d.y, 0)
		if n.x < 0 or n.y < 0 or n.x >= DIM or n.y >= DIM or n == st.pos3(merc):
			continue
		if not st.battlefield.get_obs(Vector2i(n.x, n.y), 0).is_empty():
			continue
		beside = n
		break
	st.set_pos3(other, beside)
	ReachCache.clear_caches()
	MoverRouting.set_mover_doors(merc, st)
	var crowded: Vector3i = PathTargeter.best_sight_cell(merc, foe, st, shot)["cell"]
	TestFixtures.check(res, "a cell beside a second enemy is not taken as the sight cell",
		beside != PathTargeter.NO_CELL and crowded != PathTargeter.NO_CELL and crowded != first
		and st.distance_from(crowded, 0, other) > 1,
		"first %s other %s pick %s" % [str(first), str(beside), str(crowded)])


#The goal picker never walks to a sight cell; only a Move Close planned by plan_moves does.
static func _case_sight_scope(res: Dictionary) -> void:
	var duel := _blind_duel()
	var st: BattleState = duel["state"]
	var merc: Battler = duel["merc"]
	var foe: Battler = duel["foe"]
	var plain := _approach_goal(merc, foe, st)
	st.move_goals.erase(merc)
	var close_goal: Vector3i = MoveGoal.compute_move_position(merc, foe, "Move Close", st)
	st.move_goals.erase(merc)
	var move_goal: Vector3i = MoveGoal.compute_move_position(merc, foe, "Move", st)
	TestFixtures.check(res, "the goal picker keeps the ring approach for a blind shooter's Move and Move Close",
		close_goal == plain and move_goal == plain,
		"close %s move %s plain %s" % [str(close_goal), str(move_goal), str(plain)])
	var walk: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move", foe)
	var none: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "", foe)
	var far: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move Far", foe)
	TestFixtures.check(res, "a plain Move, an unnamed walk and Move Far plan no sight goal",
		walk["goal_cell"] == PathTargeter.NO_CELL and none["goal_cell"] == PathTargeter.NO_CELL
		and far["goal_cell"] == PathTargeter.NO_CELL,
		"move %s none %s far %s" % [str(walk["goal_cell"]), str(none["goal_cell"]), str(far["goal_cell"])])
	var free := int(PaceBudget.turn_paces(merc, st, 0)["paces"])
	var ring := st.get_cost(merc, "Attack", _CONFIG.attack_base_ap) if st.distance_to(merc, foe) <= free + 1 else 0
	TestFixtures.check(res, "a blind shooter retreating reserves AP by the melee ring rule",
		int(far["reserve_ap"]) == ring, "reserve %d want %d" % [int(far["reserve_ap"]), ring])


#The sight goal is priced against the move target, not the nearest enemy.
static func _case_sight_move_target(res: Dictionary) -> void:
	var crew: Array[MercenaryData] = [_merc("Shooter")]
	_armed(crew[0], true)
	var foe := _monster(1)
	var near := _monster(1)
	foe.stats["pace"] = 2
	var st := BattleState.create(crew, [foe, near] as Array[Monster], null)
	st.battlefield = _screen_field()
	var merc: Battler = crew[0]
	st.set_pos3(merc, Vector3i(6, 4, 0))
	st.set_pos3(foe, Vector3i(16, 4, 0))
	st.set_pos3(near, Vector3i(3, 10, 0))
	st.start_of_turn(merc)
	merc.current_ap = 8
	merc.excess_ap = 0
	ReachCache.clear_caches()
	MoverRouting.set_mover_doors(merc, st)
	var near_seen := bool(LineOfSight.check(st, merc, near)["visible"])
	var nearest: Battler = MovementDecider.closest_enemy(merc, st.get_enemies(merc), st)
	var by_near: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move Close")
	st.move_goals.erase(merc)
	var by_target: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move Close", foe)
	var goal: Vector3i = by_target["goal_cell"]
	TestFixtures.check(res, "a Move Close prices its sight goal against the move target it walks at",
		near_seen and nearest == near and by_near["goal_cell"] == PathTargeter.NO_CELL
		and goal != PathTargeter.NO_CELL and st.move_targets.get(merc) == foe
		and bool(LineOfSight.check_from(st, goal, 0, merc.unit_size(), foe)["visible"]),
		"seen %s nearest ok %s near goal %s target goal %s" % [str(near_seen), str(nearest == near),
			str(by_near["goal_cell"]), str(goal)])


#The AP fallback walks a healthy blind shooter to its sight cell with the Attack AP left; a hurt one never.
static func _case_sight_fallback(res: Dictionary) -> void:
	var duel := _blind_duel()
	var st: BattleState = duel["state"]
	var merc: Battler = duel["merc"]
	var foe: Battler = duel["foe"]
	var none: Array[Battler] = []
	var dec: Dictionary = ActionDispatcher._fallback_spend_ap(merc, st.get_enemies(merc), none, st, false)
	var goal: Vector3i = dec.get("goal_cell", PathTargeter.NO_CELL)
	TestFixtures.check(res, "a healthy blind shooter's AP fallback Move Close carries its sight goal",
		str(dec.get("action_name", "")) == "Move Close" and goal != PathTargeter.NO_CELL,
		"decision %s" % str(dec))
	var attack_ap := st.get_cost(merc, "Attack", _CONFIG.attack_base_ap)
	if goal != PathTargeter.NO_CELL:
		var turn: Dictionary = AutoBattle.new_turn(merc, st)
		MovementArms.run_move_arm(merc, dec, st, 0, turn)
	TestFixtures.check(res, "the walk ends where the shooter sees its target with the Attack AP left",
		bool(LineOfSight.check(st, merc, foe)["visible"]) and st.spendable_ap(merc) >= attack_ap,
		"pos %s goal %s ap %d attack %d" % [str(st.pos3(merc)), str(goal), st.spendable_ap(merc), attack_ap])
	var hurt_duel := _blind_duel()
	var hst: BattleState = hurt_duel["state"]
	var hurt: Battler = hurt_duel["merc"]
	hurt.current_hp = 1
	var hdec: Dictionary = ActionDispatcher._fallback_spend_ap(hurt, hst.get_enemies(hurt), none, hst, false)
	TestFixtures.check(res, "a hurt blind shooter's AP fallback never heads for a sight cell",
		str(hdec.get("type", "")) == "move" and not hdec.has("goal_cell"), "decision %s" % str(hdec))


#A shooter that sees its target out of range moves and plans exactly as the plain approach does.
static func _case_sighted_shooter(res: Dictionary) -> void:
	var duel := _duel(TestFixtures.exterior_field(DIM), true, Vector3i(1, 12, 0), Vector3i(22, 12, 0))
	var st: BattleState = duel["state"]
	var merc: Battler = duel["merc"]
	var foe: Battler = duel["foe"]
	merc.equipped_weapon.ranged_intended_range = 5
	merc.equipped_weapon.ranged_extended_range = 8
	var seen := bool(LineOfSight.check(st, merc, foe)["visible"])
	var goal: Vector3i = MoveGoal.compute_move_position(merc, foe, "Move Close", st)
	var plain := _approach_goal(merc, foe, st)
	TestFixtures.check(res, "a shooter that sees its target keeps the plain approach goal",
		seen and goal == plain, "seen %s goal %s plain %s" % [str(seen), str(goal), str(plain)])
	var plan: Dictionary = MovementDecider.plan_moves(merc, st.get_enemies(merc), st, "Move Close")
	var free := int(PaceBudget.turn_paces(merc, st, 0)["paces"])
	var want := 0
	if st.distance_to(merc, foe) <= free + 1:
		want = st.get_cost(merc, "Attack", _CONFIG.attack_base_ap)
	TestFixtures.check(res, "a shooter that sees its target reserves AP by the melee ring rule",
		int(plan["reserve_ap"]) == want and plan["goal_cell"] == PathTargeter.NO_CELL,
		"reserve %d want %d goal %s" % [int(plan["reserve_ap"]), want, str(plan["goal_cell"])])


#A melee fighter behind the same wall keeps the plain approach goal.
static func _case_blind_melee(res: Dictionary) -> void:
	var duel := _duel(_screen_field(), false, Vector3i(6, 4, 0), Vector3i(16, 4, 0))
	var st: BattleState = duel["state"]
	var merc: Battler = duel["merc"]
	var foe: Battler = duel["foe"]
	var goal: Vector3i = MoveGoal.compute_move_position(merc, foe, "Move Close", st)
	var plain := _approach_goal(merc, foe, st)
	TestFixtures.check(res, "a blind melee fighter keeps the plain approach goal",
		goal != PathTargeter.NO_CELL and goal == plain, "goal %s plain %s" % [str(goal), str(plain)])


#One merc walking at a lair monster in an open cavern with the hunt opened; keen makes Notice near certain.
static func _hunt_walk(keen: bool) -> Dictionary:
	var crew: Array[MercenaryData] = [_merc("Scout")]
	var foe := _monster(1)
	foe.stats["level"] = 12
	foe.stats["cognition"] = 40 if keen else 0
	crew[0].stats["dexterity"] = 0 if keen else 40
	var st := BattleState.create(crew, [foe] as Array[Monster], null)
	st.battlefield = TestFixtures.cavern_room(DIM, DIM, TALL)
	st.set_pos3(crew[0], Vector3i(15, 12, 0))
	st.set_pos3(foe, Vector3i(20, 12, 0))
	MonsterHunt.on_battle_start(st)
	st.start_of_turn(crew[0])
	crew[0].current_ap = 8
	crew[0].excess_ap = 0
	ReachCache.clear_caches()
	MoverRouting.set_mover_doors(crew[0], st)
	var lines := MovementExecutor.execute_move(crew[0], "Move Close", foe, st, null, 0, -1, false,
		st.get_enemies(crew[0]), Vector3i(19, 12, 0))
	return {"state": st, "merc": crew[0], "foe": foe, "lines": lines}


static func _case_hunt_spot_stop(res: Dictionary) -> void:
	var walk: Dictionary = {}
	for i: int in range(20):
		walk = _hunt_walk(true)
		if not MonsterHunt.is_unspotted(walk["state"]):
			break
	var st: BattleState = walk["state"]
	var merc: Battler = walk["merc"]
	var foe: Battler = walk["foe"]
	var dist: int = st.distance_from(st.pos3(merc), 0, foe)
	var r: int = MonsterHunt.radius(foe)
	TestFixtures.check(res, "a merc spotted mid-walk stops on the first cell inside the Notice radius",
		MonsterHunt.is_active(st) and not MonsterHunt.is_unspotted(st) and dist == r
		and TestFixtures.has_line(walk["lines"], "notices"),
		"pos %s dist %d radius %d" % [str(st.pos3(merc)), dist, r])
	TestFixtures.check(res, "a merc spotted mid-walk keeps AP to decide again",
		st.spendable_ap(merc) > 0, "ap %d" % st.spendable_ap(merc))


static func _case_hunt_unseen_walk(res: Dictionary) -> void:
	var walk: Dictionary = _hunt_walk(false)
	var st: BattleState = walk["state"]
	var merc: Battler = walk["merc"]
	var foe: Battler = walk["foe"]
	var dist: int = st.distance_from(st.pos3(merc), 0, foe)
	TestFixtures.check(res, "an unseen merc walks on past the Notice radius",
		MonsterHunt.is_unspotted(st) and dist < MonsterHunt.radius(foe),
		"pos %s dist %d" % [str(st.pos3(merc)), dist])


#{"state", "beast", "boxed", "open"}: a beast at (12,12), a merc walled in at (8,12) and a merc in the open at (19,12).
static func _boxed_scene(beast_at: Vector3i = Vector3i(12, 12, 0)) -> Dictionary:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for d: Vector2i in PathCost.DIRS8:
		TestFixtures.put(f, Vector3i(8 + d.x, 12 + d.y, 0), {"cell_type": "wall", "height": TALL})
	f.los_version += 1
	f.bump_path_version()
	var crew: Array[MercenaryData] = [_merc("Boxed"), _merc("Open")]
	var beast := _monster(1)
	var st := BattleState.create(crew, [beast] as Array[Monster], null)
	st.battlefield = f
	st.set_pos3(crew[0], Vector3i(8, 12, 0))
	st.set_pos3(crew[1], Vector3i(19, 12, 0))
	st.set_pos3(beast, beast_at)
	st.start_of_turn(beast)
	beast.current_ap = 8
	beast.excess_ap = 0
	ReachCache.clear_caches()
	MoverRouting.set_mover_doors(beast, st)
	return {"state": st, "beast": beast, "boxed": crew[0], "open": crew[1]}


#The AP fallback passes over a nearer enemy it cannot reach and closes on one it can, never on its own cell.
static func _case_fallback_reachable(res: Dictionary) -> void:
	var scene := _boxed_scene()
	var st: BattleState = scene["state"]
	var beast: Battler = scene["beast"]
	var none: Array[Battler] = []
	var dec: Dictionary = ActionDispatcher._fallback_spend_ap(beast, st.get_enemies(beast), none, st, false)
	var goal: Vector3i = dec.get("goal_cell", PathTargeter.NO_CELL)
	TestFixtures.check(res, "the AP fallback closes on the reachable merc, not the nearer walled-in one",
		str(dec.get("type", "")) == "move" and dec.get("target") == scene["open"] and goal != st.pos3(beast),
		"decision %s" % str(dec))


#A beast with a reachable merc ends its turn beside it or with too little AP left to walk.
static func _case_fallback_no_bank(res: Dictionary) -> void:
	var scene := _boxed_scene()
	var st: BattleState = scene["state"]
	var beast: Battler = scene["beast"]
	var open: Battler = scene["open"]
	var none: Array[Battler] = []
	var before: int = st.distance_to(beast, open)
	for _slot: int in range(6):
		var dec: Dictionary = ActionDispatcher._fallback_spend_ap(beast, st.get_enemies(beast), none, st, false)
		if str(dec.get("type", "")) != "move":
			break
		MovementArms.run_move_arm(beast, dec, st, 0, AutoBattle.new_turn(beast, st))
	var after: int = st.distance_to(beast, open)
	var walk_ap: int = st.move_cost(beast, "Move Close", _CONFIG.move_base_ap)
	TestFixtures.check(res, "a beast with a reachable merc never holds with walk AP banked",
		after < before and (after <= 1 or not st.can_afford(beast, walk_ap)),
		"dist %d -> %d ap %d walk %d" % [before, after, st.spendable_ap(beast), walk_ap])


#A beast against a wall whose only enemy is walled in holds rather than plan a walk to its own cell.
static func _case_fallback_boxed_hold(res: Dictionary) -> void:
	var scene := _boxed_scene(Vector3i(10, 12, 0))
	var st: BattleState = scene["state"]
	var beast: Battler = scene["beast"]
	var boxed: Battler = scene["boxed"]
	var only: Array[Battler] = [boxed]
	var none: Array[Battler] = []
	var dec: Dictionary = ActionDispatcher._fallback_spend_ap(beast, only, none, st, false)
	TestFixtures.check(res, "a beast with no reachable enemy holds instead of walking to its own cell",
		str(dec.get("type", "")) == "none", "decision %s" % str(dec))


#A natural-weapon beast leaves a dropped dagger at its feet; one rolled with weapon gear picks it up.
static func _case_creature_pickup(res: Dictionary) -> void:
	var got: Array[String] = []
	for geared: bool in [false, true]:
		var crew: Array[MercenaryData] = [_merc("Near")]
		var beast := _monster(1)
		beast.gear_melee = DataManager.fight_weapon if geared else null
		beast.equipped_weapon = DataManager.fight_weapon
		var st := BattleState.create(crew, [beast] as Array[Monster], null)
		st.battlefield = TestFixtures.exterior_field(DIM)
		st.set_pos3(crew[0], Vector3i(14, 12, 0))
		st.set_pos3(beast, Vector3i(12, 12, 0))
		st.start_of_turn(beast)
		beast.current_ap = 8
		beast.excess_ap = 0
		ReachCache.clear_caches()
		DroppedItemStore.push(st, Vector2i(12, 12), 0, TestFixtures.weapon("Dagger"), 0, "")
		var pick: Dictionary = PickupDecision.decide_pickup_action(beast, st.get_enemies(beast), st,
			_CONFIG.attack_base_ap, _CONFIG.move_base_ap)
		got.append(str(pick.get("type", "")))
	TestFixtures.check(res, "a natural-weapon beast skips a dagger it cannot use", got[0] == "none", "types %s" % str(got))
	TestFixtures.check(res, "a beast with weapon gear picks up the dagger at its feet", got[1] == "pickup",
		"types %s" % str(got))


#Pickup scan of the boxed scene with one dagger at cell; the beast carries weapon gear.
static func _scan_with_dagger(cell: Vector2i) -> Dictionary:
	var scene := _boxed_scene()
	var st: BattleState = scene["state"]
	var beast: Battler = scene["beast"]
	beast.gear_melee = DataManager.fight_weapon
	beast.equipped_weapon = DataManager.fight_weapon
	DroppedItemStore.push(st, cell, 0, TestFixtures.weapon("Dagger"), 0, "")
	var enemies := st.get_enemies(beast)
	var gates := PickupDecision._pickup_gates(beast, enemies, st, _CONFIG.attack_base_ap, false, false)
	return PickupDecision._pickup_scan(beast, enemies, st, st.get_position(beast), 10, true, gates)


#The pickup scan passes over a dagger behind walls and takes one the beast can walk to.
static func _case_pickup_scan_reachable(res: Dictionary) -> void:
	var walled := _scan_with_dagger(Vector2i(8, 12))
	var open := _scan_with_dagger(Vector2i(15, 14))
	TestFixtures.check(res, "the pickup scan skips a dagger the beast cannot walk to",
		(walled["entry"] as Dictionary).is_empty(), "walled pick %s" % str(walled["pos"]))
	TestFixtures.check(res, "the pickup scan takes a dagger the beast can walk to",
		(open["pos"] as Vector2i) == Vector2i(15, 14), "open pick %s" % str(open["pos"]))


#A refused walk to a weapon cell blacklists the cell and leaves other walks open for the turn.
static func _case_pickup_walk_refused_keeps_turn(res: Dictionary) -> void:
	var scene := _boxed_scene()
	var st: BattleState = scene["state"]
	var beast: Battler = scene["beast"]
	var turn := AutoBattle.new_turn(beast, st)
	var dec: Dictionary = {"type": "move_to_weapon", "weapon_pos": Vector2i(8, 12)}
	var lines := MovementArms.run_move_to_cell_arm(beast, dec, st, 0, turn, "weapon_pos", true)
	var listed: Vector2i = beast.active_states.get("blocked_pickup_pos", Vector2i(-1, -1)) as Vector2i
	TestFixtures.check(res, "a refused weapon walk blacklists the cell and leaves the turn free to move",
		lines.is_empty() and listed == Vector2i(8, 12) and not bool(turn["movement_blocked"]),
		"lines %d listed %s blocked %s" % [lines.size(), str(listed), str(turn["movement_blocked"])])


#Two refused weapon walks in one turn block movement, so the slot loop ends instead of alternating the two cells.
static func _case_second_pickup_refusal_blocks(res: Dictionary) -> void:
	var scene := _boxed_scene()
	var st: BattleState = scene["state"]
	var beast: Battler = scene["beast"]
	var turn := AutoBattle.new_turn(beast, st)
	var cells: Array[Vector2i] = [Vector2i(8, 12), Vector2i(8, 13), Vector2i(8, 12), Vector2i(8, 13)]
	var tries := 0
	for cell: Vector2i in cells:
		if bool(turn["movement_blocked"]):
			break
		tries += 1
		MovementArms.run_move_to_cell_arm(beast, {"weapon_pos": cell}, st, 0, turn, "weapon_pos", true)
	TestFixtures.check(res, "a second refused weapon walk in one turn blocks movement and ends the walk attempts",
		bool(turn["movement_blocked"]) and tries == 2, "tries %d blocked %s" % [tries, str(turn["movement_blocked"])])


#A walk that takes no step and spends no AP leaves the next Move at its old price.
static func _case_failed_walk_no_escalation(res: Dictionary) -> void:
	var scene := _boxed_scene(Vector3i(10, 12, 0))
	var st: BattleState = scene["state"]
	var beast: Battler = scene["beast"]
	var turn := AutoBattle.new_turn(beast, st)
	var ap_before := beast.current_ap + beast.excess_ap
	var cost_before := st.move_cost(beast, "Move Close", _CONFIG.move_base_ap)
	var dec: Dictionary = {"type": "move", "action_name": "Move Close", "target": scene["boxed"]}
	var lines := MovementArms.run_move_arm(beast, dec, st, 0, turn)
	var ap_after := beast.current_ap + beast.excess_ap
	var cost_after := st.move_cost(beast, "Move Close", _CONFIG.move_base_ap)
	TestFixtures.check(res, "a failed walk with no AP spent does not raise the next Move cost",
		lines.is_empty() and ap_after == ap_before and cost_after == cost_before,
		"lines %d ap %d -> %d cost %d -> %d" % [lines.size(), ap_before, ap_after, cost_before, cost_after])


#A cached route already walked to its end gives a fresh path with a step to take, never a zero-step route.
static func _case_spent_route_no_jump(res: Dictionary) -> void:
	var scene := _boxed_scene()
	var st: BattleState = scene["state"]
	var beast: Battler = scene["beast"]
	var here := st.pos3(beast)
	var goal := Vector3i(18, 12, 0)
	var spent: Array[Vector3i] = [Vector3i(11, 12, 0), here]
	MovePathSelect._turn_path_cache[beast] = {"goal": goal, "path": spent, "idx": 0}
	var sp: Dictionary = MovePathSelect._select_path(beast, st, st.battlefield, scene["open"], here, goal, goal,
		{}, false, st.ally_passable_3d(beast), beast.fall_tolerance(), false, false, 0, 1, 0, {})
	MovePathSelect.forget_turn_path(beast)
	var path: Array[Vector3i] = sp["path"] as Array[Vector3i]
	var start: int = sp["start_idx"] as int
	TestFixtures.check(res, "a walk on a spent cached route plans a path with a step past the mover's cell",
		not (sp["blocked"] as bool) and path.size() > start + 1 and path[start] == here,
		"path %s start %d" % [str(path), start])
