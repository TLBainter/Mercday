class_name HuntTests

#The monster hunt opening: hidden party, sleep rolls by hour, wake and Surprised on damage or attack, round end
#clearing, the held stalemate, the unaware monster's lair turns, Notice contests and the blind lair goal.
#Run: godot --headless --path . -- --hunt-tests

const MERC_LEVEL: int = 5
const ROLLS: int = 1000
const TOLERANCE: float = 5.0


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	seed(11)
	_case_bands(res)
	_case_opening(res)
	_case_sleep_none(res)
	_case_sleep_rates(res)
	_case_damage_wake(res)
	_case_round_end(res)
	_case_attack_spot(res)
	_case_null_attacker(res)
	_case_dying_hit(res)
	_case_off(res)
	_case_stalemate(res)
	_case_radius(res)
	_case_sleep_flaws(res)
	_case_group_value(res)
	_case_group_once(res)
	_case_lair_center(res)
	_case_wander(res)
	_case_bedtime(res)
	_case_notice_range(res)
	_case_notice_spot(res)
	_case_notice_end(res)
	_case_blind_goal(res)
	_case_shove_spot(res)
	_case_disguised_spot(res)
	_case_blind_once(res)
	_case_hidden_target(res)
	_case_sleeper_target(res)
	_case_sight_flaws(res)
	_case_sense_flaws(res)
	_case_flaw_stack(res)
	_case_walk_cell(res)
	_case_flaw_text(res)
	_case_blind_spots(res)
	_case_two_monsters(res)
	_case_default_cell(res)
	_case_blind_walk_stop(res)
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, "HUNT")


static func _wolf(kind: String) -> Monster:
	var m: Monster = TestFixtures.monster("Hunt Wolf", 6)
	m.sleep = kind
	return m


#Two mercs at the entrance and one monster in its lair, with the opening not yet run.
static func _state(kind: String, hour: int) -> BattleState:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var monsters: Array[Monster] = [_wolf(kind)]
	var st := BattleState.create(mercs, monsters, TestFixtures.exterior_field())
	st.hour = hour
	TestFixtures.place(st, mercs[0], Vector2i(2, 2))
	TestFixtures.place(st, mercs[1], Vector2i(3, 2))
	TestFixtures.place(st, monsters[0], Vector2i(18, 18))
	return st


static func _merc(st: BattleState, i: int = 0) -> Battler:
	return (st.teams[0] as Array)[i]


static func _monster(st: BattleState) -> Battler:
	return (st.teams[1] as Array)[0]


static func _states(b: Battler) -> String:
	return str(b.active_states.keys())


#An opened hunt whose monster is asleep or awake as asked.
static func _opened(asleep: bool) -> BattleState:
	return _opened_at("nocturnal" if asleep else "none", 10, asleep)


static func _opened_at(kind: String, hour: int, asleep: bool) -> BattleState:
	var st: BattleState = _state(kind, hour)
	for i: int in range(50):
		MonsterHunt.on_battle_start(st)
		if (st.hunt["asleep"] as Array).has(_monster(st)) == asleep:
			return st
		if ConstStates.has_state(_monster(st), ConstStates.UNCONSCIOUS):
			StateInfliction.remove_noted(_monster(st), ConstStates.UNCONSCIOUS, st, "cause")
	return st


static func _case_bands(res: Dictionary) -> void:
	TestFixtures.check(res, "a diurnal monster sleeps from 20 to 7",
		MonsterHunt.in_sleep_band("diurnal", 20) and MonsterHunt.in_sleep_band("diurnal", 3)
		and MonsterHunt.in_sleep_band("diurnal", 6) and not MonsterHunt.in_sleep_band("diurnal", 7)
		and not MonsterHunt.in_sleep_band("diurnal", 19))
	TestFixtures.check(res, "a nocturnal monster sleeps from 6 to 22",
		MonsterHunt.in_sleep_band("nocturnal", 6) and MonsterHunt.in_sleep_band("nocturnal", 21)
		and not MonsterHunt.in_sleep_band("nocturnal", 22) and not MonsterHunt.in_sleep_band("nocturnal", 5))
	TestFixtures.check(res, "an unknown hour is outside every band", not MonsterHunt.in_sleep_band("diurnal", -1)
		and not MonsterHunt.in_sleep_band("nocturnal", -1))
	TestFixtures.check(res, "bedtime is the hour before the band starts",
		MonsterHunt.near_bedtime("diurnal", 19) and MonsterHunt.near_bedtime("nocturnal", 5)
		and not MonsterHunt.near_bedtime("diurnal", 20) and not MonsterHunt.near_bedtime("none", 19)
		and not MonsterHunt.near_bedtime("diurnal", -1))
	TestFixtures.check(res, "sleep chance is 90 in band, 50 out of band and 0 for none",
		MonsterHunt.sleep_chance("nocturnal", 12) == 90 and MonsterHunt.sleep_chance("nocturnal", 23) == 50
		and MonsterHunt.sleep_chance("diurnal", -1) == 50 and MonsterHunt.sleep_chance("none", 12) == 0)


static func _case_opening(res: Dictionary) -> void:
	var st: BattleState = _state("none", 10)
	var lines: Array[String] = MonsterHunt.on_battle_start(st)
	var hidden: bool = true
	for m: Battler in st.teams[0]:
		hidden = hidden and ConstStates.has_state(m, ConstStates.HIDDEN)
	TestFixtures.check(res, "the opening hides every merc", hidden)
	TestFixtures.check(res, "the opening starts unspotted with the lair centre on the monster",
		MonsterHunt.is_unspotted(st) and st.hunt["lair_center"] == Vector3i(18, 18, 0), str(st.hunt.get("lair_center")))
	TestFixtures.check(res, "the opening prints its entrance line", TestFixtures.has_line(lines, "slips in unseen"))
	TestFixtures.check(res, "the monster is not hidden", not ConstStates.has_state(_monster(st), ConstStates.HIDDEN))


static func _case_sleep_none(res: Dictionary) -> void:
	var st: BattleState = _state("none", 12)
	var slept: int = 0
	for i: int in range(200):
		MonsterHunt.on_battle_start(st)
		slept += (st.hunt["asleep"] as Array).size()
	TestFixtures.check(res, "a monster with sleep none never sleeps", slept == 0
		and not ConstStates.has_state(_monster(st), ConstStates.UNCONSCIOUS), str(slept))


static func _rate(kind: String, hour: int) -> float:
	var st: BattleState = _state(kind, hour)
	var m: Battler = _monster(st)
	var slept: int = 0
	for i: int in range(ROLLS):
		MonsterHunt.on_battle_start(st)
		if (st.hunt["asleep"] as Array).has(m):
			slept += 1
			StateInfliction.remove_noted(m, ConstStates.UNCONSCIOUS, st, "cause")
	return 100.0 * slept / float(ROLLS)


static func _case_sleep_rates(res: Dictionary) -> void:
	var in_band: float = _rate("nocturnal", 12)
	var unknown: float = _rate("nocturnal", -1)
	TestFixtures.check(res, "an in-band hour sleeps about 90 in 100", absf(in_band - 90.0) <= TOLERANCE,
		"%.1f" % in_band)
	TestFixtures.check(res, "an unknown hour sleeps about 50 in 100", absf(unknown - 50.0) <= TOLERANCE,
		"%.1f" % unknown)


static func _case_damage_wake(res: Dictionary) -> void:
	var st: BattleState = _opened(true)
	var m: Battler = _monster(st)
	TestFixtures.check(res, "the sleeper starts Unconscious", ConstStates.has_state(m, ConstStates.UNCONSCIOUS),
		_states(m))
	var lines: Array[String] = MonsterHunt.on_damaged(m, _merc(st), st)
	TestFixtures.check(res, "damage on a sleeper removes Unconscious and applies Surprised",
		not ConstStates.has_state(m, ConstStates.UNCONSCIOUS) and ConstStates.has_state(m, ConstStates.SURPRISED),
		_states(m))
	TestFixtures.check(res, "damage spots the party and ends Hidden", not MonsterHunt.is_unspotted(st)
		and not ConstStates.has_state(_merc(st), ConstStates.HIDDEN)
		and not ConstStates.has_state(_merc(st, 1), ConstStates.HIDDEN), _states(_merc(st)))
	TestFixtures.check(res, "the wake prints its surprised line", TestFixtures.has_line(lines, "is surprised"))
	var skipped: Array[String] = []
	TestFixtures.check(res, "a hunt-Surprised monster loses its turn", MonsterHunt.start_of_turn(m, st, skipped))


static func _case_round_end(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var m: Battler = _monster(st)
	st.round_number = 2
	MonsterHunt.on_damaged(m, _merc(st), st)
	TestFixtures.check(res, "Surprised holds through the round it landed in",
		ConstStates.has_state(m, ConstStates.SURPRISED), _states(m))
	MonsterHunt.end_of_round(st)
	TestFixtures.check(res, "Surprised clears at round end", not ConstStates.has_state(m, ConstStates.SURPRISED),
		_states(m))
	var skipped: Array[String] = []
	TestFixtures.check(res, "a spotted monster takes its own turn after round end",
		not MonsterHunt.start_of_turn(m, st, skipped))


static func _case_attack_spot(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var m: Battler = _monster(st)
	MonsterHunt.on_attacked(_merc(st), m, st, {"hit": false})
	TestFixtures.check(res, "a miss on an awake unaware monster spots the party and Surprises it",
		not MonsterHunt.is_unspotted(st) and ConstStates.has_state(m, ConstStates.SURPRISED), _states(m))
	var sleeping: BattleState = _opened(true)
	MonsterHunt.on_attacked(_merc(sleeping), _monster(sleeping), sleeping, {"hit": false})
	TestFixtures.check(res, "a miss on a sleeper leaves it asleep and the party unspotted",
		MonsterHunt.is_unspotted(sleeping) and ConstStates.has_state(_monster(sleeping), ConstStates.UNCONSCIOUS))
	var blind: BattleState = _opened(false)
	MonsterHunt.on_attacked(_merc(blind), _monster(blind), blind, {"no_los": true})
	TestFixtures.check(res, "an attack that never fired spots nobody", MonsterHunt.is_unspotted(blind))


static func _case_null_attacker(res: Dictionary) -> void:
	var st: BattleState = _opened(true)
	var m: Battler = _monster(st)
	MonsterHunt.on_damaged(m, null, st)
	TestFixtures.check(res, "damage with no attacker still wakes and Surprises the monster",
		not MonsterHunt.is_unspotted(st) and not ConstStates.has_state(m, ConstStates.UNCONSCIOUS)
		and ConstStates.has_state(m, ConstStates.SURPRISED), _states(m))


static func _case_dying_hit(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var m: Battler = _monster(st)
	m.is_dead = true
	MonsterHunt.on_damaged(m, _merc(st), st)
	TestFixtures.check(res, "a killing hit still spots the party without Surprising the dead",
		not MonsterHunt.is_unspotted(st) and not ConstStates.has_state(m, ConstStates.SURPRISED), _states(m))


static func _case_off(res: Dictionary) -> void:
	var st: BattleState = _state("nocturnal", 12)
	st.hunt_opening = false
	var lines: Array[String] = MonsterHunt.on_battle_start(st)
	TestFixtures.check(res, "with the opening off nothing is hidden, asleep or tracked",
		lines.is_empty() and not MonsterHunt.is_active(st) and not ConstStates.has_state(_merc(st), ConstStates.HIDDEN)
		and not ConstStates.has_state(_monster(st), ConstStates.UNCONSCIOUS))
	var skipped: Array[String] = []
	TestFixtures.check(res, "with the opening off the monster turn is untouched",
		not MonsterHunt.start_of_turn(_monster(st), st, skipped) and not MonsterHunt.suspends_stalemate(st))


static func _case_stalemate(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	TestFixtures.check(res, "the stalemate is held while the party is unspotted", MonsterHunt.suspends_stalemate(st))
	MonsterHunt.on_attacked(_merc(st), _monster(st), st)
	TestFixtures.check(res, "the stalemate runs again once the party is spotted", not MonsterHunt.suspends_stalemate(st))
	var long: BattleState = _opened(false)
	long.round_number = MonsterHunt.HUNT_HOLD_ROUNDS - 1
	TestFixtures.check(res, "the hunt holds the stalemate up to its hold limit", MonsterHunt.suspends_stalemate(long)
		and MonsterHunt.is_unspotted(long))
	long.round_number = MonsterHunt.HUNT_HOLD_ROUNDS
	var held: bool = MonsterHunt.suspends_stalemate(long)
	TestFixtures.check(res, "past the hold limit the search finds the monster and the hold ends",
		not held and not MonsterHunt.is_unspotted(long) and not ConstStates.has_state(_merc(long), ConstStates.HIDDEN)
		and long.hunt.get("spot_cell") == long.pos3(_monster(long)), str(long.hunt.get("spot_cell")))


static func _case_radius(res: Dictionary) -> void:
	var got: Array[String] = []
	var ok: bool = true
	for row: Array in [[1, 1, 1], [5, 1, 2], [20, 5, 10], [40, 10, 20]]:
		var m: Monster = TestFixtures.monster("Hunt Rat", row[0])
		var quarter: int = MonsterHunt.radius(m)
		m.circumstance_flags[ConstCircumstances.NOTICE_COGNITION] = true
		var half: int = MonsterHunt.radius(m)
		ok = ok and quarter == row[1] and half == row[2]
		got.append("%d:%d/%d" % [row[0], quarter, half])
	TestFixtures.check(res, "the Notice radius is a quarter of the level, half with the Notice Circumstance, at least 1",
		ok, " ".join(got))


static func _case_sleep_flaws(res: Dictionary) -> void:
	var st: BattleState = _opened(true)
	var m: Battler = _monster(st)
	var got: Array[int] = []
	for cog: int in [0, 3, 5, 7]:
		m.stats["cognition"] = cog
		got.append(HuntNotice.notice_flaws(m, st))
	TestFixtures.check(res, "a sleeping monster adds one Notice flaw per cognition point under 5", got == [7, 4, 2, 2],
		str(got))
	var awake: BattleState = _opened(false)
	_monster(awake).stats["cognition"] = 0
	TestFixtures.check(res, "an awake monster rolls Notice with two flaws",
		HuntNotice.notice_flaws(_monster(awake), awake) == HuntNotice.NOTICE_FLAWS)


static func _case_group_value(res: Dictionary) -> void:
	TestFixtures.check(res, "a monster equal to the group value does not spot, one more does",
		not HuntNotice.spots(3, 3) and HuntNotice.spots(4, 3) and not HuntNotice.spots(0, 0))
	var got: Array[int] = [HuntNotice.group_value([1, 2] as Array[int]), HuntNotice.group_value([0, 0, 1] as Array[int]),
		HuntNotice.group_value([2, 2] as Array[int]), HuntNotice.group_value([] as Array[int])]
	TestFixtures.check(res, "the group value is the mean merc successes rounded up", got == [2, 1, 2, 0], str(got))
	var st: BattleState = _opened(false)
	var all_in: int = int(HuntNotice.group_roll(st)["count"])
	_merc(st, 1).is_dead = true
	var one_down: int = int(HuntNotice.group_roll(st)["count"])
	TestFixtures.check(res, "every living merc rolls Grace for the group value", all_in == 2 and one_down == 1,
		"%d %d" % [all_in, one_down])
	var keen: BattleState = _keen(false)
	TestFixtures.check(res, "a group value out of reach keeps the party hidden",
		not HuntNotice.contest(_monster(keen), _merc(keen), keen, {"value": 999, "count": 2}))


#One Move action rolls the group Grace once and reuses it for every monster in range.
static func _case_group_once(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var merc: Battler = _merc(st)
	_monster(st).stats["cognition"] = 0
	merc.stats["dexterity"] = 40
	HuntNotice.check_cell(merc, Vector3i(17, 18, 0), 0, st, [] as Array[String], 3)
	var entry: Dictionary = (st.hunt["rolled_move"] as Dictionary).get(merc, {})
	var group: Dictionary = entry.get("group", {})
	HuntNotice.check_cell(merc, Vector3i(17, 17, 0), 0, st, [] as Array[String], 3)
	TestFixtures.check(res, "the group Grace is rolled once per Move action",
		not group.is_empty() and is_same(entry.get("group"), group) and int(group["count"]) == 2, str(group))


static func _case_lair_center(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var monsters: Array[Monster] = [_wolf("none"), _wolf("none")]
	var st := BattleState.create(mercs, monsters, TestFixtures.exterior_field())
	TestFixtures.place(st, mercs[0], Vector2i(2, 2))
	TestFixtures.place(st, monsters[0], Vector2i(14, 18))
	TestFixtures.place(st, monsters[1], Vector2i(18, 20))
	var center: Vector3i = MonsterHunt.lair_center_of(st)
	TestFixtures.check(res, "the lair centre is the centre of the monster bodies", center == Vector3i(16, 19, 0),
		str(center))
	st.battlefield.is_cavern = true
	st.battlefield.spawn_zone_b = {Vector2i(5, 6): true, Vector2i(6, 6): true}
	st.battlefield.spawn_center_b = Vector2i(6, 6)
	center = MonsterHunt.lair_center_of(st)
	TestFixtures.check(res, "a monster standing outside its cavern lair chamber wanders around its own body centre",
		center == Vector3i(16, 19, 0), str(center))
	TestFixtures.place(st, monsters[0], Vector2i(5, 6))
	center = MonsterHunt.lair_center_of(st)
	TestFixtures.check(res, "on a cavern the lair centre is the lair chamber centre the monster wanders",
		center == Vector3i(6, 6, 0), str(center))


static func _fresh_turn(m: Battler, st: BattleState) -> void:
	m.current_ap = 3
	st.set_pace_pool(m, 0)


static func _case_wander(res: Dictionary) -> void:
	var st: BattleState = _opened_at("none", 10, false)
	var m: Battler = _monster(st)
	var center: Vector3i = st.hunt["lair_center"]
	var moved: bool = false
	var inside: bool = true
	for i: int in range(6):
		_fresh_turn(m, st)
		var before: Vector3i = st.pos3(m)
		var lines: Array[String] = []
		MonsterHunt.unaware_turn(m, st, lines)
		var p: Vector3i = st.pos3(m)
		moved = moved or p != before
		inside = inside and maxi(absi(p.x - center.x), absi(p.y - center.y)) <= MonsterHunt.WANDER_RADIUS
	TestFixtures.check(res, "an awake unaware monster wanders", moved, str(st.pos3(m)))
	TestFixtures.check(res, "the wander stays inside the lair area", inside, str(st.pos3(m)))
	TestFixtures.check(res, "a wandering monster stays awake and the party unspotted",
		MonsterHunt.is_unspotted(st) and not ConstStates.has_state(m, ConstStates.UNCONSCIOUS), _states(m))
	var skipped: Array[String] = []
	TestFixtures.check(res, "the hunt takes an unaware monster's turn", MonsterHunt.start_of_turn(m, st, skipped))


static func _case_bedtime(res: Dictionary) -> void:
	var st: BattleState = _opened_at("diurnal", 19, false)
	var m: Battler = _monster(st)
	var center: Vector3i = st.hunt["lair_center"]
	TestFixtures.place(st, m, Vector2i(center.x - 4, center.y))
	var turns: int = 0
	while turns < 8 and not ConstStates.has_state(m, ConstStates.UNCONSCIOUS):
		_fresh_turn(m, st)
		var lines: Array[String] = []
		MonsterHunt.unaware_turn(m, st, lines)
		turns += 1
	var p: Vector3i = st.pos3(m)
	TestFixtures.check(res, "near bedtime an unaware monster walks to the lair centre",
		maxi(absi(p.x - center.x), absi(p.y - center.y)) <= MonsterHunt.BED_RADIUS, str(p))
	TestFixtures.check(res, "at the lair centre it falls asleep", ConstStates.has_state(m, ConstStates.UNCONSCIOUS)
		and (st.hunt["asleep"] as Array).has(m), _states(m))
	MonsterHunt.on_damaged(m, _merc(st), st)
	TestFixtures.check(res, "a monster that bedded down wakes Surprised on damage",
		not ConstStates.has_state(m, ConstStates.UNCONSCIOUS) and ConstStates.has_state(m, ConstStates.SURPRISED),
		_states(m))


#A hunt whose monster sees far better than the mercs hide, so a contest is spotted almost always.
static func _keen(asleep: bool) -> BattleState:
	var st: BattleState = _opened(asleep)
	_monster(st).stats["cognition"] = 40
	for b: Battler in st.teams[0]:
		b.stats["dexterity"] = 0
	return st


static func _pairs(st: BattleState, merc: Battler) -> Dictionary:
	return ((st.hunt["rolled_move"] as Dictionary).get(merc, {}) as Dictionary).get("pairs", {})


static func _case_notice_range(res: Dictionary) -> void:
	var st: BattleState = _keen(false)
	var merc: Battler = _merc(st)
	var lines: Array[String] = []
	var far: bool = HuntNotice.check_cell(merc, Vector3i(10, 10, 0), 0, st, lines, 1)
	TestFixtures.check(res, "no Notice contest outside the radius", not far and _pairs(st, merc).is_empty()
		and MonsterHunt.is_unspotted(st))
	var calm: BattleState = _opened(false)
	var calm_merc: Battler = _merc(calm)
	_monster(calm).stats["cognition"] = 0
	calm_merc.stats["dexterity"] = 40
	HuntNotice.check_cell(calm_merc, Vector3i(17, 17, 0), 0, calm, lines, 7)
	HuntNotice.check_cell(calm_merc, Vector3i(17, 18, 0), 0, calm, lines, 7)
	var rolled: Dictionary = _pairs(calm, calm_merc)
	TestFixtures.check(res, "inside the radius each monster rolls once per move", rolled.size() == 1
		and rolled.has(_monster(calm)), str(rolled.size()))
	HuntNotice.check_cell(calm_merc, Vector3i(10, 10, 0), 0, calm, lines, 8)
	TestFixtures.check(res, "a new move starts its own rolls", _pairs(calm, calm_merc).is_empty())


static func _case_notice_spot(res: Dictionary) -> void:
	var spotted: bool = false
	var st: BattleState = null
	for i: int in range(20):
		st = _keen(true)
		if HuntNotice.check_cell(_merc(st), Vector3i(17, 18, 0), 0, st, [] as Array[String], 1):
			spotted = true
			break
	var m: Battler = _monster(st)
	TestFixtures.check(res, "a lost Notice contest spots the party and stops the walk", spotted
		and not MonsterHunt.is_unspotted(st) and not ConstStates.has_state(_merc(st), ConstStates.HIDDEN))
	TestFixtures.check(res, "a Notice spot wakes a sleeper without Surprised",
		not ConstStates.has_state(m, ConstStates.UNCONSCIOUS) and not ConstStates.has_state(m, ConstStates.SURPRISED),
		_states(m))


static func _case_notice_end(res: Dictionary) -> void:
	var spotted: bool = false
	for i: int in range(20):
		var st: BattleState = _keen(false)
		TestFixtures.place(st, _merc(st), Vector2i(17, 18))
		HuntNotice.check_end(_merc(st), st, [] as Array[String])
		if not MonsterHunt.is_unspotted(st):
			spotted = true
			break
	TestFixtures.check(res, "a move that ends inside the radius rolls Notice", spotted)


static func _case_blind_goal(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var merc: Battler = _merc(st)
	var center: Vector3i = st.hunt["lair_center"]
	var near: bool = true
	for i: int in range(40):
		(st.hunt["goals"] as Dictionary).erase(merc)
		var g: Vector3i = HuntGoal.goal_for(merc, st)
		near = near and g.z == center.z and maxi(absi(g.x - center.x), absi(g.y - center.y)) <= HuntGoal.OFFSET
	TestFixtures.check(res, "the blind goal lies within 3 paces of the lair centre", near)
	var kept: Vector3i = HuntGoal.goal_for(merc, st)
	TestFixtures.check(res, "the blind goal holds once rolled", HuntGoal.goal_for(merc, st) == kept)
	var decision: Dictionary = {"type": "move", "action_name": "Move Close", "target": _monster(st)}
	var out: Dictionary = HuntGoal.adjust_decision(merc, decision, st, {}, [] as Array[String])
	TestFixtures.check(res, "with the monster in sight Move Close keeps its own goal",
		HuntGoal.party_sees_monster(st) and not out.has("goal_cell"))


static func _case_shove_spot(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var m: Battler = _monster(st)
	TestFixtures.place(st, _merc(st), Vector2i(17, 18))
	ShoveResolver.shove(_merc(st), m, st, 0)
	TestFixtures.check(res, "a shove on an awake unaware monster spots the party and Surprises it",
		not MonsterHunt.is_unspotted(st) and ConstStates.has_state(m, ConstStates.SURPRISED), _states(m))


#An opened hunt with a wall down column 10 that hides the lair from the entrance.
static func _blind(asleep: bool) -> BattleState:
	var st: BattleState = _opened(asleep)
	for y: int in range(st.battlefield.length):
		TestFixtures.put(st.battlefield, Vector3i(10, y, 0), {"cell_type": "wall", "height": 40.0})
	st.battlefield.los_version += 1
	st.battlefield.bump_path_version()
	return st


static func _case_blind_once(res: Dictionary) -> void:
	var st: BattleState = _blind(false)
	var merc: Battler = _merc(st)
	var center: Vector3i = st.hunt["lair_center"]
	var decision: Dictionary = {"type": "move", "action_name": "Move Close", "target": _monster(st)}
	var out: Dictionary = HuntGoal.adjust_decision(merc, decision, st, {}, [] as Array[String])
	var goal: Vector3i = out.get("goal_cell", PathTargeter.NO_CELL) as Vector3i
	TestFixtures.check(res, "a blind Move Close heads for a cell within 3 paces of the lair centre",
		not HuntGoal.party_sees_monster(st) and goal != PathTargeter.NO_CELL and goal.z == center.z
		and maxi(absi(goal.x - center.x), absi(goal.y - center.y)) <= HuntGoal.OFFSET, str(goal))
	var far: Battler = _merc(st, 1)
	var far_goal: Vector3i = HuntGoal.adjust_decision(far, decision, st, {}, [] as Array[String]).get(
		"goal_cell", PathTargeter.NO_CELL) as Vector3i
	TestFixtures.place(st, merc, Vector2i(6, 9))
	var again: Vector3i = HuntGoal.adjust_decision(merc, decision, st, {}, [] as Array[String]).get(
		"goal_cell", PathTargeter.NO_CELL) as Vector3i
	TestFixtures.check(res, "each merc keeps the goal it rolled for the battle",
		again == goal and (st.hunt["goals"] as Dictionary).size() == 2 and far_goal != PathTargeter.NO_CELL,
		"%s then %s" % [str(goal), str(again)])
	(st.hunt["goals"] as Dictionary)[merc] = Vector3i(5, 5, 0)
	TestFixtures.place(st, merc, Vector2i(5, 5))
	var there: Dictionary = HuntGoal.adjust_decision(merc, decision, st, {}, [] as Array[String])
	var rolled: Vector3i = there.get("goal_cell", PathTargeter.NO_CELL) as Vector3i
	TestFixtures.check(res, "a merc on its goal still blind rolls a new goal near the lair centre",
		not HuntGoal.party_sees_monster(st) and rolled != Vector3i(5, 5, 0) and rolled.z == center.z
		and maxi(absi(rolled.x - center.x), absi(rolled.y - center.y)) <= HuntGoal.OFFSET,
		"sees %s goal %s" % [str(HuntGoal.party_sees_monster(st)), str(rolled)])
	(st.hunt["goals"] as Dictionary)[merc] = Vector3i(0, 0, 0)
	var stuck: Vector3i = HuntGoal.adjust_decision(merc, decision, st, {}, [] as Array[String]).get(
		"goal_cell", PathTargeter.NO_CELL) as Vector3i
	var standable := true
	for i: int in range(30):
		(st.hunt["goals"] as Dictionary).erase(far)
		standable = standable and PathHelper.is_standable(HuntGoal.goal_for(far, st), st.battlefield)
	TestFixtures.check(res, "a merc that made no headway rolls again, and goals land on standable cells",
		stuck != PathTargeter.NO_CELL and stuck != Vector3i(0, 0, 0) and standable, "%s then %s" % [str(rolled), str(stuck)])
	var other: Dictionary = {"type": "move", "action_name": "Move Far", "target": _monster(st)}
	TestFixtures.check(res, "only Move Close takes the blind goal",
		not HuntGoal.adjust_decision(_merc(st, 1), other, st, {}, [] as Array[String]).has("goal_cell"))


static func _case_hidden_target(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var m: Battler = _monster(st)
	var merc: Battler = _merc(st)
	TestFixtures.place(st, merc, Vector2i(17, 18))
	TestFixtures.check(res, "an unaware monster cannot target a Hidden merc",
		ConstStates.has_state(merc, ConstStates.HIDDEN) and AutoBattle._attack_block_reason(m, merc, st) == "hidden"
		and not AutoBattle.can_attack_target(m, merc, st))
	TestFixtures.check(res, "a Hidden merc can still target the monster",
		AutoBattle._attack_block_reason(merc, m, st) != "hidden")
	MonsterHunt.spot(st, merc, [] as Array[String], "test")
	TestFixtures.check(res, "once spotted the monster can target the merc",
		AutoBattle._attack_block_reason(m, merc, st) != "hidden")


static func _case_sleeper_target(res: Dictionary) -> void:
	var st: BattleState = _opened(true)
	var m: Battler = _monster(st)
	var merc: Battler = _merc(st)
	TestFixtures.place(st, merc, Vector2i(17, 18))
	TestFixtures.check(res, "a sleeping monster stays a valid target",
		ConstStates.has_state(m, ConstStates.UNCONSCIOUS) and st.get_enemies(merc).has(m)
		and AutoBattle.can_attack_target(merc, m, st), _states(m))


static func _parts(st: BattleState, cell: Vector3i = PathTargeter.NO_CELL) -> Dictionary:
	return HuntNotice.flaw_parts(_monster(st), _merc(st), st, cell)


static func _wall_at(st: BattleState, x: int) -> void:
	for y: int in range(st.battlefield.length):
		TestFixtures.put(st.battlefield, Vector3i(x, y, 0), {"cell_type": "wall", "height": 40.0})
	st.battlefield.los_version += 1
	st.battlefield.bump_path_version()


static func _case_sight_flaws(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var parts: Dictionary = _parts(st)
	TestFixtures.check(res, "a monster in clear sight rolls Notice with the two base flaws only",
		HuntNotice.flaw_total(parts) == 2 and int(parts["sight"]) == 0, str(parts))
	var blind: BattleState = _blind(false)
	var behind: Dictionary = _parts(blind)
	TestFixtures.check(res, "a wall between monster and merc adds one sight flaw",
		int(behind["sight"]) == 1 and HuntNotice.flaw_total(behind) == 3, str(behind))


static func _case_sense_flaws(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	_monster(st).active_states[ConstStates.BLINDED] = 1
	var parts: Dictionary = _parts(st)
	TestFixtures.check(res, "a Blinded monster rolls Notice with one more flaw",
		int(parts["blinded"]) == 1 and int(parts["deafened"]) == 0 and HuntNotice.flaw_total(parts) == 3, str(parts))
	var deaf: BattleState = _opened(false)
	_monster(deaf).active_states[ConstStates.DEAFENED] = 1
	var dparts: Dictionary = _parts(deaf)
	TestFixtures.check(res, "a Deafened monster rolls Notice with one more flaw",
		int(dparts["deafened"]) == 1 and int(dparts["blinded"]) == 0 and HuntNotice.flaw_total(dparts) == 3,
		str(dparts))


static func _case_flaw_stack(res: Dictionary) -> void:
	var st: BattleState = _blind(true)
	var m: Battler = _monster(st)
	m.stats["cognition"] = 0
	m.active_states[ConstStates.BLINDED] = 1
	m.active_states[ConstStates.DEAFENED] = 1
	var parts: Dictionary = _parts(st)
	TestFixtures.check(res, "sleep, sight, Blinded and Deafened flaws stack on the base flaws",
		(st.hunt["asleep"] as Array).has(m) and HuntNotice.flaw_total(parts) == 10, str(parts))


static func _case_walk_cell(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	_wall_at(st, 12)
	var m: Battler = _monster(st)
	var merc: Battler = _merc(st)
	TestFixtures.place(st, merc, Vector2i(14, 18))
	var behind := Vector3i(6, 18, 0)
	TestFixtures.check(res, "a walk contest judges sight to the entered cell, not to where the merc stands",
		HuntNotice.monster_sees(m, merc, st, PathTargeter.NO_CELL) and not HuntNotice.monster_sees(m, merc, st, behind)
		and int(_parts(st, behind)["sight"]) == 1 and int(_parts(st)["sight"]) == 0)
	var end_blind: BattleState = _blind(false)
	var here: Vector3i = end_blind.pos3(_merc(end_blind))
	TestFixtures.check(res, "the end of a move uses the merc's own cell for sight",
		_parts(end_blind, here) == _parts(end_blind) and int(_parts(end_blind, here)["sight"]) == 1)
	var clear: BattleState = _opened(false)
	TestFixtures.check(res, "the end-of-move cell in clear sight adds no sight flaw",
		_parts(clear, clear.pos3(_merc(clear))) == _parts(clear) and int(_parts(clear)["sight"]) == 0)


static func _case_flaw_text(res: Dictionary) -> void:
	var parts: Dictionary = {"base": 2, "sleep": 3, "sight": 1, "blinded": 0, "deafened": 0}
	TestFixtures.check(res, "the flaw text lists every part in order",
		HuntNotice.flaw_text(parts) == "base 2, sleep 3, no sight 1, blinded 0, deafened 0", HuntNotice.flaw_text(parts))


static func _spot_rate(st: BattleState) -> float:
	_monster(st).stats["cognition"] = 12
	var spotted: int = 0
	for i: int in range(ROLLS):
		if HuntNotice.contest(_monster(st), _merc(st), st, {"value": 1, "count": 1}):
			spotted += 1
	return float(spotted) / ROLLS


static func _case_blind_spots(res: Dictionary) -> void:
	var clear: float = _spot_rate(_opened(false))
	var walled: float = _spot_rate(_blind(false))
	TestFixtures.check(res, "a monster behind a wall spots the party less often than one in clear sight",
		walled < clear, "clear %.3f walled %.3f" % [clear, walled])


static func _case_two_monsters(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var monsters: Array[Monster] = [_wolf("none"), _wolf("none")]
	var st := BattleState.create(mercs, monsters, TestFixtures.exterior_field())
	TestFixtures.place(st, mercs[0], Vector2i(2, 2))
	TestFixtures.place(st, monsters[0], Vector2i(18, 18))
	TestFixtures.place(st, monsters[1], Vector2i(6, 6))
	_wall_at(st, 10)
	MonsterHunt.on_battle_start(st)
	var far: Dictionary = HuntNotice.flaw_parts((st.teams[1] as Array)[0], _merc(st), st)
	var near: Dictionary = HuntNotice.flaw_parts((st.teams[1] as Array)[1], _merc(st), st)
	var far_rest: Dictionary = far.duplicate()
	var near_rest: Dictionary = near.duplicate()
	far_rest.erase("sight")
	near_rest.erase("sight")
	TestFixtures.check(res, "each monster of a group rolls its own sight flaw",
		int(far["sight"]) == 1 and int(near["sight"]) == 0 and far_rest == near_rest, "%s vs %s" % [str(far), str(near)])


static func _case_default_cell(res: Dictionary) -> void:
	var st: BattleState = _keen(false)
	TestFixtures.check(res, "a contest without a walk cell still runs and a group value of 999 hides the party",
		not HuntNotice.contest(_monster(st), _merc(st), st, {"value": 999, "count": 1}, 3, 4))


static func _case_blind_walk_stop(res: Dictionary) -> void:
	var st: BattleState = _blind(false)
	var merc: Battler = _merc(st)
	var center: Vector3i = st.hunt["lair_center"]
	var decision: Dictionary = {"type": "move", "action_name": "Move Close", "target": _monster(st)}
	var before: Vector3i = HuntGoal.adjust_decision(merc, decision, st, {}, [] as Array[String]).get(
		"goal_cell", PathTargeter.NO_CELL) as Vector3i
	TestFixtures.check(res, "an unspotted party with nobody in sight walks Move Close toward the lair",
		before != PathTargeter.NO_CELL and maxi(absi(before.x - center.x), absi(before.y - center.y)) <= HuntGoal.OFFSET,
		str(before))
	var after_st: BattleState = _blind(false)
	var other: Battler = _merc(after_st)
	MonsterHunt.spot(after_st, other, [] as Array[String], "test")
	var out: Dictionary = HuntGoal.adjust_decision(other, decision, after_st, {}, [] as Array[String])
	TestFixtures.check(res, "once the monster has spotted the party Move Close keeps its own goal",
		not out.has("goal_cell"))
	var fresh: BattleState = _blind(false)
	var rover: Battler = _merc(fresh)
	(fresh.hunt["goals"] as Dictionary).erase(rover)
	MonsterHunt.spot(fresh, rover, [] as Array[String], "test")
	HuntGoal.adjust_decision(rover, decision, fresh, {}, [] as Array[String])
	TestFixtures.check(res, "no blind goal is rolled for a merc after the spot",
		not (fresh.hunt["goals"] as Dictionary).has(rover))


static func _case_disguised_spot(res: Dictionary) -> void:
	var st: BattleState = _opened(false)
	var m: Monster = _monster(st) as Monster
	m.disguised = true
	var lines: Array[String] = []
	MonsterHunt.spot(st, _merc(st), lines, "sight", m)
	TestFixtures.check(res, "a disguised watcher the merc does not recognize spots nobody", MonsterHunt.is_unspotted(st))
	m.recognized_by[_merc(st)] = true
	MonsterHunt.spot(st, _merc(st), lines, "sight", m)
	TestFixtures.check(res, "a recognized watcher spots the party", not MonsterHunt.is_unspotted(st))
