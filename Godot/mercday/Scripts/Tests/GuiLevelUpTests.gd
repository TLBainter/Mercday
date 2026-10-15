class_name GuiLevelUpTests

#The level up dialog and the gain queue of the contract results panel: the gate that raises the
#first dialog, the chain that drains the queue, the local row clock, the tabbed detail pane and
#the square box. Run the harness with the flag --gui-levelup-tests.

const PANEL: PackedScene = preload("res://Scenes/GUI/Results/ContractResults.tscn")
const DIALOG: PackedScene = preload("res://Scenes/GUI/Results/LevelUpDialog.tscn")

#A hair past a key, so a double rounding never samples the frame before it.
const TICK: float = 0.01
const FRAME_H: float = 720.0
const BOX_SIDE: float = 560.0
const LEVEL_NEED: int = 160
const CREW: int = 2


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_fresh()
	TestFixtures.add_mercs(CREW - GameState.mercs.size())
	await host.get_tree().process_frame
	await _case_gate(res, host)
	await _case_resume(res, host)
	await _case_two_members(res, host)
	await _case_two_records(res, host)
	await _case_read_one_moment(res, host)
	await _case_fanfare(res, host)
	await _case_lifepath(res, host)
	await _case_stagger(res, host)
	await _case_no_detail(res, host)
	await _case_box(res, host)
	await _case_all_open(res, host)
	await _case_locked_row(res, host)
	await _case_physical_open(res, host)
	await _case_lock_layout(res, host)
	await _case_gated_tab(res, host)
	await _case_lock_copy(res, host)
	await _case_record_order(res, host)
	await _case_long_text(res, host)
	await _case_fanfare_chrome(res, host)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	return TestFixtures.summarize(res, "GUI LEVELUP")


static func _fresh() -> void:
	TestFixtures.reset_generator_rolls()
	seed(11)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	GameState.start_new_game()
	SubscriptionManager.max_out()
	GuiFrameStack.clear()


#A gain record written by GainRecord itself, so the suite never hand rolls the shared contract.
#spec holds changes as [key, before, after] rows, plus lifepaths, perks and notes.
static func _record(level: int, fanfare: bool, spec: Dictionary) -> Dictionary:
	var merc := TestFixtures.sheet_merc("Gain Source")
	GainRecord.open(merc, level, fanfare)
	for row: Array in spec.get("changes", []) as Array:
		GainRecord.stat(merc, String(row[0]), int(row[1]), int(row[2]))
	for event_name: String in spec.get("lifepaths", []) as Array:
		GainRecord.lifepath(merc, event_name)
	for perk_name: String in spec.get("perks", []) as Array:
		GainRecord.perk(merc, perk_name)
	for text: String in spec.get("notes", []) as Array:
		GainRecord.note(merc, text)
	GainRecord.close(merc)
	return merc.gain_records[0] if not merc.gain_records.is_empty() else {}


#One stat change, the row every fanfare record carries.
static func _one_change(level: int) -> Dictionary:
	return _record(level, true, {"changes": [["wile", 3, 4]]})


#The first count numeric whitelist keys as spec rows, so no two rows are the same dictionary.
static func _numeric_rows(count: int) -> Array:
	var out: Array = []
	for key: Variant in GainRecord.SHOWN:
		if out.size() >= count:
			break
		if GainRecord.source_of(String(key)) == GainRecord.SRC_NAMED:
			continue
		out.append([String(key), 3, 4])
	return out


#Every string the dialog's nodes carry, so a value the plan hides can be hunted for in all of them.
static func _text_of(node: Node) -> String:
	var out: String = ""
	var label: Label = node as Label
	if label != null:
		out += label.text + " "
	var button: Button = node as Button
	if button != null:
		out += button.text + " "
	var control: Control = node as Control
	if control != null:
		out += control.tooltip_text + " "
	for child: Node in node.get_children():
		out += _text_of(child)
	return out


#A member of the live roster, so the dialog resolves a real portrait and name.
static func _member(index: int, records: Array[Dictionary]) -> ResultMemberData:
	var member := ResultMemberData.new()
	member.uid = GameState.mercs[index].merc_uid if index < GameState.mercs.size() else 0
	member.name = "Riser %d" % index
	member.role = ContractResultData.ROLE_LEADER if index == 0 else "Guide"
	member.tradition = "Bowman"
	member.level_before = 3
	member.level_after = 4
	member.xp_before = 20
	member.xp_need = LEVEL_NEED
	member.xp_gained = 60
	member.hp = Vector2i(24, 40)
	member.ep = Vector2i(12, 20)
	member.mp = Vector2i(6, 10)
	member.hp_before = 40
	member.ep_before = 20
	member.mp_before = 10
	member.gains = records
	return member


static func _result(members: Array[ResultMemberData]) -> ContractResultData:
	var result := ContractResultData.new()
	result.entry_id = -1
	result.name = "Gain Contract"
	result.difficulty = 3.0
	result.listed_reward = 1000
	result.reward = 1000
	result.expenses = 120
	result.members.assign(members)
	result.pick_mvp()
	result.assign_pay()
	return result


static func _panel(host: Node) -> ContractResults:
	GuiFrameStack.clear()
	var node: ContractResults = PANEL.instantiate() as ContractResults
	host.add_child(node)
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.size = Vector2(1280.0, FRAME_H)
	return node


#Opens a result and hands the clock the whole run up to the gate in one step, so no real frame
#can carry it there first.
static func _at_gate(host: Node, result: ContractResultData) -> ContractResults:
	var node: ContractResults = _panel(host)
	node.show_result(result)
	node._process(ResultsTimeline.GAIN_GATE + TICK - node.time())
	return node


static func _drop(host: Node, node: Node) -> void:
	node.queue_free()
	await host.get_tree().process_frame
	GuiFrameStack.clear()


#One dialog hosted on its own, for the cases that read the box rather than the queue.
static func _solo(host: Node, record: Dictionary) -> LevelUpDialog:
	GuiFrameStack.clear()
	var dialog: LevelUpDialog = DIALOG.instantiate() as LevelUpDialog
	host.add_child(dialog)
	dialog.open_for(null, record, 0, 1)
	return dialog


#The gate: the clock reaches the frame the +1 flips on and the first dialog takes over.
static func _case_gate(res: Dictionary, host: Node) -> void:
	var members: Array[ResultMemberData] = [_member(0, [_one_change(4)] as Array[Dictionary])]
	var panel: ContractResults = _at_gate(host, _result(members))
	var dialog: LevelUpDialog = panel.gain_dialog()
	TestFixtures.check(res, "the gain gate raises one dialog and holds the clock",
		dialog != null and not panel.running() and panel.gains_left() == 0,
		"dialog %s, running %s, %d left" % [dialog, panel.running(), panel.gains_left()])
	if dialog == null:
		await _drop(host, panel)
		return
	TestFixtures.check(res, "the dialog hosts on the results root, not inside the panel",
		dialog.get_parent() == panel and dialog.visible,
		"parent %s, visible %s" % [dialog.get_parent(), dialog.visible])
	TestFixtures.check(res, "the only dialog of a run is labelled Close",
		dialog.confirm_text == LevelUpDialog.CLOSE_TEXT and dialog.level() == 4,
		"'%s' at level %d" % [dialog.confirm_text, dialog.level()])
	await _drop(host, panel)


#The clock runs again once the queue drains.
static func _case_resume(res: Dictionary, host: Node) -> void:
	var members: Array[ResultMemberData] = [_member(0, [_one_change(4)] as Array[Dictionary])]
	var panel: ContractResults = _at_gate(host, _result(members))
	var dialog: LevelUpDialog = panel.gain_dialog()
	if dialog == null:
		TestFixtures.check(res, "the gate raises a dialog to close", false, "no dialog")
		await _drop(host, panel)
		return
	dialog.press_confirm()
	TestFixtures.check(res, "closing the last dialog resumes the clock",
		panel.gain_dialog() == null and panel.running(),
		"dialog %s, running %s" % [panel.gain_dialog(), panel.running()])
	TestFixtures.check(res, "the clock resumes from the gate it stopped at",
		absf(panel.time() - ResultsTimeline.GAIN_GATE) < 0.1, "%.2f" % panel.time())
	await _drop(host, panel)


#Two members, one record each: two dialogs in row order, Next then Close.
static func _case_two_members(res: Dictionary, host: Node) -> void:
	var members: Array[ResultMemberData] = [
		_member(0, [_one_change(4)] as Array[Dictionary]),
		_member(1, [_one_change(7)] as Array[Dictionary]),
	]
	var panel: ContractResults = _at_gate(host, _result(members))
	var first: LevelUpDialog = panel.gain_dialog()
	if first == null:
		TestFixtures.check(res, "two queued records raise a dialog", false, "no dialog")
		await _drop(host, panel)
		return
	TestFixtures.check(res, "the first row's record comes up first, labelled Next",
		first.level() == 4 and first.confirm_text == LevelUpDialog.NEXT_TEXT
			and panel.gains_left() == 1,
		"level %d, '%s', %d left" % [first.level(), first.confirm_text, panel.gains_left()])
	first.press_confirm()
	var second: LevelUpDialog = panel.gain_dialog()
	TestFixtures.check(res, "the second row follows in the same frame, labelled Close",
		second != null and second != first and second.level() == 7
			and second.confirm_text == LevelUpDialog.CLOSE_TEXT and not panel.running(),
		"%s, running %s" % [second, panel.running()])
	if second != null:
		second.press_confirm()
	TestFixtures.check(res, "the drained queue hands the clock back",
		panel.gain_dialog() == null and panel.running() and panel.gains_left() == 0,
		"dialog %s, running %s" % [panel.gain_dialog(), panel.running()])
	await _drop(host, panel)


#One member who gained two levels: one dialog per level, badges ascending.
static func _case_two_records(res: Dictionary, host: Node) -> void:
	var records: Array[Dictionary] = [_one_change(4), _one_change(5)]
	var members: Array[ResultMemberData] = [_member(0, records)]
	var panel: ContractResults = _at_gate(host, _result(members))
	var first: LevelUpDialog = panel.gain_dialog()
	if first == null:
		TestFixtures.check(res, "two records of one merc raise a dialog", false, "no dialog")
		await _drop(host, panel)
		return
	first.set_time(first.full_at())
	TestFixtures.check(res, "the first level landed badge reads the level gained",
		first.badge_text() == "04" and first.confirm_text == LevelUpDialog.NEXT_TEXT,
		"'%s' labelled '%s'" % [first.badge_text(), first.confirm_text])
	first.press_confirm()
	var second: LevelUpDialog = panel.gain_dialog()
	if second == null:
		TestFixtures.check(res, "the second record of one merc follows", false, "no dialog")
		await _drop(host, panel)
		return
	second.set_time(second.full_at())
	TestFixtures.check(res, "the second dialog badge reads the next level up",
		second.badge_text() == "05" and second.confirm_text == LevelUpDialog.CLOSE_TEXT,
		"'%s' labelled '%s'" % [second.badge_text(), second.confirm_text])
	second.press_confirm()
	await _drop(host, panel)


#A suite that reads one moment of the reveal must never raise a dialog.
static func _case_read_one_moment(res: Dictionary, host: Node) -> void:
	var members: Array[ResultMemberData] = [_member(0, [_one_change(4)] as Array[Dictionary])]
	var panel: ContractResults = _panel(host)
	panel.show_result(_result(members))
	panel.set_time(ResultsTimeline.GAIN_GATE + 1.0)
	TestFixtures.check(res, "set_time past the gate raises no dialog",
		panel.gain_dialog() == null and not panel.running() and panel.gains_left() == 1,
		"dialog %s, %d left" % [panel.gain_dialog(), panel.gains_left()])
	panel.skip_to_end()
	TestFixtures.check(res, "skip_to_end raises no dialog either",
		panel.gain_dialog() == null and panel.gains_left() == 1,
		"dialog %s, %d left" % [panel.gain_dialog(), panel.gains_left()])
	await _drop(host, panel)


#The fanfare: the badge opens on the level before and lands on the level gained.
static func _case_fanfare(res: Dictionary, host: Node) -> void:
	var dialog: LevelUpDialog = _solo(host, _one_change(4))
	dialog.set_time(0.0)
	TestFixtures.check(res, "a fanfare badge opens on the level before",
		dialog.kicker_text() == LevelUpDialog.KICKER_LEVEL and dialog.badge_text() == "03",
		"'%s' showing '%s'" % [dialog.kicker_text(), dialog.badge_text()])
	dialog.set_time(LevelUpDialog.BADGE_SPAN + TICK)
	TestFixtures.check(res, "the badge lands on the level gained",
		dialog.badge_text() == "04", dialog.badge_text())
	TestFixtures.check(res, "the change rows wait for the badge to land",
		dialog.rows_at() > LevelUpDialog.BADGE_SPAN and dialog.change_rows().is_empty(),
		"rows at %.2f, %d shown" % [dialog.rows_at(), dialog.change_rows().size()])
	await _drop(host, dialog)


#A record with no level gained: the same box with no count up and the Lifepath tab open.
static func _case_lifepath(res: Dictionary, host: Node) -> void:
	var record: Dictionary = _record(5, false, {
		"lifepaths": ["Hard Winter"],
		"perks": ["Thick Skin"],
		"changes": [["wile", 3, 4]],
	})
	var dialog: LevelUpDialog = _solo(host, record)
	dialog.set_time(0.0)
	TestFixtures.check(res, "a record with no level gained wears the lifepath kicker",
		dialog.kicker_text() == LevelUpDialog.KICKER_LIFEPATH
			and dialog.confirm_text == LevelUpDialog.CLOSE_TEXT,
		"'%s' labelled '%s'" % [dialog.kicker_text(), dialog.confirm_text])
	var opened: String = dialog.badge_text()
	dialog.set_time(LevelUpDialog.BADGE_SPAN + TICK)
	TestFixtures.check(res, "the badge holds the unchanged level with no count up",
		opened == "05" and dialog.badge_text() == "05" and dialog.rows_at() == 0.0,
		"'%s' then '%s', rows at %.2f" % [opened, dialog.badge_text(), dialog.rows_at()])
	TestFixtures.check(res, "the first filled tab opens with its rows",
		dialog.detail_shown() and dialog.active_tab() == LevelUpDialog.TAB_LIFEPATH
			and dialog.pane_rows() == (["Hard Winter"] as Array[String]),
		"tab '%s', %s" % [dialog.active_tab(), str(dialog.pane_rows())])
	dialog.select_tab(LevelUpDialog.TAB_PERKS)
	TestFixtures.check(res, "the perk tab lists the perks the record carries",
		dialog.active_tab() == LevelUpDialog.TAB_PERKS
			and dialog.pane_rows() == (["Thick Skin"] as Array[String]),
		"tab '%s', %s" % [dialog.active_tab(), str(dialog.pane_rows())])
	var blocked: Array[String] = []
	for button: BevelButton in dialog.tab_buttons():
		if button.disabled:
			blocked.append(String(button.name))
	TestFixtures.check(res, "a tab with nothing in the record is blocked",
		blocked == ([LevelUpDialog.TAB_SKILLS] as Array[String]), str(blocked))
	await _drop(host, dialog)


#The change rows arrive one at a time; any press fills the rest at once.
static func _case_stagger(res: Dictionary, host: Node) -> void:
	var record: Dictionary = _record(4, true, {
		"changes": [["wile", 3, 4], ["pace", 5, 6]],
		"notes": ["banked 1"],
	})
	var dialog: LevelUpDialog = _solo(host, record)
	dialog.set_time(dialog.rows_at() - TICK)
	var before: int = dialog.change_rows().size()
	dialog.set_time(dialog.rows_at() + TICK)
	var one: Array[String] = dialog.change_rows()
	dialog.set_time(dialog.rows_at() + LevelUpDialog.ROW_STAGGER + TICK)
	var two: int = dialog.change_rows().size()
	TestFixtures.check(res, "the change rows arrive one at a time on the stagger",
		before == 0 and one.size() == 1 and two == 2 and not dialog.rows_full(),
		"%d then %d then %d rows" % [before, one.size(), two])
	TestFixtures.check(res, "a change row reads as a plain ASCII before and after",
		one == (["WIL 3 > 4 (+1)"] as Array[String]), str(one))
	dialog.fill_all()
	TestFixtures.check(res, "fill_all puts every row on screen, notes last",
		dialog.rows_full()
			and dialog.change_rows() == (["WIL 3 > 4 (+1)", "PACE 5 > 6 (+1)",
				"banked 1"] as Array[String]),
		str(dialog.change_rows()))
	await _drop(host, dialog)


#A record with no event, perk or skill in it drops the detail pane entirely.
static func _case_no_detail(res: Dictionary, host: Node) -> void:
	var dialog: LevelUpDialog = _solo(host, _one_change(4))
	dialog.fill_all()
	TestFixtures.check(res, "a record with no pane content hides the detail panel",
		not dialog.detail_shown() and dialog.active_tab() == "" and dialog.pane_rows().is_empty(),
		"shown %s, tab '%s'" % [dialog.detail_shown(), dialog.active_tab()])
	TestFixtures.check(res, "the change list takes the height the pane left",
		dialog.change_scroll.size_flags_vertical == Control.SIZE_EXPAND_FILL,
		"flags %d" % dialog.change_scroll.size_flags_vertical)
	await _drop(host, dialog)


#The box is square and stays square whatever the record holds.
static func _case_box(res: Dictionary, host: Node) -> void:
	var small_dialog: LevelUpDialog = _solo(host, _one_change(4))
	small_dialog.fill_all()
	await TestFixtures.frames(host, 2)
	var small: Vector2 = small_dialog.box.size
	TestFixtures.check(res, "the box measures 560 by 560 after a layout pass",
		small.is_equal_approx(Vector2(BOX_SIDE, BOX_SIDE)), str(small))
	await _drop(host, small_dialog)
	var long_rows: Array = _numeric_rows(12)
	var long_dialog: LevelUpDialog = _solo(host, _record(4, true, {"changes": long_rows}))
	long_dialog.fill_all()
	await TestFixtures.frames(host, 2)
	var full: Vector2 = long_dialog.box.size
	TestFixtures.check(res, "a long change list scrolls instead of growing the box",
		full.is_equal_approx(Vector2(BOX_SIDE, BOX_SIDE)), str(full))
	TestFixtures.check(res, "every row of a long list is still reachable",
		long_dialog.change_rows().size() == 12, "%d rows" % long_dialog.change_rows().size())
	await _drop(host, long_dialog)


#Every entitlement in hand: the rows read their own numbers and wear no lock.
static func _case_all_open(res: Dictionary, host: Node) -> void:
	SubscriptionManager.max_out()
	var dialog: LevelUpDialog = _solo(host, _one_change(4))
	dialog.fill_all()
	TestFixtures.check(res, "with every entitlement in hand no row is locked",
		dialog.locked_keys().is_empty()
			and dialog.change_rows() == (["WIL 3 > 4 (+1)"] as Array[String]),
		"%s locked %s" % [str(dialog.change_rows()), str(dialog.locked_keys())])
	await _drop(host, dialog)


#The Wile entitlement withdrawn: the row keeps its shape and gives up its numbers.
static func _case_locked_row(res: Dictionary, host: Node) -> void:
	SubscriptionManager.set_entitlements({MercLocks.K_WILE: false})
	var dialog: LevelUpDialog = _solo(host, _record(4, true, {"changes": [["wile", 37, 38]]}))
	dialog.fill_all()
	TestFixtures.check(res, "a row the guild cannot see reads a question mark throughout",
		dialog.change_rows() == (["WIL ? > ? (+?)"] as Array[String])
			and dialog.locked_keys() == ([MercLocks.K_WILE] as Array[String]),
		"%s locked %s" % [str(dialog.change_rows()), str(dialog.locked_keys())])
	var carried: String = _text_of(dialog)
	TestFixtures.check(res, "the value behind the lock is in none of the dialog's node text",
		not carried.contains("37") and not carried.contains("38"), carried.substr(0, 120))
	var gate: FeatureLock = dialog.row_lock(MercLocks.K_WILE)
	var copy: String = "" if gate == null else " ".join(gate.copy_lines())
	TestFixtures.check(res, "the locked row's own lock carries the copy the notice used to carry",
		gate != null and copy.contains(MercLocks.feature_of(MercLocks.K_WILE)), copy)
	await _drop(host, dialog)
	SubscriptionManager.max_out()


#No plan gates the five pool rows. Stripped back to Free with nothing owned they still read
#their real numbers and wear no lock.
static func _case_physical_open(res: Dictionary, host: Node) -> void:
	var record: Dictionary = _record(4, true, {"changes": [
		["pace", 5, 6], ["action_points", 5, 6], ["maximum_magic_points", 5, 6],
		["maximum_endurance_points", 5, 6], ["maximum_hit_points", 10, 11]]})
	SubscriptionManager.reset()
	var dialog: LevelUpDialog = _solo(host, record)
	dialog.fill_all()
	TestFixtures.check(res, "hit points, endurance, magic, action points and pace are never gated",
		dialog.locked_keys().is_empty()
			and dialog.change_rows() == (["HP 10 > 11 (+1)", "EP 5 > 6 (+1)", "MP 5 > 6 (+1)",
				"AP 5 > 6 (+1)", "PACE 5 > 6 (+1)"] as Array[String]),
		"%s %s" % [str(dialog.locked_keys()), str(dialog.change_rows())])
	var carried: String = _text_of(dialog)
	TestFixtures.check(res, "no pool row hides behind a question mark on the bare plan",
		not carried.contains(LevelUpDialog.HIDDEN_DELTA), carried.substr(0, 120))
	await _drop(host, dialog)
	SubscriptionManager.max_out()


#A plan change must not reflow the list: the same rows locked measure the same and the box holds.
static func _case_lock_layout(res: Dictionary, host: Node) -> void:
	var rows: Array = _numeric_rows(GainRecord.SHOWN.size())
	var open_dialog: LevelUpDialog = _solo(host, _record(4, true, {"changes": rows}))
	open_dialog.fill_all()
	await TestFixtures.frames(host, 2)
	var open_sizes: Array[Vector2] = open_dialog.row_sizes()
	var open_box: Vector2 = open_dialog.box.size
	await _drop(host, open_dialog)
	#The pool rows are open on every plan, so the four attribute keys are all that can shut.
	SubscriptionManager.set_entitlements({MercLocks.K_COGNITION: false,
		MercLocks.K_DEXTERITY: false, MercLocks.K_VIGOR: false, MercLocks.K_WILE: false})
	var shut_dialog: LevelUpDialog = _solo(host, _record(4, true, {"changes": rows}))
	shut_dialog.fill_all()
	await TestFixtures.frames(host, 2)
	var shut_sizes: Array[Vector2] = shut_dialog.row_sizes()
	var same: bool = not open_sizes.is_empty() and open_sizes.size() == shut_sizes.size()
	for index: int in range(mini(open_sizes.size(), shut_sizes.size())):
		same = same and is_equal_approx(open_sizes[index].y, shut_sizes[index].y)
	TestFixtures.check(res, "a locked row measures the same height as the row it stands in for",
		same, "%s against %s" % [str(open_sizes), str(shut_sizes)])
	TestFixtures.check(res, "every gated row locked leaves the box 560 by 560",
		shut_dialog.locked_keys().size() == 4
			and shut_dialog.box.size.is_equal_approx(Vector2(BOX_SIDE, BOX_SIDE))
			and open_box.is_equal_approx(Vector2(BOX_SIDE, BOX_SIDE)),
		"%s over %d keys, open %s" % [str(shut_dialog.box.size),
			shut_dialog.locked_keys().size(), str(open_box)])
	await _drop(host, shut_dialog)
	SubscriptionManager.max_out()


#A gated tab keeps its button and shows the lock block the Merc Viewer's tabs show.
static func _case_gated_tab(res: Dictionary, host: Node) -> void:
	SubscriptionManager.set_entitlements({MercLocks.K_LIFEPATH: false})
	var record: Dictionary = _record(5, false, {
		"lifepaths": ["Hard Winter"],
		"perks": ["Thick Skin"],
		"changes": [["wile", 3, 4]],
	})
	var dialog: LevelUpDialog = _solo(host, record)
	dialog.select_tab(LevelUpDialog.TAB_LIFEPATH)
	var shut_button: bool = false
	for button: BevelButton in dialog.tab_buttons():
		if String(button.name) == LevelUpDialog.TAB_LIFEPATH:
			shut_button = button.disabled
	TestFixtures.check(res, "a gated tab shows its lock block in place of its rows",
		dialog.pane_locks() == ([MercLocks.K_LIFEPATH] as Array[String])
			and dialog.pane_rows().is_empty()
			and dialog.tab_lock(LevelUpDialog.TAB_LIFEPATH) == MercLocks.K_LIFEPATH,
		"%s rows %s" % [str(dialog.pane_locks()), str(dialog.pane_rows())])
	TestFixtures.check(res, "the gated tab is still pressable, so the player sees what is missing",
		not shut_button, "disabled %s" % shut_button)
	dialog.select_tab(LevelUpDialog.TAB_PERKS)
	TestFixtures.check(res, "the tab beside it is untouched and lists its own rows",
		dialog.pane_locks().is_empty()
			and dialog.pane_rows() == (["Thick Skin"] as Array[String]),
		"%s %s" % [str(dialog.pane_locks()), str(dialog.pane_rows())])
	await _drop(host, dialog)
	SubscriptionManager.max_out()


#Row order is the record's own. GainRecord writes in whitelist order and the dialog adds no sort
#of its own, so a record handed over out of order is drawn out of order.
static func _case_record_order(res: Dictionary, host: Node) -> void:
	var record: Dictionary = _record(4, true, {"changes": [["cognition", 3, 4],
		["maximum_hit_points", 10, 11], ["pace", 5, 6]]})
	var written: Array[String] = []
	for entry: Dictionary in (record.get("changes", []) as Array):
		written.append(String(entry.get("key", "")))
	(record["changes"] as Array).reverse()
	var flipped: Array[String] = []
	for entry: Dictionary in (record.get("changes", []) as Array):
		flipped.append(String(entry.get("key", "")))
	var dialog: LevelUpDialog = _solo(host, record)
	dialog.fill_all()
	TestFixtures.check(res, "the record holds its rows in whitelist order whoever wrote them",
		written == (["cognition", "maximum_hit_points", "pace"] as Array[String]), str(written))
	TestFixtures.check(res, "the dialog draws the record's order and sorts nothing itself",
		dialog.row_keys() == flipped, "%s drew %s" % [str(flipped), str(dialog.row_keys())])
	await _drop(host, dialog)


#A string of exactly 64 characters, built out of a word so it still breaks like a real name.
static func _long(word: String) -> String:
	return word.repeat(6).substr(0, 64)


#Pro and Enterprise locks look the same on the row, so the copy is what names the plan. The row's
#own lock carries it now that the notice is gone.
static func _case_lock_copy(res: Dictionary, host: Node) -> void:
	SubscriptionManager.reset()
	SubscriptionManager.set_entitlements({MercLocks.K_WILE: false})
	var dialog: LevelUpDialog = _solo(host, _record(4, true, {"changes": [["wile", 3, 4]]}))
	dialog.fill_all()
	var gate: FeatureLock = dialog.row_lock(MercLocks.K_WILE)
	var copy: String = "" if gate == null else str(gate.copy_lines())
	TestFixtures.check(res, "a Wile row on the bare plan is sold Mercday Enterprise",
		gate != null and copy.contains(MercLocks.ENTERPRISE) and not copy.contains(MercLocks.PRO),
		copy)
	var pro: String = str(FeatureLock.build_copy(MercLocks.feature_of(MercLocks.K_PHYSICAL),
		MercLocks.plan_of(MercLocks.K_PHYSICAL), MercLocks.upgrade_name_of(MercLocks.K_PHYSICAL),
		MercLocks.upgrade_id_of(MercLocks.K_PHYSICAL), MercLocks.tier_of(MercLocks.K_PHYSICAL),
		MercLocks.tiers_of(MercLocks.K_PHYSICAL), "view"))
	TestFixtures.check(res, "a Pro gated feature is sold Mercday Pro down the same copy path",
		pro.contains(MercLocks.PRO)
			and MercLocks.plan_of(MercLocks.K_PHYSICAL) != MercLocks.plan_of(MercLocks.K_WILE),
		pro)
	await _drop(host, dialog)
	SubscriptionManager.max_out()


#Every string in the record 64 characters long, every gated row locked and a gated pane open. The
#box is the acceptance test: nothing a record carries may widen it.
static func _case_long_text(res: Dictionary, host: Node) -> void:
	SubscriptionManager.set_entitlements({MercLocks.K_COGNITION: false,
		MercLocks.K_DEXTERITY: false, MercLocks.K_VIGOR: false, MercLocks.K_WILE: false,
		MercLocks.K_LIFEPATH: false})
	var record: Dictionary = _record(4, true, {
		"changes": [["cognition", 3, 4], ["dexterity", 3, 4], ["vigor", 3, 4], ["wile", 3, 4]],
		"lifepaths": [_long("Greyhollow ")],
		"perks": [_long("Thornfield ")],
		"notes": [_long("Banked one ")],
	})
	var dialog: LevelUpDialog = _solo(host, record)
	dialog.title = _long("Bartholomew ")
	dialog.name_label.text = dialog.title
	dialog.sub_label.text = _long("Longbowman ")
	dialog.sub_label.visible = true
	dialog.select_tab(LevelUpDialog.TAB_LIFEPATH)
	dialog.fill_all()
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "64 character strings everywhere still leave the box 560 by 560",
		dialog.box.size.is_equal_approx(Vector2(BOX_SIDE, BOX_SIDE)) and dialog.title.length() == 64,
		"%s over %d characters" % [str(dialog.box.size), dialog.title.length()])
	TestFixtures.check(res, "the right column holds its one named width whatever a row carries",
		dialog.right_column.size.x <= LevelUpDialog.RIGHT_WIDTH + 0.5
			and dialog.locked_keys().size() == 4
			and dialog.pane_locks() == ([MercLocks.K_LIFEPATH] as Array[String]),
		"%.1f wide over %d locked" % [dialog.right_column.size.x, dialog.locked_keys().size()])
	dialog.select_tab(LevelUpDialog.TAB_PERKS)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "a 64 character perk name clips in its pane instead of growing the box",
		dialog.box.size.is_equal_approx(Vector2(BOX_SIDE, BOX_SIDE))
			and dialog.pane_rows().size() == 1,
		"%s over %s" % [str(dialog.box.size), str(dialog.pane_rows().size())])
	await _drop(host, dialog)
	SubscriptionManager.max_out()


#The burst, the punch and the plates: every value a pure function of the dialog clock, and the
#whole fanfare behind fanfare() so a lifepath record stays quiet.
static func _case_fanfare_chrome(res: Dictionary, host: Node) -> void:
	var dialog: LevelUpDialog = _solo(host, _record(4, true, {"changes": [["wile", 3, 4],
		["vigor", 3, 4]], "notes": ["banked 1 skill point"]}))
	dialog.set_time(LevelUpDialog.BADGE_SPAN - TICK)
	var before: float = dialog.burst_phase()
	var rest: float = dialog.badge_punch()
	dialog.set_time(LevelUpDialog.BADGE_SPAN + TICK)
	TestFixtures.check(res, "the burst and the punch both wait for the badge to land",
		dialog.burst_shown() and before == 0.0 and is_equal_approx(rest, 1.0)
			and dialog.burst_phase() > 0.0 and dialog.badge_punch() > 1.0,
		"phase %.3f then %.3f, punch %.3f then %.3f" % [before, dialog.burst_phase(), rest,
			dialog.badge_punch()])
	dialog.set_time(dialog.end_at())
	TestFixtures.check(res, "the burst runs out and the plate settles back to its own size",
		dialog.burst_phase() >= 1.0 and is_equal_approx(dialog.badge_punch(), 1.0),
		"phase %.3f punch %.3f" % [dialog.burst_phase(), dialog.badge_punch()])
	var moment: float = dialog.rows_at() + LevelUpDialog.ROW_STAGGER + TICK
	dialog.set_time(moment)
	var once: Array[float] = dialog.row_scales()
	var once_phase: float = dialog.burst_phase()
	dialog.set_time(0.0)
	dialog.set_time(moment)
	TestFixtures.check(res, "set_time reads the same moment the same way twice over",
		not once.is_empty() and once == dialog.row_scales()
			and is_equal_approx(once_phase, dialog.burst_phase()),
		"%s against %s" % [str(once), str(dialog.row_scales())])
	var plates: int = 0
	var chips: int = 0
	for child: Node in dialog.changes.get_children():
		var plate: PanelContainer = child as PanelContainer
		if plate == null:
			continue
		plates += 1
		if plate.get_child(0).get_child(0) is PanelContainer:
			chips += 1
	TestFixtures.check(res, "every change row and every note sits on its own plate",
		plates == 3 and chips == 2, "%d plates holding %d chips" % [plates, chips])
	await _drop(host, dialog)
	var quiet: LevelUpDialog = _solo(host, _record(5, false, {"changes": [["wile", 3, 4]]}))
	quiet.fill_all()
	TestFixtures.check(res, "a lifepath record gets no burst, no punch and no flash",
		not quiet.burst_shown() and quiet.burst_phase() == 0.0
			and is_equal_approx(quiet.badge_punch(), 1.0)
			and quiet.badge.modulate.is_equal_approx(Color.WHITE),
		"shown %s, phase %.3f, punch %.3f" % [quiet.burst_shown(), quiet.burst_phase(),
			quiet.badge_punch()])
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "the plates and the burst leave the box 560 by 560",
		quiet.box.size.is_equal_approx(Vector2(BOX_SIDE, BOX_SIDE)), str(quiet.box.size))
	await _drop(host, quiet)
