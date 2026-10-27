class_name BuilderEventTests

#EventConfig, the Events.tsv readers, the contract summaries, the event rules of ContractRowWriter and the event
#row it writes, on user:// copies of the fixture sheets.
#Run: godot --headless --path . -- --builder-event-tests


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var sums: Dictionary = SheetFixtures.sheet_sums()
	_case_event_config_parse(res)
	_case_event_config_compose(res)
	_case_event_config_fields(res)
	_case_event_config_validate(res)
	_case_event_config_numbers(res)
	BuilderFixtures._scratch_case(res, "builder_data_events", _case_builder_data_events)
	BuilderFixtures._scratch_case(res, "contract_summaries", _case_contract_summaries)
	BuilderFixtures._scratch_case(res, "writer_event_rules", _case_writer_event_rules)
	BuilderFixtures._scratch_case(res, "writer_event_round_trip", _case_writer_event_round_trip)
	SheetFixtures.tsv_guard(res, sums)
	SheetFixtures.fixture_check(res, "fixture_untouched")
	return TestFixtures.summarize(res, "BUILDER EVENT")


#EventConfig.parse: blank pairs and keys skipped, keys lowered, an inner ", " list kept, a pair without "=" kept blank.
static func _case_event_config_parse(res: Dictionary) -> void:
	var blank: Dictionary = EventConfig.parse("")
	TestFixtures.check(res, "event_config_parse_blank", blank.is_empty(), str(blank))
	var one: Dictionary = EventConfig.parse("bandits=1.5")
	TestFixtures.check(res, "event_config_parse_one", one == {"bandits": "1.5"}, str(one))
	var two: Dictionary = EventConfig.parse("chase=foot; chasing=mercs")
	TestFixtures.check(res, "event_config_parse_order", two.keys() == ["chase", "chasing"]
		and two.values() == ["foot", "mercs"], str(two))
	var listed: Dictionary = EventConfig.parse(" types=Beast, Undead ;monsters=all")
	TestFixtures.check(res, "event_config_parse_list", listed == {"types": "Beast, Undead", "monsters": "all"},
		str(listed))
	var upper: Dictionary = EventConfig.parse("BANDITS=2")
	TestFixtures.check(res, "event_config_parse_lower", upper == {"bandits": "2"}, str(upper))
	var bad: Dictionary = EventConfig.parse("oops")
	TestFixtures.check(res, "event_config_parse_bad_pair", bad == {"oops": ""}, str(bad))
	var empty: Dictionary = EventConfig.parse(";;")
	TestFixtures.check(res, "event_config_parse_separators", empty.is_empty(), str(empty))
	var keyless: Dictionary = EventConfig.parse("=5; bandits=2; = ")
	TestFixtures.check(res, "event_config_parse_blank_key", keyless == {"bandits": "2"}, str(keyless))


#EventConfig.compose: the order keys first, blank values left out, other keys after; default_cell from the defaults.
static func _case_event_config_compose(res: Dictionary) -> void:
	var order: Array[String] = ["bandits"]
	var one: String = EventConfig.compose({"bandits": "2"}, order)
	TestFixtures.check(res, "event_config_compose_one", one == "bandits=2", one)
	var chase_order: Array[String] = ["chase", "chasing"]
	var skipped: String = EventConfig.compose({"chase": " ", "chasing": "target"}, chase_order)
	TestFixtures.check(res, "event_config_compose_blank", skipped == "chasing=target", skipped)
	var extra: String = EventConfig.compose({"zeta": "1", "chasing": "mercs", "chase": "foot"}, chase_order)
	TestFixtures.check(res, "event_config_compose_extra", extra == "chase=foot; chasing=mercs; zeta=1", extra)
	var chase: String = EventConfig.compose(EventConfig.defaults("Chase"), EventConfig.keys("Chase"))
	TestFixtures.check(res, "event_config_compose_defaults", chase == "chase=foot; chasing=mercs"
		and EventConfig.default_cell("Chase") == chase, chase)
	var bandits: String = EventConfig.default_cell("Fight Bandits")
	TestFixtures.check(res, "event_config_default_cell", bandits == "bandits=1" and EventConfig.default_cell("Battle") == ""
		and EventConfig.default_cell("Prison Break") == "", bandits)
	var again: String = EventConfig.compose(EventConfig.parse("chasing=target; chase=vehicle"), chase_order)
	TestFixtures.check(res, "event_config_compose_parsed", again == "chase=vehicle; chasing=target", again)


#EventConfig.fields, keys and PLANNED: the table per event, and copies a caller may change freely.
static func _case_event_config_fields(res: Dictionary) -> void:
	var bandits: Array[Dictionary] = EventConfig.fields("Fight Bandits")
	var field: Dictionary = bandits[0] if bandits.size() == 1 else {}
	TestFixtures.check(res, "event_config_fields_bandits", String(field.get("key", "")) == "bandits"
		and String(field.get("kind", "")) == EventConfig.KIND_MULTIPLIER and String(field.get("default", "")) == "1"
		and is_equal_approx(float(field.get("min", 0.0)), 0.5) and is_equal_approx(float(field.get("max", 0.0)), 4.0)
		and is_equal_approx(float(field.get("step", 0.0)), 0.5), str(bandits))
	var soldiers: Array[Dictionary] = EventConfig.fields("Military Battle")
	TestFixtures.check(res, "event_config_fields_soldiers", soldiers.size() == 1
		and String(soldiers[0]["key"]) == "soldiers" and String(soldiers[0]["label"]) == "Soldier multiplier",
		str(soldiers))
	var chase: Array[Dictionary] = EventConfig.fields("Chase")
	var kinds: Array[String] = []
	for one: Dictionary in chase:
		kinds.append("%s %s %s" % [String(one["key"]), String(one["kind"]), String(one["default"])])
	var want: Array[String] = ["chase choice foot", "chasing choice mercs"]
	TestFixtures.check(res, "event_config_fields_chase", kinds == want, ", ".join(kinds))
	TestFixtures.check(res, "event_config_fields_empty", EventConfig.fields("Prison Break").is_empty()
		and EventConfig.fields("Nope").is_empty() and EventConfig.keys("Nope").is_empty(),
		"Prison Break and Nope list no fields")
	var keys: Array[String] = EventConfig.keys("Chase")
	var key_order: Array[String] = ["chase", "chasing"]
	TestFixtures.check(res, "event_config_keys_order", keys == key_order, ", ".join(keys))
	var planned: Array[String] = ["Fight Bandits", "Military Battle", "Prison Break", "Chase"]
	TestFixtures.check(res, "event_config_planned", EventConfig.PLANNED == planned
		and EventConfig.FIELDS.has("Prison Break") and not EventConfig.FIELDS.has("Fight Monsters"),
		", ".join(EventConfig.PLANNED))
	if chase.size() == 2:
		chase[0]["default"] = "vehicle"
		(chase[1]["options"] as Array).append("nobody")
	chase.clear()
	var fresh: Array[Dictionary] = EventConfig.fields("Chase")
	TestFixtures.check(res, "event_config_fields_copy", fresh.size() == 2 and String(fresh[0]["default"]) == "foot"
		and (fresh[1]["options"] as Array).size() == 2, str(fresh))


#EventConfig.validate: the cells that pass, then one failure per reason with its exact text.
static func _case_event_config_validate(res: Dictionary) -> void:
	var passing: Array = [["Fight Bandits", ""], ["Fight Bandits", "bandits=1"], ["Fight Bandits", "bandits=2.5"],
		["Chase", "chase=vehicle"], ["Chase", "chase=foot; chasing=target"], ["Chase", "chasing=mercs"],
		["Military Battle", " soldiers = 4 ;"], ["Nope", ""], ["Prison Break", " "], ["Prison Break", ";"],
		["Nope", " ; "]]
	var refused: Array[String] = []
	for item: Array in passing:
		var reason: String = EventConfig.validate(String(item[0]), String(item[1]))
		if reason != "":
			refused.append("%s [%s]: %s" % [String(item[0]), String(item[1]), reason])
	TestFixtures.check(res, "event_config_validate_ok", refused.is_empty(),
		TestFixtures.detail(refused, passing.size(), "cells refused"))
	var range_text: String = "must be 0.5 to 4 in steps of 0.5"
	var failing: Array = [["pair", "Fight Bandits", "bandits=1; oops", "bad pair oops"],
		["key", "Fight Bandits", "bandits=2; monsters=all", "Fight Bandits has no option monsters"],
		["no_fields", "Prison Break", "guards=2", "Prison Break takes no Event Config"],
		["unknown_event", "Nope", "bandits=1", "Nope takes no Event Config"],
		["number", "Fight Bandits", "bandits=many", "bandits " + range_text],
		["below", "Fight Bandits", "bandits=0", "bandits " + range_text],
		["above", "Military Battle", "soldiers=4.5", "soldiers " + range_text],
		["grid", "Fight Bandits", "bandits=1.3", "bandits " + range_text],
		["choice", "Chase", "chase=horse", "chase must be foot or vehicle"],
		["choice_second", "Chase", "chase=foot; chasing=nobody", "chasing must be mercs or target"],
		["no_fields_pair", "Prison Break", "oops", "bad pair oops"],
		["unknown_event_pair", "Nope", "oops", "Nope takes no Event Config"],
		["blank_key", "Fight Bandits", "=5", "bad pair =5"],
		["repeat", "Fight Bandits", "bandits=1; bandits=2", "repeated option bandits"],
		["repeat_case", "Chase", "chase=foot; CHASE=foot", "repeated option chase"],
		["near_grid", "Fight Bandits", "bandits=1.000001", "bandits " + range_text],
		["exponent", "Fight Bandits", "bandits=1e", "bandits " + range_text],
		["plus", "Military Battle", "soldiers=+2", "soldiers " + range_text],
		["bare_point", "Fight Bandits", "bandits=1.", "bandits " + range_text]]
	for item: Array in failing:
		var got: String = EventConfig.validate(String(item[1]), String(item[2]))
		TestFixtures.check(res, "event_config_validate_" + String(item[0]), got == String(item[3]), got)


#EventConfig.format_number and parse_number, and the value readers, which fall back to the field default.
static func _case_event_config_numbers(res: Dictionary) -> void:
	var texts: Array[String] = [EventConfig.format_number(1.0), EventConfig.format_number(1.5),
		EventConfig.format_number(2.0), EventConfig.format_number(0.5)]
	var want: Array[String] = ["1", "1.5", "2", "0.5"]
	TestFixtures.check(res, "event_config_format_number", texts == want, ", ".join(texts))
	var parsed: float = EventConfig.parse_number("2.5")
	TestFixtures.check(res, "event_config_parse_number", is_equal_approx(parsed, 2.5)
		and is_nan(EventConfig.parse_number("x")) and is_nan(EventConfig.parse_number("")), str(parsed))
	var loose: Array[String] = []
	for text: String in ["1e", "+2", "1.", ".5", "1e0", "0x2", "inf", "nan", "2,5"]:
		if not is_nan(EventConfig.parse_number(text)):
			loose.append(text)
	TestFixtures.check(res, "event_config_parse_number_plain", loose.is_empty()
		and EventConfig.parse_number("-1.5") == -1.5 and EventConfig.parse_number(" 4 ") == 4.0,
		"read as numbers: %s" % ", ".join(loose))
	var near: float = EventConfig.multiplier_value("Fight Bandits", "bandits", "bandits=1.000001")
	var half: float = EventConfig.multiplier_value("Military Battle", "soldiers", "soldiers=0.5")
	TestFixtures.check(res, "event_config_multiplier_grid", near == 1.0 and half == 0.5, "%s, %s" % [near, half])
	var good: float = EventConfig.multiplier_value("Fight Bandits", "bandits", "bandits=2.5")
	var fallback: float = EventConfig.multiplier_value("Fight Bandits", "bandits", "bandits=9")
	var missing: float = EventConfig.multiplier_value("Military Battle", "soldiers", "")
	TestFixtures.check(res, "event_config_multiplier_value", is_equal_approx(good, 2.5)
		and is_equal_approx(fallback, 1.0) and is_equal_approx(missing, 1.0), "%s, %s, %s" % [good, fallback, missing])
	var picked: String = EventConfig.choice_value("Chase", "chasing", "chase=foot; chasing=target")
	var bad_choice: String = EventConfig.choice_value("Chase", "chase", "chase=horse")
	var unset: String = EventConfig.choice_value("Chase", "chasing", "")
	TestFixtures.check(res, "event_config_choice_value", picked == "target" and bad_choice == "foot" and unset == "mercs",
		"%s, %s, %s" % [picked, bad_choice, unset])
	TestFixtures.check(res, "event_config_value_other_kind",
		is_nan(EventConfig.multiplier_value("Chase", "chase", "chase=foot"))
		and EventConfig.choice_value("Fight Bandits", "bandits", "bandits=2") == "",
		"a key of the other kind reads as NAN or blank")


#contract_summaries takes the mean of the Level and Difficulty bounds: a blank Min reads as 0 (Level) or
#StarRangePicker.MIN_VALUE (Difficulty) when Max is set, a Min alone counts, none is -1.0; the max keys hold the raw Max
#cell. sorted_summaries keeps a missing number last either way, breaks ties by name and sorts an unknown key by name.
static func _case_contract_summaries(res: Dictionary) -> void:
	var lines: Array[String] = ["Contract Name\tContract Type\tIssuer Type\tLevel Min\tLevel Max\tDifficulty Min\tDifficulty Max",
		"B Half\tEscort\tplace\t\t4\t1.5\t", "A Range\tEscort\tperson\t3\t7\t1\t2.5",
		"C None\tRescue\torg\t\t\t\t", "D Tie\tRescue\t\t5\t5\t\t"]
	lines.append("E Floor\tHelp\torg\t2\t6\t\t1.5")
	if not BuilderFixtures._store_text(ContractBuilderData.contracts_path, "\n".join(lines)):
		TestFixtures.check(res, "contract_summaries_write", false, "cannot write the scratch Contracts.tsv")
		return
	var got: Dictionary = {}
	var maxes: Dictionary = {}
	for summary: Dictionary in ContractBuilderData.contract_summaries():
		got[String(summary["name"])] = [float(summary["level"]), float(summary["difficulty"])]
		maxes[String(summary["name"])] = [float(summary["level_max"]), float(summary["diff_max"])]
	var want: Dictionary = {"B Half": [2.0, 1.5], "A Range": [5.0, 1.75], "C None": [-1.0, -1.0], "D Tie": [5.0, -1.0],
		"E Floor": [4.0, 1.0]}
	TestFixtures.check(res, "contract_summaries_averages", got == want, str(got))
	var want_maxes: Dictionary = {"B Half": [4.0, -1.0], "A Range": [7.0, 2.5], "C None": [-1.0, -1.0],
		"D Tie": [5.0, -1.0], "E Floor": [6.0, 1.5]}
	TestFixtures.check(res, "contract_summaries_maxes", maxes == want_maxes, str(maxes))
	var orders: Array[String] = []
	for args: Array in [["level", false], ["level", true], ["bogus", false], ["difficulty", true]]:
		var names: Array[String] = []
		for summary: Dictionary in ContractBuilderData.sorted_summaries(String(args[0]), bool(args[1])):
			names.append(String(summary["name"]))
		orders.append(", ".join(names))
	var want_orders: Array[String] = ["B Half, E Floor, A Range, D Tie, C None", "A Range, D Tie, E Floor, B Half, C None",
		"A Range, B Half, C None, D Tie, E Floor", "A Range, B Half, E Floor, C None, D Tie"]
	TestFixtures.check(res, "contract_summaries_sorted", orders == want_orders, " | ".join(orders))


#The Events.tsv readers on the copy: the Primary names in sheet order, the planned names after them, is_planned, an
#appended Primary row read at the end, a repeated name kept once, and reset_paths back on the res:// constant.
static func _case_builder_data_events(res: Dictionary) -> void:
	var names: Array[String] = ContractBuilderData.event_names()
	var primary: Array[String] = ["Poison the Target", "Put on a Show", "Deliver the Prisoner", "Identify the Killer",
		"Assist with the Skirmish", "Slay the Monster", "Save the Trapped Civilian", "Dig up the Buried Treasure",
		"Battle", "Competition", "Rescue the Captive"]
	TestFixtures.check(res, "builder_data_event_names", names == primary, ", ".join(names))
	var other: Array[String] = []
	for row: Dictionary in TsvReader.load_header_rows(ContractBuilderData.events_path):
		var row_name: String = String(row.get("Event Name", ""))
		if String(row.get("Event Type", "")) != "Primary" and row_name != "":
			other.append(row_name)
	var leaked: Array[String] = []
	for row_name: String in other:
		if names.has(row_name):
			leaked.append(row_name)
	TestFixtures.check(res, "builder_data_event_primary_only", other.size() == 8 and leaked.is_empty(),
		"%d other rows; leaked: %s" % [other.size(), ", ".join(leaked)])
	var mishaps: Array[String] = ContractBuilderData.mishap_names()
	TestFixtures.check(res, "builder_data_mishap_names", mishaps == ["Tavern Brawl", "Ambush", "Kidnapping"]
		and not names.has("Ambush"), ", ".join(mishaps))
	var options: Array[String] = ContractBuilderData.event_options()
	var head: Array[String] = []
	head.assign(options.slice(0, names.size()))
	var tail: Array[String] = []
	tail.assign(options.slice(names.size()))
	TestFixtures.check(res, "builder_data_event_options", head == names and tail == EventConfig.PLANNED,
		", ".join(tail))
	TestFixtures.check(res, "builder_data_is_planned", ContractBuilderData.is_planned("Chase")
		and not ContractBuilderData.is_planned("Battle") and not ContractBuilderData.is_planned("Ghost"),
		"Chase planned; Battle and Ghost not")
	var cells: Array[String] = BuilderFixtures._cells(13, "Test Event")
	cells[1] = "Primary"
	var appended: Dictionary = TsvRowWriter.append_row(ContractBuilderData.events_path, cells)
	var after: Array[String] = ContractBuilderData.event_names()
	TestFixtures.check(res, "builder_data_event_appended", bool(appended["ok"]) and after.size() == 12
		and after[after.size() - 1] == "Test Event" and ContractBuilderData.event_options().size() == 16,
		"%s; %s" % [BuilderFixtures._dict_text(appended, BuilderFixtures.RESULT_KEYS), ", ".join(after)])
	var repeat: Array[String] = BuilderFixtures._cells(13, "Battle")
	repeat[1] = "Primary"
	var repeated: Dictionary = TsvRowWriter.append_row(ContractBuilderData.events_path, repeat)
	var kept: Array[String] = ContractBuilderData.event_names()
	TestFixtures.check(res, "builder_data_event_repeat", bool(repeated["ok"]) and kept == after,
		"%s; %d names" % [BuilderFixtures._dict_text(repeated, BuilderFixtures.RESULT_KEYS), kept.size()])


#A _writer_draft under Style event with the Completion, Time and Consequence the event cases pass with.
static func _event_draft(title: String) -> ContractDraft:
	var draft: ContractDraft = BuilderFixtures._writer_draft(title)
	draft.style = "event"
	draft.completion = "event:Battle"
	draft.time = 90
	draft.consequence = "hp -2, guild -1"
	return draft


#check() runs the event rules after the check rules: each failure with its text, the first rule first, a Completion
#other than event:<name> refused and not written, then the drafts that pass, an event name Events.tsv lacks among them.
static func _case_writer_event_rules(res: Dictionary) -> void:
	var draft: ContractDraft = _event_draft("Lamp Event")
	draft.completion = ""
	var reason: String = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_completion_empty", reason == ContractRowCheck.EVENT_COMPLETION_EMPTY
		and reason == "Completion is empty: Style event needs an event", reason)
	draft.time = -1
	draft.consequence = "hp -10"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_first_rule", reason == ContractRowCheck.EVENT_COMPLETION_EMPTY, reason)
	var expected: String = "Completion: expected event:<name> under Style event, got "
	var malformed: Array = [["event:", ContractRowCheck.EVENT_COMPLETION_EMPTY],
		[" event:  ", ContractRowCheck.EVENT_COMPLETION_EMPTY], ["Battle", expected + "Battle"],
		["EVENT:Chase", expected + "EVENT:Chase"], ["a=1:2", expected + "a=1:2"],
		["Fight Bandits", expected + "Fight Bandits"]]
	var misjudged: Array[String] = []
	for item: Array in malformed:
		draft = _event_draft("Lamp Event")
		draft.completion = String(item[0])
		draft.event_config = "bandits=2"
		reason = ContractRowCheck.check(draft)
		if reason != String(item[1]):
			misjudged.append("[%s]: %s" % [String(item[0]), reason])
	TestFixtures.check(res, "writer_event_completion_malformed", misjudged.is_empty(),
		TestFixtures.detail(misjudged, malformed.size(), "completions misjudged"))
	draft = _event_draft("Lamp Event")
	draft.completion = "Battle"
	var sheet_before: PackedByteArray = BuilderFixtures._bytes_of(ContractBuilderData.contracts_path)
	var refused: Dictionary = ContractRowWriter.write(draft)
	TestFixtures.check(res, "writer_event_completion_write_refused", not bool(refused["ok"])
		and String(refused["error"]) == ContractRowWriter.EVENT_COMPLETION_EXPECTED % "Battle"
		and BuilderFixtures._bytes_of(ContractBuilderData.contracts_path) == sheet_before, BuilderFixtures._dict_text(refused, BuilderFixtures.WRITTEN_KEYS))
	draft = _event_draft("Lamp Event")
	draft.style = "check"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_style", reason == "Completion names an event but Style is check", reason)
	draft.style = "timeline"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_style_timeline", reason == "Completion names an event but Style is timeline",
		reason)
	draft = _event_draft("Lamp Event")
	draft.completion = "event:Chase"
	draft.event_config = "chase=horse"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_config", reason == "Event Config: chase must be foot or vehicle", reason)
	draft.completion = "event:Battle"
	draft.event_config = "bandits=1"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_config_no_fields", reason == "Event Config: Battle takes no Event Config", reason)
	draft = BuilderFixtures._writer_draft("Lamp Event")
	draft.event_config = "bandits=1"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_config_style", reason == "Event Config is set but Style is check", reason)
	draft = _event_draft("Lamp Event")
	draft.time = -1
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_time", reason == ContractRowCheck.TIME_NEGATIVE
		and reason == "Time must be 0 or more minutes", reason)
	draft = _event_draft("Lamp Event")
	draft.consequence = "hp -10"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_consequence", reason == "Consequence: bad token hp -10", reason)
	draft = _event_draft("Lamp Event")
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_pass_battle", reason == "", reason)
	draft.completion = "event:Ghost"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_pass_unknown", reason == "", reason)
	draft.completion = "event:Fight Bandits"
	draft.event_config = "bandits=2"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_event_pass_planned", reason == "", reason)


#The passing event draft written to the copies: its four event cells read back, from_row restores them, no Checks.tsv
#row is appended and the res:// sheets keep their bytes.
static func _case_writer_event_round_trip(res: Dictionary) -> void:
	var sums: Dictionary = SheetFixtures.sheet_sums()
	var checks: PackedByteArray = BuilderFixtures._bytes_of(ContractBuilderData.checks_path)
	var check_rows: int = ContractBuilderData.check_rows().size()
	var lines: int = BuilderFixtures._text_of(ContractBuilderData.contracts_path).split("\n", false).size()
	var written: Dictionary = ContractRowWriter.write(_event_draft("Lamp Event"))
	TestFixtures.check(res, "writer_event_round_trip_ok", bool(written["ok"]) and int(written["line"]) == lines
		and TsvRowWriter.find_row(ContractBuilderData.contracts_path, 0, "Lamp Event") == lines
		and not bool(written["check"]), "%s; want line %d" % [BuilderFixtures._dict_text(written, BuilderFixtures.WRITTEN_KEYS), lines])
	var row: Dictionary = ContractBuilderData.contract_row("Lamp Event")
	var cells: Array[String] = [String(row.get("Completion", "")), String(row.get("Event Config", "")),
		String(row.get("Time", "")), String(row.get("Consequence", ""))]
	var want: Array[String] = ["event:Battle", "", "90", "hp -2, guild -1"]
	TestFixtures.check(res, "writer_event_round_trip_cells", cells == want, " | ".join(cells))
	var back: ContractDraft = ContractDraft.new()
	back.from_row(row)
	TestFixtures.check(res, "writer_event_round_trip_draft", back.time == 90 and back.consequence == "hp -2, guild -1"
		and back.completion == "event:Battle" and back.style == "event" and back.event_config == "",
		"time %d, consequence %s" % [back.time, back.consequence])
	var rows_after: int = ContractBuilderData.check_rows().size()
	TestFixtures.check(res, "writer_event_round_trip_no_check", BuilderFixtures._bytes_of(ContractBuilderData.checks_path) == checks
		and rows_after == check_rows, "%d Checks.tsv rows, %d before" % [rows_after, check_rows])
	TestFixtures.check(res, "writer_event_round_trip_res", SheetFixtures.sheet_sums() == sums
		and ContractBuilderData.contracts_path != ContractBuilderData.CONTRACTS_PATH, "the res:// sheets keep their bytes")
