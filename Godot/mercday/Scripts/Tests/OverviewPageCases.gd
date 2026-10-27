class_name OverviewPageCases

#BuilderPageTests page 1, OverviewPage: the widgets, filters, type, issuer lists, Load existing and round trip.

const SHELL_SIDE_MARGIN: float = 16.0
const LEGEND_MIN_FONT: int = 12
const WIDGETS: Array[String] = ["load_dropdown", "name_edit", "name_count", "level_slider", "level_min_edit",
	"level_max_edit", "merc_slider", "merc_label", "local_row", "type_edit", "type_caption", "suggestion_box", "issuer_group",
	"issuer_scroll", "issuer_list", "org_row", "org_edit", "org_add", "difficulty_picker", "story_row", "style_group"]
const TEMPLATE_KEYS: Array[String] = ["boosts", "description_template", "target_category", "possible_traits",
	"possible_locations", "terrain_odds"]
const LONG_NAME: int = 30
const PERSON_COUNT: int = 4
const ORG_NAME: String = "Guild of Lamps"
const NEW_TYPE: String = "Heist"


static func run(res: Dictionary, host: Control) -> void:
	var page: OverviewPage = OverviewPage.new()
	await BuilderPageTests._mount(host, page)
	if _case_builds(res, page):
		_case_name_filter(res, page)
		_case_level(res, page)
		_case_type(res, page)
		_case_issuer(res, page)
		_case_difficulty(res, page)
		_case_story_style_roles(res, page)
		_case_load_existing(res, page)
		_case_complete(res, page)
		_case_round_trip(res, page)
		_case_mercs(res, page)
		_case_local(res, page)
		_case_unsavory(res, page)
		_case_notify(res, page)
		await _case_list_panel(res, page)
	page.queue_free()


static func _case_builds(res: Dictionary, page: OverviewPage) -> bool:
	var missing: Array[String] = BuilderPageTests._missing_widgets(page, WIDGETS)
	if page.issuer_buttons.size() != OverviewPage.ISSUER_KEYS.size():
		missing.append("issuer_buttons")
	if page.style_buttons.size() != OverviewPage.STYLE_KEYS.size():
		missing.append("style_buttons")
	if page.leader_row == null or page.role_pairs.size() != OverviewPage.PAIRED_ROLES.size():
		missing.append("role_pairs")
	TestFixtures.check(res, "builds_widgets", missing.is_empty(),
		TestFixtures.detail(missing, WIDGETS.size() + 3, "widgets missing"))
	if not missing.is_empty():
		return false
	var loads: int = page.load_dropdown.options.size()
	var names: int = ContractBuilderData.contract_names().size()
	TestFixtures.check(res, "builds_new_draft", not page.is_complete() and page.name_count.text == "0 / 24"
		and loads == names + 1 and page.load_dropdown.button_text() == OverviewPage.NEW_LABEL,
		"complete %s, count '%s', %d load options for %d names, shown '%s'" % [page.is_complete(),
			page.name_count.text, loads, names, page.load_dropdown.button_text()])
	return true


#The Existing contracts panel holds one ContractModule per row and no header, sorted by the chosen key.
static func _case_list_panel(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	var summaries: Array[Dictionary] = ContractBuilderData.sorted_summaries("name", false)
	var lines: int = page.list_panel.box.get_child_count()
	var modules: int = 0
	for line: Node in page.list_panel.box.get_children():
		modules += 1 if line is ContractModule else 0
	var by_name: bool = _list_names(page) == _summary_names(summaries)
	TestFixtures.check(res, "list_panel_lines", lines == summaries.size() and modules == lines and lines > 0 and by_name,
		"%d lines, %d modules for %d rows, by name %s" % [lines, modules, summaries.size(), by_name])
	page.list_panel.sort_dropdown.select(&"level", true)
	var by_level: bool = _list_names(page) == _summary_names(ContractBuilderData.sorted_summaries("level", false))
	page.list_panel.sort_dropdown.select(&"name", true)
	page.list_panel.desc_row.button_pressed = true
	var flipped: Array[String] = _summary_names(summaries)
	flipped.reverse()
	var by_desc: bool = page.list_panel.descending and _list_names(page) == flipped
	page.list_panel.desc_row.button_pressed = false
	TestFixtures.check(res, "list_panel_sort", by_level and by_desc and page.list_panel.sort_key == "name",
		"level order %s, descending name order %s" % [by_level, by_desc])
	_case_list_modules(res, page, summaries)
	await _case_list_layout(res, page)
	_case_list_click(res, page)


#Each module draws its row: name, strip by Contract Type (grey off the table), stars at the average difficulty in half
#steps, one row height; the legend has one swatch and word per TYPE_COLORS key.
static func _case_list_modules(res: Dictionary, page: OverviewPage, summaries: Array[Dictionary]) -> void:
	var off: Array[String] = []
	for i: int in range(mini(summaries.size(), page.list_panel.box.get_child_count())):
		var module: ContractModule = page.list_panel.box.get_child(i) as ContractModule
		var row: Dictionary = summaries[i]
		var strip: Color = ContractModule.type_color(String(row["type"]))
		var star_value: float = GuiTypes.snap_half(maxf(float(row["difficulty"]), 0.0))
		if (module.name_label.text != String(row["name"]) or module.strip_color != strip
				or not is_equal_approx(module.stars.value, star_value)
				or module.get_combined_minimum_size().y != ToolListRow.ROW_HEIGHT
				or module.grid.get_combined_minimum_size().y > ToolListRow.ROW_HEIGHT):
			off.append("%s strip %s stars %.1f" % [module.summary_name(), module.strip_color, module.stars.value])
	TestFixtures.check(res, "list_module_rows", off.is_empty(), TestFixtures.detail(off, summaries.size(), "rows off"))
	var legend_off: Array[String] = []
	var kinds: Array = ContractModule.TYPE_COLORS.keys()
	for i: int in range(page.list_panel.legend.get_child_count()):
		var entry: Node = page.list_panel.legend.get_child(i)
		var swatch: ColorRect = entry.get_child(0) as ColorRect
		var word: Label = entry.get_child(1) as Label
		if (i >= kinds.size() or swatch == null or word == null or word.text != String(kinds[i])
				or word.get_theme_font_size(&"font_size") < LEGEND_MIN_FONT
				or swatch.color != ContractModule.type_color(String(kinds[i]))):
			legend_off.append(str(i))
	TestFixtures.check(res, "list_legend", page.list_panel.legend.get_child_count() == kinds.size() and legend_off.is_empty(),
		"%d entries for %d types, off %s" % [page.list_panel.legend.get_child_count(), kinds.size(), legend_off])
	var module: ContractModule = ContractModule.make_module()
	var look: bool = module.fill == GuiColors.ROW_FILL and module.lo == GuiColors.ROW_EDGE_LO
	module.show_summary({"name": "Probe", "type": "Escort", "issuer_type": "person", "level": 5.0,
		"difficulty": 1.75, "level_max": 7.0, "diff_max": 2.5})
	var number: Label = module.badge.get_node(^"Row/Number") as Label
	var tint: Color = (module.badge.get(&"theme_override_styles/panel") as StyleBoxFlat).bg_color
	var shown: bool = (module.strip_color == ContractModule.TYPE_COLORS["Escort"] and module.stars.value == 2.0
		and number.text == "5" and tint == GuiColors.ORANGE and module.issuer_label.text == "Person"
		and module.type_label.text == "Escort" and module.tooltip_text.contains("max 7.0")
		and module.name_label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		and module.tooltip_text.begins_with("Probe"))
	module.show_summary({"name": "Blank", "type": "Odd", "issuer_type": "", "level": -1.0, "difficulty": -1.0,
		"level_max": -1.0, "diff_max": -1.0})
	tint = (module.badge.get(&"theme_override_styles/panel") as StyleBoxFlat).bg_color
	var blank: bool = (module.strip_color == ContractModule.GREY and module.stars.value == 0.0 and number.text == "-"
		and tint == ContractModule.GREY)
	var tip_hidden: bool = not (module.badge.get_node(^"Tip") as Control).visible
	TestFixtures.check(res, "list_module_probe", look and shown and blank and tip_hidden,
		"look %s, shown %s, blank %s, tip hidden %s, tip '%s'" % [look, shown, blank, tip_hidden, module.tooltip_text])
	module.free()


#The panel sits right of the form at PANEL_WIDTH and the page height; the Load and Unsavory rows stay in the
#left scroll. The page is sized as the shell hosts it at the launch window (shell margins and PageContent frame), and the
#panel must start past the form's own minimum width plus the column gap and end inside the page.
static func _case_list_layout(res: Dictionary, page: OverviewPage) -> void:
	var host: Control = page.get_parent() as Control
	var scroll: ScrollContainer = page.body.get_node_or_null(^"Columns/Scroll") as ScrollContainer
	var columns: Control = page.body.get_node_or_null(^"Columns") as Control
	if host == null or scroll == null or columns == null:
		TestFixtures.check(res, "list_layout", false, "no host or Columns/Scroll under the body")
		return
	var frame: StyleBox = page.get_theme_stylebox(&"panel", &"PageContent")
	var edge: float = SHELL_SIDE_MARGIN + (frame.get_content_margin(SIDE_LEFT) if frame != null else 0.0)
	var shown: float = BuilderPageTests.HOST_SIZE.x - 2.0 * edge
	var kept: Vector2 = host.size
	host.size = Vector2(shown, kept.y)
	await TestFixtures.frames(host)
	var rows: Control = scroll.get_child(0) as Control
	var panel: PanelContainer = page.list_panel
	var form_right: float = scroll.position.x + rows.get_combined_minimum_size().x
	var sized: bool = is_equal_approx(page.size.x, shown) and is_equal_approx(page.body.size.x, shown)
	var placed: bool = (panel.get_parent() == columns and panel.size.x == ContractListPanel.PANEL_WIDTH
		and panel.size.y == columns.size.y)
	var clear: bool = (panel.position.x >= form_right + float(OverviewPage.COLUMN_GAP)
		and panel.position.x + panel.size.x <= shown)
	var left: bool = (scroll.is_ancestor_of(page.unsavory_slider) and scroll.is_ancestor_of(page.load_dropdown)
		and not panel.is_ancestor_of(page.unsavory_slider) and panel.is_ancestor_of(page.list_panel.box))
	TestFixtures.check(res, "list_layout", sized and placed and clear and left,
		"page %s (want %s), panel %s at %s, form right %s, left %s" % [page.size.x, shown, panel.size, panel.position,
			form_right, left])
	var pad: MarginContainer = page.list_panel.box.get_parent() as MarginContainer
	var gapped: bool = (pad != null and pad.get_parent() == page.list_panel.scroll
		and pad.get_theme_constant(&"margin_right") == ContractListPanel.BAR_GAP)
	TestFixtures.check(res, "list_bar_gap", gapped, "pad %s" % pad)
	host.size = kept
	await TestFixtures.frames(host)


#A click on a module picks that contract like the Load dropdown: the module is framed, the next store_draft loads the
#row, and the Name field shows the contract; picking (new contract) clears every frame.
static func _case_list_click(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	var module: ContractModule = null
	for child: Node in page.list_panel.box.get_children():
		var each: ContractModule = child as ContractModule
		if each.summary_name() != "" and not ContractBuilderData.contract_row(each.summary_name()).is_empty():
			module = each
			break
	if module == null:
		TestFixtures.check(res, "list_click_loads", false, "no module with a loadable name")
		return
	var title: String = module.summary_name()
	module.pressed.emit()
	var framed: bool = module.selected
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	var again: ContractModule = _module_named(page, title)
	TestFixtures.check(res, "list_click_loads", framed and page.name_edit.text == title and draft.source_name == title
		and page.load_dropdown.selected == StringName(title) and again != null and again.selected,
		"framed %s, name '%s', source '%s', load '%s' for '%s'" % [framed, page.name_edit.text, draft.source_name,
			page.load_dropdown.selected, title])
	page.load_dropdown.select(&"", true)
	page.store_draft(draft)
	var still: int = 0
	for child: Node in page.list_panel.box.get_children():
		still += 1 if (child as ContractModule).selected else 0
	TestFixtures.check(res, "list_click_clear", still == 0 and page.name_edit.text == "", "%d framed, name '%s'" % [
		still, page.name_edit.text])


static func _module_named(page: OverviewPage, title: String) -> ContractModule:
	for child: Node in page.list_panel.box.get_children():
		var module: ContractModule = child as ContractModule
		if module != null and module.summary_name() == title:
			return module
	return null


static func _list_names(page: OverviewPage) -> Array[String]:
	var out: Array[String] = []
	for child: Node in page.list_panel.box.get_children():
		var module: ContractModule = child as ContractModule
		out.append(module.summary_name() if module != null else "")
	return out


static func _summary_names(rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows:
		out.append(String(row["name"]))
	return out


static func _case_name_filter(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	BuilderPageTests._type_into(page.name_edit, "Res\tcue \"x\"")
	TestFixtures.check(res, "name_filter_chars", page.name_edit.text == "Rescue x"
		and page.name_edit.caret_column == 8 and page.name_count.text == "8 / 24",
		"text '%s', caret %d, count '%s'" % [page.name_edit.text, page.name_edit.caret_column, page.name_count.text])
	page.load_draft(ContractDraft.new())
	var long: String = "A".repeat(LONG_NAME)
	BuilderPageTests._type_into(page.name_edit, long)
	var cut: String = long.left(ContractDraft.NAME_MAX)
	TestFixtures.check(res, "name_filter_cut", page.name_edit.text == cut and page.name_count.text == "24 / 24",
		"%d characters, count '%s'" % [page.name_edit.text.length(), page.name_count.text])
	BuilderPageTests._type_into(page.name_edit, cut + "B")
	TestFixtures.check(res, "name_filter_full", page.name_edit.text == cut,
		"%d characters after one more" % page.name_edit.text.length())
	var tagged: String = "%target% Rescue"
	BuilderPageTests._type_into(page.name_edit, tagged)
	TestFixtures.check(res, "name_filter_tag", page.name_edit.text == tagged
		and ContractDraft.name_length(tagged) == 7 and page.name_count.text == "7 / 24",
		"text '%s', count '%s'" % [page.name_edit.text, page.name_count.text])
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	TestFixtures.check(res, "name_store", draft.contract_name == tagged, "stored '%s'" % draft.contract_name)


static func _case_level(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	TestFixtures.check(res, "level_new_draft", _levels(page) == "0-240 shown 0-240", _levels(page))
	page.level_slider.set_range_silent(10.0, 50.0)
	page.level_slider.range_changed.emit(page.level_slider.low, page.level_slider.high)
	TestFixtures.check(res, "level_slide", _levels(page) == "10-50 shown 10-50", _levels(page))
	BuilderPageTests._submit(page.level_max_edit, "300")
	TestFixtures.check(res, "level_max_clamp", _levels(page) == "10-240 shown 10-240", _levels(page))
	BuilderPageTests._submit(page.level_max_edit, "60")
	BuilderPageTests._submit(page.level_min_edit, "80")
	TestFixtures.check(res, "level_min_above_max", _levels(page) == "60-60 shown 60-60", _levels(page))
	BuilderPageTests._type_into(page.level_min_edit, "2x5")
	var typed: String = page.level_min_edit.text
	page.level_min_edit.focus_exited.emit()
	TestFixtures.check(res, "level_digits_only", typed == "25" and _levels(page) == "25-60 shown 25-60",
		"typed '%s', %s" % [typed, _levels(page)])
	BuilderPageTests._submit(page.level_min_edit, "")
	TestFixtures.check(res, "level_blank_reverts", _levels(page) == "25-60 shown 25-60", _levels(page))
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	TestFixtures.check(res, "level_store", draft.level_min == 25 and draft.level_max == 60,
		"stored %d-%d" % [draft.level_min, draft.level_max])
	page.load_draft(ContractDraft.new())
	TestFixtures.check(res, "level_reload_new", _levels(page) == "0-240 shown 0-240", _levels(page))


static func _case_type(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	var all: int = mini(OverviewPage.SUGGESTION_MAX, ContractBuilderData.contract_type_names().size())
	TestFixtures.check(res, "type_all_listed", _shown(page).size() == all and not page.type_caption.visible,
		"%d of %d shown, caption '%s'" % [_shown(page).size(), all, page.type_caption.text])
	BuilderPageTests._type_into(page.type_edit, "res")
	var pick: BevelButton = _suggestion(page, BuilderPageTests.TEMPLATE_TYPE)
	TestFixtures.check(res, "type_suggest", pick != null, "shown %s" % str(_shown(page)))
	if pick == null:
		return
	pick.pressed.emit()
	TestFixtures.check(res, "type_pick",
		page.type_edit.text == BuilderPageTests.TEMPLATE_TYPE and not page.type_caption.visible,
		"text '%s', caption '%s'" % [page.type_edit.text, page.type_caption.text])
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	var want: ContractDraft = ContractDraft.new()
	want.apply_template(ContractBuilderData.template_row(BuilderPageTests.TEMPLATE_TYPE))
	var bad: Array[String] = BuilderPageTests._diff(want.to_dict(), draft.to_dict(), TEMPLATE_KEYS)
	TestFixtures.check(res, "type_template", draft.contract_type == BuilderPageTests.TEMPLATE_TYPE and bad.is_empty()
		and not want.boosts.is_empty(), TestFixtures.detail(bad, TEMPLATE_KEYS.size(), "template cells differ"))
	BuilderPageTests._type_into(page.type_edit, NEW_TYPE)
	TestFixtures.check(res, "type_new_caption", page.type_caption.visible
		and page.type_caption.text == "New type: " + NEW_TYPE, "caption '%s'" % page.type_caption.text)
	page.store_draft(draft)
	var kept: Array[String] = BuilderPageTests._diff(ContractDraft.new().to_dict(), draft.to_dict(), TEMPLATE_KEYS)
	TestFixtures.check(res, "type_new_clears", draft.contract_type == NEW_TYPE and kept.is_empty(),
		TestFixtures.detail(kept, TEMPLATE_KEYS.size(), "template cells kept"))


static func _case_issuer(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	var draft: ContractDraft = ContractDraft.new()
	page.issuer_buttons[0].button_pressed = true
	var people: Array[String] = _issuer_labels(page)
	_pick_issuer(page, String(BuilderPageTests.PERSON_PICK))
	page.store_draft(draft)
	TestFixtures.check(res, "issuer_person", people == ContractBuilderData.person_issuers()
		and people.size() == PERSON_COUNT and not page.org_row.visible and draft.issuer_type == "person"
		and draft.issuer == String(BuilderPageTests.PERSON_PICK), "rows %s, stored '%s' / '%s'" % [str(people),
			draft.issuer_type, draft.issuer])
	_pick_issuer(page, "Commoner")
	page.store_draft(draft)
	TestFixtures.check(res, "issuer_two", draft.issuer == "Commoner, Noble", "stored '%s'" % draft.issuer)
	page.issuer_buttons[1].button_pressed = true
	var places: Array[String] = _issuer_labels(page)
	var nations: bool = true
	for place: String in places:
		var loc: LocationData = DataManager.locations.get(place) as LocationData
		nations = nations and loc != null and loc.location_type == LocationPage.NATION_TYPE
	var picked: int = _pressed_count(page.issuer_rows)
	TestFixtures.check(res, "issuer_place",
		places == ContractBuilderData.place_names() and places.size() == BuilderPageTests.NATION_COUNT
		and nations and picked == 0 and not page.org_row.visible, "%d rows, all nations %s, %d on" % [places.size(),
			nations, picked])
	var shown: Rect2i = Rect2i(page.issuer_scroll.get_global_rect())
	var area: Rect2i = Rect2i(page.get_viewport().get_visible_rect())
	TestFixtures.check(res, "issuer_place_scroll_inside", page.issuer_scroll.is_visible_in_tree() and area.encloses(shown)
		and shown.size.y == int(OverviewPage.ISSUER_LIST_HEIGHT), "scroll %s in %s" % [shown, area])
	page.issuer_buttons[2].button_pressed = true
	var orgs: Array[String] = _issuer_labels(page)
	TestFixtures.check(res, "issuer_org", orgs.is_empty() and orgs == ContractBuilderData.organization_names()
		and page.org_row.visible, "rows %s, row shown %s" % [str(orgs), page.org_row.visible])
	BuilderPageTests._type_into(page.org_edit, "Bad \"name\"")
	var refused: bool = page.org_add.disabled
	BuilderPageTests._type_into(page.org_edit, "A, B")
	var comma: bool = page.org_add.disabled
	BuilderPageTests._type_into(page.org_edit, ORG_NAME)
	var allowed: bool = not page.org_add.disabled
	page.org_add.pressed.emit()
	var added: ToolFilterCheckRow = _issuer_row(page, ORG_NAME)
	TestFixtures.check(res, "issuer_org_add", refused and comma and allowed and page.org_edit.text == ""
		and added != null and added.button_pressed, "refused %s, comma refused %s, allowed %s, row on %s" % [refused,
			comma, allowed, added != null and added.button_pressed])
	page.store_draft(draft)
	TestFixtures.check(res, "issuer_org_store", draft.issuer_type == "org" and draft.issuer == ORG_NAME,
		"stored '%s' / '%s'" % [draft.issuer_type, draft.issuer])
	BuilderPageTests._type_into(page.org_edit, "Second Name")
	page.org_add.pressed.emit()
	page.store_draft(draft)
	var first: ToolFilterCheckRow = _issuer_row(page, ORG_NAME)
	var second: ToolFilterCheckRow = _issuer_row(page, "Second Name")
	TestFixtures.check(res, "issuer_org_add_two", first != null and first.button_pressed and second != null
		and second.button_pressed and draft.issuer == ORG_NAME + ", Second Name", "stored '%s'" % draft.issuer)
	page.issuer_buttons[0].button_pressed = true
	page.store_draft(draft)
	var on_rows: int = _pressed_count(page.issuer_rows)
	TestFixtures.check(res, "issuer_switch_clears", draft.issuer_type == "person" and draft.issuer == ""
		and on_rows == 0 and not page.org_row.visible,
		"stored '%s' / '%s', %d on" % [draft.issuer_type, draft.issuer, on_rows])


static func _case_difficulty(res: Dictionary, page: OverviewPage) -> void:
	page.difficulty_picker.set_range(2.0, 3.0)
	page.load_draft(ContractDraft.new())
	var picker: ToolStarRangePicker = page.difficulty_picker
	TestFixtures.check(res, "difficulty_new_draft", picker.low == StarRangePicker.MIN_VALUE
		and picker.high == StarRangePicker.MAX_VALUE, "loaded %.1f-%.1f" % [picker.low, picker.high])
	picker.set_range(1.0, 3.5)
	picker.range_changed.emit(picker.low, picker.high)
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	TestFixtures.check(res, "difficulty_store", draft.difficulty_min == 1.0 and draft.difficulty_max == 3.5,
		"stored %.1f-%.1f" % [draft.difficulty_min, draft.difficulty_max])
	picker.press_star(StarRangePicker.ROW_MAX, 4.0)
	page.store_draft(draft)
	TestFixtures.check(res, "difficulty_star", draft.difficulty_min == 1.0 and draft.difficulty_max == 4.0,
		"stored %.1f-%.1f" % [draft.difficulty_min, draft.difficulty_max])


static func _case_story_style_roles(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	page.story_row.on = true
	page.style_buttons[1].button_pressed = true
	var opened: Array[String] = []
	for role: String in OverviewPage.PAIRED_ROLES:
		var want_opt: bool = role == "Support"
		if _role_box(page, role, true).button_pressed or _role_box(page, role, false).button_pressed != want_opt:
			opened.append(role)
	TestFixtures.check(res, "roles_open_support_optional", opened.is_empty(),
		TestFixtures.detail(opened, OverviewPage.PAIRED_ROLES.size(), "pairs off the opening state"))
	_role_box(page, "Driver", false).button_pressed = true
	_role_box(page, "Assassin", false).button_pressed = true
	var draft: ContractDraft = ContractDraft.new()
	page.store_draft(draft)
	var picked: Array[String] = ["Driver", "Assassin"]
	TestFixtures.check(res, "story_store", draft.story, "stored %s" % draft.story)
	TestFixtures.check(res, "style_store", draft.style == "event", "stored '%s'" % draft.style)
	TestFixtures.check(res, "roles_store", draft.roles == picked and draft.required_roles.is_empty(),
		"stored %s, required %s" % [str(draft.roles), str(draft.required_roles)])
	TestFixtures.check(res, "roles_fixed", page.leader_row.label == "Leader" and page.leader_row.button_pressed
		and page.leader_row.disabled, "leader %s on %s" % [page.leader_row.label, page.leader_row.button_pressed])
	var support_req: ToolFilterCheckRow = _role_box(page, "Support", true)
	var support_opt: ToolFilterCheckRow = _role_box(page, "Support", false)
	support_req.button_pressed = true
	var swapped: bool = support_req.button_pressed and not support_opt.button_pressed
	support_req.button_pressed = false
	TestFixtures.check(res, "roles_support_one_box", swapped and support_req.button_pressed
		and not support_opt.button_pressed, "required %s optional %s" % [support_req.button_pressed,
		support_opt.button_pressed])
	_role_box(page, "Guide", true).button_pressed = true
	_role_box(page, "Guide", false).button_pressed = true
	TestFixtures.check(res, "roles_pair_flips", _role_box(page, "Guide", false).button_pressed
		and not _role_box(page, "Guide", true).button_pressed, "guide required %s" %
		_role_box(page, "Guide", true).button_pressed)
	var confirmed: ContractDraft = ContractDraft.new()
	page.store_draft(confirmed)
	var confirmed_roles: Array[String] = ["Support", "Driver", "Assassin", "Guide"]
	var confirmed_required: Array[String] = ["Support"]
	TestFixtures.check(res, "roles_required_store", confirmed.roles == confirmed_roles
		and confirmed.required_roles == confirmed_required,
		"stored %s, required %s" % [str(confirmed.roles), str(confirmed.required_roles)])
	var loaded: ContractDraft = ContractDraft.new()
	loaded.roles = ["Guide", "Driver", "Chef"]
	loaded.required_roles = ["Guide"]
	page.load_draft(loaded)
	TestFixtures.check(res, "roles_load_pairs", _role_box(page, "Guide", true).button_pressed
		and not _role_box(page, "Guide", false).button_pressed and _role_box(page, "Driver", false).button_pressed
		and not _role_box(page, "Driver", true).button_pressed and _role_box(page, "Support", false).button_pressed
		and not _role_box(page, "Support", true).button_pressed, "guide %s driver %s support %s" % [
		_role_box(page, "Guide", true).button_pressed, _role_box(page, "Driver", false).button_pressed,
		_role_box(page, "Support", false).button_pressed])
	var stored: ContractDraft = ContractDraft.new()
	page.store_draft(stored)
	var kept: Array[String] = ["Driver", "Guide", "Chef"]
	var kept_required: Array[String] = ["Guide"]
	TestFixtures.check(res, "roles_extra_kept", stored.roles == kept and stored.required_roles == kept_required
		and not stored.story and stored.style == "", "stored %s, required %s, story %s, style '%s'" % [
		str(stored.roles), str(stored.required_roles), stored.story, stored.style])


static func _case_load_existing(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	var draft: ContractDraft = ContractDraft.new()
	page.load_dropdown.select(StringName(BuilderPageTests.TEMPLATE_TYPE), true)
	page.store_draft(draft)
	TestFixtures.check(res, "load_pick",
		draft.contract_name == BuilderPageTests.TEMPLATE_TYPE and draft.source_name == BuilderPageTests.TEMPLATE_TYPE
		and draft.contract_type == BuilderPageTests.TEMPLATE_TYPE, "name '%s', source '%s', type '%s'" % [draft.contract_name,
			draft.source_name, draft.contract_type])
	TestFixtures.check(res, "load_pick_shown", page.name_edit.text == BuilderPageTests.TEMPLATE_TYPE
		and page.type_edit.text == BuilderPageTests.TEMPLATE_TYPE
		and page.load_dropdown.selected == StringName(BuilderPageTests.TEMPLATE_TYPE)
		and page.name_count.text == "6 / 24", "name '%s', type '%s', load '%s', count '%s'" % [page.name_edit.text,
			page.type_edit.text, page.load_dropdown.selected, page.name_count.text])
	page.load_dropdown.select(&"", true)
	page.store_draft(draft)
	TestFixtures.check(res, "load_clear", draft.contract_name == "" and draft.source_name == ""
		and draft.contract_type == "" and page.name_edit.text == "" and page.type_edit.text == ""
		and page.load_dropdown.selected == &"", "name '%s', source '%s', shown '%s', load '%s'" % [
			draft.contract_name, draft.source_name, page.name_edit.text, page.load_dropdown.selected])


static func _case_complete(res: Dictionary, page: OverviewPage) -> void:
	page.load_draft(ContractDraft.new())
	var empty: bool = page.is_complete()
	BuilderPageTests._type_into(page.name_edit, "Lamp Run")
	BuilderPageTests._type_into(page.type_edit, BuilderPageTests.TEMPLATE_TYPE)
	page.issuer_buttons[0].button_pressed = true
	_pick_issuer(page, String(BuilderPageTests.PERSON_PICK))
	var no_style: bool = page.is_complete()
	page.style_buttons[0].button_pressed = true
	var done: bool = page.is_complete()
	BuilderPageTests._type_into(page.name_edit, "   ")
	var blank: bool = page.is_complete()
	TestFixtures.check(res, "complete", not empty and not no_style and done and not blank,
		"new %s, without style %s, set %s, blank name %s" % [empty, no_style, done, blank])


static func _case_round_trip(res: Dictionary, page: OverviewPage) -> void:
	var places: Array[String] = ContractBuilderData.place_names()
	var full: ContractDraft = ContractDraft.new()
	full.contract_name = "Night Lamp %target%"
	full.contract_type = BuilderPageTests.TEMPLATE_TYPE
	full.apply_template(ContractBuilderData.template_row(BuilderPageTests.TEMPLATE_TYPE))
	full.level_min = 12
	full.level_max = 80
	full.issuer_type = "place"
	full.issuer = "Aerdis, Rossade" if places.has("Aerdis") and places.has("Rossade") else "Nowhere"
	full.difficulty_min = 1.5
	full.difficulty_max = 4.0
	full.story = true
	full.style = "timeline"
	full.roles = ["Driver", "Guide", "Escort"]
	full.target = "Kidnapped Heir"
	full.completion = "Return"
	full.event_config = "Ambush"
	full.time = 3
	full.consequence = "Lost Favor"
	full.descriptions = ["The heir was taken."]
	full.page = 0
	full.source_name = BuilderPageTests.TEMPLATE_TYPE
	var before: Dictionary = full.to_dict()
	page.load_draft(full)
	page.store_draft(full)
	var bad: Array[String] = BuilderPageTests._diff(before, full.to_dict(), before.keys())
	TestFixtures.check(res, "round_trip", bad.is_empty() and page.is_complete(),
		TestFixtures.detail(bad, before.size(), "fields changed"))


#The Merc Range slider shows the draft's ends, keeps blank cells blank until moved and saves a moved range.
static func _case_mercs(res: Dictionary, page: OverviewPage) -> void:
	var cfg: ContractConfig = ContractLibrary.config()
	var blank: ContractDraft = ContractDraft.new()
	page.load_draft(blank)
	var shown: String = "%d to %d" % [int(page.merc_slider.low), int(page.merc_slider.high)]
	page.store_draft(blank)
	var solo: ContractDraft = ContractDraft.new()
	solo.merc_min = 1
	solo.merc_max = 1
	page.load_draft(solo)
	var solo_shown: String = page.merc_label.text
	page.store_draft(solo)
	page.merc_slider.set_range_silent(2.0, 4.0)
	page.merc_slider.range_changed.emit(page.merc_slider.low, page.merc_slider.high)
	var moved: ContractDraft = ContractDraft.new()
	page.store_draft(moved)
	var ok: bool = (shown == "%d to %d" % [cfg.board_merc_min, cfg.default_max_mercs] and blank.merc_min == 0
		and blank.merc_max == 0 and solo_shown == "1 to 1" and solo.merc_min == 1 and solo.merc_max == 1
		and moved.merc_min == 2 and moved.merc_max == 4 and page.merc_label.text == "2 to 4")
	TestFixtures.check(res, "overview_mercs", ok,
		"blank %s saved %d to %d, solo %s saved %d to %d, moved %d to %d"
		% [shown, blank.merc_min, blank.merc_max, solo_shown, solo.merc_min, solo.merc_max, moved.merc_min, moved.merc_max])
	page.load_draft(ContractDraft.new())


#The Local check row shows the draft's flag, saves a toggle and loads a local draft back as on.
static func _case_local(res: Dictionary, page: OverviewPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	var blank: ContractDraft = ContractDraft.new()
	page.load_draft(blank)
	var shown_off: bool = page.local_row.button_pressed
	page.local_row.on = true
	var saved: ContractDraft = ContractDraft.new()
	page.store_draft(saved)
	var notified: int = hits.count
	page.load_draft(ContractDraft.new())
	var cleared: bool = page.local_row.button_pressed
	page.load_draft(saved)
	var shown_on: bool = page.local_row.button_pressed
	var again: ContractDraft = ContractDraft.new()
	page.store_draft(again)
	hits.stop()
	TestFixtures.check(res, "overview_local", not shown_off and saved.local and notified >= 1 and not cleared
		and shown_on and again.local and page.local_row.label == OverviewPage.LOCAL_TEXT,
		"blank shown %s, saved %s, notified %d, cleared shown %s, loaded shown %s, again %s"
		% [shown_off, saved.local, notified, cleared, shown_on, again.local])
	page.load_draft(ContractDraft.new())


#The Unsavory row holds a curved 0..100 slider and a percent label; a move saves and a draft loads back.
static func _case_unsavory(res: Dictionary, page: OverviewPage) -> void:
	var slider: ToolPixelSlider = page.unsavory_slider
	var row: Node = slider.get_parent() if slider != null else null
	var caption: Label = (row.get_child(0) as Label) if row != null and row.get_child_count() > 0 else null
	TestFixtures.check(res, "overview_unsavory_row", caption != null and caption.text == "Unsavory"
		and is_equal_approx(slider.min_value, 0.0) and is_equal_approx(slider.max_value, 100.0)
		and slider.curve is UnsavoryCurve, "caption %s" % (caption.text if caption != null else "none"))
	if slider == null:
		return
	page.load_draft(ContractDraft.new())
	var shown_blank: String = page.unsavory_label.text
	slider._apply(60.0)
	var saved: ContractDraft = ContractDraft.new()
	page.store_draft(saved)
	page.load_draft(ContractDraft.new())
	var cleared: String = page.unsavory_label.text
	var marked: ContractDraft = ContractDraft.new()
	marked.unsavory = 60
	page.load_draft(marked)
	var shown_marked: String = page.unsavory_label.text
	TestFixtures.check(res, "overview_unsavory_values", shown_blank == "0%" and saved.unsavory == 60
		and cleared == "0%" and shown_marked == "60%" and int(slider.value) == 60,
		"blank %s, saved %d, cleared %s, loaded %s" % [shown_blank, saved.unsavory, cleared, shown_marked])
	page.load_draft(ContractDraft.new())


static func _case_notify(res: Dictionary, page: OverviewPage) -> void:
	var hits := TestFixtures.count_signal(page.changed)
	page.load_draft(ContractDraft.new())
	var loaded: int = hits.count
	BuilderPageTests._type_into(page.name_edit, "Lamp")
	var typed: int = hits.count
	page.store_draft(ContractDraft.new())
	var stored: int = hits.count
	hits.stop()
	TestFixtures.check(res, "notify", loaded == 0 and typed == 1 and stored == 1,
		"after load %d, after an edit %d, after store %d" % [loaded, typed, stored])


static func _levels(page: OverviewPage) -> String:
	return "%d-%d shown %s-%s" % [int(page.level_slider.low), int(page.level_slider.high),
		page.level_min_edit.text, page.level_max_edit.text]


static func _shown(page: OverviewPage) -> Array[String]:
	var out: Array[String] = []
	for child: Node in page.suggestion_box.get_children():
		var pick: BevelButton = child as BevelButton
		if pick != null and pick.visible:
			out.append(pick.text)
	return out


static func _suggestion(page: OverviewPage, title: String) -> BevelButton:
	for child: Node in page.suggestion_box.get_children():
		var pick: BevelButton = child as BevelButton
		if pick != null and pick.visible and pick.text == title:
			return pick
	return null


static func _pressed_count(rows: Array[ToolFilterCheckRow]) -> int:
	var n: int = 0
	for row: ToolFilterCheckRow in rows:
		n += 1 if row.button_pressed else 0
	return n


static func _issuer_labels(page: OverviewPage) -> Array[String]:
	var out: Array[String] = []
	for row: ToolFilterCheckRow in page.issuer_rows:
		out.append(row.label)
	return out


static func _issuer_row(page: OverviewPage, title: String) -> ToolFilterCheckRow:
	for row: ToolFilterCheckRow in page.issuer_rows:
		if row.label == title:
			return row
	return null


static func _pick_issuer(page: OverviewPage, title: String) -> void:
	var row: ToolFilterCheckRow = _issuer_row(page, title)
	if row != null:
		row.button_pressed = true


static func _role_box(page: OverviewPage, role: String, required: bool) -> ToolFilterCheckRow:
	return page.role_pairs[role]["req" if required else "opt"]
