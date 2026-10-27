class_name BuilderTests

#The Contracts.tsv schema, cell parsing and checks, name keyed files and pruning,
#ContractLibrary name lookups, the header-only tables, the Urban area, the absent TBD areas and Terrain Odds forcing.
#fixture_integrity and fixture_untouched check the fixture sheets; live_headers and tsv_guard check the res:// sheets.
#Run: godot --headless --path . -- --builder-tests

const CONTRACTS_OLD_TSV := "res://TSVs/Contracts_OLD.tsv"
const NEW_COLUMNS: Array[String] = ["Level Min", "Level Max", "Issuer Type", "Issuer", "Difficulty Min",
	"Difficulty Max", "Story", "Style", "Roles", "Target", "Completion", "Event Config", "Time", "Consequence",
	"Min Mercs", "Max Mercs", "Local"]
#The live sheet alone gains Unsavory after Local; the template sheet keeps 42 cells.
const LIVE_COLUMNS: Array[String] = ["Level Min", "Level Max", "Issuer Type", "Issuer", "Difficulty Min",
	"Difficulty Max", "Story", "Style", "Roles", "Target", "Completion", "Event Config", "Time", "Consequence",
	"Min Mercs", "Max Mercs", "Local", "Unsavory"]
const TEMPLATE_NAMES: Array[String] = ["Assassinate", "Entertain", "Escort", "Investigate", "Military",
	"Monster Hunt", "Rescue", "Treasure Hunt"]
#Areas.tsv TBD rows the sheet must not hold, and the Exterior rows with the Environments each names.
const ABSENT_TBD_AREAS: Array[String] = ["Desert", "Mountain", "Plain", "Sea", "Sky", "Snowy", "Tropical"]
const REAL_AREAS: Dictionary = {
	"Forest": {"forest": 100, "haunted forest": 100}, "Marsh": {"marsh": 100, "waterlogged chaos ruin": 100},
	"Volcanic": {"volcanic": 100}, "Shore": {"open water": 100}, "Hills": {"hill": 100},
	"Snowy Forest": {"snowy forest": 100}, "Rain Forest": {"rain forest": 100},
}
const ODDS_LOCATION := "Rossade"
const DRAWS := 20
#The build, prune and .tres text cases write here instead of the tracked Resources folders.
const DISK_DIR: String = "user://builder_test"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	SheetFixtures.fixture_check(res, "fixture_integrity")
	var sums: Dictionary = SheetFixtures.sheet_sums()
	_case_tsv_header(res)
	_case_rows_named(res)
	_case_build_counts(res)
	_case_parse(res)
	_case_validate(res)
	_case_merc_count(res)
	_case_duplicate(res)
	_case_library(res)
	_case_prune(res)
	_case_tres_text(res)
	_case_memory_build(res)
	_case_new_tables(res)
	_case_areas(res)
	_case_odds_allowed(res)
	_case_draw(res)
	_case_odds_validator(res)
	_case_live_headers(res)
	SheetFixtures.tsv_guard(res, sums)
	SheetFixtures.fixture_check(res, "fixture_untouched")
	return TestFixtures.summarize(res, "BUILDER")


#The distinct contract keys build_all writes from the live rows: nonblank row names, one per file stem.
static func _live_contract_count() -> int:
	var seen: Dictionary = {}
	for row: Dictionary in DataManager.contract_rows:
		var row_name: String = ContractResourceBuilder.row_name(row)
		if row_name != "":
			seen[ContractResourceBuilder.file_stem(row_name).to_lower()] = true
	return seen.size()


#The live Events.tsv rows build_all writes: every row with a nonblank Event Name, repeats kept.
static func _live_event_count() -> int:
	var count: int = 0
	for row: Dictionary in DataManager.event_rows:
		if String(row.get("Event Name", "")) != "":
			count += 1
	return count


#The tsv_ labels check the template sheet (Contracts_OLD.tsv); the live_tsv_ labels check the live sheet.
static func _case_tsv_header(res: Dictionary) -> void:
	_check_sheet_shape(res, CONTRACTS_OLD_TSV, "tsv_", TEMPLATE_NAMES.size() + 1, NEW_COLUMNS, 42)
	_check_sheet_shape(res, BuilderFixtures.CONTRACTS_TSV, "live_tsv_", 2, LIVE_COLUMNS, 43)


static func _check_sheet_shape(res: Dictionary, path: String, prefix: String, min_lines: int,
		columns: Array[String], width: int) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var lines: PackedStringArray = text.split("\n")
	TestFixtures.check(res, prefix + "lines", lines.size() >= min_lines, "%d lines" % lines.size())
	var header: PackedStringArray = lines[0].split("\t")
	TestFixtures.check(res, prefix + "header_cells", header.size() == width, "%d cells" % header.size())
	TestFixtures.check(res, prefix + "name_then_type", header.size() > 1 and header[0] == "Contract Name"
		and header[1] == "Contract Type", "first cells %s" % ", ".join(header.slice(0, 2)))
	var tail: String = ", ".join(header.slice(maxi(0, header.size() - columns.size())))
	TestFixtures.check(res, prefix + "new_columns", tail == ", ".join(columns), "last cells %s" % tail)
	TestFixtures.check(res, prefix + "no_cr", text.find("\r") < 0, "first CR at %d" % text.find("\r"))
	TestFixtures.check(res, prefix + "no_trailing_newline", text != "" and not text.ends_with("\n"),
		"%d characters" % text.length())


#contract_rows (in a harness run the live sheet plus Contracts_OLD.tsv) holds every template row, each named for
#its type; other rows are not checked here.
static func _case_rows_named(res: Dictionary) -> void:
	var bad: Array[String] = []
	var names: Array[String] = []
	for row: Dictionary in DataManager.contract_rows:
		var row_name: String = String(row.get("Contract Name", ""))
		names.append(ContractResourceBuilder.row_name(row))
		if TEMPLATE_NAMES.has(row_name) and row_name != String(row.get("Contract Type", "")):
			bad.append("row %d" % int(row.get("_row", 0)))
	var missing: Array[String] = []
	for template: String in TEMPLATE_NAMES:
		if not names.has(template):
			missing.append(template)
	var count: int = DataManager.contract_rows.size()
	TestFixtures.check(res, "rows_count", count >= TEMPLATE_NAMES.size() and missing.is_empty(),
		"%d rows" % count if missing.is_empty() else "%d rows; missing: %s" % [count, ", ".join(missing)])
	TestFixtures.check(res, "rows_name_is_type", bad.is_empty(), TestFixtures.detail(bad, TEMPLATE_NAMES.size(), "rows"))


#Counts follow the live rows; a second build prunes nothing; a warning may name only a row outside TEMPLATE_NAMES.
static func _case_build_counts(res: Dictionary) -> void:
	var builder_state: Array = _disk_begin()
	var out: Dictionary = ContractResourceBuilder.build_all()
	var warnings: Array[String] = ContractResourceBuilder.last_warnings.duplicate()
	var again: Dictionary = ContractResourceBuilder.build_all()
	_disk_end(builder_state)
	var contracts: int = _live_contract_count()
	TestFixtures.check(res, "build_contracts", int(out.get("contracts", -1)) == contracts,
		"out %s, want %d" % [str(out), contracts])
	var events: int = _live_event_count()
	TestFixtures.check(res, "build_events", int(out.get("events", -1)) == events, "out %s, want %d" % [str(out), events])
	TestFixtures.check(res, "build_pruned", int(again.get("pruned", -1)) == 0, "second build %s" % str(again))
	var off: Array[String] = _off_warnings(DataManager.contract_rows, warnings)
	TestFixtures.check(res, "build_warnings", off.is_empty(), TestFixtures.detail(off, warnings.size(), "warnings", 3))
	var rows: Array[Dictionary] = [{"Contract Name": "Rescue", "Contract Type": "Rescue", "_row": 8},
		{"Contract Name": "", "Contract Type": "Rescue", "_row": 30}]
	var template_warning: String = ContractDataValidator.contract_warning(8, "Time", "unreadable time x")
	var crafted: Array[String] = [ContractDataValidator.contract_warning(30, "Contract Name", "blank name, using type"),
		ContractDataValidator.contract_warning(30, "Contract Name", "duplicate Contract Name Rescue, row skipped"),
		template_warning]
	var crafted_off: Array[String] = _off_warnings(rows, crafted)
	TestFixtures.check(res, "build_warnings_blank_name_row", crafted_off.size() == 1 and crafted_off[0] == template_warning,
		TestFixtures.detail(crafted_off, crafted.size(), "warnings", 3))


#The warnings that name no row whose Contract Name is outside TEMPLATE_NAMES; a blank name counts as outside.
static func _off_warnings(rows: Array[Dictionary], warnings: Array[String]) -> Array[String]:
	var prefixes: Array[String] = []
	for row: Dictionary in rows:
		if not TEMPLATE_NAMES.has(String(row.get("Contract Name", "")).strip_edges()):
			prefixes.append("ContractResourceBuilder: Contracts.tsv row %d column " % int(row.get("_row", 0)))
	var off: Array[String] = []
	for text: String in warnings:
		var allowed: bool = false
		for prefix: String in prefixes:
			allowed = allowed or text.begins_with(prefix)
		if not allowed:
			off.append(text)
	return off


static func _full_row() -> Dictionary:
	return {"Contract Name": "TEST Parse", "Contract Type": "Escort", "Level Min": "10", "Level Max": "120",
		"Issuer Type": "person", "Issuer": "Noble", "Difficulty Min": "1.5", "Difficulty Max": "3.0",
		"Story": "TRUE", "Style": "event", "Roles": "Driver, Escort", "Target": "npc:Bandit Leader",
		"Completion": "event:Fight Bandits", "Event Config": "bandits=1.5", "Time": "90", "Consequence": "hp -3, retry",
		"_row": 90}


static func _case_parse(res: Dictionary) -> void:
	var saved: Array[Dictionary] = DataManager.description_rows
	var texts: Array[Dictionary] = [{"Contract Name": "TEST Parse", "Description": "First"},
		{"Contract Name": "Escort", "Description": "Other"}, {"Contract Name": "TEST Parse", "Description": ""},
		{"Contract Name": "TEST Parse", "Description": "Second"}]
	DataManager.description_rows = texts
	var d: ContractData = BuilderFixtures._build(_full_row())
	DataManager.description_rows = saved
	TestFixtures.check(res, "parse_name", d.contract_name == "TEST Parse" and d.contract_type == "Escort",
		"%s / %s" % [d.contract_name, d.contract_type])
	TestFixtures.check(res, "parse_levels", d.level_min == 10 and d.level_max == 120, "%d to %d" % [d.level_min, d.level_max])
	TestFixtures.check(res, "parse_issuer", d.issuer_type == "person" and d.issuer == "Noble",
		"%s %s" % [d.issuer_type, d.issuer])
	TestFixtures.check(res, "parse_difficulty_range", d.difficulty_min == 1.5 and d.difficulty_max == 3.0,
		"%s to %s" % [str(d.difficulty_min), str(d.difficulty_max)])
	TestFixtures.check(res, "parse_story", d.story, "story %s" % str(d.story))
	TestFixtures.check(res, "parse_style", d.style == "event", d.style)
	TestFixtures.check(res, "parse_roles", ", ".join(d.roles) == "Driver, Escort", ", ".join(d.roles))
	TestFixtures.check(res, "parse_target", d.target == "npc:Bandit Leader", d.target)
	TestFixtures.check(res, "parse_completion", d.completion == "event:Fight Bandits", d.completion)
	TestFixtures.check(res, "parse_event_config", d.event_config == "bandits=1.5", d.event_config)
	TestFixtures.check(res, "parse_time", d.time_minutes == 90, "%d minutes" % d.time_minutes)
	TestFixtures.check(res, "parse_consequence", d.consequence == "hp -3, retry", d.consequence)
	TestFixtures.check(res, "parse_descriptions", ", ".join(d.descriptions) == "First, Second",
		"%d texts: %s" % [d.descriptions.size(), ", ".join(d.descriptions)])
	var changed: Array[String] = _changed_fields(BuilderFixtures._build({}))
	TestFixtures.check(res, "parse_blank_defaults", changed.is_empty(), "changed: %s" % ", ".join(changed))
	TestFixtures.check(res, "parse_story_case", BuilderFixtures._build({"Story": "true"}).story and not BuilderFixtures._build({"Story": "no"}).story,
		"true reads true, no reads false")
	var before: int = ContractResourceBuilder.last_warnings.size()
	var junk: ContractData = BuilderFixtures._build({"Level Min": "ten", "Time": "1.5", "Difficulty Max": "hard", "Difficulty": "x",
		"_row": 91})
	var added: Array[String] = []
	for i: int in range(before, ContractResourceBuilder.last_warnings.size()):
		added.append(ContractResourceBuilder.last_warnings[i])
	TestFixtures.check(res, "parse_unreadable_zero", junk.level_min == 0 and junk.time_minutes == 0
		and junk.difficulty_max == 0.0 and junk.difficulty == 0.0, "level %d time %d" % [junk.level_min, junk.time_minutes])
	var unread_ok: bool = added.size() == 4 and BuilderFixtures._has_warning(added, "Level Min", "unreadable level min ten") \
		and BuilderFixtures._has_warning(added, "Time", "unreadable time 1.5") \
		and BuilderFixtures._has_warning(added, "Difficulty Max", "unreadable difficulty max hard") \
		and BuilderFixtures._has_warning(added, "Difficulty", "unreadable difficulty x")
	TestFixtures.check(res, "parse_unreadable_warns", unread_ok, TestFixtures.detail(added, added.size(), "warnings", 4))


#The builder fields of data that differ from a fresh ContractData.
static func _changed_fields(data: ContractData) -> Array[String]:
	var fresh := ContractData.new()
	var out: Array[String] = []
	for field: String in ["contract_name", "level_min", "level_max", "issuer_type", "issuer", "difficulty_min",
			"difficulty_max", "story", "style", "roles", "target", "completion", "event_config", "time_minutes",
			"consequence", "descriptions"]:
		if data.get(field) != fresh.get(field):
			out.append(field)
	return out


#Min Mercs and Max Mercs parse from the row, the generator resolves and clamps them, the validator warns.
static func _case_merc_count(res: Dictionary) -> void:
	var config: ContractConfig = ContractLibrary.config()
	var solo: ContractData = BuilderFixtures._build({"Contract Name": "TEST Solo", "Min Mercs": "1", "Max Mercs": "1", "_row": 96})
	var blank: ContractData = BuilderFixtures._build({"Contract Name": "TEST Crew", "_row": 97})
	TestFixtures.check(res, "parse_mercs", solo.min_mercs == 1 and solo.max_mercs == 1 and blank.min_mercs == 0
		and blank.max_mercs == 0, "solo %d to %d, blank %d to %d" % [solo.min_mercs, solo.max_mercs, blank.min_mercs,
		blank.max_mercs])
	ContractGenerator.set_merc_range(config, solo)
	ContractGenerator.set_merc_range(config, blank)
	TestFixtures.check(res, "solo_range", solo.min_mercs == 1 and solo.max_mercs == 1,
		"%d to %d" % [solo.min_mercs, solo.max_mercs])
	TestFixtures.check(res, "blank_range", blank.min_mercs == config.board_merc_min
		and blank.max_mercs == config.default_max_mercs, "%d to %d" % [blank.min_mercs, blank.max_mercs])
	var wide: ContractData = BuilderFixtures._build({"Min Mercs": "9", "Max Mercs": "8", "_row": 98})
	var flipped: ContractData = BuilderFixtures._build({"Min Mercs": "4", "Max Mercs": "2", "_row": 98})
	ContractGenerator.set_merc_range(config, wide)
	ContractGenerator.set_merc_range(config, flipped)
	TestFixtures.check(res, "clamped_range", wide.max_mercs == 5 and wide.min_mercs == 5
		and flipped.max_mercs == 2 and flipped.min_mercs == 2,
		"wide %d to %d, flipped %d to %d" % [wide.min_mercs, wide.max_mercs, flipped.min_mercs, flipped.max_mercs])
	var order: Array[String] = BuilderFixtures._warnings_of({"Min Mercs": "4", "Max Mercs": "2", "_row": 99})
	TestFixtures.check(res, "warns_min_above_max", BuilderFixtures._has_warning(order, "Min Mercs", "4 is above Max Mercs 2"),
		"; ".join(order))
	var big: Array[String] = BuilderFixtures._warnings_of({"Max Mercs": "7", "_row": 99})
	TestFixtures.check(res, "warns_out_of_range", BuilderFixtures._has_warning(big, "Max Mercs", "expected 1 to 5, got 7"),
		"; ".join(big))
	var lone: Array[String] = BuilderFixtures._warnings_of({"Min Mercs": "4", "_row": 99})
	TestFixtures.check(res, "warns_min_above_default", BuilderFixtures._has_warning(lone, "Min Mercs",
		"4 is above Max Mercs %d" % config.default_max_mercs), "; ".join(lone))
	var fine: Dictionary = _full_row()
	fine["Min Mercs"] = "1"
	fine["Max Mercs"] = "1"
	var quiet: Array[String] = BuilderFixtures._warnings_of(fine)
	TestFixtures.check(res, "valid_mercs_silent", quiet.is_empty(),
		TestFixtures.detail(quiet, quiet.size(), "warnings", 3))


static func _case_validate(res: Dictionary) -> void:
	var bad: Array[String] = BuilderFixtures._warnings_of({"Contract Name": "TEST Bad", "Contract Type": "Escort", "Level Min": "300",
		"Level Max": "20", "Difficulty Min": "1.25", "Difficulty Max": "1", "Issuer Type": "guild", "Style": "quest",
		"Roles": "Driver, Chef", "Target": "foo:bar", "Completion": "later", "Time": "-5",
		"Consequence": "hp -12, retry", "_row": 92})
	var expect: Array = [["level_range", "Level Min", "expected 0 to 240, got 300"],
		["level_order", "Level Min", "300 is above Level Max 20"],
		["difficulty_step", "Difficulty Min", "in steps of 0.5, got 1.25"],
		["difficulty_order", "Difficulty Min", "is above Difficulty Max"],
		["issuer_type", "Issuer Type", "got guild"], ["style", "Style", "got quest"],
		["roles", "Roles", "unknown role Chef"], ["target", "Target", "got foo:bar"],
		["completion", "Completion", "got later"], ["time", "Time", "got -5"],
		["consequence", "Consequence", "bad token hp -12"]]
	for entry: Array in expect:
		TestFixtures.check(res, "warns_" + String(entry[0]), BuilderFixtures._has_warning(bad, String(entry[1]), String(entry[2])),
			"%s: %s" % [String(entry[1]), String(entry[2])])
	TestFixtures.check(res, "warns_only_bad_tokens", BuilderFixtures._column_count(bad, "Roles") == 1
		and BuilderFixtures._column_count(bad, "Consequence") == 1 and BuilderFixtures._column_count(bad, "Level Max") == 0,
		"Roles %d, Consequence %d" % [BuilderFixtures._column_count(bad, "Roles"), BuilderFixtures._column_count(bad, "Consequence")])
	var king: Array[String] = BuilderFixtures._warnings_of({"Issuer Type": "person", "Issuer": "King", "_row": 93})
	TestFixtures.check(res, "warns_person_issuer", BuilderFixtures._has_warning(king, "Issuer", "got King"), "; ".join(king))
	var half: Array[String] = BuilderFixtures._warnings_of({"Difficulty Min": "2", "_row": 94})
	TestFixtures.check(res, "warns_one_difficulty_end", BuilderFixtures._has_warning(half, "Difficulty Max", "blank while"), "; ".join(half))
	var valid: Array[String] = BuilderFixtures._warnings_of(_full_row())
	TestFixtures.check(res, "valid_row_silent", valid.is_empty(), TestFixtures.detail(valid, valid.size(), "warnings", 3))
	var home: Array[String] = BuilderFixtures._warnings_of({"Issuer Type": "place", "Issuer": ODDS_LOCATION, "_row": 95})
	var lost: Array[String] = BuilderFixtures._warnings_of({"Issuer Type": "place", "Issuer": "TEST Nowhere", "_row": 95})
	TestFixtures.check(res, "place_issuer", home.is_empty() and BuilderFixtures._has_warning(lost, "Issuer", "unknown location TEST Nowhere"),
		"%d and %d warnings" % [home.size(), lost.size()])
	var org_row: Dictionary = {"Issuer Type": "org", "Issuer": "TEST Guild", "_row": 95}
	var unchecked: Array[String] = BuilderFixtures._warnings_of(org_row)
	var saved: Array[Dictionary] = DataManager.organization_rows
	var orgs: Array[Dictionary] = [{"Name": "TEST Lodge", "Type": "Guild", "Home": ODDS_LOCATION, "_row": 2}]
	DataManager.organization_rows = orgs
	var missing: Array[String] = BuilderFixtures._warnings_of(org_row)
	var found: Array[String] = BuilderFixtures._warnings_of({"Issuer Type": "org", "Issuer": "TEST Lodge", "_row": 95})
	DataManager.organization_rows = saved
	TestFixtures.check(res, "org_issuer", unchecked.is_empty() and found.is_empty()
		and BuilderFixtures._has_warning(missing, "Issuer", "unknown organization TEST Guild"),
		"empty table %d, missing %d, found %d" % [unchecked.size(), missing.size(), found.size()])
	var two_people: Array[String] = BuilderFixtures._warnings_of({"Issuer Type": "person", "Issuer": "Noble, King", "_row": 96})
	TestFixtures.check(res, "issuer_list_person", BuilderFixtures._column_count(two_people, "Issuer") == 1
		and BuilderFixtures._has_warning(two_people, "Issuer", "got King"), "; ".join(two_people))
	var two_places: Array[String] = BuilderFixtures._warnings_of({"Issuer Type": "place", "Issuer": "Rossade, TEST Nowhere", "_row": 96})
	TestFixtures.check(res, "issuer_list_place", BuilderFixtures._column_count(two_places, "Issuer") == 1
		and BuilderFixtures._has_warning(two_places, "Issuer", "unknown location TEST Nowhere"), "; ".join(two_places))
	var town: Array[String] = BuilderFixtures._warnings_of({"Issuer Type": "place", "Issuer": "Cathistii", "_row": 96})
	TestFixtures.check(res, "issuer_place_not_nation", BuilderFixtures._has_warning(town, "Issuer", "issuer Cathistii is not a nation"),
		"; ".join(town))
	DataManager.organization_rows = orgs
	var two_orgs: Array[String] = BuilderFixtures._warnings_of({"Issuer Type": "org", "Issuer": "TEST Lodge, TEST Guild", "_row": 96})
	DataManager.organization_rows = saved
	TestFixtures.check(res, "issuer_list_org", BuilderFixtures._column_count(two_orgs, "Issuer") == 1
		and BuilderFixtures._has_warning(two_orgs, "Issuer", "unknown organization TEST Guild"), "; ".join(two_orgs))
	var tokens_ok: bool = CheckSheet.consequence_token_ok("guild") \
		and CheckSheet.consequence_token_ok("mp -9") and CheckSheet.consequence_token_ok("retry -1") \
		and not CheckSheet.consequence_token_ok("ep 0") and not CheckSheet.consequence_token_ok("xp -1") \
		and not CheckSheet.consequence_token_ok("retry -10") \
		and not CheckSheet.consequence_token_ok("hp -1 -2")
	TestFixtures.check(res, "consequence_tokens", tokens_ok,
		"guild, mp -9, retry -1 pass; ep 0, xp -1, retry -10, hp -1 -2 fail")
	var flaws_ok: bool = CheckSheet.consequence_token_ok("flaws 2") \
		and CheckSheet.consequence_token_ok("flaws") and not CheckSheet.consequence_token_ok("flaws -2") \
		and not CheckSheet.consequence_token_ok("flaws 10") and not CheckSheet.consequence_token_ok("hp 2")
	TestFixtures.check(res, "consequence_tokens_flaws", flaws_ok, "flaws 2, flaws pass; flaws -2, flaws 10, hp 2 fail")
	var scope_ok: bool = CheckSheet.consequence_token_ok("hp -2 all") \
		and CheckSheet.consequence_token_ok("mp -1 roller") \
		and not CheckSheet.consequence_token_ok("guild -1 all") \
		and not CheckSheet.consequence_token_ok("flaws 2 all") \
		and not CheckSheet.consequence_token_ok("retry -1 roller") \
		and not CheckSheet.consequence_token_ok("hp -2 some")
	TestFixtures.check(res, "consequence_tokens_scope", scope_ok,
		"hp -2 all, mp -1 roller pass; guild -1 all, flaws 2 all, retry -1 roller, hp -2 some fail")
	var forms_ok: bool = ContractDataValidator.completion_ok("") and ContractDataValidator.completion_ok("check:Scout") \
		and ContractDataValidator.completion_ok("0=check:Scout, 30=event:Ambush") \
		and not ContractDataValidator.completion_ok("check:") and not ContractDataValidator.completion_ok("later")
	TestFixtures.check(res, "completion_forms", forms_ok, "blank, check:, event: and timelines pass; check: alone fails")


#Sheet lines through the Contracts.tsv loader plus the template rows; the closing build_all prunes the test files.
static func _case_duplicate(res: Dictionary) -> void:
	var sheet: Array[PackedStringArray] = [PackedStringArray(["Contract Name", "Contract Type"]),
		PackedStringArray(["TEST Dup", "Military"]), PackedStringArray(["TEST Dup", "Escort"]),
		PackedStringArray(["", "TEST Fallback"]), PackedStringArray(["", ""])]
	var extra: Array[Dictionary] = DataManager.contract_rows_from(sheet)
	var kept: Array[String] = []
	for row: Dictionary in extra:
		kept.append("row %d %s" % [int(row.get("_row", 0)), ContractResourceBuilder.row_name(row)])
	TestFixtures.check(res, "load_keeps_blank_name", kept.has("row 4 TEST Fallback"), ", ".join(kept))
	TestFixtures.check(res, "load_drops_blank_line", kept.size() == 3, ", ".join(kept))
	var live_count: int = _live_contract_count()
	var builder_state: Array = _disk_begin()
	ContractResourceBuilder.build_all()
	var live_warnings: int = ContractResourceBuilder.last_warnings.size()
	var saved: Array[Dictionary] = DataManager.contract_rows
	var rows: Array[Dictionary] = []
	rows.append_array(saved)
	rows.append_array(extra)
	DataManager.contract_rows = rows
	var out: Dictionary = ContractResourceBuilder.build_all()
	var dup_warnings: int = 0
	var fallback_warned: bool = false
	for text: String in ContractResourceBuilder.last_warnings:
		if text.contains("row 3 column Contract Name: duplicate Contract Name TEST Dup, row skipped"):
			dup_warnings += 1
		fallback_warned = fallback_warned or text.contains("row 4 column Contract Name: blank name, using type")
	var warning_count: int = ContractResourceBuilder.last_warnings.size()
	DataManager.contract_rows = saved
	var dup: ContractData = ContractLibrary.contract("TEST Dup")
	var fallback: ContractData = ContractLibrary.contract("TEST Fallback")
	TestFixtures.check(res, "dup_written_once", int(out.get("contracts", -1)) == live_count + 2 and dup != null
		and dup.contract_type == "Military", "out %s, kept type %s" % [str(out), "none" if dup == null else dup.contract_type])
	TestFixtures.check(res, "dup_warned_once", dup_warnings == 1 and warning_count == live_warnings + 2,
		"%d duplicate warnings, %d in all, %d from the live rows" % [dup_warnings, warning_count, live_warnings])
	TestFixtures.check(res, "dup_fallback_name", fallback_warned and fallback != null
		and fallback.contract_name == "TEST Fallback", "warned %s" % str(fallback_warned))
	var restored: Dictionary = ContractResourceBuilder.build_all()
	var gone: bool = not FileAccess.file_exists(ContractResourceBuilder.contract_path("TEST Dup")) \
		and not FileAccess.file_exists(ContractResourceBuilder.contract_path("TEST Fallback"))
	TestFixtures.check(res, "dup_cleanup", gone and int(restored.get("pruned", -1)) == 2
		and int(restored.get("contracts", -1)) == live_count, "out %s, want %d" % [str(restored), live_count])
	_disk_end(builder_state)


static func _case_library(res: Dictionary) -> void:
	var rescue: ContractData = ContractLibrary.contract("Rescue")
	TestFixtures.check(res, "library_contract", rescue != null and rescue.contract_name == "Rescue"
		and rescue.contract_type == "Rescue", "null" if rescue == null else rescue.contract_name)
	var by_type: ContractData = ContractLibrary.contract_type("Rescue")
	TestFixtures.check(res, "library_contract_type", by_type != null and by_type.contract_type == "Rescue",
		"null" if by_type == null else by_type.contract_type)
	var names: Array[String] = ContractLibrary.contract_names()
	TestFixtures.check(res, "library_names", names.size() == _live_contract_count() and _templates_only(names),
		", ".join(names))
	TestFixtures.check(res, "library_for_type", ContractLibrary.contracts_for_type("Rescue").size() == 1
		and ContractLibrary.contracts_for_type("TEST None").is_empty(),
		"%d Rescue rows" % ContractLibrary.contracts_for_type("Rescue").size())
	var type_names: Array[String] = ContractLibrary.contract_type_names()
	TestFixtures.check(res, "library_type_names", _templates_only(type_names), ", ".join(type_names))


#Every template name is listed and no TEST row the cases wrote is left.
static func _templates_only(names: Array[String]) -> bool:
	for template: String in TEMPLATE_NAMES:
		if not names.has(template):
			return false
	for listed: String in names:
		if listed.begins_with("TEST "):
			return false
	return true


static func _case_prune(res: Dictionary) -> void:
	var builder_state: Array = _disk_begin()
	ContractResourceBuilder.build_all()
	var stale := ContractData.new()
	stale.contract_name = "Stale Row"
	stale.contract_type = "Stale Row"
	var path: String = ContractResourceBuilder.contract_path("Stale Row")
	ResourceTextWriter.save(stale, path, "ContractData", ContractResourceBuilder.CONTRACT_SCRIPT)
	var written: bool = FileAccess.file_exists(path)
	var out: Dictionary = ContractResourceBuilder.build_all()
	TestFixtures.check(res, "prune_stub_written", written, path)
	TestFixtures.check(res, "prune_contract_stub", not FileAccess.file_exists(path) and int(out.get("pruned", -1)) == 1,
		"out %s" % str(out))
	var stub_event := EventData.new()
	stub_event.event_name = "TEST Stale Event"
	var event_file: String = ContractResourceBuilder.event_path(stub_event.event_name)
	ResourceTextWriter.save(stub_event, event_file, "EventData", ContractResourceBuilder.EVENT_SCRIPT)
	var event_written: bool = FileAccess.file_exists(event_file)
	var again: Dictionary = ContractResourceBuilder.build_all()
	TestFixtures.check(res, "prune_event_stub", event_written and not FileAccess.file_exists(event_file)
		and int(again.get("pruned", -1)) == 1 and int(again.get("events", -1)) == _live_event_count(),
		"out %s" % str(again))
	_disk_end(builder_state)


static func _case_tres_text(res: Dictionary) -> void:
	var builder_state: Array = _disk_begin()
	ContractResourceBuilder.build_all()
	var text: String = FileAccess.get_file_as_string(ContractResourceBuilder.contract_path("Rescue"))
	_disk_end(builder_state)
	TestFixtures.check(res, "tres_contract_name", text.contains("\ncontract_name = \"Rescue\""),
		"%d characters" % text.length())
	var fields: Array[String] = []
	for field: String in ["level_min", "issuer_type", "difficulty_max", "story", "roles", "time_minutes", "consequence",
			"descriptions"]:
		if not text.contains("\n%s = " % field):
			fields.append(field)
	TestFixtures.check(res, "tres_new_fields", fields.is_empty(), "missing: %s" % ", ".join(fields))


#Writes off with the folders pointed at DISK_DIR: the build fills memory, creates no folder, and the library reads it.
static func _case_memory_build(res: Dictionary) -> void:
	var builder_state: Array = _disk_begin()
	ContractResourceBuilder.write_enabled = false
	var out: Dictionary = ContractResourceBuilder.build_all()
	var no_files: bool = not DirAccess.dir_exists_absolute(DISK_DIR)
	TestFixtures.check(res, "memory_build_no_files", no_files and int(out.get("pruned", -1)) == 0
		and ContractResourceBuilder.memory_contracts.size() == int(out.get("contracts", -1))
		and ContractResourceBuilder.memory_contracts.size() == _live_contract_count()
		and not ContractResourceBuilder.memory_events.is_empty(),
		"out %s, folder %s, %d held" % [str(out), "absent" if no_files else "present",
		ContractResourceBuilder.memory_contracts.size()])
	var rescue: ContractData = ContractLibrary.contract("Rescue")
	var held: ContractData = ContractResourceBuilder.memory_contracts.get("Rescue") as ContractData
	var events: Array[String] = ContractLibrary.event_names()
	TestFixtures.check(res, "memory_build_library", rescue != null and held != null and rescue != held
		and rescue.contract_type == held.contract_type and events.size() == ContractResourceBuilder.memory_events.size(),
		"Rescue %s, %d event names" % ["null" if rescue == null else rescue.contract_type, events.size()])
	_disk_end(builder_state)


#Points the builder at DISK_DIR with writes on; returns what _disk_end puts back.
static func _disk_begin() -> Array:
	var kept: Array = [ContractResourceBuilder.write_enabled, ContractResourceBuilder.contract_dir,
		ContractResourceBuilder.event_dir]
	ContractResourceBuilder.write_enabled = true
	ContractResourceBuilder.contract_dir = DISK_DIR + "/Contracts"
	ContractResourceBuilder.event_dir = DISK_DIR + "/Events"
	return kept


#Restores the builder, deletes DISK_DIR and rebuilds so the library reads the live rows again.
static func _disk_end(kept: Array) -> void:
	ContractResourceBuilder.write_enabled = bool(kept[0])
	ContractResourceBuilder.contract_dir = String(kept[1])
	ContractResourceBuilder.event_dir = String(kept[2])
	_remove_tree(DISK_DIR)
	ContractResourceBuilder.build_all()


static func _remove_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub: String in DirAccess.get_directories_at(dir_path):
		_remove_tree(dir_path + "/" + sub)
	for file_name: String in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path + "/" + file_name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path))


#DataManager loads the three tables as a fresh read of the live sheets does; the header widths are a format check.
static func _case_new_tables(res: Dictionary) -> void:
	var loaded: Array = [["checks_loaded", DataManager.check_rows, ContractBuilderData.CHECKS_PATH],
		["descriptions_loaded", DataManager.description_rows, ContractBuilderData.DESCRIPTIONS_PATH],
		["organizations_loaded", DataManager.organization_rows, ContractBuilderData.ORGANIZATIONS_PATH]]
	for item: Array in loaded:
		var held: int = (item[1] as Array).size()
		var fresh: int = TsvReader.load_header_rows(String(item[2])).size()
		TestFixtures.check(res, String(item[0]), held == fresh, "%d rows held, %d in the sheet" % [held, fresh])
	var cells: Array[String] = []
	for path: String in [ContractBuilderData.CHECKS_PATH, ContractBuilderData.DESCRIPTIONS_PATH,
			ContractBuilderData.ORGANIZATIONS_PATH]:
		var first: String = FileAccess.get_file_as_string(path).replace("\r", "").split("\n")[0]
		cells.append(str(first.split("\t").size()))
	TestFixtures.check(res, "new_tsv_headers", ", ".join(cells) == "12, 2, 3", "header cells %s" % ", ".join(cells))


static func _area_type(area_name: String) -> String:
	return String(DataManager.get_area_by_name(area_name).get("type", ""))


static func _case_areas(res: Dictionary) -> void:
	TestFixtures.check(res, "area_urban_city", _area_type("Urban") == "City", _area_type("Urban"))
	var tbd: Array[String] = []
	for area: Dictionary in DataManager.areas_pool:
		if String(area.get("type", "")) == "TBD":
			tbd.append(String(area.get("name", "")))
	TestFixtures.check(res, "area_no_tbd_rows", tbd.is_empty(), TestFixtures.detail(tbd, DataManager.areas_pool.size(),
		"TBD rows"))
	var kept: Array[String] = []
	for area_name: String in ABSENT_TBD_AREAS:
		if not DataManager.get_area_by_name(area_name).is_empty():
			kept.append(area_name)
	TestFixtures.check(res, "area_tbd_names_absent", kept.is_empty(), TestFixtures.detail(kept, ABSENT_TBD_AREAS.size(),
		"names still rows"))
	var off: Array[String] = []
	for area_name: String in REAL_AREAS:
		var envs: Dictionary = DataManager.get_area_by_name(area_name).get("environments", {}) as Dictionary
		var want: Dictionary = REAL_AREAS[area_name]
		var same: bool = envs.size() == want.size()
		for key: String in want:
			same = same and int(envs.get(key, 0)) == int(want[key])
		if _area_type(area_name) != "Exterior" or not same:
			off.append("%s %s %s" % [area_name, _area_type(area_name), str(envs)])
	TestFixtures.check(res, "area_real_rows", off.is_empty(), TestFixtures.detail(off, REAL_AREAS.size(), "rows off"))
	TestFixtures.check(res, "area_tavern_interior", _area_type("Tavern") == "Interior", _area_type("Tavern"))
	var seen: Dictionary = {}
	var dups: Array[String] = []
	for area: Dictionary in DataManager.areas_pool:
		var area_name: String = String(area.get("name", ""))
		if seen.has(area_name):
			dups.append(area_name)
		seen[area_name] = true
	TestFixtures.check(res, "area_no_duplicates", dups.is_empty(),
		TestFixtures.detail(dups, DataManager.areas_pool.size(), "areas"))
	var urban: Dictionary = DataManager.get_area_by_name("Urban")
	var block: Dictionary = DataManager.get_area_by_name("City Block")
	var differ: Array[String] = []
	for key: Variant in block:
		if String(key) != "name" and String(key) != "row" and str(block[key]) != str(urban.get(key)):
			differ.append(String(key))
	TestFixtures.check(res, "area_urban_copies_city_block", not block.is_empty() and differ.is_empty(),
		"differs in %s" % ", ".join(differ))


static func _case_odds_allowed(res: Dictionary) -> void:
	var refused: Array[String] = []
	for area_name: String in ["Desert Plain", "Cavern", "Dungeon", "Urban", "City Block", "Tavern"]:
		if not ContractTerrain.odds_allowed(DataManager.get_area_by_name(area_name)):
			refused.append(area_name)
	TestFixtures.check(res, "odds_allowed_types", refused.is_empty(), "refused %s" % ", ".join(refused))
	var tbd_row: Dictionary = {"name": "TEST TBD", "type": "TBD"}
	TestFixtures.check(res, "odds_allowed_not_tbd", not ContractTerrain.odds_allowed(tbd_row)
		and ContractTerrain.odds_allowed(DataManager.get_area_by_name("Forest")), "TBD refused, Forest allowed")
	var drawn: Array[String] = []
	for area_name: String in ["Urban", "City Block", "Tavern"]:
		if ContractTerrain.drawable(DataManager.get_area_by_name(area_name)):
			drawn.append(area_name)
	if ContractTerrain.drawable(tbd_row):
		drawn.append("TBD")
	var kept: bool = ContractTerrain.drawable(DataManager.get_area_by_name("Desert Plain")) \
		and ContractTerrain.drawable(DataManager.get_area_by_name("Cavern")) \
		and ContractTerrain.drawable(DataManager.get_area_by_name("Dungeon")) \
		and ContractTerrain.drawable(DataManager.get_area_by_name("Forest"))
	TestFixtures.check(res, "drawable_types", drawn.is_empty() and kept, "drawable %s" % ", ".join(drawn))
	var listed: Array[String] = []
	for loc_name: String in DataManager.locations:
		var loc: LocationData = DataManager.locations[loc_name] as LocationData
		for entry: Dictionary in ContractTerrain.candidates(loc):
			if String((entry["area"] as Dictionary).get("type", "")) == "TBD":
				listed.append(loc_name)
	TestFixtures.check(res, "candidates_no_tbd", listed.is_empty(),
		TestFixtures.detail(listed, DataManager.locations.size(), "locations"))


#How many of DRAWS draws at loc land on area_name when the contract forces it at 100%.
static func _forced_hits(loc: LocationData, area_name: String) -> int:
	var contract := ContractData.new()
	contract.contract_type = "TEST Odds"
	var odds: Array[Dictionary] = [{"area": area_name, "percent": 100}]
	contract.terrain_odds = odds
	var hits: int = 0
	for _i: int in range(DRAWS):
		var picked: Dictionary = ContractTerrain.draw(loc, contract)
		if String((picked.get("area", {}) as Dictionary).get("name", "")) == area_name:
			hits += 1
	return hits


static func _case_draw(res: Dictionary) -> void:
	var loc: LocationData = DataManager.locations.get(ODDS_LOCATION, null) as LocationData
	if loc == null or not ContractTerrain.has_terrain(loc):
		TestFixtures.check(res, "draw_location", false, "%s is missing or has no terrain candidates" % ODDS_LOCATION)
		return
	var forest: int = _forced_hits(loc, "Forest")
	TestFixtures.check(res, "draw_forces_forest", forest == DRAWS, "%d of %d draws landed on Forest" % [forest, DRAWS])
	var gone: int = _forced_hits(loc, "Sea")
	TestFixtures.check(res, "draw_skips_absent_area", gone == 0, "%d of %d draws landed on Sea" % [gone, DRAWS])
	var urban: int = _forced_hits(loc, "Urban")
	TestFixtures.check(res, "draw_forces_city", urban == DRAWS, "%d of %d draws landed on Urban" % [urban, DRAWS])
	var tavern: int = _forced_hits(loc, "Tavern")
	TestFixtures.check(res, "draw_forces_interior", tavern == DRAWS, "%d of %d draws landed on Tavern" % [tavern, DRAWS])


static func _odds_warnings(cell: String) -> Array[String]:
	var out: Array[String] = []
	for text: String in BuilderFixtures._warnings_of({"Contract Name": "TEST Odds", "Contract Type": "Escort", "Terrain Odds": cell,
			"_row": 96}):
		if text.contains("column Terrain Odds"):
			out.append(text)
	return out


static func _case_odds_validator(res: Dictionary) -> void:
	var tbd: Array[String] = _odds_warnings("Forest 50")
	TestFixtures.check(res, "odds_tbd_silent", tbd.is_empty(), "; ".join(tbd))
	var unknown: Array[String] = _odds_warnings("Nowhere 50")
	TestFixtures.check(res, "odds_unknown_warns", unknown.size() == 1 and unknown[0].contains("unknown area Nowhere"),
		"; ".join(unknown))
	var forced: Array[String] = _odds_warnings("Urban 50, Tavern 25")
	TestFixtures.check(res, "odds_city_interior_silent", forced.is_empty(), "; ".join(forced))


#Each live header still holds what its fixture header holds: by name for the sheets read by column name, as a leading
#run of cells for the sheets read by column index. A live column added where the reader allows passes.
static func _case_live_headers(res: Dictionary) -> void:
	var by_name: Array[String] = [ContractBuilderData.CONTRACTS_PATH, ContractBuilderData.TYPES_PATH,
		ContractBuilderData.ORGANIZATIONS_PATH, ContractBuilderData.NPCS_PATH, ContractBuilderData.TRADITIONS_PATH,
		ContractBuilderData.EVENTS_PATH]
	for path: String in SheetFixtures.sheet_paths():
		var live: PackedStringArray = _header_cells(path)
		var fixture: PackedStringArray = _header_cells(SheetFixtures.path(path))
		var off: String = ""
		if by_name.has(path):
			var missing: Array[String] = []
			for cell: String in fixture:
				if cell == "":
					continue
				if live.count(cell) < fixture.count(cell) and not missing.has(cell):
					missing.append(cell)
			if not missing.is_empty():
				off = "%s lacks column %s" % [path.get_file(), ", ".join(missing)]
		else:
			for i: int in range(fixture.size()):
				var got: String = live[i] if i < live.size() else "(none)"
				if got != fixture[i]:
					off = "%s cell %d is %s, fixture %s" % [path.get_file(), i, got, fixture[i]]
					break
		var key: String = "live_headers_" + path.get_file().get_basename().to_lower().replace(" ", "_")
		TestFixtures.check(res, key, fixture.size() > 0 and off == "",
			off if off != "" else "%d live cells, %d fixture cells" % [live.size(), fixture.size()])


#The first line of a sheet split on tab, each cell stripped as TsvReader.row_get does; empty when the file cannot be read.
static func _header_cells(path: String) -> PackedStringArray:
	var text: String = FileAccess.get_file_as_string(path)
	var cells: PackedStringArray = PackedStringArray()
	if text == "":
		return cells
	for cell: String in text.split("\n")[0].split("\t"):
		cells.append(cell.strip_edges())
	return cells
