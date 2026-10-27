class_name ShellCases

#BuilderPageTests shell: the ContractBuilder scene gates Next on pages 2, 4 and 5 and walks on to the review.

const BUILDER_SCENE: String = "res://Scenes/Tools/ContractBuilder.tscn"


#The shell scene in the host: page 1 filled through the draft, Next on page 2 waits for a Primary Location, on page 4
#for a check pick and on page 5 for a description; after the review, page 4 under the event Style waits for an event pick.
#A draft already in DRAFT_PATH is put back afterwards.
static func run(res: Dictionary, host: Control) -> void:
	var had_draft: bool = FileAccess.file_exists(ContractBuilder.DRAFT_PATH)
	var saved: PackedByteArray = FileAccess.get_file_as_bytes(ContractBuilder.DRAFT_PATH) if had_draft else PackedByteArray()
	if had_draft:
		DirAccess.remove_absolute(ContractBuilder.DRAFT_PATH)
	var scene: PackedScene = load(BUILDER_SCENE) as PackedScene
	var node: Node = scene.instantiate() if scene != null else null
	var shell: ContractBuilder = node as ContractBuilder
	if shell == null:
		TestFixtures.check(res, "shell_scene", false, "cannot instance %s as ContractBuilder" % BUILDER_SCENE)
		if node != null:
			node.free()
	else:
		shell.hosted = true
		shell.rebuild_on_confirm = false
		host.add_child(shell)
		await TestFixtures.frames(host)
		await _shell_checks(res, shell)
		_shell_tab_checks(res, shell)
		shell.queue_free()
		await host.get_tree().process_frame
	if FileAccess.file_exists(ContractBuilder.DRAFT_PATH):
		DirAccess.remove_absolute(ContractBuilder.DRAFT_PATH)
	if had_draft and not SheetFixtures.store_bytes(ContractBuilder.DRAFT_PATH, saved):
		TestFixtures.check(res, "shell_draft_restore", false, "cannot put back %s" % ContractBuilder.DRAFT_PATH)


static func _shell_checks(res: Dictionary, shell: ContractBuilder) -> void:
	var filled: ContractDraft = ContractDraft.new()
	filled.contract_name = "Lamp Run"
	filled.contract_type = BuilderPageTests.TEMPLATE_TYPE
	filled.issuer_type = "person"
	filled.issuer = String(BuilderPageTests.PERSON_PICK)
	filled.style = "check"
	shell.draft.from_dict(filled.to_dict())
	shell.show_page(0)
	var first: bool = shell.pages[0].is_complete()
	shell.show_page(1)
	var next: BevelButton = shell.get_node_or_null("Margin/Column/BottomBar/Next") as BevelButton
	var location: LocationPage = shell.pages[1] as LocationPage
	if next == null or location == null:
		TestFixtures.check(res, "shell_next_gate", false, "Next found %s, page 2 a LocationPage %s" % [next != null,
			location != null])
		return
	var gated: bool = next.disabled
	location.select_all.pressed.emit()
	var stored: int = shell.draft.possible_locations.size()
	TestFixtures.check(res, "shell_next_gate", first and gated and not next.disabled and stored == BuilderPageTests.PLACE_COUNT,
		"page 1 complete %s; Next disabled %s, then %s after Select all; %d stored" % [first, gated, next.disabled,
			stored])
	shell.go_next()
	TestFixtures.check(res, "shell_go_next", shell.index == 2, "index %d" % shell.index)
	var target: TargetPage = shell.pages[2] as TargetPage if shell.pages.size() > 2 else null
	TestFixtures.check(res, "shell_target_page", target != null and target.visible, "a TargetPage %s, visible %s" % [
		target != null, target != null and target.visible])
	if target == null:
		return
	TestFixtures.check(res, "shell_target_next", not next.disabled, "Next disabled %s on a blank target" % next.disabled)
	target.radio_npc.button_pressed = true
	shell.go_next()
	var completion: CompletionPage = shell.pages[3] as CompletionPage if shell.pages.size() > 3 else null
	var panel_shown: bool = completion != null and completion.check_panel.visible
	TestFixtures.check(res, "shell_completion_page", shell.index == 3 and panel_shown and next.disabled,
		"index %d, a CompletionPage %s, check panel %s, Next disabled %s" % [shell.index, completion != null,
			panel_shown, next.disabled])
	if completion == null:
		return
	completion.pick(BuilderPageTests._sheet_key(BuilderPageTests.POISON_VIAL))
	var picked: bool = shell.draft.completion == "check:" + BuilderPageTests.POISON_VIAL
	TestFixtures.check(res, "shell_completion_next", picked and not next.disabled,
		"Next disabled %s, completion '%s'" % [next.disabled, shell.draft.completion])
	shell.go_next()
	var description: DescriptionPage = shell.pages[4] as DescriptionPage if shell.pages.size() > 4 else null
	TestFixtures.check(res, "shell_description_gate", shell.index == 4 and next.disabled and description != null,
		"index %d, Next disabled %s, a DescriptionPage %s" % [shell.index, next.disabled, description != null])
	if description == null:
		return
	BuilderPageTests._type_text(description.entry_edits[0], "Lamp text")
	await TestFixtures.frames(shell)
	TestFixtures.check(res, "shell_description_next", not next.disabled, "Next disabled %s, stored %s" % [
		next.disabled, str(shell.draft.descriptions)])
	shell.go_next()
	var review: String = ReviewPage.review_text(shell.draft)
	TestFixtures.check(res, "shell_review_description", shell.index == 5 and review.contains("Description: Lamp text")
		and review.contains("Target: "), "index %d, Description line %s, Target line %s" % [shell.index,
			review.contains("Description: Lamp text"), review.contains("Target: ")])
	shell.draft.style = "event"
	shell.draft.completion = ""
	shell.show_page(3)
	var event_shown: bool = completion.event_panel.visible
	TestFixtures.check(res, "shell_completion_event", shell.index == 3 and event_shown and next.disabled,
		"index %d, event panel %s, Next disabled %s" % [shell.index, event_shown, next.disabled])
	completion.event_panel.pick_event(&"Battle")
	var event_cell: String = "%s, %d" % [shell.draft.completion, shell.draft.time]
	TestFixtures.check(res, "shell_completion_event_next", not next.disabled and event_cell == "event:Battle, 60",
		"Next disabled %s, completion and time '%s'" % [next.disabled, event_cell])


#Runs on the draft _shell_checks leaves (pages 1 to 5 complete); a blank check Completion makes page 4 the first incomplete.
static func _shell_tab_checks(res: Dictionary, shell: ContractBuilder) -> void:
	var tabs: TabStrip = shell.get_node_or_null("Margin/Column/Tabs") as TabStrip
	if tabs == null:
		TestFixtures.check(res, "shell_tab_back", false, "no TabStrip")
		return
	var full: Dictionary = shell.draft.to_dict()
	shell.show_page(2)
	_press_tab(tabs, &"overview")
	BuilderPageTests._same(res, "shell_tab_back", "%d | %d | %s" % [shell.index, shell.draft.possible_locations.size(),
		shell.draft.target == String(full.get("target", ""))], "0 | %d | true" % BuilderPageTests.PLACE_COUNT)
	var open: Dictionary = full.duplicate(true)
	open["style"] = "check"
	open["completion"] = ""
	shell.draft.from_dict(open)
	shell.show_page(0)
	var locks: Array[String] = []
	for key: StringName in ContractBuilder.PAGE_KEYS:
		locks.append(str(tabs.button(key).locked))
	BuilderPageTests._same(res, "shell_tab_locks", " ".join(locks), "false false false false true true")
	_press_tab(tabs, &"description")
	var refused_late: int = shell.index
	_press_tab(tabs, &"completion")
	BuilderPageTests._same(res, "shell_tab_forward", "%d %d" % [refused_late, shell.index], "0 3")
	shell.draft.from_dict({})
	shell.show_page(0)
	_press_tab(tabs, &"completion")
	BuilderPageTests._same(res, "shell_tab_forward_refused", shell.index, 0)
	shell.clear_draft()


static func _press_tab(tabs: TabStrip, key: StringName) -> void:
	tabs.button(key).tab_pressed.emit(tabs.index_of(key))
