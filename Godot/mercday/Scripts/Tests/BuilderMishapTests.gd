class_name BuilderMishapTests

#EventSheet, MishapBuilder, ContractDraft.timeline_mishaps and the Events.tsv mishap rows ContractRowWriter appends.
#Run: godot --headless --path . -- --builder-mishap-tests

#The Events.tsv Mishap row the mishap cases build, Possible Contracts left to the writer, and its summary as an Escort row.
const MISHAP_NAME: String = "Brawl Two"
const MISHAP_SUMMARY: Array[String] = ["Type: Mishap", "Trigger: respite:wilderness", "Stats: Vigor",
	"Circumstances: Athletics (Vigor)", "Knowledges: Botany", "Tools: Brewer's", "Formula: team.escort - 10",
	"Contracts: Escort"]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var sums: Dictionary = SheetFixtures.sheet_sums()
	_case_event_sheet(res)
	BuilderFixtures._scratch_case(res, "review_text_mishap", _case_review_text_mishap)
	BuilderFixtures._scratch_case(res, "writer_mishap_pending", _case_writer_mishap_pending)
	BuilderFixtures._scratch_case(res, "mishap_builder", _case_mishap_builder)
	BuilderFixtures._scratch_case(res, "draft_timeline_mishaps", _case_draft_timeline_mishaps)
	SheetFixtures.tsv_guard(res, sums)
	SheetFixtures.fixture_check(res, "fixture_untouched")
	return TestFixtures.summarize(res, "BUILDER MISHAP")


#_mishap_cells() with the name cell set to mishap_name.
static func _mishap_row(mishap_name: String) -> Array[String]:
	var cells: Array[String] = BuilderFixtures._mishap_cells()
	cells[EventSheet.NAME] = mishap_name
	return cells


#The events_path line whose first cell is event_name, its line ending dropped; "" when there is none.
static func _event_line(event_name: String) -> String:
	for line: String in BuilderFixtures._text_of(ContractBuilderData.events_path).split("\n"):
		if line.begins_with(event_name + "\t"):
			return line.trim_suffix("\r")
	return ""


#EventSheet: the blank row, the list cells, the Mishap row with respite on and off, the name and formula rules, summary.
static func _case_event_sheet(res: Dictionary) -> void:
	var blank: Array[String] = EventSheet.blank_row()
	var names: Array[String] = [" Athletics (Vigor) ", "", "Clever (Cognition)"]
	var cell: String = EventSheet.format_names(names)
	var parsed: Array[String] = TsvReader.split_field(cell)
	TestFixtures.check(res, "event_sheet_lists", blank.size() == EventSheet.WIDTH
		and EventSheet.HEADER.size() == EventSheet.WIDTH and BuilderFixtures._joined(blank) == "\t".repeat(EventSheet.WIDTH - 1)
		and cell == "Athletics (Vigor), Clever (Cognition)" and parsed.size() == 2
		and EventSheet.format_names(parsed) == cell, "%s; %s" % [cell, str(parsed)])
	var stats: Array[String] = ["Vigor"]
	var circumstances: Array[String] = ["Athletics (Vigor)"]
	var knowledges: Array[String] = ["Botany"]
	var tools: Array[String] = ["Brewer's"]
	var none: Array[String] = []
	var on_row: Array[String] = EventSheet.mishap_row(" Brawl Two ", true, stats, circumstances, knowledges, tools,
		" team.escort - 10 ")
	var off_row: Array[String] = EventSheet.mishap_row(MISHAP_NAME, false, stats, none, none, none, "")
	var off_want: Array[String] = BuilderFixtures._cells(EventSheet.WIDTH, MISHAP_NAME)
	off_want[EventSheet.TYPE] = EventSheet.TYPE_MISHAP
	off_want[EventSheet.STATS] = "Vigor"
	TestFixtures.check(res, "event_sheet_mishap_row", on_row == BuilderFixtures._mishap_cells() and off_row == off_want
		and EventSheet.TRIGGER_RESPITE == "respite:wilderness",
		"%s | %s" % [BuilderFixtures._joined(on_row).c_escape(), BuilderFixtures._joined(off_row).c_escape()])
	var rules: Array = [["", "Mishap Name is empty"], ["   ", "Mishap Name is empty"],
		["Caf" + char(233), "Mishap Name must be ASCII"], ["Brawl\tTwo", "Mishap Name must be ASCII"],
		["a".repeat(41), "Mishap Name is longer than 40"], ["check:x", "Mishap Name check:x is reserved"],
		["Timeline:x", "Mishap Name Timeline:x is reserved"], ["a".repeat(40), ""], [" Brawl Two ", ""]]
	var off: Array[String] = []
	for item: Array in rules:
		var reason: String = EventSheet.name_reason(String(item[0]))
		if reason != String(item[1]):
			off.append("[%s]: %s" % [String(item[0]).c_escape(), reason])
	TestFixtures.check(res, "event_sheet_name_rules", off.is_empty(), TestFixtures.detail(off, rules.size(),
		"names misjudged"))
	var formulas: Array = [["", ""], ["  ", ""], ["team.escort - 10", ""], ["max(team.a, 5)", ""],
		["location.danger * 2 + target.level", ""], ["battle", "Success Formula battle is a resolver name"],
		["Chase", "Success Formula Chase is a resolver name"]]
	off.clear()
	for item: Array in formulas:
		var reason: String = EventSheet.formula_reason(String(item[0]))
		if reason != String(item[1]):
			off.append("[%s]: %s" % [String(item[0]), reason])
	for broken: String in ["team.escort -", "(team.escort"]:
		var reason: String = EventSheet.formula_reason(broken)
		if not reason.begins_with("Success Formula does not parse: "):
			off.append("[%s]: %s" % [broken, reason])
	TestFixtures.check(res, "event_sheet_formula_rules", off.is_empty(), TestFixtures.detail(off, formulas.size() + 2,
		"formulas misjudged"))
	var escort: Array[String] = BuilderFixtures._mishap_cells()
	escort[EventSheet.CONTRACTS] = "Escort"
	var lines: Array[String] = EventSheet.summary(escort)
	var bare: Array[String] = EventSheet.summary(off_row)
	var bare_want: Array[String] = ["Type: Mishap", "Stats: Vigor", "Contracts: (none)"]
	var empty: Array[String] = EventSheet.summary(none)
	var empty_want: Array[String] = ["Type: ", "Stats: (none)", "Contracts: (none)"]
	TestFixtures.check(res, "event_sheet_summary", lines == MISHAP_SUMMARY and bare == bare_want and empty == empty_want,
		"%s | %s | %s" % [" / ".join(lines), " / ".join(bare), " / ".join(empty)])


#MishapBuilder off the tree, its sources read from the sheet copies: the rule ladder, the Resolution choices, then the
#user edits, the built row and the loads; freed at the end.
static func _case_mishap_builder(res: Dictionary) -> void:
	var scene: PackedScene = load(MishapBuilder.SCENE_PATH) as PackedScene
	var node: Node = scene.instantiate() if scene != null else null
	var builder: MishapBuilder = node as MishapBuilder
	TestFixtures.check(res, "mishap_builder_scene", builder != null and builder.title == "New mishap"
		and builder.confirm_text == "Add mishap", MishapBuilder.SCENE_PATH)
	if builder == null:
		if node != null:
			node.free()
		return
	builder.set_attributes(ContractBuilderData.attribute_names())
	builder.set_circumstances(ContractBuilderData.circumstance_rows())
	builder.set_knowledges(ContractBuilderData.knowledge_rows())
	builder.set_tools(ContractBuilderData.tool_rows())
	builder.set_taken_names(ContractBuilderData.event_names_all())
	var hits: Array[int] = [0]
	var count: Callable = func() -> void: hits[0] += 1
	builder.changed.connect(count)
	_mishap_builder_rules(res, builder)
	_mishap_builder_resolution(res, builder)
	_mishap_builder_edits(res, builder, hits)
	builder.free()


#check_error in rule order: each rung fails on its own rule only, then a clean form passes.
static func _mishap_builder_rules(res: Dictionary, builder: MishapBuilder) -> void:
	var ladder: Array = [["", "Mishap Name is empty"], ["Caf" + char(233), "Mishap Name must be ASCII"],
		["tavern brawl", "Mishap tavern brawl already exists in Events.tsv"],
		["a;b", "Mishap Name a;b cannot be a step: holds ;"], [MISHAP_NAME, "Pick at least one Attribute"]]
	var off: Array[String] = []
	for item: Array in ladder:
		builder.name_edit().text = String(item[0])
		var reason: String = builder.check_error()
		if reason != String(item[1]):
			off.append("[%s]: %s" % [String(item[0]).c_escape(), reason])
	var vigor: ToolFilterCheckRow = builder.attribute_row("Vigor")
	if vigor == null:
		off.append("no Vigor row")
	else:
		vigor.button_pressed = true
	builder.formula_edit().text = "team.escort -"
	var broken: String = builder.check_error()
	if not broken.begins_with("Success Formula does not parse: "):
		off.append("[team.escort -]: " + broken)
	builder.formula_edit().text = "battle"
	var resolver: String = builder.check_error()
	if resolver != "Success Formula battle is a resolver name":
		off.append("[battle]: " + resolver)
	builder.formula_edit().text = "team.escort - 10"
	var clean: String = builder.check_error()
	if clean != "":
		off.append("[clean]: " + clean)
	TestFixtures.check(res, "mishap_builder_rules", off.is_empty(), TestFixtures.detail(off, ladder.size() + 3,
		"rules misjudged"))


#Battle is listed, disabled with its reason; a pick of it keeps Check, and reset blanks every field.
static func _mishap_builder_resolution(res: Dictionary, builder: MishapBuilder) -> void:
	var dropdown: ToolOptionDropdown = builder.resolution_dropdown()
	var battle_off: bool = false
	for choice: Dictionary in dropdown.options:
		if StringName(choice.get("key", &"")) == MishapBuilder.RESOLUTION_BATTLE:
			battle_off = (not bool(choice.get("enabled", true))
				and String(choice.get("reason", "")) == MishapBuilder.BATTLE_REASON)
	dropdown.select(MishapBuilder.RESOLUTION_BATTLE, true)
	var kept: bool = dropdown.selected == MishapBuilder.RESOLUTION_CHECK
	builder.reset()
	var vigor: ToolFilterCheckRow = builder.attribute_row("Vigor")
	TestFixtures.check(res, "mishap_builder_resolution", dropdown.options.size() == 2 and battle_off and kept
		and dropdown.selected == MishapBuilder.RESOLUTION_CHECK and builder.name_edit().text == ""
		and builder.formula_edit().text == "" and vigor != null and not vigor.button_pressed
		and not builder.respite_row().button_pressed and builder.editing_name() == ""
		and builder.check_error() == "Mishap Name is empty", str(dropdown.options))


#Eight user edits emit changed eight times and build MISHAP_CELLS; switching the attribute off drops its circumstance
#in one emit; reset and load_cells emit nothing; a load round trips and keeps its own sheet name free.
static func _mishap_builder_edits(res: Dictionary, builder: MishapBuilder, hits: Array[int]) -> void:
	var before: int = hits[0]
	builder.name_edit().text = MISHAP_NAME
	builder.name_edit().text_changed.emit(MISHAP_NAME)
	var vigor: ToolFilterCheckRow = builder.attribute_row("Vigor")
	var athletics: ToolFilterCheckRow = builder.circumstance_list.check_for("Athletics (Vigor)")
	var picks: Array[ToolFilterCheckRow] = [vigor, athletics, builder.knowledge_list.check_for("Botany"),
		builder.tool_list.check_for("Brewer's"), builder.respite_row()]
	if picks.has(null):
		TestFixtures.check(res, "mishap_builder_built", false, "a pick row is missing")
		return
	for row: ToolFilterCheckRow in picks:
		row.button_pressed = true
	builder.formula_edit().text = "team.escort - 10"
	builder.formula_edit().text_changed.emit("team.escort - 10")
	builder.resolution_dropdown().select(MishapBuilder.RESOLUTION_CHECK, true)
	var edits: int = hits[0] - before
	var built: Array[String] = builder.built_cells()
	TestFixtures.check(res, "mishap_builder_built", built == BuilderFixtures._mishap_cells() and builder.check_error() == "",
		BuilderFixtures._joined(built).c_escape())
	TestFixtures.check(res, "mishap_builder_changed_per_edit", edits == 8, "%d emits from 8 edits" % edits)
	before = hits[0]
	vigor.button_pressed = false
	var dropped: bool = builder.circumstance_list.picked().is_empty() and hits[0] - before == 1
	vigor.button_pressed = true
	athletics.button_pressed = true
	TestFixtures.check(res, "mishap_builder_attribute_off", dropped and builder.built_cells() == built,
		"%d emits, %s" % [hits[0] - before, str(builder.circumstance_list.picked())])
	before = hits[0]
	builder.reset()
	builder.load_cells(built)
	var loaded: Array[String] = builder.built_cells()
	TestFixtures.check(res, "mishap_builder_load_round_trip", loaded == built and builder.editing_name() == MISHAP_NAME
		and builder.check_error() == "" and builder.resolution_dropdown().selected == MishapBuilder.RESOLUTION_CHECK,
		BuilderFixtures._joined(loaded).c_escape())
	builder.load_cells(_mishap_row("Tavern Brawl"))
	var own: String = builder.check_error()
	builder.name_edit().text = "ambush"
	var other: String = builder.check_error()
	builder.load_cells(BuilderFixtures._cells(12, "Short Row"))
	var short_blank: bool = (builder.name_edit().text == "" and builder.editing_name() == ""
		and builder.built_cells()[EventSheet.STATS] == "")
	TestFixtures.check(res, "mishap_builder_load_edit_name", own == ""
		and other == "Mishap ambush already exists in Events.tsv" and short_blank, "%s | %s" % [own, other])
	TestFixtures.check(res, "mishap_builder_load_silent", hits[0] == before,
		"%d emits from reset and load_cells" % (hits[0] - before))


#timeline_mishaps survives to_dict, from_dict and JSON as its own copy; entries not 13 Strings are dropped.
static func _case_draft_timeline_mishaps(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._timeline_draft("Lamp Path")
	draft.timeline_mishaps = [BuilderFixtures._mishap_cells(), _mishap_row("Brawl Three")]
	var copy: ContractDraft = BuilderFixtures._draft_rows_round_trip(res, draft, "timeline_mishaps", MISHAP_NAME)
	var mixed: Dictionary = draft.to_dict()
	mixed["timeline_mishaps"] = [_mishap_row("Brawl Four"), BuilderFixtures._cells(12, "Brawl Five"), "junk", [MISHAP_NAME, 4]]
	copy.from_dict(mixed)
	var kept: int = copy.timeline_mishaps.size()
	TestFixtures.check(res, "draft_timeline_mishaps_drops", kept == 1
		and String((copy.timeline_mishaps[0] as Array)[0]) == "Brawl Four", "%d kept from four entries" % kept)


#The pending mishap rows: a name built twice, a sheet name in any case, a short row and a bad Events.tsv header refuse
#with nothing written; the row a step names is appended once with Possible Contracts set to the type, an unused row not.
static func _case_writer_mishap_pending(res: Dictionary) -> void:
	var path: String = ContractBuilderData.events_path
	var events: PackedByteArray = BuilderFixtures._bytes_of(path)
	var refusals: Array = [
		["a=mishap:Brawl Two chance=30 ; b=mishap:brawl two chance=20 ; c=check:%s fail",
			[BuilderFixtures._mishap_cells(), _mishap_row("brawl two")], "Mishap brawl two is built twice"],
		["a=mishap:TAVERN BRAWL chance=30 ; b=check:%s fail", [_mishap_row("TAVERN BRAWL")],
			"Mishap TAVERN BRAWL already exists in Events.tsv"],
		["a=mishap:Brawl Two chance=30 ; b=check:%s fail", [BuilderFixtures._cells(12, MISHAP_NAME)],
			"Mishap row Brawl Two: expected 13 cells, got 12"]]
	var off: Array[String] = []
	for item: Array in refusals:
		var refused: ContractDraft = BuilderFixtures._timeline_draft("Lamp Lane")
		refused.completion = String(item[0]) % BuilderFixtures.CHECK_NAME
		refused.timeline_mishaps = item[1]
		var reason: String = ContractRowCheck.check(refused)
		var result: Dictionary = ContractRowWriter.write(refused)
		if (reason != String(item[2]) or bool(result["ok"]) or String(result["error"]) != reason
				or BuilderFixtures._bytes_of(path) != events):
			off.append("%s: %s" % [String(item[2]), reason])
	TestFixtures.check(res, "writer_mishap_pending_refused", off.is_empty()
		and ContractBuilderData.contract_row("Lamp Lane").is_empty(), TestFixtures.detail(off, refusals.size(),
		"drafts misjudged"))
	var guarded: bool = SheetFixtures.store_bytes(path, (BuilderFixtures._joined(EventSheet.HEADER) + "\tNotes").to_utf8_buffer())
	var pending: ContractDraft = BuilderFixtures._timeline_draft("Lamp Lane")
	pending.completion = "a=mishap:Brawl Two chance=30 ; b=check:%s fail" % BuilderFixtures.CHECK_NAME
	pending.timeline_mishaps = [BuilderFixtures._mishap_cells()]
	var header_reason: String = ContractRowCheck.check(pending)
	var unused: ContractDraft = BuilderFixtures._timeline_draft("Lamp Lane")
	unused.timeline_mishaps = [BuilderFixtures._mishap_cells()]
	var plain: String = ContractRowCheck.check(unused)
	var restored: bool = SheetFixtures.store_bytes(path, events)
	TestFixtures.check(res, "writer_mishap_header_guard", guarded and restored
		and header_reason.begins_with("cannot write Events.tsv: ") and plain == "",
		"%s; unused row: %s" % [header_reason, plain])
	var names: Array[String] = ContractBuilderData.event_names_all()
	var draft: ContractDraft = BuilderFixtures._timeline_draft("Lamp Path")
	draft.completion = "a=mishap:Brawl Two chance=30 ; b=check:%s fail" % BuilderFixtures.CHECK_NAME
	draft.timeline_mishaps = [_mishap_row("Brawl Spare"), BuilderFixtures._mishap_cells()]
	var rows: Array = ContractRowWriter.pending_timeline_mishaps(draft)
	var written: Dictionary = ContractRowWriter.write(draft)
	var want: Array[String] = names.duplicate()
	want.append(MISHAP_NAME)
	var escort: Array[String] = BuilderFixtures._mishap_cells()
	escort[EventSheet.CONTRACTS] = "Escort"
	var line: String = _event_line(MISHAP_NAME)
	TestFixtures.check(res, "writer_mishap_pending_written", bool(written["ok"]) and int(written["timeline_mishaps"]) == 1
		and int(written["timeline_checks"]) == 0 and ContractBuilderData.event_names_all() == want
		and line == BuilderFixtures._joined(escort) and _event_line("Brawl Spare") == "" and rows.size() == 1
		and String((draft.timeline_mishaps[1] as Array)[EventSheet.CONTRACTS]) == ""
		and not ContractBuilderData.contract_row("Lamp Path").is_empty(), "ok %s, timeline_mishaps %d, error %s; %s"
		% [str(written["ok"]), int(written["timeline_mishaps"]), String(written["error"]), line.c_escape()])
	var again: ContractDraft = BuilderFixtures._timeline_draft("Lamp Road")
	again.completion = draft.completion
	var sheet_step: String = ContractRowCheck.check(again)
	again.completion = "a=mishap:brawl two chance=30 ; b=check:%s fail" % BuilderFixtures.CHECK_NAME
	again.timeline_mishaps = [_mishap_row("brawl two")]
	var clash: String = ContractRowCheck.check(again)
	TestFixtures.check(res, "writer_mishap_pending_after_write", sheet_step == ""
		and clash == "Mishap brawl two already exists in Events.tsv", "%s | %s" % [sheet_step, clash])


#A pending mishap adds "New mishap: <name>" and its summary lines, indented, after the pending check lines; a mishap
#step without a pending row and a Style other than timeline add none.
static func _case_review_text_mishap(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._timeline_draft("Lamp Run")
	var texts: Array[String] = ["First %target%", "Second"]
	draft.descriptions = texts
	draft.completion = "a=check:Trial of Nerve ; b=mishap:Brawl Two chance=30 if a.success ; c=check:%s fail" % BuilderFixtures.CHECK_NAME
	draft.timeline_checks = [BuilderFixtures._timeline_row("Trial of Nerve")]
	draft.timeline_mishaps = [BuilderFixtures._mishap_cells()]
	var lines: PackedStringArray = ReviewPage.review_text(draft).split("\n")
	var want: PackedStringArray = PackedStringArray([ReviewPage.NEW_CHECK % "Trial of Nerve"])
	for line: String in BuilderFixtures.CHECK_SUMMARY:
		want.append("  " + line)
	want.append(ReviewPage.NEW_MISHAP % MISHAP_NAME)
	for line: String in MISHAP_SUMMARY:
		want.append("  " + line)
	var at: int = lines.find("Description: Second")
	var shown: PackedStringArray = lines.slice(at + 1) if at >= 0 else PackedStringArray()
	TestFixtures.check(res, "review_text_mishap", at >= 0 and shown == want, " | ".join(lines))
	draft.completion = "a=check:Trial of Nerve ; b=mishap:Tavern Brawl chance=30 ; c=check:%s fail" % BuilderFixtures.CHECK_NAME
	var sheet: String = ReviewPage.review_text(draft)
	draft.completion = "a=mishap:Brawl Two chance=30 ; b=check:%s fail" % BuilderFixtures.CHECK_NAME
	draft.style = "check"
	var other: String = ReviewPage.review_text(draft)
	TestFixtures.check(res, "review_text_mishap_none", not sheet.contains("New mishap")
		and not other.contains("New mishap"), "%s | %s" % [sheet.c_escape(), other.c_escape()])
