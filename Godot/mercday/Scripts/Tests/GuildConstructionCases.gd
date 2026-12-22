class_name GuildConstructionCases

#Construction on the clock: due jobs complete in order, the clock tick drives them, the notification row, the
#Train Station and Stables completion calls, the default loadout's rail and a job surviving a save.


static func run(res: Dictionary) -> void:
	GuildHallState.clear()
	GuildBuild.reset()
	_case_tick(res)
	_case_clock(res)
	_case_notification(res)
	_case_saved_job(res)
	if MapData.routes() != null and MapData.block_level() != null:
		_case_hooks(res)
	else:
		TestFixtures.check(res, "the construction hooks have a baked network to work on", false, "no bake")
	GuildHallSetup.reset()
	GuildRailLink.sync(MapData.routes())
	MapTerrainPatch.clear()


static func _kathaya() -> int:
	return GuildSites.nation_id("Kathaya")


static func _case_tick(res: Dictionary) -> void:
	var k: int = _kathaya()
	GuildBuild.reset()
	var seen: Array = []
	var hook: Callable = func(key: StringName, lv: int) -> void: seen.append([key, lv])
	GuildConstruction.completed_hooks.append(hook)
	GuildBuild.start_upgrade(&"gym", 1000, k)
	GuildBuild.start_upgrade(&"library", 0, k)
	var early: Array[Dictionary] = GuildConstruction.tick(2000, false)
	var due: Array[Dictionary] = GuildConstruction.tick(3880, false)
	GuildConstruction.completed_hooks.erase(hook)
	TestFixtures.check(res, "a tick completes only jobs whose end minute has passed, earliest first", early.is_empty()
		and due.size() == 2 and due[0]["key"] == &"library" and due[1]["key"] == &"gym"
		and GuildBuild.level(&"gym") == 1 and GuildBuild.level(&"library") == 1 and not GuildBuild.any_job(), "%s" % [due])
	TestFixtures.check(res, "completion hooks hear each part and level", seen.size() == 2 and seen[1] == [&"gym", 1],
		"%s" % [seen])
	GuildBuild.reset()


static func _case_clock(res: Dictionary) -> void:
	var clock: ClockRunner = ClockRunner.new()
	GuildBuild.reset()
	GuildBuild.start_upgrade(&"sauna", 0, _kathaya())
	GuildConstruction.attach(clock)
	clock.ticked.emit(0, 2879)
	var before: int = GuildBuild.level(&"sauna")
	clock.ticked.emit(2879, 2880)
	var after: int = GuildBuild.level(&"sauna")
	GuildConstruction.detach()
	clock.free()
	TestFixtures.check(res, "the clock tick completes a job when its end minute comes", before == 0 and after == 1
		and not GuildBuild.is_busy(&"sauna"), "before %d after %d" % [before, after])
	GuildBuild.reset()


static func _case_notification(res: Dictionary) -> void:
	GuildBuild.reset()
	GuildBuild.apply_loadout({&"tavern": 1})
	GuildBuild.start_upgrade(&"barracks", 0, _kathaya())
	GuildBuild.start_upgrade(&"beds", 0, _kathaya())
	GuildConstruction.tick(2880)
	var row: NotificationData = NotificationCenter.latest(NotificationData.TYPE_GUILD_BUILT,
		GuildConstruction.trigger_id(&"barracks", 1))
	var bed_row: NotificationData = NotificationCenter.latest(NotificationData.TYPE_GUILD_BUILT,
		GuildConstruction.trigger_id(&"beds", 1))
	TestFixtures.check(res, "a completion posts an informational Guild row titled Construction Complete", row != null
		and row.title_text() == "Construction Complete" and row.kind == "Guild" and row.name_text() == "Barracks - Level 1"
		and row.urgency == NotificationData.Urgency.INFORMATIONAL and bed_row != null
		and bed_row.name_text() == "Bedroom 1 built", "%s" % [row.snap if row != null else {}])
	TestFixtures.check(res, "a renovation completion names the new stage",
		GuildConstruction.completion_text(&"renovate", 3) == "Renovation: Gilded", "")
	for r: NotificationData in [row, bed_row]:
		if r != null:
			NotificationCenter.items.erase(r)
	NotificationCenter.changed.emit()
	GuildBuild.reset()


static func _case_saved_job(res: Dictionary) -> void:
	GuildBuild.reset()
	GuildBuild.start_upgrade(&"statue", 100, _kathaya())
	var text: String = JSON.stringify(GuildBuild.to_dict())
	GuildBuild.reset()
	GuildBuild.from_dict(JSON.parse_string(text) as Dictionary)
	var done: Array[Dictionary] = GuildConstruction.tick(2980, false)
	TestFixtures.check(res, "a job loaded from a saved dict completes on time", done.size() == 1
		and GuildBuild.level(&"statue") == 1, "%s" % [done])
	GuildBuild.reset()


static func _case_hooks(res: Dictionary) -> void:
	var k: int = _kathaya()
	var site: Dictionary = GuildRailLinkCases._find_site(k, GuildRailLinkCases.FIXTURES["Kathaya"])
	GuildHallState.clear()
	GuildHallSetup.found(site, GuildHallSetup.LOADOUT_ONBOARDING)
	var reserved: bool = GuildHallState.is_placed() and not GuildRailLink.is_built()
	var bare: bool = GuildBuild.level(&"main") == 0 and GuildBuild.level(&"stables") == 0 \
		and GuildBuild.level(&"station") == 0 and GuildBuild.level(&"skydocks") == 0 and not GuildPaths.is_built() \
		and GuildHallState.paths().is_empty()
	TestFixtures.check(res, "onboarding founds every part at 0 with no branch and no paths", reserved and bare, "")
	var stables: bool = GuildBuild.start_upgrade(&"stables", 0)
	GuildConstruction.tick(GuildBuild.minutes_to(&"stables", 1), false)
	TestFixtures.check(res, "finished Stables after an empty founding lay the hall paths",
		stables and GuildBuild.level(&"stables") == 1 and GuildPaths.is_built() and not GuildRailLink.is_built(), "")
	var started: bool = GuildBuild.start_upgrade(&"station", 0)
	GuildConstruction.tick(GuildBuild.minutes_to(&"station", 1), false)
	var net: RouteNetwork = MapData.routes()
	TestFixtures.check(res, "a finished Train Station after an empty founding lays the branch",
		started and GuildBuild.level(&"station") == 1 and GuildRailLink.is_built() and GuildRailLink.hall_station(net) >= 0,
		"started %s built %s" % [started, GuildRailLink.is_built()])
	GuildBuild.start_upgrade(&"stables", 0)
	GuildConstruction.tick(GuildBuild.minutes_to(&"stables", 2), false)
	TestFixtures.check(res, "a finished Stables upgrade keeps the hall and its branch",
		GuildBuild.level(&"stables") == 2 and GuildRailLink.is_built(), "")
	var link_before: Dictionary = GuildHallState.link().duplicate(true)
	TestFixtures.check(res, "a station upgrade above level 1 leaves the built rail link as it was",
		GuildHallSetup.on_station_completed(2) and GuildHallState.link() == link_before, "")
	GuildHallState.clear()
	GuildRailLink.sync(net)
	GuildHallSetup.found(site, GuildHallSetup.LOADOUT_DEFAULT)
	var hall: int = GuildRailLink.hall_station(net)
	TestFixtures.check(res, "the default loadout stands Main Hall 0 and Stables, Train Station and Sky-docks at 1 with rail",
		GuildBuild.level(&"main") == 0 and GuildBuild.level(&"stables") == 1 and GuildBuild.level(&"station") == 1
		and GuildBuild.level(&"skydocks") == 1 and GuildPaths.is_built()
		and not GuildBuild.any_job() and GuildRailLink.is_built() and hall >= 0
		and not net.edges_of(hall, RouteEdge.MODE_TRAIN).is_empty() and GuildBuild.blocked(&"train") == "", "hall %d" % hall)
	GuildHallState.clear()
	GuildRailLink.sync(net)
	var b: int = GuildSites.nation_id("Buern")
	GuildHallSetup.found(GuildAutoPlace.pick(b, GuildHallState.hall_seed()), GuildHallSetup.LOADOUT_DEFAULT)
	TestFixtures.check(res, "the default loadout in Buern skips the banned Train Station and Sky-docks",
		GuildHallState.nation_id() == b and GuildBuild.level(&"stables") == 1 and GuildBuild.level(&"station") == 0
		and GuildBuild.level(&"skydocks") == 0 and not GuildRailLink.is_built() and GuildPaths.is_built(),
		"nation %d" % GuildHallState.nation_id())
	GuildHallState.clear()
	GuildRailLink.sync(net)
