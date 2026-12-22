@tool
class_name BuilderDraft extends RefCounted

#The record a builder fills page by page, kept as a JSON dictionary in file_path() between sessions.
#Subclasses add their fields to to_dict and from_dict and name their file.

const FIRST_CHAR: int = 32
const LAST_CHAR: int = 126
const QUOTE_CHAR: int = 34
const DIGIT_FIRST: int = 48
const DIGIT_LAST: int = 57

var page: int = 0


func file_path() -> String:
	return ""


func to_dict() -> Dictionary:
	return {"page": page}


func from_dict(d: Dictionary) -> void:
	page = _int(d, "page")


func clear() -> void:
	from_dict({})


func save_file() -> Error:
	var file: FileAccess = FileAccess.open(file_path(), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "\t"))
	file.close()
	return OK


#ERR_FILE_NOT_FOUND when there is no file, ERR_PARSE_ERROR when it holds no dictionary.
func load_file() -> Error:
	if not FileAccess.file_exists(file_path()):
		return ERR_FILE_NOT_FOUND
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path()))
	if not (parsed is Dictionary):
		return ERR_PARSE_ERROR
	from_dict(parsed as Dictionary)
	return OK


func erase_file() -> Error:
	if not FileAccess.file_exists(file_path()):
		return OK
	return DirAccess.remove_absolute(file_path())


#The characters of text that are printable ASCII without the double quote, or its ASCII digits only.
static func keep_chars(text: String, digits_only: bool) -> String:
	var out: String = ""
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		var ok: bool = code >= DIGIT_FIRST and code <= DIGIT_LAST
		if not digits_only:
			ok = code >= FIRST_CHAR and code <= LAST_CHAR and code != QUOTE_CHAR
		if ok:
			out += text[i]
	return out


static func _text(d: Dictionary, key: String) -> String:
	var value: Variant = d.get(key, "")
	if value is String or value is StringName:
		return String(value)
	return ""


static func _int(d: Dictionary, key: String) -> int:
	var value: Variant = d.get(key, 0)
	if value is int or value is float:
		return int(value)
	return 0


static func _float(d: Dictionary, key: String) -> float:
	var value: Variant = d.get(key, 0.0)
	if value is int or value is float:
		return float(value)
	return 0.0


static func _bool(d: Dictionary, key: String) -> bool:
	var value: Variant = d.get(key, false)
	return value if value is bool else false


static func _strings(d: Dictionary, key: String) -> Array[String]:
	var out: Array[String] = []
	var value: Variant = d.get(key, [])
	if not (value is Array):
		return out
	for item: Variant in (value as Array):
		if item is String and String(item) != "":
			out.append(String(item))
	return out
