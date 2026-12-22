class_name CreatureRosterTests

#Covers creature roster rows and the roster audit and coverage tools. Run: godot --headless --path . --
#--creature-roster-tests


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--creature-roster-tests", "res://Scripts/Tests/CreatureRosterTests.gd"), "--creature-roster-tests")
	_case_raw(res)
	_case_names_and_bans(res)
	_case_quota_and_covering(res)
	_case_cells(res)
	_case_family(res)
	_case_actions_and_bands(res)
	_case_spec(res)
	_case_coverage(res)
	_case_live_sheet(res)
	return TestFixtures.summarize(res, "CREATURE_ROSTER")


static func _def(kind: String, types: Array[String], low: int, high: int) -> MonsterDef:
	var def := MonsterDef.new()
	def.kind = kind
	def.creature_types = types
	def.level_min = low
	def.level_max = high
	return def


static func _roster(rows: Array[Dictionary], defs: Array[MonsterDef] = []) -> Dictionary:
	return {"rows": rows, "defs": defs, "errors": [] as Array[String]}


static func _case_raw(res: Dictionary) -> void:
	var cols: Array[String] = ["Name", "Types"]
	var good: PackedByteArray = "Name\tTypes\r\nWolf\tBeast".to_ascii_buffer()
	TestFixtures.check(res, "raw: CRLF ASCII sheet with matching cells passes", RosterAudit.check_raw(good, cols).is_empty(),
		str(RosterAudit.check_raw(good, cols)))
	TestFixtures.check(res, "raw: LF line end fails",
		not RosterAudit.check_raw("Name\tTypes\nWolf\tBeast".to_ascii_buffer(), cols).is_empty())
	TestFixtures.check(res, "raw: final newline fails",
		not RosterAudit.check_raw("Name\tTypes\r\nWolf\tBeast\r\n".to_ascii_buffer(), cols).is_empty())
	TestFixtures.check(res, "raw: short line fails",
		not RosterAudit.check_raw("Name\tTypes\r\nWolf".to_ascii_buffer(), cols).is_empty())
	var high: PackedByteArray = good.duplicate()
	high.append(200)
	TestFixtures.check(res, "raw: byte above 126 fails", not RosterAudit.check_raw(high, cols).is_empty())
	TestFixtures.check(res, "raw: wrong header fails",
		not RosterAudit.check_raw("Types\tName\r\nBeast\tWolf".to_ascii_buffer(), cols).is_empty())


static func _case_names_and_bans(res: Dictionary) -> void:
	var rows: Array[Dictionary] = [{"Name": "Wolf", "Description": "A grey hunter."}, {"Name": "wolf"},
		{"Name": "PH_Slime"}]
	TestFixtures.check(res, "names: duplicate in any case and placeholder prefix both fail",
		RosterAudit.check_names(_roster(rows)).size() == 2, str(RosterAudit.check_names(_roster(rows))))
	var bans: Array[String] = ["grey", "hunt"]
	var hits: Array[String] = RosterAudit.check_bans(_roster(rows), bans)
	TestFixtures.check(res, "bans: whole word hits, part of a word does not", hits.size() == 1 and hits[0].contains("grey"),
		str(hits))
	var listed: Array[String] = RosterAudit.read_bans(RosterAudit.BANS_PATH)
	TestFixtures.check(res, "bans: the ban file reads names and skips comments",
		listed.has("Gnoll") and listed.has("Lich King") and not listed.any(func(n: String) -> bool: return n.contains("#")),
		str(listed.size()))
	var banned_rows: Array[Dictionary] = [{"Name": "Owlbear"}, {"Name": "Moss Heap", "Description": "Kin to the gnoll packs."}]
	TestFixtures.check(res, "bans: a row naming a listed name fails",
		RosterAudit.check_bans(_roster(banned_rows), listed).size() == 2, str(RosterAudit.check_bans(_roster(banned_rows), listed)))


static func _case_quota_and_covering(res: Dictionary) -> void:
	var defs: Array[MonsterDef] = [_def("A", ["Beast"], 0, 2), _def("B", ["Beast"], 1, 2), _def("C", ["Fey"], 2, -1),
		_def("D", ["Fey"], -1, 1)]
	TestFixtures.check(res, "covering: open top and blank Level Min (reads 1) count",
		RosterAudit.covering(defs, 0).size() == 1 and RosterAudit.covering(defs, 1).size() == 3
		and RosterAudit.covering(defs, 2).size() == 3 and RosterAudit.covering(defs, 50).size() == 1)
	var quota: Dictionary = RosterAudit.check_quota(_roster([], defs), 3, 2, 3)
	TestFixtures.check(res, "quota: levels under hard fail, under soft warn",
		(quota["fail"] as Array).size() == 2 and (quota["warn"] as Array).is_empty(), str(quota))
	var quota_soft: Dictionary = RosterAudit.check_quota(_roster([], defs), 2, 1, 4)
	TestFixtures.check(res, "quota: soft limit warns without failing",
		(quota_soft["fail"] as Array).is_empty() and (quota_soft["warn"] as Array).size() == 3, str(quota_soft))


static func _case_cells(res: Dictionary) -> void:
	var rows: Array[Dictionary] = [{"Name": "Imp", "Immunities": "Fire", "Susceptibilities": "Holy, fire"},
		{"Name": "Elk", "Immunities": "Fire", "Protections": "Frost"}]
	var out: Array[String] = RosterAudit.check_cells(_roster(rows))
	TestFixtures.check(res, "cells: a value in two resistance columns fails once", out.size() == 1 and out[0].begins_with("Imp"),
		str(out))


static func _case_family(res: Dictionary) -> void:
	var defs: Array = []
	var low: int = 5
	for tier: Array in RosterAudit.DRAGON_TIERS:
		var def := _def(String(tier[0]) % "Ember", ["Myth"], low, low + 9)
		def.immunities = ["damage:Fire", "state:Burning", "state:Heat Exhaustion"]
		for state: String in tier[1]:
			def.immunities.append("state:" + state)
		def.elemental_series = ["Fire"]
		defs.append(def)
		low += 10
	TestFixtures.check(res, "families: a full rising dragon family passes",
		RosterAudit._family_problems(defs, "Ember").is_empty(), str(RosterAudit._family_problems(defs, "Ember")))
	(defs[2] as MonsterDef).immunities = ["damage:Fire"]
	(defs[3] as MonsterDef).esoteric_series = ["Fire"]
	defs.remove_at(0)
	TestFixtures.check(res, "families: missing tier, element state, tier cell and series column all fail",
		RosterAudit._family_problems(defs, "Ember").size() >= 6, str(RosterAudit._family_problems(defs, "Ember")))


static func _case_actions_and_bands(res: Dictionary) -> void:
	var rows: Array[Dictionary] = [{"Name": "Rat", "Actions": "monster, Gnash"}]
	TestFixtures.check(res, "actions: a natural attack row is an own attack row",
		RosterAudit.check_actions(_roster(rows)).is_empty(), str(RosterAudit.check_actions(_roster(rows))))
	var bare: Array[Dictionary] = [{"Name": "Rat", "Actions": "monster, Pass"}]
	TestFixtures.check(res, "actions: a row without any attack row fails",
		RosterAudit.check_actions(_roster(bare)).size() == 1, str(RosterAudit.check_actions(_roster(bare))))
	var cases: Array[Array] = [["Dire Wolf", 8, 14, 0], ["Wolf", 8, 14, 1], ["Dire Wolf", 5, 14, 1],
		["Dire Wolf", 8, 25, 1], ["Mammoth", 15, -1, 0], ["Giant Rat", 0, -1, 1], ["Giant Rat", 0, 9, 0]]
	for spec: Array in cases:
		var defs: Array[MonsterDef] = [_def(String(spec[0]), ["Beast"], int(spec[1]), int(spec[2]))]
		var band_lines: int = RosterAudit.check_families(_roster([] as Array[Dictionary], defs)).filter(
			func(line: String) -> bool: return line.contains("outside")).size()
		TestFixtures.check(res, "bands: %s %d to %d reads %d band problems" % [spec[0], spec[1], spec[2], spec[3]],
			band_lines == int(spec[3]), str(band_lines))


static func _case_spec(res: Dictionary) -> void:
	var spec: Dictionary = RosterAudit.parse_spec("top=50,hard=2,out=user://x")
	TestFixtures.check(res, "spec: keys override defaults",
		int(spec["top"]) == 50 and int(spec["hard"]) == 2 and int(spec["soft"]) == RosterAudit.SOFT
		and String(spec["out"]) == "user://x" and (spec["errors"] as Array).is_empty(), str(spec))
	TestFixtures.check(res, "spec: unknown key and bad number fail",
		(RosterAudit.parse_spec("top=x,colour=red")["errors"] as Array).size() == 2)


static func _case_coverage(res: Dictionary) -> void:
	var defs: Array[MonsterDef] = [_def("A", ["Beast"], 0, 2), _def("B", ["Beast", "Fey"], 1, 1)]
	var lines: Array[String] = RosterCoverage.csv_lines(defs, 3)
	TestFixtures.check(res, "coverage: one csv line per level plus header", lines.size() == 5, str(lines.size()))
	TestFixtures.check(res, "coverage: level 1 counts both rows by type with names",
		lines[2].begins_with("1,2,") and lines[2].ends_with(",A/B"), lines[2])
	TestFixtures.check(res, "coverage: levels under a limit", RosterCoverage.levels_under(defs, 3, 2) == ([0, 2, 3] as Array[int]),
		str(RosterCoverage.levels_under(defs, 3, 2)))
	TestFixtures.check(res, "coverage: matrix has a header and one row per type",
		RosterCoverage.matrix_lines(defs).size() == RosterAudit.KNOWN_TYPES.size() + 1)


#The live sheet holds only part of the roster, so only structure rules run on it.
static func _case_live_sheet(res: Dictionary) -> void:
	var roster: Dictionary = RosterAudit.load_roster(MonsterSheet.PATH)
	TestFixtures.check(res, "live: every sheet row parses", (roster["errors"] as Array).is_empty()
		and (roster["defs"] as Array).size() == (roster["rows"] as Array).size() and not (roster["rows"] as Array).is_empty(),
		str(roster["errors"]))
	TestFixtures.check(res, "live: names unique and no placeholder", RosterAudit.check_names(roster).is_empty(),
		str(RosterAudit.check_names(roster)))
	var ban_hits: Array[String] = RosterAudit.check_bans(roster, RosterAudit.read_bans(RosterAudit.BANS_PATH))
	TestFixtures.check(res, "live: no row names a banned name", ban_hits.is_empty(), str(ban_hits))
	TestFixtures.check(res, "live: no value in two resistance columns", RosterAudit.check_cells(roster).is_empty(),
		str(RosterAudit.check_cells(roster)))
	TestFixtures.check(res, "live: every row spawns at its low and high level", RosterAudit.check_spawn(roster).is_empty(),
		str(RosterAudit.check_spawn(roster)))
