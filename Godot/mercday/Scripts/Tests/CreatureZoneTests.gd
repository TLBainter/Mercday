class_name CreatureZoneTests

#Covers creature zone effects: breath bands, Noxious and Dark clouds, darkness and Blindsight, wind.
#Run: godot --headless --path . -- --creature-zone-tests

const SUITE: String = "CREATURE_ZONE"
const LEVEL: int = 5
const TALL: float = 10.0
const BREATH_ELEMENTAL: String = "point|seen|area:cone:3:size:0:4|area:cone:5:size:5:9|area:cone:9:size:10:14|area:cone:10:size:15|area_from:self"
const BREATH_ESOTERIC: String = "point|seen|area:cone:2:size:0:4|area:cone:4:size:5:9|area:cone:6:size:10:14|area:cone:9:size:15|area_from:self"
const NOXIOUS_CELL: String = "zone:noxious:5:turn_start:level:0:24|zone:noxious:7:turn_end:level:25:38|zone:noxious:12:minutes:1:level:39:59|zone:noxious:15:minutes:1:level:60"
const FAR: Vector2i = Vector2i(22, 22)
const WIDE_SIZE: int = 7
const MERC_SIZE: int = 2


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--creature-zone-tests", "res://Scripts/Tests/CreatureZoneTests.gd"), "--creature-zone-tests")
	_case_breath_bands(res)
	_case_breath_rings(res)
	_case_zone_parse(res)
	_case_active_token(res)
	_case_spawn(res)
	_case_contains(res)
	_case_pace_ring(res)
	_case_axis_ball(res)
	_case_axis_body(res)
	_case_axis_dark(res)
	_case_second_cell(res)
	_case_lives(res)
	_case_noxious(res)
	_case_noxious_immunity(res)
	_case_noxious_cover(res)
	_case_disperse_preview(res)
	_case_darkness(res)
	_case_dark_wall(res)
	_case_blindsight(res)
	_case_wind(res)
	_case_loop_noxious(res)
	_case_loop_owner_turn(res)
	await _case_loop_round(res)
	_case_reaction_shapes(res)
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, SUITE)


#A cloud owner, an ally of the owner and mercs on an open field, all parked far apart.
#Mercs carry no passive effects and a fixed Size, so cover and darkness geometry does not vary with the generated body.
static func _field(merc_count: int, owner_size: int = 3) -> Dictionary:
	var owner: Monster = TestFixtures.monster("Cloud Owner", LEVEL)
	owner.stats["size"] = owner_size
	var ally: Monster = TestFixtures.monster("Cloud Ally", LEVEL)
	var monsters: Array[Monster] = [owner, ally]
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(merc_count, LEVEL)
	for m: MercenaryData in mercs:
		m.passive_effects.clear()
		m.stats["size"] = MERC_SIZE
	var state: BattleState = BattleState.create(mercs, monsters, TestFixtures.exterior_field())
	state.round_number = 1
	var spot: int = 0
	for b: Battler in monsters + mercs:
		TestFixtures.place(state, b, FAR - Vector2i(spot * 2, 0))
		spot += 1
	return {"state": state, "owner": owner, "ally": ally, "mercs": mercs}


static func _token(kind: String, diameter: int, life: String = "minutes", minutes: int = 1) -> Dictionary:
	return {"kind": kind, "diameter": diameter, "life": life, "minutes": minutes if life == "minutes" else 0}


static func _wall(f: BattlefieldArea, cells: Array[Vector2i], kind: String = "wall", height: float = TALL) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Vector2i in cells:
		out.append(TestFixtures.put(f, Vector3i(c.x, c.y, 0), {"cell_type": kind, "height": height, "size": int(height)}))
	f.los_version += 1
	return out


static func _sized(size: int) -> Monster:
	var m: Monster = TestFixtures.monster("Breath User", LEVEL)
	m.stats["size"] = size
	return m


static func _poisoned(b: Battler) -> bool:
	return ConstStates.held_state_names(b).has(BattleZones.POISON_STATE)


static func _case_breath_bands(res: Dictionary) -> void:
	var elemental: Dictionary = ActionTokens.parse_target(BREATH_ELEMENTAL)
	var esoteric: Dictionary = ActionTokens.parse_target(BREATH_ESOTERIC)
	TestFixtures.check(res, "both breath Target cells parse clean",
		(elemental["errors"] as Array).is_empty() and (esoteric["errors"] as Array).is_empty())
	var want: Dictionary = {3: 3, 5: 5, 9: 5, 10: 9, 14: 9, 15: 10}
	for size: int in want:
		var shape: Dictionary = AreaShape.active(_sized(size), elemental)
		TestFixtures.check(res, "Elemental breath at Size %d is a cone of %d" % [size, want[size]],
			String(shape.get("shape", "")) == "cone" and int(shape.get("length", 0)) == int(want[size]), str(shape))
	var low: Dictionary = AreaShape.active(_sized(4), esoteric)
	var high: Dictionary = AreaShape.active(_sized(15), esoteric)
	TestFixtures.check(res, "Esoteric breath at Size 4 is a cone of 2", int(low.get("length", 0)) == 2, str(low))
	TestFixtures.check(res, "Esoteric breath at Size 15 is a cone of 9", int(high.get("length", 0)) == 9, str(high))


#Each Pace ring d of a breath cone holds d cells.
static func _case_breath_rings(res: Dictionary) -> void:
	var length: int = int(AreaShape.active(_sized(12), ActionTokens.parse_target(BREATH_ELEMENTAL)).get("length", 0))
	var cells: Array[Dictionary] = AreaShape.cone_cells(Vector3(4, 12, 0), Vector3(1, 0, 0), length, 1)
	var bad: Array[String] = []
	for d: int in range(1, length + 1):
		var n: int = 0
		for c: Dictionary in cells:
			if int(c["ring"]) == d:
				n += 1
		if n != d:
			bad.append("ring %d holds %d" % [d, n])
	TestFixtures.check(res, "every Pace ring of a Size 12 breath holds its ring number of cells",
		length == 9 and bad.is_empty(), str(bad))
	TestFixtures.check(res, "a Size 12 breath cone holds L(L+1)/2 cells", cells.size() == length * (length + 1) / 2,
		str(cells.size()))


static func _case_zone_parse(res: Dictionary) -> void:
	var p: Dictionary = ActionTokens.parse_inflict(NOXIOUS_CELL)
	TestFixtures.check(res, "four banded zone tokens parse", (p["errors"] as Array).is_empty()
		and (p["zones"] as Array).size() == 4, str(p["errors"]))
	TestFixtures.check(res, "overlapping zone bands are refused", not (ActionTokens.parse_inflict(
		"zone:dark:5:turn_start:level:0:30|zone:dark:7:turn_end:level:25")["errors"] as Array).is_empty())
	TestFixtures.check(res, "an unknown zone kind is refused",
		not (ActionTokens.parse_inflict("zone:fog:5:turn_start")["errors"] as Array).is_empty())
	TestFixtures.check(res, "an unknown zone life is refused",
		not (ActionTokens.parse_inflict("zone:dark:5:forever")["errors"] as Array).is_empty())
	TestFixtures.check(res, "zero zone minutes are refused",
		not (ActionTokens.parse_inflict("zone:dark:5:minutes:0")["errors"] as Array).is_empty())


static func _case_active_token(res: Dictionary) -> void:
	var zones: Array = ActionTokens.parse_inflict(NOXIOUS_CELL)["zones"]
	var want: Dictionary = {0: 5, 24: 5, 25: 7, 38: 7, 39: 12, 59: 12, 60: 15}
	for level: int in want:
		var m: Monster = TestFixtures.monster("Cloud Level", LEVEL)
		m.stats["level"] = float(level)
		var token: Dictionary = BattleZones.active_token(m, zones)
		TestFixtures.check(res, "level %d makes a cloud %d Paces across" % [level, want[level]],
			int(token.get("diameter", 0)) == int(want[level]), str(token))


static func _case_spawn(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	var lines: Array[String] = []
	var first: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5, "turn_end"), "Noxious Cloud", lines)
	var cells: Array = first.get("cells", [])
	TestFixtures.check(res, "a spawned zone records kind, life, size and the owner's cell",
		String(first["kind"]) == "noxious" and String(first["life"]) == "turn_end" and float(first["diameter"]) == 5.0
		and first["owner"] == owner and cells.size() == 1 and cells[0] == Vector3i(10, 10, 0), str(cells))
	TestFixtures.check(res, "the spawn logs one release line",
		TestFixtures.count_lines(lines, "releases a Noxious Cloud") == 1, str(lines))
	var second: Dictionary = BattleZones.spawn(state, owner, _token("dark", 5), "Dark Cloud", lines)
	TestFixtures.check(res, "zone ids rise", int(second["id"]) == int(first["id"]) + 1)
	TestFixtures.check(res, "a dark zone is counted", state.dark_zone_count == 1 and state.zones.size() == 2)
	TestFixtures.check(res, "a minute zone ends after the last round of its minute",
		int(second["expires_round"]) == StateInfliction.ROUNDS_PER_MINUTE, str(second["expires_round"]))
	var wide: Dictionary = _field(1, WIDE_SIZE)
	var w_state: BattleState = wide["state"]
	var w_owner: Monster = wide["owner"]
	TestFixtures.place(w_state, w_owner, Vector2i(10, 10))
	var big: Dictionary = BattleZones.spawn(w_state, w_owner, _token("noxious", 5), "Noxious Cloud", lines)
	var body: int = BattleFootprint.cells(w_state, w_owner).size()
	TestFixtures.check(res, "a wide owner stores a point for every body cell",
		body > 1 and (big["points"] as Array).size() == body and (big["cells"] as Array).size() == body, str(body))


static func _case_contains(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	TestFixtures.place(state, owner, Vector2i(5, 5))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 4), "Noxious Cloud", lines)
	TestFixtures.place(state, merc, Vector2i(6, 6))
	TestFixtures.check(res, "a creature inside the cloud is held", BattleZones.contains(state, zone, merc))
	TestFixtures.place(state, merc, Vector2i(7, 5))
	TestFixtures.check(res, "a creature on the edge is held", BattleZones.contains(state, zone, merc))
	TestFixtures.place(state, merc, Vector2i(8, 5))
	TestFixtures.check(res, "a creature past the edge is not held", not BattleZones.contains(state, zone, merc))
	var g: Dictionary = _field(1)
	state = g["state"]
	owner = g["owner"]
	merc = (g["mercs"] as Array)[0]
	TestFixtures.place(state, owner, Vector2i(5, 5))
	var big: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 9), "Noxious Cloud", lines)
	TestFixtures.place(state, merc, Vector2i(8, 5))
	TestFixtures.check(res, "a creature in open sight of the cloud is held", BattleZones.contains(state, big, merc))
	var field: BattlefieldArea = state.battlefield
	var window: Dictionary = _wall(field, [Vector2i(7, 5)] as Array[Vector2i], "window")[0]
	TestFixtures.check(res, "a cloud stops at an unbroken window", not BattleZones.contains(state, big, merc))
	field.break_window(Vector2i(7, 5), 0)
	TestFixtures.check(res, "a cloud passes a broken window", BattleZones.contains(state, big, merc),
		str(window.get("broken", false)))
	TestFixtures.detach(field, window)
	_wall(field, [Vector2i(7, 4), Vector2i(7, 5), Vector2i(7, 6)] as Array[Vector2i])
	TestFixtures.check(res, "a cloud stops at a wall", not BattleZones.contains(state, big, merc))


#A cloud 5 Paces across holds the ring 2 Paces out and not the ring 3 Paces out.
static func _case_pace_ring(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	TestFixtures.place(state, merc, Vector2i(12, 10))
	var two: bool = BattleZones.contains(state, zone, merc)
	TestFixtures.place(state, merc, Vector2i(13, 10))
	TestFixtures.check(res, "a 5 Pace cloud holds the 2 Pace ring and not the 3 Pace ring",
		two and not BattleZones.contains(state, zone, merc))


#A cloud holds a cell when its largest per-axis gap from a cloud point is within half the diameter.
static func _case_axis_ball(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	TestFixtures.place(state, owner, Vector2i(5, 5))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 4), "Noxious Cloud", lines)
	TestFixtures.place(state, owner, FAR)
	TestFixtures.place(state, merc, Vector2i(7, 7))
	TestFixtures.check(res, "a 4 Pace cloud holds the diagonal cell 2 across and 2 down",
		BattleZones.contains(state, zone, merc))
	TestFixtures.place(state, merc, Vector2i(8, 5))
	TestFixtures.check(res, "a 4 Pace cloud does not hold the cell 3 across", not BattleZones.contains(state, zone, merc))
	var p: Vector3 = BattleFootprint.cell_point(state, merc, Vector2i(5, 5))
	zone["points"] = [p - Vector3(0, 0, 1)] as Array[Vector3]
	TestFixtures.place(state, merc, Vector2i(7, 5))
	var side_up: bool = BattleZones.contains(state, zone, merc)
	TestFixtures.place(state, merc, Vector2i(7, 7))
	TestFixtures.check(res, "a cloud point one Pace below holds the cells 2 across and 2 across and down",
		side_up and BattleZones.contains(state, zone, merc))
	zone["points"] = [p - Vector3(0, 0, 3)] as Array[Vector3]
	TestFixtures.place(state, merc, Vector2i(5, 6))
	TestFixtures.check(res, "a cloud point three Paces below does not hold the cell beside it",
		not BattleZones.contains(state, zone, merc))


#A wide body whose nearest cell sits diagonally 2 Paces from the cloud point is held.
static func _case_axis_body(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var wide: Monster = f["ally"]
	wide.stats["size"] = WIDE_SIZE
	TestFixtures.place(state, wide, Vector2i(12, 12))
	var lo := Vector2i(99, 99)
	var body: Array[Vector2i] = BattleFootprint.cells(state, wide)
	for c: Vector2i in body:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
	TestFixtures.place(state, owner, lo - Vector2i(2, 2))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 4), "Noxious Cloud", lines)
	var flat: bool = true
	for c: Vector2i in body:
		flat = flat and BattleFootprint.cell_point(state, wide, c).z == (zone["points"] as Array)[0].z
	TestFixtures.check(res, "a body cell at the cloud's diagonal corner puts the wide body in the cloud",
		flat and body.size() > 1 and BattleZones.contains(state, zone, wide), str(body))


#A dark cloud fills its diagonal corner cells and hides a sight line that only crosses a corner.
static func _case_axis_dark(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("dark", 4), "Dark Cloud", lines)
	TestFixtures.place(state, owner, FAR)
	var z: float = (zone["points"] as Array)[0].z
	TestFixtures.check(res, "a dark cloud fills the diagonal cell 2 across and 2 down",
		BattleZones.cell_dark(state, zone, Vector3i(12, 12, 0)))
	TestFixtures.check(res, "a dark cloud does not fill the cell 3 across",
		not BattleZones.cell_dark(state, zone, Vector3i(13, 10, 0)))
	TestFixtures.check(res, "a sight line touching only the diagonal corner is dark",
		BattleZones.line_dark(state, Vector3(16, 8, z), Vector3(8, 16, z)))
	TestFixtures.check(res, "a sight line half a Pace past the corner stays clear",
		not BattleZones.line_dark(state, Vector3(17, 8, z), Vector3(8, 17, z)))
	_wall(state.battlefield, [Vector2i(11, 11)] as Array[Vector2i], "window")
	TestFixtures.check(res, "an unbroken window between keeps the diagonal cell clear",
		not BattleZones.cell_dark(state, zone, Vector3i(12, 12, 0))
		and not BattleZones.line_dark(state, Vector3(16, 8, z), Vector3(8, 16, z)))


#A wide owner's cloud reaches from its second body cell as far as from the first.
static func _case_second_cell(res: Dictionary) -> void:
	var f: Dictionary = _field(1, WIDE_SIZE)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	var lo_x: int = 99
	var hi_x: int = -99
	for c: Vector3i in zone["cells"]:
		lo_x = mini(lo_x, c.x)
		hi_x = maxi(hi_x, c.x)
	var first: Vector3i = (zone["cells"] as Array)[0]
	var row: int = first.y
	TestFixtures.place(state, merc, Vector2i(hi_x + 2, row))
	TestFixtures.check(res, "a creature 2 Paces past the second body cell is held",
		hi_x > lo_x and BattleZones.contains(state, zone, merc), "%d %d" % [lo_x, hi_x])
	var single: Dictionary = _field(1)
	var s_state: BattleState = single["state"]
	var s_owner: Monster = single["owner"]
	var s_merc: MercenaryData = (single["mercs"] as Array)[0]
	TestFixtures.place(s_state, s_owner, Vector2i(lo_x, row))
	var small: Dictionary = BattleZones.spawn(s_state, s_owner, _token("noxious", 5), "Noxious Cloud", lines)
	TestFixtures.place(s_state, s_merc, Vector2i(hi_x + 2, row))
	TestFixtures.check(res, "the same spot is out of reach of a one cell owner",
		not BattleZones.contains(s_state, small, s_merc))


static func _case_lives(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var ally: Monster = f["ally"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	var lines: Array[String] = []
	var start: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5, "turn_start"), "Noxious Cloud", lines)
	BattleZones.on_turn_begin(state, ally, lines)
	BattleZones.on_turn_end(state, owner, lines)
	TestFixtures.check(res, "a turn_start cloud lasts while others act", state.zones.has(start))
	BattleZones.on_turn_begin(state, owner, lines)
	TestFixtures.check(res, "a turn_start cloud ends when the owner's next turn begins", not state.zones.has(start))
	var end: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5, "turn_end"), "Noxious Cloud", lines)
	BattleZones.on_turn_end(state, owner, lines)
	TestFixtures.check(res, "a turn_end cloud survives the end of the turn it was made", state.zones.has(end))
	BattleZones.on_turn_begin(state, owner, lines)
	TestFixtures.check(res, "a turn_end cloud survives the next turn start", state.zones.has(end))
	BattleZones.on_turn_end(state, owner, lines)
	TestFixtures.check(res, "a turn_end cloud ends with the owner's next turn", not state.zones.has(end))
	var minute: Dictionary = BattleZones.spawn(state, owner, _token("dark", 5), "Dark Cloud", lines)
	state.round_number = StateInfliction.ROUNDS_PER_MINUTE - 1
	BattleZones.on_round_end(state, lines)
	TestFixtures.check(res, "a minute cloud lasts before its last round", state.zones.has(minute))
	state.round_number = StateInfliction.ROUNDS_PER_MINUTE
	BattleZones.on_round_end(state, lines)
	TestFixtures.check(res, "a minute cloud ends at the round end of its last round",
		not state.zones.has(minute) and state.dark_zone_count == 0)
	state.round_number = 1
	var held: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5, "turn_end"), "Noxious Cloud", lines)
	var timed: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	owner.is_dead = true
	state.round_number = 2
	BattleZones.on_round_end(state, lines)
	owner.is_dead = false
	TestFixtures.check(res, "a dead owner's turn cloud ends at the next round end", not state.zones.has(held))
	TestFixtures.check(res, "a dead owner's minute cloud stays", state.zones.has(timed))
	TestFixtures.place(state, merc, Vector2i(11, 10))
	TestFixtures.place(state, owner, FAR)
	TestFixtures.check(res, "the cloud stays where it was made when the owner walks off",
		BattleZones.contains(state, timed, merc) and not BattleZones.contains(state, timed, owner))


static func _case_noxious(res: Dictionary) -> void:
	var f: Dictionary = _field(2)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var ally: Monster = f["ally"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	TestFixtures.place(state, ally, Vector2i(11, 10))
	TestFixtures.place(state, mercs[0], Vector2i(10, 11))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	TestFixtures.check(res, "the owner is never checked", BattleZones.noxious_zone_for(state, owner).is_empty())
	TestFixtures.check(res, "the owner's ally is checked", BattleZones.noxious_zone_for(state, ally) == zone)
	var resist: Dictionary = BattleZones.poison_resist()
	TestFixtures.check(res, "the Poisoned resist is Vigor against 2",
		String(resist["stat"]) == "vigor" and int(resist["trial"]) == 2, str(resist))
	var merc: MercenaryData = mercs[0]
	var hp: int = merc.current_hp
	lines.clear()
	BattleZones.resolve_noxious(state, zone, merc, {"successes": 2, "passed": true}, lines)
	TestFixtures.check(res, "a passed resist leaves no state and logs the resist",
		not _poisoned(merc) and TestFixtures.count_lines(lines, "resists the Noxious Cloud!") == 1, str(lines))
	BattleZones.resolve_noxious(state, zone, merc, {"successes": 1, "passed": false}, lines)
	TestFixtures.check(res, "failing by 1 poisons and deals nothing", _poisoned(merc) and merc.current_hp == hp,
		"%d %d" % [hp, merc.current_hp])
	var other: MercenaryData = mercs[1]
	TestFixtures.place(state, other, Vector2i(9, 10))
	var other_hp: int = other.current_hp
	BattleZones.resolve_noxious(state, zone, other, {"successes": 0, "passed": false}, lines)
	TestFixtures.check(res, "failing by 2 deals the Toxic point and poisons",
		_poisoned(other) and other.current_hp < other_hp, "%d %d" % [other_hp, other.current_hp])
	var second: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 7), "Noxious Cloud", lines)
	TestFixtures.check(res, "two clouds over one creature give one check from the older cloud",
		BattleZones.zones_holding(state, ally, "noxious").size() == 2 and BattleZones.noxious_zone_for(state, ally) == zone
		and BattleZones.noxious_zone_for(state, ally) != second)
	BattleZones.disperse(state, "", lines)
	BattleZones.spawn(state, owner, _token("dark", 5), "Dark Cloud", lines)
	lines.clear()
	BattleZones.on_turn_start(state, ally, lines)
	TestFixtures.check(res, "a dark cloud makes no check at turn start", lines.is_empty(), str(lines))


static func _case_noxious_immunity(res: Dictionary) -> void:
	var f: Dictionary = _field(3)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	for i: int in range(3):
		TestFixtures.place(state, mercs[i], Vector2i(9 + i, 11))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	var both: MercenaryData = mercs[0]
	both.passive_effects.append("immune:poisoned")
	both.passive_effects.append("immune:toxic")
	lines.clear()
	BattleZones.on_turn_start(state, both, lines)
	TestFixtures.check(res, "immune to Poisoned and Toxic skips the check",
		BattleZones.noxious_zone_for(state, both) == zone and lines.is_empty() and not _poisoned(both), str(lines))
	var no_state: MercenaryData = mercs[1]
	no_state.passive_effects.append("immune:poisoned")
	var hp: int = no_state.current_hp
	BattleZones.resolve_noxious(state, zone, no_state, {"successes": 0, "passed": false}, lines)
	TestFixtures.check(res, "immune to Poisoned alone still takes the Toxic point",
		not _poisoned(no_state) and no_state.current_hp < hp, "%d %d" % [hp, no_state.current_hp])
	var no_toxic: MercenaryData = mercs[2]
	no_toxic.passive_effects.append("immune:toxic")
	hp = no_toxic.current_hp
	BattleZones.resolve_noxious(state, zone, no_toxic, {"successes": 0, "passed": false}, lines)
	TestFixtures.check(res, "immune to Toxic alone is poisoned and takes nothing",
		_poisoned(no_toxic) and no_toxic.current_hp == hp, "%d %d" % [hp, no_toxic.current_hp])


#A low obstacle between the cloud's cells and a creature gives one Enhanced die on the resist.
static func _case_noxious_cover(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	TestFixtures.place(state, owner, Vector2i(5, 5))
	TestFixtures.place(state, merc, Vector2i(9, 5))
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 12), "Noxious Cloud", lines)
	TestFixtures.check(res, "no cover gives no Enhanced die",
		BattleZones.contains(state, zone, merc) and BattleZones.cover_enhancements(state, zone, merc) == 0)
	_wall(state.battlefield, [Vector2i(7, 5)] as Array[Vector2i], "obstacle", 1.0)
	TestFixtures.check(res, "partial cover from the cloud's cells gives one Enhanced die",
		BattleZones.contains(state, zone, merc) and BattleZones.cover_enhancements(state, zone, merc) == 1)
	merc.stats["size"] = 4
	state.battlefield.los_version += 1
	TestFixtures.check(res, "a body taller than the low obstacle gets no Enhanced die",
		BattleZones.contains(state, zone, merc) and BattleZones.cover_enhancements(state, zone, merc) == 0)


static func _case_disperse_preview(res: Dictionary) -> void:
	var f: Dictionary = _field(2)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var ally: Monster = f["ally"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	TestFixtures.place(state, ally, Vector2i(10, 12))
	TestFixtures.place(state, mercs[0], Vector2i(11, 10))
	var preview: Dictionary = BattleZones.preview(state, owner, _token("noxious", 5))
	TestFixtures.check(res, "a preview counts one enemy and one ally in the would-be cloud",
		int(preview["enemies"]) == 1 and int(preview["allies"]) == 1, str(preview))
	TestFixtures.check(res, "a preview makes no zone", state.zones.is_empty())
	var lines: Array[String] = []
	BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	BattleZones.spawn(state, owner, _token("dark", 5), "Dark Cloud", lines)
	BattleZones.spawn(state, owner, _token("noxious", 7), "Noxious Cloud", lines)
	lines.clear()
	var removed: int = BattleZones.disperse(state, "noxious", lines)
	TestFixtures.check(res, "disperse by kind removes those zones and logs each",
		removed == 2 and lines.size() == 2 and state.zones.size() == 1 and state.dark_zone_count == 1, str(lines))
	TestFixtures.check(res, "disperse of every kind clears the dark count",
		BattleZones.disperse(state, "", lines) == 1 and state.zones.is_empty() and state.dark_zone_count == 0)


#Mercs on a row with a Dark Cloud over the middle.
static func _case_darkness(res: Dictionary) -> void:
	var f: Dictionary = _field(4)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var ally: Monster = f["ally"]
	var mercs: Array = f["mercs"]
	var a: MercenaryData = mercs[0]
	var b: MercenaryData = mercs[1]
	var c: MercenaryData = mercs[2]
	var d: MercenaryData = mercs[3]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	TestFixtures.place(state, a, Vector2i(3, 10))
	TestFixtures.place(state, b, Vector2i(11, 10))
	TestFixtures.place(state, c, Vector2i(18, 10))
	TestFixtures.place(state, d, Vector2i(3, 3))
	TestFixtures.place(state, ally, Vector2i(10, 11))
	var plain_check: Dictionary = LineOfSight.check(state, a, b)
	var plain_from: Dictionary = LineOfSight.check_from(state, state.pos3(a), 0, a.unit_size(), b, a)
	var plain_cells: Dictionary = LineOfSight.cell_to_cell(state, state.pos3(a), 0, 1, state.pos3(b), 0, 1, a)
	TestFixtures.check(res, "without a dark cloud check returns the cached result itself",
		is_same(plain_check, LineOfSight.check(state, a, b)))
	TestFixtures.check(res, "without a dark cloud check_from returns the cached result itself",
		is_same(plain_from, LineOfSight.check_from(state, state.pos3(a), 0, a.unit_size(), b, a)))
	TestFixtures.check(res, "without a dark cloud cell_to_cell returns the cached result itself",
		is_same(plain_cells, LineOfSight.cell_to_cell(state, state.pos3(a), 0, 1, state.pos3(b), 0, 1, a)))
	var seen: Dictionary = ActionTokens.parse_target("enemy:1|seen")
	var could_pick: bool = TargetSpec.can_target(a, ally, seen, state)
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("dark", 5), "Dark Cloud", lines)
	TestFixtures.place(state, owner, FAR)
	var version: int = state.battlefield.los_version
	var out_in: Dictionary = LineOfSight.check(state, a, b)
	TestFixtures.check(res, "a viewer outside cannot see a target inside",
		not bool(out_in["visible"]) and String(out_in.get("blocker", "")) == "darkness", str(out_in))
	TestFixtures.check(res, "a viewer inside cannot see a target outside", not bool(LineOfSight.check(state, b, a)["visible"]))
	TestFixtures.check(res, "a line across the cloud is hidden", not bool(LineOfSight.check(state, a, c)["visible"]))
	TestFixtures.check(res, "a line clear of the cloud stays visible", bool(LineOfSight.check(state, d, c)["visible"]))
	TestFixtures.check(res, "a seen row cannot pick a darkened target",
		could_pick and not TargetSpec.can_target(a, ally, seen, state))
	TestFixtures.place(state, d, Vector2i(12, 10))
	var near: Dictionary = LineOfSight.check(state, b, d)
	TestFixtures.check(res, "a target 1 Pace off inside the cloud stays visible behind partial cover",
		bool(near["visible"]) and String(near.get("cover", "")) == "partial", str(near))
	BattleZones.disperse(state, "dark", lines)
	TestFixtures.check(res, "sight returns when the cloud ends with no version change",
		bool(LineOfSight.check(state, a, b)["visible"]) and state.battlefield.los_version == version)
	TestFixtures.check(res, "the zone record is gone", not state.zones.has(zone))


#Two creatures past a wall inside the cloud's radius keep their sight of each other.
static func _case_dark_wall(res: Dictionary) -> void:
	var f: Dictionary = _field(2)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	var wall: Array[Vector2i] = []
	for y: int in range(5, 16):
		wall.append(Vector2i(12, y))
	_wall(state.battlefield, wall)
	var lines: Array[String] = []
	BattleZones.spawn(state, owner, _token("dark", 9), "Dark Cloud", lines)
	TestFixtures.place(state, owner, FAR)
	TestFixtures.place(state, mercs[0], Vector2i(13, 9))
	TestFixtures.place(state, mercs[1], Vector2i(13, 11))
	TestFixtures.check(res, "a cloud behind a wall does not darken the next room",
		bool(LineOfSight.check(state, mercs[0], mercs[1])["visible"]))
	TestFixtures.place(state, mercs[0], Vector2i(9, 8))
	TestFixtures.place(state, mercs[1], Vector2i(9, 12))
	TestFixtures.check(res, "the same pair on the cloud's side is hidden",
		not bool(LineOfSight.check(state, mercs[0], mercs[1])["visible"]))


static func _blind_def() -> MonsterDef:
	var def := MonsterDef.new()
	def.kind = "Zone Beast"
	def.display_name = "Beast"
	def.creature_types.append("Beast")
	def.stat_weights = {"cognition": 1, "dexterity": 1, "vigor": 2, "wile": 1}
	def.size = 3
	def.level_max = 20
	def.movement = {"walk": true, "swim": false, "fly": false, "climb": false, "burrow": false}
	return def


static func _case_blindsight(res: Dictionary) -> void:
	TestFixtures.check(res, "Blindsight is a Stats.tsv row", StatCalculator.has_stat_row("blindsight"))
	TestFixtures.check(res, "Monstrous - Blindsight is a Traits.tsv row",
		DataManager.traits.has(MonsterGenerator.BLINDSIGHT_TRAIT))
	var def: MonsterDef = _blind_def()
	var plain: Monster = MonsterGenerator.generate(def, 4)
	def.trait_names.append(MonsterGenerator.BLINDSIGHT_TRAIT)
	var sensing: Monster = MonsterGenerator.generate(def, 4)
	TestFixtures.check(res, "Monstrous - Blindsight gives 2 Paces per level",
		StateEffects.blindsight_range(sensing) == 8 and StateEffects.blindsight_range(plain) == 0,
		"%d %d" % [StateEffects.blindsight_range(sensing), StateEffects.blindsight_range(plain)])
	StateCascade.apply_state(sensing, "Deafened")
	TestFixtures.check(res, "Deafened ends Blindsight", StateEffects.blindsight_range(sensing) == 0)
	var f: Dictionary = _field(3)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var viewer: Monster = f["ally"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	var lines: Array[String] = []
	BattleZones.spawn(state, owner, _token("dark", 5), "Dark Cloud", lines)
	TestFixtures.place(state, owner, FAR)
	viewer.passive_effects.append(StateEffects.BLINDSIGHT_TOKEN)
	viewer.stats["blindsight"] = 6
	TestFixtures.place(state, viewer, Vector2i(6, 10))
	TestFixtures.place(state, mercs[0], Vector2i(11, 10))
	TestFixtures.place(state, mercs[1], Vector2i(18, 10))
	TestFixtures.check(res, "Blindsight sees a target inside the cloud within range",
		bool(LineOfSight.check(state, viewer, mercs[0])["visible"]))
	TestFixtures.check(res, "Blindsight does not see past its range",
		not bool(LineOfSight.check(state, viewer, mercs[1])["visible"]))
	TestFixtures.place(state, viewer, Vector2i(10, 10))
	TestFixtures.place(state, mercs[2], Vector2i(15, 10))
	TestFixtures.check(res, "Blindsight inside the cloud sees a target outside within range",
		bool(LineOfSight.check(state, viewer, mercs[2])["visible"]))


static func _case_wind(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	var lines: Array[String] = []
	BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	BattleZones.spawn(state, owner, _token("dark", 5), "Dark Cloud", lines)
	lines.clear()
	BattleZones.on_round_end(state, lines)
	TestFixtures.check(res, "without wind the clouds stay", state.zones.size() == 2 and lines.is_empty(), str(lines))
	var outdoor: BattlefieldArea = state.battlefield
	state.battlefield = TestFixtures.interior_field({0: 0.0})
	BattleZones.set_wind(state, true)
	BattleZones.on_round_end(state, lines)
	TestFixtures.check(res, "wind indoors leaves the clouds", state.zones.size() == 2 and lines.is_empty(), str(lines))
	state.battlefield = outdoor
	BattleZones.on_round_end(state, lines)
	TestFixtures.check(res, "a strong wind outdoors removes both kinds", state.zones.is_empty() and state.dark_zone_count == 0)
	TestFixtures.check(res, "the wind logs one line", lines.size() == 1 and lines[0] == BattleZones.WIND_LINE, str(lines))


static func _case_loop_noxious(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var merc: MercenaryData = f["mercs"][0]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	TestFixtures.place(state, merc, Vector2i(10, 11))
	var lines: Array[String] = []
	BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	lines.clear()
	AutoBattle.process_start_of_turn_states(merc, state, lines)
	TestFixtures.check(res, "a merc turn inside a cloud makes the Noxious check",
		_poisoned(merc) or TestFixtures.count_lines(lines, "resists the Noxious Cloud!") == 1, str(lines))


static func _case_loop_owner_turn(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	var lines: Array[String] = []
	BattleZones.spawn(state, owner, _token("dark", 5, "turn_start"), "Dark Cloud", lines)
	AutoBattle._begin_turn(owner, state, lines)
	TestFixtures.check(res, "the owner's turn start removes a turn start cloud", state.zones.is_empty(), str(state.zones.size()))
	BattleZones.spawn(state, owner, _token("dark", 5, "turn_end"), "Dark Cloud", lines)
	AutoBattle._begin_turn(owner, state, lines)
	TestFixtures.check(res, "a turn end cloud stays through the owner's turn start", state.zones.size() == 1, "")
	AutoBattle._end_turn(owner, state, lines, false)
	TestFixtures.check(res, "the owner's turn end removes a turn end cloud", state.zones.is_empty(), str(state.zones.size()))


static func _case_loop_round(res: Dictionary) -> void:
	var f: Dictionary = _field(1)
	var state: BattleState = f["state"]
	var owner: Monster = f["owner"]
	TestFixtures.place(state, owner, Vector2i(10, 10))
	state.turn_queue.clear()
	var lines: Array[String] = []
	var zone: Dictionary = BattleZones.spawn(state, owner, _token("noxious", 5), "Noxious Cloud", lines)
	zone["expires_round"] = state.round_number + 1
	BattleZones.spawn(state, owner, _token("dark", 5, "minutes", 10), "Dark Cloud", lines)
	AutoBattle._stale_rounds = 0
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = 0
	await AutoBattle.step_round(state)
	TestFixtures.check(res, "the round end removes an expired cloud and keeps a live one", state.zones.size() == 1
		and String(state.zones[0]["kind"]) == "dark", str(state.zones.size()))
	BattleZones.set_wind(state, true)
	AutoBattle._stale_rounds = 0
	await AutoBattle.step_round(state)
	TestFixtures.check(res, "a strong wind at the round end scatters the clouds", state.zones.is_empty(), str(state.zones.size()))
	AutoBattle._stale_rounds = 0
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = 0
	AutoBattle._stalemate_end = ""


#A Size 6 creature's Advantage Attack with a sheet area row also strikes the other foes in the shape, never its ally.
static func _case_reaction_shapes(res: Dictionary) -> void:
	for row_name: String in ["Slash", "Tail Whip"]:
		var d: Dictionary = _field(2, 6)
		var state: BattleState = d["state"]
		var owner: Monster = d["owner"]
		var row: ActionData = ActionSheet.build_action(ActionSheet.row(row_name))
		owner.action_set = MercActionSet.new()
		owner.action_set.actions.append(row)
		owner.current_ep = 3
		var at := Vector2i(10, 10)
		var fp: int = owner.footprint_paces()
		var mover: Battler = d["mercs"][0]
		var other: Battler = d["mercs"][1]
		TestFixtures.place(state, owner, at)
		TestFixtures.place(state, mover, at + Vector2i(fp, 0))
		TestFixtures.place(state, other, at + Vector2i(fp, 1) if row_name == "Slash" else at + Vector2i(fp + 1, 0))
		TestFixtures.place(state, d["ally"], at + Vector2i(fp, -1))
		var lines: Array[String] = ReactionScorer.react(owner, mover, state, 0, 1)
		TestFixtures.check(res, "a Size 6 %s Advantage Attack also strikes the other foe in its shape" % row_name,
			TestFixtures.has_line(lines, "uses " + row_name) and TestFixtures.has_line(lines, "v [color=white]" + _first(other))
			and not TestFixtures.has_line(lines, "v [color=white]" + _first(d["ally"])), str(lines))


static func _first(b: Battler) -> String:
	return b.merc_name.split(" ")[0]
