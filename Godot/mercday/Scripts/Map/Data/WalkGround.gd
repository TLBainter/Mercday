class_name WalkGround extends RefCounted
#Where a party on foot may stand and what each step costs, over raw block grids the caller passes (the baker and the
#runtime share it). Grids are block-sized byte arrays keyed by KEYS; block_level is required, a missing other grid reads
#as all zero, and settle_level and route_level are laid over block_level when passed. Rail bed cells are walkable
#path ground. gate_hook(block) -> bool opens wall cells of a gate corridor; unset, every wall cell is closed.

const KEYS: PackedStringArray = ["river_mask", "pond_mask", "wall_occ", "fort_occ", "palisade_occ", "trail_mask",
	"block_level", "settle_level", "route_level", "bridge_occ", "occupancy", "block_nation", "rail_mask"]
const LEVEL_BITS: int = 63
const OCC_BUILDING: int = 1
const OCC_STREET: int = 2
const OCC_RESERVED: int = 3
const WALL_CELL: int = 3
const RAIL_BED: int = 2
const DECK: int = 1
const WATER_TERRACE: int = 7
const STEP_RAMPED: int = 1
const STEP_ON_PATH: int = 2
#Values of the ground cache and of kind(): an open value ors the step flags and the terrace shifted by
#CELL_TERRACE_SHIFT into CELL_OPEN; a gate value marks a wall block that only an open gate corridor lets a party
#stand on, read live on every search.
const CELL_OPEN: int = 4
const CELL_CLOSED: int = 8
const CELL_GATE: int = 16
const CELL_TERRACE_SHIFT: int = 8


#Ground value of every block read so far, two bytes per block (value code and terrace), filled on first read; a gate
#block is never held. The cache writes its own arrays, so a write never copies them.
class Cells extends RefCounted:
	var _code: PackedByteArray = PackedByteArray()
	var _ter: PackedByteArray = PackedByteArray()

	func _init(count: int) -> void:
		_code.resize(count)
		_code.fill(0)
		_ter.resize(count)

	#CELL_CLOSED, CELL_GATE, or CELL_OPEN ored with the step flags and the shifted terrace of block j of ground.
	func value(ground: WalkGround, j: int) -> int:
		var c: int = _code[j]
		if c == 0:
			c = ground.kind(j)
			if c == CELL_GATE:
				return c
			if c == CELL_OPEN:
				c |= ground.step_flags(j)
				_ter[j] = ground.terrace(j)
			_code[j] = c
		if c < CELL_CLOSED:
			return c | (_ter[j] << CELL_TERRACE_SHIFT)
		return c

	func held(j: int) -> bool:
		return _code[j] != 0

	func bytes() -> int:
		return _code.size() + _ter.size()


var w: int = 0
var h: int = 0
var exempt: bool = false
var km_per_block: float = MapConst.km(float(MapConst.BLOCK_PX))
var gate_hook: Callable = Callable()

var _level: PackedByteArray = PackedByteArray()
var _grids: Dictionary = {}
var _river: PackedByteArray
var _pond: PackedByteArray
var _wall: PackedByteArray
var _fort: PackedByteArray
var _palisade: PackedByteArray
var _trail: PackedByteArray
var _deck: PackedByteArray
var _occ: PackedByteArray
var _nation: PackedByteArray
var _rail: PackedByteArray
var _cells: Cells = null


func _init(grids: Dictionary, width: int, height: int) -> void:
	w = width
	h = height
	var n: int = w * h
	for key: String in KEYS:
		var a: PackedByteArray = grids.get(key, PackedByteArray()) as PackedByteArray
		if a.size() != n:
			a = PackedByteArray()
			a.resize(n)
			a.fill(0)
		_grids[key] = a
	_level = _grids["block_level"]
	for key: String in ["settle_level", "route_level"]:
		if grids.has(key):
			_level = MapData.merge_levels(_level, _grids[key])
	_river = _grids["river_mask"]
	_pond = _grids["pond_mask"]
	_wall = _grids["wall_occ"]
	_fort = _grids["fort_occ"]
	_palisade = _grids["palisade_occ"]
	_trail = _grids["trail_mask"]
	_deck = _grids["bridge_occ"]
	_occ = _grids["occupancy"]
	_nation = _grids["block_nation"]
	_rail = _grids["rail_mask"]


#The baked map grids, or null when block_level is not baked; the loaded block_level already carries both overlays.
static func from_map() -> WalkGround:
	var level: Image = MapData.baked_image(&"block_level")
	if level == null:
		return null
	var grids: Dictionary = {}
	for key: String in KEYS:
		var img: Image = MapData.baked_image(StringName(key))
		if img != null and img.get_size() == level.get_size() and key != "settle_level" and key != "route_level":
			grids[key] = img.get_data()
	return WalkGround.new(grids, level.get_width(), level.get_height())


#Terrace count of a block_level code; pond and trail bits are ignored, water and sea bed read as WATER_TERRACE.
static func terrace_of(code: int) -> int:
	var c: int = code & LEVEL_BITS
	if c >= MapConst.LEVEL_SHORE + 1:
		return c + MapConst.LEVEL_TERRACE_OFFSET
	if c == MapConst.LEVEL_SHORE or c == MapConst.LEVEL_RIVER_FLOOR:
		return MapConst.RIVER_FLOOR_TERRACES
	return WATER_TERRACE


func level_of(j: int) -> int:
	return _level[j]


func terrace(j: int) -> int:
	return terrace_of(_level[j])


func nation_of(j: int) -> int:
	return _nation[j] & MapData.NATION_MASK


func walkable(j: int) -> bool:
	var k: int = kind(j)
	return k == CELL_OPEN or (k == CELL_GATE and gate_hook.is_valid() and bool(gate_hook.call(j)))


#CELL_OPEN, CELL_CLOSED, or CELL_GATE for a wall block that only an open gate corridor lets a party stand on.
func kind(j: int) -> int:
	if j < 0 or j >= _level.size():
		return CELL_CLOSED
	var deck: bool = _deck[j] == DECK
	if not deck and ((_level[j] & LEVEL_BITS) < MapConst.LEVEL_SHORE or _river[j] != 0 or _pond[j] != 0):
		return CELL_CLOSED
	if _occ[j] == OCC_BUILDING or _occ[j] == OCC_RESERVED or _fort[j] != 0 or _palisade[j] != 0:
		return CELL_CLOSED
	return CELL_GATE if _wall[j] == WALL_CELL else CELL_OPEN


#The ground cache of these grids, made on first use and held while the ground lives.
func cells() -> Cells:
	if _cells == null:
		_cells = Cells.new(w * h)
	return _cells


func on_path(j: int) -> bool:
	return ramped(j) or _rail[j] == RAIL_BED


#A trail, street or deck block, which carries a path across a terrace rise; a rail bed is a path on the level only.
func ramped(j: int) -> bool:
	return _trail[j] != 0 or _occ[j] == OCC_STREET or _deck[j] == DECK


#Path bits of block j: STEP_RAMPED when ramped, STEP_ON_PATH when on path.
func step_flags(j: int) -> int:
	var ramp: bool = _trail[j] != 0 or _occ[j] == OCC_STREET or _deck[j] == DECK
	return (STEP_RAMPED if ramp else 0) | (STEP_ON_PATH if ramp or _rail[j] == RAIL_BED else 0)


#A step is on path when both blocks are and, across a rise, both are ramped; off path it pays by the terrace rise.
func step_cost(a: int, b: int) -> float:
	var rise: int = terrace(b) - terrace(a)
	return FootCost.step_cost(_step_km(a, b), _path_step(a, b, rise), rise, exempt)


func step_part(a: int, b: int) -> String:
	var rise: int = terrace(b) - terrace(a)
	return FootCost.kind_of(_path_step(a, b, rise), rise)


#A search over these grids and their ground cache, with on-path km as the heuristic floor and map image px points.
func search() -> GridWalkSearch:
	var s: GridWalkSearch = GridWalkSearch.new(w, h)
	s.ground = self
	s.cells = cells()
	s.unit = km_per_block
	s.cell_px = float(MapConst.BLOCK_PX)
	s.heuristic_rate = 1.0
	return s


func _path_step(a: int, b: int, rise: int) -> bool:
	if rise == 0:
		return on_path(a) and on_path(b)
	return ramped(a) and ramped(b)


func _step_km(a: int, b: int) -> float:
	return km_per_block * (1.0 if a % w == b % w or a - a % w == b - b % w else sqrt(2.0))
