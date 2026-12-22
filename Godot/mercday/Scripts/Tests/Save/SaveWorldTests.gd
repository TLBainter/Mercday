extends RefCounted

#Save sections of the guild hall, clock, weather, options and progress, and the campaign half of the save list row.

const HALL_KEYS: Array[String] = ["build", "groups", "hall", "identity", "record", "seats"]
const RECORD_KEYS: Array[String] = ["@class", "@id", "by_month", "failures", "streak", "successes"]
const ROW_KEYS: Dictionary = {
	"guild_name": TYPE_STRING, "logo": TYPE_PACKED_BYTE_ARRAY, "plan": TYPE_STRING, "minute": TYPE_INT,
	"beaten": TYPE_BOOL, "playtime_s": TYPE_INT, "nation": TYPE_STRING, "settlement": TYPE_STRING,
	"difficulty": TYPE_INT, "onboarding": TYPE_BOOL, "debt": TYPE_INT, "mercs": TYPE_INT,
	"contracts_done": TYPE_INT, "notes": TYPE_STRING,
}
const SECTIONS: Array[Array] = [[&"options", &"options"], [&"clock", &"world"], [&"hall", &"guild"],
	[&"weather", &"map"], [&"progress", &"progress"]]
#Every variable each saved class declares. Static variables are missing from the script property list, so the census
#cannot see them; a name that is not listed here fails declared_variables_match_the_table.
const DECLARED: Dictionary = {
	"res://Scripts/Guild/GuildHallState.gd": ["changed_hooks", "_placed", "_origin", "_img", "_lo", "_hi", "_nation",
		"_group", "_place_name", "_seed", "_link", "_paths", "_revision"],
	"res://Scripts/Guild/GuildBuild.gd": ["changed_hooks", "_levels", "_jobs", "_fleet", "_bans"],
	"res://Scripts/Guild/GuildIdentity.gd": ["guild_name", "logo"],
	"res://Scripts/Systems/CampaignClock.gd": ["minutes"],
	"res://Scripts/Systems/CampaignProgress.gd": ["played_before_s", "beaten", "options", "_since_msec"],
	"res://Scripts/Systems/GuildRecord.gd": ["guild", "successes", "failures", "streak", "by_month"],
	"res://Scripts/Systems/IssuerOpinion.gd": ["seats", "group_records"],
	"res://Scripts/Systems/RollingPenalties.gd": ["rolling_penalties", "rolling_penalty_age", "rolling_stat_penalties",
		"rolling_stat_penalty_age", "tradition_batch_counts", "npc_penalties", "npc_penalty_age"],
}
#The keys of the dictionary each of these classes saves.
const DICT_KEYS: Dictionary = {
	"GuildHallState": ["version", "placed", "origin", "img", "lo", "hi", "nation", "group", "place_name", "seed",
		"link", "paths"],
	"GuildBuild": ["version", "levels", "jobs", "fleet"],
	"GuildIdentity": ["guild_name", "logo"],
	"CampaignProgress": ["played_before_s", "beaten", "options"],
	"RollingPenalties": ["counts", "penalties", "age", "stat", "stat_age", "npc", "npc_age"],
}
const DECLARATION: String = "(?m)^(?:@\\w+(?:\\([^)\\n]*\\))?\\s+)*(?:static\\s+)?var\\s+(\\w+)"
const PROBE_SOURCE: String = "extends RefCounted\nstatic var kept: int = 0\nstatic var stray: int = 0\n" \
	+ "var loose: int = 0\nfunc go() -> void:\n\tvar local: int = 0\n"
const MID_DAY_MINUTE: int = 6 * 1440 + 13 * 60 + 25
const WEATHER_STEPS: int = 30


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.new_game()
	SaveParts.clear()
	SaveParts.ensure()
	var ticking: bool = GameState.clock.is_processing()
	GameState.clock.set_process(false)
	_case_identity(res)
	_case_progress(res)
	_case_registry(res)
	_case_round_trip(res)
	_case_meta_row(res)
	_case_hold(res)
	_case_camera(res, host)
	_case_census(res)
	_case_airship_fleet(res)
	_case_build_malformed(res)
	_blank()
	GameState.clock.set_process(ticking)
	SaveParts.clear()
	return TestFixtures.summarize(res, "SAVE WORLD")


#Airship records and the run's airship fields survive a save; a save that kept only the out count loads into records.
static func _case_airship_fleet(res: Dictionary) -> void:
	_blank()
	GuildBuild.from_dict({"version": 1, "levels": {"skydocks": GuildBuild.AIRSHIP_DOUBLE_LEVEL}, "jobs": {},
		"airships_out": 2})
	var old: Array[Dictionary] = GuildBuild.fleet_records()
	var unknown: int = 0
	for rec: Dictionary in old:
		if int(rec["run"]) == GuildBuild.RUN_UNKNOWN and int(rec["state"]) == AirshipTimeline.State.OUT:
			unknown += 1
	TestFixtures.check(res, "an old save with only the out count loads that many airships away",
		old.size() == 2 and unknown == 2 and GuildBuild.docked() == 0, str(old))
	GuildBuild.free_unknown()
	var took: bool = GuildBuild.take_airship(77)
	var moved: bool = GuildBuild.set_airship(77, AirshipTimeline.State.HOVER, Vector2(12.5, 40.0), 300, -1)
	var before: Dictionary = GuildBuild.to_dict()
	GuildBuild.reset()
	GuildBuild.from_dict(SaveKit.round_trip(before))
	var rec: Dictionary = GuildBuild.fleet_records()[0]
	TestFixtures.check(res, "airship records round trip through a save", took and moved
		and GuildBuild.to_dict() == before and int(rec["state"]) == AirshipTimeline.State.HOVER and int(rec["run"]) == 77
		and rec["dock"] == Vector2(12.5, 40.0) and int(rec["since"]) == 300 and GuildBuild.docked() == 1, str(rec))
	var run: ActiveRun = ActiveRun.new()
	run.airship_out = true
	run.air_state = AirshipTimeline.State.FERRY
	run.air_dock = Vector2(321.5, 88.0)
	run.air_since = 1120
	run.air_free_minute = 1240
	var data: Dictionary = SaveKit.round_trip(SaveWalk.pack_fields(run, SaveContext.new()))
	var back: ActiveRun = ActiveRun.new()
	SaveWalk.restore_fields(back, data, SaveContext.new())
	TestFixtures.check(res, "the run's airship fields round trip through a save", back.airship_out
		and back.air_state == AirshipTimeline.State.FERRY and back.air_dock == Vector2(321.5, 88.0)
		and back.air_since == 1120 and back.air_free_minute == 1240, str(data.keys()))
	for key: String in ["airship_out", "air_state", "air_dock", "air_since", "air_free_minute"]:
		data.erase(key)
	var bare: ActiveRun = ActiveRun.new()
	SaveWalk.restore_fields(bare, data, SaveContext.new())
	TestFixtures.check(res, "a run saved without airship fields loads with no airship", not bare.airship_out
		and bare.air_state == AirshipTimeline.State.HOME and bare.air_dock == GuildBuild.NO_DOCK
		and bare.air_since == -1 and bare.air_free_minute == -1, "")
	_blank()


#Malformed fleet, record, dock, level and job entries load as free records or are left out.
static func _case_build_malformed(res: Dictionary) -> void:
	_blank()
	var lv: Dictionary = {"skydocks": GuildBuild.AIRSHIP_DOUBLE_LEVEL}
	var hover: int = AirshipTimeline.State.HOVER
	GuildBuild.from_dict({"version": 2, "levels": lv, "jobs": {}, "fleet": 5})
	TestFixtures.check(res, "a fleet that is not a list loads every airship docked",
		GuildBuild.fleet_records().size() == 2 and GuildBuild.docked() == 2, str(GuildBuild.fleet_records()))
	GuildBuild.from_dict({"version": 2, "levels": lv, "jobs": {}, "fleet": ["ship", 7,
		{"state": hover, "run": 77, "dock": [12.5, 40.0], "since": 300, "free": -1}]})
	var kept: Array[Dictionary] = GuildBuild.fleet_records()
	TestFixtures.check(res, "a fleet entry that is not a record is left out and the good record kept",
		kept.size() == 2 and int(kept[0]["run"]) == 77 and kept[0]["dock"] == Vector2(12.5, 40.0)
		and GuildBuild.docked() == 1, str(kept))
	GuildBuild.from_dict({"version": 2, "levels": lv, "jobs": {}, "fleet": [
		{"state": hover, "run": 77, "dock": [12.5], "since": 300, "free": -1},
		{"state": hover, "run": 78, "dock": "dock", "since": 300, "free": -1},
		{"state": hover, "run": 79, "dock": [12.5, {}], "since": 300, "free": -1},
		{"state": [], "run": 80, "dock": [12.5, 40.0], "since": 300, "free": -1}]})
	var odd: Array[Dictionary] = GuildBuild.fleet_records()
	TestFixtures.check(res, "records with a short or odd dock or a field that is not a number load free",
		odd.size() == 2 and GuildBuild.docked() == 2, str(odd))
	GuildBuild.from_dict({"version": 2, "levels": lv, "jobs": {}, "fleet": [
		{"state": 99, "run": 81, "dock": [12.5, 40.0], "since": 300, "free": -1}]})
	var stray: Array[Dictionary] = GuildBuild.fleet_records()
	TestFixtures.check(res, "a record with an unknown state loads free",
		int(stray[0]["state"]) == AirshipTimeline.State.HOME and GuildBuild.docked() == 2, str(stray))
	GuildBuild.from_dict({"version": 2, "levels": 3, "jobs": [1], "fleet": []})
	TestFixtures.check(res, "levels and jobs that are not dictionaries load empty",
		GuildBuild.level(&"skydocks") == 0 and GuildBuild.jobs().is_empty() and GuildBuild.fleet_records().is_empty(), "")
	GuildBuild.from_dict({"version": 2, "levels": {"skydocks": {}, "library": 2},
		"jobs": {"gym": 4, "pool": {}, "beds": {"to": 3, "start_min": [], "end_min": 50},
		"library": {"to": 3, "start_min": 10, "end_min": 50}}})
	TestFixtures.check(res, "a level or job with the wrong shape is left out and the good ones kept",
		GuildBuild.level(&"skydocks") == 0 and GuildBuild.level(&"library") == 2
		and GuildBuild.jobs().keys() == [&"library"], str(GuildBuild.jobs()))
	_blank()


static func _case_identity(res: Dictionary) -> void:
	GuildIdentity.reset()
	var colors: Dictionary = {}
	for c: Color in GuildIdentity.PALETTE:
		colors[c.to_html(false)] = true
	TestFixtures.check(res, "palette_32_distinct", GuildIdentity.PALETTE.size() == 32 and colors.size() == 32,
		"%d entries, %d distinct" % [GuildIdentity.PALETTE.size(), colors.size()])
	TestFixtures.check(res, "palette_greys_run_white_to_black",
		TestFixtures.same_rgb(GuildIdentity.PALETTE[24], Color.WHITE)
		and TestFixtures.same_rgb(GuildIdentity.PALETTE[31], Color.BLACK), "")
	TestFixtures.check(res, "reset_gives_default_name_and_no_logo", GuildIdentity.guild_name == GenConstants.GUILD_NAME
		and GuildIdentity.logo.is_empty() and GuildIdentity.texture() == null, GuildIdentity.guild_name)
	var px: PackedByteArray = _pattern()
	GuildIdentity.set_guild_name("Iron Wolves")
	GuildIdentity.set_logo(px)
	TestFixtures.check(res, "set_guild_name_and_set_logo_take_1024_indexes",
		GuildIdentity.guild_name == "Iron Wolves" and GuildIdentity.logo == px, "")
	GuildIdentity.set_logo(px.slice(0, 100))
	TestFixtures.check(res, "set_logo_refuses_100_bytes", GuildIdentity.logo == px,
		"%d bytes kept" % GuildIdentity.logo.size())
	var tex: ImageTexture = GuildIdentity.texture(2)
	TestFixtures.check(res, "texture_2_is_64_by_64", tex != null and tex.get_width() == 64 and tex.get_height() == 64, "")
	var img: Image = tex.get_image() if tex != null else null
	TestFixtures.check(res, "texture_pixel_0_is_palette_of_logo_0",
		img != null and TestFixtures.same_rgb(img.get_pixel(0, 0), GuildIdentity.PALETTE[px[0]]), "")
	TestFixtures.check(res, "texture_pixels_run_row_by_row",
		img != null and TestFixtures.same_rgb(img.get_pixel(7, 5), GuildIdentity.PALETTE[px[2 * 32 + 3]]), "")
	var same: ImageTexture = GuildIdentity.texture_of(px, 2)
	TestFixtures.check(res, "texture_of_same_array_gives_same_image",
		same != null and img != null and same.get_image().get_data() == img.get_data(), "")
	TestFixtures.check(res, "texture_of_short_array_is_null", GuildIdentity.texture_of(px.slice(0, 100)) == null, "")
	var stored: Dictionary = SaveKit.round_trip({"identity": GuildIdentity.to_dict()})["identity"]
	GuildIdentity.reset()
	GuildIdentity.from_dict(stored)
	TestFixtures.check(res, "identity_dict_round_trip", GuildIdentity.guild_name == "Iron Wolves"
		and GuildIdentity.logo == px, "")
	var given: PackedByteArray = px.duplicate()
	GuildIdentity.set_logo(given)
	given[0] = (given[0] + 1) % GuildIdentity.PALETTE.size()
	var taken: PackedByteArray = GuildIdentity.to_dict()["logo"]
	taken[1] = (taken[1] + 1) % GuildIdentity.PALETTE.size()
	TestFixtures.check(res, "logo_is_copied_going_in_and_coming_out", GuildIdentity.logo == px, "")
	GuildIdentity.set_logo(PackedByteArray())
	TestFixtures.check(res, "empty_logo_clears_the_logo", GuildIdentity.logo.is_empty() and GuildIdentity.texture() == null, "")
	GuildIdentity.reset()


static func _case_progress(res: Dictionary) -> void:
	CampaignProgress.reset()
	TestFixtures.check(res, "progress_defaults", CampaignProgress.played_before_s == 0.0 and not CampaignProgress.beaten
		and CampaignProgress.options.is_empty() and CampaignProgress.playtime_s() == 0, "")
	var opts: Dictionary = {"nation": "Kathaya", "difficulty": 2, "onboarding": true}
	CampaignProgress.played_before_s = 120.5
	CampaignProgress.options = opts.duplicate()
	var earlier: int = CampaignProgress.playtime_s()
	TestFixtures.check(res, "playtime_counts_earlier_sessions", earlier >= 120 and earlier < 125, str(earlier))
	CampaignProgress._since_msec -= 5000
	var later: int = CampaignProgress.playtime_s()
	TestFixtures.check(res, "playtime_grows_with_real_time", later >= earlier + 5, "%d then %d" % [earlier, later])
	var stored: Dictionary = SaveKit.round_trip({"progress": CampaignProgress.to_dict()})["progress"]
	CampaignProgress.reset()
	CampaignProgress.from_dict(stored)
	TestFixtures.check(res, "playtime_never_drops_across_restore",
		CampaignProgress.playtime_s() >= later and CampaignProgress.options == opts,
		"%d then %d" % [later, CampaignProgress.playtime_s()])
	CampaignProgress.from_dict({"beaten": true})
	TestFixtures.check(res, "partial_dict_keeps_the_other_fields", CampaignProgress.beaten
		and CampaignProgress.options == opts and CampaignProgress.played_before_s >= 120.5, "")
	CampaignProgress.reset()


static func _case_registry(res: Dictionary) -> void:
	var files: Array[StringName] = SaveParts.files()
	var missing: Array[String] = []
	for want: StringName in [&"options", &"world", &"guild", &"map", &"progress"]:
		if not files.has(want):
			missing.append(String(want))
	TestFixtures.check(res, "section_files_have_writers", missing.is_empty(), "missing %s" % [missing])
	var links: int = GameState.game_started.get_connections().size()
	var hooked: bool = GameState.game_started.is_connected(GuildIdentity.reset) \
		and GameState.game_started.is_connected(CampaignProgress.reset)
	GuildParts.register()
	TestFixtures.check(res, "game_started_hooks_connect_once",
		hooked and GameState.game_started.get_connections().size() == links, "%d connections" % links)
	GuildIdentity.set_guild_name("Other Guild")
	GuildIdentity.set_logo(_pattern())
	CampaignProgress.beaten = true
	CampaignProgress.options = {"difficulty": 1}
	GameState.game_started.emit()
	TestFixtures.check(res, "new_game_resets_identity_and_progress", GuildIdentity.guild_name == GenConstants.GUILD_NAME
		and GuildIdentity.logo.is_empty() and not CampaignProgress.beaten and CampaignProgress.options.is_empty(), "")


static func _case_round_trip(res: Dictionary) -> void:
	var k: int = GuildSites.nation_id("Kathaya")
	var z: int = GuildSites.nation_id("Zukei")
	var b: int = GuildSites.nation_id("Buern")
	_blank()
	var seat: int = IssuerOpinion.ids()[0]
	var other_seat: int = IssuerOpinion.ids()[1]
	GuildHallState.place(_site(k))
	GuildHallState.set_hall_seed(4242)
	GuildBuild.apply_loadout({&"skydocks": 1})
	var gym: bool = GuildBuild.start_upgrade(&"gym", 100, k)
	var library: bool = GuildBuild.start_upgrade(&"library", 100, k)
	var sent: bool = GuildBuild.take_airship()
	var bans: Array[bool] = _ask_bans(k, z, b)
	GuildRecord.guild.record(true, 1500)
	GuildRecord.guild.record(false, 1500 + 40 * 1440)
	IssuerOpinion.adjust(seat, 2)
	IssuerOpinion.on_success(seat, 2000, false)
	IssuerOpinion.on_fail(other_seat, 2100)
	GuildIdentity.set_guild_name("Iron Wolves")
	GuildIdentity.set_logo(_pattern())
	CampaignProgress.options = {"nation": "Kathaya", "difficulty": 2, "onboarding": true}
	CampaignProgress.beaten = true
	CampaignProgress.played_before_s = 3600.25
	RollingPenalties.rolling_penalties["lifepath"]["Soldier"] = 2.5
	RollingPenalties.rolling_penalty_age["lifepath"]["Soldier"] = 3
	RollingPenalties.rolling_stat_penalties["heritage"]["wile"] = 1.0 / 3.0
	RollingPenalties.npc_penalties["ancestry"]["Elf"] = 0.1
	RollingPenalties.tradition_batch_counts["Ritual"] = 3
	var weather: Dictionary = _step_weather()
	CampaignClock.minutes = MID_DAY_MINUTE
	GameState.set_speed(ClockRunner.Speed.FAST)
	var hall_before: Dictionary = GuildHallState.to_dict()
	var build_before: Dictionary = GuildBuild.to_dict()
	var seats_before: Dictionary = IssuerOpinion.seats.duplicate(true)
	var penalties_before: Dictionary = RollingPenalties.snapshot()
	var group: String = IssuerOpinion.group_of(seat)
	var first: Dictionary = _pack()

	_blank()
	GuildBuild._bans["%s:%d" % [GuildBuild.PART_STATION, z]] = not bans[2]
	var blank_ok: bool = not GuildHallState.is_placed() and GuildBuild.jobs().is_empty() and CampaignClock.now() == 0 \
		and GuildIdentity.guild_name == GenConstants.GUILD_NAME and not CampaignProgress.beaten \
		and RollingPenalties.tradition_batch_counts.is_empty() and GuildRecord.guild.successes == 0
	var hits: Array[int] = [0, 0]
	var on_hall: Callable = func() -> void: hits[0] += 1
	var on_build: Callable = func() -> void: hits[1] += 1
	GuildHallState.changed_hooks.append(on_hall)
	GuildBuild.changed_hooks.append(on_build)
	var ctx: SaveContext = SaveContext.new()
	_restore(first, ctx)
	var kept: bool = GuildHallState.changed_hooks.has(on_hall) and GuildBuild.changed_hooks.has(on_build)
	GuildHallState.changed_hooks.erase(on_hall)
	GuildBuild.changed_hooks.erase(on_build)
	var cache_cleared: bool = GuildBuild._bans.is_empty()
	var fresh: Array[bool] = _ask_bans(k, z, b)
	var second: Dictionary = _pack()

	var written: Array[String] = []
	for row: Array in SECTIONS:
		if not first.has(row[0]) or (first[row[0]] as Dictionary).is_empty():
			written.append(String(row[0]))
	TestFixtures.check(res, "state_is_blank_before_restore", blank_ok and gym and library and sent, "")
	TestFixtures.check(res, "every_section_packs", written.is_empty(), "empty %s" % [written])
	var hall_data: Dictionary = first[&"hall"]
	TestFixtures.check(res, "hall_section_holds_data_only", _names(hall_data) == HALL_KEYS, str(_names(hall_data)))
	TestFixtures.check(res, "guild_record_packs_its_fields_only",
		_names(hall_data["record"] as Dictionary) == RECORD_KEYS, str(_names(hall_data["record"] as Dictionary)))
	for id: StringName in [&"options", &"clock", &"hall"]:
		var problems: PackedStringArray = SaveKit.diff(first[id], second[id], String(id))
		TestFixtures.check(res, "round_trip_%s_equal" % id, problems.is_empty(), "; ".join(problems.slice(0, 3)))
	if weather.is_empty():
		TestFixtures.skip(res, "round_trip_weather_equal", "no baked map")
	else:
		var problems: PackedStringArray = SaveKit.diff(first[&"weather"], second[&"weather"], "weather")
		TestFixtures.check(res, "round_trip_weather_equal", problems.is_empty(), "; ".join(problems.slice(0, 3)))
	var progress_a: Dictionary = (first[&"progress"] as Dictionary).duplicate()
	var progress_b: Dictionary = (second[&"progress"] as Dictionary).duplicate()
	var played_a: float = float(progress_a.get("played_before_s", 0.0))
	var played_b: float = float(progress_b.get("played_before_s", 0.0))
	progress_a.erase("played_before_s")
	progress_b.erase("played_before_s")
	var progress_diff: PackedStringArray = SaveKit.diff(progress_a, progress_b, "progress")
	TestFixtures.check(res, "round_trip_progress_equal_and_playtime_not_lower", progress_diff.is_empty()
		and played_b >= played_a and played_a >= 3600.25, "; ".join(progress_diff.slice(0, 3)))
	TestFixtures.check(res, "restore_reports_no_problems", ctx.problems.is_empty(), "; ".join(ctx.problems))
	TestFixtures.check(res, "hall_and_build_hooks_fire_once_per_restore", hits == [1, 1], str(hits))
	TestFixtures.check(res, "hooks_are_kept_through_a_restore", kept, "")
	TestFixtures.check(res, "hall_restored", GuildHallState.is_placed() and GuildHallState.place_name() == "Testford"
		and GuildHallState.hall_seed() == 4242 and GuildHallState.to_dict() == hall_before, "")
	TestFixtures.check(res, "build_restored_with_jobs_and_airship", GuildBuild.to_dict() == build_before
		and GuildBuild.jobs().size() == 2 and GuildBuild.docked() == 0 and GuildBuild.level(&"skydocks") == 1,
		str(GuildBuild.jobs()))
	TestFixtures.check(res, "restore_clears_the_bans_cache", cache_cleared, "")
	TestFixtures.check(res, "bans_equal_a_fresh_rebuild", fresh == bans, "%s vs %s" % [fresh, bans])
	TestFixtures.check(res, "identity_restored", GuildIdentity.guild_name == "Iron Wolves"
		and GuildIdentity.logo == _pattern(), GuildIdentity.guild_name)
	TestFixtures.check(res, "opinion_and_record_restored", IssuerOpinion.seats == seats_before
		and GuildRecord.guild.successes == 1 and GuildRecord.guild.failures == 1 and GuildRecord.guild.by_month.size() == 2
		and IssuerOpinion.group_record(group).successes == 1, "")
	TestFixtures.check(res, "rolling_penalties_restored_bit_equal",
		SaveKit.diff(penalties_before, RollingPenalties.snapshot()).is_empty(), "")
	TestFixtures.check(res, "clock_restored_with_minute_and_speed", CampaignClock.now() == MID_DAY_MINUTE
		and GameState.clock.speed == ClockRunner.Speed.FAST, "%d at speed %d" % [CampaignClock.now(), GameState.clock.speed])
	if weather.is_empty():
		TestFixtures.skip(res, "weather_resumes_at_the_saved_step", "no baked map")
	else:
		var sim: MapWeatherSim = MapWeather.sim()
		TestFixtures.check(res, "weather_resumes_at_the_saved_step", sim != null and sim.step == int(weather["step"]), "")
	TestFixtures.check(res, "options_and_progress_restored", CampaignProgress.beaten
		and CampaignProgress.options == {"nation": "Kathaya", "difficulty": 2, "onboarding": true}, "")
	_blank()


static func _case_meta_row(res: Dictionary) -> void:
	_blank()
	GuildIdentity.set_guild_name("Meta Guild")
	GuildIdentity.set_logo(_pattern())
	CampaignProgress.options = {"nation": "Kathaya", "difficulty": 3, "onboarding": true}
	CampaignProgress.beaten = true
	var loan: LoanData = TestFixtures.add_loan("Test Bank", 1200, 0.1, 12)
	var row: Dictionary = CampaignParts.meta_row()
	var bad: Array[String] = []
	for key: String in ROW_KEYS:
		if not row.has(key) or typeof(row[key]) != int(ROW_KEYS[key]):
			bad.append(key)
	TestFixtures.check(res, "meta_row_has_15_typed_keys", row.size() == 15 and row.has("camera") and bad.is_empty(),
		"%d keys, bad %s" % [row.size(), bad])
	TestFixtures.check(res, "meta_row_mirrors_the_campaign", row["guild_name"] == "Meta Guild"
		and row["logo"] == _pattern() and row["minute"] == CampaignClock.now() and row["beaten"] == true
		and row["difficulty"] == 3 and row["onboarding"] == true and row["plan"] == SubscriptionManager.plan_key()
		and row["mercs"] == GameState.mercs.size() and row["contracts_done"] == GameState.results.size()
		and row["notes"] == "", "")
	var owed: int = FinanceManager.payoff_amount(loan.id)
	TestFixtures.check(res, "meta_row_debt_sums_the_loans", owed > 0 and row["debt"] == owed, "%s vs %d" % [row["debt"], owed])
	TestFixtures.check(res, "meta_row_has_no_place_before_the_hall", row["nation"] == "" and row["settlement"] == "",
		"%s, %s" % [row["nation"], row["settlement"]])
	GuildHallState.place(_site(GuildSites.nation_id("Kathaya")))
	var placed: Dictionary = CampaignParts.meta_row()
	TestFixtures.check(res, "meta_row_names_the_hall_nation_and_place", placed["nation"] == GuildHallState.nation_name()
		and placed["settlement"] == GuildHallState.place_name() and placed["settlement"] == "Testford"
		and placed["nation"] != "", "%s, %s" % [placed["nation"], placed["settlement"]])
	FinanceManager.loans.erase(loan)
	_blank()


static func _case_hold(res: Dictionary) -> void:
	_blank()
	GameState.set_speed(ClockRunner.Speed.FAST)
	var free: Dictionary = _write(&"clock", &"world")
	var holder: RefCounted = RefCounted.new()
	GameState.hold_time(holder)
	var held: Dictionary = _write(&"clock", &"world")
	TestFixtures.check(res, "held_clock_saves_as_pause", int(free["speed"]) == ClockRunner.Speed.FAST
		and int(held["speed"]) == ClockRunner.Speed.PAUSE, "%s then %s" % [free["speed"], held["speed"]])
	GameState.release_time(holder)
	TestFixtures.check(res, "release_brings_the_speed_back", GameState.clock.speed == ClockRunner.Speed.FAST, "")
	GameState.set_speed(ClockRunner.Speed.FAST)
	GameState.hold_time(holder)
	SaveParts.read_file(&"world", {&"clock": held}, SaveContext.new())
	GameState.release_time(holder)
	TestFixtures.check(res, "save_made_under_a_hold_loads_paused", GameState.clock.speed == ClockRunner.Speed.PAUSE,
		str(GameState.clock.speed))
	_blank()


static func _case_camera(res: Dictionary, host: Node) -> void:
	_blank()
	var found: MapCamera = WorldParts.camera()
	var bare: Dictionary = _write(&"weather", &"map")
	var has_camera: bool = found != null
	TestFixtures.check(res, "camera_is_stored_only_when_a_map_has_one", bare.has("camera") == has_camera
		and bare.has("zoom") == has_camera and (WorldParts.camera_point() != null) == has_camera
		and (CampaignParts.meta_row()["camera"] != null) == has_camera, str(bare.keys()))
	var cam: MapCamera = found if has_camera else _rig(host)
	var at: Vector2 = cam.target()
	var zoom: float = cam.zoom_target()
	var packed: Dictionary = SaveKit.round_trip({&"weather": _write(&"weather", &"map")})
	var stored: Dictionary = packed[&"weather"]
	TestFixtures.check(res, "camera_position_and_zoom_are_stored", WorldParts.camera() == cam
		and stored.get("camera") == at and is_equal_approx(float(stored.get("zoom", 0.0)), zoom)
		and WorldParts.camera_point() == at, "%s at %s" % [stored.get("camera"), at])
	TestFixtures.check(res, "meta_row_camera_is_the_camera_target", CampaignParts.meta_row()["camera"] == at,
		str(CampaignParts.meta_row()["camera"]))
	cam.zoom_step(-1 if zoom > 1.5 else 1)
	var goal: float = cam.zoom_target()
	var mid: Dictionary = _write(&"weather", &"map")
	TestFixtures.check(res, "save_during_a_zoom_stores_the_goal", not is_equal_approx(goal, cam.zoom())
		and is_equal_approx(float(mid.get("zoom", 0.0)), goal), "%s want %s, live %s" % [mid.get("zoom"), goal, cam.zoom()])
	cam.set_target(at + Vector2(-300.0, 250.0))
	cam.start_zoom = 2.0 if zoom < 1.75 else 1.0
	cam.settle()
	var moved: bool = not cam.target().is_equal_approx(at) and not is_equal_approx(cam.zoom(), zoom)
	SaveParts.read_file(&"map", packed, SaveContext.new())
	TestFixtures.check(res, "restore_moves_the_camera_back", moved and cam.target().is_equal_approx(at)
		and is_equal_approx(cam.zoom(), zoom), "%s zoom %s want %s zoom %s" % [cam.target(), cam.zoom(), at, zoom])
	var untouched: Dictionary = {"state": stored["state"]}
	cam.set_target(at + Vector2(100.0, 100.0))
	cam.settle()
	var shifted: Vector2 = cam.target()
	SaveParts.read_file(&"map", {&"weather": untouched}, SaveContext.new())
	TestFixtures.check(res, "restore_without_a_camera_key_leaves_the_camera", cam.target().is_equal_approx(shifted), "")
	cam.set_target(at)
	cam.settle()
	if not has_camera:
		var vp: Node = cam.get_parent()
		host.remove_child(vp)
		vp.free()
	_blank()


static func _case_census(res: Dictionary) -> void:
	var bad: Array[String] = []
	var drift: Array[String] = []
	for path: String in DECLARED:
		for line: String in SaveWalk.census(load(path) as Script):
			bad.append(line)
		drift.append_array(_drift(path.get_file(), _declared(load(path) as GDScript), DECLARED[path]))
	TestFixtures.check(res, "census_of_the_saved_classes_is_empty", bad.is_empty(), "; ".join(bad))
	TestFixtures.check(res, "declared_variables_match_the_table", drift.is_empty(), "; ".join(drift))
	var saved: Dictionary = {"GuildHallState": GuildHallState.to_dict(), "GuildBuild": GuildBuild.to_dict(),
		"GuildIdentity": GuildIdentity.to_dict(), "CampaignProgress": CampaignProgress.to_dict(),
		"RollingPenalties": RollingPenalties.snapshot()}
	var keys: Array[String] = []
	for cls: String in DICT_KEYS:
		keys.append_array(_drift("%s keys" % cls, _names(saved[cls] as Dictionary), DICT_KEYS[cls]))
	TestFixtures.check(res, "saved_dict_keys_match_the_table", keys.is_empty(), "; ".join(keys))
	var probe: GDScript = GDScript.new()
	probe.source_code = PROBE_SOURCE
	TestFixtures.check(res, "table_check_flags_an_unlisted_variable",
		_drift("probe", _declared(probe), ["kept", "loose"]) == ["probe has stray"], str(_declared(probe)))
	var ranged: GDScript = GDScript.new()
	ranged.source_code = "extends Node\n@export_range(0, 1) var x: float = 0.0\n"
	TestFixtures.check(res, "declaration_with_annotation_arguments", _declared(ranged) == ["x"], str(_declared(ranged)))


static func _pattern() -> PackedByteArray:
	var px: PackedByteArray = PackedByteArray()
	px.resize(GuildIdentity.SIDE * GuildIdentity.SIDE)
	for i: int in px.size():
		px[i] = (i * 7 + 5 + (i >> 5)) % GuildIdentity.PALETTE.size()
	return px


static func _site(nation: int) -> Dictionary:
	return {"origin": Vector2i(12, 34), "img": Vector2(300.5, 410.25), "lo": 1, "hi": 3, "nation": nation, "group": 0,
		"place_name": "Testford", "link": {"ok": true, "len": 7}, "paths": {"hall": [1, 2, 3]}}


#Every saved state back to a fresh campaign.
static func _blank() -> void:
	GuildIdentity.reset()
	CampaignProgress.reset()
	GuildHallState.clear()
	GuildBuild.reset()
	GuildRecord.reset()
	IssuerOpinion.reset(ClientRegistry.market_companies(), ClientRegistry.lender_relationships())
	RollingPenalties.clear_all()
	CampaignClock.reset()
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	GameState.restore_weather({})


static func _ask_bans(k: int, z: int, b: int) -> Array[bool]:
	return [GuildBuild.is_banned(GuildBuild.PART_STATION, k), GuildBuild.is_banned(GuildBuild.PART_SKYDOCKS, k),
		GuildBuild.is_banned(GuildBuild.PART_STATION, z), GuildBuild.is_banned(GuildBuild.PART_SKYDOCKS, b)]


#A seeded weather advanced WEATHER_STEPS hours; empty when the map is not baked.
static func _step_weather() -> Dictionary:
	MapWeather.request_seed()
	var sim: MapWeatherSim = MapWeather.sim()
	if sim == null:
		return {}
	sim.advance_to(sim.minute() + WEATHER_STEPS * MapWeatherSim.STEP_MINUTES)
	return sim.to_dict()


#The five sections in restore order, one pass, as the codec stores them.
static func _pack() -> Dictionary:
	var out: Dictionary = {}
	var ctx: SaveContext = SaveContext.new()
	for row: Array in SECTIONS:
		out[row[0]] = SaveParts.write_file(row[1], ctx).get(row[0], {})
	return SaveKit.round_trip(out)


static func _restore(packed: Dictionary, ctx: SaveContext) -> void:
	for row: Array in SECTIONS:
		SaveParts.read_file(row[1], {row[0]: packed[row[0]]}, ctx)


static func _write(id: StringName, file: StringName) -> Dictionary:
	return SaveParts.write_file(file, SaveContext.new()).get(id, {}) as Dictionary


static func _names(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key: Variant in d:
		out.append(String(key))
	out.sort()
	return out


#The variables a script declares at the top level of its source, static or not, in file order.
static func _declared(script: GDScript) -> Array[String]:
	var out: Array[String] = []
	for hit: RegExMatch in RegEx.create_from_string(DECLARATION).search_all(script.source_code):
		out.append(hit.get_string(1))
	return out


#What have holds that want lacks and what want holds that have lacks, one line per name under label.
static func _drift(label: String, have: Array, want: Array) -> Array[String]:
	var out: Array[String] = []
	for name: Variant in have:
		if not want.has(name):
			out.append("%s has %s" % [label, name])
	for name: Variant in want:
		if not have.has(name):
			out.append("%s lacks %s" % [label, name])
	return out


static func _rig(host: Node) -> MapCamera:
	var vp: SubViewport = SubViewport.new()
	vp.size = MapConst.RENDER_SIZE
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam: MapCamera = MapCamera.new()
	cam.name = "Camera"
	vp.add_child(cam)
	host.add_child(vp)
	cam.set_process(false)
	var w: int = ceili(float(MapConst.IMG_W) / MapConst.GRID) + 1
	var h: int = ceili(float(MapConst.IMG_H) / MapConst.GRID) + 1
	var field: Image = Image.create_empty(w, h, false, Image.FORMAT_RF)
	field.fill(Color(0.3, 0.0, 0.0))
	cam.field = field
	cam.set_target(Vector2(MapConst.PLAY_RECT.get_center()))
	cam.settle()
	return cam
