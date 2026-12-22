class_name MapStormPhases extends RefCounted
#Storm phase matrix from TSVs/MapStormPhases.tsv: one row per From phase (Start, Middle, Heighten, Fade, End; the row
#index is the phase number) holding the chance of each next phase, Min Hours in the phase before its first roll and the
#intensity Target a storm in it eases toward. Before normalising, Middle and Heighten weigh times feed, Fade times drag
#and End times kill times 1 / (1 + (mass / Mass Ref)^2), so a large storm rarely ends. End holds once reached.

const PATH: String = "res://TSVs/MapStormPhases.tsv"
const NAMES: PackedStringArray = ["Start", "Middle", "Heighten", "Fade", "End"]
const START: int = 0
const MIDDLE: int = 1
const HEIGHTEN: int = 2
const FADE: int = 3
const END: int = 4
const MASS_REF: float = 0.5

static var _shared: MapStormPhases = null

#Per From phase: chance of each next phase, in NAMES order.
var chances: Array[PackedFloat32Array] = []
var min_hours: PackedInt32Array = PackedInt32Array()
var targets: PackedFloat32Array = PackedFloat32Array()
var errors: PackedStringArray = PackedStringArray()
var _w: PackedFloat32Array = PackedFloat32Array()


static func shared() -> MapStormPhases:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(PATH))
	return _shared


static func from_rows(rows: Array[Dictionary]) -> MapStormPhases:
	var out: MapStormPhases = MapStormPhases.new()
	out._w.resize(NAMES.size())
	for k: int in NAMES.size():
		var stay: PackedFloat32Array = PackedFloat32Array()
		stay.resize(NAMES.size())
		stay[k] = 1.0
		out.chances.append(stay)
	out.min_hours.resize(NAMES.size())
	out.targets.resize(NAMES.size())
	var seen: Dictionary = {}
	for d: Dictionary in rows:
		var from: int = NAMES.find(String(d.get("From", "")).strip_edges().capitalize())
		var line: int = int(d.get("_row", 0))
		if from < 0:
			out.errors.append("line %d: From must be one of %s" % [line, ", ".join(NAMES)])
			continue
		var row: PackedFloat32Array = PackedFloat32Array()
		for name: String in NAMES:
			row.append(maxf(0.0, _num(d, name)))
		out.chances[from] = row
		out.min_hours[from] = maxi(0, int(_num(d, "Min Hours")))
		out.targets[from] = clampf(_num(d, "Target"), 0.0, 1.0)
		seen[from] = true
	for k: int in NAMES.size():
		if not seen.has(k):
			out.errors.append("no %s row" % NAMES[k])
	return out


static func _num(d: Dictionary, col: String) -> float:
	var s: String = String(d.get(col, "")).strip_edges()
	return s.to_float() if s.is_valid_float() else 0.0


func row_sum(from: int) -> float:
	var total: float = 0.0
	for v: float in chances[from]:
		total += v
	return total


#1 / (1 + (mass / MASS_REF)^2).
static func end_scale(mass: float) -> float:
	var m: float = maxf(mass, 0.0) / MASS_REF
	return 1.0 / (1.0 + m * m)


#Next phase chances from phase from, normalised to sum 1; a row whose weights all vanish keeps the phase.
func weights(from: int, feed: float, drag: float, kill: float, mass: float) -> PackedFloat32Array:
	var total: float = _fill(from, feed, drag, kill, mass)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(_w.size())
	if total <= 0.0:
		out[from] = 1.0
		return out
	for k: int in out.size():
		out[k] = _w[k] / total
	return out


#Phase after one hourly roll (0..1) of a storm age hours into phase from; from until Min Hours have passed, and End
#always.
func next_phase(from: int, age: int, feed: float, drag: float, kill: float, mass: float, roll: float) -> int:
	if from == END or age < min_hours[from]:
		return from
	var total: float = _fill(from, feed, drag, kill, mass)
	if total <= 0.0:
		return from
	var at: float = roll * total
	var acc: float = 0.0
	for k: int in _w.size():
		acc += _w[k]
		if at < acc:
			return k
	return from


#Weighted row of from into _w; returns its total.
func _fill(from: int, feed: float, drag: float, kill: float, mass: float) -> float:
	var row: PackedFloat32Array = chances[from]
	_w[START] = row[START]
	_w[MIDDLE] = row[MIDDLE] * feed
	_w[HEIGHTEN] = row[HEIGHTEN] * feed
	_w[FADE] = row[FADE] * drag
	_w[END] = row[END] * kill * end_scale(mass)
	return _w[START] + _w[MIDDLE] + _w[HEIGHTEN] + _w[FADE] + _w[END]


func target(phase: int) -> float:
	return targets[clampi(phase, START, END)]
