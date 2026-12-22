class_name EventBook

#The onboarding event sheet: the rows of TSVs/Onboarding.tsv by id and the parser of the markup in a text cell.

const TSV_PATH: String = "res://TSVs/Onboarding.tsv"
#A say or ask line fits two lines of the event card at about this many characters.
const LINE_LIMIT: int = 88
const COLUMNS: Array[String] = ["id", "step", "kind", "text", "notes"]
const FACES: Dictionary = {"sad": -3, "neutral": 0, "smile": 2, "happy": 3, "extra happy": 5, "angry": -5}
const _TAG: String = "\\[(/?)([^\\]]+)\\]"
const _VAR: String = "\\{(\\w+)\\}"
const _GLITCH: String = "^glitch(ed)?\\b"
const _SPACE: String = "\\s+"
const _INPUTS: Array[String] = ["choose", "type", "click"]
const _SPOKEN: Array[String] = ["say", "ask"]

static var _rows: Dictionary = {}
static var _loaded: bool = false
static var _rx: Dictionary = {}


#Reads the sheet once; a row id seen twice is reported and the first row is kept.
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_rows.clear()
	for entry: Dictionary in TsvReader.load_header_rows(TSV_PATH):
		var id: StringName = StringName(String(entry.get("id", "")))
		if _rows.has(id):
			push_error("EventBook: row id %s appears twice" % [id])
			continue
		var cells: Dictionary = {}
		for column: String in COLUMNS:
			cells[column] = String(entry.get(column, ""))
		cells["data"] = EventCell.parse(String(entry.get("data", "")))
		_rows[id] = cells


#The cells of a row with data parsed into a Dictionary; empty when the sheet has no such id.
static func row(id: StringName) -> Dictionary:
	return _find(id).duplicate(true)


static func text(id: StringName) -> String:
	return String(_find(id).get("text", ""))


static func data(id: StringName) -> Dictionary:
	return (_find(id).get("data", {}) as Dictionary).duplicate()


static func kind(id: StringName) -> StringName:
	return StringName(String(_find(id).get("kind", "")))


#The say and ask rows whose shown text is longer than limit characters, in sheet order.
static func long_rows(limit: int = LINE_LIMIT) -> Array[StringName]:
	ensure_loaded()
	var out: Array[StringName] = []
	for key: Variant in _rows:
		var id: StringName = key
		if _SPOKEN.has(String(kind(id))) and parse_line(text(id)).plain().length() > limit:
			out.append(id)
	return out


#Turns the markup of one text cell into a line. Face tags set the face, glitch tags mark runs of text, choose,
#type and click tags carry the input of the line and {name} reads vars.
static func parse_line(source: String, vars: Dictionary = {}) -> EventLine:
	var line: EventLine = EventLine.new()
	var glitch: StringName = &""
	var at: int = 0
	var hit: RegExMatch = _regex(_TAG).search(source)
	while hit != null:
		_push(line, source.substr(at, hit.get_start() - at), glitch, vars)
		at = hit.get_end()
		var close: bool = hit.get_string(1) != ""
		var tag: String = hit.get_string(2).strip_edges()
		var low: String = tag.to_lower()
		if FACES.has(low):
			if not close:
				line.face = FACES[low]
		elif _regex(_GLITCH).search(low) != null:
			if close or glitch != &"":
				glitch = &""
			else:
				glitch = &"continuous" if low.contains("continuous") else &"brief"
		elif not close and _INPUTS.has(low):
			at = _read_input(line, source, tag, at)
		else:
			_push(line, hit.get_string(), glitch, vars)
		hit = _regex(_TAG).search(source, at)
	_push(line, source.substr(at), glitch, vars)
	_tidy(line)
	return line


static func _find(id: StringName) -> Dictionary:
	ensure_loaded()
	return _rows.get(id, {}) as Dictionary


#Reads the body of the input tag whose opening tag ends at start and returns the position after its closing tag;
#a tag that is never closed takes the rest of the source.
static func _read_input(line: EventLine, source: String, tag: String, start: int) -> int:
	var end: int = source.find("[/" + tag + "]", start)
	var body: String = source.substr(start) if end < 0 else source.substr(start, end - start)
	match tag.to_lower():
		"choose":
			if body.contains("|"):
				for option: String in body.split("|"):
					line.choices.append(option.strip_edges())
			else:
				line.pick = StringName(body.strip_edges().to_lower())
		"type":
			var parts: PackedStringArray = body.split("|")
			line.type_var = StringName(parts[0].replace("{", "").replace("}", "").strip_edges())
			line.type_rule = parts[1].strip_edges() if parts.size() > 1 else ""
		_:
			line.click = StringName(body.strip_edges())
	return source.length() if end < 0 else end + tag.length() + 3


#Appends a piece of text with its variables filled; it joins the last segment when the glitch value is the same.
static func _push(line: EventLine, piece: String, glitch: StringName, vars: Dictionary) -> void:
	if piece == "":
		return
	var shown: String = _fill(piece, vars)
	if not line.segments.is_empty() and line.segments[-1]["glitch"] == glitch:
		line.segments[-1]["text"] = String(line.segments[-1]["text"]) + shown
	else:
		line.segments.append({"text": shown, "glitch": glitch})


#Each {name} that vars holds a non-empty value for is replaced; a null or empty value leaves {name} as written.
static func _fill(piece: String, vars: Dictionary) -> String:
	var out: String = ""
	var done: int = 0
	for hit: RegExMatch in _regex(_VAR).search_all(piece):
		var word: String = hit.get_string(1)
		var value: Variant = vars.get(word, vars.get(StringName(word)))
		var filled: String = "" if value == null else str(value)
		out += piece.substr(done, hit.get_start() - done) + (filled if filled != "" else hit.get_string())
		done = hit.get_end()
	return out + piece.substr(done)


#Collapses whitespace runs, trims both ends of the line and drops the segments left empty.
static func _tidy(line: EventLine) -> void:
	if line.segments.is_empty():
		return
	for segment: Dictionary in line.segments:
		segment["text"] = _regex(_SPACE).sub(String(segment["text"]), " ", true)
	line.segments[0]["text"] = String(line.segments[0]["text"]).lstrip(" ")
	line.segments[-1]["text"] = String(line.segments[-1]["text"]).rstrip(" ")
	var kept: Array[Dictionary] = []
	for segment: Dictionary in line.segments:
		if String(segment["text"]) != "":
			kept.append(segment)
	line.segments = kept


static func _regex(pattern: String) -> RegEx:
	if not _rx.has(pattern):
		_rx[pattern] = RegEx.create_from_string(pattern)
	return _rx[pattern] as RegEx
