class_name MonsterBuilderTests

#MonsterDraft, MonsterBuilderData checks, MonsterRowWriter on a scratch Monsters.tsv and the MonsterBuilder pages.
#Run: godot --headless --path . -- --monster-builder-tests

const SUITE: String = "MONSTER BUILDER"
const SCRATCH: String = "user://monster_builder_tests/Monsters.tsv"
const NEW_NAME: String = "Test Gnawer"
const RENAMED: String = "Test Gnawer Elder"
const LOST_NAME: String = "Test Lost"
const BAD_TYPE: String = "Undaed"
const FORM_NAME: String = "Test Shifter"
const FORM_PARTNER: String = "Test Shifter Beast"
#Page title -> the Monsters.tsv columns that page stores.
const PAGE_COLUMNS: Dictionary = {
	"Details": ["Name", "Types", "Level Min", "Level Max", "Description", "Traits", "Art", "Habitat", "Pack Min",
		"Pack Max"],
	"Stats": ["CGN", "DEX", "VGR", "WIL", "Level Dice"],
	"Movement and Size": ["Walk", "Swim", "Fly", "Climb", "Burrow", "Size", "Sleep", "States"],
	"Defenses": ["Immunities", "Susceptibilities", "Protections"],
	"Actions": ["Actions", "Form", "Elemental", "Esoteric", "pool"],
	"Bonuses": ["Bonuses", "Circumstances"],
	"Review": [],
}


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var live_sum: String = FileAccess.get_md5(MonsterSheet.PATH)
	var had_draft: bool = FileAccess.file_exists(MonsterDraft.FILE_PATH)
	var saved_draft: PackedByteArray = FileAccess.get_file_as_bytes(MonsterDraft.FILE_PATH) if had_draft \
		else PackedByteArray()
	_case_page_columns(res)
	_case_size_band(res)
	_case_preview_lines(res)
	if _make_scratch(res):
		_case_draft(res)
		_case_validation(res)
		_case_row_write(res)
		#run() starts inside the main scene's _ready, where the root refuses add_child until a frame passes.
		await (Engine.get_main_loop() as SceneTree).process_frame
		_case_pages(res)
		_case_shell(res)
	MonsterBuilderData.reset_paths()
	MonsterSheet.reset()
	if FileAccess.file_exists(MonsterDraft.FILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MonsterDraft.FILE_PATH))
	if had_draft:
		TestFixtures.check(res, "draft_put_back", SheetFixtures.store_bytes(MonsterDraft.FILE_PATH, saved_draft),
			MonsterDraft.FILE_PATH)
	TestFixtures.check(res, "monsters_tsv_untouched", FileAccess.get_md5(MonsterSheet.PATH) == live_sum, MonsterSheet.PATH)
	return TestFixtures.summarize(res, SUITE)


#Every sheet column sits on exactly one page.
static func _case_page_columns(res: Dictionary) -> void:
	var placed: Array[String] = []
	for page_title: String in PAGE_COLUMNS:
		for column: String in PAGE_COLUMNS[page_title]:
			placed.append(column)
	var missing: Array[String] = MonsterSheet.COLUMNS.filter(func(column: String) -> bool: return placed.count(column) != 1)
	TestFixtures.check(res, "page_columns_cover_the_sheet", missing.is_empty() and placed.size() == MonsterSheet.COLUMNS.size(),
		", ".join(missing))


static func _make_scratch(res: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH.get_base_dir()))
	var header: String = "\t".join(MonsterSheet.COLUMNS) + "\n"
	var made: bool = SheetFixtures.store_bytes(SCRATCH, header.to_utf8_buffer())
	TestFixtures.check(res, "scratch_setup", made, SCRATCH)
	if made:
		MonsterBuilderData.monsters_path = SCRATCH
	return made


#A draft every sheet check accepts, built from the first option of each list.
static func _good_draft() -> MonsterDraft:
	var draft: MonsterDraft = MonsterDraft.new()
	draft.monster_name = NEW_NAME
	draft.types = [MonsterBuilderData.creature_types()[0]]
	draft.level_min = 2
	draft.level_max = 9
	draft.description = "Gnaws through doors."
	draft.weights = {"CGN": 0, "DEX": 2, "VGR": 2, "WIL": 1}
	draft.size = 8
	draft.movement = {"Walk": true, "Swim": false, "Fly": false, "Climb": true, "Burrow": false}
	var resist: Array[Dictionary] = MonsterBuilderData.resist_options()
	draft.immunities = [String(resist[0]["key"])]
	draft.protections = [String(resist[resist.size() - 1]["key"])]
	draft.bonuses = ["stat:%s:+2" % MonsterBuilderData.stat_keys()[0]]
	draft.actions = [String(MonsterBuilderData.action_options()[0]["key"])]
	draft.sleep = "nocturnal"
	draft.circumstances = [ConstCircumstances.NOTICE_COGNITION]
	return draft


static func _case_draft(res: Dictionary) -> void:
	var draft: MonsterDraft = _good_draft()
	draft.page = 3
	var copy: MonsterDraft = MonsterDraft.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(draft.to_dict())))
	TestFixtures.check(res, "draft_dict_round_trip", copy.cells() == draft.cells() and copy.page == 3,
		JSON.stringify(copy.cells()))
	TestFixtures.check(res, "draft_weight_total", draft.weight_total() == 5, str(draft.weight_total()))
	var cells_copy: MonsterDraft = MonsterDraft.new()
	cells_copy.from_cells(draft.cells())
	TestFixtures.check(res, "draft_cells_round_trip", cells_copy.cells() == draft.cells()
		and cells_copy.source_name == NEW_NAME, JSON.stringify(cells_copy.cells()))
	var blank: MonsterDraft = MonsterDraft.new()
	TestFixtures.check(res, "draft_defaults", blank.size == MonsterDraft.DEFAULT_SIZE and bool(blank.movement["Walk"])
		and blank.level_min == -1 and String(blank.cells()["Level Min"]) == "", JSON.stringify(blank.cells()))
	var bad_cells: Dictionary = _good_draft().cells()
	bad_cells.merge({"Size": "45", "CGN": "abc", "Walk": "maybe"}, true)
	var noted: MonsterDraft = MonsterDraft.new()
	noted.from_cells(bad_cells)
	var notes: Array[String] = noted.open_load_notes()
	var listed: Array[String] = MonsterBuilderData.problems(noted)
	TestFixtures.check(res, "draft_load_notes", notes.size() == 3 and noted.size == MonsterRowParser.SIZE_MAX
		and listed.slice(0, 3) == notes and notes.any(func(line: String) -> bool: return line.begins_with("Size: '45'")),
		"; ".join(listed))
	noted.size = 20
	TestFixtures.check(res, "draft_load_note_drops_on_change", noted.open_load_notes().size() == 2,
		"; ".join(noted.open_load_notes()))
	var kept_notes: MonsterDraft = MonsterDraft.new()
	kept_notes.from_dict(JSON.parse_string(JSON.stringify(noted.to_dict())))
	TestFixtures.check(res, "draft_load_notes_saved", kept_notes.open_load_notes() == noted.open_load_notes(), "")
	var odd_cells: Dictionary = _good_draft().cells()
	odd_cells.merge({"Sleep": "dusk", "Circumstances": "notice (cognition), Smell (Nose)"}, true)
	var odd: MonsterDraft = MonsterDraft.new()
	odd.from_cells(odd_cells)
	var odd_notes: Array[String] = odd.open_load_notes()
	TestFixtures.check(res, "draft_sleep_and_circumstance_notes", odd.sleep == "none"
		and odd.circumstances == [ConstCircumstances.NOTICE_COGNITION] and odd_notes.size() == 2
		and odd_notes[0].begins_with("Sleep: 'dusk'") and odd_notes[1].begins_with("Circumstances: 'Smell (Nose)'"),
		"; ".join(odd_notes))
	var cased: MonsterDraft = MonsterDraft.new()
	cased.from_cells({"Name": NEW_NAME, "Sleep": " Diurnal "})
	TestFixtures.check(res, "draft_sleep_any_case", cased.sleep == "diurnal" and String(cased.cells()["Sleep"]) == "diurnal"
		and MonsterDraft.new().sleep == "none", cased.sleep)
	draft.clear()
	TestFixtures.check(res, "draft_clear", draft.monster_name == "" and draft.types.is_empty() and draft.page == 0, "")


static func _case_validation(res: Dictionary) -> void:
	var good: Array[String] = MonsterBuilderData.problems(_good_draft())
	TestFixtures.check(res, "valid_draft_passes", good.is_empty(), "; ".join(good))
	var blank: Array[String] = MonsterBuilderData.problems(MonsterDraft.new())
	TestFixtures.check(res, "blank_draft_refused", not blank.is_empty(), "")
	var heavy: MonsterDraft = _good_draft()
	heavy.weights = {"CGN": 4, "DEX": 2, "VGR": 0, "WIL": 0}
	TestFixtures.check(res, "weight_total_refused", MonsterBuilderData.problems(heavy).any(
		func(line: String) -> bool: return line.contains("total")), "; ".join(MonsterBuilderData.problems(heavy)))
	var levels: MonsterDraft = _good_draft()
	levels.level_min = 9
	levels.level_max = 2
	TestFixtures.check(res, "level_order_refused", not MonsterBuilderData.problems(levels).is_empty(), "")
	var bad_bonus: MonsterDraft = _good_draft()
	bad_bonus.bonuses = ["stat:size:+1"]
	TestFixtures.check(res, "size_bonus_refused", not MonsterBuilderData.problems(bad_bonus).is_empty(), "")
	TestFixtures.check(res, "preview_levels", MonsterStatsPage.preview_levels(-1, -1) == Vector2i(1, 20)
		and MonsterStatsPage.preview_levels(25, -1) == Vector2i(25, 25)
		and MonsterStatsPage.preview_levels(3, 60) == Vector2i(3, 60)
		and MonsterStatsPage.preview_levels(3, 999) == Vector2i(3, ContractDataValidator.LEVEL_CAP), "")
	TestFixtures.check(res, "options_listed", not MonsterBuilderData.creature_types().is_empty()
		and not MonsterBuilderData.resist_options().is_empty() and not MonsterBuilderData.action_options().is_empty()
		and not MonsterBuilderData.stat_keys().has("size"), "")


static func _case_row_write(res: Dictionary) -> void:
	var draft: MonsterDraft = _good_draft()
	var wrote: String = MonsterRowWriter.save(SCRATCH, draft.cells(), "")
	var back: Dictionary = MonsterBuilderData.row(NEW_NAME)
	var parsed: Dictionary = MonsterRowParser.parse(back)
	TestFixtures.check(res, "write_new_row", wrote == "" and MonsterBuilderData.names() == [NEW_NAME]
		and (parsed["errors"] as Array).is_empty(), wrote + " " + str(parsed["errors"]))
	var loaded: MonsterDraft = MonsterDraft.new()
	loaded.from_cells(back)
	TestFixtures.check(res, "write_read_round_trip", loaded.cells() == draft.cells(), JSON.stringify(loaded.cells()))
	TestFixtures.check(res, "name_taken", MonsterBuilderData.name_taken(NEW_NAME.to_upper(), "")
		and not MonsterBuilderData.name_taken(NEW_NAME, NEW_NAME), "")
	TestFixtures.check(res, "review_write_line", MonsterReviewPage.write_line(loaded) == MonsterReviewPage.WRITE_REPLACE
		% NEW_NAME and MonsterReviewPage.write_line(draft) == MonsterReviewPage.WRITE_NEW, MonsterReviewPage.write_line(loaded))
	loaded.size = 20
	var replaced: String = MonsterRowWriter.save(SCRATCH, loaded.cells(), loaded.source_name)
	TestFixtures.check(res, "write_replace", replaced == "" and MonsterBuilderData.names().size() == 1
		and String(MonsterBuilderData.row(NEW_NAME)["Size"]) == "20", replaced)
	var refused: String = MonsterRowWriter.save(SCRATCH, draft.cells(), "")
	TestFixtures.check(res, "write_refuses_taken", refused != "" and MonsterBuilderData.names().size() == 1, refused)
	loaded.monster_name = RENAMED
	var renamed: String = MonsterRowWriter.save(SCRATCH, loaded.cells(), loaded.source_name)
	TestFixtures.check(res, "write_rename_appends", renamed == "" and MonsterBuilderData.names() == [NEW_NAME, RENAMED],
		str(MonsterBuilderData.names()))


static func _case_pages(res: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var holder: Control = Control.new()
	tree.root.add_child(holder)
	var pages: Array[BuilderPage] = [MonsterDetailsPage.new(), MonsterStatsPage.new(), MonsterMovementPage.new(),
		MonsterDefensesPage.new(), MonsterActionsPage.new(), MonsterBonusesPage.new(), MonsterReviewPage.new()]
	var draft: MonsterDraft = _good_draft()
	draft.source_name = NEW_NAME
	draft.traits = [MonsterBuilderData.trait_names()[0]]
	draft.susceptibilities = [String(MonsterBuilderData.resist_options()[1]["key"])]
	var source_cells: Dictionary = draft.cells()
	var off: Array[String] = []
	for page: BuilderPage in pages:
		holder.add_child(page)
		page.load_draft(draft)
		var blank: MonsterDraft = MonsterDraft.new()
		page.store_draft(blank)
		var stored: Dictionary = blank.cells()
		for column: String in PAGE_COLUMNS[page.page_title]:
			if String(stored[column]) != String(source_cells[column]):
				off.append("%s %s" % [page.page_title, column])
	TestFixtures.check(res, "pages_built", pages.all(func(page: BuilderPage) -> bool: return page.body != null), "")
	TestFixtures.check(res, "pages_load_store_round_trip", off.is_empty(), ", ".join(off))
	var stats: MonsterStatsPage = pages[1] as MonsterStatsPage
	var dex: ToolQuantityStepper = stats.steppers["DEX"]
	var cgn: ToolQuantityStepper = stats.steppers["CGN"]
	TestFixtures.check(res, "stats_ceiling_at_total", stats.total() == 5 and cgn.max_value == 0 and dex.max_value == 2,
		"%d %d %d" % [stats.total(), cgn.max_value, dex.max_value])
	dex.value = 0
	stats._on_weight_changed(0)
	TestFixtures.check(res, "stats_ceiling_frees", cgn.max_value == 2 and stats.is_complete(), str(cgn.max_value))
	var movement: MonsterMovementPage = pages[2] as MonsterMovementPage
	var sleep_options: Array[StringName] = []
	for option: Dictionary in movement.sleep_dropdown.options:
		sleep_options.append(StringName(option["key"]))
	TestFixtures.check(res, "movement_sleep_choices", sleep_options == [&"nocturnal", &"diurnal", &"none"]
		and movement.sleep_dropdown.selected == &"nocturnal", str(sleep_options))
	var bonus_page: MonsterBonusesPage = pages[5] as MonsterBonusesPage
	TestFixtures.check(res, "bonuses_circumstance_pick", bonus_page.circumstance_list.entries()
		== [ConstCircumstances.NOTICE_COGNITION] and MonsterBuilderData.circumstance_names().has(
		ConstCircumstances.NOTICE_COGNITION), str(bonus_page.circumstance_list.entries()))
	TestFixtures.check(res, "movement_footprint", movement.footprint.paces == MonsterFootprint.paces(8)
		and movement.paces_label.text.begins_with("2 paces"), movement.paces_label.text)
	_case_defenses(res, pages[3] as MonsterDefensesPage, draft)
	_case_bonuses(res, pages[5] as MonsterBonusesPage)
	var details: MonsterDetailsPage = pages[0] as MonsterDetailsPage
	_case_traits(res, details)
	var odd: MonsterDraft = _good_draft()
	odd.types = [odd.types[0], BAD_TYPE]
	details.load_draft(odd)
	var odd_store: MonsterDraft = MonsterDraft.new()
	details.store_draft(odd_store)
	TestFixtures.check(res, "details_keeps_unknown_type", odd_store.types == odd.types
		and details.unknown_label.get_parent().visible and MonsterBuilderData.problems(odd_store).any(
		func(line: String) -> bool: return line.contains(BAD_TYPE)), str(odd_store.types))
	details.drop_unknown_types()
	details.store_draft(odd_store)
	TestFixtures.check(res, "details_drops_unknown_type", odd_store.types == [odd.types[0]]
		and not details.unknown_label.get_parent().visible, str(odd_store.types))
	_case_level_zero(res, details, stats)
	_case_action_builder(res, pages[4] as MonsterActionsPage)
	_case_level_dice(res, stats)
	_case_rooted(res, movement)
	_case_series_and_pool(res, pages[4] as MonsterActionsPage)
	_case_form(res, pages[4] as MonsterActionsPage)
	_case_details_extras(res, details)
	var review: MonsterReviewPage = pages[6] as MonsterReviewPage
	TestFixtures.check(res, "review_complete", review.is_complete() and review.row_label.text.contains("Name: " + NEW_NAME),
		review.problems_label.text)
	review.load_draft(MonsterDraft.new())
	TestFixtures.check(res, "review_blocks_problems", not review.is_complete(), "")
	var loaded_cells: Dictionary = _good_draft().cells()
	loaded_cells["Size"] = "45"
	var noted: MonsterDraft = MonsterDraft.new()
	noted.from_cells(loaded_cells)
	review.load_draft(noted)
	var blocked: bool = not review.is_complete() and review.accept_button.visible
	review.accept_load_notes()
	TestFixtures.check(res, "review_accepts_load_notes", blocked and noted.load_notes.is_empty() and review.is_complete()
		and not review.accept_button.visible, review.problems_label.text)
	_case_preview(res, movement, review)
	tree.root.remove_child(holder)
	holder.free()


#Level Min 0 typed on the Details page is stored and written as 0 and previewed on the Stats page; -1 is refused.
static func _case_level_zero(res: Dictionary, details: MonsterDetailsPage, stats: MonsterStatsPage) -> void:
	var source: MonsterDraft = _good_draft()
	source.source_name = NEW_NAME
	details.load_draft(source)
	details.min_edit.text = "0"
	details._on_level_changed("0", true)
	var stored: MonsterDraft = _good_draft()
	stored.source_name = NEW_NAME
	details.store_draft(stored)
	TestFixtures.check(res, "level_zero_stored", stored.level_min == 0, str(stored.level_min))
	TestFixtures.check(res, "level_zero_cell", String(stored.cells()["Level Min"]) == "0", String(stored.cells()["Level Min"]))
	TestFixtures.check(res, "level_zero_complete", details.is_complete() and MonsterBuilderData.problems(stored).is_empty(),
		"; ".join(MonsterBuilderData.problems(stored)))
	var below_cells: Dictionary = _good_draft().cells()
	below_cells["Level Min"] = "-1"
	var below: MonsterDraft = MonsterDraft.new()
	below.from_cells(below_cells)
	var message: String = "Level Min: '-1' is not a whole number from %d to %d" % [MonsterRowParser.LEVEL_MIN,
		ContractDataValidator.LEVEL_CAP]
	var listed: Array[String] = MonsterBuilderData.problems(below)
	TestFixtures.check(res, "level_below_zero_refused", below.level_min == -1
		and listed.any(func(line: String) -> bool: return line.begins_with(message)), "; ".join(listed))
	TestFixtures.check(res, "level_zero_preview", MonsterStatsPage.preview_levels(0, 9) == Vector2i(0, 9)
		and MonsterStatsPage.preview_levels(0, 0) == Vector2i(0, 0), str(MonsterStatsPage.preview_levels(0, 9)))
	stats.load_draft(stored)
	TestFixtures.check(res, "level_zero_preview_head", stats.level_heads[0].text == "Level 0 (%d pts)"
		% MonsterStats.points_for(0), stats.level_heads[0].text)
	stats.load_draft(_good_draft())


#The option key of the entry named entry_name under the groups' titled tab.
static func _group_key(groups: Array[Dictionary], title: String, entry_name: String) -> String:
	for group: Dictionary in groups:
		if String(group["title"]) != title:
			continue
		for opt: Dictionary in group["options"]:
			if String(opt["label"]) == entry_name:
				return String(opt["key"])
	return ""


static func _case_defenses(res: Dictionary, defenses: MonsterDefensesPage, draft: MonsterDraft) -> void:
	var entry: String = draft.immunities[0]
	var other: String = draft.susceptibilities[0]
	var added: String = String(MonsterBuilderData.resist_options()[2]["key"])
	defenses.susceptibility_list.set_checked(added, true)
	TestFixtures.check(res, "defenses_check_adds", defenses.susceptibility_list.entries().has(added)
		and defenses.susceptibility_list.summary_label.text.contains(
		String(MonsterBuilderData.resist_options()[2]["label"]).get_slice(" (", 0)), str(defenses.susceptibility_list.entries()))
	defenses.susceptibility_list.set_checked(added, false)
	TestFixtures.check(res, "defenses_uncheck_removes", not defenses.susceptibility_list.entries().has(added)
		and defenses.susceptibility_list.row_for(added) != null and not defenses.susceptibility_list.row_for(added).on, "")
	defenses.protection_list.set_checked(entry, true)
	TestFixtures.check(res, "defenses_one_column", defenses.protection_list.entries().has(entry)
		and not defenses.immunity_list.entries().has(entry) and not defenses.immunity_list.row_for(entry).on
		and defenses.susceptibility_list.entries().has(other), str(defenses.immunity_list.entries()))
	var groups: Array[Dictionary] = MonsterBuilderData.resist_groups()
	var dying: String = _group_key(groups, "States", ConstStates.DYING)
	TestFixtures.check(res, "defenses_immune_hides_dying", dying != "" and defenses.immunity_list.row_for(dying) == null
		and defenses.protection_list.row_for(dying) != null, dying)
	var summary: Label = defenses.protection_list.summary_label
	defenses.protection_list.set_entries([])
	TestFixtures.check(res, "defenses_summary_none", summary.text == MonsterCheckPick.NONE_TEXT, summary.text)


static func _case_bonuses(res: Dictionary, bonuses: MonsterBonusesPage) -> void:
	var groups: Array[Dictionary] = MonsterBuilderData.stat_groups()
	var titles: Array[String] = []
	for group: Dictionary in groups:
		titles.append(String(group["title"]))
	var key: String = String((groups[0]["options"] as Array)[0]["key"])
	TestFixtures.check(res, "bonuses_tabs_by_family", titles.slice(0, 2) == ["Core", "Derived"]
		and not titles.has("Size") and bonuses.bonus_list.tab_container().get_tab_count() == groups.size(), str(titles))
	bonuses.bonus_list.set_entries([])
	bonuses.bonus_list.set_checked(key, true)
	var stored: MonsterDraft = MonsterDraft.new()
	bonuses.store_draft(stored)
	TestFixtures.check(res, "bonuses_check_adds_token", stored.bonuses == ["stat:%s:+1" % key], str(stored.bonuses))
	bonuses.bonus_list.amount_edit_for(key).text = "-3"
	bonuses.bonus_list.amount_edit_for(key).text_changed.emit("-3")
	bonuses.store_draft(stored)
	TestFixtures.check(res, "bonuses_amount_change_rewrites_token", stored.bonuses == ["stat:%s:-3" % key], str(stored.bonuses))
	var second: String = String((groups[0]["options"] as Array)[1]["key"])
	bonuses.bonus_list.amount_edit_for(second).text = "4"
	bonuses.bonus_list.amount_edit_for(second).text_changed.emit("4")
	bonuses.store_draft(stored)
	TestFixtures.check(res, "bonuses_amount_checks_row", bonuses.bonus_list.row_for(second).on
		and stored.bonuses.has("stat:%s:+4" % second), str(stored.bonuses))


static func _case_traits(res: Dictionary, details: MonsterDetailsPage) -> void:
	var groups: Array[Dictionary] = MonsterBuilderData.trait_groups()
	var perk_group: Dictionary = {}
	var drawback_keys: Array[String] = []
	for group: Dictionary in groups:
		if group["title"] == "Perk":
			perk_group = group
		elif group["title"] == "Drawback":
			for opt: Dictionary in group["options"]:
				drawback_keys.append(String(opt["key"]))
	var perk: Dictionary = (perk_group["options"] as Array)[0] if not perk_group.is_empty() else {}
	var perk_key: String = String(perk.get("key", ""))
	var row: ToolFilterCheckRow = details.trait_list.row_for(perk_key)
	TestFixtures.check(res, "traits_tabs_by_type", row != null and not drawback_keys.has(perk_key)
		and details.trait_list.tab_container().get_tab_title(0) == "Perk", perk_key)
	details.trait_list.set_entries([])
	details.trait_list.set_checked(perk_key, true)
	var panel: Label = details.trait_list.text_panel()
	TestFixtures.check(res, "traits_text_panel", panel != null and panel.text == String(perk["text"])
		and panel.text != "" and details.trait_list.entries() == [perk_key], panel.text if panel != null else "")


#New action on the Actions page: the builder opens under the page and a saved action joins the list.
static func _case_action_builder(res: Dictionary, page: MonsterActionsPage) -> void:
	var builder: ActionBuilder = page.open_builder()
	TestFixtures.check(res, "actions_open_builder", builder != null and builder.get_parent() == page.body
		and builder.action_saved.is_connected(page._on_action_saved), "")
	var options: Array[Dictionary] = MonsterBuilderData.action_options()
	var saved: String = String(options[options.size() - 1]["key"])
	var before: Array[String] = page.action_list.entries()
	page._on_action_saved(saved)
	var stored: MonsterDraft = MonsterDraft.new()
	page.store_draft(stored)
	TestFixtures.check(res, "actions_saved_action_listed", not before.has(saved) and page.action_list.entries().has(saved)
		and stored.actions.has(saved), str(stored.actions))
	page.action_list.set_entries(before)


static func _status_text(shell: MonsterBuilder) -> String:
	return (shell.get_node("Margin/Column/BottomBar/Status") as Label).text


#_commit refuses a draft the validator lists problems for, and one the row writer refuses, keeping draft and file.
static func _case_refusals(res: Dictionary, shell: MonsterBuilder) -> void:
	var names_before: Array[String] = MonsterBuilderData.names()
	var heavy: MonsterDraft = _good_draft()
	heavy.monster_name = "Test Heavy"
	heavy.weights = {"CGN": 4, "DEX": 2, "VGR": 0, "WIL": 0}
	shell.draft.from_dict(heavy.to_dict())
	shell.save_draft()
	var problems: Array[String] = MonsterBuilderData.problems(shell.draft)
	shell._commit()
	TestFixtures.check(res, "shell_refuses_problems", not problems.is_empty() and _status_text(shell) == problems[0]
		and shell.draft.monster_name == "Test Heavy" and FileAccess.file_exists(MonsterDraft.FILE_PATH)
		and MonsterBuilderData.names() == names_before, _status_text(shell))
	var tabbed: MonsterDraft = _good_draft()
	tabbed.monster_name = "Test Tabbed"
	tabbed.description = "Bad\tcell"
	shell.draft.from_dict(tabbed.to_dict())
	shell.save_draft()
	var clean: bool = MonsterBuilderData.problems(shell.draft).is_empty()
	shell._commit()
	TestFixtures.check(res, "shell_keeps_draft_on_write_refusal", clean and _status_text(shell) != ""
		and shell.draft.monster_name == "Test Tabbed" and FileAccess.file_exists(MonsterDraft.FILE_PATH)
		and MonsterBuilderData.names() == names_before, _status_text(shell))


static func _case_shell(res: Dictionary) -> void:
	if FileAccess.file_exists(MonsterDraft.FILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MonsterDraft.FILE_PATH))
	var scene: PackedScene = load(MonsterBuilder.SCENE_PATH) as PackedScene
	var shell: MonsterBuilder = scene.instantiate() as MonsterBuilder if scene != null else null
	TestFixtures.check(res, "shell_scene", shell != null, MonsterBuilder.SCENE_PATH)
	if shell == null:
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(shell)
	TestFixtures.check(res, "shell_pages", shell.pages.size() == MonsterBuilder.PAGE_KEYS.size() and shell.index == 0,
		str(shell.pages.size()))
	var details: MonsterDetailsPage = shell.pages[0] as MonsterDetailsPage
	details._on_load_selected(StringName(NEW_NAME))
	TestFixtures.check(res, "shell_loads_row", shell.draft.source_name == NEW_NAME and details.name_edit.text == NEW_NAME
		and FileAccess.file_exists(MonsterDraft.FILE_PATH), shell.draft.source_name)
	details._asked_key = MonsterDetailsPage.NEW_KEY
	details.choose_load("keep")
	TestFixtures.check(res, "shell_keep_holds_draft", details.has_content() and shell.draft.source_name == NEW_NAME
		and details.load_dropdown.selected == StringName(NEW_NAME), String(details.load_dropdown.selected))
	details._on_load_selected(MonsterDetailsPage.NEW_KEY)
	TestFixtures.check(res, "shell_new_clears", shell.draft.source_name == "" and details.name_edit.text == "", "")
	var fresh: MonsterDraft = _good_draft()
	fresh.monster_name = "Test Burrower"
	shell.draft.from_dict(fresh.to_dict())
	shell.draft.page = 0
	for page: BuilderPage in shell.pages:
		page.load_draft(shell.draft)
	shell.jump_to(shell.pages.size() - 1)
	TestFixtures.check(res, "shell_reaches_review", shell.index == shell.pages.size() - 1, str(shell.index))
	shell.confirm()
	TestFixtures.check(res, "shell_confirm_writes", MonsterBuilderData.names().has("Test Burrower") and shell.index == 0
		and shell.draft.monster_name == "" and not FileAccess.file_exists(MonsterDraft.FILE_PATH),
		str(MonsterBuilderData.names()))
	_case_refusals(res, shell)
	var lost: MonsterDraft = _good_draft()
	lost.monster_name = LOST_NAME
	lost.source_name = LOST_NAME
	shell.draft.from_dict(lost.to_dict())
	for page: BuilderPage in shell.pages:
		page.load_draft(shell.draft)
	shell.jump_to(shell.pages.size() - 1)
	shell.confirm()
	TestFixtures.check(res, "shell_missing_source_appends", MonsterBuilderData.names().has(LOST_NAME)
		and shell.draft.monster_name == "", _status_text(shell))
	tree.root.remove_child(shell)
	shell.free()


#The dice shift stepper stores Level Dice and the label shows the band lines of the previewed levels.
static func _case_level_dice(res: Dictionary, stats: MonsterStatsPage) -> void:
	var draft: MonsterDraft = _good_draft()
	draft.level_dice = 1
	stats.load_draft(draft)
	var shown: String = stats.dice_label.text
	var lines: Array[String] = MonsterDice.band_lines(2, 9, 1)
	TestFixtures.check(res, "dice_band_lines", shown == ("\n".join(lines) if not lines.is_empty() else MonsterStatsPage.NO_DICE)
		and shown != "", shown)
	var stored: MonsterDraft = MonsterDraft.new()
	stats.store_draft(stored)
	TestFixtures.check(res, "dice_shift_stored", stored.level_dice == 1 and String(stored.cells()["Level Dice"]) == "+1",
		String(stored.cells()["Level Dice"]))
	stats.dice_stepper.value = MonsterRowParser.DICE_SHIFT_MIN
	stats._on_weight_changed(0)
	TestFixtures.check(res, "dice_shift_floor", stats.dice_stepper.value == MonsterRowParser.DICE_SHIFT_MIN
		and stats.dice_label.text == MonsterStatsPage.dice_text(Vector2i(2, 9), MonsterRowParser.DICE_SHIFT_MIN),
		stats.dice_label.text)
	TestFixtures.check(res, "dice_none_text", MonsterStatsPage.dice_text(Vector2i(0, 0), 0) == MonsterStatsPage.NO_DICE,
		MonsterStatsPage.dice_text(Vector2i(0, 0), 0))
	stats.load_draft(_good_draft())


#Rooted adds or drops only its own name in States and shows 0 paces.
static func _case_rooted(res: Dictionary, movement: MonsterMovementPage) -> void:
	var rooted: String = ConstStates.ROOTED
	TestFixtures.check(res, "rooted_states_helper", MonsterMovementPage.states_with_rooted(["A", rooted, "B"], false)
		== ["A", "B"] and MonsterMovementPage.states_with_rooted(["A", "B"], true) == ["A", "B", rooted]
		and MonsterMovementPage.states_with_rooted(["A", rooted, "B"], true) == ["A", rooted, "B"], "")
	var draft: MonsterDraft = _good_draft()
	draft.states = [rooted]
	movement.load_draft(draft)
	TestFixtures.check(res, "rooted_loaded", movement.rooted_check.on
		and movement.paces_label.text == MonsterMovementPage.ROOTED_TEXT % rooted, movement.paces_label.text)
	var stored: MonsterDraft = MonsterDraft.new()
	movement.store_draft(stored)
	TestFixtures.check(res, "rooted_cell", String(stored.cells()["States"]) == rooted
		and MonsterBuilderData.problems(stored).all(func(line: String) -> bool: return not line.begins_with("States")),
		String(stored.cells()["States"]))
	movement.rooted_check.on = false
	movement._on_rooted_toggled(false)
	movement.store_draft(stored)
	TestFixtures.check(res, "rooted_cleared", stored.states.is_empty() and movement.paces_label.text.begins_with("2 paces"),
		movement.paces_label.text)
	movement.load_draft(_good_draft())


#Breath series options follow the column categories; lists stay disabled without a breath action and keep entries.
static func _case_series_and_pool(res: Dictionary, page: MonsterActionsPage) -> void:
	var elemental: Array[Dictionary] = MonsterBuilderData.series_options("Elemental")
	var esoteric: Array[Dictionary] = MonsterBuilderData.series_options("Esoteric")
	var allowed: Array = MonsterRowParser.SERIES_CATEGORIES["Elemental"]
	TestFixtures.check(res, "series_options", not elemental.is_empty() and esoteric.size() > elemental.size()
		and elemental.all(func(opt: Dictionary) -> bool: return allowed.has(String(
		ConstDamageTypes.DAMAGE_TYPES[String(opt["key"])]["category"])))
		and not esoteric.any(func(opt: Dictionary) -> bool: return String(opt["key"]) == MonsterRowParser.NO_SERIES_TYPE),
		"%d %d" % [elemental.size(), esoteric.size()])
	var pool: Array[Dictionary] = MonsterBuilderData.pool_options()
	var draft: MonsterDraft = _good_draft()
	draft.actions = []
	draft.elemental = [String(elemental[0]["key"])]
	draft.esoteric = [String(esoteric[esoteric.size() - 1]["key"])]
	draft.pool.assign([String(pool[0]["key"])] if not pool.is_empty() else [])
	page.load_draft(draft)
	var off: bool = not (page.series_lists["Elemental"] as MonsterPickList).is_enabled() \
		and not (page.series_lists["Esoteric"] as MonsterPickList).is_enabled()
	var stored: MonsterDraft = _good_draft()
	page.store_draft(stored)
	TestFixtures.check(res, "series_disabled_keeps_entries", off and stored.elemental == draft.elemental
		and stored.esoteric == draft.esoteric, "%s %s" % [stored.elemental, stored.esoteric])
	TestFixtures.check(res, "series_cells_load", MonsterBuilderData.problems(stored).all(func(line: String) -> bool:
		return not line.begins_with("Elemental") and not line.begins_with("Esoteric")),
		"; ".join(MonsterBuilderData.problems(stored)))
	TestFixtures.check(res, "pool_pick", not pool.is_empty() and stored.pool == draft.pool
		and not MonsterRowParser.weapon_type_rows(stored.pool[0]).is_empty()
		and MonsterBuilderData.problems(stored).all(func(line: String) -> bool: return not line.begins_with("pool")),
		str(stored.pool))
	page.load_draft(_good_draft())


#The form row writes the Form cell forms the sheet loader reads; Make form row writes both rows and opens the partner.
static func _case_form(res: Dictionary, page: MonsterActionsPage) -> void:
	TestFixtures.check(res, "form_cells", MonsterBuilderData.form_cell("alt", "Wolf", 50, false) == "alt:Wolf|start:50"
		and MonsterBuilderData.form_cell("alt", "Wolf", 0, true) == "alt:Wolf"
		and MonsterBuilderData.form_cell("of", "Wolf", 50, true) == "of:Wolf|harmless"
		and MonsterBuilderData.form_cell("", "Wolf", 50, true) == "", "")
	var draft: MonsterDraft = _good_draft()
	draft.form = "of:%s|harmless" % LOST_NAME
	page.load_draft(draft)
	var shown: bool = page.role_dropdown.selected == &"of" and page.harmless_check.on and page.harmless_check.visible \
		and not page.start_stepper.visible and page.partner_dropdown.selected == StringName(LOST_NAME)
	TestFixtures.check(res, "form_loads_typed_partner", shown and page.form_text() == draft.form, page.form_text())
	page.role_dropdown.selected = &""
	page._on_form_edited(&"")
	TestFixtures.check(res, "form_role_none_clears", page.form_text() == "" and not page.harmless_check.visible
		and page.make_button.disabled, page.form_text())
	var before: PackedByteArray = FileAccess.get_file_as_bytes(SCRATCH)
	var maker: MonsterDraft = _good_draft()
	maker.monster_name = FORM_NAME
	maker.form = "alt:%s|start:50" % FORM_PARTNER
	page.load_draft(maker)
	var opened: Array[Dictionary] = []
	var catch: Callable = func(cells: Dictionary) -> void: opened.append(cells)
	page.form_row_made.connect(catch)
	var made: String = page.make_form_row()
	var partner_row: Dictionary = MonsterBuilderData.row(FORM_PARTNER)
	TestFixtures.check(res, "make_form_row", made == "" and not MonsterBuilderData.row(FORM_NAME).is_empty()
		and String(partner_row.get("Form", "")) == "of:" + FORM_NAME and opened.size() == 1
		and String(opened[0]["Name"]) == FORM_PARTNER and (MonsterRowParser.parse(partner_row)["errors"] as Array).is_empty(),
		made)
	TestFixtures.check(res, "make_form_row_refuses_taken", page.make_form_row() != "" and opened.size() == 1,
		page.form_status.text)
	page.form_row_made.disconnect(catch)
	TestFixtures.check(res, "make_form_row_scratch_put_back", SheetFixtures.store_bytes(SCRATCH, before), SCRATCH)
	MonsterSheet.reset()
	page.load_draft(_good_draft())


#Art, Habitat and the pack steppers round trip; a Pack Max below Pack Min is a problem as the sheet reports it.
static func _case_details_extras(res: Dictionary, details: MonsterDetailsPage) -> void:
	var habitats: Array[Dictionary] = MonsterBuilderData.habitat_options()
	var keys: Array[String] = []
	for opt: Dictionary in habitats:
		keys.append(String(opt["key"]))
	TestFixtures.check(res, "habitat_options", keys.has("Desert") and keys.has("Cavern")
		and keys.size() == keys.filter(func(k: String) -> bool: return keys.count(k) == 1).size(), str(keys.size()))
	var draft: MonsterDraft = _good_draft()
	draft.source_name = NEW_NAME
	draft.art = "gnawer_a"
	draft.habitat.assign([keys[0]] if not keys.is_empty() else [])
	draft.pack_min = 2
	draft.pack_max = 4
	details.load_draft(draft)
	var stored: MonsterDraft = _good_draft()
	stored.source_name = NEW_NAME
	details.store_draft(stored)
	var cells: Dictionary = stored.cells()
	TestFixtures.check(res, "details_extras_round_trip", cells["Art"] == "gnawer_a" and cells["Pack Min"] == "2"
		and cells["Pack Max"] == "4" and stored.habitat == draft.habitat and MonsterBuilderData.problems(stored).is_empty(),
		"; ".join(MonsterBuilderData.problems(stored)))
	details.pack_max_stepper.value = 1
	details._on_pack_changed(1)
	details.store_draft(stored)
	var message: String = "Pack Max: 1 is below Pack Min 2"
	TestFixtures.check(res, "pack_max_below_min", MonsterBuilderData.problems(stored).has(message),
		"; ".join(MonsterBuilderData.problems(stored)))
	details.pack_min_stepper.value = 0
	details.pack_max_stepper.value = 0
	details.store_draft(stored)
	TestFixtures.check(res, "pack_blank", stored.cells()["Pack Min"] == "" and stored.cells()["Pack Max"] == "", "")
	details.load_draft(_good_draft())


static func _case_size_band(res: Dictionary) -> void:
	TestFixtures.check(res, "size_band_4", MonsterPreview.size_band(4) == "0-4", MonsterPreview.size_band(4))
	TestFixtures.check(res, "size_band_5", MonsterPreview.size_band(5) == "5-9", MonsterPreview.size_band(5))
	TestFixtures.check(res, "size_band_14", MonsterPreview.size_band(14) == "10-14", MonsterPreview.size_band(14))
	TestFixtures.check(res, "size_band_15", MonsterPreview.size_band(15) == "15+", MonsterPreview.size_band(15))


#One line per kind: levels, dice, size, banded area and zone, series, form, start states; unpicked rows stay out.
static func _case_preview_lines(res: Dictionary) -> void:
	var slash: Dictionary = {"sets": [], "target": {"areas": [{"shape": "rect", "a": 1, "b": 2, "stat": "size", "lo": 5,
		"hi": 9}, {"shape": "rect", "a": 2, "b": 3, "stat": "size", "lo": 10, "hi": -1}]}, "inflict": {"zones": []}}
	var cloud: Dictionary = {"sets": [], "target": {}, "inflict": {"zones": [{"kind": "poison", "diameter": 5,
		"stat": "level", "lo": 0, "hi": 4}, {"kind": "poison", "diameter": 7, "stat": "level", "lo": 5, "hi": -1}]}}
	var bite: Dictionary = {"sets": [], "target": {"areas": [{"shape": "sphere", "diameter": 2.0, "stat": "", "lo": 0,
		"hi": -1}]}, "inflict": {"zones": []}}
	var draft: MonsterDraft = MonsterDraft.new()
	draft.level_min = 0
	draft.level_max = 9
	draft.size = 7
	draft.actions = ["Slash", "Noxious Cloud"]
	draft.elemental = ["Fire", "Frost"]
	draft.esoteric = ["Rot"]
	draft.form = "alt:Dire Wolf|start:50"
	draft.states = [ConstStates.ROOTED]
	var lines: Array[String] = MonsterPreview.lines(draft, {"Slash": slash, "Noxious Cloud": cloud, "Bite": bite})
	var shown: String = " / ".join(lines)
	TestFixtures.check(res, "preview_levels_line", lines.has("Levels 0 to 9"), shown)
	TestFixtures.check(res, "preview_dice_line", lines.any(func(line: String) -> bool:
		return line.begins_with("Level dice shift 0: ")), shown)
	TestFixtures.check(res, "preview_size_line", lines.has("Size 7, band 5-9"), shown)
	TestFixtures.check(res, "preview_action_lines", lines.has("Slash: rect 1x2")
		and lines.has("Noxious Cloud: 5 Paces at level 0, 7 Paces at level 9")
		and not lines.any(func(line: String) -> bool: return line.begins_with("Bite")), shown)
	TestFixtures.check(res, "preview_series_lines", lines.has("Elemental: Fire | Frost") and lines.has("Esoteric: Rot"), shown)
	TestFixtures.check(res, "preview_form_lines", lines.has("Alternate form: Dire Wolf at 50% health")
		and MonsterPreview.form_line("of:Werewolf|harmless") == "Alternate form of: Werewolf, harmless",
		MonsterPreview.form_line("of:Werewolf|harmless"))
	TestFixtures.check(res, "preview_states_line", lines.back() == "Starts with: " + ConstStates.ROOTED, shown)


#Notes name a missing or one way form partner, an unused series, Level Min 0 and Rooted with Walk; the Review page
#shows them in plain style and the Movement page shows the size band.
static func _case_preview(res: Dictionary, movement: MonsterMovementPage, review: MonsterReviewPage) -> void:
	var clean: MonsterDraft = _good_draft()
	TestFixtures.check(res, "notes_clean_draft", MonsterBuilderData.notes(clean).is_empty(),
		"; ".join(MonsterBuilderData.notes(clean)))
	var draft: MonsterDraft = _good_draft()
	draft.monster_name = FORM_NAME
	draft.form = "alt:%s" % FORM_PARTNER
	draft.elemental = [String(MonsterBuilderData.series_options("Elemental")[0]["key"])]
	draft.level_min = 0
	draft.states = [ConstStates.ROOTED]
	var notes: Array[String] = MonsterBuilderData.notes(draft)
	TestFixtures.check(res, "note_form_no_row", notes.has("Alternate form '%s' has no row yet" % FORM_PARTNER), "; ".join(notes))
	TestFixtures.check(res, "note_series_unused", MonsterBuilderData.breath_columns(draft.actions).is_empty()
		and notes.has("Elemental is set and no picked action uses it"), "; ".join(notes))
	TestFixtures.check(res, "note_level_zero", notes.has(MonsterBuilderData.LEVEL_ZERO_NOTE), "; ".join(notes))
	TestFixtures.check(res, "note_rooted_walk", notes.has("%s with Walk set: the creature cannot use Walk" % ConstStates.ROOTED),
		"; ".join(notes))
	var before: PackedByteArray = FileAccess.get_file_as_bytes(SCRATCH)
	var partner: MonsterDraft = _good_draft()
	partner.monster_name = FORM_PARTNER
	var wrote: String = MonsterRowWriter.save(SCRATCH, partner.cells(), "")
	var one_way: Array[String] = MonsterBuilderData.notes(draft)
	var linked: Dictionary = partner.cells()
	linked["Form"] = "of:" + FORM_NAME
	var relinked: String = MonsterRowWriter.save(SCRATCH, linked, FORM_PARTNER)
	var two_way: Array[String] = MonsterBuilderData.notes(draft)
	var one_way_note: String = "%s does not name this creature as its alternate form" % FORM_PARTNER
	TestFixtures.check(res, "note_form_one_way", wrote == "" and relinked == "" and one_way.has(one_way_note)
		and not two_way.has(one_way_note) and not two_way.any(func(line: String) -> bool: return line.begins_with("Alternate")),
		"%s %s %s" % [wrote, relinked, "; ".join(one_way)])
	TestFixtures.check(res, "notes_scratch_put_back", SheetFixtures.store_bytes(SCRATCH, before), SCRATCH)
	review.load_draft(clean)
	TestFixtures.check(res, "review_preview_block", not review.notes_label.visible
		and review.preview_label.text.contains("Size %d, band %s" % [clean.size, MonsterPreview.size_band(clean.size)]),
		review.preview_label.text)
	review.load_draft(draft)
	TestFixtures.check(res, "review_notes_plain", review.notes_label.visible and review.notes_label.theme_type_variation == &""
		and review.notes_label.text.contains(MonsterBuilderData.LEVEL_ZERO_NOTE), review.notes_label.text)
	movement.load_draft(clean)
	TestFixtures.check(res, "movement_size_band", movement.band_label.text == MonsterMovementPage.BAND_TEXT
		% MonsterPreview.size_band(clean.size), movement.band_label.text)
