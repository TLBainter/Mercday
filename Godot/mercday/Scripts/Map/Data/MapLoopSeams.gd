class_name MapLoopSeams extends RefCounted
#Map loop files whose baked fade-in, fade-out or wrap click would be heard at every wrap, from TSVs/MapLoopSeams.tsv:
#File (the file name) with Head Sec and Tail Sec, the seconds of faded head and tail to skip. A listed file starts at a
#random offset inside its play window (head to the wrap point) and, once a lane passes the wrap point, plays again from
#its head on a second player crossfaded at equal power over the lane's crossfade, so the faded tail and the wrap are
#never heard. A file missing there loops as it is; take a file out once it loops cleanly.

const TSV_PATH: String = "res://TSVs/MapLoopSeams.tsv"

static var _seams: Dictionary = {}
static var _loaded: bool = false
static var _errors: PackedStringArray = PackedStringArray()


#File name -> Vector2(head, tail) seconds, read once.
static func seams() -> Dictionary:
	if not _loaded:
		_loaded = true
		_seams = from_rows(TsvReader.load_header_rows(TSV_PATH), _errors)
	return _seams


#Rows the table could not read, by line.
static func errors() -> PackedStringArray:
	seams()
	return _errors


static func from_rows(raw: Array[Dictionary], errors_out: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for d: Dictionary in raw:
		var line: int = int(d.get("_row", 0))
		var file: String = String(d.get("File", "")).strip_edges()
		var head_text: String = String(d.get("Head Sec", "")).strip_edges()
		var tail_text: String = String(d.get("Tail Sec", "")).strip_edges()
		if file.is_empty() or not head_text.is_valid_float() or not tail_text.is_valid_float():
			errors_out.append("MapLoopSeams line %d: a row needs a File, Head Sec and Tail Sec" % line)
			continue
		out[file] = Vector2(maxf(float(head_text), 0.0), maxf(float(tail_text), 0.0))
	return out


static func listed(path: String) -> bool:
	return seams().has(path.get_file())


#Playback position past which a lane with a crossfade of lead seconds (plus its step) starts the file again from its
#head: length - tail - lead, never under the head; -1 for a file not listed.
static func wrap_at(path: String, length: float, lead: float) -> float:
	if not listed(path):
		return -1.0
	var s: Vector2 = seams()[path.get_file()]
	return maxf(length - s.y - lead, s.x)


#Head seconds a self-crossfade starts the file at; 0 for a file not listed.
static func head(path: String) -> float:
	return seams()[path.get_file()].x if listed(path) else 0.0


#Start offset for a random draw u (0..1): inside head to wrap_at for a listed file, else anywhere in length.
static func start_at(path: String, length: float, lead: float, u: float) -> float:
	if not listed(path):
		return u * length
	return lerpf(head(path), wrap_at(path, length, lead), clampf(u, 0.0, 1.0))


#True once pos has passed the wrap point of a listed file.
static func wraps(path: String, pos: float, length: float, lead: float) -> bool:
	var at: float = wrap_at(path, length, lead)
	return at >= 0.0 and pos >= at
