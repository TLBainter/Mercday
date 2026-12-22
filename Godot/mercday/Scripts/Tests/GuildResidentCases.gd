class_name GuildResidentCases

#Guild hall residents without a scene: room capacity, the rotation assignment, room status and the walker room rects.

const NOW: int = 1_800_000_000


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	cases(res)
	return TestFixtures.summarize(res, "GUILD RESIDENTS")


static func cases(res: Dictionary) -> void:
	GuildBuild.reset()
	_case_capacity(res)
	_case_assign(res)
	_case_overflow(res)
	_case_resting(res)
	_case_sparring(res)
	_case_busy(res)
	_case_rotation(res)
	_case_status(res)
	_case_occupants(res)
	_case_walker_rects(res)
	GuildBuild.reset()


static func _crowd(n: int, resting: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in n:
		out.append(GuildResidents.entry(100 + i * 7, "Merc%d Last" % i, "", i < resting))
	return out


static func _load(levels: Dictionary, jobs: Dictionary = {}) -> void:
	GuildBuild.from_dict({"levels": levels, "jobs": jobs})


static func _count(assignment: Dictionary) -> int:
	var n: int = 0
	for key: Variant in assignment:
		n += (assignment[key] as Array).size()
	return n


static func _over_cap(assignment: Dictionary) -> String:
	for key: Variant in assignment:
		if (assignment[key] as Array).size() > GuildResidents.capacity(str(key)):
			return str(key)
	return ""


static func _case_capacity(res: Dictionary) -> void:
	_load({&"gym": 2, &"beds": 2})
	TestFixtures.check(res, "the Main Hall holds 12 at its build level 0", GuildResidents.capacity("main") == 12,
		"main %d" % GuildResidents.capacity("main"))
	TestFixtures.check(res, "a built room holds its level row and an unbuilt one holds nobody",
		GuildResidents.capacity("gym") == 4 and GuildResidents.capacity("library") == 0,
		"gym %d library %d" % [GuildResidents.capacity("gym"), GuildResidents.capacity("library")])
	TestFixtures.check(res, "a built bedroom holds one and a bedroom past the count holds nobody",
		GuildResidents.capacity("bed:2") == 1 and GuildResidents.capacity("bed:3") == 0,
		"bed2 %d bed3 %d" % [GuildResidents.capacity("bed:2"), GuildResidents.capacity("bed:3")])
	TestFixtures.check(res, "the plaza holds anyone", GuildResidents.capacity(GuildResidents.KEY_PLAZA) > 1000, "")
	TestFixtures.check(res, "speed rises with the room level", is_equal_approx(GuildResidents.speed_of("gym"), 1.25)
		and is_equal_approx(GuildResidents.speed_of("main"), 1.0), "gym %.2f" % GuildResidents.speed_of("gym"))


static func _case_assign(res: Dictionary) -> void:
	_load({&"gym": 1, &"library": 1, &"tavern": 1})
	var crowd: Array[Dictionary] = _crowd(9)
	var a: Dictionary = GuildResidents.assign(crowd, NOW)
	var shuffled: Array[Dictionary] = crowd.duplicate()
	shuffled.reverse()
	var b: Dictionary = GuildResidents.assign(shuffled, NOW)
	TestFixtures.check(res, "the same residents in any order at the same time take the same rooms", a == b, "%s / %s" % [a, b])
	TestFixtures.check(res, "every resident takes exactly one room", _count(a) == 9
		and GuildResidents.room_of(100, a) != "" and GuildResidents.room_of(1, a) == "", str(a))
	TestFixtures.check(res, "no resident is placed in an unbuilt room", not a.has("sauna") and not a.has("stage"), str(a))
	TestFixtures.check(res, "an empty roster places nobody", GuildResidents.assign(_crowd(0), NOW).is_empty(), "")


static func _case_overflow(res: Dictionary) -> void:
	_load({&"gym": 1})
	var a: Dictionary = GuildResidents.assign(_crowd(20), NOW)
	var plaza: int = (a.get(GuildResidents.KEY_PLAZA, []) as Array).size()
	TestFixtures.check(res, "rooms never pass their capacity", _over_cap(a) == "", "over %s in %s" % [_over_cap(a), a])
	TestFixtures.check(res, "residents past every capacity stand on the plaza", plaza == 5 and _count(a) == 20,
		"plaza %d of %d" % [plaza, _count(a)])


static func _case_resting(res: Dictionary) -> void:
	_load({&"beds": 1, &"tavern": 1, &"gym": 1})
	var a: Dictionary = GuildResidents.assign(_crowd(4, 2), NOW)
	TestFixtures.check(res, "a resting merc takes a bedroom, the next one the Tavern",
		GuildResidents.room_of(100, a) == "bed:1" and GuildResidents.room_of(107, a) == "tavern", str(a))
	_load({&"gym": 1})
	a = GuildResidents.assign(_crowd(2, 2), NOW)
	TestFixtures.check(res, "without bedrooms or Tavern resting mercs take the Main Hall",
		GuildResidents.room_of(100, a) == "main" and GuildResidents.room_of(107, a) == "main", str(a))


static func _case_sparring(res: Dictionary) -> void:
	_load({&"sparring": 1})
	var alone: bool = false
	var paired: bool = false
	for i: int in 40:
		var now: int = NOW + i * GuildResidents.ROTATE_SEC
		alone = alone or GuildResidents.assign(_crowd(1), now).has("sparring")
		paired = paired or GuildResidents.assign(_crowd(2), now).has("sparring")
	TestFixtures.check(res, "a lone resident never spars and two residents do in some rotation", not alone and paired,
		"alone %s paired %s" % [alone, paired])


static func _case_busy(res: Dictionary) -> void:
	_load({&"gym": 1, &"beds": 2, &"bedq": 1}, {"gym": {"to": 2, "start_min": 0, "end_min": 999999},
		"bedq": {"to": 2, "start_min": 0, "end_min": 999999}})
	var bad: bool = false
	for i: int in 20:
		var a: Dictionary = GuildResidents.assign(_crowd(6, 2), NOW + i * GuildResidents.ROTATE_SEC)
		bad = bad or a.has("gym") or a.has("bed:1") or a.has("bed:2")
	TestFixtures.check(res, "a room under construction and bedrooms under a quality raise hold nobody", not bad
		and not GuildResidents.rooms().has(&"gym") and GuildResidents.bed_keys().is_empty(), str(GuildResidents.rooms()))


static func _case_rotation(res: Dictionary) -> void:
	_load({&"gym": 3, &"library": 3, &"tavern": 3, &"rec": 3, &"sauna": 3})
	var crowd: Array[Dictionary] = _crowd(1)
	var seen: Dictionary = {}
	var steady: bool = true
	for i: int in 30:
		var t: int = NOW - posmod(NOW, GuildResidents.ROTATE_SEC) + i * GuildResidents.ROTATE_SEC
		var key: String = GuildResidents.room_of(100, GuildResidents.assign(crowd, t))
		steady = steady and key == GuildResidents.room_of(100, GuildResidents.assign(crowd, t + 119))
		seen[key] = true
	TestFixtures.check(res, "a resident keeps a room through the rotation and moves between rotations", steady
		and seen.size() >= 3, "rooms %s steady %s" % [seen.keys(), steady])
	TestFixtures.check(res, "the next rotation counts down from 120 s", GuildResidents.seconds_to_rotate(1200) == 120
		and GuildResidents.seconds_to_rotate(1201) == 119, "")


static func _case_status(res: Dictionary) -> void:
	var got: Array[String] = [GuildResidents.status_of("bed:1", false), GuildResidents.status_of("gym", false),
		GuildResidents.status_of("tavern", false), GuildResidents.status_of("barracks", false),
		GuildResidents.status_of("main", true)]
	TestFixtures.check(res, "bedrooms rest, stat rooms train, social rooms chat and the rest prepare; resting wins",
		got == ["Resting", "Training", "Chatting", "Preparing", "Resting"], str(got))
	TestFixtures.check(res, "status colours follow the status", GuildResidents.STATUS_COLORS["Training"] == Color("#6cc36a")
		and GuildResidents.STATUS_COLORS["Resting"] == Color("#9cc6ef"), "")


static func _case_occupants(res: Dictionary) -> void:
	_load({&"sparring": 1, &"beds": 1, &"gym": 2})
	var crowd: Array[Dictionary] = [GuildResidents.entry(1, "Ada Stone", "", false),
		GuildResidents.entry(2, "Bran Holt", "", false), GuildResidents.entry(3, "Cael Wynn", "", true)]
	var a: Dictionary = {"sparring": [1, 2], "bed:1": [3], "gym": [1]}
	var spar: Array[Dictionary] = GuildResidents.occupants("sparring", crowd, a, NOW)
	var bed: Array[Dictionary] = GuildResidents.occupants("bed:1", crowd, a, NOW)
	var gym: Array[Dictionary] = GuildResidents.occupants("gym", crowd, a, NOW)
	TestFixtures.check(res, "sparring names the partner by first name", spar.size() == 2
		and str(spar[0]["activity"]) == "Sparring with Bran" and str(spar[1]["activity"]) == "Sparring with Ada",
		str(spar))
	TestFixtures.check(res, "a bedroom shows the hours to full and no stat", bed.size() == 1
		and str(bed[0]["activity"]).begins_with("Resting - ") and float(bed[0]["progress"]) < 0.0, str(bed))
	var g: Dictionary = gym[0] if gym.size() == 1 else {}
	TestFixtures.check(res, "a stat room trains its stat with progress, speed and a mood", str(g.get("stat", "")) == "Vigor"
		and float(g["progress"]) >= 0.0 and float(g["progress"]) < 1.0 and is_equal_approx(float(g["speed"]), 1.25)
		and GuildResidents.MOODS.has(str(g["mood"])) and int(g["remain_min"]) >= 1, str(g))


static func _case_walker_rects(res: Dictionary) -> void:
	_load({&"gym": 1, &"beds": 1})
	var rects: Dictionary = GuildWalkers.room_rects()
	var plaza: Rect2 = GuildKitCommon.rect_units(GuildHall.PLAZA)
	var gym: Rect2 = GuildKitCommon.rect_units(GuildBuild.part(&"gym").rects_at(1)[0])
	TestFixtures.check(res, "walkers stay inside built rooms and the plaza, clear of the walls", rects.has("gym")
		and rects.has("bed:1") and rects.has(GuildResidents.KEY_PLAZA) and not rects.has("library")
		and gym.encloses(rects["gym"] as Rect2) and plaza.encloses(rects[GuildResidents.KEY_PLAZA] as Rect2)
		and (rects["gym"] as Rect2).size.x < gym.size.x, str(rects.keys()))
