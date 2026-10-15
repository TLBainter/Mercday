class_name MercStatusBook

#The merc status texts: the TSVs/Merc Statuses.tsv rows keyed by GuiTypes.MercStatus, with the lookups
#the status badge tooltip reads.

const TSV_PATH: String = "res://TSVs/Merc Statuses.tsv"

#One line per problem found by the last load, as pushed.
static var warnings: PackedStringArray = PackedStringArray()
static var _rows: Dictionary = {}
static var _loaded: bool = false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_rows.clear()
	warnings.clear()
	for entry: Dictionary in TsvReader.load_header_rows(TSV_PATH):
		var id: String = String(entry.get("id", "")).strip_edges()
		var status: int = _status_of(id)
		if status < 0:
			_warn("unknown id '%s'" % id)
			continue
		_rows[status] = entry
	for status: int in GuiTypes.MercStatus.values():
		if not _rows.has(status):
			_warn("no row for %s" % id_of(status))


static func name_of(status: int) -> String:
	ensure_loaded()
	var entry: Dictionary = _rows.get(status, {}) as Dictionary
	var text: String = String(entry.get("name", ""))
	return text if text != "" else String(GuiTypes.MERC_STATUS_NAMES.get(status, ""))


static func text_of(status: int) -> String:
	ensure_loaded()
	var entry: Dictionary = _rows.get(status, {}) as Dictionary
	return String(entry.get("text", ""))


static func id_of(status: int) -> String:
	var index: int = GuiTypes.MercStatus.values().find(status)
	return String(GuiTypes.MercStatus.keys()[index]).to_lower() if index >= 0 else ""


static func _status_of(id: String) -> int:
	var index: int = GuiTypes.MercStatus.keys().find(id.to_upper())
	return int(GuiTypes.MercStatus.values()[index]) if index >= 0 else -1


static func _warn(problem: String) -> void:
	var line: String = "MercStatusBook: %s" % problem
	warnings.append(line)
	push_warning(line)
