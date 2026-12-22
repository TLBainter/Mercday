@tool
class_name MonsterDraft extends BuilderDraft

#One Monsters.tsv row while the monster builder fills it, one field per column. source_name is the Name cell the
#draft was loaded from, "" for a new monster.

const FILE_PATH: String = "user://monster_builder_draft.json"
const LIST_SEP: String = ", "
const BONUS_SEP: String = " | "
const DEFAULT_SIZE: int = 6
const LOAD_NOTE: String = "%s; loaded as %s"
const LOAD_COLUMNS: Array[String] = ["CGN", "DEX", "VGR", "WIL", "Size", "Level Min", "Level Max", "Walk", "Swim",
	"Fly", "Climb", "Burrow", "Sleep", "Circumstances", "Level Dice", "Pack Min", "Pack Max"]
const SERIES_SEP: String = " | "

var monster_name: String = ""
var source_name: String = ""
var types: Array[String] = []
var level_min: int = -1
var level_max: int = -1
var description: String = ""
var traits: Array[String] = []
#Weight column title -> 0..4.
var weights: Dictionary = {}
var size: int = DEFAULT_SIZE
#Movement column title -> on.
var movement: Dictionary = {}
var immunities: Array[String] = []
var susceptibilities: Array[String] = []
var protections: Array[String] = []
#stat:<key>:<signed amount> tokens.
var bonuses: Array[String] = []
var actions: Array[String] = []
#One of MonsterDef.SLEEP_VALUES.
var sleep: String = "none"
var circumstances: Array[String] = []
#The Form cell as written.
var form: String = ""
var level_dice: int = 0
var elemental: Array[String] = []
var esoteric: Array[String] = []
var states: Array[String] = []
var pool: Array[String] = []
var art: String = ""
var habitat: Array[String] = []
#0 leaves the cell blank.
var pack_min: int = 0
var pack_max: int = 0
#{column, cell, note} per number or TRUE/FALSE cell from_cells could not keep as written; cell is the value it holds.
var load_notes: Array[Dictionary] = []


func _init() -> void:
	clear()


func file_path() -> String:
	return FILE_PATH


func to_dict() -> Dictionary:
	var d: Dictionary = super.to_dict()
	d.merge({"monster_name": monster_name, "source_name": source_name, "types": types, "level_min": level_min,
		"level_max": level_max, "description": description, "traits": traits, "weights": weights, "size": size,
		"movement": movement, "immunities": immunities, "susceptibilities": susceptibilities,
		"protections": protections, "bonuses": bonuses, "actions": actions, "sleep": sleep, "circumstances": circumstances,
		"form": form, "level_dice": level_dice, "elemental": elemental, "esoteric": esoteric, "states": states,
		"pool": pool, "art": art, "habitat": habitat, "pack_min": pack_min, "pack_max": pack_max,
		"load_notes": load_notes})
	return d


func from_dict(d: Dictionary) -> void:
	super.from_dict(d)
	monster_name = _text(d, "monster_name")
	source_name = _text(d, "source_name")
	types = _strings(d, "types")
	level_min = _int(d, "level_min") if d.has("level_min") else -1
	level_max = _int(d, "level_max") if d.has("level_max") else -1
	description = _text(d, "description")
	traits = _strings(d, "traits")
	weights = {}
	var stored: Dictionary = d.get("weights", {}) if d.get("weights", {}) is Dictionary else {}
	for column: String in MonsterRowParser.WEIGHT_COLUMNS:
		weights[column] = clampi(_int(stored, column), 0, MonsterRowParser.WEIGHT_MAX)
	size = clampi(_int(d, "size"), MonsterRowParser.SIZE_MIN, MonsterRowParser.SIZE_MAX) if d.has("size") \
		else DEFAULT_SIZE
	movement = {}
	var moves: Dictionary = d.get("movement", {}) if d.get("movement", {}) is Dictionary else {}
	for column: String in MonsterRowParser.MOVEMENT_COLUMNS:
		movement[column] = _bool(moves, column) if moves.has(column) else column == "Walk"
	immunities = _strings(d, "immunities")
	susceptibilities = _strings(d, "susceptibilities")
	protections = _strings(d, "protections")
	bonuses = _strings(d, "bonuses")
	actions = _strings(d, "actions")
	sleep = _sleep_value(_text(d, "sleep"))
	circumstances = _strings(d, "circumstances")
	form = _text(d, "form")
	level_dice = clampi(_int(d, "level_dice"), MonsterRowParser.DICE_SHIFT_MIN, MonsterRowParser.DICE_SHIFT_MAX)
	elemental = _strings(d, "elemental")
	esoteric = _strings(d, "esoteric")
	states = _strings(d, "states")
	pool = _strings(d, "pool")
	art = _text(d, "art")
	habitat = _strings(d, "habitat")
	pack_min = maxi(0, _int(d, "pack_min"))
	pack_max = maxi(0, _int(d, "pack_max"))
	load_notes = []
	var notes: Variant = d.get("load_notes", [])
	if notes is Array:
		for note: Variant in notes:
			if note is Dictionary and (note as Dictionary).has_all(["column", "cell", "note"]):
				load_notes.append(note)


func weight_total() -> int:
	var total: int = 0
	for column: String in MonsterRowParser.WEIGHT_COLUMNS:
		total += int(weights.get(column, 0))
	return total


#The draft as Monsters.tsv cells keyed by column title, in the form MonsterRowParser reads.
func cells() -> Dictionary:
	var out: Dictionary = {
		"Name": monster_name.strip_edges(),
		"Types": LIST_SEP.join(types),
		"Level Min": str(level_min) if level_min >= 0 else "",
		"Level Max": str(level_max) if level_max >= 0 else "",
		"Size": str(size),
		"Immunities": LIST_SEP.join(immunities),
		"Susceptibilities": LIST_SEP.join(susceptibilities),
		"Protections": LIST_SEP.join(protections),
		"Bonuses": BONUS_SEP.join(bonuses),
		"Actions": LIST_SEP.join(actions),
		"Description": description.strip_edges(),
		"Traits": LIST_SEP.join(traits),
		"Sleep": sleep,
		"Circumstances": LIST_SEP.join(circumstances),
		"Form": form.strip_edges(),
		"Level Dice": "%+d" % level_dice if level_dice != 0 else "",
		"Elemental": SERIES_SEP.join(elemental),
		"Esoteric": SERIES_SEP.join(esoteric),
		"States": LIST_SEP.join(states),
		"pool": LIST_SEP.join(pool),
		"Art": art.strip_edges(),
		"Habitat": LIST_SEP.join(habitat),
		"Pack Min": str(pack_min) if pack_min > 0 else "",
		"Pack Max": str(pack_max) if pack_max > 0 else "",
	}
	for column: String in MonsterRowParser.WEIGHT_COLUMNS:
		out[column] = str(int(weights.get(column, 0)))
	for column: String in MonsterRowParser.MOVEMENT_COLUMNS:
		out[column] = "TRUE" if bool(movement.get(column, false)) else "FALSE"
	return out


#Fills every field from one header-keyed row as the sheet holds it; source_name becomes its Name cell. A number or
#TRUE/FALSE cell the validator refuses is held in range, an unreadable Sleep cell is none and an unknown circumstance is
#dropped; each is listed in load_notes.
func from_cells(raw: Dictionary) -> void:
	var kept_page: int = page
	clear()
	page = kept_page
	monster_name = MonsterRowParser.column_cell(raw, "Name")
	source_name = monster_name
	types = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Types"))
	level_min = _level_cell(MonsterRowParser.column_cell(raw, "Level Min"))
	level_max = _level_cell(MonsterRowParser.column_cell(raw, "Level Max"))
	description = MonsterRowParser.column_cell(raw, "Description")
	traits = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Traits"))
	for column: String in MonsterRowParser.WEIGHT_COLUMNS:
		var cell: String = MonsterRowParser.column_cell(raw, column)
		weights[column] = clampi(int(cell), 0, MonsterRowParser.WEIGHT_MAX) if cell.is_valid_int() else 0
	var size_cell: String = MonsterRowParser.column_cell(raw, "Size")
	if size_cell.is_valid_int():
		size = clampi(int(size_cell), MonsterRowParser.SIZE_MIN, MonsterRowParser.SIZE_MAX)
	for column: String in MonsterRowParser.MOVEMENT_COLUMNS:
		var parsed: Dictionary = ActionTokens.parse_bool(MonsterRowParser.column_cell(raw, column))
		movement[column] = bool(parsed["value"]) if bool(parsed["ok"]) else false
	immunities = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Immunities"))
	susceptibilities = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Susceptibilities"))
	protections = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Protections"))
	bonuses = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Bonuses"), "|")
	actions = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Actions"))
	sleep = _sleep_value(MonsterRowParser.column_cell(raw, "Sleep"))
	circumstances = []
	for entry: String in MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Circumstances")):
		var named: String = MonsterRowParser.circumstance_name(entry)
		if named == "" and ConstCircumstances.ALL.is_empty():
			named = entry
		if named != "" and not circumstances.has(named):
			circumstances.append(named)
	form = MonsterRowParser.column_cell(raw, "Form")
	var dice_cell: String = MonsterRowParser.column_cell(raw, "Level Dice").trim_prefix("+")
	level_dice = clampi(int(dice_cell), MonsterRowParser.DICE_SHIFT_MIN, MonsterRowParser.DICE_SHIFT_MAX) \
		if dice_cell.is_valid_int() else 0
	elemental = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Elemental"), MonsterRowParser.SERIES_SEP)
	esoteric = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Esoteric"), MonsterRowParser.SERIES_SEP)
	states = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "States"))
	pool = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "pool"))
	art = MonsterRowParser.column_cell(raw, "Art")
	habitat = MonsterRowParser.split_list(MonsterRowParser.column_cell(raw, "Habitat"))
	pack_min = _pack_cell(MonsterRowParser.column_cell(raw, "Pack Min"))
	pack_max = _pack_cell(MonsterRowParser.column_cell(raw, "Pack Max"))
	var held: Dictionary = cells()
	for error: String in MonsterRowParser.parse(raw)["errors"]:
		var column: String = error.get_slice(":", 0)
		if LOAD_COLUMNS.has(column) and error.contains("' is not "):
			var cell: String = String(held[column])
			load_notes.append({"column": column, "cell": cell, "note": LOAD_NOTE % [error, cell if cell != "" else "blank"]})


#The notes of load_notes whose column still holds the value it was loaded as.
func open_load_notes() -> Array[String]:
	var out: Array[String] = []
	var now: Dictionary = cells()
	for note: Dictionary in load_notes:
		if String(now.get(String(note["column"]), "")) == String(note["cell"]):
			out.append(String(note["note"]))
	return out


static func _level_cell(cell: String) -> int:
	return int(cell) if cell.is_valid_int() and int(cell) >= MonsterRowParser.LEVEL_MIN else -1


static func _pack_cell(cell: String) -> int:
	return int(cell) if cell.is_valid_int() and int(cell) >= MonsterRowParser.PACK_MIN else 0


static func _sleep_value(cell: String) -> String:
	var value: String = cell.strip_edges().to_lower()
	return value if MonsterDef.SLEEP_VALUES.has(value) else "none"
