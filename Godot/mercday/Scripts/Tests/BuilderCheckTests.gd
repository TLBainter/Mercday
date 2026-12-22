class_name BuilderCheckTests

#CheckSheet, the Checks, Stats, Circumstances and Knowledges and Tools readers, ContractDraft.check_row,
#the check rules and the Checks.tsv row ContractRowWriter appends, on user:// copies of the fixture sheets.
#Run: godot --headless --path . -- --builder-check-tests

const CHECK_KEYS: Array[String] = ["ok", "check", "error"]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var sums: Dictionary = SheetFixtures.sheet_sums()
	_case_check_sheet_lists(res)
	_case_check_sheet_percents(res)
	BuilderFixtures._fixture_case(res, _case_check_sheet_signed)
	_case_check_sheet_scalars(res)
	_case_check_sheet_summary(res)
	_case_check_sheet_unsavory_opposed(res)
	_case_check_sheet_ascii(res)
	BuilderFixtures._scratch_case(res, "data_check_readers", _case_data_check_readers)
	BuilderFixtures._fixture_case(res, _case_draft_check_row)
	BuilderFixtures._scratch_case(res, "row_writer_check_rules", _case_row_writer_check_rules)
	BuilderFixtures._scratch_case(res, "writer_check_completion", _case_writer_check_completion)
	_case_share_balance(res)
	BuilderFixtures._scratch_case(res, "row_writer_check_append", _case_row_writer_check_append)
	BuilderFixtures._scratch_case(res, "row_writer_check_sheet", _case_row_writer_check_sheet)
	BuilderFixtures._scratch_case(res, "row_writer_check_edit_rules", _case_row_writer_check_edit_rules)
	BuilderFixtures._scratch_case(res, "row_writer_check_edit", _case_row_writer_check_edit)
	BuilderFixtures._scratch_case(res, "row_writer_opposed", _case_row_writer_opposed)
	_case_draft_edited_checks(res)
	BuilderFixtures._scratch_case(res, "review_text_check", _case_review_text_check)
	SheetFixtures.tsv_guard(res, sums)
	SheetFixtures.fixture_check(res, "fixture_untouched")
	return TestFixtures.summarize(res, "BUILDER CHECK")


static func _case_check_sheet_lists(res: Dictionary) -> void:
	var names: Array[String] = ["Cognition", "Wile"]
	var text: String = CheckSheet.format_names(names)
	TestFixtures.check(res, "check_sheet_lists_format", text == "Cognition, Wile", text)
	var parsed: Array[String] = TsvReader.split_field("Cognition, Wile,, ")
	var blank: Array[String] = TsvReader.split_field("")
	TestFixtures.check(res, "check_sheet_lists_parse", parsed == names and blank.is_empty(),
		"%s; %d from a blank cell" % [", ".join(parsed), blank.size()])


static func _case_check_sheet_percents(res: Dictionary) -> void:
	var entries: Array[Dictionary] = [{"name": "Clever (Cognition)", "percent": 10},
		{"name": "Notice (Cognition)", "percent": 0}]
	var text: String = CheckSheet.format_percents(entries)
	TestFixtures.check(res, "check_sheet_percents_format", text == "Clever (Cognition) 10, Notice (Cognition) 0", text)
	var parsed: Array[Dictionary] = CheckSheet.parse_entries(text)
	var bare: Array[Dictionary] = CheckSheet.parse_entries("Lore")
	var lore: Array[Dictionary] = [{"name": "Lore", "percent": 0}]
	TestFixtures.check(res, "check_sheet_percents_parse", parsed == entries and bare == lore
		and CheckSheet.parse_entries("").is_empty(), "%s; %s" % [str(parsed), str(bare)])


#format_signed over the ten traditions in sheet order keeps the nonzero ones, each with its sign.
static func _case_check_sheet_signed(res: Dictionary) -> void:
	var values: Dictionary = {"Mage": -5, "Warrior": 15}
	var entries: Array[Dictionary] = []
	for tradition: String in ContractBuilderData.tradition_names():
		entries.append({"name": tradition, "value": int(values.get(tradition, 0))})
	var text: String = CheckSheet.format_signed(entries)
	TestFixtures.check(res, "check_sheet_signed_format", entries.size() == 10 and text == "Mage -5, Warrior +15",
		"%d traditions: %s" % [entries.size(), text])
	var parsed: Array[Dictionary] = CheckSheet.parse_entries(text, "value")
	var want: Array[Dictionary] = [{"name": "Mage", "value": -5}, {"name": "Warrior", "value": 15}]
	var brave: Array[Dictionary] = [{"name": "Brave", "value": 0}]
	TestFixtures.check(res, "check_sheet_signed_parse", parsed == want and CheckSheet.parse_entries("Brave", "value") == brave,
		str(parsed))


static func _case_check_sheet_scalars(res: Dictionary) -> void:
	var shown: Array[String] = [CheckSheet.format_multiplier(1.0), CheckSheet.format_multiplier(1.5),
		CheckSheet.format_multiplier(4.0)]
	var shown_want: Array[String] = ["1", "1.5", "4"]
	var reads: Array[float] = [CheckSheet.parse_multiplier(""), CheckSheet.parse_multiplier("1.5"),
		CheckSheet.parse_multiplier("x"), CheckSheet.parse_multiplier("9")]
	var reads_want: Array[float] = [1.0, 1.5, 1.0, 4.0]
	TestFixtures.check(res, "check_sheet_multiplier", shown == shown_want and reads == reads_want,
		"%s; %s" % [", ".join(shown), str(reads)])
	var times: Array[int] = [CheckSheet.parse_time("90"), CheckSheet.parse_time(""), CheckSheet.parse_time("-5")]
	var times_want: Array[int] = [90, 0, 0]
	TestFixtures.check(res, "check_sheet_time", CheckSheet.format_time(60) == "60" and CheckSheet.format_time(0) == ""
		and times == times_want, "%s; %s" % [CheckSheet.format_time(60), str(times)])
	TestFixtures.check(res, "check_sheet_opposed", CheckSheet.format_opposed(true) == "Yes"
		and CheckSheet.format_opposed(false) == "No" and CheckSheet.parse_opposed("yes")
		and not CheckSheet.parse_opposed("No") and not CheckSheet.parse_opposed(""), "Yes and No")
	var values: Dictionary = {"retry": 0, "hp": -2, "ep": 0, "mp": 0, "guild": -1, "flaws": 0}
	var zeros: Dictionary = {"retry": 0, "hp": 0, "ep": 0, "mp": 0, "guild": 0, "flaws": 0}
	var text: String = CheckSheet.format_consequence(values)
	TestFixtures.check(res, "check_sheet_consequence_format", text == "hp -2, guild -1"
		and CheckSheet.format_consequence(zeros) == "", text)
	var parsed: Dictionary = CheckSheet.parse_consequence(text)
	var capped: Dictionary = CheckSheet.parse_consequence("hp -20, nope -1")
	var bare: Dictionary = CheckSheet.parse_consequence("retry")
	TestFixtures.check(res, "check_sheet_consequence_parse", parsed == values and capped.size() == 6
		and int(capped.get("hp", 0)) == -9 and not capped.has("nope") and int(bare.get("retry", 0)) == -1,
		"%s; %s; %s" % [str(parsed), str(capped), str(bare)])


#The summary skips the name and the blank columns; blank_row and HEADER match the sheet's twelve columns.
static func _case_check_sheet_summary(res: Dictionary) -> void:
	var text: String = CheckSheet.summary(BuilderFixtures.CHECK_CELLS)
	TestFixtures.check(res, "check_sheet_summary", text == "\n".join(PackedStringArray(BuilderFixtures.CHECK_SUMMARY)), text.c_escape())
	var named: Array[String] = []
	named.assign(BuilderFixtures.CHECK_CELLS)
	named[CheckSheet.OPPOSED_CHECK] = "Other"
	var no: Array[String] = []
	no.assign(BuilderFixtures.CHECK_CELLS)
	no[CheckSheet.OPPOSED] = "No"
	var named_text: String = CheckSheet.summary(named)
	var no_text: String = CheckSheet.summary(no)
	TestFixtures.check(res, "check_sheet_summary_opposed", named_text.contains("Opposed: Other")
		and not named_text.contains("Opposed Check") and not no_text.contains("Opposed"),
		"%s | %s" % [named_text.c_escape(), no_text.c_escape()])
	var blank: Array[String] = CheckSheet.blank_row()
	var first: String = BuilderFixtures._text_of(ContractBuilderData.CHECKS_PATH).replace("\r", "").split("\n")[0]
	var header: PackedStringArray = first.split("\t")
	TestFixtures.check(res, "check_sheet_header", blank.size() == 12 and blank.count("") == 12 and header.size() == 12
		and header == PackedStringArray(CheckSheet.HEADER) and header[CheckSheet.UNSAVORY] == "Unsavory",
		"%d blank cells; %s" % [blank.size(), " | ".join(header)])


#Unsavory reads blank as 0, clamps to 0..100 and writes 0 as blank; the opposed cells round trip.
static func _case_check_sheet_unsavory_opposed(res: Dictionary) -> void:
	TestFixtures.check(res, "check_sheet_unsavory", CheckSheet.format_unsavory(35) == "35"
		and CheckSheet.parse_unsavory("35") == 35 and CheckSheet.parse_unsavory("") == 0
		and CheckSheet.parse_unsavory("140") == 100 and CheckSheet.format_unsavory(0) == ""
		and CheckSheet.format_unsavory(140) == "100", "%s; %d; %d" % [CheckSheet.format_unsavory(35),
		CheckSheet.parse_unsavory(""), CheckSheet.parse_unsavory("140")])
	var modes: Array[String] = [CheckSheet.MODE_NO, CheckSheet.MODE_SAME, "Other"]
	var wrong: Array[String] = []
	for mode: String in modes:
		var cells: Array[String] = CheckSheet.format_opposed_cells(mode, "")
		var back: String = CheckSheet.parse_opposed_mode(cells[0], cells[1])
		if back != mode:
			wrong.append("%s -> %s/%s -> %s" % [mode, cells[0], cells[1], back])
	var different: Array[String] = CheckSheet.format_opposed_cells(CheckSheet.MODE_DIFFERENT, "Other")
	if different[0] != "Yes" or different[1] != "Other":
		wrong.append("different -> %s" % "/".join(PackedStringArray(different)))
	var no: Array[String] = CheckSheet.format_opposed_cells(CheckSheet.MODE_NO, "Other")
	if no[0] != "No" or no[1] != "":
		wrong.append("no keeps a name")
	TestFixtures.check(res, "check_sheet_opposed_modes", wrong.is_empty(), TestFixtures.detail(wrong, modes.size() + 2,
		"modes do not round trip"))


#A check name is a lookup key: a double quote, a tab, a control code, 127 and above fail is_ascii.
static func _case_check_sheet_ascii(res: Dictionary) -> void:
	var refused: Array[String] = ["Trial \"of\" Wit", "Trial\tof Wit", "Trial" + char(127), "Trial" + char(1),
		"Cogniti" + char(243) + "n"]
	var passed: Array[String] = []
	for text: String in refused:
		if CheckSheet.is_ascii(text):
			passed.append(text.c_escape())
	TestFixtures.check(res, "check_sheet_ascii", CheckSheet.is_ascii("Trial of Wit, ~!") and passed.is_empty(),
		TestFixtures.detail(passed, refused.size(), "refused texts pass"))


#The nonblank cells of one column, header skipped and repeats kept.
static func _column_cells(path: String, column: int) -> Array[String]:
	var out: Array[String] = []
	var rows: Array[PackedStringArray] = TsvReader.load_tsv(path)
	for i: int in range(1, rows.size()):
		var cell: String = TsvReader.row_get(rows[i], column)
		if cell != "":
			out.append(cell)
	return out


#The readers on the copies: the header-only Checks sheet, then one appended row; the core stats of the sheet, of a
#reordered copy and of a header-only copy; the circumstances in sheet order; the knowledge and tool columns.
static func _case_data_check_readers(res: Dictionary) -> void:
	var names: Array[String] = ContractBuilderData.check_names()
	var rows: Array[PackedStringArray] = ContractBuilderData.check_rows()
	TestFixtures.check(res, "data_check_empty", names.is_empty() and rows.is_empty(),
		"%d names, %d rows" % [names.size(), rows.size()])
	var appended: Dictionary = TsvRowWriter.append_row(ContractBuilderData.checks_path, BuilderFixtures._check_cells())
	names = ContractBuilderData.check_names()
	rows = ContractBuilderData.check_rows()
	var named: Array[String] = [BuilderFixtures.CHECK_NAME]
	TestFixtures.check(res, "data_check_appended", bool(appended["ok"]) and names == named and rows.size() == 1
		and rows[0].size() == CheckSheet.WIDTH, "%s; %s; %d rows" % [BuilderFixtures._dict_text(appended, BuilderFixtures.RESULT_KEYS), ", ".join(names),
		rows.size()])
	var core: Array[String] = ["Cognition", "Dexterity", "Vigor", "Wile"]
	var attributes: Array[String] = ContractBuilderData.attribute_names()
	var stats: String = ContractBuilderData.stats_path
	var header: String = "Stats\tCalculation\tRound\tType\tExplanation"
	var stored: bool = BuilderFixtures._store_text(stats, header + "\r\nWile\t\t\tcore\t\r\nHealth\tVigor\t\tderived\t\r\nVigor\t\t\tcore\t")
	var reordered: Array[String] = ContractBuilderData.attribute_names()
	stored = BuilderFixtures._store_text(stats, header) and stored
	var fallback: Array[String] = ContractBuilderData.attribute_names()
	var moved: Array[String] = ["Wile", "Vigor"]
	TestFixtures.check(res, "data_attribute_names", attributes == core and stored and reordered == moved
		and fallback == core, "%s; %s; %s" % [", ".join(attributes), ", ".join(reordered), ", ".join(fallback)])
	var circumstances: Array[Dictionary] = ContractBuilderData.circumstance_rows()
	var attack: Array[String] = []
	for row: Dictionary in circumstances:
		if String(row.get("name", "")) == "Attack":
			attack.append(String(row.get("stat", "")))
	var first: Dictionary = circumstances[0] if not circumstances.is_empty() else {}
	var athletics: Dictionary = {"name": "Athletics", "stat": "Vigor", "rarity": "Uncommon"}
	var attack_want: Array[String] = ["Dexterity", "Vigor"]
	TestFixtures.check(res, "data_circumstance_rows", circumstances.size() == 24 and first == athletics
		and attack == attack_want, "%d rows, first %s, Attack under %s" % [circumstances.size(), str(first),
		", ".join(attack)])
	var path: String = ContractBuilderData.knowledges_path
	var knowledges: Array[String] = ContractBuilderData.knowledge_names()
	var cells: Array[String] = _column_cells(path, ContractBuilderData.KNOWLEDGES_NAME_COLUMN)
	TestFixtures.check(res, "data_knowledge_names", knowledges.size() == 121 and cells.size() == 121
		and not knowledges.has(""), "%d names from %d cells; repeats: %s" % [knowledges.size(), cells.size(),
		", ".join(BuilderFixtures._repeats(cells))])
	var tools: Array[String] = ContractBuilderData.tool_names()
	var tool_cells: Array[String] = _column_cells(path, ContractBuilderData.TOOLS_NAME_COLUMN)
	TestFixtures.check(res, "data_tool_names", tools.size() == 72 and tool_cells.size() == 72 and not tools.has(""),
		"%d names from %d cells; repeats: %s" % [tools.size(), tool_cells.size(), ", ".join(BuilderFixtures._repeats(tool_cells))])
	var keyed: int = 0
	for row: Dictionary in circumstances:
		if row.size() == 3 and row.has("name") and row.has("stat") and row.has("rarity"):
			keyed += 1
	TestFixtures.check(res, "data_circumstance_keys", keyed == 24, "%d of %d rows keyed" % [keyed, circumstances.size()])
	var knowledge_rows: Array[Dictionary] = ContractBuilderData.knowledge_rows()
	var knowledge_first: Dictionary = knowledge_rows[0] if not knowledge_rows.is_empty() else {}
	var aerdis: Dictionary = {"name": "Aerdis", "category": "Location", "rarity": "Common"}
	TestFixtures.check(res, "data_knowledge_rows", knowledge_rows.size() == 121 and knowledge_first == aerdis,
		"%d rows, first %s" % [knowledge_rows.size(), str(knowledge_first)])
	var tool_rows: Array[Dictionary] = ContractBuilderData.tool_rows()
	var tool_first: Dictionary = tool_rows[0] if not tool_rows.is_empty() else {}
	var alchemist: Dictionary = {"name": "Alchemist's", "category": "Science", "rarity": "Uncommon"}
	TestFixtures.check(res, "data_tool_rows", tool_rows.size() == 72 and tool_first == alchemist,
		"%d rows, first %s" % [tool_rows.size(), str(tool_first)])
	var blanks: Array[String] = _blank_parts(knowledge_rows) + _blank_parts(tool_rows)
	TestFixtures.check(res, "data_rows_filled", blanks.is_empty(), "blank: %s" % ", ".join(blanks))
	TestFixtures.check(res, "data_rows_match_names", _row_names(knowledge_rows) == knowledges
		and _row_names(tool_rows) == tools, "%d and %d rows" % [knowledge_rows.size(), tool_rows.size()])


#The names of the rows with a blank category or rarity.
static func _blank_parts(rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows:
		if String(row.get("category", "")) == "" or String(row.get("rarity", "")) == "":
			out.append(String(row.get("name", "")))
	return out


static func _row_names(rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows:
		out.append(String(row.get("name", "")))
	return out


#check_row survives to_dict, JSON and from_dict; a key of another shape, a missing key, from_row and clear give [].
static func _case_draft_check_row(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	draft.check_row = BuilderFixtures._check_cells()
	var copy: ContractDraft = ContractDraft.new()
	copy.from_dict(draft.to_dict())
	var parsed: Variant = JSON.parse_string(JSON.stringify(draft.to_dict()))
	var loaded: ContractDraft = ContractDraft.new()
	if parsed is Dictionary:
		loaded.from_dict(parsed as Dictionary)
	TestFixtures.check(res, "draft_check_row_round_trip", copy.check_row == draft.check_row
		and loaded.check_row == draft.check_row and draft.check_row.size() == CheckSheet.WIDTH,
		" | ".join(loaded.check_row))
	var shapes: Array = [["five cells", ["a", "b", "c", "d", "e"]], ["a String", BuilderFixtures.CHECK_NAME],
		["a number cell", [BuilderFixtures.CHECK_NAME, "", "", "", "", "", "", "", "", "", 4]]]
	var kept: Array[String] = []
	for shape: Array in shapes:
		var d: Dictionary = draft.to_dict()
		d["check_row"] = shape[1]
		copy.from_dict(draft.to_dict())
		copy.from_dict(d)
		if not copy.check_row.is_empty():
			kept.append(String(shape[0]))
	var missing: Dictionary = draft.to_dict()
	missing.erase("check_row")
	copy.from_dict(draft.to_dict())
	copy.from_dict(missing)
	if not copy.check_row.is_empty():
		kept.append("no key")
	TestFixtures.check(res, "draft_check_row_malformed", kept.is_empty(), TestFixtures.detail(kept, 4, "shapes kept"))
	var row: ContractDraft = ContractDraft.new()
	row.check_row = BuilderFixtures._check_cells()
	row.from_row(ContractBuilderData.contract_row("Rescue"))
	var cleared: ContractDraft = ContractDraft.new()
	cleared.check_row = BuilderFixtures._check_cells()
	cleared.clear()
	TestFixtures.check(res, "draft_check_row_resets", row.check_row.is_empty() and row.contract_name == "Rescue"
		and cleared.check_row.is_empty(), "%d cells after from_row, %d after clear" % [row.check_row.size(),
		cleared.check_row.size()])


#ShareBalance.rebalance, clip and remainder on literal shares.
static func _case_share_balance(res: Dictionary) -> void:
	var rebalances: Array = [[[50, 50], 0, [50, 50]], [[60, 50], 0, [60, 40]], [[10, 50, 50], 0, [10, 45, 45]],
		[[100, 30, 20], 0, [98, 1, 1]], [[1, 1, 1], 1, [1, 1, 1]], [[0, 40], 0, [1, 40]],
		[[70, 30, 10], 2, [60, 30, 10]], [[60, 50], -1, [50, 50]]]
	for k: int in range(rebalances.size()):
		var item: Array = rebalances[k]
		var given: Array[int] = []
		given.assign(item[0])
		var want: Array[int] = []
		want.assign(item[2])
		var got: Array[int] = ShareBalance.rebalance(given, int(item[1]))
		TestFixtures.check(res, "share_balance_rebalance_%d" % (k + 1), got == want, "%s moved %d gives %s" % [
			str(given), int(item[1]), str(got)])
	var crowd: Array[int] = []
	crowd.resize(101)
	crowd.fill(5)
	var crowd_out: Array[int] = ShareBalance.rebalance(crowd, 0)
	TestFixtures.check(res, "share_balance_rebalance_crowd", crowd_out == crowd, "101 entries of 5 changed: %d entries back" %
		crowd_out.size())
	var input: Array[int] = [100, 30, 20]
	var copy: Array[int] = input.duplicate()
	ShareBalance.rebalance(input, 0)
	TestFixtures.check(res, "share_balance_rebalance_keeps_input", input == copy, "input after %s" % str(input))
	var clips: Array = [[[15, 100], [15, 85]], [[150, 20], [100, 0]], [[50, 50, 10], [50, 50, 0]], [[30, 20], [30, 20]],
		[[-5, 20], [0, 20]]]
	for k: int in range(clips.size()):
		var given: Array[int] = []
		given.assign(clips[k][0])
		var want: Array[int] = []
		want.assign(clips[k][1])
		var got: Array[int] = ShareBalance.clip(given)
		TestFixtures.check(res, "share_balance_clip_%d" % (k + 1), got == want, "%s gives %s" % [str(given), str(got)])
	var remainders: Array = [[[15, 85], 0], [[10], 90], [[], 100]]
	for k: int in range(remainders.size()):
		var given: Array[int] = []
		given.assign(remainders[k][0])
		var got: int = ShareBalance.remainder(given)
		TestFixtures.check(res, "share_balance_remainder_%d" % (k + 1), got == int(remainders[k][1]),
			"%s leaves %d" % [str(given), got])


#Under Style check a Completion other than check:<name> or event:<name> is refused with its text.
static func _case_writer_check_completion(res: Dictionary) -> void:
	var misjudged: Array[String] = []
	for text: String in ["Battle", "x=1:2"]:
		var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
		draft.completion = text
		var reason: String = ContractRowCheck.check(draft)
		if reason != ContractRowCheck.CHECK_COMPLETION_EXPECTED % text:
			misjudged.append("[%s]: %s" % [text, reason])
	TestFixtures.check(res, "writer_check_completion_expected", misjudged.is_empty(),
		TestFixtures.detail(misjudged, 2, "completions misjudged"))
	misjudged.clear()
	for text: String in ["check:", " check:  "]:
		var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
		draft.completion = text
		var reason: String = ContractRowCheck.check(draft)
		if reason != ContractRowCheck.COMPLETION_EMPTY:
			misjudged.append("[%s]: %s" % [text, reason])
	TestFixtures.check(res, "writer_check_completion_blank", misjudged.is_empty(),
		TestFixtures.detail(misjudged, 2, "completions misjudged"))
	var event: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	event.completion = "event:Battle"
	var event_reason: String = ContractRowCheck.check(event)
	TestFixtures.check(res, "writer_check_completion_event",
		event_reason == "Completion names an event but Style is check", event_reason)
	var plain: String = ContractRowCheck.check(BuilderFixtures._writer_draft("Lamp Run"))
	TestFixtures.check(res, "writer_check_completion_default", plain == "", plain)


#check() runs the check rules after the others: Style check needs a Completion, a check Completion needs Style check,
#and a pending row needs twelve writable cells and a name Checks.tsv does not hold, compared without letter case.
static func _case_row_writer_check_rules(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	draft.completion = ""
	var reason: String = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_completion", reason == ContractRowCheck.COMPLETION_EMPTY, reason)
	draft.style = "event"
	draft.completion = "check:X"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_style", reason == "Completion names a check but Style is event", reason)
	draft.style = "check"
	draft.completion = "check:" + BuilderFixtures.CHECK_NAME
	draft.check_row = BuilderFixtures._check_cells()
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_row_pass", reason == "" and ContractRowWriter.pending_check(draft), reason)
	var short: Array[String] = BuilderFixtures._check_cells()
	short.resize(10)
	draft.check_row = short
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_row_width", reason == "Check row: expected 12 cells, got 10", reason)
	var accented: Array[String] = BuilderFixtures._check_cells()
	accented[CheckSheet.ATTRIBUTES] = "Cogniti" + char(243) + "n"
	draft.check_row = accented
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_row_ascii", reason.begins_with("Check row: cell 1 holds "), reason)
	var unnamed: Array[String] = BuilderFixtures._check_cells()
	unnamed[CheckSheet.NAME] = " "
	draft.check_row = unnamed
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_row_name", reason == ContractRowCheck.CHECK_NAME_EMPTY, reason)
	var appended: Dictionary = TsvRowWriter.append_row(ContractBuilderData.checks_path, BuilderFixtures._check_cells())
	draft.check_row = BuilderFixtures._check_cells()
	reason = ContractRowCheck.check(draft)
	var lower: Array[String] = BuilderFixtures._check_cells()
	lower[CheckSheet.NAME] = "trial of wit"
	draft.check_row = lower
	draft.completion = "check:trial of wit"
	var again: String = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_row_exists", bool(appended["ok"])
		and reason == "Check Trial of Wit already exists in Checks.tsv"
		and again == "Check trial of wit already exists in Checks.tsv", "%s | %s" % [reason, again])
	var empty: Array[String] = []
	draft.check_row = empty
	draft.completion = "check:" + BuilderFixtures.CHECK_NAME
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_named", reason == "" and not ContractRowWriter.pending_check(draft), reason)


#The check step appends the pending row; a Completion naming a check with no pending row, or a row it does not name, leaves
#the Checks copy alone; a read-only Checks copy fails that step, and the error names only the steps that wrote.
static func _case_row_writer_check_append(res: Dictionary) -> void:
	var path: String = ContractBuilderData.checks_path
	var header: String = BuilderFixtures._text_of(path)
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	draft.check_row = BuilderFixtures._check_cells()
	var written: Dictionary = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_check_append_ok", header == "\t".join(PackedStringArray(CheckSheet.HEADER))
		and bool(written["ok"]) and bool(written["check"])
		and BuilderFixtures._bytes_of(path) == (header + "\n" + BuilderFixtures._joined(BuilderFixtures.CHECK_CELLS)).to_ascii_buffer()
		and not ContractBuilderData.contract_row("Lamp Run").is_empty(),
		"%s; %s" % [BuilderFixtures._dict_text(written, CHECK_KEYS), BuilderFixtures._text_of(path).c_escape()])
	var bytes: PackedByteArray = BuilderFixtures._bytes_of(path)
	written = ContractRowWriter.write(BuilderFixtures._writer_draft("Lamp Walk"))
	TestFixtures.check(res, "row_writer_check_append_named", bool(written["ok"]) and not bool(written["check"])
		and BuilderFixtures._bytes_of(path) == bytes, BuilderFixtures._dict_text(written, CHECK_KEYS))
	var other: ContractDraft = BuilderFixtures._writer_draft("Lamp Hike")
	var cells: Array[String] = BuilderFixtures._check_cells()
	cells[CheckSheet.NAME] = "Other"
	other.check_row = cells
	written = ContractRowWriter.write(other)
	TestFixtures.check(res, "row_writer_check_append_unnamed", bool(written["ok"]) and not bool(written["check"])
		and BuilderFixtures._bytes_of(path) == bytes, BuilderFixtures._dict_text(written, CHECK_KEYS))
	var nerve: ContractDraft = _check_draft("Lamp Trek", "Trial of Nerve")
	var grit: ContractDraft = _check_draft("Lamp Roam", "Trial of Grit")
	var texts: Array[String] = ["A"]
	grit.descriptions = texts
	var locked: bool = FileAccess.set_read_only_attribute(path, true) == OK
	var failed: Dictionary = ContractRowWriter.write(nerve)
	var described: Dictionary = ContractRowWriter.write(grit)
	var unlocked: bool = FileAccess.set_read_only_attribute(path, false) == OK
	var said: String = String(failed["error"])
	TestFixtures.check(res, "row_writer_check_append_fail", locked and unlocked and not bool(failed["ok"])
		and not bool(failed["check"]) and said.begins_with(ContractRowWriter.STEP_CHECK + ": cannot write ")
		and said.ends_with("; already written, not rolled back: Contracts.tsv row") and BuilderFixtures._bytes_of(path) == bytes
		and not ContractBuilderData.contract_row("Lamp Trek").is_empty(), said)
	said = String(described["error"])
	TestFixtures.check(res, "row_writer_check_append_fail_described", not bool(described["ok"])
		and not bool(described["check"])
		and said.ends_with("; already written, not rolled back: Contracts.tsv row, Descriptions.tsv rows")
		and ContractBuilderData.descriptions_for("Lamp Roam") == texts, said)


#The Checks copy holds Poison Vial, Sneak Past (opposed by Poison Vial) and Trial of Nerve.
static func _seed_edit_checks() -> bool:
	var sneak: Array[String] = _named_check("Sneak Past")
	sneak[CheckSheet.OPPOSED] = CheckSheet.OPPOSED_YES
	sneak[CheckSheet.OPPOSED_CHECK] = "Poison Vial"
	var lines: Array[String] = [BuilderFixtures._joined(CheckSheet.HEADER), BuilderFixtures._joined(_named_check("Poison Vial")), BuilderFixtures._joined(sneak),
		BuilderFixtures._joined(_named_check("Trial of Nerve"))]
	return BuilderFixtures._store_text(ContractBuilderData.checks_path, "\n".join(PackedStringArray(lines)))


static func _named_check(check_name: String) -> Array[String]:
	var cells: Array[String] = BuilderFixtures._check_cells()
	cells[CheckSheet.NAME] = check_name
	return cells


static func _edit_draft(title: String, completion: String, original: String, new_name: String) -> ContractDraft:
	var draft: ContractDraft = BuilderFixtures._writer_draft(title)
	draft.completion = completion
	var cells: Array[String] = _named_check(new_name)
	cells[CheckSheet.ATTRIBUTES] = "Dexterity"
	draft.edited_checks = {original: cells}
	return draft


static func _case_row_writer_check_edit_rules(res: Dictionary) -> void:
	if not _seed_edit_checks():
		TestFixtures.check(res, "row_writer_edit_gone", false, "cannot seed the Checks copy")
		return
	var reason: String = ContractRowCheck.check(_edit_draft("Lamp Run", "check:Ghost", "Ghost", "Ghost"))
	TestFixtures.check(res, "row_writer_edit_gone", reason == ContractRowCheck.CHECK_GONE % "Ghost", reason)
	reason = ContractRowCheck.check(_edit_draft("Lamp Run", "check:trial of nerve", "Poison Vial", "trial of nerve"))
	TestFixtures.check(res, "row_writer_edit_onto_sheet", reason == ContractRowCheck.CHECK_EXISTS % "trial of nerve",
		reason)
	var away: ContractDraft = _edit_draft("Lamp Run", "check:Poison Vial", "Poison Vial", "Vial of Ruin")
	away.check_row = _named_check("Poison Vial")
	var accepted: String = ContractRowCheck.check(away)
	away.check_row = _named_check("vial of ruin")
	away.completion = "check:vial of ruin"
	reason = ContractRowCheck.check(away)
	TestFixtures.check(res, "row_writer_edit_names", accepted == "" and reason == ContractRowCheck.CHECK_EXISTS
		% "vial of ruin", "%s | %s" % [accepted, reason])


#Confirm replaces edited rows on their own lines, and a rename follows check: cells, timeline steps and Opposed Check.
static func _case_row_writer_check_edit(res: Dictionary) -> void:
	var checks: String = ContractBuilderData.checks_path
	var contracts: String = ContractBuilderData.contracts_path
	var lamp_draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	lamp_draft.completion = "check:Sneak Past"
	if not _seed_edit_checks() or not bool(ContractRowWriter.write(lamp_draft).get("ok", false)):
		TestFixtures.check(res, "row_writer_edit_in_place", false, "cannot seed the copies")
		return
	var nerve: ContractDraft = _edit_draft("Lamp Trek", "check:Trial of Nerve", "Trial of Nerve", "Trial of Nerve")
	var written: Dictionary = ContractRowWriter.write(nerve)
	var lines: PackedStringArray = BuilderFixtures._text_of(checks).split("\n")
	var want: Array[String] = nerve.edited_checks["Trial of Nerve"]
	TestFixtures.check(res, "row_writer_edit_in_place", bool(written["ok"]) and int(written["checks_replaced"]) == 1
		and int(written["checks_renamed"]) == 0 and lines.size() == 4 and lines[3] == BuilderFixtures._joined(want),
		"%s; %d lines" % [BuilderFixtures._dict_text(written, CHECK_KEYS), lines.size()])
	var table: Dictionary = TsvRowWriter.read_table(contracts)
	var column: int = ContractBuilderData.header().find(ContractRowWriter.COMPLETION_TITLE)
	var at: int = TsvRowWriter.find_row(contracts, 0, "Lamp Run")
	if at < 0 or column < 0:
		TestFixtures.check(res, "row_writer_edit_rename", false, "no Lamp Run row or Completion column")
		return
	var lamp: PackedStringArray = (table["lines"] as PackedStringArray)[at].split("\t")
	lamp[0] = "Lamp Walk"
	lamp[column] = "a=check:Poison Vial ; b=event:Battle time=60 fail"
	var timeline: Array[String] = []
	timeline.assign(lamp)
	var walk: Dictionary = TsvRowWriter.append_row(contracts, timeline)
	lamp[0] = "Lamp Hike"
	lamp[column] = "check:poison vial"
	timeline.assign(lamp)
	var hike: Dictionary = TsvRowWriter.append_row(contracts, timeline)
	written = ContractRowWriter.write(_edit_draft("Lamp Roam", "check:Vial of Ruin", "Poison Vial", "Vial of Ruin"))
	lines = BuilderFixtures._text_of(checks).split("\n")
	var sneak: PackedStringArray = lines[2].split("\t") if lines.size() > 2 else PackedStringArray()
	var cells: Array[String] = []
	var now: PackedStringArray = TsvRowWriter.read_table(contracts)["lines"]
	for title: String in ["Lamp Run", "Lamp Walk", "Lamp Hike"]:
		var row: int = TsvRowWriter.find_row(contracts, 0, title)
		var found: PackedStringArray = now[row].split("\t") if row > 0 and row < now.size() else PackedStringArray()
		cells.append(found[column] if found.size() > column else "")
	var steps: String = TimelineGrammar.format(TimelineGrammar.parse("a=check:Vial of Ruin ; b=event:Battle time=60 fail"))
	TestFixtures.check(res, "row_writer_edit_rename", bool(walk["ok"]) and bool(hike["ok"]) and bool(written["ok"])
		and int(written["checks_replaced"]) == 1 and int(written["checks_renamed"]) == 1 and lines.size() == 4
		and lines[1].begins_with("Vial of Ruin\t") and sneak.size() > CheckSheet.OPPOSED_CHECK
		and sneak[CheckSheet.OPPOSED_CHECK] == "Vial of Ruin" and cells[0] == "check:Sneak Past"
		and cells[1] == steps and cells[2] == "check:Vial of Ruin", "%s; %s; %s" % [BuilderFixtures._dict_text(written, CHECK_KEYS),
			" | ".join(PackedStringArray(cells)), lines[2] if lines.size() > 2 else ""])


#A row of draft.opposed_checks with Opposed set to rival, or No when rival is blank.
static func _rival_row(check_name: String, rival: String) -> Array[String]:
	var cells: Array[String] = _named_check(check_name)
	var both: Array[String] = CheckSheet.format_opposed_cells(CheckSheet.MODE_NO if rival == "" else rival, "")
	cells[CheckSheet.OPPOSED] = both[0]
	cells[CheckSheet.OPPOSED_CHECK] = both[1]
	return cells


#Confirm appends the opposed rows the kept rows name, followed through their own Opposed Check names; a row
#the sheet holds, a name built twice or a short row refuses; a rename reaches a pending row's Opposed Check.
static func _case_row_writer_opposed(res: Dictionary) -> void:
	var checks: String = ContractBuilderData.checks_path
	var draft: ContractDraft = _check_draft("Lamp Run", "Trial of Wit")
	draft.check_row = _rival_row("Trial of Wit", "Rival Wit")
	draft.opposed_checks = [_rival_row("Rival Wit", "Rival Two"), _rival_row("Rival Two", ""), _rival_row("Stray", "")]
	var pending: Array = ContractRowWriter.pending_opposed_checks(draft)
	var names: Array[String] = []
	for row: Variant in pending:
		names.append(String((row as Array)[CheckSheet.NAME]))
	var reason: String = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_opposed_pending", ", ".join(PackedStringArray(names)) == "Rival Wit, Rival Two"
		and reason == "", "%s; %s" % [", ".join(PackedStringArray(names)), reason])
	var twice: ContractDraft = _check_draft("Lamp Walk", "Trial of Wit")
	twice.check_row = _rival_row("Trial of Wit", "Rival Wit")
	twice.opposed_checks = [_rival_row("Rival Wit", "trial of wit"), _rival_row("trial of wit", "")]
	reason = ContractRowCheck.check(twice)
	TestFixtures.check(res, "row_writer_opposed_twice", reason == ContractRowCheck.CHECK_BUILT_TWICE % "trial of wit",
		reason)
	var short: ContractDraft = _check_draft("Lamp Walk", "Trial of Wit")
	short.check_row = _rival_row("Trial of Wit", "Rival Wit")
	var cut: Array[String] = _rival_row("Rival Wit", "")
	cut.resize(CheckSheet.UNSAVORY)
	short.opposed_checks = [cut]
	reason = ContractRowCheck.check(short)
	TestFixtures.check(res, "row_writer_opposed_width", reason.begins_with("Check row Rival Wit: "), reason)
	var written: Dictionary = ContractRowWriter.write(draft)
	var lines: PackedStringArray = BuilderFixtures._text_of(checks).split("\n")
	TestFixtures.check(res, "row_writer_opposed_write", bool(written["ok"]) and int(written["opposed_checks"]) == 2
		and lines.size() == 4 and lines[1].begins_with("Trial of Wit\t") and lines[2].begins_with("Rival Wit\t")
		and lines[3].begins_with("Rival Two\t") and lines[2].split("\t").size() == CheckSheet.WIDTH,
		"%s; %d lines" % [BuilderFixtures._dict_text(written, CHECK_KEYS), lines.size()])
	var grit: ContractDraft = _check_draft("Lamp Hike", "Trial of Grit")
	grit.check_row = _rival_row("Trial of Grit", "Rival Wit")
	grit.opposed_checks = [_rival_row("Rival Wit", "")]
	reason = ContractRowCheck.check(grit)
	TestFixtures.check(res, "row_writer_opposed_exists", reason == ContractRowCheck.CHECK_EXISTS % "Rival Wit", reason)
	if not _seed_edit_checks():
		TestFixtures.check(res, "row_writer_opposed_rename", false, "cannot seed the Checks copy")
		return
	var roam: ContractDraft = _edit_draft("Lamp Roam", "check:Trial of Grit", "Poison Vial", "Vial of Ruin")
	roam.check_row = _rival_row("Trial of Grit", "Poison Vial")
	written = ContractRowWriter.write(roam)
	lines = BuilderFixtures._text_of(checks).split("\n")
	var last: PackedStringArray = lines[lines.size() - 1].split("\t")
	TestFixtures.check(res, "row_writer_opposed_rename", bool(written["ok"]) and last[CheckSheet.NAME] == "Trial of Grit"
		and last.size() == CheckSheet.WIDTH and last[CheckSheet.OPPOSED_CHECK] == "Vial of Ruin",
		"%s; %s" % [BuilderFixtures._dict_text(written, CHECK_KEYS), lines[lines.size() - 1]])


static func _case_draft_edited_checks(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	draft.edited_checks = {"Poison Vial": _named_check("Vial of Ruin")}
	var copy: ContractDraft = ContractDraft.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(draft.to_dict())) as Dictionary)
	TestFixtures.check(res, "draft_edited_checks_round_trip", str(copy.edited_checks) == str(draft.edited_checks)
		and copy.to_dict() == draft.to_dict(), str(copy.edited_checks))


#_writer_draft(title) with a pending check row named check_name.
static func _check_draft(title: String, check_name: String) -> ContractDraft:
	var draft: ContractDraft = BuilderFixtures._writer_draft(title)
	var cells: Array[String] = BuilderFixtures._check_cells()
	cells[CheckSheet.NAME] = check_name
	draft.check_row = cells
	draft.completion = "check:" + check_name
	return draft


#A pending check refuses a Checks copy that cannot be read or whose trimmed header is not exactly CheckSheet.HEADER,
#so write() leaves every copy alone; a draft without a pending check passes; the restored copy takes the row.
static func _case_row_writer_check_sheet(res: Dictionary) -> void:
	var path: String = ContractBuilderData.checks_path
	var refusal: String = "cannot write Checks.tsv: "
	var good: PackedByteArray = BuilderFixtures._bytes_of(path)
	var header: String = BuilderFixtures._joined(CheckSheet.HEADER)
	var swapped: Array[String] = []
	swapped.assign(CheckSheet.HEADER)
	swapped[CheckSheet.ATTRIBUTES] = CheckSheet.HEADER[CheckSheet.CIRCUMSTANCES]
	swapped[CheckSheet.CIRCUMSTANCES] = CheckSheet.HEADER[CheckSheet.ATTRIBUTES]
	var sheets: Array = [["width", (header + "\tNotes").to_utf8_buffer()], ["order", BuilderFixtures._joined(swapped).to_utf8_buffer()],
		["mixed", (header + "\r\nOld Check\nOlder Check").to_utf8_buffer()],
		["bom", PackedByteArray([239, 187, 191]) + header.to_utf8_buffer()], ["empty", PackedByteArray()]]
	var draft: ContractDraft = _check_draft("Lamp Run", BuilderFixtures.CHECK_NAME)
	var plain: ContractDraft = BuilderFixtures._writer_draft("Lamp Walk")
	var contracts: PackedByteArray = BuilderFixtures._bytes_of(ContractBuilderData.contracts_path)
	var descriptions: PackedByteArray = BuilderFixtures._bytes_of(ContractBuilderData.descriptions_path)
	for item: Array in sheets:
		var bytes: PackedByteArray = item[1]
		var off: Array[String] = []
		if not SheetFixtures.store_bytes(path, bytes):
			off.append("cannot write the copy")
		var reason: String = ContractRowCheck.check(draft)
		var written: Dictionary = ContractRowWriter.write(draft)
		if not reason.begins_with(refusal) or bool(written["ok"]) or String(written["error"]) != reason:
			off.append("pending: %s; %s" % [reason, BuilderFixtures._dict_text(written, CHECK_KEYS)])
		var other: String = ContractRowCheck.check(plain)
		if other != "":
			off.append("no pending check: " + other)
		if BuilderFixtures._bytes_of(path) != bytes or BuilderFixtures._bytes_of(ContractBuilderData.contracts_path) != contracts \
				or BuilderFixtures._bytes_of(ContractBuilderData.descriptions_path) != descriptions:
			off.append("a copy changed")
		TestFixtures.check(res, "row_writer_check_sheet_" + String(item[0]), off.is_empty(),
			reason if off.is_empty() else "; ".join(PackedStringArray(off)))
	var restored: bool = SheetFixtures.store_bytes(path, good)
	var retried: Dictionary = ContractRowWriter.write(draft)
	var names: Array[String] = ContractBuilderData.check_names()
	var named: Array[String] = [BuilderFixtures.CHECK_NAME]
	TestFixtures.check(res, "row_writer_check_sheet_retry", restored and bool(retried["ok"]) and bool(retried["check"])
		and names == named, "%s; %s" % [BuilderFixtures._dict_text(retried, CHECK_KEYS), ", ".join(names)])


#A pending check adds "New check: <name>" and its summary lines, indented, right after the description lines.
static func _case_review_text_check(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	var texts: Array[String] = ["First %target%", "Second"]
	draft.descriptions = texts
	draft.check_row = BuilderFixtures._check_cells()
	var lines: PackedStringArray = ReviewPage.review_text(draft).split("\n")
	var want: PackedStringArray = PackedStringArray([ReviewPage.NEW_CHECK % BuilderFixtures.CHECK_NAME])
	for line: String in BuilderFixtures.CHECK_SUMMARY:
		want.append("  " + line)
	var at: int = lines.find("Description: Second")
	var shown: PackedStringArray = lines.slice(at + 1) if at >= 0 else PackedStringArray()
	TestFixtures.check(res, "review_text_check", at >= 0 and shown == want, " | ".join(lines))
	var empty: Array[String] = []
	draft.check_row = empty
	var bare: String = ReviewPage.review_text(draft)
	draft.check_row = BuilderFixtures._check_cells()
	draft.completion = "check:Other"
	var unnamed: String = ReviewPage.review_text(draft)
	TestFixtures.check(res, "review_text_check_none", not bare.contains("New check")
		and not unnamed.contains("New check"), "%s | %s" % [bare.c_escape(), unnamed.c_escape()])
