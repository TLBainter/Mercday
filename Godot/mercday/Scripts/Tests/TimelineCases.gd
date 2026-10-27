class_name TimelineCases

#BuilderPageTests page 4 timeline: the TimelineEditor steps, branches, ids, checks, mishaps and the StepTree.

const TL_VALID: String = "a=event:Battle time=60 ; b=check:Poison Vial fail"
#Steps naming a check no sheet row holds, so a step's build button builds a new check; a sheet name offers Edit.
const TL_UNWRITTEN: String = "a=event:Battle time=60 ; b=check:Unwritten fail"
const TL_TWO_UNWRITTEN: String = "a=check:Unwritten ; b=check:Unwritten fail"
const TL_MISHAP_UNWRITTEN: String = "a=mishap:Unwritten chance=25 time=60 ; b=event: fail"
const MISHAP_NAME: String = "Brawl Two"
const TL_WAIT: String = "a=event:Battle time=60 ; b=event:Battle if a.failure time=60 ; c=check:Poison Vial fail"
const TL_LOOSE: String = "b=event:Battle time=60 ; a=check:Poison Vial fail"
const TL_TIDY: String = ("a=event:Battle time=60 ; b=event:Battle time=60 ; "
	+ "c=event:Battle if a.success time=60 ; d=check:Poison Vial fail")
const TL_BAD: String = "a=event:Battle time=60 ; garbage"
const TL_BAD_NAME: String = "Bad; Name"
const TL_STEP_BAD: String = "Wit; Grit"


static func run(res: Dictionary, completion: CompletionPage) -> void:
	_case_tl_fresh_two_steps(res, completion)
	_case_tl_unnamed_step_survives_previous(res, completion)
	_case_tl_add_step_moves_fail(res, completion)
	_case_tl_add_step_disabled_at_max(res, completion)
	_case_tl_add_branch_failure(res, completion)
	_case_tl_add_branch_success_when_flagged(res, completion)
	_case_tl_add_branch_disabled_on_last(res, completion)
	_case_tl_remove_resets_when(res, completion)
	_case_tl_remove_min_disabled(res, completion)
	_case_tl_remove_last_new_last_fails(res, completion)
	_case_tl_remove_no_waiter_no_note(res, completion)
	_case_tl_move_refused(res, completion)
	_case_tl_move_into_last_refused(res, completion)
	_case_tl_move_ok_renumber(res, completion)
	_case_tl_last_fail_locked(res, completion)
	_case_tl_fail_on_with_failure_dependents(res, completion)
	_case_tl_when_options_earlier_only(res, completion)
	_case_tl_when_hides_dead_branch(res, completion)
	_case_tl_kind_switch_clears(res, completion)
	_case_tl_event_pick_time_default(res, completion)
	_case_tl_event_step_no_time_shows_default(res, completion)
	_case_tl_cfg_per_step(res, completion)
	_case_tl_cons_per_step(res, completion)
	_case_tl_role_list(res, completion)
	_case_tl_reward_row(res, completion)
	_case_tl_reward_pick(res, completion)
	_case_tl_unsavory_row(res, completion)
	_case_tl_unsavory_pick(res, completion)
	_case_tl_mishap(res, completion)
	_case_tl_role_stale_blocks(res, completion)
	_case_tl_unknown_names_pass(res, completion)
	_case_tl_name_disabled_rule(res, completion)
	_case_tl_load_valid_verbatim(res, completion)
	_case_tl_first_edit_canonical(res, completion)
	_case_tl_load_rule_error_kept(res, completion)
	_case_tl_load_bad_kept(res, completion)
	_case_tl_start_over(res, completion)
	_case_tl_next_gate(res, completion)
	_case_tl_status_lines_joined(res, completion)
	_case_tl_one_notify_per_action(res, completion)
	_case_tl_load_silent(res, completion)
	_case_tl_clear_to_check(res, completion)
	_case_tl_clear_to_event(res, completion)
	_case_tl_clear_to_blank(res, completion)
	_case_tl_clear_keeps_plain_text(res, completion)
	_case_tl_clear_row_time(res, completion)
	_case_tl_clear_row_time_after_check(res, completion)
	_case_tl_unused_pending_dropped(res, completion)
	_case_tl_pending_kept_while_unreadable(res, completion)
	_case_tl_id_type_ok(res, completion)
	_case_tl_id_refused_keeps_old(res, completion)
	_case_tl_id_clear_returns_auto(res, completion)
	_case_tl_id_rename_updates_when(res, completion)
	_case_tl_id_typed_survives_renumber(res, completion)
	_case_tl_id_load_typed_kept(res, completion)
	_case_tl_id_commit_one_notify(res, completion)
	_case_tl_id_unsubmitted_commits_on_select(res, completion)
	_case_tl_build_check_step(res, completion)
	_case_tl_build_keeps_cell(res, completion)
	_case_tl_build_two_checks(res, completion)
	_case_tl_build_shared_check(res, completion)
	_case_tl_edit_check_renames_all_steps(res, completion)
	_case_tl_build_dup_refused(res, completion)
	_case_tl_sheet_edit_renames_step(res, completion)
	_case_tl_build_name_rule_refused(res, completion)
	_case_tl_check_style_builder_unaffected(res, completion)
	_case_tl_build_mishap_step(res, completion)
	_case_tl_mishap_edit_renames(res, completion)
	_case_tl_mishap_dup_refused(res, completion)
	_case_tl_mishap_battle_disabled(res, completion)
	_case_tl_mishap_respite(res, completion)
	_case_tl_mishap_unused_dropped(res, completion)
	_case_tl_mishap_pending_kept_while_unreadable(res, completion)
	_case_tl_mishap_store_load(res, completion)
	_case_tl_tree_plus_ok(res, completion)
	_case_tl_tree_plus_fail_hidden(res, completion)
	_case_tl_tree_slot_foot(res, completion)
	_case_tl_tree_plus_spine(res, completion)
	_case_tl_tree_plus_before_final(res, completion)
	_case_tl_tree_cap(res, completion)
	_case_tl_tree_orphan(res, completion)
	_case_tl_tree_badge(res, completion)
	_case_tl_tree_collapse_kept(res, completion)
	_case_tl_tree_move_subtree(res, completion)
	_case_tl_tree_remove_childless(res, completion)
	_case_tl_tree_remove_promote(res, completion)
	_case_tl_tree_remove_branch(res, completion)
	_case_tl_tree_branch_min(res, completion)
	_case_tl_tree_tidy(res, completion)
	_case_tl_tree_drop_reparent(res, completion)
	_case_tl_tree_drop_next_reparent(res, completion)
	_case_tl_tree_drop_own_refused(res, completion)
	_case_tl_tree_drop_last_refused(res, completion)
	_case_tl_tree_runs_reparent(res, completion)
	_case_tl_tree_build_header(res, completion)
	_case_tl_tree_width(res, completion)
	await _case_tl_tree_module_grid(res, completion)
	await _case_tl_tree_ghost_lead(res, completion)
	await _case_tl_tree_press_drag(res, completion)
	_case_tl_tree_drop_half(res, completion)
	_case_tl_tree_drop_half_clear(res, completion)
	_case_tl_move_sibling_edges(res, completion)
	_case_tl_move_note(res, completion)
	_case_tl_load_selection(res, completion)
	await _case_tl_detail_fit(res, completion)
	_case_tl_drop_already(res, completion)
	_case_tl_cap_ghost_tip(res, completion)
	_case_tl_remove_danger(res, completion)
	_case_review_timeline_new_checks(res)
	_case_review_timeline_new_mishaps(res)


static func _case_tl_fresh_two_steps(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "")
	BuilderPageTests._same(res, "tl_fresh_two_steps", "%s | %s | %s %s %s | %s | %s '%s' | %s" % [_tl_ids(tl), tl.is_fresh(),
		_tl_fail(tl, 0).button_pressed, _tl_fail(tl, 1).button_pressed, _tl_fail(tl, 1).disabled,
		_tl_name(tl, 0).selected, page.is_complete(), page.completion_text(), page.status_text()],
		"a b | true | false true true | none | false '' | " + CompletionPage.TIMELINE_EMPTY_TEXT)


static func _case_tl_unnamed_step_survives_previous(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "")
	_tl_name(tl, 1).select(&"Battle", true)
	BuilderPageTests._same(res, "tl_unnamed_step_survives_previous", "%s | %s | %s" % [page.completion_text(),
		page.is_complete(),
		page.status_text()], "a=event: ; b=event:Battle fail time=60 | false | Timeline: Step a: pick an event or a check")


static func _case_tl_add_step_moves_fail(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	tl.get_node(^"%AddButton").pressed.emit()
	var at: int = tl.selected_index()
	BuilderPageTests._same(res, "tl_add_step_moves_fail", "%s | %s %s %s %s | %d" % [page.completion_text(),
		_tl_fail(tl, 1).button_pressed, _tl_fail(tl, 1).disabled, _tl_fail(tl, 2).button_pressed, _tl_fail(tl, 2).disabled,
		at], "a=event:Battle time=60 ; b=event: ; c=check:Poison Vial fail | false false true true | 1")


static func _case_tl_add_step_disabled_at_max(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(11))
	var below: bool = tl.get_node(^"%AddButton").disabled
	var full: String = _tl_chain(12)
	tl = _tl_load(page, full)
	var at_max: bool = tl.get_node(^"%AddButton").disabled
	tl.get_node(^"%AddButton").pressed.emit()
	BuilderPageTests._same(res, "tl_add_step_disabled_at_max", "%s %s %d %s" % [below, at_max, tl.steps().size(),
		page.completion_text() == full], "false true 12 true")


static func _case_tl_add_branch_failure(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var bad: Array[String] = []
	tl.get_node(^"%BranchButton").pressed.emit()
	BuilderPageTests._expect(bad, "first", page.completion_text(),
		"a=event:Battle time=60 ; b=event: if a.failure ; c=check:Poison Vial fail")
	BuilderPageTests._expect(bad, "first when", _tl_when(tl, 1).selected, &"if:a.failure")
	tl.select_step(0)
	tl.get_node(^"%BranchButton").pressed.emit()
	BuilderPageTests._expect(bad, "second", page.completion_text(),
		"a=event:Battle time=60 ; b1=event: if a.failure ; b2=event: if a.failure ; c=check:Poison Vial fail")
	BuilderPageTests._expect(bad, "selected", tl.selected_index(), 2)
	BuilderPageTests._verdict(res, "tl_add_branch_failure", bad)


static func _case_tl_add_branch_success_when_flagged(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle fail time=60 ; b=check:Poison Vial fail")
	tl.get_node(^"%BranchButton").pressed.emit()
	BuilderPageTests._same(res, "tl_add_branch_success_when_flagged", "%s | %s" % [page.completion_text(),
		_tl_when(tl, 1).button_text()],
		"a=event:Battle fail time=60 ; b=event: if a.success ; c=check:Poison Vial fail | a succeeds")


static func _case_tl_add_branch_disabled_on_last(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var first: bool = tl.get_node(^"%BranchButton").disabled
	tl.select_step(1)
	var last: bool = tl.get_node(^"%BranchButton").disabled
	tl.get_node(^"%BranchButton").pressed.emit()
	BuilderPageTests._same(res, "tl_add_branch_disabled_on_last", "%s %s %s" % [first, last,
		page.completion_text() == TL_VALID],
		"false true true")


static func _case_tl_remove_resets_when(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	tl.get_node(^"%RemoveButton").pressed.emit()
	var held: bool = page.completion_text() == TL_WAIT
	tl._on_delete_choice("promote")
	BuilderPageTests._same(res, "tl_remove_resets_when", "%s %s | %s | %s" % [held, page.completion_text(),
		_tl_when(tl, 0).selected,
		page.status_text()], "true a=event:Battle time=60 ; b=check:Poison Vial fail | always | "
		+ CompletionPage.PROMOTED_TEXT % "a")


static func _case_tl_remove_min_disabled(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var at_min: bool = tl.get_node(^"%RemoveButton").disabled
	tl.get_node(^"%RemoveButton").pressed.emit()
	var kept: bool = page.completion_text() == TL_VALID
	tl.get_node(^"%AddButton").pressed.emit()
	BuilderPageTests._same(res, "tl_remove_min_disabled", "%s %s %s" % [at_min, kept, tl.get_node(^"%RemoveButton").disabled],
		"true true false")


static func _case_tl_remove_last_new_last_fails(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	tl.select_step(2)
	var asked: String = _tl_remove(tl, page)
	var note: String = page.status_text()
	BuilderPageTests._same(res, "tl_remove_last_new_last_fails", "%s | %s | %s %s | %s" % [asked, page.completion_text(),
		_tl_fail(tl, 1).button_pressed, _tl_fail(tl, 1).disabled, note],
		"asked true held true | a=event:Battle time=60 ; b=event:Battle fail time=60 | true true | "
		+ CompletionPage.LAST_MOVED_TEXT % ["c", "b"])


static func _case_tl_remove_no_waiter_no_note(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	tl.select_step(1)
	var asked: String = _tl_remove(tl, page)
	BuilderPageTests._same(res, "tl_remove_no_waiter_no_note", "%s | %s | %s" % [asked, page.completion_text(),
		page.status_text().contains(CompletionPage.REMOVED_TEXT % "b")],
		"asked true held true | a=event:Battle time=60 ; b=check:Poison Vial fail | false")


static func _case_tl_move_refused(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	var hits := TestFixtures.count_signal(page.changed)
	tl.select_step(1)
	tl.get_node(^"%UpButton").pressed.emit()
	var up_note: String = page.status_text()
	tl.select_step(0)
	tl.get_node(^"%DownButton").pressed.emit()
	hits.stop()
	BuilderPageTests._same(res, "tl_move_refused", "%s | %s | %s %d" % [up_note, page.status_text(),
		page.completion_text() == TL_WAIT,
		hits.count], "%s | %s | true 0" % [CompletionPage.MOVE_REFUSED_TEXT % ["b", "a"], CompletionPage.LAST_STAYS_TEXT % "c"])


static func _case_tl_move_into_last_refused(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	var hits := TestFixtures.count_signal(page.changed)
	tl.select_step(1)
	tl.get_node(^"%DownButton").pressed.emit()
	hits.stop()
	BuilderPageTests._same(res, "tl_move_into_last_refused", "%s | %s %d" % [page.status_text(),
		page.completion_text() == TL_WAIT,
		hits.count], "%s | true 0" % (CompletionPage.BRANCH_END_TEXT % ["b", "a"]))


static func _case_tl_move_ok_renumber(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=check:Poison Vial ; c=event:Battle fail time=120")
	var bad: Array[String] = []
	tl.get_node(^"%DownButton").pressed.emit()
	BuilderPageTests._expect(bad, "down", page.completion_text(),
		"a=check:Poison Vial ; b=event:Battle time=60 ; c=event:Battle fail time=120")
	BuilderPageTests._expect(bad, "down selected", tl.selected_index(), 1)
	tl.select_step(2)
	tl.get_node(^"%UpButton").pressed.emit()
	BuilderPageTests._expect(bad, "last up refused", "%s | %s" % [page.completion_text(), page.status_text()],
		"a=check:Poison Vial ; b=event:Battle time=60 ; c=event:Battle fail time=120 | "
		+ CompletionPage.LAST_STAYS_TEXT % "c")
	BuilderPageTests._expect(bad, "moved free", "%s %s" % [_tl_fail(tl, 1).button_pressed, _tl_fail(tl, 1).disabled],
		"false false")
	BuilderPageTests._expect(bad, "last locked", "%s %s" % [_tl_fail(tl, 2).button_pressed, _tl_fail(tl, 2).disabled],
		"true true")
	BuilderPageTests._verdict(res, "tl_move_ok_renumber", bad)


static func _case_tl_last_fail_locked(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var box: CheckBox = _tl_fail(tl, 1)
	var hits := TestFixtures.count_signal(page.changed)
	box.button_pressed = false
	hits.stop()
	BuilderPageTests._same(res, "tl_last_fail_locked", "%s %s | %s %s | %s %d" % [box.button_pressed, box.disabled,
		_tl_when(tl, 1).disabled, _tl_when(tl, 1).selected, page.completion_text() == TL_VALID, hits.count],
		"true true | true always | true 0")


static func _case_tl_fail_on_with_failure_dependents(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	var bad: Array[String] = []
	var hits := TestFixtures.count_signal(page.changed)
	_tl_fail(tl, 0).button_pressed = true
	BuilderPageTests._expect(bad, "refused", page.status_text(), CompletionPage.FAIL_REFUSED_TEXT % ["b", "a", "a"])
	BuilderPageTests._expect(bad, "box", _tl_fail(tl, 0).button_pressed, false)
	BuilderPageTests._expect(bad, "cell", page.completion_text(), TL_WAIT)
	BuilderPageTests._expect(bad, "silent", hits.count, 0)
	_tl_when(tl, 1).select(&"if:a.success", true)
	_tl_fail(tl, 0).button_pressed = true
	BuilderPageTests._expect(bad, "success waiter", page.completion_text(),
		"a=event:Battle fail time=60 ; b=event:Battle if a.success time=60 ; c=check:Poison Vial fail")
	BuilderPageTests._expect(bad, "notifies", hits.count, 2)
	hits.stop()
	BuilderPageTests._verdict(res, "tl_fail_on_with_failure_dependents", bad)


static func _case_tl_when_options_earlier_only(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle time=60 ; c=check:Poison Vial fail")
	BuilderPageTests._same(res, "tl_when_options_earlier_only",
		"%s | %s | %s" % [", ".join(BuilderPageTests._keys(_tl_when(tl, 0))),
		", ".join(BuilderPageTests._option_labels(_tl_when(tl, 1))),
		", ".join(BuilderPageTests._keys(_tl_when(tl, 2)))],
		"always | Always, a succeeds, a fails | always, if:a.success, if:a.failure, if:b.success, if:b.failure")


static func _case_tl_when_hides_dead_branch(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle fail time=60 ; b=event:Battle time=60 ; c=check:Poison Vial fail")
	BuilderPageTests._same(res, "tl_when_hides_dead_branch",
		"%s | %s" % [", ".join(BuilderPageTests._keys(_tl_when(tl, 1))),
		", ".join(BuilderPageTests._keys(_tl_when(tl, 2)))],
		"always, if:a.success | always, if:a.success, if:b.success, if:b.failure")


static func _case_tl_kind_switch_clears(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle role=Leader time=90 cons=hp -1 ; b=check:Poison Vial fail")
	_tl_kind(tl, 0, "check").button_pressed = true
	BuilderPageTests._same(res, "tl_kind_switch_clears", "%s | %s %s" % [page.completion_text(), _tl_name(tl, 0).selected,
		_tl_kind(tl, 0, "check").button_pressed], "a=check: role=Leader ; b=check:Poison Vial fail | none true")


static func _case_tl_event_pick_time_default(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "")
	var bad: Array[String] = []
	_tl_name(tl, 0).select(&"Battle", true)
	BuilderPageTests._expect(bad, "battle", page.completion_text(), "a=event:Battle time=60 ; b=event: fail")
	BuilderPageTests._expect(bad, "shown", tl.get_node(^"%Duration").minutes(), 60)
	tl.get_node(^"%Duration").stepper._move(1)
	_tl_name(tl, 0).select(&"Chase", true)
	BuilderPageTests._expect(bad, "kept time", page.completion_text(), "a=event:Chase time=120 ; b=event: fail")
	BuilderPageTests._verdict(res, "tl_event_pick_time_default", bad)


static func _case_tl_event_step_no_time_shows_default(res: Dictionary, page: CompletionPage) -> void:
	var cell: String = "a=event:Battle ; b=check:Poison Vial fail"
	var tl: TimelineEditor = _tl_load(page, cell)
	var loaded: String = "%d %d %s %s" % [(tl.steps()[0] as TimelineGrammar.Step).time, tl.get_node(^"%Duration").minutes(),
		page.completion_text() == cell, page.is_complete()]
	tl.get_node(^"%RoleDropdown").select(&"Leader", true)
	BuilderPageTests._same(res, "tl_event_step_no_time_shows_default", "%s | %s" % [loaded, page.completion_text()],
		"60 60 true true | a=event:Battle role=Leader time=60 ; b=check:Poison Vial fail")


static func _case_tl_cfg_per_step(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Chase time=60 ; b=event:Chase fail time=60")
	var bad: Array[String] = []
	var vehicle: ToolBevelButton = tl.get_node(^"%ConfigPanel").button("chase", "vehicle")
	if vehicle != null:
		BuilderPageTests._click(vehicle)
	BuilderPageTests._expect(bad, "first", page.completion_text(),
		"a=event:Chase time=60 cfg=chase=vehicle,chasing=mercs ; b=event:Chase fail time=60")
	tl.select_step(1)
	var foot: ToolBevelButton = tl.get_node(^"%ConfigPanel").button("chase", "foot")
	BuilderPageTests._expect(bad, "second shows default", foot != null and foot.button_pressed, true)
	var target: ToolBevelButton = tl.get_node(^"%ConfigPanel").button("chasing", "target")
	if target != null:
		BuilderPageTests._click(target)
	BuilderPageTests._expect(bad, "second", page.completion_text(),
		"a=event:Chase time=60 cfg=chase=vehicle,chasing=mercs ; b=event:Chase fail time=60 cfg=chase=foot,chasing=target")
	tl.select_step(0)
	BuilderPageTests._expect(bad, "first shown", tl.get_node(^"%ConfigPanel").config(), "chase=vehicle; chasing=mercs")
	BuilderPageTests._verdict(res, "tl_cfg_per_step", bad)


static func _case_tl_cons_per_step(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle fail time=60")
	tl.get_node(^"%Steppers").stepper("hp")._move(-1)
	var first: String = page.completion_text()
	tl.select_step(1)
	var second: int = int(tl.get_node(^"%Steppers").values().get("hp", 0))
	tl.select_step(0)
	BuilderPageTests._same(res, "tl_cons_per_step", "%s | %d %d" % [first, second,
		int(tl.get_node(^"%Steppers").values().get("hp", 0))],
		"a=event:Battle time=60 cons=hp -1 ; b=event:Battle fail time=60 | 0 -1")


static func _case_tl_reward_row(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=check:Poison Vial ; b=event:Battle time=60 ; c=check:Poison Vial fail")
	var bad: Array[String] = []
	var row: Control = tl.get_node(^"%RewardDropdown").get_parent() as Control
	tl.select_step(0)
	BuilderPageTests._expect(bad, "check shown", row.visible, true)
	BuilderPageTests._expect(bad, "check enabled", tl.get_node(^"%RewardDropdown").disabled, false)
	BuilderPageTests._expect(bad, "options",
		", ".join(BuilderPageTests._keys(tl.get_node(^"%RewardDropdown") as ToolOptionDropdown)),
		"none, next, forward")
	tl.select_step(1)
	BuilderPageTests._expect(bad, "event hidden", row.visible, false)
	tl.select_step(2)
	BuilderPageTests._expect(bad, "last shown", row.visible, true)
	BuilderPageTests._expect(bad, "last disabled", tl.get_node(^"%RewardDropdown").disabled, true)
	BuilderPageTests._expect(bad, "last none", tl.get_node(^"%RewardDropdown").selected, TimelineEditor.REWARD_NONE_KEY)
	BuilderPageTests._expect(bad, "last tip", (tl.get_node(^"%RewardDropdown").get_node(^"Toggle") as Button).tooltip_text,
		TimelineEditor.REWARD_LAST_TIP)
	BuilderPageTests._verdict(res, "tl_reward_row", bad)


static func _case_tl_reward_pick(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=check:Poison Vial ; b=event:Battle fail time=60")
	var bad: Array[String] = []
	tl.select_step(0)
	var hits := TestFixtures.count_signal(page.changed)
	tl.get_node(^"%RewardDropdown").select(&"forward", true)
	hits.stop()
	BuilderPageTests._expect(bad, "cell", page.completion_text(),
		"a=check:Poison Vial reward=forward ; b=event:Battle fail time=60")
	BuilderPageTests._expect(bad, "edits", hits.count, 1)
	_tl_kind(tl, 0, "event").button_pressed = true
	BuilderPageTests._expect(bad, "event clears", page.completion_text().contains("reward"), false)
	BuilderPageTests._expect(bad, "step clear", (tl.steps()[0] as TimelineGrammar.Step).reward, "")
	BuilderPageTests._verdict(res, "tl_reward_pick", bad)


static func _case_tl_unsavory_row(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=check:Poison Vial ; b=event:Battle time=60 ; c=check:Poison Vial fail")
	var bad: Array[String] = []
	var slider: ToolPixelSlider = tl.get_node(^"%UnsavorySlider") as ToolPixelSlider
	var row: Control = slider.get_parent() as Control
	var caption: Label = row.get_child(0) as Label
	var shown: Label = row.get_child(2) as Label
	tl.select_step(0)
	BuilderPageTests._expect(bad, "caption", caption.text, "Unsavory")
	BuilderPageTests._expect(bad, "curve", slider.curve is UnsavoryCurve, true)
	BuilderPageTests._expect(bad, "range", "%d %d" % [roundi(slider.min_value), roundi(slider.max_value)], "0 100")
	BuilderPageTests._expect(bad, "label", shown.text, "0%")
	BuilderPageTests._expect(bad, "check shown", row.visible, true)
	tl.select_step(1)
	BuilderPageTests._expect(bad, "event hidden", row.visible, false)
	tl.select_step(2)
	BuilderPageTests._expect(bad, "last shown", row.visible, true)
	BuilderPageTests._verdict(res, "tl_unsavory_row", bad)


static func _case_tl_unsavory_pick(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=check:Poison Vial ; b=event:Battle fail time=60")
	var bad: Array[String] = []
	tl.select_step(0)
	var hits := TestFixtures.count_signal(page.changed)
	tl.get_node(^"%UnsavorySlider")._apply(40.0)
	hits.stop()
	BuilderPageTests._expect(bad, "cell", page.completion_text(),
		"a=check:Poison Vial unsavory=40 ; b=event:Battle fail time=60")
	BuilderPageTests._expect(bad, "edits", hits.count, 1)
	BuilderPageTests._expect(bad, "step", (tl.steps()[0] as TimelineGrammar.Step).unsavory, 40)
	tl = _tl_load(page, "a=check:Poison Vial unsavory=25 ; b=check:Poison Vial unsavory=70 fail")
	var shown: Label = tl.get_node(^"%UnsavorySlider").get_parent().get_child(2) as Label
	BuilderPageTests._expect(bad, "first", "%d %s" % [roundi(tl.get_node(^"%UnsavorySlider").value), shown.text], "25 25%")
	tl.select_step(1)
	BuilderPageTests._expect(bad, "second", "%d %s" % [roundi(tl.get_node(^"%UnsavorySlider").value), shown.text], "70 70%")
	tl.select_step(0)
	BuilderPageTests._expect(bad, "back", "%d %s" % [roundi(tl.get_node(^"%UnsavorySlider").value), shown.text], "25 25%")
	_tl_kind(tl, 0, "event").button_pressed = true
	BuilderPageTests._expect(bad, "event clears", (tl.steps()[0] as TimelineGrammar.Step).unsavory, 0)
	BuilderPageTests._verdict(res, "tl_unsavory_pick", bad)


static func _case_tl_mishap(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "")
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "chance row hidden on event", tl.get_node(^"%ChanceRow").visible, false)
	_tl_kind(tl, 0, "mishap").button_pressed = true
	BuilderPageTests._expect(bad, "default chance", (tl.steps()[0] as TimelineGrammar.Step).chance, 25)
	BuilderPageTests._expect(bad, "row shown", tl.get_node(^"%ChanceRow").visible, true)
	BuilderPageTests._expect(bad, "slider", roundi(tl.get_node(^"%ChanceSlider").value), 25)
	BuilderPageTests._expect(bad, "names", ", ".join(BuilderPageTests._keys(_tl_name(tl, 0))),
		"none, Tavern Brawl, Ambush, Kidnapping")
	_tl_name(tl, 0).select(&"Tavern Brawl", true)
	BuilderPageTests._expect(bad, "pick", page.completion_text(), "a=mishap:Tavern Brawl chance=25 time=60 ; b=event: fail")
	var hits := TestFixtures.count_signal(page.changed)
	tl.get_node(^"%ChanceSlider")._apply(60.0)
	hits.stop()
	BuilderPageTests._expect(bad, "moved", page.completion_text(), "a=mishap:Tavern Brawl chance=60 time=60 ; b=event: fail")
	BuilderPageTests._expect(bad, "edits", hits.count, 1)
	BuilderPageTests._expect(bad, "label",
		(tl.get_node(^"%ChanceSlider").get_parent().get_child(tl.get_node(^"%ChanceSlider").get_index() + 1) as Label).text, "60%")
	BuilderPageTests._expect(bad, "tag", _tl_tree(tl).node(0).tags_text().contains("60%"), true)
	BuilderPageTests._expect(bad, "complete", page.is_complete(), false)
	_tl_kind(tl, 0, "event").button_pressed = true
	BuilderPageTests._expect(bad, "event clears", "%d %s" % [(tl.steps()[0] as TimelineGrammar.Step).chance,
		page.completion_text().contains("chance=")], "0 false")
	BuilderPageTests._expect(bad, "row hidden again", tl.get_node(^"%ChanceRow").visible, false)
	BuilderPageTests._expect(bad, "tag gone", _tl_tree(tl).node(0).tags_text().contains("%"), false)
	BuilderPageTests._verdict(res, "tl_mishap", bad)


static func _case_tl_role_list(res: Dictionary, page: CompletionPage) -> void:
	var roles: Array[String] = ["Support", "Assassin", "Bogus", "Guide", "Leader"]
	page.load_draft(_tl_draft(TL_VALID, roles, []))
	var dropdown: ToolOptionDropdown = page.timeline_panel.editor().get_node(^"%RoleDropdown") as ToolOptionDropdown
	BuilderPageTests._same(res, "tl_role_list", "%s | %s" % [", ".join(BuilderPageTests._keys(dropdown)),
		dropdown.button_text()],
		"any, Leader, Support, Assassin, Guide | Any (best suited)")


static func _case_tl_role_stale_blocks(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle role=Driver time=60 ; b=check:Poison Vial fail")
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "selected", tl.get_node(^"%RoleDropdown").selected, &"stale:Driver")
	BuilderPageTests._expect(bad, "shown", tl.get_node(^"%RoleDropdown").button_text(), "Driver (not on page 1)")
	BuilderPageTests._expect(bad, "blocked", page.is_complete(), false)
	BuilderPageTests._expect(bad, "status", page.status_text(), CompletionPage.STALE_ROLE_TEXT % ["a", "Driver"])
	tl.get_node(^"%RoleDropdown").select(&"Leader", true)
	BuilderPageTests._expect(bad, "picked", "%s | %s" % [page.completion_text(), page.is_complete()],
		"a=event:Battle role=Leader time=60 ; b=check:Poison Vial fail | true")
	BuilderPageTests._verdict(res, "tl_role_stale_blocks", bad)


static func _case_tl_unknown_names_pass(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Mystery time=60 ; b=check:Nothing Here fail")
	BuilderPageTests._same(res, "tl_unknown_names_pass", "%s | %s %s | %s | %s" % [page.is_complete(), _tl_name(tl, 0).selected,
		_tl_name(tl, 0).button_text(), _tl_name(tl, 1).selected, page.status_text()],
		"true | unknown:Mystery Mystery (not in sheet) | unknown:Nothing Here | "
		+ CompletionPage.STEP_EVENT_UNKNOWN_TEXT % ["a", "Mystery"] + "\n"
		+ CompletionPage.STEP_CHECK_UNKNOWN_TEXT % ["b", "Nothing Here"])


#A Checks.tsv row whose name holds ";" is listed disabled with its reason and cannot be picked.
static func _case_tl_name_disabled_rule(res: Dictionary, page: CompletionPage) -> void:
	var path: String = ContractBuilderData.checks_path
	if not BuilderPageTests._checks_scratch(res, "tl_name_disabled_rule"):
		return
	var bad: Array[String] = []
	var result: Dictionary = TsvRowWriter.append_row(path, _tl_row(TL_BAD_NAME))
	BuilderPageTests._expect(bad, "append", bool(result.get("ok", false)), true)
	var cell: String = "a=check:Poison Vial ; b=event:Battle fail time=60"
	var tl: TimelineEditor = _tl_load(page, cell)
	var opt: Dictionary = _option(_tl_name(tl, 0), BuilderPageTests._sheet_key(TL_BAD_NAME))
	BuilderPageTests._expect(bad, "listed", "%s | %s" % [opt.get("enabled", true), opt.get("reason", "")],
		"false | Cannot be a step: holds ;")
	_tl_name(tl, 0).select(BuilderPageTests._sheet_key(TL_BAD_NAME), true)
	BuilderPageTests._expect(bad, "refused", "%s | %s" % [_tl_name(tl, 0).selected, page.completion_text() == cell],
		"sheet:Poison Vial | true")
	BuilderPageTests._verdict(res, "tl_name_disabled_rule", bad)


static func _case_tl_load_valid_verbatim(res: Dictionary, page: CompletionPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	_tl_load(page, TL_LOOSE)
	hits.stop()
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._same(res, "tl_load_valid_verbatim", "%s | %s | %s %d | %s" % [page.completion_text(), out.completion,
		page.is_complete(), hits.count, page.status_text()],
		"%s | %s | true 0 | %s" % [TL_LOOSE, TL_LOOSE, CompletionPage.LAST_STEP_TEXT % "a"])


static func _case_tl_first_edit_canonical(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_LOOSE)
	tl.get_node(^"%RoleDropdown").select(&"Leader", true)
	BuilderPageTests._same(res, "tl_first_edit_canonical", page.completion_text(),
		"a=event:Battle role=Leader time=60 ; b=check:Poison Vial fail")


static func _case_tl_load_rule_error_kept(res: Dictionary, page: CompletionPage) -> void:
	var cell: String = "a=event:Battle time=60 ; b=event:Battle if c.success time=60 ; c=check:Poison Vial fail"
	var tl: TimelineEditor = _tl_load(page, cell)
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._same(res, "tl_load_rule_error_kept", "%s %s | %s | %s %s | %s" % [out.completion == cell,
		page.is_complete(),
		_tl_when(tl, 1).selected, _tl_when(tl, 1).button_text(), _tl_when(tl, 1).disabled,
		page.status_text()], "true false | invalid:c.success | c succeeds (invalid) false | "
		+ CompletionPage.TIMELINE_ERROR_TEXT % "Step b: if names c, which is not an earlier step")


static func _case_tl_load_bad_kept(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_BAD)
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._same(res, "tl_load_bad_kept", "%s %s | %s %s %s | %s" % [out.completion == TL_BAD, page.is_complete(),
		tl.get_node(^"%StartButton").visible, tl.get_node(^"%AddButton").disabled, tl.get_node(^"%RemoveButton").disabled,
		page.status_text()],
		"true false | true true true | " + CompletionPage.TIMELINE_BAD_TEXT % [TL_BAD,
		TimelineGrammar.syntax_error(TL_BAD)])


static func _case_tl_start_over(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_BAD)
	var hits := TestFixtures.count_signal(page.changed)
	tl.get_node(^"%StartButton").pressed.emit()
	hits.stop()
	BuilderPageTests._same(res, "tl_start_over", "'%s' %d | %s %s %s | %s" % [page.completion_text(), hits.count, _tl_ids(tl),
		tl.is_fresh(), tl.get_node(^"%StartButton").visible, page.status_text()],
		"'' 1 | a b true false | " + CompletionPage.TIMELINE_EMPTY_TEXT)


static func _case_tl_next_gate(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "")
	var marks: Array[String] = [str(page.is_complete())]
	_tl_name(tl, 0).select(&"Battle", true)
	marks.append(str(page.is_complete()))
	_tl_kind(tl, 1, "check").button_pressed = true
	marks.append(str(page.is_complete()))
	_tl_name(tl, 1).select(BuilderPageTests._sheet_key(BuilderPageTests.POISON_VIAL), true)
	marks.append(str(page.is_complete()))
	BuilderPageTests._same(res, "tl_next_gate", "%s | %s" % [" ".join(marks), page.completion_text()],
		"false false false true | a=event:Battle time=60 ; b=check:Poison Vial fail")


static func _case_tl_status_lines_joined(res: Dictionary, page: CompletionPage) -> void:
	_tl_load(page, "a=event:Chase time=60 ; b=event:Mystery role=Driver time=1441 ; c=check:Nothing fail")
	var want: Array[String] = [CompletionPage.STEP_PLANNED_TEXT % ["a", "Chase"],
		CompletionPage.STEP_EVENT_UNKNOWN_TEXT % ["b", "Mystery"], CompletionPage.STALE_ROLE_TEXT % ["b", "Driver"],
		CompletionPage.STEP_TIME_TEXT % ["b", 1441], CompletionPage.STEP_CHECK_UNKNOWN_TEXT % ["c", "Nothing"]]
	var joined: String = page.status_text()
	_tl_load(page, TL_VALID)
	BuilderPageTests._same(res, "tl_status_lines_joined", "%s | %s" % [joined == "\n".join(want), page.status_text()],
		"true | " + CompletionPage.LAST_STEP_TEXT % "b")


static func _case_tl_one_notify_per_action(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "")
	var hits := TestFixtures.count_signal(page.changed)
	var marks: Array[int] = []
	_tl_name(tl, 0).select(&"Battle", true)
	marks.append(hits.count)
	tl.get_node(^"%AddButton").pressed.emit()
	marks.append(hits.count)
	tl.select_step(0)
	tl.get_node(^"%BranchButton").pressed.emit()
	marks.append(hits.count)
	tl.get_node(^"%RemoveButton").pressed.emit()
	tl._on_remove_choice("remove")
	marks.append(hits.count)
	tl.get_node(^"%UpButton").pressed.emit()
	marks.append(hits.count)
	_tl_kind(tl, 0, "check").button_pressed = true
	marks.append(hits.count)
	tl.get_node(^"%RoleDropdown").select(&"Leader", true)
	marks.append(hits.count)
	tl.select_step(1)
	tl.get_node(^"%Duration").stepper._move(1)
	marks.append(hits.count)
	tl.get_node(^"%Steppers").stepper("hp")._move(-1)
	marks.append(hits.count)
	_tl_fail(tl, 2).button_pressed = false
	marks.append(hits.count)
	hits.stop()
	BuilderPageTests._same(res, "tl_one_notify_per_action", "%s | %s" % [BuilderPageTests._steps(marks),
		page.completion_text()],
		"1 1 1 1 1 1 1 1 1 0 | a=check: role=Leader ; b=event:Battle time=120 cons=hp -1 ; c=event: fail")


static func _case_tl_load_silent(res: Dictionary, page: CompletionPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	for cell: String in ["", TL_VALID, TL_WAIT, TL_BAD, "a=event:Battle ; b=event:Battle if c.success fail"]:
		_tl_load(page, cell)
	hits.stop()
	BuilderPageTests._same(res, "tl_load_silent", hits.count, 0)


static func _case_tl_clear_to_check(res: Dictionary, page: CompletionPage) -> void:
	var draft: ContractDraft = _tl_draft(TL_VALID, [], [_tl_row("Interrogate")])
	draft.style = "check"
	page.load_draft(draft)
	var out: ContractDraft = _tl_draft("stale", [], [_tl_row("Stale")])
	page.store_draft(out)
	BuilderPageTests._same(res, "tl_clear_to_check", "'%s' %d %d | %s" % [out.completion, page.timeline_panel.checks().size(),
		out.timeline_checks.size(), page.status_text()], "'' 0 0 | " + CompletionPage.TIMELINE_CLEARED_TEXT % "check")


static func _case_tl_clear_to_event(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", TL_VALID, "", 0, ""))
	BuilderPageTests._same(res, "tl_clear_to_event", "%s | %s" % [BuilderPageTests._stored_event(page),
		page.status_text().begins_with(CompletionPage.TIMELINE_CLEARED_TEXT % "event")], " |  | 0 |  | true")


static func _case_tl_clear_to_blank(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._completion_draft("", TL_VALID, []))
	BuilderPageTests._same(res, "tl_clear_to_blank", "'%s' | %s" % [page.completion_text(), page.status_text()],
		"'' | %s\n%s" % [CompletionPage.TIMELINE_CLEARED_TEXT % "blank", CompletionPage.NO_STYLE_TEXT])


static func _case_tl_clear_keeps_plain_text(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("event", "Event:Battle", "", 60, ""))
	BuilderPageTests._same(res, "tl_clear_keeps_plain_text", "%s | %s" % [page.completion_text(),
		page.status_text().contains("Timeline cleared")], "Event:Battle | false")


static func _case_tl_clear_row_time(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("timeline", "", "", 90, "hp -1"))
	BuilderPageTests._same(res, "tl_clear_row_time", "%s | %s" % [BuilderPageTests._stored_event(page), page.status_text()],
		" |  | 0 |  | " + CompletionPage.ROW_CLEARED_TEXT)


static func _case_tl_clear_row_time_after_check(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(BuilderPageTests._event_draft("timeline", "check:" + BuilderPageTests.POISON_VIAL, "", 120, "hp -1"))
	BuilderPageTests._same(res, "tl_clear_row_time_after_check", "%s | %s" % [BuilderPageTests._stored_event(page),
		page.status_text()],
		" |  | 0 |  | " + CompletionPage.CLEARED_TEXT % "timeline")


static func _case_tl_unused_pending_dropped(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(_tl_draft("a=event:Battle time=60 ; b=check:Interrogate fail", [],
		[_tl_row("Interrogate"), _tl_row("Unused")]))
	var tl: TimelineEditor = page.timeline_panel.editor()
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._same(res, "tl_unused_pending_dropped", "%s %s | %s | %s" % [_tl_name(tl, 1).selected,
		_tl_name(tl, 1).button_text(), BuilderPageTests._tl_row_names(out.timeline_checks), page.status_text()],
		"new:Interrogate Interrogate (new) | Interrogate | " + CompletionPage.LAST_STEP_TEXT % "b")


static func _case_tl_pending_kept_while_unreadable(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(_tl_draft(TL_BAD, [], [_tl_row("Interrogate"), _tl_row("Unused")]))
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._same(res, "tl_pending_kept_while_unreadable", "%s | %s" % [out.completion == TL_BAD,
		BuilderPageTests._tl_row_names(out.timeline_checks)], "true | Interrogate, Unused")


static func _case_tl_id_type_ok(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var hits := TestFixtures.count_signal(page.changed)
	BuilderPageTests._submit(tl.get_node(^"%IdEdit") as LineEdit, "fight")
	hits.stop()
	BuilderPageTests._same(res, "tl_id_type_ok", "%s | %s %s %d" % [page.completion_text(), _tl_tree(tl).node(0).id_label.text,
		tl.get_node(^"%IdEdit").text,
		hits.count], "fight=event:Battle time=60 ; a=check:Poison Vial fail | fight fight 1")


static func _case_tl_id_unsubmitted_commits_on_select(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var hits := TestFixtures.count_signal(page.changed)
	tl.get_node(^"%IdEdit").text = "fight"
	tl.select_step(1)
	hits.stop()
	BuilderPageTests._same(res, "tl_id_unsubmitted_commits_on_select", "%s | %d %d" % [page.completion_text(),
		tl.selected_index(),
		hits.count], "fight=event:Battle time=60 ; a=check:Poison Vial fail | 1 1")


static func _case_tl_id_refused_keeps_old(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var bad: Array[String] = []
	var hits := TestFixtures.count_signal(page.changed)
	BuilderPageTests._submit(tl.get_node(^"%IdEdit") as LineEdit, "if")
	BuilderPageTests._expect(bad, "reserved", page.status_text(), CompletionPage.ID_REFUSED_TEXT % ["if",
		"if is a reserved word", "a"])
	BuilderPageTests._expect(bad, "field", tl.get_node(^"%IdEdit").text, "a")
	BuilderPageTests._submit(tl.get_node(^"%IdEdit") as LineEdit, "c")
	BuilderPageTests._expect(bad, "auto", page.status_text(), CompletionPage.ID_REFUSED_TEXT % ["c",
		TimelineGrammar.ID_AUTO_TEXT % "c", "a"])
	BuilderPageTests._submit(tl.get_node(^"%IdEdit") as LineEdit, "x y")
	BuilderPageTests._expect(bad, "form", page.status_text(), CompletionPage.ID_REFUSED_TEXT % ["x y",
		TimelineGrammar.ID_FORM_TEXT,
		"a"])
	hits.stop()
	BuilderPageTests._expect(bad, "cell", page.completion_text(), TL_VALID)
	BuilderPageTests._expect(bad, "silent", hits.count, 0)
	BuilderPageTests._verdict(res, "tl_id_refused_keeps_old", bad)


static func _case_tl_id_clear_returns_auto(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "fight=event:Battle time=60 ; a=check:Poison Vial fail")
	var hits := TestFixtures.count_signal(page.changed)
	BuilderPageTests._submit(tl.get_node(^"%IdEdit") as LineEdit, "")
	hits.stop()
	BuilderPageTests._same(res, "tl_id_clear_returns_auto", "%s | %s %d" % [page.completion_text(),
		tl.get_node(^"%IdEdit").text, hits.count], TL_VALID + " | a 1")


static func _case_tl_id_rename_updates_when(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	BuilderPageTests._submit(tl.get_node(^"%IdEdit") as LineEdit, "fight")
	BuilderPageTests._same(res, "tl_id_rename_updates_when", "%s | %s %s | %s" % [page.completion_text(),
		_tl_when(tl, 1).selected,
		_tl_when(tl, 1).button_text(), BuilderPageTests._option_labels(_tl_when(tl, 2)).has("fight succeeds")],
		"fight=event:Battle time=60 ; a=event:Battle if fight.failure time=60 ; b=check:Poison Vial fail"
		+ " | if:fight.failure fight fails | true")


static func _case_tl_id_typed_survives_renumber(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var bad: Array[String] = []
	BuilderPageTests._submit(tl.get_node(^"%IdEdit") as LineEdit, "fight")
	tl.get_node(^"%AddButton").pressed.emit()
	BuilderPageTests._expect(bad, "add", page.completion_text(),
		"fight=event:Battle time=60 ; a=event: ; b=check:Poison Vial fail")
	tl.get_node(^"%UpButton").pressed.emit()
	BuilderPageTests._expect(bad, "move", page.completion_text(),
		"a=event: ; fight=event:Battle time=60 ; b=check:Poison Vial fail")
	BuilderPageTests._expect(bad, "asked", _tl_remove(tl, page), "asked true held true")
	BuilderPageTests._expect(bad, "remove", page.completion_text(), "fight=event:Battle time=60 ; a=check:Poison Vial fail")
	BuilderPageTests._verdict(res, "tl_id_typed_survives_renumber", bad)


static func _case_tl_id_load_typed_kept(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "fight=event:Battle time=60 ; z=check:Poison Vial fail")
	var typed: String = "%s %s" % [(tl.steps()[0] as TimelineGrammar.Step).typed,
		(tl.steps()[1] as TimelineGrammar.Step).typed]
	tl.get_node(^"%AddButton").pressed.emit()
	BuilderPageTests._same(res, "tl_id_load_typed_kept", "%s | %s" % [typed, page.completion_text()],
		"true false | fight=event:Battle time=60 ; a=event: ; b=check:Poison Vial fail")


static func _case_tl_id_commit_one_notify(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var hits := TestFixtures.count_signal(page.changed)
	BuilderPageTests._submit(tl.get_node(^"%IdEdit") as LineEdit, "fight")
	tl.get_node(^"%IdEdit").focus_exited.emit()
	hits.stop()
	BuilderPageTests._same(res, "tl_id_commit_one_notify", "%d | %s" % [hits.count, page.completion_text()],
		"1 | fight=event:Battle time=60 ; a=check:Poison Vial fail")


static func _case_tl_build_check_step(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	var tl: TimelineEditor = _tl_load(page, TL_UNWRITTEN)
	var hits := TestFixtures.count_signal(page.changed)
	var builder: CheckBuilder = _tl_build(page, 1)
	BuilderPageTests._expect(bad, "open", builder.visible, true)
	BuilderPageTests._expect(bad, "blank form", builder.name_edit.text, "")
	BuilderPageTests._fill_trial(builder)
	builder.press_confirm()
	hits.stop()
	BuilderPageTests._expect(bad, "closed", builder.visible, false)
	BuilderPageTests._expect(bad, "cell", page.completion_text(),
		"a=event:Battle time=60 ; b=check:%s fail" % BuilderPageTests.BUILT_NAME)
	BuilderPageTests._expect(bad, "rows", BuilderPageTests._tl_row_names(page.timeline_panel.checks()),
		BuilderPageTests.BUILT_NAME)
	BuilderPageTests._expect(bad, "name option", _tl_name(tl, 1).button_text(), BuilderPageTests.BUILT_NAME + " (new)")
	BuilderPageTests._expect(bad, "button", tl.get_node(^"%BuildButton").text, CompletionPage.EDIT_TEXT)
	BuilderPageTests._expect(bad, "status", page.status_text(), CompletionPage.LAST_STEP_TEXT % "b")
	BuilderPageTests._expect(bad, "complete", page.is_complete(), true)
	BuilderPageTests._expect(bad, "emissions", hits.count, 1)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._verdict(res, "tl_build_check_step", bad)


static func _case_tl_build_keeps_cell(res: Dictionary, page: CompletionPage) -> void:
	_tl_load(page, TL_UNWRITTEN)
	var builder: CheckBuilder = _tl_build(page, 1)
	BuilderPageTests._fill_trial(builder)
	builder.press_confirm()
	var out: ContractDraft = BuilderPageTests._completion_draft("timeline", "", [])
	page.store_draft(out)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._same(res, "tl_build_keeps_cell", "%s | %d | %s | %s | %s | %s" % [out.completion, out.check_row.size(),
		BuilderPageTests._tl_row_names(out.timeline_checks), ContractRowWriter.pending_check(out),
		BuilderPageTests._tl_row_names(ContractRowWriter.pending_timeline_checks(out)), page.timeline_panel.visible],
		"a=event:Battle time=60 ; b=check:%s fail | 0 | %s | false | %s | true" % [BuilderPageTests.BUILT_NAME,
			BuilderPageTests.BUILT_NAME, BuilderPageTests.BUILT_NAME])


static func _case_tl_build_two_checks(res: Dictionary, page: CompletionPage) -> void:
	_tl_load(page, TL_TWO_UNWRITTEN)
	var builder: CheckBuilder = _tl_build(page, 0)
	BuilderPageTests._fill_trial(builder)
	builder.press_confirm()
	builder = _tl_build(page, 1)
	var blank: String = builder.name_edit.text
	BuilderPageTests._fill_trial(builder)
	BuilderPageTests._type_into(builder.name_edit, "Trial of Nerve")
	builder.press_confirm()
	var out: ContractDraft = BuilderPageTests._completion_draft("timeline", "", [])
	page.store_draft(out)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._same(res, "tl_build_two_checks", "[%s] | %s | %s" % [blank, out.completion,
		BuilderPageTests._tl_row_names(out.timeline_checks)],
		"[] | a=check:%s ; b=check:Trial of Nerve fail | %s, Trial of Nerve" % [BuilderPageTests.BUILT_NAME,
			BuilderPageTests.BUILT_NAME])


static func _case_tl_build_shared_check(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_TWO_UNWRITTEN)
	var builder: CheckBuilder = _tl_build(page, 0)
	BuilderPageTests._fill_trial(builder)
	builder.press_confirm()
	_tl_name(tl, 1).select(StringName(CompletionPage.NEW_PREFIX + BuilderPageTests.BUILT_NAME), true)
	var out: ContractDraft = BuilderPageTests._completion_draft("timeline", "", [])
	page.store_draft(out)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._same(res, "tl_build_shared_check", "%s | %s | %s" % [out.completion,
		BuilderPageTests._tl_row_names(out.timeline_checks),
		_tl_name(tl, 1).button_text()],
		"a=check:%s ; b=check:%s fail | %s | %s (new)" % [BuilderPageTests.BUILT_NAME, BuilderPageTests.BUILT_NAME,
			BuilderPageTests.BUILT_NAME, BuilderPageTests.BUILT_NAME])


static func _case_tl_edit_check_renames_all_steps(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	var tl: TimelineEditor = _tl_load(page, "a=check:Unwritten ; b=event:Battle time=60 ; c=check:Unwritten fail")
	var builder: CheckBuilder = _tl_build(page, 0)
	BuilderPageTests._fill_trial(builder)
	builder.press_confirm()
	_tl_name(tl, 2).select(StringName(CompletionPage.NEW_PREFIX + BuilderPageTests.BUILT_NAME), true)
	builder = _tl_build(page, 2)
	BuilderPageTests._expect(bad, "loaded name", builder.name_edit.text, BuilderPageTests.BUILT_NAME)
	BuilderPageTests._expect(bad, "editing", builder.editing_name(), BuilderPageTests.BUILT_NAME)
	BuilderPageTests._type_into(builder.name_edit, "Trial of Grit")
	builder.press_confirm()
	BuilderPageTests._expect(bad, "closed", builder.visible, false)
	BuilderPageTests._expect(bad, "cell", page.completion_text(),
		"a=check:Trial of Grit ; b=event:Battle time=60 ; c=check:Trial of Grit fail")
	BuilderPageTests._expect(bad, "rows", BuilderPageTests._tl_row_names(page.timeline_panel.checks()), "Trial of Grit")
	var rows: Array = page.timeline_panel.checks()
	var row: Array = rows[0] if rows.size() == 1 else []
	BuilderPageTests._expect(bad, "row cells",
		row.size() == CheckSheet.WIDTH and row[CheckSheet.ATTRIBUTES] == "Cognition", true)
	BuilderPageTests._expect(bad, "selected", tl.selected_index(), 2)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._verdict(res, "tl_edit_check_renames_all_steps", bad)


#The status text for a Checks.tsv clash and for a clash with another pending timeline check.
static func _case_tl_build_dup_refused(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	_tl_load(page, TL_TWO_UNWRITTEN)
	var builder: CheckBuilder = _tl_build(page, 0)
	BuilderPageTests._fill_trial(builder)
	BuilderPageTests._type_into(builder.name_edit, BuilderPageTests.POISON_VIAL)
	builder.press_confirm()
	BuilderPageTests._expect(bad, "sheet open", builder.visible, true)
	BuilderPageTests._expect(bad, "sheet status", builder.status_text(), "Check Poison Vial already exists in Checks.tsv")
	BuilderPageTests._type_into(builder.name_edit, BuilderPageTests.BUILT_NAME)
	builder.press_confirm()
	builder = _tl_build(page, 1)
	BuilderPageTests._fill_trial(builder)
	BuilderPageTests._type_into(builder.name_edit, "trial of wit")
	builder.press_confirm()
	BuilderPageTests._expect(bad, "pending open", builder.visible, true)
	BuilderPageTests._expect(bad, "pending status", builder.status_text(), "Check trial of wit already exists in Checks.tsv")
	builder.press_cancel()
	BuilderPageTests._expect(bad, "cell", page.completion_text(),
		"a=check:%s ; b=check:Unwritten fail" % BuilderPageTests.BUILT_NAME)
	BuilderPageTests._expect(bad, "rows", BuilderPageTests._tl_row_names(page.timeline_panel.checks()),
		BuilderPageTests.BUILT_NAME)
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._verdict(res, "tl_build_dup_refused", bad)


static func _case_tl_sheet_edit_renames_step(res: Dictionary, page: CompletionPage) -> void:
	var renamed: String = "Vial of Ruin"
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	tl.select_step(1)
	var offered: String = tl.get_node(^"%BuildButton").text
	var builder: CheckBuilder = _tl_build(page, 1)
	var loaded: String = builder.name_edit.text
	BuilderPageTests._type_into(builder.name_edit, renamed)
	builder.press_confirm()
	var out: ContractDraft = BuilderPageTests._completion_draft("timeline", "", [])
	page.store_draft(out)
	var cells: Array = out.edited_checks.get(BuilderPageTests.POISON_VIAL, [])
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._same(res, "tl_sheet_edit_renames_step", "%s | %s | %s | %d | %s" % [offered, loaded, out.completion,
		out.timeline_checks.size(), cells.size() == CheckSheet.WIDTH and cells[CheckSheet.NAME] == renamed],
		"%s | %s | a=event:Battle time=60 ; b=check:%s fail | 0 | true" % [CompletionPage.EDIT_SHEET_TEXT,
			BuilderPageTests.POISON_VIAL, renamed])
	page.load_draft(BuilderPageTests._completion_draft("timeline", "", []))


static func _case_tl_build_name_rule_refused(res: Dictionary, page: CompletionPage) -> void:
	_tl_load(page, TL_VALID)
	var hits := TestFixtures.count_signal(page.changed)
	var builder: CheckBuilder = _tl_build(page, 1)
	BuilderPageTests._fill_trial(builder)
	BuilderPageTests._type_into(builder.name_edit, TL_STEP_BAD)
	builder.press_confirm()
	var shown: String = "%s | %s" % [builder.visible, builder.status_text()]
	builder.press_cancel()
	hits.stop()
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._same(res, "tl_build_name_rule_refused", "%s | %s | %d | %d" % [shown, page.completion_text(),
		page.timeline_panel.checks().size(), hits.count],
		"true | Check Name %s cannot be a step: holds ; | %s | 0 | 0" % [TL_STEP_BAD, TL_VALID])


static func _case_tl_check_style_builder_unaffected(res: Dictionary, page: CompletionPage) -> void:
	_tl_load(page, TL_VALID)
	var builder: CheckBuilder = _tl_build(page, 1)
	var opened: bool = builder.visible
	builder.press_cancel()
	var kept: String = page.completion_text()
	page.load_draft(BuilderPageTests._completion_draft("check", "", []))
	page.press_build()
	BuilderPageTests._fill_trial(builder)
	BuilderPageTests._type_into(builder.name_edit, TL_STEP_BAD)
	builder.press_confirm()
	var pending: Array[String] = page.pending()
	var shown: String = "%s %s %s | %s | %s | %s" % [opened, kept == TL_VALID, builder.visible, builder.status_text(),
		page.completion_text(), pending[CheckSheet.NAME] if pending.size() == CheckSheet.WIDTH else ""]
	BuilderPageTests._close_builder(builder)
	BuilderPageTests._same(res, "tl_check_style_builder_unaffected", shown,
		"true true false |  | check:%s | %s" % [TL_STEP_BAD, TL_STEP_BAD])


#Per pending timeline row a step names, the NEW_CHECK line and the summary lines indented by two spaces.
static func _case_review_timeline_new_checks(res: Dictionary) -> void:
	var draft: ContractDraft = _tl_draft("a=check:Interrogate ; b=event:Battle time=60 ; c=check:Deliver fail", [],
		[_tl_row("Deliver"), _tl_row("Unused"), _tl_row("Interrogate")])
	var review: String = ReviewPage.review_text(draft)
	var want: Array[String] = []
	for check_name: String in ["Interrogate", "Deliver"]:
		want.append(ReviewPage.NEW_CHECK % check_name)
		for line: String in CheckSheet.summary(_tl_row(check_name)).split("\n", false):
			want.append("  " + line)
	BuilderPageTests._same(res, "review_timeline_new_checks", "%s %s %s" % [review.contains("\n".join(want)),
		review.contains("Unused"),
		want.size() > 2], "true false true")


#A mishap step builds a pending Events.tsv Mishap row, as a check step builds a Checks.tsv one.
static func _case_tl_build_mishap_step(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	var tl: TimelineEditor = _tl_load(page, TL_MISHAP_UNWRITTEN)
	BuilderPageTests._expect(bad, "button", "%s %s" % [tl.get_node(^"%BuildButton").visible, tl.get_node(^"%BuildButton").text],
		"true " + CompletionPage.BUILD_TEXT)
	var hits := TestFixtures.count_signal(page.changed)
	var builder: MishapBuilder = _tl_mishap_build(page, 0)
	BuilderPageTests._expect(bad, "open", "%s %s" % [builder.visible, page.builder().visible], "true false")
	BuilderPageTests._expect(bad, "blank form", "%s|%s" % [builder.name_edit().text,
		builder.resolution_dropdown().selected], "|check")
	_fill_mishap(builder, MISHAP_NAME)
	builder.press_confirm()
	hits.stop()
	BuilderPageTests._expect(bad, "closed", builder.visible, false)
	BuilderPageTests._expect(bad, "cell", page.completion_text(), "a=mishap:%s chance=25 time=60 ; b=event: fail" % MISHAP_NAME)
	BuilderPageTests._expect(bad, "label", tl.get_node(^"%CheckLabel").text, MISHAP_NAME + " (new)")
	BuilderPageTests._expect(bad, "name option", _tl_name(tl, 0).button_text(), MISHAP_NAME + " (new)")
	BuilderPageTests._expect(bad, "button after", tl.get_node(^"%BuildButton").text, CompletionPage.EDIT_TEXT)
	BuilderPageTests._expect(bad, "rows", BuilderPageTests._tl_row_names(page.timeline_panel.mishaps()), MISHAP_NAME)
	BuilderPageTests._expect(bad, "no check rows", page.timeline_panel.checks().size(), 0)
	BuilderPageTests._expect(bad, "emissions", hits.count, 1)
	_close_mishap(builder)
	BuilderPageTests._verdict(res, "tl_build_mishap_step", bad)


static func _case_tl_mishap_edit_renames(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	var tl: TimelineEditor = _tl_load(page, "a=mishap:Unwritten chance=25 time=60 ; b=event:Battle time=60 ; "
		+ "c=mishap:Unwritten chance=25 time=60 ; d=check:%s fail" % MISHAP_NAME)
	var builder: MishapBuilder = _tl_mishap_build(page, 0)
	_fill_mishap(builder, MISHAP_NAME)
	builder.press_confirm()
	_tl_name(tl, 2).select(StringName(CompletionPage.NEW_PREFIX + MISHAP_NAME), true)
	builder = _tl_mishap_build(page, 2)
	BuilderPageTests._expect(bad, "loaded name", "%s|%s" % [builder.name_edit().text, builder.editing_name()],
		MISHAP_NAME + "|" + MISHAP_NAME)
	BuilderPageTests._type_into(builder.name_edit(), "Brawl Three")
	builder.press_confirm()
	BuilderPageTests._expect(bad, "closed", builder.visible, false)
	BuilderPageTests._expect(bad, "cell", page.completion_text(),
		"a=mishap:Brawl Three chance=25 time=60 ; b=event:Battle time=60 ; "
		+ "c=mishap:Brawl Three chance=25 time=60 ; d=check:%s fail" % MISHAP_NAME)
	BuilderPageTests._expect(bad, "rows", BuilderPageTests._tl_row_names(page.timeline_panel.mishaps()), "Brawl Three")
	BuilderPageTests._expect(bad, "selected", tl.selected_index(), 2)
	_close_mishap(builder)
	BuilderPageTests._verdict(res, "tl_mishap_edit_renames", bad)


static func _case_tl_mishap_dup_refused(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	var tl: TimelineEditor = _tl_load(page, "a=mishap:Unwritten chance=25 time=60 ; b=mishap:Unwritten chance=25 time=60 ; "
		+ "c=event: fail")
	var builder: MishapBuilder = _tl_mishap_build(page, 0)
	_fill_mishap(builder, "Tavern Brawl")
	builder.press_confirm()
	BuilderPageTests._expect(bad, "sheet open", builder.visible, true)
	BuilderPageTests._expect(bad, "sheet status", builder.status_text(), "Mishap Tavern Brawl already exists in Events.tsv")
	BuilderPageTests._type_into(builder.name_edit(), "tavern brawl")
	builder.press_confirm()
	BuilderPageTests._expect(bad, "sheet case status", builder.status_text(),
		"Mishap tavern brawl already exists in Events.tsv")
	BuilderPageTests._type_into(builder.name_edit(), MISHAP_NAME)
	builder.press_confirm()
	BuilderPageTests._expect(bad, "first closed", builder.visible, false)
	builder = _tl_mishap_build(page, 1)
	_fill_mishap(builder, MISHAP_NAME.to_lower())
	builder.press_confirm()
	BuilderPageTests._expect(bad, "pending open", builder.visible, true)
	BuilderPageTests._expect(bad, "pending status", builder.status_text(),
		"Mishap %s already exists in Events.tsv" % MISHAP_NAME.to_lower())
	builder.press_cancel()
	BuilderPageTests._expect(bad, "cell", page.completion_text(),
		"a=mishap:%s chance=25 time=60 ; b=mishap:Unwritten chance=25 time=60 ; "
		% MISHAP_NAME + "c=event: fail")
	BuilderPageTests._expect(bad, "rows", BuilderPageTests._tl_row_names(page.timeline_panel.mishaps()), MISHAP_NAME)
	BuilderPageTests._expect(bad, "step kept", tl.get_node(^"%BuildButton").text, CompletionPage.BUILD_TEXT)
	_close_mishap(builder)
	BuilderPageTests._verdict(res, "tl_mishap_dup_refused", bad)


static func _case_tl_mishap_battle_disabled(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	_tl_load(page, TL_MISHAP_UNWRITTEN)
	var builder: MishapBuilder = _tl_mishap_build(page, 0)
	var dropdown: ToolOptionDropdown = builder.resolution_dropdown()
	var battle: Dictionary = _option(dropdown, MishapBuilder.RESOLUTION_BATTLE)
	BuilderPageTests._expect(bad, "listed", "%s | %s" % [battle.get("enabled", true), battle.get("reason", "")],
		"false | " + MishapBuilder.BATTLE_REASON)
	dropdown.select(MishapBuilder.RESOLUTION_BATTLE, true)
	BuilderPageTests._expect(bad, "selected", dropdown.selected, MishapBuilder.RESOLUTION_CHECK)
	_close_mishap(builder)
	BuilderPageTests._verdict(res, "tl_mishap_battle_disabled", bad)


static func _case_tl_mishap_respite(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	_tl_load(page, TL_MISHAP_UNWRITTEN)
	var builder: MishapBuilder = _tl_mishap_build(page, 0)
	_fill_mishap(builder, MISHAP_NAME)
	BuilderPageTests._expect(bad, "default off", "[%s]" % builder.built_cells()[EventSheet.TRIGGER], "[]")
	builder.respite_row().button_pressed = true
	BuilderPageTests._expect(bad, "on", builder.built_cells()[EventSheet.TRIGGER], EventSheet.TRIGGER_RESPITE)
	builder.press_confirm()
	var rows: Array = page.timeline_panel.mishaps()
	var row: Array = rows[0] if rows.size() == 1 else []
	BuilderPageTests._expect(bad, "stored", row[EventSheet.TRIGGER] if row.size() == EventSheet.WIDTH else "none",
		"respite:wilderness")
	builder = _tl_mishap_build(page, 0)
	BuilderPageTests._expect(bad, "reloaded on", builder.respite_row().button_pressed, true)
	builder.respite_row().button_pressed = false
	builder.press_confirm()
	rows = page.timeline_panel.mishaps()
	row = rows[0] if rows.size() == 1 else []
	BuilderPageTests._expect(bad, "off", "[%s]" % (row[EventSheet.TRIGGER] if row.size() == EventSheet.WIDTH else "none"), "[]")
	_close_mishap(builder)
	BuilderPageTests._verdict(res, "tl_mishap_respite", bad)


static func _case_tl_mishap_unused_dropped(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(_tl_mishap_draft("a=mishap:%s chance=25 time=60 ; b=event: fail" % MISHAP_NAME,
		[_tl_mishap_row(MISHAP_NAME), _tl_mishap_row("Unused")]))
	var tl: TimelineEditor = page.timeline_panel.editor()
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._same(res, "tl_mishap_unused_dropped", "%s %s | %s" % [_tl_name(tl, 0).selected, _tl_name(tl,
		0).button_text(),
		BuilderPageTests._tl_row_names(out.timeline_mishaps)], "new:%s %s (new) | %s" % [MISHAP_NAME, MISHAP_NAME, MISHAP_NAME])


static func _case_tl_mishap_pending_kept_while_unreadable(res: Dictionary, page: CompletionPage) -> void:
	page.load_draft(_tl_mishap_draft(TL_BAD, [_tl_mishap_row(MISHAP_NAME), _tl_mishap_row("Unused")]))
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	BuilderPageTests._same(res, "tl_mishap_pending_kept_while_unreadable", "%s | %s" % [out.completion == TL_BAD,
		BuilderPageTests._tl_row_names(out.timeline_mishaps)], "true | %s, Unused" % MISHAP_NAME)


static func _case_tl_mishap_store_load(res: Dictionary, page: CompletionPage) -> void:
	var bad: Array[String] = []
	var tl: TimelineEditor = _tl_load(page, TL_MISHAP_UNWRITTEN)
	var builder: MishapBuilder = _tl_mishap_build(page, 0)
	_fill_mishap(builder, MISHAP_NAME)
	builder.press_confirm()
	var out: ContractDraft = BuilderPageTests._completion_draft("timeline", "", [])
	page.store_draft(out)
	_close_mishap(builder)
	page.load_draft(BuilderPageTests._completion_draft("timeline", "", []))
	BuilderPageTests._expect(bad, "cleared", page.timeline_panel.mishaps().size(), 0)
	page.load_draft(out)
	BuilderPageTests._expect(bad, "rows", BuilderPageTests._tl_row_names(page.timeline_panel.mishaps()), MISHAP_NAME)
	BuilderPageTests._expect(bad, "option", "%s %s" % [_tl_name(tl, 0).selected, _tl_name(tl, 0).button_text()],
		"new:%s %s (new)" % [MISHAP_NAME, MISHAP_NAME])
	BuilderPageTests._expect(bad, "button", tl.get_node(^"%BuildButton").text, CompletionPage.EDIT_TEXT)
	BuilderPageTests._expect(bad, "no unknown line", page.status_text().contains(MISHAP_NAME), false)
	BuilderPageTests._verdict(res, "tl_mishap_store_load", bad)


#Per pending mishap row a step names, the NEW_MISHAP line and the summary lines indented by two spaces.
static func _case_review_timeline_new_mishaps(res: Dictionary) -> void:
	var draft: ContractDraft = _tl_mishap_draft("a=mishap:Brawl Two chance=25 time=60 ; b=event:Battle time=60 ; "
		+ "c=mishap:Brawl One chance=25 time=60 ; d=event: fail",
		[_tl_mishap_row("Brawl One"), _tl_mishap_row("Unused"), _tl_mishap_row("Brawl Two")])
	draft.contract_type = "Escort"
	var review: String = ReviewPage.review_text(draft)
	var want: Array[String] = []
	for mishap_name: String in ["Brawl Two", "Brawl One"]:
		var cells: Array[String] = _tl_mishap_row(mishap_name)
		cells[EventSheet.CONTRACTS] = "Escort"
		want.append(ReviewPage.NEW_MISHAP % mishap_name)
		for line: String in EventSheet.summary(cells):
			want.append("  " + line)
	BuilderPageTests._same(res, "review_timeline_new_mishaps", "%s %s %s" % [review.contains("\n".join(want)),
		review.contains("Unused"),
		want.size() > 2], "true false true")


#Selects the step and presses its Build new or Edit new; the page opens its one MishapBuilder.
static func _tl_mishap_build(page: CompletionPage, index: int) -> MishapBuilder:
	page.timeline_panel.editor().select_step(index)
	page.timeline_panel.editor().get_node(^"%BuildButton").pressed.emit()
	return page.timeline_panel.mishap_builder()


static func _fill_mishap(builder: MishapBuilder, mishap_name: String) -> void:
	BuilderPageTests._type_into(builder.name_edit(), mishap_name)
	var vigor: ToolFilterCheckRow = builder.attribute_row("Vigor")
	if vigor != null:
		vigor.button_pressed = true


static func _close_mishap(builder: MishapBuilder) -> void:
	if builder != null and builder.visible:
		builder.press_cancel()


static func _tl_mishap_row(mishap_name: String) -> Array[String]:
	var none: Array[String] = []
	var stats: Array[String] = ["Vigor"]
	return EventSheet.mishap_row(mishap_name, false, stats, none, none, none, "")


static func _tl_mishap_draft(cell: String, rows: Array) -> ContractDraft:
	var draft: ContractDraft = BuilderPageTests._completion_draft("timeline", cell, [])
	draft.timeline_mishaps = rows.duplicate(true)
	return draft


#Selects the step and presses its Build new or Edit new; the page opens its one CheckBuilder.
static func _tl_build(page: CompletionPage, index: int) -> CheckBuilder:
	page.timeline_panel.editor().select_step(index)
	page.timeline_panel.editor().get_node(^"%BuildButton").pressed.emit()
	return page.builder()


#The step tree inside TimelineEditor.
static func _case_tl_tree_plus_ok(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var hits: int = _tl_count(page, func() -> void: _tl_tree(tl).plus_button(0, "ok").pressed.emit())
	BuilderPageTests._same(res, "tl_tree_plus_ok", "%s | %d %d | %s" % [page.completion_text(), tl.selected_index(), hits,
		_tl_when(tl, 1).button_text()],
		"a=event:Battle time=60 ; b=event: if a.success ; c=check:Poison Vial fail | 1 1 | a succeeds")


static func _case_tl_tree_plus_fail_hidden(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle fail time=60 ; b=check:Poison Vial fail")
	var hidden: bool = not _tl_tree(tl).plus_button(0, "fail").visible
	var hits: int = _tl_count(page, func() -> void: tl._on_plus(0, "fail"))
	BuilderPageTests._same(res, "tl_tree_plus_fail_hidden", "%s %d %s" % [hidden, hits, _tl_tree(tl).plus_button(0,
		"ok").visible], "true 0 true")


static func _case_tl_tree_slot_foot(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; "
		+ "c=check:Poison Vial fail")
	_tl_tree(tl).plus_button(0, "slot_ok").pressed.emit()
	BuilderPageTests._same(res, "tl_tree_slot_foot", "%s | %s" % [page.completion_text(),
		str(TimelineTree.children_of(tl.steps(), 0))], "a=event:Battle time=60 ; b1=event:Battle if a.success time=60 ; "
		+ "b2=event: if a.success ; c=check:Poison Vial fail | [1, 2]")


static func _case_tl_tree_plus_spine(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(3))
	tl.select_step(1)
	var hits: int = _tl_count(page, func() -> void: _tl_tree(tl).plus_button(0, "spine").pressed.emit())
	BuilderPageTests._same(res, "tl_tree_plus_spine", "%s | %d %d | %s" % [page.completion_text(), tl.selected_index(), hits,
		page.status_text().get_slice("\n", 0)], "a=event:Battle time=60 ; b=event: ; c=event:Battle time=60 ; "
		+ "d=event:Battle fail time=60 | 1 1 | " + CompletionPage.RENUMBERED_TEXT % ["b", "c"])


static func _case_tl_tree_plus_before_final(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(3))
	var shown: bool = _tl_tree(tl).plus_button(1, "spine").visible and not _tl_tree(tl).plus_button(2, "spine").visible
	_tl_tree(tl).plus_button(1, "spine").pressed.emit()
	BuilderPageTests._same(res, "tl_tree_plus_before_final", "%s %s | %s %s" % [shown, page.completion_text(),
		_tl_fail(tl, 3).button_pressed, _tl_fail(tl, 3).disabled], "true a=event:Battle time=60 ; b=event:Battle time=60 ; "
		+ "c=event: ; d=event:Battle fail time=60 | true true")


static func _case_tl_tree_cap(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(12))
	var off: Array[bool] = [_tl_tree(tl).plus_button(0, "ok").disabled, _tl_tree(tl).plus_button(0, "fail").disabled,
		_tl_tree(tl).plus_button(10, "spine").disabled, _tl_tree(tl).plus_button(5, "slot_ok").disabled]
	var hits: int = _tl_count(page, func() -> void: tl._on_plus(0, "ok"))
	BuilderPageTests._same(res, "tl_tree_cap", "%s %d %d" % [str(off), hits, tl.steps().size()],
		"[true, true, true, true] 0 12")


static func _case_tl_tree_orphan(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle if zz.success time=60 ; "
		+ "c=check:Poison Vial fail")
	var label: Label = _tl_tree(tl).node(1).orphan_label
	BuilderPageTests._same(res, "tl_tree_orphan", "%s %s | %s" % [label.visible, label.text,
		_tl_tree(tl).node(0).orphan_label.visible], "true " + TimelineEditor.ORPHAN_TEXT % "zz" + " | false")


static func _case_tl_tree_badge(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_TIDY)
	BuilderPageTests._same(res, "tl_tree_badge", "%s %d" % [_tl_tree(tl).badge_text(2),
		int(_tl_tree(tl).records()[1]["index"])], "#3 2")


static func _case_tl_tree_collapse_kept(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	_tl_tree(tl).node(0).collapse_toggled.emit(0, true)
	tl.get_node(^"%AddButton").pressed.emit()
	BuilderPageTests._same(res, "tl_tree_collapse_kept", "%s %s | %s" % [_tl_tree(tl).is_collapsed(0),
		_tl_tree(tl).node(0).fail_slot.visible,
		page.completion_text()], "true false | a=event:Battle time=60 ; b=event:Battle if a.failure time=60 ; "
		+ "c=event: ; d=check:Poison Vial fail")


static func _case_tl_tree_move_subtree(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle time=60 ; "
		+ "c=event:Battle if b.success time=60 ; d=check:Poison Vial fail")
	tl.select_step(1)
	var hits: int = _tl_count(page, func() -> void: tl.get_node(^"%UpButton").pressed.emit())
	BuilderPageTests._same(res, "tl_tree_move_subtree", "%s | %d %d" % [page.completion_text(), tl.selected_index(), hits],
		"a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; c=event:Battle time=60 ; "
		+ "d=check:Poison Vial fail | 0 1")


static func _case_tl_tree_remove_childless(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(3))
	tl.select_step(1)
	tl.get_node(^"%RemoveDialog").dialog_text = ""
	var asked: int = _tl_count(page, func() -> void: tl.get_node(^"%RemoveButton").pressed.emit())
	var question: bool = tl.get_node(^"%RemoveDialog").dialog_text == TimelineEditor.REMOVE_QUESTION % "b"
	var hits: int = _tl_count(page, func() -> void: tl._on_remove_choice("remove"))
	BuilderPageTests._same(res, "tl_tree_remove_childless", "%d %s | %s | %d" % [asked, question, page.completion_text(), hits],
		"0 true | a=event:Battle time=60 ; b=event:Battle fail time=60 | 1")


static func _case_tl_tree_remove_promote(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	var asked: int = _tl_count(page, func() -> void: tl.get_node(^"%RemoveButton").pressed.emit())
	var held: bool = page.completion_text() == TL_WAIT
	var hits: int = _tl_count(page, func() -> void: tl._on_delete_choice("promote"))
	BuilderPageTests._same(res, "tl_tree_remove_promote", "%d %s | %s | %d %s" % [asked, held, page.completion_text(), hits,
		page.status_text()], "0 true | a=event:Battle time=60 ; b=check:Poison Vial fail | 1 "
		+ CompletionPage.PROMOTED_TEXT % "a")


static func _case_tl_tree_remove_branch(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle if a.failure time=60 ; "
		+ "c=event:Battle time=60 ; d=check:Poison Vial fail")
	tl.get_node(^"%RemoveButton").pressed.emit()
	var choice: Button = tl.get_node(^"%DeleteDialog").get_meta(&"branch") as Button
	var open: bool = not choice.disabled
	var hits: int = _tl_count(page, func() -> void: tl._on_delete_choice("branch"))
	BuilderPageTests._same(res, "tl_tree_remove_branch", "%s | %s | %d %s" % [open, page.completion_text(), hits,
		page.status_text()],
		"true | a=event:Battle time=60 ; b=check:Poison Vial fail | 1 " + CompletionPage.BRANCH_REMOVED_TEXT % "a")


static func _case_tl_tree_branch_min(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_WAIT)
	tl.get_node(^"%RemoveButton").pressed.emit()
	var choice: Button = tl.get_node(^"%DeleteDialog").get_meta(&"branch") as Button
	var hits: int = _tl_count(page, func() -> void: tl._on_delete_choice("branch"))
	BuilderPageTests._same(res, "tl_tree_branch_min", "%s %s | %d %s" % [choice.disabled, choice.tooltip_text, hits,
		page.completion_text() == TL_WAIT], "true 2 steps min | 0 true")


static func _case_tl_tree_tidy(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "tidy already", "%s %s" % [tl.get_node(^"%TidyButton").disabled,
		tl.get_node(^"%TidyButton").tooltip_text], "true " + TimelineEditor.TIDY_DONE_TIP)
	tl = _tl_load(page, TL_TIDY)
	BuilderPageTests._expect(bad, "untidy enabled", tl.get_node(^"%TidyButton").disabled, false)
	var hits: int = _tl_count(page, func() -> void: tl._on_tidy_choice("reorder"))
	BuilderPageTests._expect(bad, "reorder", "%s | %d %s | %s" % [page.completion_text(), hits, page.status_text(),
		tl.get_node(^"%TidyButton").disabled], "a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; "
		+ "c=event:Battle time=60 ; d=check:Poison Vial fail | 1 " + CompletionPage.TIDIED_TEXT + " | true")
	BuilderPageTests._verdict(res, "tl_tree_tidy", bad)


static func _case_tl_tree_drop_reparent(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(4))
	var hits: int = _tl_count(page, func() -> void: _tl_tree(tl).node(2).dropped.emit(2, 0, "success"))
	BuilderPageTests._same(res, "tl_tree_drop_reparent", "%s | %d %d %s" % [page.completion_text(), tl.selected_index(), hits,
		page.status_text()], "a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; c=event:Battle time=60 ; "
		+ "d=event:Battle fail time=60 | 1 1 " + CompletionPage.STEP_MOVED_TEXT % "b")


static func _case_tl_tree_drop_next_reparent(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(3))
	var hits: int = _tl_count(page, func() -> void: tl._on_dropped(1, 0, "success"))
	BuilderPageTests._same(res, "tl_tree_drop_next_reparent", "%s | %d %d %s" % [page.completion_text(),
		tl.selected_index(), hits,
		page.status_text()], "a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; c=event:Battle fail time=60 | "
		+ "1 1 " + CompletionPage.STEP_MOVED_TEXT % "b")


static func _case_tl_tree_drop_own_refused(res: Dictionary, page: CompletionPage) -> void:
	var cell: String = "a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; c=event:Battle time=60 ; " \
		+ "d=check:Poison Vial fail"
	var tl: TimelineEditor = _tl_load(page, cell)
	var hits: int = _tl_count(page, func() -> void: tl._on_dropped(0, 1, "success"))
	BuilderPageTests._same(res, "tl_tree_drop_own_refused", "%s %d %s" % [page.completion_text() == cell, hits,
		page.status_text()],
		"true 0 " + CompletionPage.DROP_REFUSED_TEXT % "a")


static func _case_tl_tree_drop_last_refused(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(4))
	var hits: int = _tl_count(page, func() -> void: tl._on_dropped(1, 3, "after"))
	BuilderPageTests._same(res, "tl_tree_drop_last_refused", "%s %d %s" % [page.completion_text() == _tl_chain(4), hits,
		page.status_text()], "true 0 " + CompletionPage.DROP_REFUSED_TEXT % "b")


static func _case_tl_tree_runs_reparent(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(3))
	tl.select_step(1)
	var hits: int = _tl_count(page, func() -> void: tl.get_node(^"%RunsDropdown").select(&"if:a.success", true))
	var record: Dictionary = TimelineLayout.record_of(_tl_tree(tl).records(), 1)
	BuilderPageTests._same(res, "tl_tree_runs_reparent", "%s | %d %d" % [page.completion_text(), hits,
		int(record.get("parent", -1))],
		"a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; c=event:Battle fail time=60 | 1 0")


static func _case_tl_tree_build_header(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	var hidden: bool = not tl.get_node(^"%BuildButton").visible
	tl.select_step(1)
	var head: Node = tl.get_node(^"%BuildButton").get_parent()
	BuilderPageTests._same(res, "tl_tree_build_header", "%s %s %s %s" % [hidden, tl.get_node(^"%BuildButton").visible,
		head.name, head.get_parent() is ScrollContainer], "true true DetailHeader false")


#Every step header fits the list column, a nested fail step included.
static func _case_tl_tree_width(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle if a.success fail time=60 ; "
		+ "c=event:Battle if b.failure time=60 ; d=check:Poison Vial fail")
	var widest: float = 0.0
	for i: int in range(tl.steps().size()):
		widest = maxf(widest, _tl_tree(tl).node(i).header.get_combined_minimum_size().x)
	BuilderPageTests._same(res, "tl_tree_width",
		"fits" if widest <= TimelineEditor.LIST_WIDTH else "%.0f wide" % widest, "fits")


#Rows, headers and ghosts share the 34 px module. After layout the badge, kind and name columns start at one x on every
#row, and the lead is the widest indent plus id, so a short id at depth 0 leaves no wide gap.
static func _case_tl_tree_module_grid(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; "
		+ "c=check:Poison Vial if b.failure ; d=event:Battle time=60 ; e=check:Poison Vial fail")
	_tl_tree(tl).flush()
	await TestFixtures.frames(page)
	var bad: Array[String] = []
	var need: float = 0.0
	for i: int in range(tl.steps().size()):
		need = maxf(need, _tl_tree(tl).node(i).lead_need())
	var columns: String = ""
	for i: int in range(tl.steps().size()):
		var node: StepNode = _tl_tree(tl).node(i)
		BuilderPageTests._expect(bad, "%d heights" % i, "%.0f %.0f" % [node.row().get_combined_minimum_size().y,
			node.header.get_combined_minimum_size().y], "34 34")
		BuilderPageTests._expect(bad, "%d lead" % i, node.connector.get_combined_minimum_size().x
			+ node.id_label.get_combined_minimum_size().x, need)
		var xs: String = "%.0f %.0f %.0f" % [node.badge_label.global_position.x, node.kind_label.global_position.x,
			node.name_label.global_position.x]
		if i == 0:
			columns = xs
		BuilderPageTests._expect(bad, "%d columns x" % i, xs, columns)
	BuilderPageTests._expect(bad, "tight", need < StepNode.ID_WIDTH + 2.0 * TimelineLayout.INDENT, true)
	var ghost: ToolListRow = _tl_tree(tl).plus_button(3, "ok") as ToolListRow
	BuilderPageTests._expect(bad, "ghost", "%s %s %.1f %.0f" % [ghost != null and ghost.visible,
		ghost.kind if ghost != null else &"",
		ghost.modulate.a if ghost != null else 0.0, ghost.get_combined_minimum_size().y if ghost != null else 0.0],
		"true neutral 0.6 34")
	BuilderPageTests._verdict(res, "tl_tree_module_grid", bad)


#Each open "+" ghost has its own line at the x a module row at its depth has, in tree order: a's success ghost right under
#a, b's two ghosts under b, the foot of a's fail slot, then "+ step" at a's own depth before c.
static func _case_tl_tree_ghost_lead(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle if a.failure time=60 ; "
		+ "c=event:Battle fail time=60")
	_tl_tree(tl).flush()
	await TestFixtures.frames(page)
	var bad: Array[String] = []
	var base: float = _tl_tree(tl).node(0).row().global_position.x
	BuilderPageTests._expect(bad, "b row", _tl_tree(tl).node(1).row().global_position.x - base, float(TimelineLayout.INDENT))
	var order: Array[Control] = [_tl_tree(tl).node(0).row()]
	for pick: Array in [[0, "ok", 1], [1, "ok", 2], [1, "fail", 2], [0, "slot_fail", 1], [0, "spine", 0]]:
		var ghost: BevelButton = _tl_tree(tl).plus_button(int(pick[0]), String(pick[1]))
		BuilderPageTests._expect(bad, "%d %s" % [pick[0], pick[1]], "%s %.0f" % [ghost.is_visible_in_tree(),
			ghost.global_position.x - base],
			"true %d" % (int(pick[2]) * TimelineLayout.INDENT))
		order.append(ghost)
	order.insert(2, _tl_tree(tl).node(1).row())
	order.append(_tl_tree(tl).node(2).row())
	for i: int in range(1, order.size()):
		if order[i].global_position.y <= order[i - 1].global_position.y:
			bad.append("line %d not below line %d" % [i, i - 1])
	BuilderPageTests._verdict(res, "tl_tree_ghost_lead", bad)


#A press on an unselected module neither selects nor rebuilds, so the drag that follows starts from it; a rebuild queued
#during the drag waits for its end, and a press then release on a module selects it on the release.
static func _case_tl_tree_press_drag(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle time=120 ; c=event:Battle fail time=60")
	_tl_tree(tl).flush()
	await TestFixtures.frames(page)
	var bad: Array[String] = []
	var view: Viewport = page.get_viewport()
	var dragged: StepNode = _tl_tree(tl).node(1)
	var exits := TestFixtures.count_signal(dragged.tree_exiting)
	var at: Vector2 = dragged.row().get_global_rect().get_center()
	#The main scene's HUD layers sit above the host and would take the pointer, so they hide for this case.
	var hidden: Array[CanvasLayer] = []
	for layer: Node in page.get_tree().root.get_children():
		if layer is CanvasLayer and (layer as CanvasLayer).visible:
			(layer as CanvasLayer).visible = false
			hidden.append(layer as CanvasLayer)
	view.push_input(_mouse_button(at, true), true)
	await TestFixtures.frames(page)
	BuilderPageTests._expect(bad, "press", "%d %d" % [tl.selected_index(), exits.count], "0 0")
	view.push_input(_mouse_motion(at + Vector2(12.0, 0.0), Vector2(12.0, 0.0)), true)
	BuilderPageTests._expect(bad, "drag", "%s %s %s" % [view.gui_is_dragging(), str(view.gui_get_drag_data()),
		_tl_tree(tl)._dragging],
		"true %s true" % str({StepNode.PAYLOAD_KEY: 1}))
	tl.select_step(2)
	await TestFixtures.frames(page)
	BuilderPageTests._expect(bad, "held", "%d %s" % [exits.count, _tl_tree(tl)._queued], "0 true")
	view.push_input(_mouse_button(at + Vector2(12.0, 0.0), false), true)
	await TestFixtures.frames(page)
	BuilderPageTests._expect(bad, "ended", "%s %s %s" % [view.gui_is_dragging(), _tl_tree(tl)._dragging, exits.count > 0],
		"false false true")
	exits.stop()
	at = _tl_tree(tl).node(0).row().get_global_rect().get_center()
	view.push_input(_mouse_button(at, true), true)
	var on_press: int = tl.selected_index()
	view.push_input(_mouse_button(at, false), true)
	BuilderPageTests._expect(bad, "release selects", "%d %d" % [on_press, tl.selected_index()], "2 0")
	for layer: CanvasLayer in hidden:
		layer.visible = true
	await TestFixtures.frames(page)
	BuilderPageTests._verdict(res, "tl_tree_press_drag", bad)


static func _mouse_button(at: Vector2, down: bool) -> InputEventMouseButton:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.position = at
	click.global_position = at
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	if down:
		click.button_mask = MOUSE_BUTTON_MASK_LEFT
	return click


static func _mouse_motion(at: Vector2, relative: Vector2) -> InputEventMouseMotion:
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	move.relative = relative
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	return move


#A drop in a module's upper half lands before it, the lower half after it; a drop of the step on itself shows no half.
static func _case_tl_tree_drop_half(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle time=120 ; "
		+ "c=event:Battle time=180 ; d=event:Battle fail time=60")
	var bad: Array[String] = []
	var target: StepNode = _tl_tree(tl).node(1)
	var payload: Dictionary = {StepNode.PAYLOAD_KEY: 2}
	var lower_ok: bool = target._can_drop_data(Vector2(0.0, 25.0), payload)
	var lower: String = target.drop_half
	var upper_ok: bool = target._can_drop_data(Vector2(0.0, 5.0), payload)
	BuilderPageTests._expect(bad, "halves", "%s %s %s %s" % [lower_ok, lower, upper_ok, target.drop_half],
		"true after true before")
	var self_ok: bool = target._can_drop_data(Vector2(0.0, 5.0), {StepNode.PAYLOAD_KEY: 1})
	BuilderPageTests._expect(bad, "self", "%s '%s'" % [self_ok, target.drop_half], "false ''")
	var hits: int = _tl_count(page, func() -> void: target._drop_data(Vector2(0.0, 5.0), payload))
	BuilderPageTests._expect(bad, "before", "%s | %d %d" % [page.completion_text(), tl.selected_index(), hits],
		"a=event:Battle time=60 ; b=event:Battle time=180 ; c=event:Battle time=120 ; d=event:Battle fail time=60 | 1 1")
	BuilderPageTests._verdict(res, "tl_tree_drop_half", bad)


#A module's drop line clears when the drag moves on to a slot, a ghost or another module, at drag end and on any drop.
static func _case_tl_tree_drop_half_clear(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle if a.failure time=60 ; "
		+ "c=event:Battle time=60 ; d=event:Battle fail time=60")
	var bad: Array[String] = []
	var target: StepNode = _tl_tree(tl).node(1)
	var other: StepNode = _tl_tree(tl).node(3)
	var payload: Dictionary = {StepNode.PAYLOAD_KEY: 2}
	var lower: Vector2 = Vector2(0.0, 25.0)
	target._can_drop_data(lower, payload)
	_tl_tree(tl).node(0).slot("failure")._can_drop_data(Vector2.ZERO, payload)
	var on_slot: String = target.drop_half
	target._can_drop_data(lower, payload)
	_tl_tree(tl).node(0)._can_drop_plus(Vector2.ZERO, payload)
	var on_ghost: String = target.drop_half
	target._can_drop_data(lower, payload)
	other._can_drop_data(Vector2(0.0, 5.0), payload)
	var moved: String = "%s %s" % [target.drop_half, other.drop_half]
	other.notification(Node.NOTIFICATION_DRAG_END)
	var ended: String = other.drop_half
	target._can_drop_data(lower, payload)
	_tl_tree(tl).node(0).slot("failure")._drop_data(Vector2.ZERO, payload)
	BuilderPageTests._same(res, "tl_tree_drop_half_clear", "'%s' '%s' '%s' '%s' '%s'" % [on_slot, on_ghost, moved,
		ended, target.drop_half],
		"'' '' ' before' '' ''")


#Move up is off on a slot's first step and Move down on its last, with no last-stays tooltip.
static func _case_tl_move_sibling_edges(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle if a.success time=60 ; "
		+ "c=event:Battle if a.success time=60 ; d=check:Poison Vial fail")
	tl.select_step(1)
	var first: String = "%s %s '%s'" % [tl.get_node(^"%UpButton").disabled, tl.get_node(^"%DownButton").disabled,
		tl.get_node(^"%UpButton").tooltip_text]
	tl.select_step(2)
	var last: String = "%s %s '%s'" % [tl.get_node(^"%UpButton").disabled, tl.get_node(^"%DownButton").disabled,
		tl.get_node(^"%DownButton").tooltip_text]
	BuilderPageTests._same(res, "tl_move_sibling_edges", "%s | %s" % [first, last], "true false '' | false true ''")


#The Moved note names the step by its name, or by its id after the renumber when it has none.
static func _case_tl_move_note(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	tl.get_node(^"%AddButton").pressed.emit()
	tl.select_step(0)
	tl.get_node(^"%DownButton").pressed.emit()
	var named: bool = page.status_text().contains(TimelineEditor.MOVED_TEXT % ["Battle", "down"])
	tl.select_step(0)
	tl.get_node(^"%DownButton").pressed.emit()
	BuilderPageTests._same(res, "tl_move_note", "%s %s | %s" % [named,
		page.status_text().contains(TimelineEditor.MOVED_TEXT % ["b", "down"]),
		page.completion_text()], "true true | a=event:Battle time=60 ; b=event: ; c=check:Poison Vial fail")


#The Consequence row grows to hold every stepper row, so only the details scroll edge can cut it.
static func _case_tl_detail_fit(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=event:Battle fail time=60")
	await TestFixtures.frames(page)
	var bad: Array[String] = []
	var steppers: ConsequenceSteppers = tl.get_node(^"%Steppers") as ConsequenceSteppers
	var row: Rect2 = tl._cons_row.get_global_rect()
	BuilderPageTests._expect(bad, "shown", tl._cons_row.is_visible_in_tree(), true)
	BuilderPageTests._expect(bad, "steppers tall", steppers.size.y >= steppers.get_combined_minimum_size().y, true)
	BuilderPageTests._expect(bad, "row holds steppers", row.grow(0.5).encloses(steppers.get_global_rect()), true)
	BuilderPageTests._expect(bad, "details hold row", tl._details.get_global_rect().grow(0.5).encloses(row), true)
	BuilderPageTests._verdict(res, "tl_detail_fit", bad)


#load keeps the selected step only when the step count is unchanged; otherwise it selects step 0.
static func _case_tl_load_selection(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, "a=event:Battle time=60 ; b=check:Poison Vial ; c=event:Battle fail time=120")
	tl.select_step(2)
	page.load_draft(BuilderPageTests._completion_draft("timeline", "a=check:Poison Vial ; b=event:Battle time=60 ; "
		+ "c=event:Battle fail time=60", []))
	var same_count: int = tl.selected_index()
	tl.select_step(1)
	page.load_draft(BuilderPageTests._completion_draft("timeline", TL_VALID, []))
	BuilderPageTests._same(res, "tl_load_selection", "%d %d" % [same_count, tl.selected_index()], "2 0")


static func _case_tl_drop_already(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(3))
	var hits: int = _tl_count(page, func() -> void: tl._on_dropped(1, 0, "after"))
	BuilderPageTests._same(res, "tl_drop_already", "%s %d %s" % [page.completion_text() == _tl_chain(3), hits,
		page.status_text()],
		"true 0 " + TimelineEditor.ALREADY_TEXT)


static func _case_tl_cap_ghost_tip(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, _tl_chain(12))
	var ghost: BevelButton = _tl_tree(tl).plus_button(0, "ok")
	BuilderPageTests._same(res, "tl_cap_ghost_tip", "%s %s" % [ghost.disabled, ghost.tooltip_text], "true 12 steps max")


static func _case_tl_remove_danger(res: Dictionary, page: CompletionPage) -> void:
	var tl: TimelineEditor = _tl_load(page, TL_VALID)
	BuilderPageTests._same(res, "tl_remove_danger", String(tl.get_node(^"%RemoveButton").kind), "danger")


static func _tl_count(page: CompletionPage, action: Callable) -> int:
	var hits := TestFixtures.count_signal(page.changed)
	action.call()
	hits.stop()
	return hits.count


#load keeps the selection when the step count allows it, so each case starts on step 0.
static func _tl_load(page: CompletionPage, cell: String) -> TimelineEditor:
	page.load_draft(BuilderPageTests._completion_draft("timeline", cell, []))
	page.timeline_panel.editor().select_step(0)
	return page.timeline_panel.editor()


static func _tl_tree(tl: TimelineEditor) -> StepTree:
	return tl.get_node(^"%Steps") as StepTree


#The Runs dropdown shows the selected step only, so this selects index first.
static func _tl_when(tl: TimelineEditor, index: int) -> ToolOptionDropdown:
	tl.select_step(index)
	return tl.get_node(^"%RunsDropdown") as ToolOptionDropdown


#The Kind, Name and Fail controls sit in the details column and show the selected step, so these select index first.
static func _tl_kind(tl: TimelineEditor, index: int, kind: String) -> BevelButton:
	tl.select_step(index)
	return tl.get_node(NodePath("%Kind" + kind.capitalize())) as BevelButton


static func _tl_name(tl: TimelineEditor, index: int) -> ToolOptionDropdown:
	tl.select_step(index)
	return tl.get_node(^"%NameDropdown") as ToolOptionDropdown


static func _tl_fail(tl: TimelineEditor, index: int) -> CheckBox:
	tl.select_step(index)
	return tl.get_node(^"%FailBox") as CheckBox


#Presses Remove on the selected childless step: the cell must hold while the dialog asks, then Remove is chosen.
#Headless never pops the dialog up, so its question text stands in for it being shown.
static func _tl_remove(tl: TimelineEditor, page: CompletionPage) -> String:
	var before: String = page.completion_text()
	var id: String = (tl.steps()[tl.selected_index()] as TimelineGrammar.Step).id
	tl.get_node(^"%RemoveDialog").dialog_text = ""
	tl.get_node(^"%RemoveButton").pressed.emit()
	var asked: String = "asked %s held %s" % [tl.get_node(^"%RemoveDialog").dialog_text == TimelineEditor.REMOVE_QUESTION % id,
		page.completion_text() == before]
	tl._on_remove_choice("remove")
	return asked


static func _tl_draft(cell: String, roles: Array[String], rows: Array) -> ContractDraft:
	var draft: ContractDraft = BuilderPageTests._completion_draft("timeline", cell, [])
	draft.roles.assign(roles)
	draft.timeline_checks = rows.duplicate(true)
	return draft


static func _tl_row(check_name: String) -> Array[String]:
	var cells: Array[String] = []
	cells.assign(BuilderPageTests.POISON_ROW)
	cells[CheckSheet.NAME] = check_name
	return cells


#Steps a, b, ... each event:Battle time=60; the last carries fail.
static func _tl_chain(count: int) -> String:
	var parts: Array[String] = []
	for i: int in range(count):
		parts.append("%s=event:Battle%s time=60" % [char(97 + i), " fail" if i == count - 1 else ""])
	return " ; ".join(parts)


static func _tl_ids(tl: TimelineEditor) -> String:
	var out: Array[String] = []
	for step: TimelineGrammar.Step in tl.steps():
		out.append(step.id)
	return " ".join(out)


#The last option whose key is key, or {}.
static func _option(dropdown: OptionDropdown, key: StringName) -> Dictionary:
	var found: Dictionary = {}
	for item: Dictionary in dropdown.options:
		if StringName(item.get("key", &"")) == key:
			found = item
	return found
