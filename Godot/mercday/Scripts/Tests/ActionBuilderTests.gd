class_name ActionBuilderTests

#ActionBuilder, ActionBuilderEntry, the ActionTokenWriter cell writers and ActionRowWriter on a scratch Actions.tsv.
#Run: godot --headless --path . -- --action-builder-tests

const SCRATCH: String = "user://action_builder_tests/Actions.tsv"
const NEW_NAME: String = "Test Lunge"
const CREATURE_ROW_COUNT: int = 33
#Action name to [column, broken cell] variants of a creature fixture row.
const BROKEN_CELLS: Dictionary = {
	"Bite": [["Inflict", "inflict:Grappled:on:sometimes"], ["Cost", "ap:x|ep:1"]],
	"Tail Whip": [["Target", "enemy:1|seen|reach:1|area:rect:1x2:size:0:4|area:cone:3:size:3:9|area_from:self"],
		["Roll", "natural:far"]],
	"Dive Bomb": [["Flags", "dive|glide"], ["Require", "airborne:maybe"]],
}


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var live_sum: String = FileAccess.get_md5(ActionSheet.PATH)
	_case_writers(res)
	var builder: ActionBuilder = _make(res)
	if builder != null:
		_case_round_trip(res, builder)
		_case_rules(res, builder)
		_case_remove_confirm(res, builder)
		_case_kept_order(res, builder)
		_case_load_status(res, builder)
		_case_save(res, builder)
		_case_monster_cost(res, builder)
		_case_mp_field(res, builder)
		_case_require_picker(res, builder)
		_case_formula_picker(res, builder)
		_case_held_check(res, builder)
		_case_facet_help(res, builder)
		_case_inflict_on_fail(res, builder)
		_case_flags_round_trip(res, builder)
		_case_flag_without_label(res, builder)
		_case_area_bands_round_trip(res, builder)
		_case_area_field_errors(res, builder)
		_case_min_range(res, builder)
		_case_natural_roll(res, builder)
		_case_trade_and_push(res, builder)
		_case_zone_entries(res, builder)
		_case_multi_form(res, builder)
		_case_damage_words(res, builder)
		_case_creature_actions_filter(res, builder)
		_case_creature_rows_round_trip(res, builder)
		_case_creature_row_sheet_errors(res, builder)
		builder.free()
	ActionBuilderData.reset_paths()
	TestFixtures.check(res, "actions_tsv_untouched", FileAccess.get_md5(ActionSheet.PATH) == live_sum, ActionSheet.PATH)
	return TestFixtures.summarize(res, "ACTION BUILDER")


static func _make(res: Dictionary) -> ActionBuilder:
	var scene: PackedScene = load(ActionBuilder.SCENE_PATH) as PackedScene
	var node: Node = scene.instantiate() if scene != null else null
	var builder: ActionBuilder = node as ActionBuilder
	TestFixtures.check(res, "scene", builder != null and builder.confirm_text == "Save action", ActionBuilder.SCENE_PATH)
	if builder == null:
		if node != null:
			node.free()
		return null
	builder.load_sheets()
	TestFixtures.check(res, "library_listed", builder.library().item_count == ActionBuilderData.action_names().size()
		and builder.library().item_count > 0, str(builder.library().item_count))
	return builder


#Each cell writer gives back the text its ActionTokens parser read.
static func _case_writers(res: Dictionary) -> void:
	var off: Array[String] = []
	for cell: String in ["enemy:1|seen|reach:weapon", "mode:current_or_best", "self", "point|seen|range:12",
			"enemy:2|range:30|area:sphere:3|area_from:self|allies_hit:no"]:
		_same(off, "target", cell, ActionTokenWriter.target_cell(ActionTokens.parse_target(cell)))
	for cell: String in ["weapon", "check:vigor:15|circ:Power (Vigor)", "check:cognition,wile:20|defense:none",
			"vs:vigor:defend|defense:dodge|avoid:avoid_aoe"]:
		_same(off, "roll", cell, ActionTokenWriter.roll_cell(ActionTokens.parse_roll(cell)))
	for cell: String in ["dmg:weapon:weapon", "dmg:2d6+VIGOR:fire | dmg:3:cold"]:
		_same(off, "damage", cell, ActionTokenWriter.damage_cell(ActionTokens.parse_damage(cell)["packets"]))
	for cell: String in ["inflict:Burning:for:3:round", "inflict:Prone:default:on:always | inflict:Grappled:until:respite"]:
		_same(off, "inflict", cell, ActionTokenWriter.inflict_cell(ActionTokens.parse_inflict(cell)["inflicts"]))
	for cell: String in ["remove:Grappled:on:self:check:vigor:2", "remove:Burning", ""]:
		_same(off, "remove", cell, ActionTokenWriter.remove_cell(ActionTokens.parse_remove(cell)["removes"]))
	for cell: String in ["EnemyDistance:req | ShoveFeasibility:req | ShoveOutcome"]:
		_same(off, "decide", cell, ActionTokenWriter.facets_cell(ActionTokens.parse_facets(cell)["facets"]))
	TestFixtures.check(res, "writers_round_trip", off.is_empty(), "; ".join(off))


static func _same(off: Array[String], what: String, cell: String, written: String) -> void:
	if written != cell:
		off.append("%s [%s] -> [%s]" % [what, cell, written])


#Every live row loads and writes back cell for cell, and loads without a status error.
static func _case_round_trip(res: Dictionary, builder: ActionBuilder) -> void:
	var off: Array[String] = []
	var rows: Array[Dictionary] = ActionBuilderData.library_rows()
	for raw: Dictionary in rows:
		builder.load_row(raw)
		var cells: Dictionary = builder.built_cells()
		for column: String in ActionSheet.COLUMNS:
			var want: String = String(raw.get(column, "")).strip_edges()
			if String(cells[column]) != want:
				off.append("%s.%s [%s] -> [%s]" % [raw["Action"], column, want, cells[column]])
		var problem: String = builder.check_error()
		if problem != "":
			off.append("%s: %s" % [raw["Action"], problem])
	TestFixtures.check(res, "live_rows_round_trip", off.is_empty() and rows.size() > 20,
		"%d rows; %s" % [rows.size(), "; ".join(off.slice(0, 6))])


#check_error in rule order, each rung failing on its own rule, then a clean form passes.
static func _case_rules(res: Dictionary, builder: ActionBuilder) -> void:
	builder.reset()
	var off: Array[String] = []
	var ladder: Array = [["name", "", "Action is empty"],
		["name", "Caf" + char(233), "Action holds a character outside ASCII 32 to 126"],
		["name", "grapple", "Action grapple already exists in Actions.tsv"],
		["name", "monster_ATTACK", "Action monster_ATTACK already exists in Actions.tsv"],
		["name", NEW_NAME, ""], ["ap", "x", "Cost AP 'x' is not a whole number"], ["ap", "2", ""],
		["ep", "x", "Cost EP 'x' is not a whole number"], ["ep", "", ""]]
	_ladder(builder, ladder, off)
	(builder.field("target") as ToolOptionDropdown).select(&"enemy", false)
	_ladder(builder, [["count", "0", "Target count must be a whole number of 1 or more"], ["count", "2", ""],
		["range", "far", "Range 'far' is not a whole number of 0 or more"],
		["range", "-5", "Range '-5' is not a whole number of 0 or more"], ["range", "12", ""],
		["reach", "long", "Reach 'long' is not weapon or a whole number of 0 or more"],
		["reach", "-2", "Reach '-2' is not weapon or a whole number of 0 or more"], ["reach", "weapon", ""]], off)
	var area_alone: String = "From self, Allies hit and Through cover need an Area entry"
	for check_name: String in ["from_self", "allies_hit", "through"]:
		var check_row: ToolFilterCheckRow = builder.field(check_name) as ToolFilterCheckRow
		check_row.button_pressed = not check_row.button_pressed
		_expect(builder, check_name, area_alone, off)
		check_row.button_pressed = not check_row.button_pressed
	var sphere: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.AREA)
	_entry_ladder(builder, sphere, [["dims", "-1", "Area 1: Diameter must be a number above 0"], ["dims", "2.5", ""]], off)
	_case_roll_rules(builder, off)
	var packet: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.DAMAGE)
	var entry_problem: String = builder.check_error()
	if entry_problem == "" or entry_problem != packet.error():
		off.append("blank damage entry: [%s]" % entry_problem)
	packet.edit("expr").text = "2d6"
	_ladder(builder, [["name", NEW_NAME, ""]], off)
	_case_entry_rules(builder, off)
	_ladder(builder, [["notes", "a\tb", "Notes holds a tab"], ["notes", "", ""],
		["require", "garbage", "Require: unreadable Require token 'garbage'"], ["require", "", ""]], off)
	var cells: Dictionary = builder.built_cells()
	if String(cells["Target"]) != "enemy:2|range:12|reach:weapon|area:sphere:2.5" \
			or String(cells["Roll"]) != "check:vigor:15" or String(cells["Cost"]) != "ap:2" \
			or not String(cells["Damage"]).begins_with("dmg:2d6:"):
		off.append("cells %s %s %s %s" % [cells["Target"], cells["Roll"], cells["Cost"], cells["Damage"]])
	TestFixtures.check(res, "check_error_ladder", off.is_empty(), "; ".join(off))


#Stats and a formula belong to check and vs alone; check and vs each need both.
static func _case_roll_rules(builder: ActionBuilder, off: Array[String]) -> void:
	var roll: ToolOptionDropdown = builder.field("roll") as ToolOptionDropdown
	var vigor: ToolFilterCheckRow = builder.attribute_row("Vigor")
	vigor.button_pressed = true
	_ladder(builder, [["formula", "15", "Roll none takes no stats or formula"]], off)
	roll.select(&"weapon", false)
	_expect(builder, "roll weapon", "Roll weapon takes no stats or formula", off)
	vigor.button_pressed = false
	_expect(builder, "roll weapon formula", "Roll weapon takes no stats or formula", off)
	roll.select(&"vs", false)
	_expect(builder, "roll vs", "Roll vs needs at least one stat and a formula", off)
	roll.select(&"check", false)
	_expect(builder, "roll check", "Roll check needs at least one stat and a formula", off)
	vigor.button_pressed = true
	_expect(builder, "roll check vigor", "", off)


#Each entry kind's error() rungs reach check_error with their exact text, then clear when fixed.
static func _case_entry_rules(builder: ActionBuilder, off: Array[String]) -> void:
	(builder.field("kind") as ToolOptionDropdown).select(&"effect", false)
	var inflict: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.INFLICT)
	_entry_ladder(builder, inflict, [["state", "", "Inflict needs a state"], ["state", "Burning", ""]], off)
	inflict.dropdown("resist").select(&"vigor", false)
	_entry_ladder(builder, inflict, [["resist_n", "0", "Inflict resist needs a stat and a number of 1 or more"],
		["resist_n", "2", ""]], off)
	inflict.dropdown("unit").select(&"round", false)
	_entry_ladder(builder, inflict, [["for", "x", "Inflict for 'x' is not a whole number of 1 or more"],
		["for", "0", "Inflict for '0' is not a whole number of 1 or more"], ["for", "3", ""]], off)
	var remove: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.REMOVE)
	_entry_ladder(builder, remove, [["state", "", "Remove needs a state"], ["state", "Grappled", ""]], off)
	var facet: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.FACET)
	_entry_ladder(builder, facet, [["class", "", "Facet needs a class"], ["class", "ActionRange", ""],
		["weight", "x", "Facet weight 'x' is not a number"], ["weight", "", ""],
		["exports", "a", "Facet export 'a' is not key=value"],
		["exports", "w=2", "Facet export key 'w' is reserved for the weight"], ["exports", "", ""]], off)
	for entry: ActionBuilderEntry in [inflict, remove, facet]:
		builder.request_remove(entry)
		builder.choose_remove("remove")
	(builder.field("kind") as ToolOptionDropdown).select(&"special", false)


static func _entry_ladder(builder: ActionBuilder, entry: ActionBuilderEntry, ladder: Array, off: Array[String]) -> void:
	for item: Array in ladder:
		entry.edit(String(item[0])).text = String(item[1])
		_expect(builder, "%s.%s=[%s]" % [entry.kind, item[0], item[1]], String(item[2]), off)


static func _expect(builder: ActionBuilder, what: String, want: String, off: Array[String]) -> void:
	var reason: String = builder.check_error()
	if reason != want:
		off.append("%s: [%s]" % [what, reason])


static func _ladder(builder: ActionBuilder, ladder: Array, off: Array[String]) -> void:
	for item: Array in ladder:
		(builder.field(String(item[0])) as LineEdit).text = String(item[1])
		var reason: String = builder.check_error()
		if reason != String(item[2]):
			off.append("%s=[%s]: %s" % [item[0], String(item[1]).c_escape(), reason])


#Remove asks first: cancel keeps the entry, remove drops it; entries() is typed and keeps add order.
static func _case_remove_confirm(res: Dictionary, builder: ActionBuilder) -> void:
	builder.reset()
	var first: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.INFLICT)
	var second: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.INFLICT)
	first.remove_requested.emit(first)
	var asked: bool = builder.pending_remove() == first
	builder.choose_remove("cancel")
	var kept: Array[ActionBuilderEntry] = builder.entries(ActionBuilderEntry.INFLICT)
	builder.request_remove(first)
	builder.choose_remove("remove")
	var left: Array[ActionBuilderEntry] = builder.entries(ActionBuilderEntry.INFLICT)
	TestFixtures.check(res, "remove_confirm", asked and kept.size() == 2 and kept[0] == first and left.size() == 1
		and left[0] == second and builder.pending_remove() == null,
		"asked %s kept %d left %d" % [asked, kept.size(), left.size()])


#Stats and circumstances outside the form are kept in place, and new picks follow the loaded ones.
static func _case_kept_order(res: Dictionary, builder: ActionBuilder) -> void:
	builder.load_row({"Action": "Kept Order", "Kind": "special", "Enabled": "TRUE",
		"Roll": "check:wile,vigor,speed:10|circ:Power (Vigor),Nowhere (Vigor)"})
	var extras: Array[String] = builder._extra_stats
	var roll: Dictionary = builder.roll_spec()
	builder.attribute_row("Cognition").button_pressed = true
	var grown: Dictionary = builder.roll_spec()
	TestFixtures.check(res, "kept_order", extras == ["speed"] and roll["stats"] == ["wile", "vigor", "speed"]
		and roll["circ"] == ["Power (Vigor)", "Nowhere (Vigor)"] and grown["stats"] == ["wile", "vigor", "speed", "cognition"],
		"%s %s %s %s" % [extras, roll["stats"], roll["circ"], grown["stats"]])
	var kept_rows: Array[ToolFilterCheckRow] = []
	for child: Node in builder._extra_box.get_children():
		if child is ToolFilterCheckRow:
			kept_rows.append(child as ToolFilterCheckRow)
	for row: ToolFilterCheckRow in kept_rows:
		row.button_pressed = false
	var dropped: Dictionary = builder.roll_spec()
	TestFixtures.check(res, "kept_removable", kept_rows.size() == 2 and builder._extra_stats.is_empty()
		and dropped["stats"] == ["wile", "vigor", "cognition"] and dropped["circ"] == ["Power (Vigor)"],
		"%d %s %s" % [kept_rows.size(), dropped["stats"], dropped["circ"]])


#A row the sheet parser refuses loads with a "Sheet row: " status; an unknown library name loads nothing.
static func _case_load_status(res: Dictionary, builder: ActionBuilder) -> void:
	builder.load_row({"Action": "Bad Row", "Kind": "special", "Enabled": "TRUE", "Target": "wobble"})
	var status: String = builder.status_text()
	var missing: bool = builder.load_action("NoSuchAction")
	TestFixtures.check(res, "load_status", status.begins_with("Sheet row: ") and not missing, status)


#Saving a new name appends one row; saving a loaded row replaces it in place; the library and taken names refresh.
static func _case_save(res: Dictionary, builder: ActionBuilder) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH.get_base_dir()))
	if not SheetFixtures.store_bytes(SCRATCH, FileAccess.get_file_as_bytes(ActionSheet.PATH)):
		TestFixtures.check(res, "save_setup", false, SCRATCH)
		return
	ActionBuilderData.actions_path = SCRATCH
	builder.refresh_library()
	var before: int = _lines(SCRATCH).size()
	builder.reset()
	(builder.field("name") as LineEdit).text = NEW_NAME
	(builder.field("ap") as LineEdit).text = "2"
	var saved: Array[String] = []
	builder.action_saved.connect(func(saved_name: String) -> void: saved.append(saved_name))
	var appended: bool = builder._on_confirm()
	var after: PackedStringArray = _lines(SCRATCH)
	var last: String = after[after.size() - 1]
	TestFixtures.check(res, "save_appends", appended and after.size() == before + 1 and last.begins_with(NEW_NAME + "\t")
		and last.split("\t").size() == ActionSheet.COLUMNS.size() and saved == [NEW_NAME]
		and builder.library().item_count == ActionBuilderData.action_names().size()
		and ActionBuilderData.action_names().has(NEW_NAME),
		"%s %d -> %d cells %d library %d" % [appended, before, after.size(), last.split(TsvRowWriter.TAB).size(),
		builder.library().item_count])
	var saved_pick: String = _picked(builder)
	var loaded: bool = builder.load_action("Grapple")
	var loaded_pick: String = _picked(builder)
	var clean_load: bool = not builder.is_dirty()
	(builder.field("notes") as LineEdit).text = "Edited note."
	var dirty_edit: bool = builder.is_dirty()
	var replaced: bool = builder._on_confirm()
	TestFixtures.check(res, "library_highlight_and_dirty", saved_pick == NEW_NAME and loaded_pick == "Grapple"
		and _picked(builder) == "Grapple" and clean_load and dirty_edit and not builder.is_dirty(),
		"%s %s %s %s %s %s" % [saved_pick, loaded_pick, _picked(builder), clean_load, dirty_edit, builder.is_dirty()])
	var edited: PackedStringArray = _lines(SCRATCH)
	var row: String = ""
	for line: String in edited:
		if line.begins_with("Grapple\t"):
			row = line
	TestFixtures.check(res, "save_replaces", loaded and replaced and edited.size() == after.size()
		and row.ends_with("\tEdited note.") and ActionBuilderData.library_row("Grapple")["Notes"] == "Edited note.",
		"%s %s %d [%s]" % [loaded, replaced, edited.size(), row])
	builder.reset()
	(builder.field("name") as LineEdit).text = "grapple"
	var refused: bool = builder._on_confirm()
	TestFixtures.check(res, "save_refuses_taken", not refused and _lines(SCRATCH).size() == edited.size()
		and builder.status_text() == "Action grapple already exists in Actions.tsv", builder.status_text())
	var keyed: String = ActionRowWriter.save(SCRATCH, {"Action": "monster_attack"}, "")
	TestFixtures.check(res, "save_refuses_taken_key", keyed != "" and _lines(SCRATCH).size() == edited.size(), keyed)
	(builder.field("notes") as LineEdit).text = "Unsaved."
	builder.request_discard(builder.reset)
	var discarded: bool = (builder.field("notes") as LineEdit).text == "" and not builder.is_dirty()
	builder.choose_discard("keep")
	TestFixtures.check(res, "discard_off_screen", discarded and builder.editing_name() == "", builder.editing_name())
	_case_save_failures(res, builder)
	ActionBuilderData.reset_paths()


#A sheet with no Action column and a missing sheet both refuse the save with the reason in the status line.
static func _case_save_failures(res: Dictionary, builder: ActionBuilder) -> void:
	var no_key: String = SCRATCH.get_base_dir().path_join("NoKey.tsv")
	var missing: String = SCRATCH.get_base_dir().path_join("Missing.tsv")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(missing))
	var stored: bool = SheetFixtures.store_bytes(no_key, "Name\tKind\n".to_utf8_buffer())
	builder.reset()
	(builder.field("name") as LineEdit).text = "Fresh Name"
	ActionBuilderData.actions_path = no_key
	var keyless: bool = builder._on_confirm()
	var keyless_status: String = builder.status_text()
	ActionBuilderData.actions_path = missing
	var absent: bool = builder._on_confirm()
	var absent_status: String = builder.status_text()
	TestFixtures.check(res, "save_refuses_bad_sheet", stored and not keyless and not absent
		and keyless_status == "NoKey.tsv has no Action column" and absent_status.begins_with("cannot read "),
		"%s | %s" % [keyless_status, absent_status])


static func _picked(builder: ActionBuilder) -> String:
	var picked: PackedInt32Array = builder.library().get_selected_items()
	return builder.library().get_item_text(picked[0]) if picked.size() == 1 else ""


static func _lines(file_path: String) -> PackedStringArray:
	var text: String = FileAccess.get_file_as_bytes(file_path).get_string_from_utf8().replace("\r", "")
	return text.trim_suffix("\n").split("\n")


static func _base_row() -> Dictionary:
	return {"Action": NEW_NAME, "Kind": "effect", "Cost": "ap:2", "Target": "enemy:1|reach:1",
		"Roll": "check:vigor:defend", "Damage": "dmg:1:Strike"}


#A Sets cell naming only the monster set hides Cost AP and its mode and writes ap:1 whatever the AP edit holds.
static func _case_monster_cost(res: Dictionary, builder: ActionBuilder) -> void:
	builder.load_row(_base_row())
	var shown: bool = builder.field("ap").visible and builder.field("ap_mode").visible
	(builder.field("sets") as LineEdit).text = "monster"
	builder._on_sets_changed("monster")
	var hidden: bool = not builder.field("ap").visible and not builder.field("ap_mode").visible
	var cell: String = String(builder.built_cells()["Cost"])
	TestFixtures.check(res, "monster_set_hides_ap", shown and hidden and builder.is_monster() and cell == "ap:1"
		and (builder.help_line("cost").get_parent() as Control).visible and builder.field("mp").visible,
		"%s %s %s" % [shown, hidden, cell])


#The MP edit loads from mp:<n> and writes it back after EP.
static func _case_mp_field(res: Dictionary, builder: ActionBuilder) -> void:
	var row: Dictionary = _base_row()
	row["Cost"] = "ap:2|ep:1|mp:3"
	builder.load_row(row)
	var loaded: String = (builder.field("mp") as LineEdit).text
	var cell: String = String(builder.built_cells()["Cost"])
	(builder.field("mp") as LineEdit).text = "x"
	var bad: String = builder.check_error()
	TestFixtures.check(res, "mp_field_round_trip", loaded == "3" and cell == "ap:2|ep:1|mp:3"
		and bad == "Cost MP 'x' is not a whole number", "%s %s [%s]" % [loaded, cell, bad])


#Add appends key:yes|no to the Require cell, keeps the other keys and replaces an earlier token for the same key.
static func _case_require_picker(res: Dictionary, builder: ActionBuilder) -> void:
	var row: Dictionary = _base_row()
	row["Require"] = "enemy_adjacent:no"
	builder.load_row(row)
	(builder.field("require_key") as ToolOptionDropdown).select(&"holds_grapple", false)
	(builder.field("require_value") as ToolOptionDropdown).select(&"yes", false)
	builder.add_require()
	var first: String = (builder.field("require") as LineEdit).text
	(builder.field("require_value") as ToolOptionDropdown).select(&"no", false)
	builder.add_require()
	var second: String = String(builder.built_cells()["Require"])
	var parsed: Dictionary = ActionTokens.parse_require(second)
	TestFixtures.check(res, "require_picker_appends", first == "enemy_adjacent:no|holds_grapple:yes"
		and second == "enemy_adjacent:no|holds_grapple:no" and parsed["errors"].is_empty()
		and ActionBuilderData.REQUIRE_KEYS.has("holds_grapple"), "%s / %s" % [first, second])


#Picking a formula word writes it into the Roll cell; every stat key is offered beside the accuracy words.
static func _case_formula_picker(res: Dictionary, builder: ActionBuilder) -> void:
	builder.load_row(_base_row())
	builder.pick_formula(&"melee_accuracy")
	var cell: String = String(builder.built_cells()["Roll"])
	var options: Array[String] = ActionBuilderData.formula_options()
	var stats_listed: bool = true
	for stat_def: Dictionary in DataManager.stat_definitions:
		var key: String = str(stat_def.get("var_name", ""))
		if key != "" and not options.has(key):
			stats_listed = false
	TestFixtures.check(res, "formula_picker_writes", cell == "check:vigor:melee_accuracy" and stats_listed
		and options.has("ranged_accuracy") and options.has("defend"), cell)


#The Held only check writes held:yes into the Target cell and loads back from it.
static func _case_held_check(res: Dictionary, builder: ActionBuilder) -> void:
	builder.load_row(_base_row())
	var off: bool = not (builder.field("held") as ToolFilterCheckRow).button_pressed
	(builder.field("held") as ToolFilterCheckRow).button_pressed = true
	var cell: String = String(builder.built_cells()["Target"])
	var row: Dictionary = _base_row()
	row["Target"] = cell
	builder.load_row(row)
	TestFixtures.check(res, "held_check_writes_token", off and cell == "enemy:1|reach:1|held:yes"
		and (builder.field("held") as ToolFilterCheckRow).button_pressed, cell)


#Every facet class has a help sentence, and picking one in a Facet entry shows it.
static func _case_facet_help(res: Dictionary, builder: ActionBuilder) -> void:
	var missing: Array[String] = []
	for cls: String in FacetFactory.class_names():
		if String(ActionBuilderData.FACET_HELP.get(cls, "")) == "":
			missing.append(cls)
	builder.load_row(_base_row())
	var entry: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.FACET)
	var shown: String = ""
	if entry != null:
		entry.pick_facet(&"TargetLacksState")
		shown = entry.facet_help_text()
	TestFixtures.check(res, "facet_help_shown", missing.is_empty() and shown != ""
		and shown == ActionBuilderData.facet_help("TargetLacksState"), "missing %s; shown [%s]" % [missing, shown])


#A row with Damage and Inflict Grappled on a failed check writes both cells back unchanged.
static func _case_inflict_on_fail(res: Dictionary, builder: ActionBuilder) -> void:
	var row: Dictionary = _base_row()
	row["Damage"] = "dmg:1d6+VGR:Strike"
	row["Inflict"] = "inflict:Grappled:on:fail"
	builder.load_row(row)
	var cells: Dictionary = builder.built_cells()
	TestFixtures.check(res, "inflict_grappled_on_fail", cells["Damage"] == row["Damage"]
		and cells["Inflict"] == row["Inflict"] and builder.check_error() == "",
		"%s %s [%s]" % [cells["Damage"], cells["Inflict"], builder.check_error()])


#Loads the base row with one cell replaced; "" when that cell writes back unchanged and the row checks clean.
static func _trip(builder: ActionBuilder, column: String, text: String) -> String:
	var row: Dictionary = _base_row()
	row[column] = text
	builder.load_row(row)
	var got: String = String(builder.built_cells()[column])
	var problem: String = builder.check_error()
	return "" if got == text and problem == "" else "%s -> %s [%s]" % [text, got, problem]


#Each flag alone survives a load and a rewrite; all five together come back in FLAGS order.
static func _case_flags_round_trip(res: Dictionary, builder: ActionBuilder) -> void:
	for flag: String in ActionTokens.FLAGS:
		var row: Dictionary = _base_row()
		row["Flags"] = flag
		builder.load_row(row)
		var got: String = String(builder.built_cells()["Flags"])
		TestFixtures.check(res, "flag_round_trip_" + flag, got == flag
			and (builder.field(flag) as ToolFilterCheckRow).button_pressed, got)
	var reversed: Array[String] = ActionTokens.FLAGS.duplicate()
	reversed.reverse()
	var row: Dictionary = _base_row()
	row["Flags"] = "|".join(reversed)
	builder.load_row(row)
	var all: String = String(builder.built_cells()["Flags"])
	TestFixtures.check(res, "flags_all_in_order", all == "|".join(ActionTokens.FLAGS), all)


#A flag with no FLAG_LABELS entry shows its token; every Options check carries its flag's caption.
static func _case_flag_without_label(res: Dictionary, builder: ActionBuilder) -> void:
	var wrong: Array[String] = []
	for flag: String in ActionTokens.FLAGS:
		var shown: String = (builder.field(flag) as ToolFilterCheckRow).label
		if shown != ActionBuilder.flag_label(flag) or shown == "":
			wrong.append("%s=%s" % [flag, shown])
	TestFixtures.check(res, "flag_without_label", ActionBuilder.flag_label("unlisted_flag") == "unlisted_flag"
		and wrong.is_empty(), ", ".join(wrong))


#Every shape unbanded, a size-banded pair with an open top and a level-banded pair with Through cover.
static func _case_area_bands_round_trip(res: Dictionary, builder: ActionBuilder) -> void:
	var cells: Array[String] = ["point|range:10|area:sphere:3", "self|area:cone:6|area_from:self",
		"point|range:10|area:rect:2x4", "point|range:10|area:square:3", "point|range:10|area:cube:2",
		"self|area:cone:3:size:0:5|area:cone:6:size:6|area_from:self",
		"point|range:10|area:sphere:2:level:0:4|area:sphere:4:level:5|area_through:yes"]
	for cell: String in cells:
		var problem: String = _trip(builder, "Target", cell)
		TestFixtures.check(res, "area_round_trip " + cell, problem == "" and builder.entries(ActionBuilderEntry.AREA).size()
			== cell.count("area:"), problem)


#Field messages of an Area entry, then a band overlap passed up from the sheet parser.
static func _case_area_field_errors(res: Dictionary, builder: ActionBuilder) -> void:
	builder.load_row(_base_row())
	var area: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.AREA)
	TestFixtures.check(res, "area_blank_dims", builder.check_error() == "Area 1: Diameter must be a number above 0",
		builder.check_error())
	area.dropdown("shape").select(&"rect", true)
	area.edit("dims").text = "2by3"
	TestFixtures.check(res, "area_bad_rect", builder.check_error() == "Area 1: A x B must look like 1x2"
		and area.caption_label("dims").text == "A x B", builder.check_error())
	area.edit("dims").text = "2x3"
	area.dropdown("band").select(&"size", true)
	area.edit("lo").text = "x"
	TestFixtures.check(res, "area_from_not_number", builder.check_error() == "Area 1: From must be a whole number",
		builder.check_error())
	area.edit("lo").text = "5"
	area.edit("hi").text = "2"
	TestFixtures.check(res, "area_to_below_from", builder.check_error() == "Area 1: To is below From",
		builder.check_error())
	area.edit("hi").text = ""
	var second: ActionBuilderEntry = builder.add_entry(ActionBuilderEntry.AREA)
	second.dropdown("shape").select(&"rect", true)
	second.edit("dims").text = "1x2"
	second.dropdown("band").select(&"size", true)
	second.edit("lo").text = "3"
	second.edit("hi").text = "6"
	TestFixtures.check(res, "area_overlap_from_parser", builder.check_error().contains("bands overlap"),
		builder.check_error())


static func _case_min_range(res: Dictionary, builder: ActionBuilder) -> void:
	var problem: String = _trip(builder, "Target", "enemy:1|range:6|min_range:2")
	TestFixtures.check(res, "min_range_round_trip", problem == ""
		and (builder.field("min_range") as LineEdit).text == "2", problem)
	builder.load_row(_base_row())
	var blank: String = String(builder.built_cells()["Target"])
	TestFixtures.check(res, "min_range_blank", blank == "enemy:1|reach:1"
		and (builder.field("min_range") as LineEdit).text == "", blank)
	(builder.field("min_range") as LineEdit).text = "0"
	TestFixtures.check(res, "min_range_zero_refused", builder.check_error() == "Min range must be a whole number above 0",
		builder.check_error())
	problem = _trip(builder, "Target", "enemy:1|range:pace:2")
	TestFixtures.check(res, "range_pace_round_trip", problem == ""
		and (builder.field("range") as LineEdit).text == "pace:2", problem)


#natural and natural:ranged round trip; natural hides the formula and stat controls and shows Ranged.
static func _case_natural_roll(res: Dictionary, builder: ActionBuilder) -> void:
	var problem: String = _trip(builder, "Roll", "natural")
	TestFixtures.check(res, "natural_round_trip", problem == ""
		and not (builder.field("ranged") as ToolFilterCheckRow).button_pressed, problem)
	problem = _trip(builder, "Roll", "natural:ranged")
	TestFixtures.check(res, "natural_ranged_round_trip", problem == ""
		and (builder.field("ranged") as ToolFilterCheckRow).button_pressed, problem)
	var hidden: bool = not builder.field("formula").visible and builder.field("ranged").visible \
		and not builder._attribute_box.visible and not builder.field("formula_word").get_parent().visible
	(builder.field("roll") as ToolOptionDropdown).select(&"check", true)
	var shown: bool = builder.field("formula").visible and not builder.field("ranged").visible \
		and builder._attribute_box.visible and builder.field("formula_word").get_parent().visible
	TestFixtures.check(res, "natural_hides_skill_controls", hidden and shown, "hidden %s shown %s" % [hidden, shown])


static func _case_trade_and_push(res: Dictionary, builder: ActionBuilder) -> void:
	for cell: String in ["inflict:Grappled:on:trade", "push:2", "push:size_diff", "push:size_diff:on:trade"]:
		var problem: String = _trip(builder, "Inflict", cell)
		TestFixtures.check(res, "rider_round_trip " + cell, problem == "", problem)
	_trip(builder, "Inflict", "push:2")
	var push: ActionBuilderEntry = builder.entries(ActionBuilderEntry.PUSH)[0]
	push.edit("paces").text = "0"
	TestFixtures.check(res, "push_paces_zero_refused", builder.check_error() == "Push 1: Paces must be a whole number above 0",
		builder.check_error())
	var shown: bool = push.edit("paces").visible
	push.dropdown("distance").select(&"size_diff", true)
	var cell: String = String(builder.built_cells()["Inflict"])
	TestFixtures.check(res, "push_paces_hidden_for_size", shown and not push.edit("paces").visible
		and not push.caption_label("paces").visible and cell == "push:size_diff", cell)


static func _case_zone_entries(res: Dictionary, builder: ActionBuilder) -> void:
	for cell: String in ["zone:noxious:3:turn_start", "zone:dark:4:turn_end", "zone:noxious:3:minutes:1",
			"zone:noxious:2:turn_end:level:0:4", "zone:noxious:4:turn_end:level:5"]:
		var problem: String = _trip(builder, "Inflict", cell)
		var zone: ActionBuilderEntry = builder.entries(ActionBuilderEntry.ZONE)[0] if problem == "" else null
		var minutes_shown: bool = zone != null and zone.edit("minutes").visible
		if zone != null and minutes_shown != cell.contains(":minutes:"):
			problem = "minutes edit shown %s" % minutes_shown
		TestFixtures.check(res, "zone_round_trip " + cell, problem == "", problem)
	_trip(builder, "Inflict", "zone:noxious:3:minutes:1")
	builder.entries(ActionBuilderEntry.ZONE)[0].edit("minutes").text = "0"
	TestFixtures.check(res, "zone_minutes_zero_refused",
		builder.check_error() == "Zone 1: Minutes must be a whole number above 0", builder.check_error())


#Kind multi hides the Roll lines and the effect sections and writes their cells blank; switching back restores the entries.
static func _case_multi_form(res: Dictionary, builder: ActionBuilder) -> void:
	var multi_row: Dictionary = {"Action": NEW_NAME, "Kind": "multi", "Cost": "ap:2", "Target": "enemy:1|seen|reach:1"}
	var problem: String = _same_row(builder, multi_row)
	TestFixtures.check(res, "multi_row_round_trip", problem == "", problem)
	var row: Dictionary = _base_row()
	row["Inflict"] = "inflict:Prone:default"
	row["Remove"] = "remove:Burning"
	builder.load_row(row)
	var before: Dictionary = builder.built_cells()
	var shown: bool = _multi_parts_shown(builder) == "all"
	(builder.field("kind") as ToolOptionDropdown).select(&"multi", true)
	var hidden: String = _multi_parts_shown(builder)
	TestFixtures.check(res, "multi_hides_roll_and_sections", shown and hidden == "none" and builder.is_multi(), hidden)
	var cells: Dictionary = builder.built_cells()
	var blank: bool = ["Roll", "Damage", "Inflict", "Remove"].all(func(c: String) -> bool: return String(cells[c]) == "")
	TestFixtures.check(res, "multi_cells_blank", blank and cells["Target"] == before["Target"]
		and cells["Cost"] == before["Cost"] and builder.check_error() == "", "%s [%s]" % [cells, builder.check_error()])
	(builder.field("kind") as ToolOptionDropdown).select(&"effect", true)
	var after: Dictionary = builder.built_cells()
	TestFixtures.check(res, "multi_switch_back_restores", after == before and _multi_parts_shown(builder) == "all"
		and builder.entries(ActionBuilderEntry.DAMAGE).size() == 1, str(after))


#"all" when every roll line and hidden section shows, "none" when none does, else the shown parts.
static func _multi_parts_shown(builder: ActionBuilder) -> String:
	var parts: Array[Control] = []
	parts.append_array(builder._roll_parts)
	for kind: String in ActionBuilder.MULTI_HIDDEN:
		for control: Control in builder._section_parts[kind]:
			parts.append(control)
	parts.append(builder._attribute_box)
	var shown: Array[String] = []
	for control: Control in parts:
		if control.visible:
			shown.append(String(control.name))
	if shown.size() == parts.size():
		return "all"
	return "none" if shown.is_empty() else ", ".join(shown)


#Loads a full row; "" when every column writes back unchanged and the row checks clean.
static func _same_row(builder: ActionBuilder, row: Dictionary) -> String:
	builder.load_row(row)
	var cells: Dictionary = builder.built_cells()
	var off: Array[String] = []
	for column: String in ActionSheet.COLUMNS:
		var want: String = String(row.get(column, ""))
		if column == "Enabled" and want == "":
			want = "TRUE"
		if String(cells[column]) != want:
			off.append("%s [%s] -> [%s]" % [column, want, cells[column]])
	if builder.check_error() != "":
		off.append(builder.check_error())
	return "; ".join(off)


#The damage type list offers weapon, elemental and esoteric first, and each loads and writes back unchanged.
static func _case_damage_words(res: Dictionary, builder: ActionBuilder) -> void:
	builder.load_row(_base_row())
	var keys: Array[String] = []
	for option: Dictionary in builder.entries(ActionBuilderEntry.DAMAGE)[0].dropdown("type").options:
		keys.append(String(option["key"]))
	TestFixtures.check(res, "damage_words_offered", keys.slice(0, 3) == ["weapon", "elemental", "esoteric"], str(keys))
	for cell: String in ["dmg:weapon:weapon", "dmg:2d6+LVL/4:elemental", "dmg:1d8:esoteric"]:
		var row: Dictionary = _base_row()
		row["Damage"] = cell
		builder.load_row(row)
		var got: String = String(builder.built_cells()["Damage"])
		TestFixtures.check(res, "damage_word_round_trip " + cell, got == cell, got)


#The Creature actions check lists only natural and multi rows of the library and clears back to every row.
static func _case_creature_actions_filter(res: Dictionary, builder: ActionBuilder) -> void:
	var scratch: String = SCRATCH.get_base_dir().path_join("CreatureFilter.tsv")
	var rows: Array = [["Test Gnash", "effect", "natural"], ["Test Spit", "effect", "natural:ranged"],
		["Test Flurry", "multi", ""], ["Test Charge", "effect", "auto"], ["Test Cloud", "effect", "check:vigor:15"]]
	var lines: Array[String] = ["\t".join(ActionSheet.COLUMNS)]
	for cells: Array in rows:
		var line: Array[String] = []
		for column: String in ActionSheet.COLUMNS:
			line.append({"Action": cells[0], "Kind": cells[1], "Roll": cells[2]}.get(column, ""))
		lines.append("\t".join(line))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scratch.get_base_dir()))
	if not SheetFixtures.store_bytes(scratch, ("\n".join(lines) + "\n").to_utf8_buffer()):
		TestFixtures.check(res, "creature_filter_setup", false, scratch)
		return
	var kept_path: String = ActionBuilderData.actions_path
	ActionBuilderData.actions_path = scratch
	var check_row: ToolFilterCheckRow = builder.field("creature_only") as ToolFilterCheckRow
	check_row.button_pressed = true
	var listed: Array[String] = _library_names(builder)
	TestFixtures.check(res, "creature_filter_lists_natural_and_multi",
		listed == ["Test Gnash", "Test Spit", "Test Flurry"], str(listed))
	check_row.button_pressed = false
	listed = _library_names(builder)
	TestFixtures.check(res, "creature_filter_cleared_lists_all", listed.size() == rows.size()
		and listed.has("Test Charge") and listed.has("Test Cloud"), str(listed))
	ActionBuilderData.actions_path = kept_path
	builder.refresh_library()


#Every creature fixture row loads and writes back cell for cell.
static func _case_creature_rows_round_trip(res: Dictionary, builder: ActionBuilder) -> void:
	var rows: Array[Dictionary] = BuilderFixtures.creature_action_table()["rows"]
	TestFixtures.check(res, "creature_rows_listed", rows.size() == CREATURE_ROW_COUNT, str(rows.size()))
	for raw: Dictionary in rows:
		builder.load_row(raw)
		var cells: Dictionary = builder.built_cells()
		var off: Array[String] = []
		for column: String in ActionSheet.COLUMNS:
			var want: String = String(raw.get(column, "")).strip_edges()
			if String(cells[column]) != want:
				off.append("%s [%s] -> [%s]" % [column, want, cells[column]])
		TestFixtures.check(res, "creature_row_round_trip " + String(raw["Action"]), off.is_empty(), "; ".join(off))


#The builder status names the first error the sheet loader gives each fixture row and each broken variant, and none
#when the loader takes the row.
static func _case_creature_row_sheet_errors(res: Dictionary, builder: ActionBuilder) -> void:
	var table: Dictionary = BuilderFixtures.creature_action_table()
	var header: Array[String] = table["header"]
	var source: String = BuilderFixtures.CREATURE_ACTIONS_TSV.get_file()
	var broken_seen: int = 0
	for raw: Dictionary in table["rows"]:
		var cases: Array[Array] = [["creature_sheet_status " + String(raw["Action"]), raw, false]]
		for broken: Array in BROKEN_CELLS.get(String(raw["Action"]), []):
			var variant: Dictionary = raw.duplicate()
			variant[broken[0]] = broken[1]
			cases.append(["creature_sheet_error %s %s %s" % [raw["Action"], broken[0], broken[1]], variant, true])
		for one: Array in cases:
			var row: Dictionary = one[1]
			var rows: Array[Dictionary] = [row]
			ActionSheet.load_rows(header, rows, source, false)
			var loader: Array[String] = ActionSheet.errors()
			var prefix: String = "%s row %d %s " % [source, int(row.get("_row", 0)), String(row["Action"])]
			var want: String = "" if loader.is_empty() else "Sheet row: " + loader[0].trim_prefix(prefix)
			builder.load_row(row)
			var got: String = builder.status_text()
			if bool(one[2]):
				broken_seen += 1
			TestFixtures.check(res, String(one[0]), got == want and (not bool(one[2]) or not loader.is_empty()),
				"loader [%s] builder [%s]" % [want, got])
	ActionSheet.reset()
	TestFixtures.check(res, "creature_broken_variants", broken_seen == 6, str(broken_seen))


static func _library_names(builder: ActionBuilder) -> Array[String]:
	var out: Array[String] = []
	for i: int in range(builder.library().item_count):
		out.append(builder.library().get_item_text(i))
	return out
