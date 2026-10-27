class_name BuilderWidgetCases

#BuilderPageTests widgets: TraditionBalance, ToolDuration, StepTree, ConsequenceSteppers, PercentPickList, ToolHideMenu.

const PICK_ENTRIES: Array[Dictionary] = [{"key": "Clever (Cognition)", "label": "Clever", "group": "Cognition"},
	{"key": "Notice (Cognition)", "label": "Notice", "group": "Cognition"},
	{"key": "Attack (Dexterity)", "label": "Attack", "group": "Dexterity"},
	{"key": "Endure (Vigor)", "label": "Endure", "group": "Vigor"}]
const SORT_ENTRIES: Array[Dictionary] = [
	{"key": "Rope", "label": "Rope", "group": "", "category": "Gear", "rarity": "Common"},
	{"key": "Atlas", "label": "Atlas", "group": "", "category": "Books", "rarity": "Rare"},
	{"key": "Lockpick", "label": "Lockpick", "group": "", "category": "Gear", "rarity": "Uncommon"},
	{"key": "Codex", "label": "Codex", "group": "", "category": "Books", "rarity": "Legendary"},
	{"key": "Charm", "label": "Charm", "group": "", "category": "", "rarity": "Very Rare"},
	{"key": "Zither", "label": "Zither", "group": "", "category": "Music", "rarity": ""}]


static func run(res: Dictionary, host: Control) -> void:
	_case_tradition_balance(res)
	_case_duration_control(res, host)
	_case_tree_shape(res, host)
	_case_tree_collapse_kept(res, host)
	_case_tree_cap_disables_plus(res, host)
	_case_tree_signals(res, host)
	_case_consequence_steppers(res, host)
	_case_percent_pick_list(res, host)
	_case_pick_check_floor(res, host)
	_case_pick_sort_name(res, host)
	_case_pick_sort_category(res, host)
	_case_pick_sort_rarity(res, host)
	_case_pick_sort_picked(res, host)
	_case_pick_sort_unknown(res, host)
	_case_pick_sort_keeps_binding(res, host)
	_case_pick_hide(res, host)
	_case_pick_view_silent(res, host)
	_case_pick_view_kept(res, host)
	_case_pick_caption(res, host)
	_case_pick_marks(res, host)
	_case_pick_colors(res)
	_case_pick_search_marks(res, host)
	_case_pick_check_width(res, host)
	_case_hide_menu(res, host)
	_case_hide_menu_in_list(res, host)
	_case_hide_menu_marks(res, host)


static func _pick_text(picks: Array[Dictionary]) -> String:
	var out: Array[String] = []
	for entry: Dictionary in picks:
		out.append("%s %d" % [String(entry.get("name", "")), int(entry.get("percent", 0))])
	return ", ".join(out)


static func _case_tradition_balance(res: Dictionary) -> void:
	var bad: Array[String] = []
	var example: Array[int] = [15, 0, 5, 15, 0, 15, 0, 0, 0, 15]
	var example_want: Array[int] = [10, 0, 5, 15, 0, 10, 0, 0, 0, 10]
	BuilderPageTests._expect(bad, "rebalance example", TraditionBalance.rebalance(example, 3), example_want)
	var start: Array[int] = [-15, -15, -15, 0, 0, 0, 0, 0, 0, -15]
	var want: Array[int] = [-10, -10, -15, 0, 0, 0, 0, 0, 0, -15]
	BuilderPageTests._expect(bad, "negative side", TraditionBalance.rebalance(start, 9), want)
	var kept: Array[int] = [-15, -15, -15, 0, 0, 0, 0, 0, 0, -15]
	BuilderPageTests._expect(bad, "input kept", start, kept)
	var at_cap: Array[int] = [20, 15, 15, 0, 0, 0, 0, 0, 0, 0]
	BuilderPageTests._expect(bad, "a side at 50", TraditionBalance.rebalance(at_cap, 0), at_cap)
	var mixed: Array[int] = [30, 25, -40, -20, 0, 0, 0, 0, 0, 0]
	var mixed_want: Array[int] = [30, 20, -40, -20, 0, 0, 0, 0, 0, 0]
	BuilderPageTests._expect(bad, "opposite side untouched", TraditionBalance.rebalance(mixed, 0), mixed_want)
	BuilderPageTests._expect(bad, "moved value 0", TraditionBalance.rebalance(start, 3), kept)
	BuilderPageTests._verdict(res, "tradition_balance", bad)


#A StepTree under host showing cell with plain views, rebuilt at once.
static func _tree_of(host: Control, cell: String) -> StepTree:
	var step_tree: StepTree = StepTree.new()
	host.add_child(step_tree)
	var steps: Array = TimelineGrammar.parse(cell)
	step_tree.show_tree(_tree_views(steps), steps, 0)
	step_tree.rebuild_now()
	return step_tree


static func _tree_views(steps: Array) -> Array[Dictionary]:
	var views: Array[Dictionary] = []
	for item: Variant in steps:
		var step: TimelineGrammar.Step = item
		views.append({"id": step.id, "kind": step.kind, "name_key": CompletionPage.NONE_KEY,
			"name_options": [{"key": CompletionPage.NONE_KEY, "label": CompletionPage.NONE_LABEL}], "fail": step.fail,
			"fail_locked": false, "fail_tip": "", "orphan_text": ""})
	return views


#Children sit in their parent's slot, the compact and slot "+" buttons, fail tags, the spine "+" and the badge.
static func _case_tree_shape(res: Dictionary, host: Control) -> void:
	var bad: Array[String] = []
	var step_tree: StepTree = _tree_of(host, BuilderTimelineTests.TL_TREE)
	BuilderPageTests._expect(bad, "count", step_tree.count(), 5)
	BuilderPageTests._expect(bad, "a1 in a ok slot",
		step_tree.node(1).get_parent() == step_tree.node(0).children_box("success"), true)
	BuilderPageTests._expect(bad, "a2 in a fail slot",
		step_tree.node(2).get_parent() == step_tree.node(0).children_box("failure"), true)
	BuilderPageTests._expect(bad, "a compact + ok", step_tree.plus_button(0, "ok").visible, false)
	BuilderPageTests._expect(bad, "a ok slot", step_tree.node(0).slot("success").visible, true)
	BuilderPageTests._expect(bad, "a slot foot", step_tree.plus_button(0, "slot_ok").visible, true)
	BuilderPageTests._expect(bad, "a1 + fail", step_tree.plus_button(1, "fail").visible, false)
	BuilderPageTests._expect(bad, "a1 fails contract", step_tree.node(1).tags_text().contains("fail"), true)
	BuilderPageTests._expect(bad, "a1 + ok", step_tree.plus_button(1, "ok").visible, true)
	BuilderPageTests._expect(bad, "c fail tag", step_tree.node(4).tags_text().contains("fail"), true)
	BuilderPageTests._expect(bad, "c no branch ghosts", "%s %s" % [step_tree.plus_button(4, "ok").visible,
		step_tree.plus_button(4, "fail").visible], "false false")
	BuilderPageTests._expect(bad, "b spine +", step_tree.plus_button(3, "spine").visible, true)
	BuilderPageTests._expect(bad, "c spine +", step_tree.plus_button(4, "spine").visible, false)
	BuilderPageTests._expect(bad, "a2 badge", step_tree.badge_text(2), "#3")
	step_tree.free()
	BuilderPageTests._verdict(res, "tree_shape", bad)


static func _case_tree_collapse_kept(res: Dictionary, host: Control) -> void:
	var bad: Array[String] = []
	var step_tree: StepTree = _tree_of(host, BuilderTimelineTests.TL_TREE)
	step_tree.node(0).collapse_toggled.emit(0, true)
	step_tree.rebuild_now()
	BuilderPageTests._expect(bad, "collapsed", step_tree.is_collapsed(0), true)
	BuilderPageTests._expect(bad, "ok slot hidden", step_tree.node(0).slot("success").visible, false)
	BuilderPageTests._expect(bad, "fail slot hidden", step_tree.node(0).slot("failure").visible, false)
	var same: Array = step_tree._steps
	step_tree.show_tree(_tree_views(same), same, 2)
	step_tree.rebuild_now()
	BuilderPageTests._expect(bad, "kept collapsed", step_tree.node(0).slot("success").visible, false)
	BuilderPageTests._expect(bad, "a2 still placed",
		step_tree.node(2).get_parent() == step_tree.node(0).children_box("failure"), true)
	step_tree.free()
	BuilderPageTests._verdict(res, "tree_collapse_kept", bad)


static func _case_tree_cap_disables_plus(res: Dictionary, host: Control) -> void:
	var bad: Array[String] = []
	var parts: PackedStringArray = ["a=event:A", "a1=event:B if a.success"]
	for n: int in range(2, TimelineGrammar.MAX_STEPS - 1):
		parts.append("x%d=event:C" % n)
	parts.append("z=event:D fail")
	var step_tree: StepTree = _tree_of(host, TimelineGrammar.SEP.join(parts))
	BuilderPageTests._expect(bad, "count", step_tree.count(), TimelineGrammar.MAX_STEPS)
	for i: int in range(step_tree.count()):
		for where: String in ["ok", "fail", "slot_ok", "slot_fail", "spine"]:
			if not step_tree.plus_button(i, where).disabled:
				bad.append("%d %s enabled" % [i, where])
	BuilderPageTests._expect(bad, "tip", step_tree.plus_button(0, "spine").tooltip_text, "12 steps max")
	step_tree.free()
	BuilderPageTests._verdict(res, "tree_cap_disables_plus", bad)


static func _case_tree_signals(res: Dictionary, host: Control) -> void:
	var bad: Array[String] = []
	var step_tree: StepTree = _tree_of(host, BuilderTimelineTests.TL_TREE)
	var got: Array[String] = []
	step_tree.plus_pressed.connect(func(i: int, where: String) -> void: got.append("plus %d %s" % [i, where]))
	step_tree.dropped.connect(func(from: int, i: int, where: String) -> void: got.append("drop %d %d %s" % [from, i, where]))
	step_tree.plus_button(0, "ok").pressed.emit()
	step_tree.node(3)._drop_data(Vector2(0.0, 5.0), {"step_index": 0})
	step_tree.node(3)._drop_data(Vector2(0.0, 25.0), {"step_index": 0})
	step_tree.node(0).slot("success")._drop_data(Vector2.ZERO, {"step_index": 3})
	step_tree.node(3)._drop_data(Vector2(0.0, 5.0), {"step_index": 3})
	BuilderPageTests._expect(bad, "emits", " | ".join(got), "plus 0 ok | drop 0 3 before | drop 0 3 after | drop 3 0 success")
	BuilderPageTests._expect(bad, "self refused", step_tree.node(3)._can_drop_data(Vector2.ZERO, {"step_index": 3}), false)
	step_tree.free()
	BuilderPageTests._verdict(res, "tree_signals", bad)


static func _case_duration_control(res: Dictionary, host: Control) -> void:
	var bad: Array[String] = []
	var duration: ToolDuration = ToolDuration.new()
	host.add_child(duration)
	BuilderPageTests._expect(bad, "default minutes", duration.minutes(), 60)
	BuilderPageTests._expect(bad, "default unit", duration.unit(), &"hours")
	BuilderPageTests._expect(bad, "default value", duration.value(), 1)
	duration.set_minutes(90)
	BuilderPageTests._expect(bad, "90", BuilderPageTests._duration_text(duration), "90 minutes")
	duration.set_minutes(2880)
	BuilderPageTests._expect(bad, "2880", BuilderPageTests._duration_text(duration), "2 days")
	duration.set_minutes(0)
	BuilderPageTests._expect(bad, "0", duration.minutes(), 60)
	duration.set_minutes(60000)
	BuilderPageTests._expect(bad, "60000", BuilderPageTests._duration_text(duration), "999 minutes")
	duration.set_minutes(60)
	var hits := TestFixtures.count_signal(duration.changed)
	duration.set_minutes(120)
	BuilderPageTests._expect(bad, "set_minutes silent", hits.count, 0)
	duration.stepper._move(1)
	duration.dropdown.select(&"days", true)
	BuilderPageTests._expect(bad, "3 days", "%s = %d" % [BuilderPageTests._duration_text(duration), duration.minutes()],
		"3 days = 4320")
	duration.dropdown.select(&"days", true)
	hits.stop()
	BuilderPageTests._expect(bad, "emissions", hits.count, 2)
	duration.queue_free()
	BuilderPageTests._verdict(res, "duration_control", bad)


static func _case_consequence_steppers(res: Dictionary, host: Control) -> void:
	var bad: Array[String] = []
	var steppers: ConsequenceSteppers = ConsequenceSteppers.new()
	host.add_child(steppers)
	var hits := TestFixtures.count_signal(steppers.changed)
	steppers.set_values({"hp": -2, "guild": -1})
	var got: Dictionary = steppers.values()
	BuilderPageTests._expect(bad, "kinds", ",".join(PackedStringArray(got.keys())), "retry,hp,ep,mp,guild,flaws")
	BuilderPageTests._expect(bad, "flaws caption", String(ConsequenceSteppers.CAPTIONS.get("flaws", "")), "Flaws")
	BuilderPageTests._expect(bad, "hp", int(got.get("hp", 0)), -2)
	BuilderPageTests._expect(bad, "guild", int(got.get("guild", 0)), -1)
	BuilderPageTests._expect(bad, "cell", CheckSheet.format_consequence(got), "hp -2, guild -1")
	BuilderPageTests._expect(bad, "set_values silent", hits.count, 0)
	var hp: ToolQuantityStepper = steppers.stepper("hp")
	var rejects := TestFixtures.count_signal(hp.rejected)
	hp._move(-20)
	BuilderPageTests._expect(bad, "floor", hp.value, CheckSheet.CONSEQUENCE_MIN)
	hp._move(-1)
	BuilderPageTests._expect(bad, "still the floor", hp.value, CheckSheet.CONSEQUENCE_MIN)
	rejects.stop()
	hits.stop()
	BuilderPageTests._expect(bad, "rejected", rejects.count, 2)
	BuilderPageTests._expect(bad, "changed", hits.count, 1)
	var flaws: ToolQuantityStepper = steppers.stepper("flaws")
	BuilderPageTests._expect(bad, "flaws max", flaws.max_value, 9)
	BuilderPageTests._expect(bad, "flaws min", flaws.min_value, 0)
	BuilderPageTests._expect(bad, "hp scope shown", steppers.scope_row("hp").visible, true)
	BuilderPageTests._expect(bad, "ep scope hidden", steppers.scope_row("ep").visible, false)
	BuilderPageTests._expect(bad, "guild has no scope", steppers.scope_row("guild") == null, true)
	BuilderPageTests._expect(bad, "scopes default", steppers.scopes().size(), 0)
	steppers.set_scopes({"hp": "all"})
	BuilderPageTests._expect(bad, "scopes round trip", str(steppers.scopes()), str({"hp": "all"}))
	hits.resume()
	(steppers.scope_row("hp").get_child(0) as BaseButton).button_pressed = true
	hits.stop()
	BuilderPageTests._expect(bad, "scope pick changed", hits.count, 2)
	BuilderPageTests._expect(bad, "scope back to roller", steppers.scopes().size(), 0)
	steppers.set_values({"ep": -1})
	BuilderPageTests._expect(bad, "hp scope hidden at 0", steppers.scope_row("hp").visible, false)
	BuilderPageTests._expect(bad, "ep scope shown", steppers.scope_row("ep").visible, true)
	steppers.queue_free()
	BuilderPageTests._verdict(res, "consequence_steppers", bad)


static func _case_percent_pick_list(res: Dictionary, host: Control) -> void:
	var bad: Array[String] = []
	var list: PercentPickList = PercentPickList.new()
	host.add_child(list)
	list.set_entries(PICK_ENTRIES)
	BuilderPageTests._expect(bad, "all shown", ",".join(list.visible_keys()), ",".join(_entry_keys()))
	var hits := TestFixtures.count_signal(list.changed)
	var picks: Array[Dictionary] = [{"name": "Attack (Dexterity)", "percent": 10}, {"name": BuilderPageTests.CLEVER,
		"percent": 5}]
	list.set_picked(picks)
	BuilderPageTests._expect(bad, "set_picked silent", hits.count, 0)
	BuilderPageTests._expect(bad, "picked in entry order", _pick_text(list.picked()),
		"Clever (Cognition) 5, Attack (Dexterity) 10")
	var groups: Array[String] = ["Cognition"]
	list.set_groups_visible(groups)
	BuilderPageTests._expect(bad, "groups", ",".join(list.visible_keys()), "Clever (Cognition),Notice (Cognition)")
	BuilderPageTests._expect(bad, "Attack off", list.check_for("Attack (Dexterity)").button_pressed, false)
	BuilderPageTests._expect(bad, "group drop emits once", hits.count, 1)
	list.set_filter("cle")
	BuilderPageTests._expect(bad, "filter", ",".join(list.visible_keys()), BuilderPageTests.CLEVER)
	list.set_filter("")
	list.check_for("Notice (Cognition)").button_pressed = true
	list.slider_for("Notice (Cognition)")._apply(15.0)
	BuilderPageTests._expect(bad, "picked", _pick_text(list.picked()), "Clever (Cognition) 5, Notice (Cognition) 15")
	BuilderPageTests._expect(bad, "user moves emit", hits.count, 3)
	hits.stop()
	list.queue_free()
	BuilderPageTests._verdict(res, "percent_pick_list", bad)


static func _entry_keys() -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in PICK_ENTRIES:
		out.append(String(entry.get("key", "")))
	return out


static func _sort_list(host: Control) -> PercentPickList:
	var list: PercentPickList = PercentPickList.new()
	host.add_child(list)
	list.set_entries(SORT_ENTRIES)
	return list


#A check starts at 5, a checked row snaps up to 5 and emits only when its value moved; a load keeps 0.
static func _case_pick_check_floor(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var hits := TestFixtures.count_signal(list.changed)
	var rope: ToolFilterCheckRow = list.check_for("Rope")
	var slider: ToolPixelSlider = list.slider_for("Rope")
	var bad: Array[String] = []
	rope.button_pressed = true
	BuilderPageTests._expect(bad, "slider", roundi(slider.value), 5)
	BuilderPageTests._expect(bad, "picked", _pick_text(list.picked()), "Rope 5")
	BuilderPageTests._expect(bad, "emits", hits.count, 1)
	BuilderPageTests._verdict(res, "pick_check_floor_check", bad)
	bad = []
	slider._apply(0.0)
	BuilderPageTests._expect(bad, "drag to 0", "%d %d" % [roundi(slider.value), hits.count], "5 1")
	slider._apply(10.0)
	BuilderPageTests._expect(bad, "drag to 10", "%d %d" % [roundi(slider.value), hits.count], "10 2")
	slider._apply(0.0)
	BuilderPageTests._expect(bad, "drag 10 to 0", "%d %d" % [roundi(slider.value), hits.count], "5 3")
	BuilderPageTests._verdict(res, "pick_check_floor_drag", bad)
	bad = []
	rope.button_pressed = false
	BuilderPageTests._expect(bad, "uncheck", "%d %s %d" % [roundi(slider.value), slider.disabled, hits.count], "0 true 4")
	BuilderPageTests._verdict(res, "pick_check_floor_uncheck", bad)
	bad = []
	var loaded: Array[Dictionary] = [{"name": "Rope", "percent": 0}]
	list.set_picked(loaded)
	BuilderPageTests._expect(bad, "on at 0", "%s %d" % [rope.button_pressed, roundi(slider.value)], "true 0")
	BuilderPageTests._expect(bad, "silent", hits.count, 4)
	BuilderPageTests._expect(bad, "picked", _pick_text(list.picked()), "Rope 0")
	BuilderPageTests._verdict(res, "pick_check_floor_load", bad)
	hits.stop()
	list.queue_free()


static func _case_pick_sort_name(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "mode", list.sort_mode(), PercentPickList.SORT_NAME)
	BuilderPageTests._expect(bad, "display", BuilderPageTests._keys_text(list.display_keys()),
		"Atlas,Charm,Codex,Lockpick,Rope,Zither")
	BuilderPageTests._expect(bad, "entry order", BuilderPageTests._keys_text(list.visible_keys()),
		"Rope,Atlas,Lockpick,Codex,Charm,Zither")
	var first_row: Node = list.list.get_child(0)
	BuilderPageTests._expect(bad, "first row node", first_row == list.check_for("Atlas").get_parent(), true)
	BuilderPageTests._verdict(res, "pick_sort_name", bad)
	list.queue_free()


static func _case_pick_sort_category(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	list.set_sort(PercentPickList.SORT_CATEGORY)
	BuilderPageTests._expect(bad, "display", BuilderPageTests._keys_text(list.display_keys()),
		"Atlas,Codex,Lockpick,Rope,Zither,Charm")
	BuilderPageTests._verdict(res, "pick_sort_category", bad)
	list.queue_free()


static func _case_pick_sort_rarity(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	list.set_sort(PercentPickList.SORT_RARITY)
	BuilderPageTests._expect(bad, "display", BuilderPageTests._keys_text(list.display_keys()),
		"Rope,Lockpick,Atlas,Charm,Codex,Zither")
	BuilderPageTests._verdict(res, "pick_sort_rarity", bad)
	list.queue_free()


static func _case_pick_sort_picked(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	var picks: Array[Dictionary] = [{"name": "Rope", "percent": 5}, {"name": "Codex", "percent": 10}]
	list.set_picked(picks)
	list.set_sort(PercentPickList.SORT_PICKED)
	BuilderPageTests._expect(bad, "display", BuilderPageTests._keys_text(list.display_keys()),
		"Codex,Rope,Atlas,Charm,Lockpick,Zither")
	BuilderPageTests._expect(bad, "picked", _pick_text(list.picked()), "Rope 5, Codex 10")
	BuilderPageTests._verdict(res, "pick_sort_picked", bad)
	list.queue_free()


static func _case_pick_sort_unknown(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	list.set_sort(PercentPickList.SORT_RARITY)
	list.set_sort(&"nope")
	BuilderPageTests._expect(bad, "mode", list.sort_mode(), PercentPickList.SORT_NAME)
	BuilderPageTests._expect(bad, "shown", list.sort_dropdown.button_text(), "Sort: Name")
	BuilderPageTests._verdict(res, "pick_sort_unknown", bad)
	list.queue_free()


#A user toggle never moves a row; the row arrays stay bound by entry index.
static func _case_pick_sort_keeps_binding(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	list.set_sort(PercentPickList.SORT_RARITY)
	list.check_for("Atlas").button_pressed = true
	BuilderPageTests._expect(bad, "picked", _pick_text(list.picked()), "Atlas 5")
	BuilderPageTests._expect(bad, "unchanged", BuilderPageTests._keys_text(list.display_keys()),
		"Rope,Lockpick,Atlas,Charm,Codex,Zither")
	list.set_sort(PercentPickList.SORT_PICKED)
	BuilderPageTests._expect(bad, "picked sort", BuilderPageTests._keys_text(list.display_keys()),
		"Atlas,Charm,Codex,Lockpick,Rope,Zither")
	BuilderPageTests._expect(bad, "slider bound", roundi(list.slider_for("Atlas").value), 5)
	BuilderPageTests._verdict(res, "pick_sort_keeps_binding", bad)
	list.queue_free()


static func _case_pick_hide(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	var gear: Array[String] = ["Gear"]
	var legendary: Array[String] = ["Legendary"]
	var none: Array[String] = []
	list.set_hidden(gear, legendary)
	BuilderPageTests._expect(bad, "display", BuilderPageTests._keys_text(list.display_keys()), "Atlas,Charm,Zither")
	BuilderPageTests._expect(bad, "categories", BuilderPageTests._keys_text(list.hidden_categories()), "Gear")
	BuilderPageTests._expect(bad, "rarities", BuilderPageTests._keys_text(list.hidden_rarities()), "Legendary")
	BuilderPageTests._expect(bad, "menu filtering", list.hide_menu.is_filtering(), true)
	BuilderPageTests._verdict(res, "pick_hide", bad)
	bad = []
	var rope: Array[Dictionary] = [{"name": "Rope", "percent": 5}]
	list.set_picked(rope)
	BuilderPageTests._expect(bad, "checked shows", BuilderPageTests._keys_text(list.display_keys()), "Atlas,Charm,Rope,Zither")
	list.set_filter("ch")
	BuilderPageTests._expect(bad, "text filter", BuilderPageTests._keys_text(list.display_keys()), "Charm")
	list.set_filter("")
	BuilderPageTests._verdict(res, "pick_hide_checked", bad)
	bad = []
	var nope: Array[String] = ["Nope"]
	list.set_hidden(nope, none)
	BuilderPageTests._expect(bad, "unknown dropped", "%d %d" % [list.hidden_categories().size(),
		list.hidden_rarities().size()], "0 0")
	BuilderPageTests._expect(bad, "all shown", list.display_keys().size(), 6)
	var blank: Array[String] = [""]
	list.set_hidden(blank, blank)
	BuilderPageTests._expect(bad, "blank values", BuilderPageTests._keys_text(list.display_keys()), "Atlas,Codex,Lockpick,Rope")
	BuilderPageTests._verdict(res, "pick_hide_values", bad)
	list.queue_free()


static func _case_pick_view_silent(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var hits := TestFixtures.count_signal(list.changed)
	var bad: Array[String] = []
	var gear: Array[String] = ["Gear"]
	var none: Array[String] = []
	list.set_sort(PercentPickList.SORT_RARITY)
	list.set_hidden(gear, none)
	list.set_category_caption("Kind")
	list.set_hidden(none, none)
	list.set_sort(PercentPickList.SORT_NAME)
	list.sort_dropdown.select(&"rarity", true)
	BuilderPageTests._expect(bad, "picked mode", list.sort_mode(), PercentPickList.SORT_RARITY)
	BuilderPageTests._expect(bad, "picked sorts", BuilderPageTests._keys_text(list.display_keys()),
		"Rope,Lockpick,Atlas,Charm,Codex,Zither")
	BuilderPageTests._expect(bad, "emits", hits.count, 0)
	BuilderPageTests._verdict(res, "pick_view_silent", bad)
	hits.stop()
	list.queue_free()


static func _case_pick_view_kept(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var hits := TestFixtures.count_signal(list.changed)
	var bad: Array[String] = []
	var none: Array[String] = []
	list.set_sort(PercentPickList.SORT_RARITY)
	var legendary: Array[String] = ["Legendary"]
	list.set_hidden(none, legendary)
	list.set_entries(SORT_ENTRIES)
	list.clear()
	BuilderPageTests._expect(bad, "mode", list.sort_mode(), PercentPickList.SORT_RARITY)
	BuilderPageTests._expect(bad, "hidden", BuilderPageTests._keys_text(list.hidden_rarities()), "Legendary")
	BuilderPageTests._expect(bad, "display", BuilderPageTests._keys_text(list.display_keys()),
		"Rope,Lockpick,Atlas,Charm,Zither")
	BuilderPageTests._expect(bad, "emits", hits.count, 0)
	BuilderPageTests._verdict(res, "pick_view_kept", bad)
	bad = []
	var fewer: Array[Dictionary] = []
	for entry: Dictionary in SORT_ENTRIES:
		if String(entry["key"]) != "Codex":
			fewer.append(entry)
	list.set_entries(fewer)
	BuilderPageTests._expect(bad, "dropped", list.hidden_rarities().size(), 0)
	BuilderPageTests._expect(bad, "mode", list.sort_mode(), PercentPickList.SORT_RARITY)
	BuilderPageTests._verdict(res, "pick_view_dropped", bad)
	hits.stop()
	list.queue_free()


static func _case_pick_caption(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "default sections", BuilderPageTests._keys_text(list.hide_menu.section_keys()),
		"category,rarity")
	list.set_sort(PercentPickList.SORT_CATEGORY)
	list.set_category_caption("Stat", false)
	BuilderPageTests._expect(bad, "option", BuilderPageTests._option_labels(list.sort_dropdown)[1], "Sort: Stat")
	BuilderPageTests._expect(bad, "mode kept", list.sort_mode(), PercentPickList.SORT_CATEGORY)
	BuilderPageTests._expect(bad, "shown", list.sort_dropdown.button_text(), "Sort: Stat")
	BuilderPageTests._expect(bad, "sections", BuilderPageTests._keys_text(list.hide_menu.section_keys()), "rarity")
	BuilderPageTests._verdict(res, "pick_caption", bad)
	list.queue_free()


#Each row: the category block first, then the check with the rarity dot; the tag text sits in the check tooltip.
static func _case_pick_marks(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	var row: Node = list.check_for("Rope").get_parent()
	BuilderPageTests._expect(bad, "block first", row.get_child(0) == list.block_for("Rope"), true)
	BuilderPageTests._expect(bad, "check second", row.get_child(1) == list.check_for("Rope"), true)
	BuilderPageTests._expect(bad, "block width", list.block_for("Rope").custom_minimum_size.x, PercentPickList.BLOCK_WIDTH)
	BuilderPageTests._expect(bad, "block mouse", list.block_for("Rope").mouse_filter, Control.MOUSE_FILTER_PASS)
	BuilderPageTests._expect(bad, "Atlas block", list.block_for("Atlas").color, PercentPickList.category_color("Books"))
	BuilderPageTests._expect(bad, "Rope block tip", list.block_for("Rope").tooltip_text, "Gear")
	BuilderPageTests._expect(bad, "Charm block tip", list.block_for("Charm").tooltip_text, PercentPickList.NONE_LABEL)
	BuilderPageTests._expect(bad, "Charm block", list.block_for("Charm").color, PercentPickList.FALLBACK_COLOR)
	BuilderPageTests._expect(bad, "Rope dot", list.dot_color_for("Rope"), Color("#f3ead7"))
	BuilderPageTests._expect(bad, "Codex dot", list.dot_color_for("Codex"), GuiColors.AMBER)
	BuilderPageTests._expect(bad, "Zither no dot", list.check_for("Zither").has_dot(), false)
	BuilderPageTests._expect(bad, "unknown key", list.dot_color_for("Nope"), ToolFilterCheckRow.NO_DOT)
	BuilderPageTests._expect(bad, "Rope tip", list.check_for("Rope").tooltip_text, "Rope\nGear, Common")
	BuilderPageTests._expect(bad, "Charm tip", list.check_for("Charm").tooltip_text, "Charm\nVery Rare")
	BuilderPageTests._expect(bad, "Zither tip", list.check_for("Zither").tooltip_text, "Zither\nMusic")
	BuilderPageTests._verdict(res, "pick_marks", bad)
	bad = []
	var grouped: Array[Dictionary] = [{"key": BuilderPageTests.CLEVER, "label": BuilderPageTests.CLEVER,
		"group": "Cognition", "category": "Cognition",
		"rarity": "Uncommon"}, {"key": "Pack", "category": "Gear", "rarity": "Common"},
		{"key": "Kit", "category": "gear", "rarity": "very RARE"}, {"key": "Bare"}]
	list.set_entries(grouped)
	BuilderPageTests._expect(bad, "group tip", list.check_for(BuilderPageTests.CLEVER).tooltip_text,
		BuilderPageTests.CLEVER + "\nUncommon")
	BuilderPageTests._expect(bad, "stat block", list.block_for(BuilderPageTests.CLEVER).color, Color("#5aa6e8"))
	BuilderPageTests._expect(bad, "spellings", list.check_for("Kit").tooltip_text, "Kit\nGear, Very Rare")
	BuilderPageTests._expect(bad, "spelled dot", list.dot_color_for("Kit"), Color("#a36ce8"))
	BuilderPageTests._expect(bad, "bare tip", list.check_for("Bare").tooltip_text, "Bare")
	BuilderPageTests._expect(bad, "one category row", list.hide_menu.row_for(PercentPickList.HIDE_CATEGORY,
		"gear") == null, true)
	BuilderPageTests._verdict(res, "pick_marks_group", bad)
	list.queue_free()


#The rarity dots match the Bazaar rarity colors and the amber of Legendary; categories ignore letter case.
static func _case_pick_colors(res: Dictionary) -> void:
	var bad: Array[String] = []
	var wanted: Array[String] = ["#f3ead7", "#6cc36a", "#5aa6e8", "#a36ce8", "#f2b33d"]
	for k: int in range(PercentPickList.RARITY_ORDER.size()):
		var rarity: String = PercentPickList.RARITY_ORDER[k]
		BuilderPageTests._expect(bad, rarity, PercentPickList.rarity_color(rarity), Color(wanted[k]))
	var matched: int = 0
	for entry: Dictionary in BazaarManager.RARITIES:
		var bazaar_name: String = String(entry["name"])
		if PercentPickList.RARITY_ORDER.has(bazaar_name):
			matched += 1
			BuilderPageTests._expect(bad, "bazaar " + bazaar_name, PercentPickList.rarity_color(bazaar_name),
				Color(String(entry["color"])))
	BuilderPageTests._expect(bad, "bazaar names", matched, 4)
	BuilderPageTests._expect(bad, "amber", PercentPickList.rarity_color("Legendary"), GuiColors.AMBER)
	BuilderPageTests._expect(bad, "case", PercentPickList.rarity_color("very rare"), Color("#a36ce8"))
	BuilderPageTests._expect(bad, "other", PercentPickList.rarity_color("Mythic"), PercentPickList.FALLBACK_COLOR)
	BuilderPageTests._expect(bad, "blank", PercentPickList.rarity_color(" "), ToolFilterCheckRow.NO_DOT)
	BuilderPageTests._verdict(res, "pick_colors_rarity", bad)
	bad = []
	BuilderPageTests._expect(bad, "Arcana", PercentPickList.category_color("Arcana"), Color("#b07cf0"))
	BuilderPageTests._expect(bad, "case", PercentPickList.category_color("cORPORATE"), Color("#cdb38a"))
	BuilderPageTests._expect(bad, "stat", PercentPickList.category_color("Wile"), Color("#b07cf0"))
	BuilderPageTests._expect(bad, "unlisted", PercentPickList.category_color("Gear"), Color("#a0a8b8"))
	BuilderPageTests._expect(bad, "blank", PercentPickList.category_color(""), Color("#a0a8b8"))
	BuilderPageTests._verdict(res, "pick_colors_category", bad)


#Search matches part of the name or the category, or the whole rarity name, in any letter case; the tooltip names the
#category caption.
static func _case_pick_search_marks(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	list.set_filter("BOOKS")
	BuilderPageTests._expect(bad, "category", BuilderPageTests._keys_text(list.visible_keys()), "Atlas,Codex")
	list.set_filter("legendary")
	BuilderPageTests._expect(bad, "rarity", BuilderPageTests._keys_text(list.visible_keys()), "Codex")
	list.set_filter("rare")
	BuilderPageTests._expect(bad, "rare", BuilderPageTests._keys_text(list.visible_keys()), "Atlas")
	list.set_filter("very rare")
	BuilderPageTests._expect(bad, "very rare", BuilderPageTests._keys_text(list.visible_keys()), "Charm")
	list.set_filter("legend")
	BuilderPageTests._expect(bad, "part of a rarity", BuilderPageTests._keys_text(list.visible_keys()), "")
	list.set_filter("LEGENDARY")
	BuilderPageTests._expect(bad, "upper case", BuilderPageTests._keys_text(list.visible_keys()), "Codex")
	list.set_filter("ope")
	BuilderPageTests._expect(bad, "name", BuilderPageTests._keys_text(list.visible_keys()), "Rope")
	BuilderPageTests._expect(bad, "tip", list.filter_edit.tooltip_text, "Matches name or category, or a full rarity name")
	list.set_category_caption("Stat", false)
	BuilderPageTests._expect(bad, "stat tip", list.filter_edit.tooltip_text, "Matches name or stat, or a full rarity name")
	BuilderPageTests._verdict(res, "pick_search_marks", bad)
	list.queue_free()


#The check is wide enough for NAME_ROOM after both margins; a dot row's margin never moves a row without a dot.
static func _case_pick_check_width(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	var dotted: ToolFilterCheckRow = list.check_for("Rope")
	var plain: ToolFilterCheckRow = list.check_for("Zither")
	var dot_box: StyleBox = dotted.get_theme_stylebox(&"normal")
	var plain_box: StyleBox = plain.get_theme_stylebox(&"normal")
	BuilderPageTests._expect(bad, "min width", dotted.custom_minimum_size.x, PercentPickList.CHECK_WIDTH)
	BuilderPageTests._expect(bad, "room",
		PercentPickList.CHECK_WIDTH - dot_box.get_margin(SIDE_LEFT) - dot_box.get_margin(SIDE_RIGHT),
		PercentPickList.NAME_ROOM)
	BuilderPageTests._expect(bad, "dot margin", dot_box.get_margin(SIDE_LEFT),
		FilterCheckRow.TEXT_MARGIN + ToolFilterCheckRow.DOT_ROOM)
	BuilderPageTests._expect(bad, "plain margin", plain_box.get_margin(SIDE_LEFT), FilterCheckRow.TEXT_MARGIN)
	BuilderPageTests._expect(bad, "own boxes", dot_box == plain_box, false)
	BuilderPageTests._expect(bad, "rooms", "%d %d" % [roundi(ToolFilterCheckRow.DOT_ROOM),
		roundi(PercentPickList.NAME_ROOM)], "14 150")
	BuilderPageTests._verdict(res, "pick_check_width", bad)
	bad = []
	var art: AtlasTexture = Icons.tex("dot", true)
	var art_size: Vector2 = art.get_size() if art != null else Vector2.ZERO
	BuilderPageTests._expect(bad, "art", art_size, Vector2(8, 8))
	BuilderPageTests._expect(bad, "scale", ToolFilterCheckRow.DOT_SCALE, 1)
	BuilderPageTests._expect(bad, "outline", ToolFilterCheckRow.DOT_OUTLINE, 1.0)
	BuilderPageTests._expect(bad, "slot", ToolFilterCheckRow.DOT_ROOM, art_size.x + 2.0 * ToolFilterCheckRow.DOT_OUTLINE + 4.0)
	BuilderPageTests._verdict(res, "pick_dot_small", bad)
	bad = []
	var row: ToolFilterCheckRow = ToolFilterCheckRow.make_row("Loose", false)
	var neighbour: ToolFilterCheckRow = ToolFilterCheckRow.make_row("Next", false)
	host.add_child(row)
	host.add_child(neighbour)
	row.dot_color = Color("#5aa6e8")
	BuilderPageTests._expect(bad, "set after ready", row.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT),
		FilterCheckRow.TEXT_MARGIN + ToolFilterCheckRow.DOT_ROOM)
	BuilderPageTests._expect(bad, "neighbour kept", neighbour.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT),
		FilterCheckRow.TEXT_MARGIN)
	row.dot_color = ToolFilterCheckRow.NO_DOT
	BuilderPageTests._expect(bad, "cleared", row.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT),
		FilterCheckRow.TEXT_MARGIN)
	BuilderPageTests._verdict(res, "pick_margin_per_row", bad)
	row.queue_free()
	neighbour.queue_free()
	list.queue_free()


#Category rows of the Filter popup sit right of a color block; rarity rows carry the dot. Plain options stay plain.
static func _case_hide_menu_marks(res: Dictionary, host: Control) -> void:
	var list: PercentPickList = _sort_list(host)
	var bad: Array[String] = []
	var gear: ToolFilterCheckRow = list.hide_menu.row_for(PercentPickList.HIDE_CATEGORY, "Gear")
	var line: Node = gear.get_parent()
	var block: ColorRect = line.get_child(0) as ColorRect
	BuilderPageTests._expect(bad, "block", block != null and block.color == PercentPickList.category_color("Gear"), true)
	BuilderPageTests._expect(bad, "block width", block.custom_minimum_size.x if block != null else 0.0,
		ToolHideMenu.BLOCK_WIDTH)
	BuilderPageTests._expect(bad, "row second", line.get_child(1) == gear, true)
	var blank: ToolFilterCheckRow = list.hide_menu.row_for(PercentPickList.HIDE_CATEGORY, "")
	BuilderPageTests._expect(bad, "none block", (blank.get_parent().get_child(0) as ColorRect).color,
		PercentPickList.FALLBACK_COLOR)
	BuilderPageTests._expect(bad, "category no dot", gear.has_dot(), false)
	var rare_row: ToolFilterCheckRow = list.hide_menu.row_for(PercentPickList.HIDE_RARITY, "Rare")
	BuilderPageTests._expect(bad, "rare dot", rare_row.dot_color, Color("#5aa6e8"))
	BuilderPageTests._expect(bad, "legendary dot", list.hide_menu.row_for(PercentPickList.HIDE_RARITY, "Legendary").dot_color,
		GuiColors.AMBER)
	BuilderPageTests._expect(bad, "blank rarity", list.hide_menu.row_for(PercentPickList.HIDE_RARITY, "").has_dot(), false)
	BuilderPageTests._expect(bad, "rarity row parent", rare_row.get_parent() is VBoxContainer, true)
	list.queue_free()
	var menu: ToolHideMenu = ToolHideMenu.new()
	host.add_child(menu)
	var books: Array[String] = ["Books"]
	var rare: Array[String] = ["Rare"]
	menu.set_sections(_hide_sections(books, rare))
	BuilderPageTests._expect(bad, "plain parent", menu.row_for("category", "Books").get_parent() is VBoxContainer, true)
	BuilderPageTests._expect(bad, "plain no dot", menu.row_for("rarity", "Rare").has_dot(), false)
	BuilderPageTests._verdict(res, "hide_menu_marks", bad)
	menu.queue_free()


static func _hide_sections(categories: Array[String], rarities: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pair: Array in [["category", "Category", categories], ["rarity", "Rarity", rarities]]:
		var options: Array[Dictionary] = []
		for value: String in pair[2]:
			options.append({"key": value, "label": value})
		out.append({"key": pair[0], "title": pair[1], "options": options})
	return out


static func _case_hide_menu(res: Dictionary, host: Control) -> void:
	var menu: ToolHideMenu = ToolHideMenu.new()
	host.add_child(menu)
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "disabled empty", menu.toggle.disabled, true)
	var books_gear: Array[String] = ["Books", "Gear"]
	var common_rare: Array[String] = ["Common", "Rare"]
	menu.set_sections(_hide_sections(books_gear, common_rare))
	BuilderPageTests._expect(bad, "enabled", menu.toggle.disabled, false)
	BuilderPageTests._expect(bad, "normal look", menu.toggle.fill, BevelButton.palette(ToolHideMenu.NORMAL_KIND)["fill"])
	var hits := TestFixtures.count_signal(menu.changed)
	menu.row_for("category", "Gear").button_pressed = false
	BuilderPageTests._expect(bad, "toggle emits", hits.count, 1)
	BuilderPageTests._expect(bad, "hidden", BuilderPageTests._keys_text(menu.hidden("category")), "Gear")
	BuilderPageTests._expect(bad, "filtering", menu.is_filtering(), true)
	BuilderPageTests._expect(bad, "active look", menu.toggle.fill, BevelButton.palette(ToolHideMenu.ACTIVE_KIND)["fill"])
	BuilderPageTests._expect(bad, "unknown row", menu.row_for("category", "Nope") == null, true)
	BuilderPageTests._verdict(res, "hide_menu_toggle", bad)
	bad = []
	var rare: Array[String] = ["Rare", "Zzz"]
	menu.set_hidden("rarity", rare)
	BuilderPageTests._expect(bad, "set_hidden silent", hits.count, 1)
	BuilderPageTests._expect(bad, "set_hidden drops", BuilderPageTests._keys_text(menu.hidden("rarity")), "Rare")
	menu.none_button().pressed.emit()
	BuilderPageTests._expect(bad, "None", "%s|%s|%d" % [BuilderPageTests._keys_text(menu.hidden("category")),
		BuilderPageTests._keys_text(menu.hidden("rarity")),
		hits.count], "Books,Gear|Common,Rare|2")
	menu.none_button().pressed.emit()
	BuilderPageTests._expect(bad, "second None", hits.count, 2)
	menu.all_button().pressed.emit()
	BuilderPageTests._expect(bad, "All", "%d %s %d" % [menu.hidden("category").size(), menu.is_filtering(), hits.count],
		"0 false 3")
	BuilderPageTests._verdict(res, "hide_menu_none_all", bad)
	bad = []
	menu.set_hidden("category", books_gear)
	var books: Array[String] = ["Books"]
	menu.set_sections(_hide_sections(books, common_rare))
	BuilderPageTests._expect(bad, "stale dropped", BuilderPageTests._keys_text(menu.hidden("category")), "Books")
	BuilderPageTests._expect(bad, "row off", menu.row_for("category", "Books").on, false)
	BuilderPageTests._expect(bad, "filtering", menu.is_filtering(), true)
	var none: Array[String] = []
	menu.set_hidden("category", none)
	BuilderPageTests._expect(bad, "cleared", menu.is_filtering(), false)
	BuilderPageTests._expect(bad, "silent", hits.count, 3)
	BuilderPageTests._verdict(res, "hide_menu_sections", bad)
	hits.stop()
	menu.queue_free()


static func _case_hide_menu_in_list(res: Dictionary, host: Control) -> void:
	var bad: Array[String] = []
	var list: PercentPickList = _sort_list(host)
	var list_hits := TestFixtures.count_signal(list.changed)
	list.hide_menu.row_for(PercentPickList.HIDE_CATEGORY, "Gear").button_pressed = false
	BuilderPageTests._expect(bad, "display", BuilderPageTests._keys_text(list.display_keys()), "Atlas,Charm,Codex,Zither")
	BuilderPageTests._expect(bad, "hidden", BuilderPageTests._keys_text(list.hidden_categories()), "Gear")
	BuilderPageTests._expect(bad, "rarity order", BuilderPageTests._keys_text(_hide_values(list.hide_menu,
		PercentPickList.HIDE_RARITY)),
		"Common,Uncommon,Rare,Very Rare,Legendary,")
	BuilderPageTests._expect(bad, "no list emit", list_hits.count, 0)
	BuilderPageTests._verdict(res, "hide_menu_in_list", bad)
	list_hits.stop()
	list.queue_free()


#Every option key of one hide section, in menu order, read through None.
static func _hide_values(menu: ToolHideMenu, section: String) -> Array[String]:
	var before: Array[String] = menu.hidden(section)
	var quiet: Array[String] = []
	menu.set_hidden(section, quiet)
	var all: Array[String] = []
	for key: String in ["Common", "Uncommon", "Rare", "Very Rare", "Legendary", ""]:
		if menu.row_for(section, key) != null:
			all.append(key)
	menu.set_hidden(section, all)
	var out: Array[String] = menu.hidden(section)
	menu.set_hidden(section, before)
	return out
