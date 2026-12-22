class_name HoldbackCoreTests

#What the party knows about an unseen aware enemy and how cells score against its predicted path: the cell sight
#wrapper, the hunt spot cell, sightings, the threat gate, sight runs, hold urgency and the scoring time budget.
#A battler cut off from every enemy breaks the obstacle that stands between them.
#Run: godot --headless --path . -- --holdback-tests

const MERC_LEVEL: int = 5
const WALL_H: float = 20.0
const RAIL_H: float = 4.0
const BUDGET_MSEC: float = 30.0
const BUDGET_FIELDS: int = 3
const BREACH_AT := Vector2i(5, 5)
const BREACH_FOE := Vector2i(15, 5)
const BREACH_HP: int = 30


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	seed(23)
	_case_los_cell_to_cell_matches_check(res)
	_case_spot_stores_cell(res)
	_case_sightings_written_on_sight(res)
	_case_threat_off_when_seen(res)
	_case_threat_off_without_known_cell(res)
	_case_threat_on_after_spot(res)
	_case_sight_run_straight(res)
	_case_sight_run_bend(res)
	_case_sight_run_size(res)
	_case_urgency_formula(res)
	_case_no_sight_reaction(res)
	_case_performance_budget(res)
	_case_breach_picks_block_toward_enemy(res)
	_case_breach_waits_for_cut_off_turns(res)
	_case_breach_strike_spends_ap(res)
	_case_breach_over_hold(res)
	_case_rooted_not_closing(res)
	_case_stale_sighting_not_closing(res)
	_case_stalemate_attack_keys(res)
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, "HOLDBACK CORE")


static func _bow(intended: int) -> WeaponData:
	var w := WeaponData.new()
	w.item_name = "Bow (test)"
	w.weapon_type = "Bow"
	w.is_ranged = true
	w.ranged_intended_range = intended
	w.ranged_extended_range = intended * 2
	return w


static func _monster() -> Monster:
	return TestFixtures.monster("Hold Wolf", 6)


#A state with mercs on side A and foes on side B, everyone placed on the ground floor.
static func _state(field: BattlefieldArea, mercs: Array[MercenaryData], foes: Array, merc_cells: Array,
		foe_cells: Array) -> BattleState:
	var st := BattleState.create(mercs, foes, field)
	for i: int in range(mercs.size()):
		TestFixtures.place(st, mercs[i], merc_cells[i] as Vector2i)
	for i: int in range(foes.size()):
		TestFixtures.place(st, foes[i] as Battler, foe_cells[i] as Vector2i)
	return st


#A hunt opened and then spotted by the first merc; the hunted monster is awake.
static func _spotted(st: BattleState) -> void:
	MonsterHunt.on_battle_start(st)
	MonsterHunt.spot(st, (st.teams[0] as Array)[0], [] as Array[String], "test")


static func _wall_line(f: BattlefieldArea, x: int, y_from: int, y_to: int, h: float) -> void:
	for y: int in range(y_from, y_to + 1):
		TestFixtures.put(f, Vector3i(x, y, 0), {"cell_type": "wall", "height": h})
	f.los_version += 1
	f.bump_path_version()


#A cavern with every listed cell open at clear height and every other cell rock.
static func _tunnel(w: int, l: int, cells: Array[Vector2i], clear: float) -> BattlefieldArea:
	var ceilings: Dictionary = {}
	for c: Vector2i in cells:
		ceilings[c] = clear
	return TestFixtures.cavern_field(w, l, ceilings)


static func _threat(enemy: Battler, route: Array[Vector3i]) -> Dictionary:
	return {"enemy": enemy, "known_cell": route[0], "path": route, "eta": 1.0, "hold_since": 0, "hold_eta": 1.0}


static func _case_los_cell_to_cell_matches_check(res: Dictionary) -> void:
	var f := TestFixtures.exterior_field()
	_wall_line(f, 8, 4, 12, 4.0)
	TestFixtures.put(f, Vector3i(14, 6, 0), {"cell_type": "fence", "height": 0.75})
	TestFixtures.put(f, Vector3i(15, 15, 0), {"cell_type": "wall", "height": 2.0})
	var team: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var st := TestFixtures.field_state(f, team)
	var viewer: Battler = team[0]
	var target: Battler = team[1]
	var r := TestFixtures.rng(41)
	var bad: Array[String] = []
	for i: int in range(20):
		var from := Vector3i(r.randi_range(0, 23), r.randi_range(0, 23), 0)
		var to := Vector3i(r.randi_range(0, 23), r.randi_range(0, 23), 0)
		TestFixtures.place(st, target, Vector2i(to.x, to.y))
		var a: Dictionary = LineOfSight.cell_to_cell(st, from, 0, viewer.unit_size(), to, st.body_height(target),
			target.unit_size())
		var b: Dictionary = LineOfSight.check_from(st, from, 0, viewer.unit_size(), target)
		if bool(a["visible"]) != bool(b["visible"]) or str(a["cover"]) != str(b["cover"]):
			bad.append("%s->%s" % [from, to])
	TestFixtures.check(res, "cell to cell sight matches the sight check for a merc-sized body",
		bad.is_empty(), TestFixtures.detail(bad, 20, "pairs"))


static func _case_spot_stores_cell(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var wolf := _monster()
	var st := _state(TestFixtures.exterior_field(), mercs, [wolf], [Vector2i(2, 2), Vector2i(3, 2)], [Vector2i(18, 18)])
	_spotted(st)
	TestFixtures.check(res, "a spot by a merc stores the watching monster and its cell",
		st.hunt.get("spot_cell") == Vector3i(18, 18, 0) and st.hunt.get("spot_monster") == wolf,
		"cell %s" % str(st.hunt.get("spot_cell")))
	var mercs_b: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var st_b := _state(TestFixtures.exterior_field(), mercs_b, [_monster()], [Vector2i(2, 2), Vector2i(3, 2)],
		[Vector2i(18, 18)])
	MonsterHunt.on_battle_start(st_b)
	MonsterHunt.spot(st_b, null, [] as Array[String], "test")
	TestFixtures.check(res, "a spot with no watcher stores the lair centre",
		st_b.hunt.get("spot_cell") == st_b.hunt.get("lair_center") and st_b.hunt.get("spot_monster") == null,
		"cell %s lair %s" % [str(st_b.hunt.get("spot_cell")), str(st_b.hunt.get("lair_center"))])


static func _case_sightings_written_on_sight(res: Dictionary) -> void:
	var f := TestFixtures.exterior_field()
	_wall_line(f, 6, 14, 22, WALL_H)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var foes: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var st := _state(f, mercs, foes, [Vector2i(2, 18)], [Vector2i(10, 2), Vector2i(10, 18)])
	var merc: Battler = mercs[0]
	var seen: Battler = foes[0]
	var hidden: Battler = foes[1]
	st.round_number = 1
	UnseenThreat.note_sightings(merc, st.get_enemies(merc), st)
	var first: Dictionary = st.sightings.get(seen, {}) as Dictionary
	TestFixtures.check(res, "a visible enemy writes its cell and round with no previous cell",
		not first.is_empty() and first["cell"] == Vector3i(10, 2, 0) and int(first["round"]) == 1
		and first["prev_cell"] == UnseenThreat.NO_CELL, str(first))
	TestFixtures.check(res, "an enemy behind a wall writes no sighting", not st.sightings.has(hidden))
	st.round_number = 2
	TestFixtures.place(st, seen, Vector2i(8, 4))
	UnseenThreat.note_sightings(merc, st.get_enemies(merc), st)
	var second: Dictionary = st.sightings.get(seen, {}) as Dictionary
	TestFixtures.check(res, "a sighting on a later turn shifts the old cell to the previous cell",
		second["cell"] == Vector3i(8, 4, 0) and second["prev_cell"] == Vector3i(10, 2, 0)
		and int(second["prev_round"]) == 1 and int(second["round"]) == 2, str(second))


static func _case_threat_off_when_seen(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var st := _state(TestFixtures.exterior_field(), mercs, [_monster()], [Vector2i(2, 2), Vector2i(3, 2)],
		[Vector2i(18, 18)])
	_spotted(st)
	var list: Array[Dictionary] = UnseenThreat.threats(mercs[1], st)
	TestFixtures.check(res, "an aware enemy the party sees is no unseen threat", list.is_empty(),
		"%d threats" % list.size())


static func _case_threat_off_without_known_cell(res: Dictionary) -> void:
	var f := TestFixtures.exterior_field()
	_wall_line(f, 10, 0, 23, WALL_H)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var foes: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var st := _state(f, mercs, foes, [Vector2i(2, 2), Vector2i(3, 2)], [Vector2i(18, 18)])
	st.round_number = 1
	var list: Array[Dictionary] = UnseenThreat.threats(mercs[0], st)
	TestFixtures.check(res, "an enemy the party never sighted, outside a hunt, is no threat", list.is_empty(),
		"%d threats" % list.size())


static func _case_threat_on_after_spot(res: Dictionary) -> void:
	var f := TestFixtures.exterior_field()
	_wall_line(f, 10, 0, 19, WALL_H)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var wolf := _monster()
	var st := _state(f, mercs, [wolf], [Vector2i(2, 2), Vector2i(3, 2)], [Vector2i(18, 4)])
	_spotted(st)
	TestFixtures.place(st, wolf, Vector2i(14, 8))
	var known: Vector3i = UnseenThreat.known_cell(wolf, st)
	var route: Array = UnseenThreat.path(wolf, st).get("path", [])
	var ok: bool = known == Vector3i(18, 4, 0) and not route.is_empty() and route[0] == Vector3i(18, 4, 0) \
		and known != st.pos3(wolf)
	var why: String = "known %s path start %s" % [str(known), str(route[0]) if not route.is_empty() else "none"]
	TestFixtures.check(res, "a spotted hunt with the monster out of sight plans from the spot cell, never its true cell",
		ok, why)


static func _case_sight_run_straight(res: Dictionary) -> void:
	var cells: Array[Vector2i] = []
	for x: int in range(1, 29):
		cells.append(Vector2i(x, 1))
	var f := _tunnel(30, 3, cells, 10.0)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var foes: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var st := _state(f, mercs, foes, [Vector2i(1, 1)], [Vector2i(21, 1)])
	var merc: Battler = mercs[0]
	var foe: Battler = foes[0]
	merc.equipped_weapon = _bow(15)
	foe.equipped_weapon = null
	foe.stats["pace"] = 3
	var route: Array[Vector3i] = []
	for x: int in range(21, 0, -1):
		route.append(Vector3i(x, 1, 0))
	var ring: int = HoldbackScore.danger_ring(foe)
	var want: int = 0
	for i: int in range(0, route.size(), HoldbackScore.SAMPLE_STEP):
		var d: int = route[i].x - 1
		if d <= 15 and d > ring:
			want += HoldbackScore.SAMPLE_STEP
	var got: int = HoldbackScore.sight_run(Vector3i(1, 1, 0), 0, merc, _threat(foe, route), st)
	TestFixtures.check(res, "a straight corridor counts every sampled path pace inside the band and beyond the reach ring",
		got == want and got > 0 and got < route.size(), "run %d want %d ring %d" % [got, want, ring])


static func _case_sight_run_bend(res: Dictionary) -> void:
	var cells: Array[Vector2i] = []
	for x: int in range(1, 13):
		cells.append(Vector2i(x, 1))
	for y: int in range(2, 15):
		cells.append(Vector2i(12, y))
	var f := _tunnel(14, 16, cells, 10.0)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var foes: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var st := _state(f, mercs, foes, [Vector2i(2, 1)], [Vector2i(12, 14)])
	var merc: Battler = mercs[0]
	var foe: Battler = foes[0]
	merc.equipped_weapon = _bow(15)
	foe.equipped_weapon = null
	foe.stats["pace"] = 3
	var route: Array[Vector3i] = []
	for y: int in range(14, 1, -1):
		route.append(Vector3i(12, y, 0))
	for x: int in range(12, 1, -1):
		route.append(Vector3i(x, 1, 0))
	var threat := _threat(foe, route)
	var leg_seen: int = 0
	for y: int in range(2, 15):
		if bool(LineOfSight.cell_to_cell(st, Vector3i(2, 1, 0), 0, merc.unit_size(), Vector3i(12, y, 0), 0,
				foe.unit_size()).get("visible", false)):
			leg_seen += 1
	var inner: int = HoldbackScore.sight_run(Vector3i(2, 1, 0), 0, merc, threat, st)
	var mouth: int = HoldbackScore.sight_run(Vector3i(12, 1, 0), 0, merc, threat, st)
	TestFixtures.check(res, "an L tunnel hides the far leg from the inner leg, so the run stops at the bend",
		leg_seen == 0, "%d far-leg cells seen" % leg_seen)
	TestFixtures.check(res, "the bend-mouth cell watches a longer run than an inner leg cell", mouth > inner,
		"mouth %d inner %d" % [mouth, inner])


static func _case_sight_run_size(res: Dictionary) -> void:
	var f := TestFixtures.cavern_room(20, 12, 12.0)
	for x: int in range(1, 19):
		TestFixtures.put(f, Vector3i(x, 3, 0), {"cell_type": "wall", "height": RAIL_H})
	f.los_version += 1
	f.bump_path_version()
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var foes: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var st := _state(f, mercs, foes, [Vector2i(10, 9)], [Vector2i(17, 2), Vector2i(17, 1)])
	var merc: Battler = mercs[0]
	merc.equipped_weapon = _bow(15)
	merc.stats["size"] = 3
	var route: Array[Vector3i] = []
	for x: int in range(17, 1, -1):
		route.append(Vector3i(x, 2, 0))
	var runs: Array[int] = []
	for i: int in range(2):
		var foe: Battler = foes[i]
		foe.equipped_weapon = null
		foe.stats["pace"] = 1
		foe.stats["size"] = 16 if i == 0 else 3
		runs.append(HoldbackScore.sight_run(Vector3i(10, 9, 0), 0, merc, _threat(foe, route), st))
	TestFixtures.check(res, "a size 16 enemy under a low roof shows over a rail a size 3 enemy hides behind",
		runs[0] > runs[1], "size 16 run %d, size 3 run %d" % [runs[0], runs[1]])


static func _case_urgency_formula(res: Dictionary) -> void:
	var a: float = HoldbackScore.urgency(1.0, 2.0)
	var b: float = HoldbackScore.urgency(2.0, 2.0)
	var c: float = HoldbackScore.urgency(4.0, 2.0)
	TestFixtures.check(res, "with a predicted arrival of 2 rounds urgency is 0.28, 0.49 and 0.74 after 1, 2 and 4 rounds",
		TestFixtures.near(a, 0.28, 0.01) and TestFixtures.near(b, 0.49, 0.01) and TestFixtures.near(c, 0.74, 0.01),
		"%.3f %.3f %.3f" % [a, b, c])


static func _case_no_sight_reaction(res: Dictionary) -> void:
	var want: Array[String] = ["enemy_leaves_melee_range", "merc_falls", "takes_damage", "ally_takes_damage",
		"enemy_enters_reach", "turn_start"]
	TestFixtures.check(res, "no reaction trigger fires on first sight of an enemy", ActionTokens.TRIGGERS == want,
		", ".join(ActionTokens.TRIGGERS))


static func _case_performance_budget(res: Dictionary) -> void:
	var timed: Array[String] = []
	var worst: float = 0.0
	for f: BattlefieldArea in TestFixtures.seeded_caverns(BUDGET_FIELDS):
		var open: Array[Vector2i] = []
		for key: Variant in CavernGenerator.open_cells(f).keys():
			open.append(key as Vector2i)
		if open.size() < 5:
			continue
		var near_a: Array[Vector2i] = open.duplicate()
		near_a.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.distance_squared_to(f.spawn_center_a) < b.distance_squared_to(f.spawn_center_a))
		var near_b: Array[Vector2i] = open.duplicate()
		near_b.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.distance_squared_to(f.spawn_center_b) < b.distance_squared_to(f.spawn_center_b))
		var mercs: Array[MercenaryData] = TestFixtures.generated_team(4, MERC_LEVEL)
		var st := _state(f, mercs, [_monster()], [near_a[0], near_a[1], near_a[2], near_a[3]], [near_b[0]])
		for m: MercenaryData in mercs:
			m.equipped_weapon = _bow(20)
		_spotted(st)
		st.round_number = 1
		var foe: Battler = (st.teams[1] as Array)[0]
		var far: Vector2i = near_a[near_a.size() - 1]
		st.sightings[foe] = {"cell": st.pos3(foe), "round": 1, "prev_cell": Vector3i(far.x, far.y, 0), "prev_round": 0}
		if UnseenThreat.threats(mercs[0], st).is_empty():
			continue
		#The move planner builds each merc's reach map on its turn, so the timing covers the scoring and its sight
		#checks from a cold sight cache.
		for m: MercenaryData in mercs:
			ReachCache.reachable_for(m, st)
		st.los_cache.clear()
		var t0: int = Time.get_ticks_usec()
		for m: MercenaryData in mercs:
			HoldbackScore.best_watch(m, st)
		var msec: float = float(Time.get_ticks_usec() - t0) / 1000.0
		worst = maxf(worst, msec)
		timed.append("%.1f" % msec)
	TestFixtures.check(res, "one round of watch cells for four mercs on a cavern field stays inside the time budget",
		not timed.is_empty() and worst < BUDGET_MSEC, "ms per field: %s" % ", ".join(timed))


#A merc at BREACH_AT with the enemy east of it and a rubble block on block_at.
static func _breach_scene(block_at: Vector2i) -> Dictionary:
	var f := TestFixtures.exterior_field()
	var data: ObstacleData = DataManager.obstacles_by_name.get(CaveInSystem.RUBBLE_NAME) as ObstacleData
	if data == null or data.health == 0:
		data = ObstacleData.new()
		data.obstacle_name = "Rubble (test)"
		data.health = BREACH_HP
	var obs: Dictionary = TestFixtures.put(f, Vector3i(block_at.x, block_at.y, 0), {"cell_type": "terrain", "size": 1,
		"data": data, "rubble": true, "cubes": [BREACH_HP], "current_hp": BREACH_HP, "hp_max": BREACH_HP, "height": 1.0})
	f.los_version += 1
	f.bump_path_version()
	var merc := TestFixtures.fixed_merc("Digger", {"action_points": 6, "melee_accuracy": 70.0})
	var mercs: Array[MercenaryData] = [merc]
	var foe: Monster = _monster()
	var st := _state(f, mercs, [foe], [BREACH_AT], [BREACH_FOE])
	st.round_number = 1
	st.start_of_turn(merc)
	return {"state": st, "merc": merc, "foe": foe, "obs": obs}


static func _case_breach_picks_block_toward_enemy(res: Dictionary) -> void:
	var ahead := _breach_scene(BREACH_AT + Vector2i(1, 0))
	var st: BattleState = ahead["state"]
	var picked: Dictionary = AutoBattle.breach_obstacle(st, BREACH_AT, 0, BREACH_FOE)
	TestFixtures.check(res, "breach_block_ahead", picked == ahead["obs"],
		"the block between the merc and the enemy is the one struck: %s" % str(picked.get("pos")))
	var behind := _breach_scene(BREACH_AT - Vector2i(1, 0))
	var none: Dictionary = AutoBattle.breach_obstacle(behind["state"] as BattleState, BREACH_AT, 0, BREACH_FOE)
	TestFixtures.check(res, "breach_block_behind", none.is_empty(),
		"a block on the far side from the enemy is left alone: %s" % str(none.get("pos")))


static func _case_breach_waits_for_cut_off_turns(res: Dictionary) -> void:
	var scene := _breach_scene(BREACH_AT + Vector2i(1, 0))
	var st: BattleState = scene["state"]
	var merc: Battler = scene["merc"]
	var enemies: Array[Battler] = [scene["foe"] as Battler]
	var none_valid: Array[Battler] = []
	st.no_target_turns[merc] = AutoBattle.BREACH_TURNS - 1
	var early: Dictionary = AutoBattle.breach_decision(merc, enemies, none_valid, st)
	TestFixtures.check(res, "breach_waits", early.is_empty(),
		"one turn short of the cut-off streak the merc does not strike: %s" % str(early))
	st.no_target_turns[merc] = AutoBattle.BREACH_TURNS
	var cut_off: Dictionary = AutoBattle.breach_decision(merc, enemies, none_valid, st)
	TestFixtures.check(res, "breach_after_streak", str(cut_off.get("type", "")) == "breach"
		and cut_off.get("obs") == scene["obs"], "after the streak the merc strikes the block: %s" % str(cut_off.get("type")))
	var seen: Dictionary = AutoBattle.breach_decision(merc, enemies, enemies, st)
	TestFixtures.check(res, "breach_not_with_target", seen.is_empty(),
		"a merc with a valid target never strikes the block: %s" % str(seen))


static func _case_breach_over_hold(res: Dictionary) -> void:
	var scene := _breach_scene(BREACH_AT + Vector2i(1, 0))
	var st: BattleState = scene["state"]
	var merc: Battler = scene["merc"]
	var enemies: Array[Battler] = [scene["foe"] as Battler]
	var none_valid: Array[Battler] = []
	st.no_target_turns[merc] = AutoBattle.BREACH_TURNS
	var watch_walk: Dictionary = {"type": "move", "action_name": "Move Close", "goal_cell": Vector3i(1, 1, 0),
		"watch": true, "target": null}
	var hold_pass: Dictionary = {"type": "pass", "action_name": "hold_watch", "target": null}
	var close: Dictionary = {"type": "move", "action_name": "Move Close", "target": scene["foe"]}
	var got: Array[String] = []
	for d: Dictionary in [watch_walk, hold_pass, close]:
		got.append(str(AutoBattle.breach_over(merc, d, enemies, none_valid, st, false).get("type", "")))
	TestFixtures.check(res, "breach_over_hold", got == ["breach", "breach", "move"],
		"a cut-off merc on a hold row strikes the block; a plain move is kept: %s" % str(got))
	st.no_target_turns[merc] = AutoBattle.BREACH_TURNS - 1
	var early: Dictionary = AutoBattle.breach_over(merc, hold_pass, enemies, none_valid, st, false)
	TestFixtures.check(res, "breach_over_hold_waits", early == hold_pass,
		"a hold row before the cut-off streak is kept: %s" % str(early.get("type")))


#A spotted hunted monster closes only while it can move; a Rooted one never does.
static func _case_rooted_not_closing(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var wolf := _monster()
	var st := _state(TestFixtures.exterior_field(), mercs, [wolf], [Vector2i(2, 2), Vector2i(3, 2)], [Vector2i(18, 18)])
	MonsterHunt.on_battle_start(st)
	TestFixtures.check(res, "an awake hunted monster closes while the party is unspotted", UnseenThreat.closing(wolf, st))
	StateCascade.apply_state(wolf, ConstStates.ROOTED, null, "", "engine:test")
	TestFixtures.check(res, "a Rooted hunted monster never closes", not UnseenThreat.closing(wolf, st))
	StateCascade.remove_state(wolf, ConstStates.ROOTED)
	MonsterHunt.spot(st, mercs[0], [] as Array[String], "test")
	TestFixtures.check(res, "after the spot a hunted monster with no nearer sighting is not closing",
		not UnseenThreat.closing(wolf, st))


#A foe seen stepping nearer and then hidden behind a wall stays a closing threat until its sighting goes stale.
static func _case_stale_sighting_not_closing(res: Dictionary) -> void:
	var f := TestFixtures.exterior_field()
	_wall_line(f, 6, 14, 22, WALL_H)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var foes: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var st := _state(f, mercs, foes, [Vector2i(2, 18)], [Vector2i(14, 18)])
	var merc: Battler = mercs[0]
	var foe: Battler = foes[0]
	st.round_number = 0
	UnseenThreat.record_sighting(foe, st)
	st.round_number = 1
	TestFixtures.place(st, foe, Vector2i(10, 18))
	UnseenThreat.record_sighting(foe, st)
	var fresh: Array[Dictionary] = UnseenThreat.threats(merc, st)
	var eta: float = float((st.threat_paths.get(foe, {}) as Dictionary).get("eta", 0.0))
	TestFixtures.check(res, "a hidden foe seen stepping nearer is a closing threat",
		fresh.size() == 1 and UnseenThreat.closing(foe, st), "threats %d eta %.2f" % [fresh.size(), eta])
	st.round_number = 1 + ceili(eta) + FleeSystem.STALL_LIMIT
	TestFixtures.check(res, "a hidden foe stays a threat until its arrival is overdue by the stall limit",
		UnseenThreat.threats(merc, st).size() == 1, "round %d eta %.2f" % [st.round_number, eta])
	st.round_number += 1
	TestFixtures.check(res, "a hidden foe with no fresh sighting past that bound is not closing",
		not UnseenThreat.closing(foe, st) and UnseenThreat.threats(merc, st).is_empty(),
		"round %d eta %.2f" % [st.round_number, eta])
	UnseenThreat.record_sighting(foe, st)
	TestFixtures.check(res, "a fresh sighting on the same cell is no nearer step and does not close",
		not UnseenThreat.closing(foe, st))


static func _case_breach_strike_spends_ap(res: Dictionary) -> void:
	var scene := _breach_scene(BREACH_AT + Vector2i(1, 0))
	var st: BattleState = scene["state"]
	var merc: Battler = scene["merc"]
	var enemies: Array[Battler] = [scene["foe"] as Battler]
	var none_valid: Array[Battler] = []
	st.no_target_turns[merc] = AutoBattle.BREACH_TURNS
	var decision: Dictionary = AutoBattle.breach_decision(merc, enemies, none_valid, st)
	var ap_before: int = st.spendable_ap(merc)
	var cost: int = AutoBattle.breach_cost(merc, st)
	var turn: Dictionary = AutoBattle.new_turn(merc, st)
	var lines: Array[String] = []
	AutoBattle._breach_hit = false
	var ran: bool = not decision.is_empty() and AutoBattle._run_slot(merc, decision, st, 0, turn, lines)
	TestFixtures.check(res, "breach_strike_runs", ran and cost > 0 and st.spendable_ap(merc) == ap_before - cost,
		"the strike runs as a slot and pays its AP: %d to %d at cost %d" % [ap_before, st.spendable_ap(merc), cost])
	TestFixtures.check(res, "breach_counts_as_attack", AutoBattle._breach_hit,
		"the strike counts as an attack for the stalemate rules")


static func _case_stalemate_attack_keys(res: Dictionary) -> void:
	var called: Dictionary = {"CalledShot": 1}
	TestFixtures.check(res, "a round with only a called shot is not a stalemate round", AutoBattle.attacked_in(called),
		"recorded %s" % str(called))
	var st: BattleState = _breach_scene(BREACH_AT + Vector2i(1, 0))["state"]
	AutoBattle._no_attack_rounds = AutoBattle.NO_TARGET_ROUNDS - 1
	AutoBattle._no_target_rounds = AutoBattle.NO_TARGET_ROUNDS - 1
	var ended: bool = AutoBattle.no_target_tick(st, AutoBattle.attacked_in(called))
	TestFixtures.check(res, "a called shot resets the no-attack counters",
		not ended and AutoBattle._no_attack_rounds == 0 and AutoBattle._no_target_rounds == 0,
		"ended %s rounds %d" % [str(ended), AutoBattle._no_attack_rounds])
	var idle: Dictionary = {}
	TestFixtures.check(res, "a round with no attack, no dig and no move still counts as idle",
		idle.is_empty() and not AutoBattle.attacked_in(idle))
	TestFixtures.check(res, "a move alone is no attack", not AutoBattle.attacked_in({"Move": 1}))
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = 0
