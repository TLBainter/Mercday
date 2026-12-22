class_name MapWallGates extends RefCounted
#Gates in the stone walls, read once from the baked wall_gates.json. Each gate owns a corridor of wall blocks that a
#walk may cross only while that gate is open. The reader (gate id -> bool) decides the open state; with no reader every
#gate is closed. bits() holds one bit per gate in file order, set while the gate is open; a forced bits value read in
#its place measures any gate state. refresh() writes the open amount of each gate to the GATE row of MapGroupState.

const FILE: String = "wall_gates.json"

static var _loaded: bool = false
static var _ids: PackedStringArray = PackedStringArray()
static var _numbers: PackedInt32Array = PackedInt32Array()
static var _pts: PackedVector2Array = PackedVector2Array()
#block index -> row index of the gate whose corridor holds the block
static var _cells: Dictionary = {}
static var _reader: Callable = Callable()


#Reads the baked gate table on the first call; a missing or malformed file leaves no gates.
static func load() -> void:
	_ensure()


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var data: Variant = MapData.read_json(MapData.BAKED_DIR + FILE)
	var rows: Variant = (data as Dictionary).get("gates", []) if data is Dictionary else []
	if not (rows is Array):
		return
	for row: Variant in rows as Array:
		if not (row is Dictionary):
			continue
		var d: Dictionary = row
		var i: int = _ids.size()
		_ids.append(String(d.get("id", "")))
		_numbers.append(int(d.get("number", i + 1)))
		var pt: Variant = d.get("pt", [])
		var has_pt: bool = pt is Array and (pt as Array).size() >= 2
		_pts.append(Vector2(float((pt as Array)[0]), float((pt as Array)[1])) if has_pt else Vector2(-1.0, -1.0))
		for c: Variant in d.get("cells", []) as Array:
			if c is Array and (c as Array).size() >= 2:
				_cells[int((c as Array)[1]) * MapConst.BLOCKS_X + int((c as Array)[0])] = i


static func count() -> int:
	_ensure()
	return _ids.size()


#Gate ids in file order.
static func ids() -> PackedStringArray:
	_ensure()
	return _ids.duplicate()


#Id of the gate whose corridor holds block (z * grid width + x), "" off every corridor.
static func gate_id_at(block: int) -> String:
	_ensure()
	var i: Variant = _cells.get(block, null)
	return _ids[int(i)] if i != null else ""


#Gate number of gate_id, 0 for an unknown id.
static func number_of(gate_id: String) -> int:
	_ensure()
	var i: int = _ids.find(gate_id)
	return _numbers[i] if i >= 0 else 0


#Centre of the gate at row index i in image px, Vector2(-1, -1) for an unknown row.
static func point_of(i: int) -> Vector2:
	_ensure()
	return _pts[i] if i >= 0 and i < _pts.size() else Vector2(-1.0, -1.0)


#One bit per gate in file order (bit 0 = the first row), set while the reader holds the gate open.
static func bits() -> int:
	_ensure()
	var out: int = 0
	if not _reader.is_valid():
		return out
	for i: int in _ids.size():
		if bool(_reader.call(_ids[i])):
			out |= 1 << i
	return out


#True when gate_id is open: under forced when it is 0 or more, else under the reader.
static func is_open(gate_id: String, forced: int = -1) -> bool:
	_ensure()
	var i: int = _ids.find(gate_id)
	if i < 0:
		return false
	if forced >= 0:
		return ((forced >> i) & 1) == 1
	return _reader.is_valid() and bool(_reader.call(gate_id))


#True when block lies on the corridor of a gate open under gates (a bits value).
static func passes(block: int, gates: int) -> bool:
	if gates <= 0:
		return false
	_ensure()
	var i: Variant = _cells.get(block, null)
	return i != null and ((gates >> int(i)) & 1) == 1


#Sets the open state source (gate id -> bool) and refreshes the gate rows; an unset Callable closes every gate.
static func set_reader(reader: Callable) -> void:
	_reader = reader
	refresh()


#The open state source set by set_reader; an unset Callable when none is set.
static func reader() -> Callable:
	return _reader


#Writes 1.0 for an open gate and 0.0 for a closed one to CH_LIFT of the GATE row, column = gate number.
static func refresh() -> void:
	_ensure()
	var open: int = bits()
	for i: int in _ids.size():
		MapGroupState.set_channel(MapGroupState.Kind.GATE, _numbers[i], MapGroupState.CH_LIFT,
			1.0 if ((open >> i) & 1) == 1 else 0.0)
