class_name GuildStateCases

#Hall state: the anchor before placement, placing once, change hooks, cache resets and the dict round trip.


static func run(res: Dictionary) -> void:
	GuildHallState.clear()
	_case_anchor(res)
	_case_place(res)
	_case_round_trip(res)
	_case_setup(res)
	GuildHallState.clear()


#A site a few px off the Cidmolha label in Suorr; {} when the settlement data is missing.
static func test_site() -> Dictionary:
	var ms: MapSettlements = MapSettlements.load_default()
	var idx: int = ms.index_of_key(&"cidmolha")
	if idx < 0:
		return {}
	var rec: Dictionary = ms.record(idx)
	var img: Vector2 = Vector2(float(rec.get("label_x", 0)), float(rec.get("label_z", 0))) + Vector2(6.0, 6.0)
	return {"origin": Vector2i(img) - Vector2i(40, 45), "img": img, "lo": 5, "hi": 6, "nation": ms.nation_of(idx)}


static func _case_anchor(res: Dictionary) -> void:
	var home: ResolvedLocation = LocationPoint.home()
	var ms: MapSettlements = MapSettlements.load_default()
	var rec: Dictionary = ms.record(ms.index_of_key(&"kahfald"))
	var label: Vector2 = Vector2(float(rec.get("label_x", 0)), float(rec.get("label_z", 0)))
	TestFixtures.check(res, "an unplaced hall reports the anchor place and nation",
		not GuildHallState.is_placed() and GuildHallState.place_name() == "Kahfald"
		and GuildHallState.nation_name() == "Kathaya", "%s / %s" % [GuildHallState.place_name(), GuildHallState.nation_name()])
	TestFixtures.check(res, "an unplaced hall puts home on the anchor settlement label",
		home.kind == &"home" and home.name == "Kahfald" and home.local and home.img_px == label
		and GuildHallState.img() == label, "home %s label %s" % [home.img_px, label])
	TestFixtures.check(res, "the anchor nation id names Kathaya",
		MapNations.short_name_of(GuildHallState.nation_id()) == "Kathaya", "id %d" % GuildHallState.nation_id())


static func _case_place(res: Dictionary) -> void:
	var site: Dictionary = test_site()
	if site.is_empty():
		TestFixtures.check(res, "the Suorr test site resolves", false, "no cidmolha settlement")
		return
	var calls: Array[int] = [0]
	var hook: Callable = func() -> void: calls[0] += 1
	GuildHallState.changed_hooks.append(hook)
	var rev: int = GuildHallState.revision()
	LocationPoint.home()
	var placed: bool = GuildHallState.place(site)
	TestFixtures.check(res, "placing the hall bumps the revision and runs the change hooks once",
		placed and GuildHallState.revision() == rev + 1 and calls[0] == 1, "rev %d calls %d" % [GuildHallState.revision(), calls[0]])
	TestFixtures.check(res, "a placed hall holds its origin, levels and nation",
		GuildHallState.is_placed() and GuildHallState.origin() == site["origin"] and GuildHallState.level_lo() == 5
		and GuildHallState.level_hi() == 6 and GuildHallState.nation_id() == int(site["nation"])
		and GuildHallState.nation_name() == "Suorr", GuildHallState.nation_name())
	TestFixtures.check(res, "a placed hall takes the nearest settlement with a Locations row as its place",
		GuildHallState.place_name() != "Kahfald" and DataManager.locations.has(GuildHallState.place_name()),
		GuildHallState.place_name())
	var home: ResolvedLocation = LocationPoint.home()
	TestFixtures.check(res, "home follows the placed hall at once",
		home.img_px == site["img"] and home.nation == int(site["nation"]) and home.name == GuildHallState.place_name()
		and home.kind == &"home" and home.local, "home %s" % home.img_px)
	var city: int = LocationPoint.home_city()
	var label: Vector2 = LocationPoint.label_px(MapSettlements.load_default().record(city)) if city >= 0 else Vector2(-1, -1)
	var far: Vector2 = home.img_px + Vector2(400.0, 0.0)
	var air: Vector2 = LocationPoint.trip_start(far, "airship")
	TestFixtures.check(res, "a placed hall starts airship trips at its city label and train trips at the hall",
		city >= 0 and air == label and air != home.img_px and LocationPoint.trip_start(far, "train") == home.img_px,
		"city %d air %s label %s hall %s" % [city, air, label, home.img_px])
	var refused: bool = GuildHallState.place({"origin": Vector2i(10, 10), "img": Vector2(10, 10), "nation": 6})
	TestFixtures.check(res, "a placed hall never moves", not refused and GuildHallState.img() == site["img"]
		and calls[0] == 1, "img %s" % GuildHallState.img())
	GuildHallState.set_link({"built": false, "join_line": "trunk_north"})
	TestFixtures.check(res, "setting the link counts as a change", calls[0] == 2
		and str(GuildHallState.link().get("join_line", "")) == "trunk_north", "calls %d" % calls[0])
	GuildHallState.changed_hooks.erase(hook)
	GuildHallState.clear()
	TestFixtures.check(res, "clear returns home to the anchor",
		not GuildHallState.is_placed() and LocationPoint.home().name == "Kahfald" and GuildHallState.link().is_empty(), "")


static func _case_round_trip(res: Dictionary) -> void:
	var site: Dictionary = test_site()
	if site.is_empty():
		return
	site["link"] = {"built": true, "join_line": "trunk_south", "length_px": 88}
	GuildHallState.set_hall_seed(4242)
	GuildHallState.place(site)
	var saved: Dictionary = GuildHallState.to_dict()
	var text: String = JSON.stringify(saved)
	GuildHallState.clear()
	GuildHallState.from_dict(JSON.parse_string(text) as Dictionary)
	TestFixtures.check(res, "the hall state survives a dict round trip through JSON",
		GuildHallState.is_placed() and GuildHallState.origin() == site["origin"] and GuildHallState.img() == site["img"]
		and GuildHallState.level_lo() == 5 and GuildHallState.level_hi() == 6
		and GuildHallState.nation_id() == int(site["nation"]) and GuildHallState.place_name() == str(saved["place_name"])
		and GuildHallState.hall_seed() == 4242 and int(GuildHallState.link().get("length_px", 0)) == 88
		and int(saved["version"]) == GuildHallState.VERSION, "%s" % [GuildHallState.to_dict()])
	TestFixtures.check(res, "home after a load matches the saved site", LocationPoint.home().img_px == site["img"], "")
	GuildHallState.from_dict({"placed": false, "seed": 9})
	TestFixtures.check(res, "an unplaced dict leaves the hall unplaced with its seed",
		not GuildHallState.is_placed() and GuildHallState.hall_seed() == 9 and GuildHallState.place_name() == "Kahfald", "")
	GuildHallState.clear()


static func _case_setup(res: Dictionary) -> void:
	var was: bool = Onboarding.enabled()
	Onboarding.set_enabled(true)
	var mode: StringName = GuildHallSetup.begin(null)
	TestFixtures.check(res, "onboarding leaves the hall unplaced for the player",
		mode == GuildHallSetup.MODE_PLACEMENT and not GuildHallState.is_placed() and GuildHallState.link().is_empty()
		and GuildHallSetup.part_level(GuildHallSetup.PART_STATION) == 0, String(mode))
	Onboarding.set_enabled(false)
	var expect: Dictionary = GuildAutoPlace.pick(GuildHallState.nation_id(), GuildHallState.hall_seed())
	var again: Dictionary = GuildAutoPlace.pick(GuildHallState.nation_id(), GuildHallState.hall_seed())
	var check: Dictionary = GuildSiteCheck.check(expect["origin"])
	mode = GuildHallSetup.begin(null)
	var home: ResolvedLocation = LocationPoint.home()
	TestFixtures.check(res, "the default game places the hall at the seeded pick, a valid Kathaya site, same for a seed",
		mode == GuildHallSetup.MODE_DEFAULT and GuildHallState.is_placed() and GuildHallState.origin() == expect["origin"]
		and again["origin"] == expect["origin"] and home.img_px == Vector2(expect["img"]) and bool(check["ok"])
		and GuildHallState.nation_name() == "Kathaya" and not bool(expect["fallback"]),
		"%s %s %s %s" % [mode, GuildHallState.origin(), home.img_px, check.get("reason", "")])
	TestFixtures.check(res, "the default hall is known by the nearest settlement with a Locations row",
		GuildHallState.place_name() == GuildHallState.nearest_place(home.img_px)
		and DataManager.locations.has(GuildHallState.place_name()) and home.name == GuildHallState.place_name(),
		GuildHallState.place_name())
	TestFixtures.check(res, "the default game starts with Main Hall 0, Stables, Train Station and Sky-docks and lays the rail",
		GuildHallSetup.part_level(GuildHallSetup.PART_MAIN) == 0 and GuildHallSetup.part_level(GuildHallSetup.PART_STABLES) == 1
		and GuildHallSetup.part_level(GuildHallSetup.PART_STATION) == 1
		and GuildHallSetup.part_level(GuildHallSetup.PART_SKYDOCKS) == 1 and GuildHallSetup.rail_ready()
		and GuildRailLink.is_built(), "%s" % [GuildHallState.link().get("reason", "")])
	GuildHallState.clear()
	GuildRailLink.sync(MapData.routes())
	GuildBuild.reset()
	var main_part: GuildPartData = GuildBuild.part(GuildHallSetup.PART_MAIN)
	TestFixtures.check(res, "founding the hall costs the Main Hall level 1 sheet price",
		main_part != null and not main_part.levels.is_empty()
		and int(GuildBuild.can_upgrade(GuildHallSetup.PART_MAIN)["cost"]) == int(main_part.levels[0].get("cost", -1)), "")
	GuildHallState.place(test_site())
	Onboarding.set_enabled(true)
	Onboarding.finish(Onboarding.STEP_PLACE_HALL)
	GuildHallSetup.reset()
	TestFixtures.check(res, "a new game unplaces the hall and starts onboarding over",
		not GuildHallState.is_placed() and GuildHallState.link().is_empty() and Onboarding.enabled()
		and Onboarding.step() == Onboarding.STEP_PLACE_HALL and GuildHallSetup.part_level(GuildHallSetup.PART_MAIN) == 0,
		"")
	Onboarding.set_enabled(was)
	GuildHallState.clear()
