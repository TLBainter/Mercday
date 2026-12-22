class_name GuildBuildCases

#Build rules: the sheets, requirements, nation bans and their pass-through, one job per part, renovation, bedrooms,
#feature blocks, the airship fleet, section levels, benefits and the dict round trip.


static func run(res: Dictionary) -> void:
	GuildBuild.reset()
	_case_sheet(res)
	_case_requirements(res)
	_case_bans(res)
	_case_jobs(res)
	_case_renovate(res)
	_case_bedrooms(res)
	_case_blocked(res)
	_case_levels(res)
	_case_round_trip(res)
	GuildBuild.reset()


static func _n(short_name: String) -> int:
	return GuildSites.nation_id(short_name)


static func _case_sheet(res: Dictionary) -> void:
	var parts: Dictionary = GuildBuild.parts()
	var bad: PackedStringArray = PackedStringArray()
	for id: StringName in parts:
		var p: GuildPartData = parts[id]
		if p.levels.size() != p.max_level or p.part_name == "":
			bad.append(String(id))
	TestFixtures.check(res, "the sheets give 18 parts, each with one level row per level", parts.size() == 18
		and bad.is_empty(), "parts %d bad %s" % [parts.size(), ", ".join(bad)])
	var tavern: GuildPartData = GuildBuild.part(&"tavern")
	var statue: GuildPartData = GuildBuild.part(&"statue")
	TestFixtures.check(res, "level rows add rects to a part or set its rect", tavern.rects_at(3).size() == 4
		and statue.rects_at(3).size() == 1 and statue.rects_at(3)[0] == Rect2i(23, 16, 4, 4) and tavern.rects_at(0).is_empty(),
		"tavern %s statue %s" % [tavern.rects_at(3), statue.rects_at(3)])
	var main: GuildPartData = GuildBuild.part(&"main")
	TestFixtures.check(res, "a base part covers its rect at level 0 and its first row is an upgrade",
		main.rects_at(0).size() == 1 and main.rects_at(0)[0] == main.rect and main.level_text(1) == "Client opinion +5"
		and GuildBuild.part(&"renovate").level_text(1) == "Average", str(main.rects_at(0)))
	TestFixtures.check(res, "a first build takes 2880 minutes and an upgrade 1440, both free",
		GuildBuild.minutes_to(&"gym", 1) == 2880 and GuildBuild.minutes_to(&"gym", 2) == 1440
		and GuildBuild.part(&"gym").cost_to(1) == 0 and GuildBuild.part(&"gym").cost_text_to(1) == "Free", "")


static func _case_requirements(res: Dictionary) -> void:
	var k: int = _n("Kathaya")
	GuildBuild.reset()
	var none: Dictionary = GuildBuild.can_upgrade(&"obstacle", k)
	GuildBuild.apply_loadout({&"gym": 1})
	var gym_only: Dictionary = GuildBuild.can_upgrade(&"obstacle", k)
	GuildBuild.apply_loadout({&"barracks": 1})
	TestFixtures.check(res, "the Obstacle Course needs the Gym and the Barracks", not bool(none["ok"])
		and not bool(gym_only["ok"]) and gym_only["why"] == "Requires Barracks (Level 1)"
		and bool(GuildBuild.can_upgrade(&"obstacle", k)["ok"]), "%s / %s" % [none["why"], gym_only["why"]])
	TestFixtures.check(res, "the Teleportation Tower needs the Sky-docks and the Library in Kathaya",
		GuildBuild.effective_requirements(&"teleport", k) == {&"skydocks": 1, &"library": 1},
		"%s" % [GuildBuild.effective_requirements(&"teleport", k)])
	GuildBuild.reset()
	TestFixtures.check(res, "a part with no requirement opens at level 0", bool(GuildBuild.can_upgrade(&"library", k)["ok"])
		and GuildBuild.can_upgrade(&"stage", k)["why"] == "Requires Tavern (Level 1)", "")


static func _case_bans(res: Dictionary) -> void:
	var z: int = _n("Zukei")
	var v: int = _n("Vaernebo")
	var b: int = _n("Buern")
	var k: int = _n("Kathaya")
	TestFixtures.check(res, "no Train Station without track; Kathaya keeps it", GuildBuild.is_banned(&"station", z)
		and GuildBuild.is_banned(&"station", v) and GuildBuild.is_banned(&"station", b)
		and not GuildBuild.is_banned(&"station", k), "")
	TestFixtures.check(res, "no Sky-docks in Vaernebo or Buern; Zukei and Kathaya keep them",
		GuildBuild.is_banned(&"skydocks", v) and GuildBuild.is_banned(&"skydocks", b)
		and not GuildBuild.is_banned(&"skydocks", z) and not GuildBuild.is_banned(&"skydocks", k), "")
	TestFixtures.check(res, "Zukei Sky-docks need the Stables", GuildBuild.effective_requirements(&"skydocks", z)
		== {&"stables": 1}, "%s" % [GuildBuild.effective_requirements(&"skydocks", z)])
	TestFixtures.check(res, "Vaernebo Teleportation Tower needs the Stables and the Library",
		GuildBuild.effective_requirements(&"teleport", v) == {&"stables": 1, &"library": 1},
		"%s" % [GuildBuild.effective_requirements(&"teleport", v)])
	TestFixtures.check(res, "banned parts leave the tree and refuse with the nation reason",
		not GuildBuild.tree_parts(z).has(&"station") and GuildBuild.tree_parts(k).has(&"station")
		and GuildBuild.can_upgrade(&"station", z)["why"] == "Trains do not run in Zukei"
		and GuildBuild.can_upgrade(&"skydocks", b)["why"] == "Airships may not fly over Buern", "")


static func _case_jobs(res: Dictionary) -> void:
	var k: int = _n("Kathaya")
	GuildBuild.reset()
	var first: bool = GuildBuild.start_upgrade(&"gym", 100, k)
	var again: bool = GuildBuild.start_upgrade(&"gym", 100, k)
	var other: bool = GuildBuild.start_upgrade(&"library", 100, k)
	var j: Dictionary = GuildBuild.job(&"gym")
	TestFixtures.check(res, "one job per part; other parts build alongside", first and not again and other
		and GuildBuild.can_upgrade(&"gym", k)["why"] == "Under construction" and int(j["to"]) == 1
		and int(j["end_min"]) == 2980 and GuildBuild.minutes_left(&"gym", 1000) == 1980, "%s" % [j])
	TestFixtures.check(res, "finishing a job stands the part at its level", GuildBuild.finish_job(&"gym") == 1
		and GuildBuild.level(&"gym") == 1 and not GuildBuild.is_busy(&"gym") and GuildBuild.finish_job(&"gym") == -1, "")
	GuildBuild.apply_loadout({&"gym": 4})
	TestFixtures.check(res, "a maxed part refuses with Fully Upgraded", bool(GuildBuild.can_upgrade(&"gym", k)["max"])
		and not GuildBuild.start_upgrade(&"gym", 0, k), "")
	GuildBuild.reset()


static func _case_renovate(res: Dictionary) -> void:
	var k: int = _n("Kathaya")
	GuildBuild.reset()
	TestFixtures.check(res, "the guild starts Poor at renovate level 0 with the Main Hall at level 0", GuildBuild.stage() == 0
		and GuildBuild.level(&"renovate") == 0 and GuildBuild.max_level(&"renovate") == 3
		and GuildBuild.level(&"main") == 0 and GuildBuild.max_level(&"main") == 3 and GuildBuild.is_built(&"main"), "")
	GuildBuild.start_upgrade(&"library", 0, k)
	TestFixtures.check(res, "renovation waits for every running job", not GuildBuild.start_upgrade(&"renovate", 0, k)
		and GuildBuild.can_upgrade(&"renovate", k)["why"] == "Finish all construction first", "")
	GuildBuild.finish_job(&"library")
	var started: bool = GuildBuild.start_upgrade(&"renovate", 0, k)
	TestFixtures.check(res, "a renovation blocks every other job and contract work", started
		and not GuildBuild.start_upgrade(&"gym", 0, k)
		and GuildBuild.can_upgrade(&"gym", k)["why"] == "Wait for the renovation to finish"
		and GuildBuild.blocked(&"contracts", k) == GuildBuild.BLOCK_RENOVATE, "")
	GuildBuild.finish_job(&"renovate")
	TestFixtures.check(res, "a finished renovation moves to the next stage", GuildBuild.stage() == 1
		and GuildBuild.level(&"renovate") == 1 and GuildBuild.blocked(&"contracts", k) == "", "")
	GuildBuild.reset()


static func _case_bedrooms(res: Dictionary) -> void:
	var k: int = _n("Kathaya")
	GuildBuild.reset()
	var no_tavern: bool = GuildBuild.start_upgrade(&"beds", 0, k)
	GuildBuild.apply_loadout({&"tavern": 1})
	GuildBuild.start_upgrade(&"beds", 0, k)
	var quality_busy: String = str(GuildBuild.can_upgrade(&"bedq", k)["why"])
	GuildBuild.finish_job(&"beds")
	TestFixtures.check(res, "bedrooms need the Tavern; the first bedroom comes at quality 1", not no_tavern
		and GuildBuild.beds() == 1 and GuildBuild.bed_quality() == 1, "beds %d q %d" % [GuildBuild.beds(), GuildBuild.bed_quality()])
	TestFixtures.check(res, "bedroom quality waits for a bedroom under construction",
		quality_busy == "Requires Bedroom (Level 1)" or quality_busy == GuildBuild.WHY_BED_BUSY, quality_busy)
	GuildBuild.start_upgrade(&"beds", 0, k)
	TestFixtures.check(res, "bedroom quality refuses while a second bedroom builds",
		GuildBuild.can_upgrade(&"bedq", k)["why"] == GuildBuild.WHY_BED_BUSY
		and GuildBuild.minutes_to(&"beds", 2) == 2880, str(GuildBuild.can_upgrade(&"bedq", k)["why"]))
	GuildBuild.reset()


static func _case_blocked(res: Dictionary) -> void:
	var k: int = _n("Kathaya")
	GuildBuild.reset()
	TestFixtures.check(res, "level 0 of a travel part blocks its mode", GuildBuild.blocked(&"caravan", k) != ""
		and GuildBuild.blocked(&"train", k) != "" and GuildBuild.blocked(&"airship", k) != ""
		and GuildBuild.blocked(&"teleport", k) != "" and GuildBuild.blocked(&"contracts", k) == "", "")
	TestFixtures.check(res, "level 0 Stables blocks the horse mode", GuildBuild.blocked(&"horse", k) != ""
		and GuildBuild.TRAVEL_PARTS[&"horse"] == &"stables", "")
	GuildBuild.apply_loadout({&"stables": 1, &"station": 1})
	TestFixtures.check(res, "a built Stables opens the horse mode", GuildBuild.blocked(&"horse", k) == "", "")
	TestFixtures.check(res, "built travel parts open their modes", GuildBuild.blocked(&"caravan", k) == ""
		and GuildBuild.blocked(&"train", k) == "", GuildBuild.blocked(&"train", k))
	TestFixtures.check(res, "trains stay blocked in a nation without track",
		GuildBuild.blocked(&"train", _n("Zukei")) == "Trains do not run in Zukei", GuildBuild.blocked(&"train", _n("Zukei")))
	GuildBuild.start_upgrade(&"main", 0, k)
	GuildBuild.start_upgrade(&"stables", 0, k)
	GuildBuild.start_upgrade(&"barracks", 0, k)
	TestFixtures.check(res, "parts under construction block contracts, their mode and storage",
		GuildBuild.blocked(&"contracts", k) == GuildBuild.BLOCK_MAIN
		and GuildBuild.blocked(&"caravan", k) == "Stables is under construction"
		and GuildBuild.blocked(&"storage", k) == "Barracks is under construction", GuildBuild.blocked(&"caravan", k))
	GuildBuild.reset()
	GuildBuild.apply_loadout({&"skydocks": 1})
	var one: int = GuildBuild.fleet()
	var took: bool = GuildBuild.take_airship()
	var out_why: String = GuildBuild.blocked(&"airship", k)
	GuildBuild.apply_loadout({&"skydocks": 5})
	TestFixtures.check(res, "the docks moor 1 airship, 2 at level 5; none docked blocks airships", one == 1 and took
		and out_why == "All 1 airship is out" and GuildBuild.fleet() == 2 and GuildBuild.docked() == 1
		and GuildBuild.blocked(&"airship", k) == "", out_why)
	GuildBuild.reset()


static func _case_levels(res: Dictionary) -> void:
	GuildBuild.reset()
	GuildBuild.apply_loadout({&"main": 2, &"stables": 1, &"gym": 2, &"tavern": 1, &"beds": 2})
	TestFixtures.check(res, "travel section levels leave banned parts out",
		GuildBuild.section_levels(&"travel", _n("Kathaya")) == Vector2i(1, 17)
		and GuildBuild.section_levels(&"travel", _n("Vaernebo")) == Vector2i(1, 8), "")
	TestFixtures.check(res, "benefits read the part levels", GuildBenefits.client_opinion_bonus() == 10
		and is_equal_approx(GuildBenefits.training_speed(&"gym"), 1.25) and GuildBenefits.storage_slots() == 0
		and GuildBenefits.caravan_discount_per_km() == 0, "")
	GuildBuild.reset()


static func _case_round_trip(res: Dictionary) -> void:
	var k: int = _n("Kathaya")
	GuildBuild.reset()
	GuildBuild.apply_loadout({&"main": 2, &"tavern": 1, &"beds": 3, &"skydocks": 1})
	GuildBuild.start_upgrade(&"gym", 500, k)
	GuildBuild.start_upgrade(&"beds", 500, k)
	GuildBuild.take_airship()
	var saved: Dictionary = GuildBuild.to_dict()
	var text: String = JSON.stringify(saved)
	GuildBuild.reset()
	GuildBuild.from_dict(JSON.parse_string(text) as Dictionary)
	TestFixtures.check(res, "the build state survives a JSON dict round trip", JSON.stringify(GuildBuild.to_dict()) == text
		and GuildBuild.level(&"main") == 2 and GuildBuild.beds() == 3 and int(GuildBuild.job(&"gym")["end_min"]) == 3380
		and GuildBuild.docked() == 0, JSON.stringify(GuildBuild.to_dict()))
	GuildBuild.reset()
