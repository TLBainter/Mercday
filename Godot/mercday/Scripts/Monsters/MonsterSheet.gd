class_name MonsterSheet

#Reads TSVs/Monsters.tsv into MonsterDefs in file order and looks them up by name, creature type and level.
#A row with any error is left out; a header with no rows loads clean.

const PATH: String = "res://TSVs/Monsters.tsv"
const COLUMNS: Array[String] = ["Name", "Types", "Level Min", "Level Max", "CGN", "DEX", "VGR", "WIL", "Size", "Walk",
	"Swim", "Fly", "Climb", "Burrow", "Immunities", "Susceptibilities", "Protections", "Bonuses", "Actions",
	"Description", "Traits", "Sleep", "Circumstances", "Form", "Level Dice", "Elemental", "Esoteric", "States", "pool",
	"Art", "Habitat", "Pack Min", "Pack Max"]

static var _defs: Array[MonsterDef] = []
static var _errors: Array[String] = []
static var _loaded: bool = false


static func reset() -> void:
	_defs.clear()
	_errors.clear()
	_loaded = false


static func load_sheet(path: String = PATH, report: bool = true) -> bool:
	var table: Array[PackedStringArray] = TsvReader.load_tsv(path)
	var rows: Array[Dictionary] = TsvReader.header_rows(table, path.get_file(), _has_content)
	return load_rows(TsvReader.header(table), rows, path.get_file(), report)


#True when any cell of a read row holds text, so a row with a blank Name still reaches the validator.
static func _has_content(row: Dictionary) -> bool:
	for value: Variant in row.values():
		if String(value).strip_edges() != "":
			return true
	return false


#Parses header-keyed rows under header; with report every error is also pushed. True when nothing erred.
static func load_rows(header: Array[String], rows: Array[Dictionary], source: String = "Monsters.tsv",
		report: bool = true) -> bool:
	reset()
	_loaded = true
	if header.is_empty():
		_add(_errors, "%s has no header" % source, report)
		return false
	for column: String in TsvReader.missing_columns(header, COLUMNS):
		_add(_errors, "%s has no %s column" % [source, column], report)
	if not _errors.is_empty():
		return false
	var seen: Dictionary = {}
	for raw: Dictionary in rows:
		var parsed: Dictionary = MonsterRowParser.parse(raw)
		var def: MonsterDef = parsed["def"]
		var errors: Array[String] = parsed["errors"]
		var key: String = def.kind.to_lower()
		if key != "" and seen.has(key):
			errors.append("Name: duplicate name '%s'" % def.kind)
		seen[key] = true
		var where: String = "%s row %d %s" % [source, int(raw.get("_row", 0)), def.kind]
		for err: String in errors:
			_add(_errors, "%s %s" % [where, err], report)
		if errors.is_empty():
			_defs.append(def)
	return _errors.is_empty()


static func _add(list: Array[String], text: String, report: bool) -> void:
	list.append(text)
	if report:
		push_warning("MonsterSheet: " + text)


static func errors() -> Array[String]:
	return _errors.duplicate()


static func defs() -> Array[MonsterDef]:
	_ensure_loaded()
	return _defs.duplicate()


static func _ensure_loaded() -> void:
	if not _loaded:
		load_sheet()


#The def named monster_name in any case; null when the sheet has none.
static func def_named(monster_name: String) -> MonsterDef:
	_ensure_loaded()
	var wanted: String = monster_name.strip_edges().to_lower()
	for def: MonsterDef in _defs:
		if def.kind.to_lower() == wanted:
			return def
	return null


#Defs of one creature type in sheet order; a level of -1 skips the level clamps.
static func defs_of_type(type_name: String, level: int = -1) -> Array[MonsterDef]:
	_ensure_loaded()
	var out: Array[MonsterDef] = []
	for def: MonsterDef in _defs:
		if def.has_type(type_name) and (level < 0 or def.covers_level(level)):
			out.append(def)
	return out
