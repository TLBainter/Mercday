class_name TargetPageCases

#BuilderPageTests page 3, TargetPage: the source panels, the Target cell, load, completeness and round trip.

const TARGET_WIDGETS: Array[String] = ["source_group", "radio_npc", "radio_monster", "radio_random", "radio_none",
	"npc_panel", "monster_panel", "random_panel", "unknown_label", "npc_dropdown", "type_dropdown", "pick_dropdown",
	"level_group", "radio_level_fixed", "radio_level_party", "radio_level_range", "level_fixed_row", "level_edit",
	"level_range_row", "level_slider", "level_min_edit", "level_max_edit", "count_group", "radio_count_fixed",
	"radio_count_party", "count_edit", "count_suffix", "tradition_dropdown", "skew_dropdown", "creature_dropdown"]
const NPC_TITLES: Array[String] = ["Taverngoer", "Bandit Melee", "Bandit Ranged", "Bandit Leader"]
const CREATURE_COUNT: int = 12
const TRADITION_COUNT: int = 10
const TARGET_LEVEL_MIN: int = 5
const TARGET_LEVEL_MAX: int = 30
const LOADED_RANDOM: String = "random:level=10-20, count=party+1, tradition=Warrior, skew=Vigor, type=Beast"
const ANY_NONE_RANDOM: String = "random:level=party, count=party, tradition=any, type=none"
const ROUND_TRIP_TARGETS: Array[String] = ["", "npc:Bandit Leader", "monster:Beast:all",
	"random:level=party, count=party", LOADED_RANDOM]


static func run(res: Dictionary, host: Control) -> void:
	var target: TargetPage = TargetPage.new()
	await BuilderPageTests._mount(host, target)
	if _case_target_builds(res, target):
		_case_target_npc(res, target)
		_case_target_monster(res, target)
		_case_target_random_default(res, target)
		_case_target_random_fields(res, target)
		_case_target_load(res, target)
		_case_target_unknown_values(res, target)
		_case_target_unparseable(res, target)
		_case_target_complete(res, target)
		_case_target_round_trip(res, target)
		_case_target_notify(res, target)
	target.queue_free()


static func _case_target_builds(res: Dictionary, page: TargetPage) -> bool:
	var missing: Array[String] = BuilderPageTests._missing_widgets(page, TARGET_WIDGETS)
	TestFixtures.check(res, "target_builds_widgets", missing.is_empty(),
		TestFixtures.detail(missing, TARGET_WIDGETS.size(), "widgets missing"))
	if not missing.is_empty():
		return false
	page.load_draft(ContractDraft.new())
	var bad: Array[String] = []
	for radio: BevelButton in [page.radio_npc, page.radio_monster, page.radio_random, page.radio_none]:
		if radio.button_group != page.source_group:
			bad.append("%s outside source_group" % radio.text)
	BuilderPageTests._expect(bad, "group buttons", page.source_group.get_buttons().size(), 4)
	BuilderPageTests._expect(bad, "pressed", _target_radio(page), "none")
	BuilderPageTests._expect(bad, "panels", _target_panels(page), "")
	BuilderPageTests._expect(bad, "unknown_label visible", page.unknown_label.visible, false)
	BuilderPageTests._expect(bad, "complete", page.is_complete(), true)
	BuilderPageTests._expect(bad, "store", _stored_target(page), "")
	BuilderPageTests._verdict(res, "target_builds", bad)
	bad.clear()
	var types: Array[String] = BuilderPageTests._keys(page.type_dropdown)
	BuilderPageTests._expect(bad, "npc", ",".join(BuilderPageTests._keys(page.npc_dropdown)), ",".join(NPC_TITLES))
	BuilderPageTests._expect(bad, "type", "%d %s" % [types.size(), types[0] if not types.is_empty() else ""],
		"%d Assembly" % CREATURE_COUNT)
	BuilderPageTests._expect(bad, "tradition", "%d %s" % [page.tradition_dropdown.options.size(),
		_head(page.tradition_dropdown)],
		"%d /Any" % (TRADITION_COUNT + 1))
	BuilderPageTests._expect(bad, "skew", "%s | %s" % [_head(page.skew_dropdown),
		",".join(BuilderPageTests._keys(page.skew_dropdown))],
		"/None | ,Cognition,Dexterity,Vigor,Wile")
	BuilderPageTests._expect(bad, "creature", "%d %s" % [page.creature_dropdown.options.size(), _head(page.creature_dropdown)],
		"%d /None" % (CREATURE_COUNT + 1))
	BuilderPageTests._expect(bad, "heads shown", "%s|%s|%s" % [page.tradition_dropdown.button_text(),
		page.skew_dropdown.button_text(),
		page.creature_dropdown.button_text()], "Any|None|None")
	BuilderPageTests._expect(bad, "pick", "%d %s" % [page.pick_dropdown.options.size(), page.pick_dropdown.disabled], "14 false")
	BuilderPageTests._verdict(res, "target_builds_lists", bad)
	return true


static func _case_target_npc(res: Dictionary, page: TargetPage) -> void:
	page.load_draft(_target_draft(""))
	page.radio_npc.button_pressed = true
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "panels", _target_panels(page), "npc")
	BuilderPageTests._expect(bad, "store", _stored_target(page), "npc:Taverngoer")
	page.npc_dropdown.select(&"Bandit Leader", true)
	BuilderPageTests._expect(bad, "store after select", _stored_target(page), "npc:Bandit Leader")
	BuilderPageTests._verdict(res, "target_npc", bad)


static func _case_target_monster(res: Dictionary, page: TargetPage) -> void:
	page.load_draft(_target_draft(""))
	page.radio_monster.button_pressed = true
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "panels", _target_panels(page), "monster")
	BuilderPageTests._expect(bad, "store", _stored_target(page), "monster:Assembly:all")
	page.type_dropdown.select(&"Beast", true)
	BuilderPageTests._expect(bad, "store after select", _stored_target(page), "monster:Beast:all")
	BuilderPageTests._verdict(res, "target_monster", bad)


static func _case_target_random_default(res: Dictionary, page: TargetPage) -> void:
	page.load_draft(_target_draft(""))
	page.radio_random.button_pressed = true
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "panels", _target_panels(page), "random")
	BuilderPageTests._expect(bad, "modes", "%s %s" % [page.radio_level_party.button_pressed,
		page.radio_count_party.button_pressed],
		"true true")
	BuilderPageTests._expect(bad, "level rows", "%s %s" % [page.level_fixed_row.visible, page.level_range_row.visible],
		"false false")
	BuilderPageTests._expect(bad, "count", "%s|%s" % [page.count_edit.text, page.count_suffix.text],
		"0|added to the party size")
	BuilderPageTests._expect(bad, "store", _stored_target(page), "random:level=party, count=party")
	BuilderPageTests._verdict(res, "target_random_default", bad)


static func _case_target_random_fields(res: Dictionary, page: TargetPage) -> void:
	page.load_draft(_target_draft(""))
	page.radio_random.button_pressed = true
	page.radio_level_fixed.button_pressed = true
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "fixed row", "%s %s" % [page.level_fixed_row.visible, page.level_edit.text], "true 5")
	BuilderPageTests._submit(page.level_edit, "250")
	BuilderPageTests._expect(bad, "level 250", page.level_edit.text, "240")
	BuilderPageTests._expect(bad, "store fixed", _stored_target(page), "random:level=240, count=party")
	page.radio_level_range.button_pressed = true
	BuilderPageTests._expect(bad, "range row", "%s %s %s" % [page.level_range_row.visible, page.level_fixed_row.visible,
		_range_text(page)], "true false 5-30")
	BuilderPageTests._submit(page.level_min_edit, "10")
	BuilderPageTests._submit(page.level_max_edit, "20")
	BuilderPageTests._expect(bad, "store range", _stored_target(page), "random:level=10-20, count=party")
	BuilderPageTests._submit(page.level_min_edit, "25")
	BuilderPageTests._expect(bad, "min 25", _range_text(page), "25-25")
	BuilderPageTests._submit(page.level_max_edit, "20")
	BuilderPageTests._expect(bad, "max 20", _range_text(page), "20-20")
	BuilderPageTests._submit(page.level_max_edit, "abc")
	BuilderPageTests._expect(bad, "max abc", _range_text(page), "20-20")
	page.radio_count_fixed.button_pressed = true
	BuilderPageTests._expect(bad, "count fixed", "%s|%s" % [page.count_edit.text, page.count_suffix.text], "1|")
	BuilderPageTests._submit(page.count_edit, "0")
	BuilderPageTests._expect(bad, "count 0", page.count_edit.text, "1")
	BuilderPageTests._submit(page.count_edit, "150")
	BuilderPageTests._expect(bad, "count 150", page.count_edit.text, "99")
	page.radio_count_party.button_pressed = true
	BuilderPageTests._submit(page.count_edit, "3")
	BuilderPageTests._expect(bad, "store plus 3", _stored_target(page), "random:level=20-20, count=party+3")
	BuilderPageTests._submit(page.count_edit, "12")
	BuilderPageTests._expect(bad, "plus 12", page.count_edit.text, "9")
	page.tradition_dropdown.select(&"Warrior", true)
	page.skew_dropdown.select(&"Dexterity", true)
	page.creature_dropdown.select(&"Undead", true)
	BuilderPageTests._expect(bad, "store lists", _stored_target(page),
		"random:level=20-20, count=party+9, tradition=Warrior, skew=Dexterity, type=Undead")
	BuilderPageTests._type_into(page.level_edit, "2x4")
	BuilderPageTests._expect(bad, "level filter", page.level_edit.text, "24")
	BuilderPageTests._verdict(res, "target_random_fields", bad)


static func _case_target_load(res: Dictionary, page: TargetPage) -> void:
	var bad: Array[String] = []
	page.load_draft(_target_draft(LOADED_RANDOM))
	BuilderPageTests._expect(bad, "random radios", "%s %s %s" % [_target_radio(page), page.radio_level_range.button_pressed,
		page.radio_count_party.button_pressed], "random true true")
	BuilderPageTests._expect(bad, "random edits", "%s|%s" % [_range_text(page), page.count_edit.text], "10-20|1")
	BuilderPageTests._expect(bad, "random lists", "%s %s %s" % [page.tradition_dropdown.selected, page.skew_dropdown.selected,
		page.creature_dropdown.selected], "Warrior Vigor Beast")
	BuilderPageTests._expect(bad, "random store", _stored_target(page), LOADED_RANDOM)
	page.load_draft(_target_draft("npc:Bandit Leader"))
	BuilderPageTests._expect(bad, "npc", "%s %s" % [_target_radio(page), page.npc_dropdown.selected], "npc Bandit Leader")
	page.load_draft(_target_draft("monster:Beast:all"))
	BuilderPageTests._expect(bad, "monster", "%s %s %s" % [_target_radio(page), page.type_dropdown.selected,
		page.pick_dropdown.selected], "monster Beast all")
	page.load_draft(_target_draft("monster:Beast:Dire Wolf"))
	BuilderPageTests._expect(bad, "pick", "%d %s %s" % [page.pick_dropdown.options.size(), page.pick_dropdown.selected,
		page.pick_dropdown.disabled], "69 Dire Wolf false")
	BuilderPageTests._expect(bad, "pick store", _stored_target(page), "monster:Beast:Dire Wolf")
	page.load_draft(_target_draft("monster:Beast"))
	BuilderPageTests._expect(bad, "no pick store", _stored_target(page), "monster:Beast:all")
	page.load_draft(_target_draft("random:count=3, level=12"))
	BuilderPageTests._expect(bad, "token order store", _stored_target(page), "random:level=12, count=3")
	page.load_draft(_target_draft(""))
	BuilderPageTests._expect(bad, "blank", _target_radio(page), "none")
	BuilderPageTests._verdict(res, "target_load", bad)


static func _case_target_unknown_values(res: Dictionary, page: TargetPage) -> void:
	var bad: Array[String] = []
	page.load_draft(_target_draft("npc:Mayor"))
	BuilderPageTests._expect(bad, "npc", "%s %d %s" % [_target_radio(page), page.npc_dropdown.options.size(),
		page.npc_dropdown.selected], "npc 5 Mayor")
	BuilderPageTests._expect(bad, "npc label", page.npc_dropdown.button_text(), "Mayor (not in sheet)")
	BuilderPageTests._expect(bad, "npc store", _stored_target(page), "npc:Mayor")
	page.load_draft(ContractDraft.new())
	BuilderPageTests._expect(bad, "npc reload", page.npc_dropdown.options.size(), NPC_TITLES.size())
	page.load_draft(_target_draft("random:tradition=Monk"))
	BuilderPageTests._expect(bad, "tradition", "%d %s" % [page.tradition_dropdown.options.size(),
		page.tradition_dropdown.selected],
		"%d Monk" % (TRADITION_COUNT + 2))
	BuilderPageTests._expect(bad, "tradition label", page.tradition_dropdown.button_text(), "Monk (not in sheet)")
	BuilderPageTests._expect(bad, "tradition store", _stored_target(page), "random:level=party, count=party, tradition=Monk")
	page.load_draft(ContractDraft.new())
	BuilderPageTests._expect(bad, "tradition reload", page.tradition_dropdown.options.size(), TRADITION_COUNT + 1)
	page.load_draft(_target_draft(ANY_NONE_RANDOM))
	BuilderPageTests._expect(bad, "any none", "%d %s %d %s" % [page.tradition_dropdown.options.size(),
		page.tradition_dropdown.selected,
		page.creature_dropdown.options.size(), page.creature_dropdown.selected],
		"%d any %d none" % [TRADITION_COUNT + 2, CREATURE_COUNT + 2])
	BuilderPageTests._expect(bad, "any none labels", "%s|%s" % [page.tradition_dropdown.button_text(),
		page.creature_dropdown.button_text()], "any (not in sheet)|none (not in sheet)")
	BuilderPageTests._expect(bad, "any none store", _stored_target(page), ANY_NONE_RANDOM)
	page.load_draft(_target_draft("monster:Kraken:all"))
	BuilderPageTests._expect(bad, "type", "%s %d %s" % [_target_radio(page), page.type_dropdown.options.size(),
		page.type_dropdown.selected], "monster %d Kraken" % (CREATURE_COUNT + 1))
	BuilderPageTests._expect(bad, "type label", page.type_dropdown.button_text(), "Kraken (not in sheet)")
	BuilderPageTests._expect(bad, "type store", _stored_target(page), "monster:Kraken:all")
	page.load_draft(_target_draft("random:type=Kraken"))
	BuilderPageTests._expect(bad, "creature", "%d %s" % [page.creature_dropdown.options.size(),
		page.creature_dropdown.selected],
		"%d Kraken" % (CREATURE_COUNT + 2))
	BuilderPageTests._expect(bad, "creature label", page.creature_dropdown.button_text(), "Kraken (not in sheet)")
	BuilderPageTests._expect(bad, "creature store", _stored_target(page), "random:level=party, count=party, type=Kraken")
	page.load_draft(ContractDraft.new())
	BuilderPageTests._expect(bad, "type reload", "%d %d" % [page.type_dropdown.options.size(),
		page.creature_dropdown.options.size()],
		"%d %d" % [CREATURE_COUNT, CREATURE_COUNT + 1])
	BuilderPageTests._verdict(res, "target_unknown_values", bad)


static func _case_target_unparseable(res: Dictionary, page: TargetPage) -> void:
	var bad: Array[String] = []
	page.load_draft(_target_draft("bogus"))
	BuilderPageTests._expect(bad, "radio", _target_radio(page), "")
	BuilderPageTests._expect(bad, "panels", _target_panels(page), "")
	BuilderPageTests._expect(bad, "label", "%s %s" % [page.unknown_label.visible, page.unknown_label.text],
		"true Not a target cell: bogus")
	BuilderPageTests._expect(bad, "complete", page.is_complete(), false)
	BuilderPageTests._expect(bad, "store", _stored_target(page), "bogus")
	page.radio_none.button_pressed = true
	BuilderPageTests._expect(bad, "none", "%s %s '%s'" % [page.unknown_label.visible, page.is_complete(), _stored_target(page)],
		"false true ''")
	page.load_draft(_target_draft("random:skew=melee"))
	BuilderPageTests._expect(bad, "skew", "%s %s %s" % [_target_radio(page), page.unknown_label.visible, _stored_target(page)],
		" true random:skew=melee")
	BuilderPageTests._verdict(res, "target_unparseable", bad)


static func _case_target_complete(res: Dictionary, page: TargetPage) -> void:
	page.load_draft(_target_draft(""))
	var got: Array[String] = ["none %s" % page.is_complete()]
	page.radio_npc.button_pressed = true
	got.append("npc %s" % page.is_complete())
	page.radio_monster.button_pressed = true
	got.append("monster %s" % page.is_complete())
	page.radio_random.button_pressed = true
	got.append("random %s" % page.is_complete())
	page.load_draft(_target_draft("bogus"))
	got.append("bogus %s" % page.is_complete())
	var shown: String = ", ".join(got)
	TestFixtures.check(res, "target_complete", shown == "none true, npc true, monster true, random true, bogus false",
		shown)


static func _case_target_round_trip(res: Dictionary, page: TargetPage) -> void:
	var changed: Array[String] = []
	for cell: String in ROUND_TRIP_TARGETS:
		var draft: ContractDraft = _target_draft(cell)
		var before: Dictionary = draft.to_dict()
		page.load_draft(draft)
		page.store_draft(draft)
		for line: String in BuilderPageTests._diff(before, draft.to_dict(), before.keys()):
			changed.append("'%s' %s" % [cell, line])
	TestFixtures.check(res, "target_round_trip", changed.is_empty(),
		TestFixtures.detail(changed, ROUND_TRIP_TARGETS.size(), "cells changed"))


static func _case_target_notify(res: Dictionary, page: TargetPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	var marks: Array[int] = []
	page.load_draft(_target_draft(""))
	marks.append(hits.count)
	page.radio_npc.button_pressed = true
	marks.append(hits.count)
	page.npc_dropdown.select(&"Bandit Leader", true)
	marks.append(hits.count)
	page.load_draft(_target_draft("random:level=10-20, count=party+1"))
	marks.append(hits.count)
	BuilderPageTests._submit(page.level_min_edit, "12")
	marks.append(hits.count)
	BuilderPageTests._submit(page.level_min_edit, "12")
	marks.append(hits.count)
	page.radio_level_fixed.button_pressed = true
	marks.append(hits.count)
	BuilderPageTests._submit(page.level_edit, "15")
	marks.append(hits.count)
	page.radio_level_range.button_pressed = true
	marks.append(hits.count)
	page.level_slider.set_range_silent(14.0, 18.0)
	page.level_slider.range_changed.emit(14.0, 18.0)
	marks.append(hits.count)
	page.radio_count_fixed.button_pressed = true
	marks.append(hits.count)
	BuilderPageTests._submit(page.count_edit, "4")
	marks.append(hits.count)
	page.count_edit.text = "6"
	page.count_edit.focus_exited.emit()
	marks.append(hits.count)
	page.count_edit.focus_exited.emit()
	marks.append(hits.count)
	page.tradition_dropdown.select(&"Warrior", true)
	marks.append(hits.count)
	page.skew_dropdown.select(&"Dexterity", true)
	marks.append(hits.count)
	page.creature_dropdown.select(&"Undead", true)
	marks.append(hits.count)
	var random_cell: String = _stored_target(page)
	page.load_draft(_target_draft("monster:Beast:Dire Wolf"))
	marks.append(hits.count)
	page.type_dropdown.select(&"Undead", true)
	marks.append(hits.count)
	page.pick_dropdown.select(&"all", true)
	marks.append(hits.count)
	page.store_draft(_target_draft(""))
	marks.append(hits.count)
	hits.stop()
	var steps: String = BuilderPageTests._steps(marks)
	TestFixtures.check(res, "target_notify", steps == "0 1 1 0 1 0 1 1 1 1 1 1 1 0 1 1 1 0 1 1 0"
		and random_cell == "random:level=14-18, count=6, tradition=Warrior, skew=Dexterity, type=Undead",
		("per step (load, radio, select, load, submit, same submit, level fixed, level submit, level range, slider,"
		+ " count fixed, count submit, focus exit, same focus exit, tradition, skew, creature, load, type, pick,"
		+ " store): %s; random cell %s") % [steps, random_cell])


#A draft with level_min 5 and level_max 30 and the given Target cell.
static func _target_draft(cell: String) -> ContractDraft:
	var draft: ContractDraft = ContractDraft.new()
	draft.level_min = TARGET_LEVEL_MIN
	draft.level_max = TARGET_LEVEL_MAX
	draft.target = cell
	return draft


static func _stored_target(page: TargetPage) -> String:
	var draft: ContractDraft = _target_draft("")
	page.store_draft(draft)
	return draft.target


static func _target_radio(page: TargetPage) -> String:
	var out: Array[String] = []
	if page.radio_npc.button_pressed:
		out.append("npc")
	if page.radio_monster.button_pressed:
		out.append("monster")
	if page.radio_random.button_pressed:
		out.append("random")
	if page.radio_none.button_pressed:
		out.append("none")
	return ",".join(out)


static func _target_panels(page: TargetPage) -> String:
	var out: Array[String] = []
	if page.npc_panel.visible:
		out.append("npc")
	if page.monster_panel.visible:
		out.append("monster")
	if page.random_panel.visible:
		out.append("random")
	return ",".join(out)


static func _range_text(page: TargetPage) -> String:
	return "%s-%s" % [page.level_min_edit.text, page.level_max_edit.text]


#"<key>/<label>" of the first option.
static func _head(dropdown: OptionDropdown) -> String:
	if dropdown.options.is_empty():
		return ""
	var first: Dictionary = dropdown.options[0]
	return "%s/%s" % [String(first.get("key", &"")), str(first.get("label", ""))]
