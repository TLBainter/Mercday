class_name GuildHallState
extends RefCounted

#Where the guild hall stands: the single source every home reader asks. Before the hall is placed the anchor
#settlement stands in, so headless readers always get a point. A placed hall never moves; clear() serves tests.

const VERSION: int = 1
const ANCHOR_PLACE: String = GenConstants.GUILD_HOME
const ANCHOR_NATION: String = GenConstants.GUILD_HOME_NATION
const DEFAULT_SEED: int = 7291

#Callables run after every change, with no arguments.
static var changed_hooks: Array[Callable] = []

static var _placed: bool = false
static var _origin: Vector2i = Vector2i.ZERO
static var _img: Vector2 = Vector2.ZERO
static var _lo: int = 0
static var _hi: int = 0
static var _nation: int = 0
static var _group: int = 0
static var _place_name: String = ""
static var _seed: int = DEFAULT_SEED
static var _link: Dictionary = {}
static var _paths: Dictionary = {}
static var _revision: int = 0


static func is_placed() -> bool:
	return _placed


#Top left of the reserve in image px.
static func origin() -> Vector2i:
	return _origin


#The Main Hall label point in image px; the anchor settlement label before placement.
static func img() -> Vector2:
	return _img if _placed else LocationPoint.home().img_px


static func level_lo() -> int:
	return _lo


static func level_hi() -> int:
	return _hi


#Nation id of the hall; the anchor nation before placement.
static func nation_id() -> int:
	if _placed:
		return _nation
	for i: int in range(1, MapNations.COUNT + 1):
		if MapNations.short_name_of(i) == ANCHOR_NATION:
			return i
	return 0


#Hover lift group (block_lift class) of the reserve centre; 0 when the hall never lifts.
static func group_id() -> int:
	return _group if _placed else 0


#World units the lift group of the hall stands raised this frame.
static func lift_px() -> float:
	return group_lift_px(group_id())


static func group_lift_px(group: int) -> float:
	return MapGroupState.get_channel(MapGroupState.Kind.NATION, group, MapGroupState.CH_LIFT) * MapConst.LIFT


#Hover lift group of the ground at image px p, in the class the map shaders and prop tags use.
static func group_at(p: Vector2) -> int:
	return BakeLiftGroups.lift_class(MapData.lift_byte_at_img(p))


static func nation_name() -> String:
	return MapNations.short_name_of(_nation) if _placed else ANCHOR_NATION


#The Locations row name the hall is known by.
static func place_name() -> String:
	return _place_name if _placed else ANCHOR_PLACE


#Seeds the default site pick; DEFAULT_SEED unless set.
static func hall_seed() -> int:
	return _seed


static func set_hall_seed(value: int) -> void:
	_seed = value


#The rail link record; empty while no link is planned.
static func link() -> Dictionary:
	return _link


#The walking paths record (GuildPaths.plan form); empty while no path is laid.
static func paths() -> Dictionary:
	return _paths


#Counts every change, so readers holding a copy of the home point know when to rebuild it.
static func revision() -> int:
	return _revision


#site: {origin: Vector2i, img: Vector2, lo, hi, nation} plus optional group, place_name, link and paths. False once placed.
static func place(site: Dictionary) -> bool:
	if _placed:
		push_warning("GuildHallState: the hall is already placed")
		return false
	_placed = true
	_origin = site.get("origin", Vector2i.ZERO) as Vector2i
	_img = site.get("img", Vector2(_origin)) as Vector2
	_lo = int(site.get("lo", 0))
	_hi = int(site.get("hi", _lo))
	_nation = int(site.get("nation", MapData.nation_at_img(_img)))
	_group = int(site.get("group", group_at(Vector2(_origin + GuildSites.RESERVE_CENTRE))))
	_place_name = str(site.get("place_name", ""))
	if _place_name == "":
		_place_name = nearest_place(_img)
	_link = (site.get("link", {}) as Dictionary).duplicate(true)
	_paths = (site.get("paths", {}) as Dictionary).duplicate(true)
	_changed()
	return true


static func set_link(record: Dictionary) -> void:
	_link = record.duplicate(true)
	_changed()


static func set_paths(record: Dictionary) -> void:
	_paths = record.duplicate(true)
	_changed()


static func clear() -> void:
	_placed = false
	_origin = Vector2i.ZERO
	_img = Vector2.ZERO
	_lo = 0
	_hi = 0
	_nation = 0
	_group = 0
	_place_name = ""
	_seed = DEFAULT_SEED
	_link = {}
	_paths = {}
	_changed()


static func to_dict() -> Dictionary:
	return {"version": VERSION, "placed": _placed, "origin": [_origin.x, _origin.y], "img": [_img.x, _img.y],
		"lo": _lo, "hi": _hi, "nation": _nation, "group": _group, "place_name": _place_name,
		"seed": _seed, "link": _link.duplicate(true), "paths": _paths.duplicate(true)}


#Replaces the state with a to_dict() result; a dict that was never placed leaves the hall unplaced.
static func from_dict(data: Dictionary) -> void:
	var seed_value: int = int(data.get("seed", DEFAULT_SEED))
	if not bool(data.get("placed", false)):
		clear()
		_seed = seed_value
		return
	var o: Array = data.get("origin", [0, 0]) as Array
	var p: Array = data.get("img", [0, 0]) as Array
	_placed = false
	_seed = seed_value
	place({"origin": Vector2i(int(o[0]), int(o[1])), "img": Vector2(float(p[0]), float(p[1])),
		"lo": int(data.get("lo", 0)), "hi": int(data.get("hi", 0)), "nation": int(data.get("nation", 0)),
		"group": int(data.get("group", group_at(Vector2(Vector2i(int(o[0]), int(o[1])) + GuildSites.RESERVE_CENTRE)))),
		"place_name": str(data.get("place_name", "")), "link": data.get("link", {}) as Dictionary,
		"paths": data.get("paths", {}) as Dictionary})


#Name of the plain settlement nearest img that has a Locations row; the anchor place when none qualifies.
static func nearest_place(at: Vector2) -> String:
	var ms: MapSettlements = MapSettlements.load_default()
	var best: String = ANCHOR_PLACE
	var best_d: float = INF
	for i: int in ms.count():
		var rec: Dictionary = ms.record(i)
		if bool(rec.get("ruin", false)) or String(rec.get("kind", "")) == "station":
			continue
		var name: String = ms.name_of(i)
		if not DataManager.locations.has(name):
			continue
		var d: float = at.distance_squared_to(Vector2(float(rec.get("label_x", 0)), float(rec.get("label_z", 0))))
		if d < best_d:
			best_d = d
			best = name
	return best


static func _changed() -> void:
	_revision += 1
	GuildHallCaches.reset_all()
	for hook: Callable in changed_hooks.duplicate():
		if hook.is_valid():
			hook.call()
