@tool
class_name ActionBuilder extends BuilderModal

#Edits one Actions.tsv row: the row cells and the area entries sit left, the library and the damage, inflict, push,
#zone, remove and Decide entries right. Cells are written through ActionTokenWriter, checked through ActionSheet.parse_row and saved by ActionRowWriter.
#The attribute rows are the roll stats; circumstances are not gated by them, as a row may list circumstances alone.

signal action_saved(action_name: String)

const SCENE_PATH: String = "res://Scenes/Tools/ActionBuilder.tscn"
const RULE_KIND: String = "rule"
const NO_TARGET: String = "none"
const MODE_PREFIX: String = "mode:"
const PICK_COUNTED: Array[String] = ["enemy", "ally", "creature"]
const ROLL_MODES: Array[String] = ["weapon", "auto", "natural", "check", "vs"]
const NATURAL: String = "natural"
const MULTI: String = "multi"
#Entry kinds a multi row hides and writes blank; its components are found by rule.
const MULTI_HIDDEN: Array[String] = [ActionBuilderEntry.DAMAGE, ActionBuilderEntry.INFLICT, ActionBuilderEntry.PUSH,
	ActionBuilderEntry.ZONE, ActionBuilderEntry.REMOVE]
#Check caption per Flags token; a flag with no entry shows its token text.
const FLAG_LABELS: Dictionary = {"draw_from_inventory": "Draw from inventory", "dive": "Dive", "charge": "Charge",
	"shapeshift": "Shapeshift", "once_per_respite": "Once per respite"}
const LIBRARY_HEIGHT: float = 150.0
const ADD_SIZE: Vector2 = Vector2(130.0, 30.0)
const CHECK_SIZE: Vector2 = Vector2(150.0, 20.0)
const SHORT_WIDTH: float = 60.0
const PICK_WIDTH: float = 150.0
const REMOVE_QUESTION: String = "Remove this %s entry?"
const REMOVE_ACTIONS: Array[Array] = [["Cancel", "cancel"], ["Remove", "remove"]]
const DISCARD_QUESTION: String = "Discard the unsaved changes to this action?"
const DISCARD_ACTIONS: Array[Array] = [["Keep", "keep"], ["Discard", "discard"]]
const COST_CAPTION: String = "Cost AP"
const MONSTER_COST_CAPTION: String = "Cost"
const KEY_WIDTH: float = 210.0
const YES_NO: Array[String] = ["yes", "no"]
#Tooltip per row caption and per inline caption.
const TIPS: Dictionary = {
	"Action": "The row key and the name the library lists; it must be unique in the sheet.",
	"Engine Name": "The action name the engine runs; blank uses the Action name.",
	"Sets": "Comma list of set ids the row joins; a blank cell joins no set.",
	"Kind": "How the engine runs the row; effect runs the Target, Roll, Damage, Inflict and Remove cells.",
	"Class": "The ActionData subclass the row builds; blank builds a plain action.",
	"Options": "Disabled rows never run; each other check sets one Flags token of the row.",
	"Priority": "Lower runs first when several rows pass; blank is 99.",
	"Threshold": "The Decide score the row must reach, 0 to 1; blank is 0.5.",
	COST_CAPTION: "AP the row spends on its turn; a reactive row pays only its EP and MP.",
	MONSTER_COST_CAPTION: "Rows in the monster set always cost a fixed 1 AP plus their EP and MP.",
	"EP": "Endurance points the row spends; excess EP goes first; EP and MP are paid together or not at all.",
	"MP": "Magic points the row spends; excess MP goes first; EP and MP are paid together or not at all.",
	"React To": "The trigger that runs the row out of turn; blank runs it on the actor's own turn.",
	"Require": "Snapshot keys that must read yes or no before the row is considered.",
	"Target": "What the row picks: an engine mode, the actor, a point or up to Count creatures.",
	"Count": "How many creatures the pick may name; blank is 1.",
	"Range": "The farthest a picked creature or point may be, in paces, or pace:n for n times the user's Pace; blank is no limit.",
	"Min": "The nearest a picked creature or point may be, in paces; blank is no minimum.",
	"Reach": "Melee reach in paces, or weapon for the weapon's reach; it replaces Range.",
	"Area": "From self centers the areas on the actor; Through cover lets them reach past full cover.",
	"Roll": "How the row rolls: weapon attack, auto success, natural body attack, a check of stats, or vs an opposed roll.",
	"Formula": "The check formula: a number, melee_accuracy, ranged_accuracy, defend or a stat key.",
	"Roll stats": "Stats a check or vs roll uses.",
	"Defense": "Defenses the target may use against the damage.",
	"Avoid": "The stat each creature in an area rolls to cut the damage.",
	"Notes": "Free text kept in the sheet; the loader ignores it.",
}
#Help lines shown under a row, keyed by the field the line explains.
const HELP_LINES: Dictionary = {
	"priority": "Priority: lower runs first when several rows pass; blank is 99.",
	"threshold": "Threshold: the Decide score the row must reach, 0 to 1; blank is 0.5.",
	"cost": "Rows only in the monster set always cost a fixed 1 AP.",
	"react": "React To runs the row out of turn when its trigger fires; blank runs it on its own turn.",
	"require": "Snapshot keys that must read yes or no before the row is considered.",
	"roll": "Attack uses the weapon, auto counts 1 success, natural attacks with the body, check rolls the stats, vs makes the target roll too.",
	"target": "An engine mode, the actor, a point or up to Count creatures; Held only names grappled foes.",
	"range": "Range caps the distance in paces; Min keeps targets at least that far; Reach is melee reach and replaces Range.",
	"area": "Each Area entry is one shape; banded entries pick the one whose size or level band holds the user.",
	"defense": "Defenses the target may use against the damage; Avoid rolls a stat to cut area damage.",
	"decide": "Each facet scores 0 to 1; a required one at 0 vetoes and the weighted mean must reach the Threshold.",
}

var _fields: Dictionary = {}
var _library: ItemList = null
var _sections: Dictionary = {}
var _entries: Array[ActionBuilderEntry] = []
var _remove_dialog: AcceptDialog = null
var _discard_dialog: AcceptDialog = null
var _pending: ActionBuilderEntry = null
var _pending_discard: Callable = Callable()
var _saved_cells: Dictionary = {}
var _damage_types: Array[String] = []
var _extra_box: HFlowContainer = null
var _extra_stats: Array[String] = []
var _loaded_stats: Array[String] = []
var _loaded_circ: Array[String] = []
var _kept_circ: Array[String] = []
var _help: Dictionary = {}
var _cost_label: Label = null
var _formula_caption: Label = null
var _formula_row: HBoxContainer = null
var _roll_parts: Array[Control] = []
var _section_parts: Dictionary = {}


#The Options check caption of one Flags token.
static func flag_label(flag: String) -> String:
	return String(FLAG_LABELS.get(flag, flag))


#Damage type names the damage entries offer after weapon and the elemental and esoteric series words.
func set_damage_types(names: Array[String]) -> void:
	_damage_types.assign(names)


#Reads the damage types, circumstances and library from the sheets; entries made before keep their damage types.
func load_sheets() -> void:
	set_damage_types(ContractBuilderData.damage_types())
	set_circumstances(ContractBuilderData.circumstance_rows())
	refresh_library()


#Lists the library sheet's actions and takes their names as the names a new action may not use.
func refresh_library() -> void:
	_ensure_form()
	var names: Array[String] = ActionBuilderData.action_names()
	var listed: Array[String] = ActionBuilderData.creature_action_names() if _check("creature_only").button_pressed else names
	_library.clear()
	for action_name: String in listed:
		_library.add_item(action_name)
	set_taken_names(names)


#A blank new action: kind special, enabled, defense defend and dodge, allies hit, no entries.
func reset() -> void:
	_ensure_form()
	var was_loading: bool = _loading
	_loading = true
	_editing = ""
	for field: String in _fields:
		var control: Control = _fields[field]
		if control is LineEdit:
			(control as LineEdit).text = ""
	_drop("kind").select(&"special", false)
	_drop("class").select(&"", false)
	_drop("ap_mode").select(&"fixed", false)
	_drop("require_key").select(&"", false)
	_drop("require_value").select(&"yes", false)
	_drop("formula_word").select(&"", false)
	_drop("react").select(&"", false)
	_drop("target").select(StringName(NO_TARGET), false)
	_drop("roll").select(&"", false)
	_drop("avoid").select(&"", false)
	for check_name: String in ["enabled", "defend", "dodge", "allies_hit"]:
		_set_check_silent(_check(check_name), true)
	var cleared: Array[String] = ["seen", "held", "from_self", "through", "ranged"]
	cleared.append_array(ActionTokens.FLAGS)
	for check_name: String in cleared:
		_set_check_silent(_check(check_name), false)
	for row: ToolFilterCheckRow in _attribute_rows:
		_set_check_silent(row, false)
	circumstance_list.clear()
	for entry: ActionBuilderEntry in _entries.duplicate():
		_drop_entry(entry)
	_extra_stats.clear()
	_loaded_stats.clear()
	_loaded_circ.clear()
	_kept_circ.clear()
	_show_extras()
	_show_kind()
	_show_cost()
	_show_require_help()
	_library.deselect_all()
	_set_status("")
	_loading = was_loading
	_saved_cells = built_cells()


#Prefills from one row, column name to cell text, through the ActionTokens parsers; the first sheet error shows.
func load_row(raw: Dictionary) -> void:
	reset()
	var was_loading: bool = _loading
	_loading = true
	_editing = String(raw.get("Action", "")).strip_edges()
	for pair: Array in [["name", "Action"], ["engine", "Engine Name"], ["sets", "Sets"], ["priority", "Priority"],
			["threshold", "Threshold"], ["require", "Require"], ["notes", "Notes"]]:
		_edit(pair[0]).text = String(raw.get(pair[1], "")).strip_edges()
	_drop("kind").select(StringName(ActionTokens.parse_kind(String(raw.get("Kind", "")))["value"]), false)
	_drop("class").select(StringName(String(raw.get("Class", "")).strip_edges()), false)
	_set_check_silent(_check("enabled"), bool(ActionTokens.parse_enabled(String(raw.get("Enabled", "")))["value"]))
	var flags: Dictionary = ActionTokens.parse_flags(String(raw.get("Flags", "")))
	for flag: String in ActionTokens.FLAGS:
		_set_check_silent(_check(flag), bool(flags[flag]))
	var cost: Dictionary = ActionTokens.parse_cost(String(raw.get("Cost", "")))
	_edit("ap").text = str(cost["ap_cost"]) if int(cost["ap_cost"]) != 0 else ""
	_edit("ep").text = str(cost["ep_cost"]) if int(cost["ep_cost"]) != 0 else ""
	_edit("mp").text = str(cost["mp_cost"]) if int(cost["mp_cost"]) != 0 else ""
	_drop("ap_mode").select(StringName(cost["ap_cost_mode"]), false)
	_drop("react").select(StringName(ActionTokens.parse_react(String(raw.get("React To", "")))["trigger"]), false)
	_load_target(ActionTokens.parse_target(String(raw.get("Target", ""))))
	_load_roll(ActionTokens.parse_roll(String(raw.get("Roll", ""))))
	for packet: Dictionary in ActionTokens.parse_damage(String(raw.get("Damage", "")))["packets"]:
		add_entry(ActionBuilderEntry.DAMAGE).load_spec(packet)
	var riders: Dictionary = ActionTokens.parse_inflict(String(raw.get("Inflict", "")))
	for pair: Array in [["inflicts", ActionBuilderEntry.INFLICT], ["pushes", ActionBuilderEntry.PUSH],
			["zones", ActionBuilderEntry.ZONE]]:
		for spec: Dictionary in riders[pair[0]]:
			add_entry(String(pair[1])).load_spec(spec)
	for remove: Dictionary in ActionTokens.parse_remove(String(raw.get("Remove", "")))["removes"]:
		add_entry(ActionBuilderEntry.REMOVE).load_spec(remove)
	for facet: Dictionary in ActionTokens.parse_facets(String(raw.get("Decide", "")))["facets"]:
		add_entry(ActionBuilderEntry.FACET).load_spec(facet)
	_show_kind()
	_show_cost()
	var errors: Array = ActionSheet.parse_row(raw)["errors"]
	_set_status("" if errors.is_empty() else "Sheet row: " + String(errors[0]))
	_loading = was_loading
	_saved_cells = built_cells()
	_select_library(_editing)


#Loads the library row named action_name; false when the library has none.
func load_action(action_name: String) -> bool:
	var raw: Dictionary = ActionBuilderData.library_row(action_name)
	if raw.is_empty():
		return false
	load_row(raw)
	return true


#The first failing rule, or "" when the row can be saved.
func check_error() -> String:
	var action_name: String = _edit("name").text.strip_edges()
	if action_name == "":
		return "Action is empty"
	var bad_name: String = TsvRowWriter.check_cells([action_name], 1)
	if bad_name != "":
		return "Action " + bad_name.trim_prefix("cell 0 ")
	var key: String = ActionTokens.norm(action_name)
	if key != ActionTokens.norm(_editing) and _taken.any(func(taken: String) -> bool: return ActionTokens.norm(taken) == key):
		return "Action %s already exists in Actions.tsv" % action_name
	for pair: Array in [["ap", "Cost AP"], ["ep", "Cost EP"], ["mp", "Cost MP"]]:
		if pair[0] == "ap" and is_monster():
			continue
		var text: String = _edit(pair[0]).text.strip_edges()
		if text != "" and not text.is_valid_int():
			return "%s '%s' is not a whole number" % [pair[1], text]
	var problem: String = _target_error()
	if problem == "":
		problem = _roll_error()
	if problem != "":
		return problem
	for entry: ActionBuilderEntry in _ordered_entries():
		if is_multi() and MULTI_HIDDEN.has(entry.kind):
			continue
		problem = entry.error()
		if problem != "":
			return problem
	var cells: Dictionary = built_cells()
	for column: String in ActionSheet.COLUMNS:
		var bad: String = TsvRowWriter.check_cells([String(cells[column])], 1)
		if bad != "":
			return "%s %s" % [column, bad.trim_prefix("cell 0 ")]
	var errors: Array = ActionSheet.parse_row(cells)["errors"]
	return "" if errors.is_empty() else String(errors[0])


#Column name to cell text, in ActionSheet.COLUMNS order. Rule rows leave Enabled blank; multi rows leave Roll and the effect cells blank.
func built_cells() -> Dictionary:
	var kind: String = String(_drop("kind").selected)
	var enabled: String = "TRUE" if _check("enabled").button_pressed else "FALSE"
	var cells: Dictionary = {
		"Action": _edit("name").text.strip_edges(),
		"Engine Name": _edit("engine").text.strip_edges(),
		"Sets": _edit("sets").text.strip_edges(),
		"Enabled": "" if kind == RULE_KIND else enabled,
		"Class": String(_drop("class").selected),
		"Kind": kind,
		"Priority": _edit("priority").text.strip_edges(),
		"Cost": _cost_cell(),
		"Target": ActionTokenWriter.target_cell(target_spec()),
		"Require": _edit("require").text.strip_edges(),
		"Flags": ActionTokenWriter.flags_cell(ActionTokens.FLAGS.filter(func(f: String) -> bool:
			return _check(f).button_pressed)),
		"React To": String(_drop("react").selected),
		"Threshold": _edit("threshold").text.strip_edges(),
		"Decide": ActionTokenWriter.facets_cell(specs(ActionBuilderEntry.FACET)),
		"Roll": ActionTokenWriter.roll_cell(roll_spec()),
		"Damage": ActionTokenWriter.damage_cell(specs(ActionBuilderEntry.DAMAGE)),
		"Inflict": ActionTokenWriter.inflict_cell(specs(ActionBuilderEntry.INFLICT), specs(ActionBuilderEntry.PUSH),
			specs(ActionBuilderEntry.ZONE)),
		"Remove": ActionTokenWriter.remove_cell(specs(ActionBuilderEntry.REMOVE)),
		"Notes": _edit("notes").text.strip_edges(),
	}
	if kind == MULTI:
		for column: String in ["Roll", "Damage", "Inflict", "Remove"]:
			cells[column] = ""
	return cells


#True when the Kind dropdown holds multi.
func is_multi() -> bool:
	return String(_drop("kind").selected) == MULTI


#The form's Target in the parse_target shape.
func target_spec() -> Dictionary:
	var key: String = String(_drop("target").selected)
	var is_mode: bool = key.begins_with(MODE_PREFIX)
	var count: String = _edit("count").text.strip_edges()
	var range_text: String = ActionTokens.norm(_edit("range").text)
	var paced: bool = range_text.begins_with("pace:")
	var min_text: String = _edit("min_range").text.strip_edges()
	return {"mode": key.trim_prefix(MODE_PREFIX) if is_mode else NO_TARGET,
		"pick": "" if is_mode or key == NO_TARGET else key,
		"count": count.to_int() if count != "" else 1, "seen": _check("seen").button_pressed,
		"range": range_text.to_int() if range_text != "" and not paced else -1,
		"range_pace": range_text.trim_prefix("pace:").to_int() if paced else 0,
		"min_range": min_text.to_int() if min_text != "" else 0,
		"reach": ActionTokens.norm(_edit("reach").text),
		"areas": specs(ActionBuilderEntry.AREA), "area_through": _check("through").button_pressed,
		"area_from": "self" if _check("from_self").button_pressed else "",
		"allies_hit": _check("allies_hit").button_pressed, "held": _check("held").button_pressed}


#The form's Roll in the parse_roll shape; stats and circumstances keep their loaded order, new picks follow.
func roll_spec() -> Dictionary:
	var stats: Array[String] = []
	for i: int in range(_attribute_rows.size()):
		if _attribute_rows[i].button_pressed:
			stats.append(ActionTokens.stat_key(_attributes[i]))
	stats.append_array(_extra_stats)
	var circ: Array[String] = []
	for entry: Dictionary in circumstance_list.picked():
		circ.append(String(entry["name"]))
	circ.append_array(_kept_circ)
	var defense: Array[String] = []
	for name_on: String in ActionTokens.DEFENSES:
		if _check(name_on).button_pressed:
			defense.append(name_on)
	var mode: String = String(_drop("roll").selected)
	var out: Dictionary = {"mode": mode, "stats": _keep_order(_loaded_stats, stats),
		"formula": ActionTokens.norm(_edit("formula").text), "circ": _keep_order(_loaded_circ, circ),
		"defense": defense, "avoid": String(_drop("avoid").selected)}
	if mode == NATURAL:
		out["kind"] = "ranged" if _check("ranged").button_pressed else "melee"
		out["stats"] = []
		out["formula"] = ""
	return out


#The specs of one entry kind, in the order the entries were added.
func specs(kind: String) -> Array:
	var out: Array = []
	for entry: ActionBuilderEntry in entries(kind):
		out.append(entry.spec())
	return out


func entries(kind: String) -> Array[ActionBuilderEntry]:
	var out: Array[ActionBuilderEntry] = []
	for entry: ActionBuilderEntry in _entries:
		if entry.kind == kind:
			out.append(entry)
	return out


func add_entry(kind: String) -> ActionBuilderEntry:
	_ensure_form()
	var entry: ActionBuilderEntry = ActionBuilderEntry.make(self, kind, _damage_types)
	entry.remove_requested.connect(request_remove)
	(_sections[kind] as VBoxContainer).add_child(entry)
	_entries.append(entry)
	_on_form_changed()
	return entry


#Every removal asks first; the dialog's choice comes back through choose_remove.
func request_remove(entry: ActionBuilderEntry) -> void:
	if not _entries.has(entry):
		return
	_pending = entry
	_remove_dialog.dialog_text = REMOVE_QUESTION % String(ActionBuilderEntry.TITLES[entry.kind]).to_lower()
	if _can_popup():
		_remove_dialog.popup_centered()


func pending_remove() -> ActionBuilderEntry:
	return _pending


#"remove" drops the pending entry; any other action keeps it.
func choose_remove(action: String) -> void:
	var entry: ActionBuilderEntry = _pending
	_pending = null
	_remove_dialog.hide()
	if action == "remove" and entry != null and _entries.has(entry):
		_drop_entry(entry)
		_on_form_changed()


#True when the Sets cell names only the monster set; its rows hide the AP fields and cost a fixed 1 AP.
func is_monster() -> bool:
	return ActionTokenWriter.in_monster_set(_edit("sets").text)


#The help line shown for one field key of HELP_LINES; null for a field with none.
func help_line(field_name: String) -> Label:
	_ensure_form()
	return _help.get(field_name) as Label


#Appends the picked snapshot key with the picked yes or no to the Require cell; one token per key.
func add_require() -> void:
	var key: String = String(_drop("require_key").selected)
	if key == "":
		return
	var value: bool = _drop("require_value").selected == &"yes"
	_edit("require").text = ActionBuilderData.require_with(_edit("require").text, key, value)
	_on_form_changed()


#Writes the picked formula word into the Formula cell.
func pick_formula(word: StringName) -> void:
	if word == &"":
		return
	_edit("formula").text = String(word)
	_edit("formula_n").text = ""
	_on_form_changed()


#Writes a typed whole number into the Formula cell.
func _on_formula_number(text: String) -> void:
	var number: String = text.strip_edges()
	if number == "" or not number.is_valid_int():
		return
	_edit("formula").text = number
	_drop("formula_word").select(&"", false)
	_on_form_changed()


func _cost_cell() -> String:
	var ep: int = _edit("ep").text.strip_edges().to_int()
	var mp: int = _edit("mp").text.strip_edges().to_int()
	if is_monster():
		return ActionTokenWriter.cost_text(1, ep, "fixed", mp)
	return ActionTokenWriter.cost_text(_edit("ap").text.strip_edges().to_int(), ep, String(_drop("ap_mode").selected), mp)


#Monster rows show only EP and MP, with the fixed 1 AP note under the row.
func _show_cost() -> void:
	var monster: bool = is_monster()
	_edit("ap").visible = not monster
	_drop("ap_mode").visible = not monster
	_cost_label.text = MONSTER_COST_CAPTION if monster else COST_CAPTION
	_cost_label.tooltip_text = String(TIPS[_cost_label.text])
	(_help["cost"] as Control).get_parent().visible = monster


func _on_sets_changed(_text: String) -> void:
	_show_cost()


func _show_require_help() -> void:
	var key: String = String(_drop("require_key").selected)
	(_help["require_key"] as Label).text = String(ActionBuilderData.REQUIRE_KEYS.get(key, "Pick a key to add it."))


func _on_require_key(_key: StringName) -> void:
	_show_require_help()


func field(field_name: String) -> Control:
	_ensure_form()
	return _fields.get(field_name) as Control


func library() -> ItemList:
	return _library


#True when the form differs from the row last loaded, saved or reset.
func is_dirty() -> bool:
	return built_cells() != _saved_cells


#Runs then at once on a clean form or off screen; otherwise asks first, and choose_discard runs it on Discard.
func request_discard(then: Callable) -> void:
	if not is_dirty() or not _can_popup():
		then.call()
		return
	_pending_discard = then
	_discard_dialog.popup_centered()


#"discard" runs the pending load or reset; any other action keeps the form and the library highlight on its row.
func choose_discard(action: String) -> void:
	var then: Callable = _pending_discard
	_pending_discard = Callable()
	_discard_dialog.hide()
	if action == "discard" and then.is_valid():
		then.call()
	else:
		_select_library(_editing)


func _on_confirm() -> bool:
	var problem: String = check_error()
	var cells: Dictionary = built_cells()
	if problem == "":
		problem = ActionRowWriter.save(ActionBuilderData.actions_path, cells, _editing)
	_set_status(problem)
	if problem != "":
		return false
	_editing = String(cells["Action"])
	_saved_cells = cells
	refresh_library()
	_select_library(_editing)
	action_saved.emit(_editing)
	return true


func _show_groups() -> void:
	pass


func _build_left(left: VBoxContainer) -> void:
	_add_edit(_row(left, "Action"), "name", "Action name", 0.0)
	_add_edit(_row(left, "Engine Name"), "engine", "blank: the Action name", 0.0)
	_add_edit(_row(left, "Sets"), "sets", "e.g. default, monster", 0.0)
	_edit("sets").text_changed.connect(_on_sets_changed)
	var kind_row: HBoxContainer = _row(left, "Kind")
	_add_drop(kind_row, "kind", _options(ActionTokens.KINDS, false), PICK_WIDTH)
	_drop("kind").option_selected.connect(_show_kind.unbind(1))
	kind_row.add_child(_caption("Class"))
	_add_drop(kind_row, "class", _options(ActionSheet.CLASSES.slice(1), true), PICK_WIDTH)
	var flag_flow: HFlowContainer = HFlowContainer.new()
	flag_flow.name = "FlagChecks"
	flag_flow.add_theme_constant_override(&"h_separation", ITEM_GAP)
	flag_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(left, "Options").add_child(flag_flow)
	_add_check(flag_flow, "enabled", "Enabled")
	for flag: String in ActionTokens.FLAGS:
		_add_check(flag_flow, flag, flag_label(flag), maxf(100.0, flag_label(flag).length() * 9.0 + 30.0))
	var priority_row: HBoxContainer = _row(left, "Priority")
	_add_edit(priority_row, "priority", "99", SHORT_WIDTH)
	priority_row.add_child(_caption("Threshold"))
	_add_edit(priority_row, "threshold", "0.5", SHORT_WIDTH)
	_add_help(left, "priority")
	_add_help(left, "threshold")
	var cost_row: HBoxContainer = _row(left, COST_CAPTION)
	_cost_label = cost_row.get_child(0) as Label
	_add_edit(cost_row, "ap", "0", SHORT_WIDTH)
	_add_drop(cost_row, "ap_mode", _cost_mode_options(), 110.0)
	cost_row.add_child(_caption("EP"))
	_add_edit(cost_row, "ep", "0", SHORT_WIDTH)
	cost_row.add_child(_caption("MP"))
	_add_edit(cost_row, "mp", "0", SHORT_WIDTH)
	_add_help(left, "cost")
	(_help["cost"] as Control).get_parent().visible = false
	var triggers: Array[String] = []
	triggers.append_array(ActionTokens.TRIGGERS)
	triggers.append_array(ActionTokens.RULE_TRIGGERS)
	_add_drop(_row(left, "React To"), "react", _options(triggers, true), 260.0)
	_add_help(left, "react")
	_add_edit(_row(left, "Require"), "require", "e.g. weapon_is_ranged:yes|enemy_adjacent:no", 0.0)
	var picker: HBoxContainer = _indented(left)
	_add_drop(picker, "require_key", _options(ActionBuilderData.REQUIRE_KEYS.keys(), true), KEY_WIDTH)
	_drop("require_key").option_selected.connect(_on_require_key)
	_add_drop(picker, "require_value", _options(YES_NO, false), 70.0)
	var add_key: ToolBevelButton = ToolBevelButton.make_tool("Add key", &"blue", Vector2(90.0, ROW_HEIGHT))
	add_key.name = "AddRequireButton"
	add_key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_key.pressed.connect(add_require)
	picker.add_child(add_key)
	_add_help(left, "require_key")
	_show_require_help()
	_add_help(left, "require")
	var target_row: HBoxContainer = _row(left, "Target")
	_add_drop(target_row, "target", _target_options(), 150.0)
	target_row.add_child(_caption("Count"))
	_add_edit(target_row, "count", "1", 40.0)
	_add_check(target_row, "seen", "Seen", 62.0)
	_add_check(target_row, "held", "Held only", 96.0)
	_add_help(left, "target")
	var range_row: HBoxContainer = _row(left, "Range")
	_add_edit(range_row, "range", "n or pace:n", SHORT_WIDTH + 30.0)
	range_row.add_child(_caption("Min"))
	_add_edit(range_row, "min_range", "none", SHORT_WIDTH)
	range_row.add_child(_caption("Reach"))
	_add_edit(range_row, "reach", "weapon or paces", 0.0)
	_add_help(left, "range")
	var area_row: HBoxContainer = _row(left, "Area")
	_add_check(area_row, "from_self", "From self", 110.0)
	_add_check(area_row, "allies_hit", "Allies hit", 110.0)
	_add_check(area_row, "through", "Through cover", 140.0)
	_add_help(left, "area")
	_add_section(left, ActionBuilderEntry.AREA)
	var roll_row: HBoxContainer = _row(left, "Roll")
	_add_drop(roll_row, "roll", _options(ROLL_MODES, true), 120.0)
	_drop("roll").option_selected.connect(_on_roll_picked)
	_formula_caption = _caption("Formula")
	roll_row.add_child(_formula_caption)
	_add_edit(roll_row, "formula", "e.g. 15 or defend", 0.0)
	_add_check(roll_row, "ranged", "Ranged", 100.0)
	var formula_row: HBoxContainer = _indented(left)
	_formula_row = formula_row
	_add_drop(formula_row, "formula_word", _options(ActionBuilderData.formula_options(), true), KEY_WIDTH)
	_drop("formula_word").option_selected.connect(pick_formula)
	formula_row.add_child(_caption("or number"))
	_add_edit(formula_row, "formula_n", "15", SHORT_WIDTH)
	_edit("formula_n").text_changed.connect(_on_formula_number)
	_add_help(left, "roll")
	_roll_parts.assign([roll_row, (_help["roll"] as Control).get_parent()])
	_attribute_box = _row(left, "Roll stats")
	_extra_box = HFlowContainer.new()
	_extra_box.name = "KeptStats"
	_extra_box.add_theme_constant_override(&"h_separation", ITEM_GAP)
	_extra_box.add_child(_label("Kept as written:", &"DescriptionLabel"))
	_extra_box.visible = false
	left.add_child(_extra_box)
	_show_roll()
	var defense_row: HBoxContainer = _row(left, "Defense")
	_add_check(defense_row, "defend", "Defend", 90.0)
	_add_check(defense_row, "dodge", "Dodge", 90.0)
	defense_row.add_child(_caption("Avoid"))
	_add_drop(defense_row, "avoid", _options(ActionTokens.AVOID_KEYS, true), 130.0)
	_add_help(left, "defense")
	circumstance_list = _pick_list(left, "Circumstances", true)
	_roll_parts.append_array([defense_row, (_help["defense"] as Control).get_parent(), circumstance_list,
		left.get_child(circumstance_list.get_index() - 1)])
	_add_edit(_row(left, "Notes"), "notes", "", 0.0)


func _build_right(right: VBoxContainer) -> void:
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override(&"separation", ITEM_GAP)
	right.add_child(head)
	var caption: Label = _label("Library", &"CaptionLabel")
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(caption)
	var creature_only: ToolFilterCheckRow = ToolFilterCheckRow.make_row("Creature actions", false)
	creature_only.name = "CreatureActionsCheck"
	creature_only.tooltip_text = "Lists only the rows that roll natural or run as multi."
	creature_only.custom_minimum_size = Vector2(CHECK_SIZE.x, CHECK_SIZE.y)
	creature_only.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	creature_only.toggled.connect(_on_creature_only.unbind(1))
	head.add_child(creature_only)
	_fields["creature_only"] = creature_only
	var new_button: ToolBevelButton = ToolBevelButton.make_tool("New action", &"blue", ADD_SIZE)
	new_button.name = "NewButton"
	new_button.pressed.connect(request_discard.bind(reset))
	head.add_child(new_button)
	_library = ItemList.new()
	_library.name = "Library"
	_library.custom_minimum_size = Vector2(0, LIBRARY_HEIGHT)
	_library.item_selected.connect(_on_library_picked)
	right.add_child(_library)
	for kind: String in ActionBuilderEntry.KINDS:
		if kind != ActionBuilderEntry.AREA:
			_add_section(right, kind)
	_remove_dialog = AcceptDialog.new()
	_remove_dialog.name = "RemoveDialog"
	_remove_dialog.title = "Remove entry"
	_remove_dialog.get_ok_button().hide()
	for pair: Array in REMOVE_ACTIONS:
		_remove_dialog.add_button(String(pair[0]), true, String(pair[1]))
	_remove_dialog.custom_action.connect(choose_remove)
	_remove_dialog.canceled.connect(choose_remove.bind("cancel"))
	add_child(_remove_dialog)
	_discard_dialog = AcceptDialog.new()
	_discard_dialog.name = "DiscardDialog"
	_discard_dialog.title = "Unsaved changes"
	_discard_dialog.dialog_text = DISCARD_QUESTION
	_discard_dialog.get_ok_button().hide()
	for pair: Array in DISCARD_ACTIONS:
		_discard_dialog.add_button(String(pair[0]), true, String(pair[1]))
	_discard_dialog.custom_action.connect(choose_discard)
	_discard_dialog.canceled.connect(choose_discard.bind("keep"))
	add_child(_discard_dialog)
	_saved_cells = built_cells()


func _add_section(right: VBoxContainer, kind: String) -> void:
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override(&"separation", ITEM_GAP)
	right.add_child(head)
	var heading: String = String(ActionBuilderEntry.TITLES[kind])
	var caption: Label = _label(heading if kind != ActionBuilderEntry.FACET else "Decide facets", &"CaptionLabel")
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(caption)
	var add: ToolBevelButton = ToolBevelButton.make_tool("Add " + heading.to_lower(), &"blue", ADD_SIZE)
	add.name = "Add%sButton" % heading
	add.pressed.connect(add_entry.bind(kind))
	head.add_child(add)
	if kind == ActionBuilderEntry.FACET:
		caption.tooltip_text = String(HELP_LINES["decide"])
		caption.mouse_filter = Control.MOUSE_FILTER_PASS
		_help["decide"] = _help_label("decide", String(HELP_LINES["decide"]))
		right.add_child(_help["decide"])
	var box: VBoxContainer = VBoxContainer.new()
	box.name = heading + "Entries"
	box.add_theme_constant_override(&"separation", ROW_GAP)
	right.add_child(box)
	_sections[kind] = box
	_section_parts[kind] = [head, box]


func _add_edit(row: HBoxContainer, field_name: String, hint: String, width: float) -> void:
	var made: LineEdit = _line_edit(field_name.capitalize().replace(" ", "") + "Edit", hint, 0)
	if width > 0.0:
		made.custom_minimum_size.x = width
		made.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.add_child(made)
	_fields[field_name] = made


func _add_drop(row: HBoxContainer, field_name: String, options: Array[Dictionary], width: float) -> void:
	var made: ToolOptionDropdown = _dropdown(row, width)
	made.name = field_name.capitalize().replace(" ", "") + "Pick"
	made.set_options(options)
	made.select(options[0]["key"], false)
	made.option_selected.connect(_on_form_changed.unbind(1))
	_fields[field_name] = made


func _add_check(row: Container, field_name: String, caption: String, width: float = 100.0) -> void:
	var made: ToolFilterCheckRow = ToolFilterCheckRow.make_row(caption, false)
	made.name = field_name.capitalize().replace(" ", "") + "Check"
	made.custom_minimum_size = Vector2(width, CHECK_SIZE.y)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.toggled.connect(_on_form_changed.unbind(1))
	row.add_child(made)
	_fields[field_name] = made


func _caption(caption: String) -> Label:
	var label: Label = _label(caption, &"CaptionLabel")
	label.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tip(label)
	return label


#The row caption carries its TIPS sentence as a tooltip.
func _row(parent: VBoxContainer, caption: String) -> HBoxContainer:
	var row: HBoxContainer = super._row(parent, caption)
	_tip(row.get_child(0) as Label)
	return row


func _tip(label: Label) -> void:
	if TIPS.has(label.text):
		label.tooltip_text = String(TIPS[label.text])
		label.mouse_filter = Control.MOUSE_FILTER_PASS


#A line that starts under the row fields, past the caption column.
func _indented(parent: VBoxContainer) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", ITEM_GAP)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(CAPTION_WIDTH, 0)
	line.add_child(spacer)
	parent.add_child(line)
	return line


#A wrapped help line under the row fields; a key with no HELP_LINES entry starts blank and is filled later.
func _add_help(parent: VBoxContainer, key: String) -> void:
	var line: HBoxContainer = _indented(parent)
	var label: Label = _help_label(key, String(HELP_LINES.get(key, "")))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	_help[key] = label


func _help_label(key: String, text: String) -> Label:
	var label: Label = _label(text, &"DescriptionLabel")
	label.name = key.capitalize().replace(" ", "") + "Help"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func _options(values: Array, blank_first: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if blank_first:
		out.append({"key": &"", "label": "(none)"})
	for value: String in values:
		out.append({"key": StringName(value), "label": value.replace("_", " ")})
	return out


#The Cost AP modes in ActionTokens.COST_MODES order; a suffixed mode reads as "+ <suffix>".
static func _cost_mode_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for suffix: String in ActionTokens.COST_MODES:
		out.append({"key": StringName(ActionTokens.COST_MODES[suffix]), "label": "fixed" if suffix == "" else "+ " + suffix})
	return out


static func _target_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"key": StringName(NO_TARGET), "label": "(none)"}, {"key": &"self", "label": "self"},
		{"key": &"point", "label": "point"}]
	for pick: String in ActionTokens.TARGET_PICKS:
		out.append({"key": StringName(pick), "label": pick})
	for mode: String in ActionTokens.TARGET_MODES:
		if mode != NO_TARGET:
			out.append({"key": StringName(MODE_PREFIX + mode), "label": mode.replace("_", " ")})
	return out


func _edit(field_name: String) -> LineEdit:
	return _fields[field_name] as LineEdit


func _drop(field_name: String) -> ToolOptionDropdown:
	return _fields[field_name] as ToolOptionDropdown


func _check(field_name: String) -> ToolFilterCheckRow:
	return _fields[field_name] as ToolFilterCheckRow


func _load_target(target: Dictionary) -> void:
	var mode: String = String(target["mode"])
	var pick: String = String(target["pick"])
	var key: String = MODE_PREFIX + mode if mode != NO_TARGET else (pick if pick != "" else NO_TARGET)
	_drop("target").select(StringName(key), false)
	_edit("count").text = str(int(target["count"])) if PICK_COUNTED.has(pick) else ""
	_set_check_silent(_check("seen"), bool(target["seen"]))
	var pace: int = int(target.get("range_pace", 0))
	_edit("range").text = str(int(target["range"])) if int(target["range"]) >= 0 else ("pace:%d" % pace if pace > 0 else "")
	_edit("min_range").text = str(int(target["min_range"])) if int(target.get("min_range", 0)) > 0 else ""
	_edit("reach").text = String(target["reach"])
	for area: Dictionary in target.get("areas", []):
		add_entry(ActionBuilderEntry.AREA).load_spec(area)
	_set_check_silent(_check("through"), bool(target.get("area_through", false)))
	_set_check_silent(_check("from_self"), String(target["area_from"]) == "self")
	_set_check_silent(_check("allies_hit"), bool(target["allies_hit"]))
	_set_check_silent(_check("held"), bool(target.get("held", false)))


#Core attribute stats switch their rows on; any other stat is kept as written and shown under the rows.
func _load_roll(roll: Dictionary) -> void:
	_drop("roll").select(StringName(roll["mode"]), false)
	_edit("formula").text = String(roll["formula"])
	_loaded_stats.assign(roll["stats"])
	for stat: String in _loaded_stats:
		var row: int = -1
		for i: int in range(_attributes.size()):
			if ActionTokens.stat_key(_attributes[i]) == stat:
				row = i
		if row >= 0 and row < _attribute_rows.size():
			_set_check_silent(_attribute_rows[row], true)
		else:
			_extra_stats.append(stat)
	_loaded_circ.assign(roll["circ"])
	var known: Array[Dictionary] = []
	for circ_name: String in _loaded_circ:
		if circumstance_list.check_for(circ_name) != null:
			known.append({"name": circ_name, "percent": 0})
		else:
			_kept_circ.append(circ_name)
	circumstance_list.set_picked(known)
	for name_on: String in ActionTokens.DEFENSES:
		_set_check_silent(_check(name_on), (roll["defense"] as Array).has(name_on))
	_drop("avoid").select(StringName(roll["avoid"]), false)
	_set_check_silent(_check("ranged"), String(roll.get("kind", "")) == "ranged")
	_show_extras()
	_show_roll()


#A natural roll hides the formula and stat controls and shows the Ranged check; a multi row hides every roll line.
func _show_roll() -> void:
	var natural: bool = String(_drop("roll").selected) == NATURAL
	var shown: bool = not natural and not is_multi()
	for control: Control in [_formula_caption, _edit("formula")]:
		control.visible = not natural
	_formula_row.visible = shown
	_attribute_box.visible = shown
	_check("ranged").visible = natural
	_extra_box.visible = shown and _extra_box.get_child_count() > 1


func _on_roll_picked(_mode: StringName) -> void:
	_show_roll()


#Kind multi hides the Roll lines and the Damage, Inflict, Push, Zone and Remove sections; their entries stay for a switch back.
func _show_kind() -> void:
	var multi: bool = is_multi()
	for control: Control in _roll_parts:
		control.visible = not multi
	for kind: String in MULTI_HIDDEN:
		for control: Control in _section_parts.get(kind, []):
			control.visible = not multi
	_show_roll()


func _on_creature_only() -> void:
	refresh_library()
	_select_library(_editing)


#One ticked row per kept stat or circumstance; unticking a row drops that item from the Roll cell.
func _show_extras() -> void:
	for child: Node in _extra_box.get_children().slice(1):
		_extra_box.remove_child(child)
		child.queue_free()
	for pair: Array in [[_extra_stats, "Stat"], [_kept_circ, "Circ"]]:
		for item: String in pair[0]:
			var made: ToolFilterCheckRow = ToolFilterCheckRow.make_row(item, true)
			made.name = "Kept%s%d" % [pair[1], _extra_box.get_child_count()]
			made.set_pressed_no_signal(true)
			made.custom_minimum_size = Vector2(maxf(CHECK_SIZE.x, item.length() * 9.0 + 30.0), CHECK_SIZE.y)
			made.toggled.connect(_on_kept_toggled.bind(made, pair[0], item))
			_extra_box.add_child(made)
	_extra_box.visible = _extra_box.get_child_count() > 1


func _on_kept_toggled(now_on: bool, made: ToolFilterCheckRow, kept: Array[String], item: String) -> void:
	if now_on:
		return
	kept.erase(item)
	made.hide()
	made.queue_free()
	_extra_box.visible = not (_extra_stats.is_empty() and _kept_circ.is_empty())
	_on_form_changed()


func _target_error() -> String:
	var spec: Dictionary = target_spec()
	var count: String = _edit("count").text.strip_edges()
	if PICK_COUNTED.has(String(spec["pick"])) and count != "" and (not count.is_valid_int() or count.to_int() < 1):
		return "Target count must be a whole number of 1 or more"
	var range_text: String = _edit("range").text.strip_edges()
	var paces: String = ActionTokens.norm(range_text).trim_prefix("pace:")
	var paced: bool = ActionTokens.norm(range_text).begins_with("pace:")
	if range_text != "" and (not paces.is_valid_int() or paces.to_int() < (1 if paced else 0)):
		return "Range '%s' is not a whole number of 0 or more" % range_text
	var min_text: String = _edit("min_range").text.strip_edges()
	if min_text != "" and (not min_text.is_valid_int() or min_text.to_int() < 1):
		return "Min range must be a whole number above 0"
	var reach: String = String(spec["reach"])
	if reach != "" and reach != "weapon" and (not reach.is_valid_int() or reach.to_int() < 0):
		return "Reach '%s' is not weapon or a whole number of 0 or more" % reach
	var areas: Array[ActionBuilderEntry] = entries(ActionBuilderEntry.AREA)
	for area: ActionBuilderEntry in areas:
		var problem: String = area.error()
		if problem != "":
			return problem
	if areas.is_empty() and (String(spec["area_from"]) != "" or not bool(spec["allies_hit"]) or bool(spec["area_through"])):
		return "From self, Allies hit and Through cover need an Area entry"
	return ""


func _roll_error() -> String:
	var spec: Dictionary = roll_spec()
	var mode: String = String(spec["mode"])
	if mode == NATURAL or is_multi():
		return ""
	if (mode == "check" or mode == "vs") and ((spec["stats"] as Array).is_empty() or String(spec["formula"]) == ""):
		return "Roll %s needs at least one stat and a formula" % mode
	if mode != "check" and mode != "vs" and (not (spec["stats"] as Array).is_empty() or String(spec["formula"]) != ""):
		return "Roll %s takes no stats or formula" % (mode if mode != "" else "none")
	return ""


func _ordered_entries() -> Array[ActionBuilderEntry]:
	var out: Array[ActionBuilderEntry] = []
	for kind: String in ActionBuilderEntry.KINDS:
		out.append_array(entries(kind))
	return out


func _drop_entry(entry: ActionBuilderEntry) -> void:
	_entries.erase(entry)
	if _pending == entry:
		_pending = null
	entry.get_parent().remove_child(entry)
	entry.queue_free()


#The dialog only opens on screen; tests call choose_remove directly.
func _can_popup() -> bool:
	return is_inside_tree() and DisplayServer.get_name() != "headless"


func _on_library_picked(index: int) -> void:
	request_discard(load_action.bind(_library.get_item_text(index)))


#Highlights the library row named action_name, compared as ActionSheet keys rows; none is highlighted when no row matches.
func _select_library(action_name: String) -> void:
	_library.deselect_all()
	if action_name == "":
		return
	for i: int in range(_library.item_count):
		if ActionTokens.norm(_library.get_item_text(i)) == ActionTokens.norm(action_name):
			_library.select(i)
			_library.ensure_current_is_visible()
			return


static func _keep_order(loaded: Array[String], now: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for item: String in loaded:
		if now.has(item) and not out.has(item):
			out.append(item)
	for item: String in now:
		if not out.has(item):
			out.append(item)
	return out
