class_name LocationPageCases

#BuilderPageTests page 2, LocationPage: the row lists, the buttons, unknown rows, the shares and the row sync.

const SETTLEMENT_END: int = 22
const LOCATION_WIDGETS: Array[String] = ["deselect_all", "select_nations", "select_all", "primary_scroll",
	"sub_scroll"]
const USED_PLACES: Array[String] = ["Aerdis", "Cathistii", "Okun"]
const USED_AREAS: Array[String] = ["Cavern", "Dungeon", "Tavern"]
const AREA_TYPES: Dictionary = {"Exterior": 2, "Cavern": 1, "Dungeon": 1, "City": 2, "TBD": 10, "Interior": 26}
const AREA_COUNT: int = 42
const UNKNOWN_NAME: String = "Atlantis"
const NEW_PLACE: String = "Testland"


static func run(res: Dictionary, host: Control) -> void:
	var location: LocationPage = LocationPage.new()
	await BuilderPageTests._mount(host, location)
	if _case_location_builds(res, location):
		_case_location_buttons(res, location)
		_case_location_store_order(res, location)
		_case_location_unknown(res, location)
		_case_location_issuer(res, location)
		_case_sub_default(res, location)
		_case_sub_slider_edit(res, location)
		_case_sub_load_template(res, location)
		_case_sub_unknown(res, location)
		_case_location_complete(res, location)
		_case_location_round_trip(res, location)
		_case_location_notify(res, location)
		_case_location_shares(res, location)
		_case_location_sync(res, location)
	location.queue_free()


static func _case_location_builds(res: Dictionary, page: LocationPage) -> bool:
	var missing: Array[String] = BuilderPageTests._missing_widgets(page, LOCATION_WIDGETS)
	for place: String in USED_PLACES:
		if _primary_row(page, place) == null:
			missing.append(place)
	for area: String in USED_AREAS:
		if _sub_index(page, area) < 0:
			missing.append(area)
	TestFixtures.check(res, "location_builds_widgets", missing.is_empty(), TestFixtures.detail(missing,
		LOCATION_WIDGETS.size() + USED_PLACES.size() + USED_AREAS.size(), "widgets or rows missing"))
	if not missing.is_empty():
		return false
	page.load_draft(ContractDraft.new())
	var kinds: Array[String] = [LocationPage.ISSUER_KIND]
	for i: int in range(BuilderPageTests.PLACE_COUNT):
		var at: int = 0 if i < BuilderPageTests.NATION_COUNT else (1 if i < SETTLEMENT_END else 2)
		kinds.append(ContractBuilderData.PLACE_TYPES[at])
	var twelfth: String = (page.primaries[BuilderPageTests.NATION_COUNT + 1].place
		if page.primaries.size() > BuilderPageTests.NATION_COUNT + 1 else "")
	TestFixtures.check(res, "location_builds_places", page.primaries.size() == BuilderPageTests.PLACE_COUNT + 1
		and _primary_kinds(page) == kinds
		and page.primaries[0].place == ContractBuilderData.ISSUER_LOCATION and page.primaries[1].place == "Aerdis"
		and twelfth == "Cathistii", "%d rows, first '%s', 13th '%s', %d nations" % [page.primaries.size(),
			page.primaries[0].place, twelfth, _primary_kinds(page).count(LocationPage.NATION_TYPE)])
	var sea: ToolFilterCheckRow = _primary_row(page, "Gledd Sea")
	var sea_caption: Node = sea.get_parent().get_child(sea.get_index() - 1) if sea != null and sea.get_index() > 0 else null
	TestFixtures.check(res, "location_builds_regions", sea_caption is Label
		and (sea_caption as Label).text == LocationPage.PLACE_CAPTIONS[2] and _primary_row(page, "Kahfald Dungeons") == null,
		"caption %s" % ((sea_caption as Label).text if sea_caption is Label else "missing"))
	var counts: Dictionary = {}
	for kind: String in _sub_kinds(page):
		counts[kind] = int(counts.get(kind, 0)) + 1
	TestFixtures.check(res, "location_builds_areas", page.subs.size() == AREA_COUNT and counts == AREA_TYPES,
		"%d rows, types %s" % [page.subs.size(), str(counts)])
	_check_sub_groups(res, page)
	var line: Control = page.subs[0].row.get_parent() as Control
	TestFixtures.check(res, "location_builds_new_draft", not page.is_complete(),
		"complete %s; rows %d and %d px high; scrolls %s and %s; nations button %s" % [page.is_complete(),
			int(page.primaries[0].row.size.y), int(line.size.y), page.primary_scroll.size, page.sub_scroll.size,
			page.select_nations.size])
	return true


#One caption Label per type in first-appearance order, each row under its own type, no type caption in a row.
static func _check_sub_groups(res: Dictionary, page: LocationPage) -> void:
	var want: Array[String] = []
	for kind: String in _sub_kinds(page):
		if not want.has(kind):
			want.append(kind)
	var captions: Array[String] = []
	var bad: Array[String] = []
	var current: String = ""
	var row: int = 0
	for child: Node in page._sub_list.get_children():
		if child is Label:
			current = (child as Label).text
			captions.append(current)
		elif child is HBoxContainer:
			if row >= page.subs.size() or page.subs[row].kind != current:
				bad.append("row %d under '%s'" % [row, current])
			row += 1
		else:
			bad.append("child %s" % child.name)
	var labels: int = 0
	for child: Node in page.subs[0].row.get_parent().get_children():
		if child is Label:
			labels += 1
	TestFixtures.check(res, "sub_group_captions", captions == want and bad.is_empty() and row == page.subs.size()
		and labels == 1, "captions %s want %s, %d rows, %d labels in row 0, %s" % [str(captions), str(want), row, labels,
			TestFixtures.detail(bad, row, "rows misplaced")])


static func _case_location_buttons(res: Dictionary, page: LocationPage) -> void:
	page.load_draft(ContractDraft.new())
	page.select_all.pressed.emit()
	var all: int = _checked(page).size()
	var all_complete: bool = page.is_complete()
	page.deselect_all.pressed.emit()
	var none: int = _checked(page).size()
	TestFixtures.check(res, "location_select_all", all == BuilderPageTests.PLACE_COUNT and all_complete and none == 0
		and not page.is_complete(), "select all %d on, complete %s; deselect all %d on, complete %s" % [all,
			all_complete, none, page.is_complete()])
	_primary_row(page, "Okun").button_pressed = true
	page.select_nations.pressed.emit()
	var with_okun: Array[String] = _checked(page)
	page.deselect_all.pressed.emit()
	page.select_nations.pressed.emit()
	var nations: Array[String] = _checked(page)
	var want: Array[String] = []
	for i: int in range(page.primaries.size()):
		if page.primaries[i].kind == LocationPage.NATION_TYPE:
			want.append(page.primaries[i].place)
	TestFixtures.check(res, "location_select_nations",
		with_okun.size() == BuilderPageTests.NATION_COUNT + 1 and with_okun.has("Okun")
		and want.size() == BuilderPageTests.NATION_COUNT and nations == want,
		"with Okun %d on; alone %d on: %s" % [with_okun.size(),
			nations.size(), ", ".join(nations)])


static func _case_location_store_order(res: Dictionary, page: LocationPage) -> void:
	page.load_draft(ContractDraft.new())
	_primary_row(page, "Okun").button_pressed = true
	_primary_row(page, "Aerdis").button_pressed = true
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	var want: Array[String] = ["Aerdis", "Okun"]
	TestFixtures.check(res, "location_store_order", draft.possible_locations == want,
		"stored %s" % str(draft.possible_locations))


#The Issuer Location row follows the Nations caption, is live only for a place or org issuer, stores in row order
#and is skipped by Select all and Select all nations.
static func _case_location_issuer(res: Dictionary, page: LocationPage) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.issuer_type = "person"
	page.load_draft(draft)
	var row: ToolFilterCheckRow = page.issuer_row
	var caption: Node = row.get_parent().get_child(row.get_index() - 1) if row != null and row.get_index() > 0 else null
	var placed: bool = row != null and page.primaries[0].row == row and page.primaries[0].kind == LocationPage.ISSUER_KIND \
		and caption is Label and (caption as Label).text == LocationPage.PLACE_CAPTIONS[0]
	var person_off: bool = row != null and row.disabled and not row.button_pressed
	draft.issuer_type = "place"
	page.load_draft(draft)
	var place_live: bool = row != null and not row.disabled
	TestFixtures.check(res, "location_issuer_row", placed and person_off and place_live,
		"placed %s, person disabled and off %s, place enabled %s" % [placed, person_off, place_live])
	if row == null:
		return
	row.button_pressed = true
	_primary_row(page, "Aerdis").button_pressed = true
	var stored: ContractDraft = ContractDraft.new()
	page.store_draft(stored)
	var want: Array[String] = [ContractBuilderData.ISSUER_LOCATION, "Aerdis"]
	var person: ContractDraft = ContractDraft.new()
	person.issuer_type = "person"
	person.possible_locations = want.duplicate()
	page.load_draft(person)
	var dropped: ContractDraft = ContractDraft.new()
	page.store_draft(dropped)
	var aerdis: Array[String] = ["Aerdis"]
	TestFixtures.check(res, "location_issuer_store", stored.possible_locations == want
		and dropped.possible_locations == aerdis, "stored %s; person issuer stored %s" % [str(stored.possible_locations),
			str(dropped.possible_locations)])
	page.load_draft(draft)
	page.select_all.pressed.emit()
	var all_off: bool = not row.button_pressed
	page.deselect_all.pressed.emit()
	page.select_nations.pressed.emit()
	var nations_off: bool = not row.button_pressed
	page.deselect_all.pressed.emit()
	TestFixtures.check(res, "location_issuer_select_skips", all_off and nations_off,
		"off after Select all %s, after Select all nations %s" % [all_off, nations_off])


static func _case_location_unknown(res: Dictionary, page: LocationPage) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.possible_locations = ["Okun", UNKNOWN_NAME, "Okun"]
	page.load_draft(draft)
	var last: int = page.primaries.size() - 1
	var both: Array[String] = ["Okun", UNKNOWN_NAME]
	var shown: Array[String] = _checked(page)
	TestFixtures.check(res, "location_unknown_load", page.primaries.size() == BuilderPageTests.PLACE_COUNT + 2
		and page.primaries[last].place == UNKNOWN_NAME and page.primaries[last].kind == LocationPage.UNKNOWN_TYPE
		and shown == both, "%d rows, last '%s' type '%s', on %s" % [page.primaries.size(), page.primaries[last].place,
			page.primaries[last].kind, str(shown)])
	var stored: ContractDraft = ContractDraft.new()
	page.store_draft(stored)
	var first: Array[String] = stored.possible_locations
	page.primaries[last].row.button_pressed = false
	page.store_draft(stored)
	var okun: Array[String] = ["Okun"]
	TestFixtures.check(res, "location_unknown_store", first == both and stored.possible_locations == okun,
		"stored %s, then %s with the row off" % [str(first), str(stored.possible_locations)])
	page.load_draft(ContractDraft.new())
	TestFixtures.check(res, "location_unknown_drop", page.primaries.size() == BuilderPageTests.PLACE_COUNT + 1
		and _checked(page).is_empty(), "%d rows, %d on" % [
			page.primaries.size(), _checked(page).size()])


static func _case_sub_default(res: Dictionary, page: LocationPage) -> void:
	page.load_draft(ContractDraft.new())
	var bad: Array[String] = []
	for i: int in range(page.subs.size()):
		if (not page.subs[i].slider.disabled or int(page.subs[i].slider.value) != LocationPage.DEFAULT_PERCENT
				or page.subs[i].edit.text != str(LocationPage.DEFAULT_PERCENT) or page.subs[i].edit.editable):
			bad.append(page.subs[i].area)
	TestFixtures.check(res, "sub_default_off", bad.is_empty(), TestFixtures.detail(bad, page.subs.size(),
		"rows enabled or not at %d" % LocationPage.DEFAULT_PERCENT))
	var at: int = _sub_index(page, "Cavern")
	page.subs[at].row.button_pressed = true
	var enabled: bool = not page.subs[at].slider.disabled and page.subs[at].edit.editable
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	var on_cell: String = draft.terrain_odds
	page.subs[at].slider._apply(30.0)
	page.subs[at].row.button_pressed = false
	page.store_draft(draft)
	var disabled: bool = (page.subs[at].slider.disabled and not page.subs[at].edit.editable
		and int(page.subs[at].slider.value) == LocationPage.DEFAULT_PERCENT)
	TestFixtures.check(res, "sub_default_toggle", enabled and on_cell == "Cavern %d" % LocationPage.DEFAULT_PERCENT
		and draft.terrain_odds == "" and disabled, "enabled %s, stored '%s', then '%s' and disabled at default %s" % [
			enabled, on_cell, draft.terrain_odds, disabled])


static func _case_sub_slider_edit(res: Dictionary, page: LocationPage) -> void:
	page.load_draft(ContractDraft.new())
	var at: int = _sub_index(page, "Cavern")
	var slider: ToolPixelSlider = page.subs[at].slider
	var edit: LineEdit = page.subs[at].edit
	page.subs[at].row.button_pressed = true
	slider._apply(15.0)
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	TestFixtures.check(res, "sub_slider_edit_text", edit.text == "15" and draft.terrain_odds == "Cavern 15",
		"edit '%s', stored '%s'" % [edit.text, draft.terrain_odds])
	BuilderPageTests._submit(edit, "0")
	var low: int = int(slider.value)
	BuilderPageTests._submit(edit, "250")
	var high: int = int(slider.value)
	BuilderPageTests._submit(edit, "abc")
	TestFixtures.check(res, "sub_edit_clamps", low == 1 and high == 100 and int(slider.value) == 100
		and edit.text == "100", "0 gives %d, 250 gives %d, abc leaves %d shown '%s'" % [low, high, int(slider.value),
			edit.text])
	BuilderPageTests._type_into(edit, "2x5")
	var typed: String = edit.text
	edit.focus_exited.emit()
	page.subs[_sub_index(page, "Dungeon")].row.button_pressed = true
	page.store_draft(draft)
	TestFixtures.check(res, "sub_edit_digits", typed == "25" and int(slider.value) == 25
		and draft.terrain_odds == "Cavern 25, Dungeon %d" % LocationPage.DEFAULT_PERCENT,
		"typed '%s', slider %d, stored '%s'" % [typed, int(slider.value), draft.terrain_odds])


static func _case_sub_load_template(res: Dictionary, page: LocationPage) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.apply_template(ContractBuilderData.template_row(BuilderPageTests.TEMPLATE_TYPE))
	var cell: String = draft.terrain_odds
	page.load_draft(draft)
	var shown: Array[String] = _sub_on(page)
	var stored: ContractDraft = ContractDraft.new()
	page.store_draft(stored)
	var want: Array[String] = ["Cavern 15", "Dungeon 85"]
	var status: String = page.status_text()
	TestFixtures.check(res, "sub_load_template", cell == "Cavern 15, Dungeon 100" and shown == want
		and stored.terrain_odds == "Cavern 15, Dungeon 85" and status.contains("Dungeon lowered to 85"),
		"cell '%s', on %s, stored '%s', status '%s'" % [cell, str(shown), stored.terrain_odds, status])
	draft.terrain_odds = "Dungeon, Cavern 150, Cavern 20"
	page.load_draft(draft)
	shown = _sub_on(page)
	page.store_draft(stored)
	status = page.status_text()
	var first: Array[String] = ["Cavern 100"]
	TestFixtures.check(res, "sub_load_first_wins", shown == first and stored.terrain_odds == "Cavern 100"
		and status.contains("Dungeon has no valid percent") and status.contains("Cavern is listed twice")
		and status.contains("Cavern lowered to 100"), "on %s, stored '%s', status '%s'" % [str(shown),
			stored.terrain_odds, status.replace("\n", "; ")])


static func _case_sub_unknown(res: Dictionary, page: LocationPage) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.terrain_odds = "Tavern 25, %s 30" % UNKNOWN_NAME
	page.load_draft(draft)
	var last: int = page.subs.size() - 1
	var tavern: int = _sub_index(page, "Tavern")
	var shown: Array[String] = _sub_on(page)
	var want: Array[String] = ["Tavern 25", UNKNOWN_NAME + " 30"]
	var stored: ContractDraft = ContractDraft.new()
	page.store_draft(stored)
	TestFixtures.check(res, "sub_unknown_load", page.subs.size() == AREA_COUNT + 1
		and page.subs[last].area == UNKNOWN_NAME and page.subs[last].kind == LocationPage.UNKNOWN_TYPE
		and page.subs[tavern].kind == ContractBuilderData.INTERIOR_TYPE and not page.subs[last].slider.disabled
		and page.subs[last].edit.editable and shown == want and stored.terrain_odds == draft.terrain_odds,
		"%d rows, last '%s' type '%s', on %s, stored '%s'" % [page.subs.size(), page.subs[last].area,
			page.subs[last].kind, str(shown), stored.terrain_odds])
	var children: Array[Node] = page._sub_list.get_children()
	var last_label: int = -1
	for i: int in range(children.size()):
		if children[i] is Label:
			last_label = i
	var tail: Node = children[last_label + 1] if last_label >= 0 and last_label + 1 < children.size() else null
	TestFixtures.check(res, "sub_unknown_after_groups", last_label >= 0
		and children[last_label].name == LocationPage.UNKNOWN_NODE and last_label == children.size() - 2
		and tail == page.subs[last].row.get_parent(), "last label %d '%s' of %d children" % [last_label,
			children[last_label].name if last_label >= 0 else "", children.size()])
	page.load_draft(ContractDraft.new())
	TestFixtures.check(res, "sub_unknown_drop", page.subs.size() == AREA_COUNT and _sub_on(page).is_empty(),
		"%d rows, %d on" % [page.subs.size(), _sub_on(page).size()])


static func _case_location_complete(res: Dictionary, page: LocationPage) -> void:
	page.load_draft(ContractDraft.new())
	var empty: bool = page.is_complete()
	_primary_row(page, "Aerdis").button_pressed = true
	var known: bool = page.is_complete()
	var draft: ContractDraft = ContractDraft.new()
	draft.possible_locations = [UNKNOWN_NAME]
	page.load_draft(draft)
	var only: Array[String] = [UNKNOWN_NAME]
	var unknown: bool = page.is_complete() and _checked(page) == only
	TestFixtures.check(res, "location_complete", not empty and known and unknown,
		"new %s, one row %s, only an unknown row %s" % [empty, known, unknown])


static func _case_location_round_trip(res: Dictionary, page: LocationPage) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.possible_locations = ["Aerdis", "Okun"]
	draft.terrain_odds = "Cavern 15, Dungeon 85"
	var before: Dictionary = draft.to_dict()
	page.load_draft(draft)
	page.store_draft(draft)
	var bad: Array[String] = BuilderPageTests._diff(before, draft.to_dict(), before.keys())
	if page.status_text() != "":
		bad.append("status '%s'" % page.status_text())
	TestFixtures.check(res, "location_round_trip", bad.is_empty() and page.is_complete(),
		TestFixtures.detail(bad, before.size(), "fields changed"))


static func _case_location_notify(res: Dictionary, page: LocationPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	var draft: ContractDraft = ContractDraft.new()
	draft.terrain_odds = "Cavern 15"
	page.load_draft(draft)
	var loaded: int = hits.count
	_primary_row(page, "Aerdis").button_pressed = true
	var clicked: int = hits.count
	page.select_all.pressed.emit()
	var selected: int = hits.count
	page.subs[_sub_index(page, "Cavern")].slider._apply(40.0)
	var slid: int = hits.count
	page.store_draft(ContractDraft.new())
	var stored: int = hits.count
	hits.stop()
	TestFixtures.check(res, "location_notify", loaded == 0 and clicked == 1 and selected == 2 and slid == 3
		and stored == 3, "after load %d, a click %d, select all %d, a slide %d, store %d" % [loaded, clicked, selected,
			slid, stored])


#The shares and the remainder total 100; every step of these cases adds to share_total.
static func _case_location_shares(res: Dictionary, page: LocationPage) -> void:
	var bad: Array[String] = []
	var raw_bad: Array[String] = []
	var tally: Dictionary = {"bad": bad, "steps": 0, "load_hits": 0, "raw_bad": raw_bad}
	_case_share_check(res, page, tally)
	_case_share_slider(res, page, tally)
	_case_share_typed(res, page, tally)
	_case_share_load(res, page, tally)
	_case_share_remainder(res, page, tally)
	_case_share_tbd(res, page, tally)
	_case_share_notify(res, page, tally)
	var load_hits: int = tally["load_hits"]
	var steps: int = tally["steps"]
	TestFixtures.check(res, "share_load_silent", load_hits == 0 and raw_bad.is_empty(),
		"%d notifies on load, raw cells changed %s" % [load_hits, str(raw_bad)])
	TestFixtures.check(res, "share_total", bad.is_empty() and steps > 0,
		TestFixtures.detail(bad, steps, "steps off 100"))


static func _case_share_check(res: Dictionary, page: LocationPage, tally: Dictionary) -> void:
	var d: int = LocationPage.DEFAULT_PERCENT
	_share_load(page, "", tally)
	page.subs[_sub_index(page, "Cavern")].row.button_pressed = true
	_share_total(page, "check Cavern", tally)
	var one: String = _share_cell(page)
	var left_one: int = page.remainder()
	page.subs[_sub_index(page, "Dungeon")].row.button_pressed = true
	_share_total(page, "check Dungeon", tally)
	var two: String = _share_cell(page)
	var left_two: int = page.remainder()
	TestFixtures.check(res, "share_check_takes_remainder", one == "Cavern %d" % d and left_one == 100 - d
		and two == "Cavern %d, Dungeon %d" % [d, d] and left_two == 100 - d - d, "'%s' left %d, then '%s' left %d" % [
			one, left_one, two, left_two])
	_share_load(page, "Cavern 60, Dungeon 40", tally)
	page.subs[_sub_index(page, "Tavern")].row.button_pressed = true
	_share_total(page, "check Tavern when full", tally)
	var full: String = _share_cell(page)
	TestFixtures.check(res, "share_check_when_full", full == "Cavern 50, Dungeon 40, Tavern 10", "stored '%s'" % full)
	_share_load(page, "Cavern 60, Dungeon 40", tally)
	var cavern: int = _sub_index(page, "Cavern")
	page.subs[cavern].row.button_pressed = false
	_share_total(page, "uncheck Cavern", tally)
	var freed: String = _share_cell(page)
	TestFixtures.check(res, "share_uncheck_frees", freed == "Dungeon 40" and page.remainder() == 60
		and int(page.subs[cavern].slider.value) == d and page.subs[cavern].slider.disabled,
		"stored '%s', left %d, Cavern slider %d disabled %s" % [freed, page.remainder(),
			int(page.subs[cavern].slider.value), page.subs[cavern].slider.disabled])


static func _case_share_slider(res: Dictionary, page: LocationPage, tally: Dictionary) -> void:
	_share_load(page, "Cavern 60, Dungeon 30", tally)
	page.subs[_sub_index(page, "Dungeon")].slider._apply(50.0)
	_share_total(page, "Dungeon to 50", tally)
	var largest: String = _share_cell(page)
	TestFixtures.check(res, "share_slider_takes_largest", largest == "Cavern 50, Dungeon 50" and page.remainder() == 0,
		"stored '%s', left %d" % [largest, page.remainder()])
	_share_load(page, "Cavern 60, Dungeon 30", tally)
	page.subs[_sub_index(page, "Dungeon")].slider._apply(40.0)
	_share_total(page, "Dungeon to 40", tally)
	var first: String = _share_cell(page)
	TestFixtures.check(res, "share_slider_takes_remainder_first", first == "Cavern 60, Dungeon 40", "stored '%s'" % first)
	_share_load(page, "Cavern 50, Dungeon 10", tally)
	var slider: ToolPixelSlider = page.subs[_sub_index(page, "Cavern")].slider
	slider._apply(100.0)
	_share_total(page, "Cavern to 100", tally)
	var clamped: String = _share_cell(page)
	TestFixtures.check(res, "share_slider_clamps_moved", clamped == "Cavern 99, Dungeon 1", "stored '%s'" % clamped)
	var hits := TestFixtures.count_signal(page.changed)
	slider._apply(100.0)
	hits.stop()
	_share_total(page, "Cavern to 100 again", tally)
	TestFixtures.check(res, "share_slider_clamps_repeat", hits.count == 0 and int(slider.value) == 99
		and _share_cell(page) == clamped, "%d notifies, slider %d, stored '%s'" % [hits.count, int(slider.value),
			_share_cell(page)])


static func _case_share_typed(res: Dictionary, page: LocationPage, tally: Dictionary) -> void:
	_share_load(page, "Cavern 50, Dungeon 50", tally)
	BuilderPageTests._submit(page.subs[_sub_index(page, "Cavern")].edit, "70")
	_share_total(page, "typed Cavern 70", tally)
	var typed: String = _share_cell(page)
	var dungeon: String = page.subs[_sub_index(page, "Dungeon")].edit.text
	TestFixtures.check(res, "share_typed", typed == "Cavern 70, Dungeon 30" and dungeon == "30",
		"stored '%s', Dungeon edit '%s'" % [typed, dungeon])


static func _case_share_load(res: Dictionary, page: LocationPage, tally: Dictionary) -> void:
	var d: int = LocationPage.DEFAULT_PERCENT
	_share_load(page, "Cavern 70, Dungeon 50, Tavern 20", tally)
	var clip: String = _share_cell(page)
	var status: String = page.status_text()
	var tavern: bool = page.subs[_sub_index(page, "Tavern")].row.button_pressed
	TestFixtures.check(res, "share_load_clip", clip == "Cavern 70, Dungeon 30" and status.contains("Dungeon lowered to 30")
		and status.contains("Tavern does not fit in 100") and not tavern, "stored '%s', status '%s', Tavern on %s" % [
			clip, status.replace("\n", "; "), tavern])
	page.subs[_sub_index(page, "Dungeon")].slider._apply(20.0)
	_share_total(page, "Dungeon to 20 after a clip load", tally)
	TestFixtures.check(res, "share_notes_clear", page.status_text() == "" and _share_cell(page) == "Cavern 70, Dungeon 20",
		"status '%s', stored '%s'" % [page.status_text(), _share_cell(page)])
	_share_load(page, "Cavern 100, Dungeon 50", tally)
	var dungeon: int = _sub_index(page, "Dungeon")
	var dropped: String = _share_cell(page)
	TestFixtures.check(res, "share_load_dropped", dropped == "Cavern 100"
		and page.status_text().contains("Dungeon does not fit in 100") and not page.subs[dungeon].row.button_pressed
		and int(page.subs[dungeon].slider.value) == d, "stored '%s', status '%s', Dungeon on %s at %d" % [dropped,
			page.status_text(), page.subs[dungeon].row.button_pressed, int(page.subs[dungeon].slider.value)])
	_share_load(page, "Cavern, Dungeon 20", tally)
	var none: String = _share_cell(page)
	TestFixtures.check(res, "share_load_no_percent", none == "Dungeon 20"
		and page.status_text().contains("Cavern has no valid percent"), "stored '%s', status '%s'" % [none,
			page.status_text()])
	_share_load(page, "Cavern 0, Dungeon 20", tally)
	var zero: String = _share_cell(page)
	TestFixtures.check(res, "share_load_zero_percent", zero == "Dungeon 20"
		and page.status_text().contains("Cavern has no valid percent"), "stored '%s', status '%s'" % [zero,
			page.status_text()])
	_share_load(page, "%s, Dungeon 20" % UNKNOWN_NAME, tally)
	var unknown: String = _share_cell(page)
	TestFixtures.check(res, "share_load_unknown_no_percent", unknown == "Dungeon 20" and page.subs.size() == AREA_COUNT
		and page.status_text().contains("%s has no valid percent" % UNKNOWN_NAME), "stored '%s', %d rows, status '%s'" % [
			unknown, page.subs.size(), page.status_text()])
	var cavern: int = _sub_index(page, "Cavern")
	for cell: String in ["Cavern, Cavern 20", "Cavern 20, Cavern"]:
		_share_load(page, cell, tally)
		var kept: String = _share_cell(page)
		var key: String = "share_load_twice_" + ("percent_last" if cell.begins_with("Cavern,") else "percent_first")
		TestFixtures.check(res, key, page.subs[cavern].row.button_pressed and int(page.subs[cavern].slider.value) == 20
			and page.status_text() == LocationPage.NOTE_TWICE_PERCENT % "Cavern" and kept == "Cavern 20",
			"cell '%s': Cavern on %s at %d, stored '%s', status '%s'" % [cell, page.subs[cavern].row.button_pressed,
				int(page.subs[cavern].slider.value), kept, page.status_text().replace("\n", "; ")])


static func _case_share_remainder(res: Dictionary, page: LocationPage, tally: Dictionary) -> void:
	var row: Node = page.body.get_node_or_null("Columns/Sub/" + LocationPage.REMAINDER_NODE)
	var slider: ToolPixelSlider = page.remainder_slider
	var outside: bool = row != null and not page.sub_scroll.is_ancestor_of(row)
	TestFixtures.check(res, "share_remainder_row", outside and slider != null and slider.disabled
		and int(slider.min_value) == 0 and int(slider.max_value) == 100, "row found %s outside the scroll %s, slider %s" % [
			row != null, outside, "none" if slider == null else "disabled %s, %d-%d" % [slider.disabled,
				int(slider.min_value), int(slider.max_value)]])
	_share_load(page, "Cavern 15", tally)
	var some: String = "%d '%s'" % [int(slider.value), page.remainder_value.text]
	_share_load(page, "", tally)
	var all: String = "%d '%s'" % [int(slider.value), page.remainder_value.text]
	TestFixtures.check(res, "share_remainder_value", some == "85 '85'" and all == "100 '100'",
		"after Cavern 15: %s; with none: %s" % [some, all])


static func _case_share_tbd(res: Dictionary, page: LocationPage, tally: Dictionary) -> void:
	_share_load(page, "", tally)
	var label: Label = page.body.get_node_or_null("Columns/Sub/" + LocationPage.STATUS_NODE) as Label
	var blank: bool = label != null and not label.visible and page.status_text() == ""
	var forest: int = _sub_index(page, "Forest")
	page.subs[forest].row.button_pressed = true
	_share_total(page, "check Forest", tally)
	var on_text: String = page.status_text()
	var on_shown: bool = label != null and label.visible
	page.subs[forest].row.button_pressed = false
	_share_total(page, "uncheck Forest", tally)
	var off_text: String = page.status_text()
	var off_hidden: bool = label != null and not label.visible
	TestFixtures.check(res, "share_tbd_note", page.subs[forest].kind == LocationPage.TBD_TYPE
		and on_text.contains("Forest is TBD") and on_shown and off_text == "", "type '%s', on '%s' shown %s, off '%s'" % [
			page.subs[forest].kind, on_text, on_shown, off_text])
	TestFixtures.check(res, "share_tbd_status_hidden", blank and off_hidden,
		"label found %s, hidden blank %s, after %s" % [label != null, blank, off_hidden])


static func _case_share_notify(res: Dictionary, page: LocationPage, tally: Dictionary) -> void:
	_share_load(page, "Cavern 50, Dungeon 30", tally)
	var hits := TestFixtures.count_signal(page.changed)
	var tavern: int = _sub_index(page, "Tavern")
	var dungeon: LineEdit = page.subs[_sub_index(page, "Dungeon")].edit
	page.subs[tavern].row.button_pressed = true
	var checked: int = hits.count
	page.subs[tavern].row.button_pressed = false
	var unchecked: int = hits.count
	page.subs[_sub_index(page, "Cavern")].slider._apply(40.0)
	var slid: int = hits.count
	BuilderPageTests._submit(dungeon, "35")
	var typed: int = hits.count
	dungeon.focus_exited.emit()
	var left: int = hits.count
	hits.stop()
	_share_total(page, "notify steps", tally)
	TestFixtures.check(res, "share_notify_counts", checked == 1 and unchecked == 2 and slid == 3 and typed == 4,
		"check %d, uncheck %d, slide %d, typed %d" % [checked, unchecked, slid, typed])
	TestFixtures.check(res, "share_notify_focus_exit", left == typed and _share_cell(page) == "Cavern 40, Dungeon 35",
		"focus exit %d after %d, stored '%s'" % [left, typed, _share_cell(page)])


#Loads a draft with this Terrain Odds cell; counts the notifies of the load and checks the draft keeps its raw cell.
static func _share_load(page: LocationPage, cell: String, tally: Dictionary) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.terrain_odds = cell
	var hits := TestFixtures.count_signal(page.changed)
	page.load_draft(draft)
	hits.stop()
	tally["load_hits"] = int(tally["load_hits"]) + hits.count
	if draft.terrain_odds != cell:
		(tally["raw_bad"] as Array).append(cell)
	_share_total(page, "load '%s'" % cell, tally)


static func _share_cell(page: LocationPage) -> String:
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	return draft.terrain_odds


static func _share_total(page: LocationPage, step: String, tally: Dictionary) -> void:
	tally["steps"] = int(tally["steps"]) + 1
	var sum: int = page.remainder()
	for i: int in range(page.subs.size()):
		if page.subs[i].row.button_pressed:
			sum += int(page.subs[i].slider.value)
	if sum != 100:
		(tally["bad"] as Array).append("%s gives %d" % [step, sum])


#Appends a Country row to the user:// copy of Locations.tsv, then puts the copy back; no res:// sheet is written.
static func _case_location_sync(res: Dictionary, page: LocationPage) -> void:
	var path: String = ContractBuilderData.locations_path
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var sum: String = FileAccess.get_md5(path)
	var text: String = bytes.get_string_from_utf8()
	var cells: PackedStringArray = PackedStringArray()
	cells.resize(maxi(text.get_slice("\n", 0).split("\t").size(), ContractBuilderData.LOCATIONS_TYPE_COLUMN + 1))
	cells[ContractBuilderData.LOCATIONS_NAME_COLUMN] = NEW_PLACE
	cells[ContractBuilderData.LOCATIONS_TYPE_COLUMN] = LocationPage.NATION_TYPE
	var grown: String = text + ("" if text.ends_with("\n") else "\n") + "\t".join(cells)
	if bytes.is_empty() or not path.begins_with(BuilderPageTests.SCRATCH_DIR) or not SheetFixtures.store_bytes(path,
			grown.to_utf8_buffer()):
		print("SKIPPED location_sync: cannot rewrite the copy %s" % path)
		return
	page.load_draft(ContractDraft.new())
	var rows: int = page.primaries.size()
	var twelfth: String = (page.primaries[BuilderPageTests.NATION_COUNT + 1].place
		if rows > BuilderPageTests.NATION_COUNT + 1 else "")
	var restored: bool = SheetFixtures.store_bytes(path, bytes) and FileAccess.get_md5(path) == sum
	page.load_draft(ContractDraft.new())
	TestFixtures.check(res, "location_sync", rows == BuilderPageTests.PLACE_COUNT + 2 and twelfth == NEW_PLACE and restored
		and page.primaries.size() == BuilderPageTests.PLACE_COUNT + 1
		and page.primaries[BuilderPageTests.NATION_COUNT + 1].place == "Cathistii",
		"%d rows with %s, 12th '%s'; copy restored %s, then %d rows" % [rows, NEW_PLACE, twelfth, restored,
			page.primaries.size()])


static func _primary_row(page: LocationPage, place: String) -> ToolFilterCheckRow:
	var at: int = page.primaries.find_custom(func(primary: LocationPage.PrimaryRow) -> bool: return primary.place == place)
	return page.primaries[at].row if at >= 0 else null


static func _sub_index(page: LocationPage, area: String) -> int:
	return page.subs.find_custom(func(sub: LocationPage.SubRow) -> bool: return sub.area == area)


static func _primary_kinds(page: LocationPage) -> Array[String]:
	var out: Array[String] = []
	for primary: LocationPage.PrimaryRow in page.primaries:
		out.append(primary.kind)
	return out


static func _sub_kinds(page: LocationPage) -> Array[String]:
	var out: Array[String] = []
	for sub: LocationPage.SubRow in page.subs:
		out.append(sub.kind)
	return out


static func _checked(page: LocationPage) -> Array[String]:
	var out: Array[String] = []
	for i: int in range(page.primaries.size()):
		if page.primaries[i].row.button_pressed:
			out.append(page.primaries[i].place)
	return out


#"<name> <percent>" per sub row that is on, in page order, read from the rows and sliders.
static func _sub_on(page: LocationPage) -> Array[String]:
	var out: Array[String] = []
	for i: int in range(page.subs.size()):
		if page.subs[i].row.button_pressed:
			out.append("%s %d" % [page.subs[i].area, int(page.subs[i].slider.value)])
	return out
