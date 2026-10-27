class_name BuilderPageTests

#Contract builder page 1, OverviewPage, hosted in the scene tree: the widgets, the name and level filters, the type
#suggestions and template copy, the issuer lists, the Load existing pick, completeness and the draft round trip.
#Page 2, LocationPage, in the same host: the row lists, the buttons, unknown rows, the shares and the row sync.
#Pages 3 and 5, TargetPage and DescriptionPage: the source panels and the Target cell, the entries and the tags.
#Page 4, CompletionPage: the Style panels, the check pick, the CheckBuilder modal and its widgets, the event pick,
#the Event Config panel, Time and Consequence; then the shell scene gates Next on pages 2, 4 and 5, walks on to the
#review and gates page 4 again under the event Style.
#_hosted_cases runs the case scripts in order: OverviewPageCases through ShellCases.
#The pages read user:// copies of the fourteen fixture sheets (SheetFixtures); tsv_guard checks the res:// sheets kept
#their bytes, fixture_integrity and fixture_untouched check the fixtures.
#Run: godot --headless --path . -- --builder-page-tests

const SCRATCH_DIR: String = "user://builder_page_tests"
const HOST_SIZE: Vector2 = Vector2(1280.0, 720.0)
#Fixture Locations.tsv: 11 nations, 11 settlements and 3 hosting sea Areas.
const PLACE_COUNT: int = 25
const PERSON_PICK: StringName = &"Noble"
const TEMPLATE_TYPE: String = "Rescue"
const NATION_COUNT: int = 11
const POISON_VIAL: String = "Poison Vial"
const POISON_ROW: Array[String] = ["Poison Vial", "Dexterity, Wile", "", "", "", "", "1", "60", "No", "", "", ""]
const BUILT_NAME: String = "Trial of Wit"
const CLEVER: String = "Clever (Cognition)"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var sums: Dictionary = SheetFixtures.sheet_sums()
	SheetFixtures.fixture_check(res, "fixture_integrity")
	var reason: String = SheetFixtures.copy_to_scratch(SCRATCH_DIR)
	if reason == "":
		await _hosted_cases(res)
	else:
		TestFixtures.check(res, "scratch_setup", false, reason)
	ContractBuilderData.reset_paths()
	SheetFixtures.tsv_guard(res, sums)
	SheetFixtures.fixture_check(res, "fixture_untouched")
	return TestFixtures.summarize(res, "BUILDER PAGE")


static func _hosted_cases(res: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	#run() starts inside the main scene's _ready, where the root refuses add_child until a frame passes.
	await tree.process_frame
	var host: Control = Control.new()
	host.name = "BuilderPageHost"
	host.size = HOST_SIZE
	tree.root.add_child(host)
	if not host.is_inside_tree():
		TestFixtures.check(res, "host_tree", false, "the root did not take the host")
		host.free()
		return
	await OverviewPageCases.run(res, host)
	await LocationPageCases.run(res, host)
	await TargetPageCases.run(res, host)
	await DescriptionPageCases.run(res, host)
	await CompletionPageCases.run(res, host)
	BuilderWidgetCases.run(res, host)
	await ShellCases.run(res, host)
	host.queue_free()
	await tree.process_frame


#Fills host with page and lets it lay out.
static func _mount(host: Control, page: Control) -> void:
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(page)
	await TestFixtures.frames(host)


#The keys whose page property is still null.
static func _missing_widgets(page: Control, keys: Array[String]) -> Array[String]:
	var missing: Array[String] = []
	for key: String in keys:
		if page.get(key) == null:
			missing.append(key)
	return missing


#False, with a failed check under label, when checks_path is not a scratch copy.
static func _checks_scratch(res: Dictionary, label: String) -> bool:
	var path: String = ContractBuilderData.checks_path
	if path.begins_with(SCRATCH_DIR):
		return true
	TestFixtures.check(res, label, false, "checks_path %s is not a scratch copy" % path)
	return false


static func _tl_row_names(rows: Array) -> String:
	var out: Array[String] = []
	for row: Variant in rows:
		out.append(String((row as Array)[CheckSheet.NAME]))
	return ", ".join(out)


static func _completion_draft(style: String, completion: String, row: Array[String]) -> ContractDraft:
	var draft: ContractDraft = ContractDraft.new()
	draft.style = style
	draft.completion = completion
	draft.check_row.assign(row)
	return draft


static func _event_draft(style: String, completion: String, config: String, minutes: int,
		consequence: String) -> ContractDraft:
	var draft: ContractDraft = _completion_draft(style, completion, [])
	draft.event_config = config
	draft.time = minutes
	draft.consequence = consequence
	return draft


#The same four cells as store_draft writes them into a draft that held other values.
static func _stored_event(page: CompletionPage) -> String:
	var out: ContractDraft = _event_draft("event", "stale", "stale", -5, "stale")
	page.store_draft(out)
	return "%s | %s | %d | %s" % [out.completion, out.event_config, out.time, out.consequence]


#A click as the engine sends it: toggled(true) again on the pressed radio, else the group swap; then pressed.
static func _click(radio: BaseButton) -> void:
	if radio.button_pressed:
		radio.toggled.emit(true)
	else:
		radio.button_pressed = true
	radio.pressed.emit()


static func _same(res: Dictionary, label: String, got: Variant, want: Variant) -> void:
	var passed: bool = typeof(got) == typeof(want) and got == want
	TestFixtures.check(res, label, passed, "'%s'" % str(got) if passed else "'%s' not '%s'" % [str(got), str(want)])


#Fills the trial check through the widgets the user moves.
static func _fill_trial(builder: CheckBuilder) -> void:
	_type_into(builder.name_edit, BUILT_NAME)
	var cognition: ToolFilterCheckRow = builder.attribute_row("Cognition")
	if cognition != null:
		cognition.button_pressed = true
	var clever: ToolFilterCheckRow = builder.circumstance_list.check_for(CLEVER)
	if clever != null:
		clever.button_pressed = true
		builder.circumstance_list.slider_for(CLEVER)._apply(10.0)
	var mage: ToolPixelSlider = builder.tradition_slider("Mage")
	if mage != null:
		mage._apply(15.0)
	builder.multiplier_slider._apply(1.5)
	builder.duration.stepper._move(1)
	builder.opposed_dropdown.select(StringName(CheckSheet.MODE_SAME), true)
	builder.consequences.stepper("hp")._move(-2)


static func _close_builder(builder: CheckBuilder) -> void:
	if builder != null and builder.visible:
		builder.press_cancel()


static func _sheet_key(check_name: String) -> StringName:
	return StringName(CompletionPage.SHEET_PREFIX + check_name)


static func _option_labels(dropdown: OptionDropdown) -> Array[String]:
	var out: Array[String] = []
	for opt: Dictionary in dropdown.options:
		out.append(String(opt.get("label", "")))
	return out


static func _duration_text(duration: ToolDuration) -> String:
	return "%d %s" % [duration.value(), duration.unit()]


static func _keys_text(keys: Array[String]) -> String:
	return ",".join(keys)


#LineEdit.text does not emit text_changed, so a typed edit sets the text and the caret and then emits it.
static func _type_into(edit: LineEdit, text: String) -> void:
	edit.text = text
	edit.caret_column = text.length()
	edit.text_changed.emit(text)


static func _submit(edit: LineEdit, text: String) -> void:
	edit.text = text
	edit.caret_column = text.length()
	edit.text_submitted.emit(text)


static func _keys(dropdown: OptionDropdown) -> Array[String]:
	var out: Array[String] = []
	for opt: Dictionary in dropdown.options:
		out.append(String(opt.get("key", &"")))
	return out


#The keys whose values differ between two ContractDraft.to_dict() results, each with both values.
static func _diff(before: Dictionary, after: Dictionary, keys: Array) -> Array[String]:
	var out: Array[String] = []
	for key: Variant in keys:
		var was: Variant = before.get(key)
		var now: Variant = after.get(key)
		if typeof(was) != typeof(now) or was != now:
			out.append("%s %s vs %s" % [str(key), str(was), str(now)])
	return out


#TextEdit.text set from code emits no text_changed; select_all and insert_text_at_caret emit it one frame later.
static func _type_text(edit: TextEdit, text: String) -> void:
	edit.select_all()
	edit.insert_text_at_caret(text)


static func _texts(buttons: Array[BevelButton]) -> Array[String]:
	var out: Array[String] = []
	for button: BevelButton in buttons:
		out.append(button.text)
	return out


#The changed count each step added, from the running count taken after every step.
static func _steps(marks: Array[int]) -> String:
	var out: Array[String] = []
	var last: int = 0
	for mark: int in marks:
		out.append(str(mark - last))
		last = mark
	return " ".join(out)


static func _expect(bad: Array[String], label: String, got: Variant, want: Variant) -> void:
	if typeof(got) != typeof(want) or got != want:
		bad.append("%s '%s' not '%s'" % [label, str(got), str(want)])


static func _verdict(res: Dictionary, label: String, bad: Array[String]) -> void:
	TestFixtures.check(res, label, bad.is_empty(), "; ".join(bad) if not bad.is_empty() else "all as expected")
