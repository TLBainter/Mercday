class_name CompletionPageCases

#BuilderPageTests page 4, CompletionPage: the Style panels, the check pick, the CheckBuilder modal and the event pick.

const COMPLETION_WIDGETS: Array[String] = ["check_panel", "event_panel", "timeline_panel", "check_dropdown",
	"build_button", "pending_label"]
const EVENT_NAMES: Array[String] = ["Poison the Target", "Put on a Show", "Deliver the Prisoner",
	"Identify the Killer", "Assist with the Skirmish", "Slay the Monster", "Save the Trapped Civilian",
	"Dig up the Buried Treasure", "Battle", "Competition", "Rescue the Captive"]
const BUILT_ROW: Array[String] = ["Trial of Wit", "Cognition", "Clever (Cognition) 10", "", "", "Mage +15", "1.5",
	"120", "Yes", "", "hp -2", ""]
const RESERVED_NAMES: Array[String] = ["none", "new:Foo", "unknown:Bar"]


static func run(res: Dictionary, host: Control) -> void:
	_case_completion_check_row(res)
	var completion: CompletionPage = CompletionPage.new()
	await BuilderPageTests._mount(host, completion)
	if _case_completion_builds(res, completion):
		_case_completion_event_pick(res, completion)
		_case_completion_check_empty(res, completion)
		_case_completion_pick_existing(res, completion)
		_case_completion_load_unknown(res, completion)
		await _case_completion_build_new(res, completion)
		_case_completion_builder_rejects(res, completion)
		_case_completion_edit_new(res, completion)
		_case_completion_opposed_modes(res, completion)
		_case_completion_opposed_new(res, completion)
		_case_completion_pick_drops_new(res, completion)
		_case_completion_style_mismatch(res, completion)
		_case_completion_cancel(res, completion)
		_case_completion_notify(res, completion)
		_case_completion_sheet_edit(res, completion)
		_case_completion_reserved_names(res, completion)
		_case_event_panel_rows(res, completion)
		_case_event_pick_fresh(res, completion)
		_case_event_planned(res, completion)
		_case_event_chase(res, completion)
		_case_event_time(res, completion)
		_case_event_consequence(res, completion)
		_case_event_load_round_trip(res, completion)
		_case_event_unknown_loaded(res, completion)
		_case_event_bad_config_loaded(res, completion)
		_case_event_none(res, completion)
		_case_event_style_mismatch(res, completion)
		_case_event_check_untouched(res, completion)
		_case_event_notify(res, completion)
		_case_event_time_unshown(res, completion)
		_case_event_consequence_bad(res, completion)
		_case_event_completion_text(res, completion)
		_case_event_sheet_unknown_name(res, completion)
		_case_check_builder_lists(res, completion)
		await TimelineCases.run(res, completion)
	BuilderPageTests._close_builder(completion.builder())
	completion.queue_free()


#Appends the Poison Vial row to the scratch Checks copy; the completion cases and the shell pick it.
static func _case_completion_check_row(res: Dictionary) -> void:
	var path: String = ContractBuilderData.checks_path
	if not BuilderPageTests._checks_scratch(res, "completion_check_row"):
		return
	var cells: Array[String] = []
	cells.assign(BuilderPageTests.POISON_ROW)
	var result: Dictionary = TsvRowWriter.append_row(path, cells)
	var names: Array[String] = ContractBuilderData.check_names()
	TestFixtures.check(res, "completion_check_row", bool(result.get("ok", false)) and names.has(BuilderPageTests.POISON_VIAL),
		"append ok %s '%s'; names %s" % [result.get("ok", false), result.get("error", ""), str(names)])


static func _case_completion_builds(res: Dictionary, page: CompletionPage) -> bool:
	var missing: Array[String] = BuilderPageTests._missing_widgets(page, COMPLETION_WIDGETS)
	if page.builder() == null:
		missing.append("builder")
	TestFixtures.check(res, "completion_builds_widgets", missing.is_empty(),
		TestFixtures.detail(missing, COMPLETION_WIDGETS.size() + 1, "widgets missing"))
	if not missing.is_empty():
		return false
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("", "", []))
	BuilderPageTests._expect(bad, "check panel", page.check_panel.visible, false)
	BuilderPageTests._expect(bad, "event panel", page.event_panel.visible, false)
	BuilderPageTests._expect(bad, "timeline panel", page.timeline_panel.visible, false)
	BuilderPageTests._expect(bad, "status mentions Style", page.status_text().contains("Style"), true)
	BuilderPageTests._expect(bad, "complete", page.is_complete(), true)
	BuilderPageTests._expect(bad, "builder hidden", page.builder().visible, false)
	BuilderPageTests._expect(bad, "builder top_level", page.builder().top_level, true)
	BuilderPageTests._verdict(res, "completion_builds", bad)
	return true


static func _case_completion_event_pick(res: Dictionary, page: CompletionPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	page.load_draft(BuilderPageTests._event_draft("event", "event:Battle", "", 0, ""))
	hits.stop()
	var dropdown: ToolOptionDropdown = page.event_panel.event_dropdown()
	BuilderPageTests._same(res, "completion_event_pick", "%s / %s" % [dropdown.selected, dropdown.button_text()],
		"Battle / Battle")
	var panel: EventConfigPanel = page.event_panel.config_panel()
	var note: Label = (panel.get_child(0) as Label) if panel.get_child_count() == 1 else null
	BuilderPageTests._same(res, "completion_event_pick_panel", "%s %s %s" % [panel.visible, panel.has_fields(),
		note.text if note != null else "no single Label"],
		"true false No options for Battle. Set Time and Consequence.")
	BuilderPageTests._same(res, "completion_event_pick_complete", "%s '%s'" % [page.is_complete(), page.status_text()],
		"true ''")
	BuilderPageTests._same(res, "completion_event_pick_panels", "%s %s" % [page.event_panel.visible, page.check_panel.visible],
		"true false")
	BuilderPageTests._same(res, "completion_event_pick_silent", hits.count, 0)
	BuilderPageTests._same(res, "completion_event_pick_store", BuilderPageTests._stored_event(page), "event:Battle |  | 60 | ")
	page.load_draft(BuilderPageTests._completion_draft("timeline", "", []))
	BuilderPageTests._same(res, "completion_event_pick_timeline", "%s %s %s" % [page.timeline_panel.visible,
		page.event_panel.visible,
		page.is_complete()], "true false false")


static func _case_completion_check_empty(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	BuilderPageTests._expect(bad, "check panel", page.check_panel.visible, true)
	BuilderPageTests._expect(bad, "selected", page.check_dropdown.selected, &"none")
	BuilderPageTests._expect(bad, "complete", page.is_complete(), false)
	BuilderPageTests._expect(bad, "button text", page.build_button.text, "Build new")
	BuilderPageTests._expect(bad, "pending label", page.pending_label.visible, false)
	BuilderPageTests._expect(bad, "status", page.status_text(), "")
	BuilderPageTests._verdict(res, "completion_check_empty", bad)


static func _case_completion_pick_existing(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	var labels: Array[String] = BuilderPageTests._option_labels(page.check_dropdown)
	BuilderPageTests._expect(bad, "options %s" % str(labels),
		labels.size() > 1 and labels[0] == "(none)" and labels.has(BuilderPageTests.POISON_VIAL), true)
	var hits := TestFixtures.count_signal(page.changed)
	page.pick(BuilderPageTests._sheet_key(BuilderPageTests.POISON_VIAL))
	hits.stop()
	BuilderPageTests._expect(bad, "completion", page.completion_text(), "check:" + BuilderPageTests.POISON_VIAL)
	BuilderPageTests._expect(bad, "selected", page.check_dropdown.selected,
		BuilderPageTests._sheet_key(BuilderPageTests.POISON_VIAL))
	BuilderPageTests._expect(bad, "complete", page.is_complete(), true)
	BuilderPageTests._expect(bad, "emissions", hits.count, 1)
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._expect(bad, "stored completion", out.completion, "check:" + BuilderPageTests.POISON_VIAL)
	BuilderPageTests._expect(bad, "stored check_row", out.check_row.size(), 0)
	BuilderPageTests._verdict(res, "completion_pick_existing", bad)


static func _case_completion_load_unknown(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "check:Ghost", []))
	BuilderPageTests._expect(bad, "selected", page.check_dropdown.selected, &"unknown:Ghost")
	BuilderPageTests._expect(bad, "shown", page.check_dropdown.button_text(), "Ghost (not in sheet)")
	BuilderPageTests._expect(bad, "complete", page.is_complete(), true)
	BuilderPageTests._expect(bad, "status mentions Checks.tsv", page.status_text().contains("Checks.tsv"), true)
	page.pick(&"unknown:Ghost")
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._expect(bad, "stored completion", out.completion, "check:Ghost")
	page.load_draft(BuilderPageTests._completion_draft("check", "check:poison vial", []))
	BuilderPageTests._expect(bad, "case selected", page.check_dropdown.selected, &"unknown:poison vial")
	var status: String = page.status_text()
	BuilderPageTests._expect(bad, "case status '%s'" % status,
		status.contains("letter case") and status.contains(BuilderPageTests.POISON_VIAL), true)
	BuilderPageTests._verdict(res, "completion_load_unknown", bad)


#The modal is top_level under the page body; one frame after present() its box has a laid-out rect.
static func _case_completion_build_new(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	var hits := TestFixtures.count_signal(page.changed)
	page.press_build()
	await TestFixtures.frames(page, 1)
	var builder: CheckBuilder = page.builder()
	BuilderPageTests._expect(bad, "builder visible", builder.visible, true)
	BuilderPageTests._expect(bad, "blank form", builder.name_edit.text, "")
	var box: Rect2 = builder.box.get_global_rect()
	var view: Rect2 = page.get_viewport_rect()
	BuilderPageTests._expect(bad, "box %s inside %s" % [box, view], view.encloses(box) and box.size.y > 0.0, true)
	BuilderPageTests._fill_trial(builder)
	BuilderPageTests._expect(bad, "no emission while filling", hits.count, 0)
	builder.press_confirm()
	hits.stop()
	BuilderPageTests._expect(bad, "builder hidden", builder.visible, false)
	BuilderPageTests._expect(bad, "pending", page.pending(), BUILT_ROW)
	BuilderPageTests._expect(bad, "completion", page.completion_text(), "check:" + BuilderPageTests.BUILT_NAME)
	BuilderPageTests._expect(bad, "dropdown text", page.check_dropdown.button_text(), BuilderPageTests.BUILT_NAME + " (new)")
	BuilderPageTests._expect(bad, "button text", page.build_button.text, "Edit new")
	BuilderPageTests._expect(bad, "pending label",
		page.pending_label.visible and page.pending_label.text.contains(BuilderPageTests.BUILT_NAME), true)
	BuilderPageTests._expect(bad, "complete", page.is_complete(), true)
	BuilderPageTests._expect(bad, "emissions", hits.count, 1)
	var out: ContractDraft = BuilderPageTests._completion_draft("check", "", [])
	page.store_draft(out)
	BuilderPageTests._expect(bad, "stored row", out.check_row, BUILT_ROW)
	BuilderPageTests._expect(bad, "stored completion", out.completion, "check:" + BuilderPageTests.BUILT_NAME)
	BuilderPageTests._expect(bad, "pending_check", ContractRowWriter.pending_check(out), true)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._verdict(res, "completion_build_new", bad)


#Each refusal keeps the modal open with its status; nothing reaches the page.
static func _case_completion_builder_rejects(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	page.press_build()
	var builder: CheckBuilder = page.builder()
	builder.press_confirm()
	BuilderPageTests._expect(bad, "blank name open", builder.visible, true)
	BuilderPageTests._expect(bad, "blank name status", builder.status_text().contains("empty"), true)
	BuilderPageTests._type_into(builder.name_edit, BuilderPageTests.BUILT_NAME)
	builder.press_confirm()
	BuilderPageTests._expect(bad, "no attribute open", builder.visible, true)
	BuilderPageTests._expect(bad, "no attribute status", builder.status_text().contains("Attribute"), true)
	var cognition: ToolFilterCheckRow = builder.attribute_row("Cognition")
	if cognition == null:
		bad.append("no Cognition row")
	else:
		cognition.button_pressed = true
	builder.opposed_dropdown.select(StringName(CheckSheet.MODE_DIFFERENT), true)
	builder.press_confirm()
	BuilderPageTests._expect(bad, "no opposed open", builder.visible, true)
	BuilderPageTests._expect(bad, "no opposed status", builder.status_text(), "Pick the opposed check")
	builder.opposed_dropdown.select(StringName(CheckSheet.MODE_NO), true)
	BuilderPageTests._type_into(builder.name_edit, BuilderPageTests.POISON_VIAL)
	builder.press_confirm()
	BuilderPageTests._expect(bad, "taken open", builder.visible, true)
	BuilderPageTests._expect(bad, "taken status", builder.status_text().contains("already exists"), true)
	BuilderPageTests._type_into(builder.name_edit, "Caf" + String.chr(233))
	builder.press_confirm()
	BuilderPageTests._expect(bad, "non-ASCII open", builder.visible, true)
	BuilderPageTests._expect(bad, "non-ASCII status", builder.status_text().contains("ASCII"), true)
	BuilderPageTests._expect(bad, "pending", page.pending().size(), 0)
	BuilderPageTests._expect(bad, "completion", page.completion_text(), "")
	builder.press_cancel()
	BuilderPageTests._expect(bad, "closed", builder.visible, false)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._verdict(res, "completion_builder_rejects", bad)


static func _case_completion_edit_new(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	page.press_build()
	var builder: CheckBuilder = page.builder()
	BuilderPageTests._fill_trial(builder)
	builder.press_confirm()
	BuilderPageTests._expect(bad, "built", page.pending(), BUILT_ROW)
	var hits := TestFixtures.count_signal(page.changed)
	page.press_build()
	BuilderPageTests._expect(bad, "open", builder.visible, true)
	BuilderPageTests._expect(bad, "name", builder.name_edit.text, BuilderPageTests.BUILT_NAME)
	BuilderPageTests._expect(bad, "editing", builder.editing_name(), BuilderPageTests.BUILT_NAME)
	var cognition: ToolFilterCheckRow = builder.attribute_row("Cognition")
	BuilderPageTests._expect(bad, "Cognition on", cognition != null and cognition.button_pressed, true)
	var clever: ToolPixelSlider = builder.circumstance_list.slider_for(BuilderPageTests.CLEVER)
	BuilderPageTests._expect(bad, "Clever", roundi(clever.value) if clever != null else -1, 10)
	var mage: ToolPixelSlider = builder.tradition_slider("Mage")
	BuilderPageTests._expect(bad, "Mage", roundi(mage.value) if mage != null else -1, 15)
	var multiplier: float = builder.multiplier_slider.value
	BuilderPageTests._expect(bad, "multiplier %s" % multiplier, is_equal_approx(multiplier, 1.5), true)
	BuilderPageTests._expect(bad, "duration", BuilderPageTests._duration_text(builder.duration), "2 hours")
	BuilderPageTests._expect(bad, "same check", builder.opposed_mode(), CheckSheet.MODE_SAME)
	BuilderPageTests._expect(bad, "hp", int(builder.consequences.values().get("hp", 0)), -2)
	BuilderPageTests._expect(bad, "same cells", builder.built_cells(), BUILT_ROW)
	BuilderPageTests._type_into(builder.name_edit, BuilderPageTests.BUILT_NAME + " 2")
	builder.press_confirm()
	hits.stop()
	var got: Array[String] = page.pending()
	BuilderPageTests._expect(bad, "closed", builder.visible, false)
	BuilderPageTests._expect(bad, "pending name", got[0] if not got.is_empty() else "", BuilderPageTests.BUILT_NAME + " 2")
	BuilderPageTests._expect(bad, "completion", page.completion_text(), "check:" + BuilderPageTests.BUILT_NAME + " 2")
	BuilderPageTests._expect(bad, "dropdown text", page.check_dropdown.button_text(), BuilderPageTests.BUILT_NAME + " 2 (new)")
	BuilderPageTests._expect(bad, "emissions", hits.count, 1)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._verdict(res, "completion_edit_new", bad)


#Three opposed modes; the picker and New... show only under Different check; each mode writes its two cells.
static func _case_completion_opposed_modes(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	page.press_build()
	var builder: CheckBuilder = page.builder()
	BuilderPageTests._type_into(builder.name_edit, BuilderPageTests.BUILT_NAME)
	var cognition: ToolFilterCheckRow = builder.attribute_row("Cognition")
	if cognition != null:
		cognition.button_pressed = true
	var keys: Array[String] = []
	for opt: Dictionary in builder.opposed_dropdown.options:
		keys.append(String(opt.get("key", "")))
	BuilderPageTests._expect(bad, "mode keys", ",".join(PackedStringArray(keys)), "no,same,different")
	BuilderPageTests._expect(bad, "mode labels",
		",".join(PackedStringArray(BuilderPageTests._option_labels(builder.opposed_dropdown))),
		"No,Same check,Different check")
	BuilderPageTests._expect(bad, "default mode", builder.opposed_mode(), CheckSheet.MODE_NO)
	BuilderPageTests._expect(bad, "no picker", builder.opposed_picker.visible or builder.new_button.visible, false)
	var no_cells: Array[String] = builder.built_cells()
	BuilderPageTests._expect(bad, "no cells", "%s/%s" % [no_cells[CheckSheet.OPPOSED],
		no_cells[CheckSheet.OPPOSED_CHECK]], "No/")
	builder.opposed_dropdown.select(StringName(CheckSheet.MODE_SAME), true)
	BuilderPageTests._expect(bad, "same picker", builder.opposed_picker.visible or builder.new_button.visible, false)
	var same_cells: Array[String] = builder.built_cells()
	BuilderPageTests._expect(bad, "same cells", "%s/%s" % [same_cells[CheckSheet.OPPOSED],
		same_cells[CheckSheet.OPPOSED_CHECK]], "Yes/")
	builder.opposed_dropdown.select(StringName(CheckSheet.MODE_DIFFERENT), true)
	BuilderPageTests._expect(bad, "different picker", builder.opposed_picker.visible and builder.new_button.visible, true)
	BuilderPageTests._expect(bad, "offers Poison Vial",
		BuilderPageTests._option_labels(builder.opposed_picker).has(BuilderPageTests.POISON_VIAL), true)
	BuilderPageTests._expect(bad, "offers no own name",
		BuilderPageTests._option_labels(builder.opposed_picker).has(BuilderPageTests.BUILT_NAME), false)
	BuilderPageTests._expect(bad, "no pick error", builder.check_error(), "Pick the opposed check")
	builder.opposed_picker.select(StringName(BuilderPageTests.POISON_VIAL), true)
	var diff_cells: Array[String] = builder.built_cells()
	BuilderPageTests._expect(bad, "different cells", "%s/%s" % [diff_cells[CheckSheet.OPPOSED],
		diff_cells[CheckSheet.OPPOSED_CHECK]],
		"Yes/" + BuilderPageTests.POISON_VIAL)
	BuilderPageTests._expect(bad, "picked", builder.opposed_check(), BuilderPageTests.POISON_VIAL)
	BuilderPageTests._expect(bad, "error clear", builder.check_error(), "")
	builder.unsavory_slider._apply(60.0)
	BuilderPageTests._expect(bad, "unsavory cell", builder.built_cells()[CheckSheet.UNSAVORY], "60")
	var loaded: Array[String] = []
	loaded.assign(BUILT_ROW)
	loaded[CheckSheet.OPPOSED_CHECK] = "Other"
	loaded[CheckSheet.UNSAVORY] = "35"
	builder.load_cells(loaded)
	BuilderPageTests._expect(bad, "loaded mode", builder.opposed_mode(), CheckSheet.MODE_DIFFERENT)
	BuilderPageTests._expect(bad, "loaded pick", builder.opposed_check(), "Other")
	BuilderPageTests._expect(bad, "loaded picker", String(builder.opposed_picker.selected), "Other")
	BuilderPageTests._expect(bad, "loaded unsavory", roundi(builder.unsavory_slider.value), 35)
	BuilderPageTests._expect(bad, "loaded round trip", builder.built_cells(), loaded)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._verdict(res, "opposed_modes", bad)


#New... builds a rival check in a nested builder with no New... of its own; the outer pick and draft keep its row.
static func _case_completion_opposed_new(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	page.press_build()
	var builder: CheckBuilder = page.builder()
	BuilderPageTests._type_into(builder.name_edit, BuilderPageTests.BUILT_NAME)
	var cognition: ToolFilterCheckRow = builder.attribute_row("Cognition")
	if cognition != null:
		cognition.button_pressed = true
	builder.opposed_dropdown.select(StringName(CheckSheet.MODE_DIFFERENT), true)
	builder.press_new()
	var nested: CheckBuilder = builder.nested_builder()
	if nested == null:
		bad.append("no nested builder")
		BuilderPageTests._close_builder(builder)
		BuilderPageTests._verdict(res, "opposed_new", bad)
		return
	BuilderPageTests._expect(bad, "nested open", nested.visible, true)
	nested.opposed_dropdown.select(StringName(CheckSheet.MODE_DIFFERENT), true)
	BuilderPageTests._expect(bad, "nested has no New...", nested.new_button.visible, false)
	BuilderPageTests._expect(bad, "nested picker", nested.opposed_picker.visible, true)
	nested.opposed_dropdown.select(StringName(CheckSheet.MODE_NO), true)
	BuilderPageTests._type_into(nested.name_edit, BuilderPageTests.BUILT_NAME)
	nested.press_confirm()
	BuilderPageTests._expect(bad, "outer name taken", nested.status_text().contains("already exists"), true)
	BuilderPageTests._type_into(nested.name_edit, "Rival Wit")
	var nested_cognition: ToolFilterCheckRow = nested.attribute_row("Cognition")
	if nested_cognition != null:
		nested_cognition.button_pressed = true
	nested.press_confirm()
	BuilderPageTests._expect(bad, "nested closed", nested.visible, false)
	BuilderPageTests._expect(bad, "outer open", builder.visible, true)
	BuilderPageTests._expect(bad, "outer pick", builder.opposed_check(), "Rival Wit")
	BuilderPageTests._expect(bad, "outer mode", builder.opposed_mode(), CheckSheet.MODE_DIFFERENT)
	BuilderPageTests._expect(bad, "page rows", BuilderPageTests._tl_row_names(page.opposed_checks()), "Rival Wit")
	builder.press_confirm()
	BuilderPageTests._expect(bad, "outer closed", builder.visible, false)
	var out: ContractDraft = BuilderPageTests._completion_draft("check", "", [])
	page.store_draft(out)
	BuilderPageTests._expect(bad, "draft rows", BuilderPageTests._tl_row_names(out.opposed_checks), "Rival Wit")
	BuilderPageTests._expect(bad, "draft row width",
		(out.opposed_checks[0] as Array).size() if not out.opposed_checks.is_empty() else 0,
		CheckSheet.WIDTH)
	var rival_cell: String = ""
	if out.check_row.size() > CheckSheet.OPPOSED_CHECK:
		rival_cell = out.check_row[CheckSheet.OPPOSED_CHECK]
	BuilderPageTests._expect(bad, "pending names rival", rival_cell, "Rival Wit")
	var copy: ContractDraft = ContractDraft.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(out.to_dict())) as Dictionary)
	BuilderPageTests._expect(bad, "draft round trip", BuilderPageTests._tl_row_names(copy.opposed_checks), "Rival Wit")
	var pending: Array = ContractRowWriter.pending_opposed_checks(out)
	BuilderPageTests._expect(bad, "writer pending", BuilderPageTests._tl_row_names(pending), "Rival Wit")
	BuilderPageTests._close_builder(builder)
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	BuilderPageTests._verdict(res, "opposed_new", bad)


static func _case_completion_pick_drops_new(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "check:" + BuilderPageTests.BUILT_NAME, BUILT_ROW))
	BuilderPageTests._expect(bad, "loaded pending", page.pending(), BUILT_ROW)
	var hits := TestFixtures.count_signal(page.changed)
	page.pick(BuilderPageTests._sheet_key(BuilderPageTests.POISON_VIAL))
	hits.stop()
	BuilderPageTests._expect(bad, "pending", page.pending().size(), 0)
	BuilderPageTests._expect(bad, "completion", page.completion_text(), "check:" + BuilderPageTests.POISON_VIAL)
	BuilderPageTests._expect(bad, "status names the dropped check",
		page.status_text().contains(BuilderPageTests.BUILT_NAME), true)
	BuilderPageTests._expect(bad, "new option gone",
		BuilderPageTests._option_labels(page.check_dropdown).has(BuilderPageTests.BUILT_NAME + " (new)"), false)
	BuilderPageTests._expect(bad, "button text", page.build_button.text, CompletionPage.EDIT_SHEET_TEXT)
	BuilderPageTests._expect(bad, "emissions", hits.count, 1)
	BuilderPageTests._verdict(res, "completion_pick_drops_new", bad)


static func _case_completion_style_mismatch(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	var hits := TestFixtures.count_signal(page.changed)
	page.load_draft(BuilderPageTests._completion_draft("event", "check:" + BuilderPageTests.BUILT_NAME, BUILT_ROW))
	var out: ContractDraft = BuilderPageTests._completion_draft("event", "check:" + BuilderPageTests.BUILT_NAME, BUILT_ROW)
	page.store_draft(out)
	BuilderPageTests._expect(bad, "stored completion", out.completion, "")
	BuilderPageTests._expect(bad, "stored check_row", out.check_row.size(), 0)
	BuilderPageTests._expect(bad, "status mentions cleared", page.status_text().contains("cleared"), true)
	BuilderPageTests._expect(bad, "event panel", page.event_panel.visible, true)
	page.load_draft(BuilderPageTests._completion_draft("", "check:" + BuilderPageTests.POISON_VIAL, []))
	BuilderPageTests._expect(bad, "blank style", page.status_text().contains("Style is blank"), true)
	BuilderPageTests._expect(bad, "blank style completion", page.completion_text(), "")
	hits.stop()
	BuilderPageTests._expect(bad, "emissions", hits.count, 0)
	BuilderPageTests._verdict(res, "completion_style_mismatch", bad)


static func _case_completion_cancel(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "check:" + BuilderPageTests.BUILT_NAME, BUILT_ROW))
	var hits := TestFixtures.count_signal(page.changed)
	page.build_button.grab_focus()
	var focused: bool = page.build_button.has_focus()
	page.press_build()
	var builder: CheckBuilder = page.builder()
	BuilderPageTests._expect(bad, "open", builder.visible, true)
	BuilderPageTests._expect(bad, "button focus before and after", "%s %s" % [focused, page.build_button.has_focus()],
		"true false")
	BuilderPageTests._type_into(builder.name_edit, "Trial of Nerve")
	page.press_build()
	BuilderPageTests._expect(bad, "press while open keeps the form", builder.name_edit.text, "Trial of Nerve")
	builder.press_cancel()
	hits.stop()
	BuilderPageTests._expect(bad, "hidden", builder.visible, false)
	BuilderPageTests._expect(bad, "pending", page.pending(), BUILT_ROW)
	BuilderPageTests._expect(bad, "completion", page.completion_text(), "check:" + BuilderPageTests.BUILT_NAME)
	BuilderPageTests._expect(bad, "emissions", hits.count, 0)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._verdict(res, "completion_cancel", bad)


#Steps between marks: load, a dropdown pick, the same pick again, an add, a drop by pick, none, a load that clears.
static func _case_completion_notify(res: Dictionary, page: CompletionPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	var marks: Array[int] = []
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	marks.append(hits.count)
	page.check_dropdown.select(BuilderPageTests._sheet_key(BuilderPageTests.POISON_VIAL), true)
	marks.append(hits.count)
	page.check_dropdown.select(BuilderPageTests._sheet_key(BuilderPageTests.POISON_VIAL), true)
	marks.append(hits.count)
	page.press_build()
	BuilderPageTests._fill_trial(page.builder())
	page.builder().press_confirm()
	marks.append(hits.count)
	page.pick(BuilderPageTests._sheet_key(BuilderPageTests.POISON_VIAL))
	marks.append(hits.count)
	page.check_dropdown.select(&"none", true)
	marks.append(hits.count)
	page.load_draft(BuilderPageTests._completion_draft("event", "check:" + BuilderPageTests.POISON_VIAL, []))
	marks.append(hits.count)
	hits.stop()
	BuilderPageTests._close_builder(page.builder())
	#Build on the Poison Vial pick is a sheet edit that renames it, so picking its option again changes nothing.
	TestFixtures.check(res, "completion_notify", BuilderPageTests._steps(marks) == "0 1 0 1 0 1 0",
		"steps %s" % BuilderPageTests._steps(marks))


static func _case_completion_sheet_edit(res: Dictionary, page: CompletionPage) -> void:
	var renamed: String = "Vial of Ruin"
	page.load_draft(BuilderPageTests._completion_draft("check", "check:" + BuilderPageTests.POISON_VIAL, []))
	BuilderPageTests._same(res, "completion_sheet_offers_edit", page.build_button.text, CompletionPage.EDIT_SHEET_TEXT)
	page.press_build()
	var builder: CheckBuilder = page.builder()
	var dex: ToolFilterCheckRow = builder.attribute_row("Dexterity")
	BuilderPageTests._same(res, "completion_edit_prefilled", "%s | %s | %s" % [builder.visible, builder.name_edit.text,
		dex != null and dex.button_pressed], "true | %s | true" % BuilderPageTests.POISON_VIAL)
	var cognition: ToolFilterCheckRow = builder.attribute_row("Cognition")
	if cognition != null:
		cognition.button_pressed = true
	builder.press_confirm()
	var out: ContractDraft = BuilderPageTests._completion_draft("check", "", [])
	page.store_draft(out)
	var cells: Array = out.edited_checks.get(BuilderPageTests.POISON_VIAL, [])
	BuilderPageTests._same(res, "completion_edit_rides_draft", "%s | %s | %s | %s" % [builder.visible, out.completion,
		cells.size() == CheckSheet.WIDTH and cells[CheckSheet.NAME] == BuilderPageTests.POISON_VIAL,
		cells.size() == CheckSheet.WIDTH and String(cells[CheckSheet.ATTRIBUTES]).contains("Cognition")],
		"false | check:%s | true | true" % BuilderPageTests.POISON_VIAL)
	page.press_build()
	BuilderPageTests._type_into(builder.name_edit, renamed)
	builder.press_confirm()
	var label: String = CompletionPage.RENAMED_LABEL % [renamed, BuilderPageTests.POISON_VIAL]
	BuilderPageTests._same(res, "completion_edit_rename", "%s | %s | %s" % [page.completion_text(),
		page.check_dropdown.button_text(),
		page.pending_label.text.begins_with(CompletionPage.RENAMED_TEXT % [BuilderPageTests.POISON_VIAL, renamed])],
		"check:%s | %s | true" % [renamed, label])
	out = BuilderPageTests._completion_draft("check", "", [])
	page.store_draft(out)
	var back: ContractDraft = ContractDraft.new()
	back.from_dict(JSON.parse_string(JSON.stringify(out.to_dict())) as Dictionary)
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	page.load_draft(back)
	BuilderPageTests._same(res, "completion_edit_load_restores", "%s | %s | %s" % [page.completion_text(),
		page.check_dropdown.button_text(), str(page.edited_checks()) == str(out.edited_checks)],
		"check:%s | %s | true" % [renamed, label])
	BuilderPageTests._close_builder(builder)
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))


#Sheet rows named like the reserved keys (none, new:Foo, unknown:Bar) pick, show and load as sheet checks.
static func _case_completion_reserved_names(res: Dictionary, page: CompletionPage) -> void:
	var path: String = ContractBuilderData.checks_path
	if not BuilderPageTests._checks_scratch(res, "completion_reserved_names"):
		return
	var bad: Array[String] = []
	for check_name: String in RESERVED_NAMES:
		var cells: Array[String] = []
		cells.assign(BuilderPageTests.POISON_ROW)
		cells[CheckSheet.NAME] = check_name
		var result: Dictionary = TsvRowWriter.append_row(path, cells)
		BuilderPageTests._expect(bad, "append %s" % check_name, bool(result.get("ok", false)), true)
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	var labels: Array[String] = BuilderPageTests._option_labels(page.check_dropdown)
	BuilderPageTests._expect(bad, "(none) options", labels.count("(none)"), 1)
	BuilderPageTests._expect(bad, "sheet labels",
		labels.has("none") and labels.has("new:Foo") and labels.has("unknown:Bar"), true)
	var hits := TestFixtures.count_signal(page.changed)
	page.check_dropdown.select(BuilderPageTests._sheet_key("none"), true)
	BuilderPageTests._expect(bad, "none completion", page.completion_text(), "check:none")
	BuilderPageTests._expect(bad, "none complete", page.is_complete(), true)
	BuilderPageTests._expect(bad, "none shown", page.check_dropdown.button_text(), "none")
	page.check_dropdown.select(&"none", true)
	BuilderPageTests._expect(bad, "(none) completion", page.completion_text(), "")
	page.check_dropdown.select(BuilderPageTests._sheet_key("new:Foo"), true)
	BuilderPageTests._expect(bad, "new:Foo completion", page.completion_text(), "check:new:Foo")
	BuilderPageTests._expect(bad, "new:Foo shown", page.check_dropdown.button_text(), "new:Foo")
	hits.stop()
	BuilderPageTests._expect(bad, "emissions", hits.count, 3)
	page.load_draft(BuilderPageTests._completion_draft("check", "check:" + BuilderPageTests.BUILT_NAME, BUILT_ROW))
	page.pick(BuilderPageTests._sheet_key("new:Foo"))
	BuilderPageTests._expect(bad, "new:Foo over a pending check", page.completion_text(), "check:new:Foo")
	BuilderPageTests._expect(bad, "pending dropped", page.pending().size(), 0)
	page.load_draft(BuilderPageTests._completion_draft("check", "check:unknown:Bar", []))
	BuilderPageTests._expect(bad, "unknown:Bar selected", page.check_dropdown.selected,
		BuilderPageTests._sheet_key("unknown:Bar"))
	BuilderPageTests._expect(bad, "unknown:Bar status", page.status_text(), "")
	page.load_draft(BuilderPageTests._completion_draft("check", "check:none", []))
	BuilderPageTests._expect(bad, "none loaded", page.check_dropdown.selected, BuilderPageTests._sheet_key("none"))
	BuilderPageTests._expect(bad, "none loaded complete", page.is_complete(), true)
	BuilderPageTests._verdict(res, "completion_reserved_names", bad)


static func _case_event_panel_rows(res: Dictionary, page: CompletionPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	page.load_draft(BuilderPageTests._event_draft("event", "", "", 0, ""))
	hits.stop()
	BuilderPageTests._same(res, "event_panel_rows", "%s %s %s" % [page.event_panel.visible, page.check_panel.visible,
		page.timeline_panel.visible], "true false false")
	var want: Array[String] = ["none"]
	want.append_array(EVENT_NAMES)
	want.append_array(EventConfig.PLANNED)
	var dropdown: ToolOptionDropdown = page.event_panel.event_dropdown()
	BuilderPageTests._same(res, "event_panel_rows_keys", ", ".join(BuilderPageTests._keys(dropdown)), ", ".join(want))
	var labels: Array[String] = BuilderPageTests._option_labels(dropdown)
	BuilderPageTests._same(res, "event_panel_rows_labels", "%s | %s | %s" % [labels[0], labels[1],
		", ".join(labels.slice(1 + EVENT_NAMES.size()))], "(none) | Poison the Target | Fight Bandits (planned), "
		+ "Military Battle (planned), Prison Break (planned), Chase (planned)")
	BuilderPageTests._same(res, "event_panel_rows_shown", dropdown.button_text(), "(none)")
	BuilderPageTests._same(res, "event_panel_rows_incomplete", page.is_complete(), false)
	BuilderPageTests._same(res, "event_panel_rows_config", "%s %s" % [page.event_panel.config_panel().visible,
		page.event_panel.config_panel().has_fields()],
		"false false")
	BuilderPageTests._same(res, "event_panel_rows_duration", "%s = %d" %
		[BuilderPageTests._duration_text(page.event_panel.duration()),
		page.event_panel.duration().minutes()], "1 hours = 60")
	BuilderPageTests._same(res, "event_panel_rows_steppers",
		CheckSheet.format_consequence(page.event_panel.steppers().values()), "")
	BuilderPageTests._same(res, "event_panel_rows_status", page.status_text(), "")
	BuilderPageTests._same(res, "event_panel_rows_silent", hits.count, 0)


static func _case_event_pick_fresh(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "", "", 0, ""))
	var hits := TestFixtures.count_signal(page.changed)
	page.event_panel.pick_event(&"Battle")
	BuilderPageTests._same(res, "event_pick_fresh", _cells(page), "event:Battle |  | 60 | ")
	BuilderPageTests._same(res, "event_pick_fresh_emits", hits.count, 1)
	page.event_panel.pick_event(&"Battle")
	BuilderPageTests._same(res, "event_pick_fresh_repeat", "%d %s" % [hits.count, page.event_panel.event_text()], "1 Battle")
	page.event_panel.pick_event(&"Not An Event")
	BuilderPageTests._same(res, "event_pick_fresh_unlisted", "%d %s" % [hits.count, page.completion_text()], "1 event:Battle")
	hits.stop()
	BuilderPageTests._same(res, "event_pick_fresh_store", BuilderPageTests._stored_event(page), "event:Battle |  | 60 | ")


static func _case_event_planned(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "", "", 0, ""))
	var hits := TestFixtures.count_signal(page.changed)
	page.event_panel.pick_event(&"Fight Bandits")
	BuilderPageTests._same(res, "event_planned", page.status_text(), _planned_text("Fight Bandits"))
	BuilderPageTests._same(res, "event_planned_complete", page.is_complete(), true)
	BuilderPageTests._same(res, "event_planned_config", page.event_panel.config_text(), "bandits=1")
	BuilderPageTests._same(res, "event_planned_label",
		page.event_panel.event_dropdown().button_text(), "Fight Bandits (planned)")
	var slider: ToolPixelSlider = page.event_panel.config_panel().slider("bandits")
	if slider == null:
		TestFixtures.check(res, "event_planned_slider", false, "no bandits slider")
		hits.stop()
		return
	BuilderPageTests._same(res, "event_planned_slider", "%s..%s step %s at %s" % [EventConfig.format_number(slider.min_value),
		EventConfig.format_number(slider.max_value), EventConfig.format_number(slider.step),
		EventConfig.format_number(slider.value)], "0.5..4 step 0.5 at 1")
	slider._apply(2.0)
	var shown: Label = slider.get_parent().get_child(2) as Label
	BuilderPageTests._same(res, "event_planned_move", "%s, %d, %s" % [page.event_panel.config_text(), hits.count, shown.text],
		"bandits=2, 2, x2")
	slider._apply(1.5)
	BuilderPageTests._same(res, "event_planned_half",
		"%s, %s" % [page.event_panel.config_text(), shown.text], "bandits=1.5, x1.5")
	slider._apply(1.5)
	hits.stop()
	BuilderPageTests._same(res, "event_planned_emits", "%d '%s'" % [hits.count, BuilderPageTests._stored_event(page)],
		"3 'event:Fight Bandits | bandits=1.5 | 60 | '")


static func _case_event_chase(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "", "", 0, ""))
	var hits := TestFixtures.count_signal(page.changed)
	page.event_panel.pick_event(&"Chase")
	var panel: EventConfigPanel = page.event_panel.config_panel()
	BuilderPageTests._same(res, "event_chase", page.event_panel.config_text(), "chase=foot; chasing=mercs")
	var foot: ToolBevelButton = panel.button("chase", "foot")
	var vehicle: ToolBevelButton = panel.button("chase", "vehicle")
	var mercs: ToolBevelButton = panel.button("chasing", "mercs")
	var target: ToolBevelButton = panel.button("chasing", "target")
	if foot == null or vehicle == null or mercs == null or target == null:
		TestFixtures.check(res, "event_chase_buttons", false, "a Chase button is missing")
		hits.stop()
		return
	var row: Array[BevelButton] = [foot, vehicle, mercs, target]
	BuilderPageTests._same(res, "event_chase_buttons", "%s | %s" % [", ".join(BuilderPageTests._texts(row)), _pressed(panel)],
		"Foot, Vehicle, Mercs, Target | chase=foot, chasing=mercs")
	BuilderPageTests._same(res, "event_chase_order", "%s %s" % [foot.get_index() < vehicle.get_index(),
		mercs.get_index() < target.get_index()], "true true")
	BuilderPageTests._click(vehicle)
	BuilderPageTests._same(res, "event_chase_vehicle",
		"%s | %d | %s" % [page.event_panel.config_text(), hits.count, _pressed(panel)],
		"chase=vehicle; chasing=mercs | 2 | chase=vehicle, chasing=mercs")
	BuilderPageTests._click(vehicle)
	BuilderPageTests._same(res, "event_chase_repress",
		"%s | %d | %s" % [page.event_panel.config_text(), hits.count, _pressed(panel)],
		"chase=vehicle; chasing=mercs | 3 | chase=vehicle, chasing=mercs")
	BuilderPageTests._click(target)
	BuilderPageTests._same(res, "event_chase_target", "%s | %d" % [page.event_panel.config_text(), hits.count],
		"chase=vehicle; chasing=target | 4")
	foot.button_pressed = true
	BuilderPageTests._same(res, "event_chase_toggle", "%s | %d" % [page.event_panel.config_text(), hits.count],
		"chase=foot; chasing=target | 5")
	hits.stop()
	BuilderPageTests._same(res, "event_chase_store", BuilderPageTests._stored_event(page),
		"event:Chase | chase=foot; chasing=target | 60 | ")


static func _case_event_time(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "event:Battle", "", 60, ""))
	var duration: ToolDuration = page.event_panel.duration()
	var hits := TestFixtures.count_signal(page.changed)
	duration.stepper._move(1)
	BuilderPageTests._same(res, "event_time", "%s = %d, %d" % [BuilderPageTests._duration_text(duration),
		page.event_panel.time_minutes(), hits.count],
		"2 hours = 120, 1")
	duration.dropdown.select(&"days", true)
	BuilderPageTests._same(res, "event_time_days", "%d, %d" % [page.event_panel.time_minutes(), hits.count], "2880, 2")
	duration.dropdown.select(&"hours", true)
	BuilderPageTests._same(res, "event_time_hours", "%d, %d" % [page.event_panel.time_minutes(), hits.count], "120, 3")
	duration.dropdown.select(&"hours", true)
	hits.stop()
	BuilderPageTests._same(res, "event_time_same_unit", hits.count, 3)
	BuilderPageTests._same(res, "event_time_store", BuilderPageTests._stored_event(page), "event:Battle |  | 120 | ")


static func _case_event_consequence(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "event:Battle", "", 60, ""))
	var hits := TestFixtures.count_signal(page.changed)
	page.event_panel.steppers().stepper("hp")._move(-2)
	BuilderPageTests._same(res, "event_consequence_hp", "%s | %d" % [page.event_panel.consequence_text(), hits.count], "hp -2 | 1")
	page.event_panel.steppers().stepper("guild")._move(-1)
	BuilderPageTests._same(res, "event_consequence",
		"%s | %d" % [page.event_panel.consequence_text(), hits.count], "hp -2, guild -1 | 2")
	hits.stop()
	var out: ContractDraft = BuilderPageTests._event_draft("event", "", "", 0, "")
	page.store_draft(out)
	BuilderPageTests._same(res, "event_consequence_store", out.consequence, "hp -2, guild -1")
	page.load_draft(BuilderPageTests._event_draft("event", "event:Battle", "", 60, ""))
	page.load_draft(out)
	BuilderPageTests._same(res, "event_consequence_reload",
		"%s | %s" % [CheckSheet.format_consequence(page.event_panel.steppers().values()),
		page.event_panel.consequence_text()], "hp -2, guild -1 | hp -2, guild -1")


static func _case_event_load_round_trip(res: Dictionary, page: CompletionPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	page.load_draft(BuilderPageTests._event_draft("event", "event:Chase", "chase=vehicle; chasing=target", 90, "guild -1"))
	hits.stop()
	BuilderPageTests._same(res, "event_load_round_trip", BuilderPageTests._stored_event(page),
		"event:Chase | chase=vehicle; chasing=target | 90 | guild -1")
	BuilderPageTests._same(res, "event_load_round_trip_buttons",
		_pressed(page.event_panel.config_panel()), "chase=vehicle, chasing=target")
	BuilderPageTests._same(res, "event_load_round_trip_duration", BuilderPageTests._duration_text(page.event_panel.duration()),
		"90 minutes")
	BuilderPageTests._same(res, "event_load_round_trip_steppers",
		CheckSheet.format_consequence(page.event_panel.steppers().values()), "guild -1")
	BuilderPageTests._same(res, "event_load_round_trip_complete", "%s %s" % [page.is_complete(), page.status_text()],
		"true " + _planned_text("Chase"))
	BuilderPageTests._same(res, "event_load_round_trip_silent", hits.count, 0)


static func _case_event_unknown_loaded(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "event:Ghost", "", 30, ""))
	var dropdown: ToolOptionDropdown = page.event_panel.event_dropdown()
	BuilderPageTests._same(res, "event_unknown_loaded", "%s / %s" % [dropdown.selected, dropdown.button_text()],
		"unknown:Ghost / Ghost (not in sheet)")
	BuilderPageTests._same(res, "event_unknown_loaded_complete", page.is_complete(), true)
	BuilderPageTests._same(res, "event_unknown_loaded_status", page.status_text(), "Event Ghost is not in Events.tsv")
	BuilderPageTests._same(res, "event_unknown_loaded_store", BuilderPageTests._stored_event(page), "event:Ghost |  | 30 | ")
	BuilderPageTests._same(res, "event_unknown_loaded_panel", "%s %s" % [page.event_panel.config_panel().visible,
		page.event_panel.config_panel().has_fields()], "true false")
	page.event_panel.pick_event(&"Battle")
	BuilderPageTests._same(res, "event_unknown_loaded_dropped",
		"%s %d" % [BuilderPageTests._keys(dropdown).has("unknown:Ghost"),
		BuilderPageTests._keys(dropdown).size()], "false %d" % (1 + EVENT_NAMES.size() + EventConfig.PLANNED.size()))


static func _case_event_bad_config_loaded(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "event:Chase", "chase=horse", 60, ""))
	BuilderPageTests._same(res, "event_bad_config_loaded", page.status_text(),
		_planned_text("Chase") + "\nEvent Config for Chase: chase must be foot or vehicle")
	BuilderPageTests._same(res, "event_bad_config_incomplete", page.is_complete(), false)
	BuilderPageTests._same(res, "event_bad_config_buttons",
		_pressed(page.event_panel.config_panel()), "chase=foot, chasing=mercs")
	BuilderPageTests._same(res, "event_bad_config_store", BuilderPageTests._stored_event(page),
		"event:Chase | chase=horse | 60 | ")
	var hits := TestFixtures.count_signal(page.changed)
	var foot: ToolBevelButton = page.event_panel.config_panel().button("chase", "foot")
	if foot != null:
		BuilderPageTests._click(foot)
	BuilderPageTests._same(res, "event_bad_config_shown_pick", "%s | %s | %d | %s" % [page.event_panel.config_text(),
		page.is_complete(), hits.count,
		page.status_text()], "chase=foot; chasing=mercs | true | 1 | " + _planned_text("Chase"))
	page.load_draft(BuilderPageTests._event_draft("event", "event:Chase", "chase=horse", 60, ""))
	hits.count = 0
	var vehicle: ToolBevelButton = page.event_panel.config_panel().button("chase", "vehicle")
	if vehicle != null:
		BuilderPageTests._click(vehicle)
	hits.stop()
	BuilderPageTests._same(res, "event_bad_config_fixed",
		"%s | %s | %d | %s" % [page.event_panel.config_text(), page.is_complete(),
		hits.count,
		page.status_text()], "chase=vehicle; chasing=mercs | true | 1 | " + _planned_text("Chase"))
	page.load_draft(BuilderPageTests._event_draft("event", "event:Fight Bandits", "bandits=1.3", 60, ""))
	var slider: ToolPixelSlider = page.event_panel.config_panel().slider("bandits")
	BuilderPageTests._same(res, "event_bad_config_slider", "%s | %s | %s" % [EventConfig.format_number(slider.value)
		if slider != null else "none", page.is_complete(),
		page.status_text().contains("Event Config for Fight Bandits: bandits must be 0.5 to 4 in steps of 0.5")],
		"1 | false | true")


static func _case_event_none(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "", "", 120, "hp -1"))
	page.event_panel.pick_event(&"Chase")
	var hits := TestFixtures.count_signal(page.changed)
	page.event_panel.pick_event(&"none")
	hits.stop()
	BuilderPageTests._same(res, "event_none",
		"%s | %s | %s" % [page.completion_text(), page.event_panel.config_text(), page.event_panel.event_text()],
		" |  | ")
	BuilderPageTests._same(res, "event_none_incomplete", page.is_complete(), false)
	BuilderPageTests._same(res, "event_none_panel", "%s %s" % [page.event_panel.config_panel().visible,
		page.event_panel.event_dropdown().button_text()],
		"false (none)")
	BuilderPageTests._same(res, "event_none_time", BuilderPageTests._stored_event(page), " |  | 120 | hp -1")
	BuilderPageTests._same(res, "event_none_emits", hits.count, 1)


static func _case_event_style_mismatch(res: Dictionary, page: CompletionPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	page.load_draft(BuilderPageTests._event_draft("check", "event:Battle", "", 90, "hp -2"))
	BuilderPageTests._same(res, "event_style_mismatch", BuilderPageTests._stored_event(page), " |  | 0 | ")
	BuilderPageTests._same(res, "event_style_mismatch_status", page.status_text(), "Completion cleared: Style is check")
	page.load_draft(BuilderPageTests._event_draft("timeline", "", "bandits=1", 30, "guild -1"))
	BuilderPageTests._same(res, "event_style_mismatch_timeline", "%s / %s" % [BuilderPageTests._stored_event(page),
		page.status_text()],
		" |  | 0 |  / Event Config, Time and Consequence cleared: Style is timeline")
	page.load_draft(BuilderPageTests._event_draft("check", "check:" + BuilderPageTests.POISON_VIAL, "bandits=1", 120, "hp -2"))
	BuilderPageTests._same(res, "event_style_mismatch_check_kept",
		"%s / %s / %s" % [BuilderPageTests._stored_event(page), page.is_complete(),
		page.status_text()], "check:Poison Vial |  | 0 |  / true / Event Config, Time and Consequence cleared: Style is check")
	page.load_draft(BuilderPageTests._event_draft("", "event:Chase", "chase=foot", 60, ""))
	BuilderPageTests._same(res, "event_style_mismatch_blank", "%s / %s" % [BuilderPageTests._stored_event(page),
		page.status_text().contains("Completion cleared: Style is blank")], " |  | 0 |  / true")
	hits.stop()
	BuilderPageTests._same(res, "event_style_mismatch_silent", hits.count, 0)


static func _case_event_check_untouched(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("check", "check:" + BuilderPageTests.POISON_VIAL, "", 120, ""))
	BuilderPageTests._same(res, "event_check_untouched", BuilderPageTests._stored_event(page), "check:Poison Vial |  | 120 | ")
	BuilderPageTests._same(res, "event_check_untouched_status", "%s '%s'" % [page.check_dropdown.selected, page.status_text()],
		"sheet:Poison Vial ''")


static func _case_event_notify(res: Dictionary, page: CompletionPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	var marks: Array[int] = []
	page.load_draft(BuilderPageTests._event_draft("event", "", "", 0, ""))
	marks.append(hits.count)
	page.event_panel.pick_event(&"Fight Bandits")
	marks.append(hits.count)
	var slider: ToolPixelSlider = page.event_panel.config_panel().slider("bandits")
	if slider != null:
		slider._apply(3.0)
	marks.append(hits.count)
	page.event_panel.pick_event(&"Chase")
	marks.append(hits.count)
	var vehicle: ToolBevelButton = page.event_panel.config_panel().button("chase", "vehicle")
	if vehicle != null:
		BuilderPageTests._click(vehicle)
	marks.append(hits.count)
	page.event_panel.duration().stepper._move(1)
	marks.append(hits.count)
	page.event_panel.steppers().stepper("ep")._move(-1)
	marks.append(hits.count)
	page.load_draft(BuilderPageTests._event_draft("event", "event:Chase", "chase=vehicle", 60, "ep -1"))
	marks.append(hits.count)
	hits.stop()
	TestFixtures.check(res, "event_notify", BuilderPageTests._steps(marks) == "0 1 1 1 1 1 1 0",
		"steps %s" % BuilderPageTests._steps(marks))


#Time the Time row cannot show (1441 is 11 x 131 minutes) is kept with a status line until the row changes.
static func _case_event_time_unshown(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "event:Battle", "", 1441, ""))
	BuilderPageTests._same(res, "event_time_unshown", "%s | %s | %s | %s" % [BuilderPageTests._stored_event(page),
		BuilderPageTests._duration_text(page.event_panel.duration()),
		page.is_complete(), page.status_text()], "event:Battle |  | 1441 |  | 999 minutes | true | "
		+ "Time 1441 minutes cannot be shown in the Time row; it is kept until the row changes")
	var hits := TestFixtures.count_signal(page.changed)
	page.event_panel.duration().stepper._move(-1)
	hits.stop()
	BuilderPageTests._same(res, "event_time_unshown_moved", "%d | %d | '%s'" % [page.event_panel.time_minutes(), hits.count,
		page.status_text()],
		"998 | 1 | ''")


#A Consequence the steppers cannot show is kept with a status line and leaves the page incomplete until a stepper moves.
static func _case_event_consequence_bad(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "event:Battle", "", 60, "hp 2"))
	BuilderPageTests._same(res, "event_consequence_bad", "%s | %s | %s" % [BuilderPageTests._stored_event(page),
		page.is_complete(), page.status_text()],
		"event:Battle |  | 60 | hp 2 | false | Consequence: bad token hp 2; the cell is kept until a stepper changes")
	page.load_draft(BuilderPageTests._event_draft("event", "event:Battle", "", 60, "guild -1, hp -10"))
	BuilderPageTests._same(res, "event_consequence_bad_clamped",
		"%s | %s" % [CheckSheet.format_consequence(page.event_panel.steppers().values()),
		page.status_text()], "hp -9, guild -1 | Consequence: bad token hp -10; the cell is kept until a stepper changes")
	var hits := TestFixtures.count_signal(page.changed)
	page.event_panel.steppers().stepper("hp")._move(1)
	hits.stop()
	BuilderPageTests._same(res, "event_consequence_bad_moved", "%s | %s | %d | '%s'" % [page.event_panel.consequence_text(),
		page.is_complete(),
		hits.count, page.status_text()], "hp -8, guild -1 | true | 1 | ''")


#Under Style event a completion other than event:<name> is named in the status; inner spaces load as the plain name.
static func _case_event_completion_text(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "Event:Battle", "", 60, ""))
	BuilderPageTests._same(res, "event_completion_expected", "%s | %s | %s" % [page.event_panel.event_dropdown().selected,
		page.is_complete(),
		page.status_text()], "none | false | Completion: expected event:<name> under Style event, got Event:Battle")
	page.load_draft(BuilderPageTests._event_draft("event", "event:  Battle", "", 60, ""))
	BuilderPageTests._same(res, "event_completion_spaces", "%s | %s | '%s'" % [BuilderPageTests._stored_event(page),
		page.event_panel.event_text(),
		page.status_text()], "event:Battle |  | 60 |  | Battle | ''")


#An Events.tsv row named unknown:Bar keeps its plain key: one option, complete, no status line; the copy is put back.
static func _case_event_sheet_unknown_name(res: Dictionary, page: CompletionPage) -> void:
	var event_name: String = "unknown:Bar"
	var path: String = ContractBuilderData.events_path
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var error: String = "the copy is empty" if bytes.is_empty() else _append_event(event_name)
	if error != "":
		TestFixtures.check(res, "event_sheet_unknown_name", false, "cannot append %s: %s" % [event_name, error])
		return
	page.load_draft(BuilderPageTests._event_draft("event", "event:" + event_name, "", 60, ""))
	var dropdown: ToolOptionDropdown = page.event_panel.event_dropdown()
	var got: String = "%s | %d | %s | '%s'" % [dropdown.selected, BuilderPageTests._keys(dropdown).count(event_name),
		page.is_complete(), page.status_text()]
	var restored: bool = SheetFixtures.store_bytes(path, bytes)
	page.load_draft(BuilderPageTests._event_draft("event", "", "", 0, ""))
	BuilderPageTests._same(res, "event_sheet_unknown_name", got, "unknown:Bar | 1 | true | ''")
	BuilderPageTests._same(res, "event_sheet_unknown_restored", "%s %s" % [restored,
		ContractBuilderData.event_names().has(event_name)], "true false")


#Appends a Primary row named event_name to the scratch Events.tsv copy; returns why it could not, else "".
static func _append_event(event_name: String) -> String:
	var path: String = ContractBuilderData.events_path
	if not path.begins_with(BuilderPageTests.SCRATCH_DIR):
		return "events_path %s is not a scratch copy" % path
	var table: Dictionary = TsvRowWriter.read_table(path)
	if not bool(table["ok"]):
		return String(table["error"])
	var lines: PackedStringArray = table["lines"]
	var cells: Array[String] = []
	for title: String in lines[0].split(TsvRowWriter.TAB):
		if title.strip_edges() == ContractBuilderData.EVENTS_NAME_COLUMN:
			cells.append(event_name)
		elif title.strip_edges() == ContractBuilderData.EVENTS_TYPE_COLUMN:
			cells.append(ContractBuilderData.EVENTS_PRIMARY_TYPE)
		else:
			cells.append("")
	if not cells.has(event_name) or not cells.has(ContractBuilderData.EVENTS_PRIMARY_TYPE):
		return "no %s or %s column" % [ContractBuilderData.EVENTS_NAME_COLUMN, ContractBuilderData.EVENTS_TYPE_COLUMN]
	return String(TsvRowWriter.append_row(path, cells).get("error", ""))


#Completion, Event Config, Time and Consequence as the page holds them.
static func _cells(page: CompletionPage) -> String:
	return "%s | %s | %d | %s" % [page.completion_text(), page.event_panel.config_text(), page.event_panel.time_minutes(),
		page.event_panel.consequence_text()]


#The pressed option of every choice row, "key=option" in the event's key order.
static func _pressed(panel: EventConfigPanel) -> String:
	var out: Array[String] = []
	for field: Dictionary in EventConfig.fields(panel.event_name()):
		for option: String in field["options"]:
			var radio: ToolBevelButton = panel.button(String(field["key"]), option)
			if radio != null and radio.button_pressed:
				out.append("%s=%s" % [String(field["key"]), option])
	return ", ".join(out)


static func _planned_text(event: String) -> String:
	return EventCompletionPanel.PLANNED_TEXT % event


#The real setters through a Build press on the fixture copies; a second press keeps each list's sort mode.
static func _case_check_builder_lists(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	page.press_build()
	var builder: CheckBuilder = page.builder()
	var knowledges: PercentPickList = builder.knowledge_list
	var tools: PercentPickList = builder.tool_list
	var circumstances: PercentPickList = builder.circumstance_list
	var none: Array[String] = []
	for each: PercentPickList in [knowledges, tools, circumstances]:
		each.set_hidden(none, none)
		each.set_sort(PercentPickList.SORT_NAME)
	var bad: Array[String] = []
	var keys: Array[String] = knowledges.display_keys()
	BuilderPageTests._expect(bad, "rows", keys.size(), 121)
	BuilderPageTests._expect(bad, "first", BuilderPageTests._keys_text(keys.slice(0, 3)), "Aerdis,Aerial,Aeromancy")
	BuilderPageTests._expect(bad, "last", keys.back() if not keys.is_empty() else "", "Zukei")
	knowledges.set_sort(PercentPickList.SORT_CATEGORY)
	keys = knowledges.display_keys()
	BuilderPageTests._expect(bad, "category first", keys[0] if not keys.is_empty() else "", "Aeromancy")
	var location: Array[String] = ["Location"]
	knowledges.set_hidden(location, none)
	BuilderPageTests._expect(bad, "Location hidden", knowledges.display_keys().size(), 95)
	knowledges.set_hidden(none, none)
	BuilderPageTests._verdict(res, "check_builder_knowledges", bad)
	bad = []
	keys = tools.display_keys()
	BuilderPageTests._expect(bad, "rows", keys.size(), 72)
	BuilderPageTests._expect(bad, "name first", keys[0] if not keys.is_empty() else "", "Air Vehicles")
	tools.set_sort(PercentPickList.SORT_RARITY)
	keys = tools.display_keys()
	BuilderPageTests._expect(bad, "rarity first", keys[0] if not keys.is_empty() else "", "Armorer's")
	BuilderPageTests._verdict(res, "check_builder_tools", bad)
	bad = []
	for attribute: String in ContractBuilderData.CORE_STATS_FALLBACK:
		var row: ToolFilterCheckRow = builder.attribute_row(attribute)
		if row != null:
			row.button_pressed = attribute == "Cognition"
	circumstances.set_sort(PercentPickList.SORT_RARITY)
	keys = circumstances.display_keys()
	BuilderPageTests._expect(bad, "rows", keys.size(), 6)
	BuilderPageTests._expect(bad, "first", keys[0] if not keys.is_empty() else "", "Spellcast (Cognition)")
	BuilderPageTests._expect(bad, "last", keys.back() if not keys.is_empty() else "", "Notice (Cognition)")
	BuilderPageTests._expect(bad, "sort option", BuilderPageTests._option_labels(circumstances.sort_dropdown)[1], "Sort: Stat")
	BuilderPageTests._expect(bad, "sections", BuilderPageTests._keys_text(circumstances.hide_menu.section_keys()), "rarity")
	BuilderPageTests._expect(bad, "dot", circumstances.dot_color_for("Notice (Cognition)"),
		PercentPickList.rarity_color("Rare"))
	BuilderPageTests._expect(bad, "stat block", circumstances.block_for("Notice (Cognition)").color,
		PercentPickList.category_color("Cognition"))
	BuilderPageTests._expect(bad, "tip", circumstances.check_for("Notice (Cognition)").tooltip_text, "Notice (Cognition)\nRare")
	BuilderPageTests._verdict(res, "check_builder_circumstances", bad)
	bad = []
	var named: Array[Dictionary] = ContractBuilderData.knowledge_rows()
	named.append_array(ContractBuilderData.tool_rows())
	for row: Dictionary in named:
		if not PercentPickList.CATEGORY_COLORS.has(String(row.get("category", "")).strip_edges().to_lower()):
			bad.append("no color for category '%s' (%s)" % [String(row.get("category", "")), String(row.get("name", ""))])
	for row: Dictionary in ContractBuilderData.circumstance_rows():
		if not PercentPickList.CATEGORY_COLORS.has(String(row.get("stat", "")).strip_edges().to_lower()):
			bad.append("no color for stat '%s'" % String(row.get("stat", "")))
	for each: PercentPickList in [knowledges, tools]:
		for key: String in each.display_keys():
			if each.block_for(key).color == PercentPickList.FALLBACK_COLOR or not each.check_for(key).has_dot():
				bad.append("marks of " + key)
	BuilderPageTests._expect(bad, "rows marked", knowledges.display_keys().size() + tools.display_keys().size(), 193)
	BuilderPageTests._verdict(res, "check_builder_marks", bad)
	bad = []
	builder.press_cancel()
	page.press_build()
	builder = page.builder()
	BuilderPageTests._expect(bad, "knowledge mode", builder.knowledge_list.sort_mode(), PercentPickList.SORT_CATEGORY)
	BuilderPageTests._expect(bad, "tool mode", builder.tool_list.sort_mode(), PercentPickList.SORT_RARITY)
	BuilderPageTests._expect(bad, "circumstance mode", builder.circumstance_list.sort_mode(), PercentPickList.SORT_RARITY)
	keys = builder.knowledge_list.display_keys()
	BuilderPageTests._expect(bad, "knowledge order", keys[0] if not keys.is_empty() else "", "Aeromancy")
	BuilderPageTests._verdict(res, "check_builder_rebuild", bad)
	for each: PercentPickList in [builder.knowledge_list, builder.tool_list, builder.circumstance_list]:
		each.set_sort(PercentPickList.SORT_NAME)
	BuilderPageTests._close_builder(builder)
