class_name GuildZoom
extends Node

#Close zoom over the placed guild hall: lets the camera zoom to CAP_ZOOM near the hall, fades the roofs out and drops
#the front walls once the view is close, and then takes the map tool slot so hover and click name the nearest piece.

signal piece_hovered(key: String)
signal piece_clicked(key: String)

const NODE_NAME: String = "GuildZoom"
const TOKEN: StringName = &"guild_zoom"
const CAP_ZOOM: float = 3.0
const CAP_RADIUS_PX: float = 240.0
const ROOFLESS_ZOOM: float = 2.8
const ROOF_RADIUS_PX: float = 300.0
const ROOF_FADE_S: float = 0.45
#Roof fade above which the pick takes the tool slot.
const PICK_FADE: float = 0.5
#Tiles past a piece rect edge a point still picks that piece.
const PICK_REACH_TILES: float = 1.0
const TILE_PX: float = GuildKitCommon.TILE * GuildKitCommon.SX

var view: MapView = null
var hall: GuildHall = null

var _u: float = 0.0
var _fade: float = 0.0
var _held: bool = false
var _hover: String = ""
var _lit_by_pick: bool = false


#Adds the zoom beside hall, once, and hooks the zoom cap into the camera of view; returns it, or null without a camera.
static func attach(map_view: MapView, guild_hall: GuildHall) -> GuildZoom:
	var camera: MapCamera = map_view.camera() if map_view != null else null
	if camera == null or guild_hall == null or guild_hall.get_parent() == null:
		return null
	var parent: Node = guild_hall.get_parent()
	var found: GuildZoom = parent.get_node_or_null(NODE_NAME) as GuildZoom
	if found != null:
		return found
	var out: GuildZoom = GuildZoom.new()
	out.name = NODE_NAME
	out.view = map_view
	out.hall = guild_hall
	parent.add_child(out)
	return out


#Image px of the placed hall centre; Vector2.INF while the hall is unplaced.
static func centre() -> Vector2:
	if not GuildHallState.is_placed():
		return Vector2.INF
	return GuildHallMarker.centre_of(GuildHallState.origin())


#Zoom cap at img: CAP_ZOOM within CAP_RADIUS_PX of the placed hall centre, else default_cap.
static func cap_at(img: Vector2, default_cap: float) -> float:
	var c: Vector2 = centre()
	if c == Vector2.INF or img.distance_to(c) > CAP_RADIUS_PX:
		return default_cap
	return maxf(default_cap, CAP_ZOOM)


#Whether a camera at zoom z aimed at img shows the hall roofless.
static func wants_roofless(img: Vector2, z: float) -> bool:
	var c: Vector2 = centre()
	return c != Vector2.INF and z >= ROOFLESS_ZOOM - MapConst.ZOOM_SNAP and img.distance_to(c) <= ROOF_RADIUS_PX


#Key of the drawn piece nearest img, grounds and corridors aside: a rect holding img wins, the smallest on a tie;
#empty when no piece lies within PICK_REACH_TILES.
static func piece_at(img: Vector2) -> String:
	if not GuildHallState.is_placed() or img.x < 0.0:
		return ""
	var tile: Vector2 = (img - Vector2(GuildHallState.origin())) / TILE_PX
	var all: Dictionary = GuildHall.specs()
	var best: String = ""
	var best_d: float = PICK_REACH_TILES
	var best_area: int = 0
	for key: Variant in all:
		var k: String = str(key)
		if k == GuildHall.KEY_GROUNDS or k == GuildHall.KEY_HALLS:
			continue
		for r: Rect2i in (all[key] as Dictionary)["rects"] as Array[Rect2i]:
			var d: float = _rect_dist(Rect2(r), tile)
			var area: int = r.get_area()
			if d < best_d - 0.0001 or (best != "" and absf(d - best_d) <= 0.0001 and area < best_area):
				best = k
				best_d = d
				best_area = area
	return best


static func _rect_dist(r: Rect2, p: Vector2) -> float:
	var q: Vector2 = p.clamp(r.position, r.end)
	return p.distance_to(q)


func _ready() -> void:
	var camera: MapCamera = view.camera()
	camera.zoom_cap_hook = cap_at
	camera.moved.connect(_wake)
	GuildHallState.changed_hooks.append(_on_hall)
	GuildBuild.changed_hooks.append(_wake)
	_wake()


func _exit_tree() -> void:
	GuildHallState.changed_hooks.erase(_on_hall)
	GuildBuild.changed_hooks.erase(_wake)
	if view == null or not is_instance_valid(view):
		return
	_held = MapRenderGate.hold(view.gate(), TOKEN, _held, false)
	_release()
	var camera: MapCamera = view.camera()
	if camera != null and camera.zoom_cap_hook == cap_at:
		camera.zoom_cap_hook = Callable()


func fade() -> float:
	return _fade


func is_picking() -> bool:
	return view != null and view.active_tool() == self


func _wake() -> void:
	set_process(true)


func _on_hall() -> void:
	var camera: MapCamera = view.camera()
	if camera != null:
		camera.cap_changed()
	_wake()


func _process(dt: float) -> void:
	step(minf(dt, MapCamera.DT_MAX))


#Finishes the roof fade at once.
func settle() -> void:
	step(ROOF_FADE_S)


#Moves the fade one frame of dt s toward the camera's wish; stops processing once it rests.
func step(dt: float) -> void:
	var camera: MapCamera = view.camera()
	var want: float = 1.0 if camera != null and wants_roofless(camera.target(), camera.zoom()) else 0.0
	_u = move_toward(_u, want, dt / ROOF_FADE_S)
	if absf(_u - want) < 0.0001:
		_u = want
	_fade = MapEase.ease_in_out_quad(_u)
	if hall != null and is_instance_valid(hall):
		hall.set_roof_fade(_fade)
	var resting: bool = _u == want
	_held = MapRenderGate.hold(view.gate(), TOKEN, _held, not resting)
	if _fade > PICK_FADE and view.active_tool() == null:
		view.set_tool(self)
	elif _fade <= PICK_FADE:
		_release()
	if resting:
		set_process(false)


func _release() -> void:
	if view != null and view.active_tool() == self:
		view.set_tool(null)
	_set_hover("")


#MapView tool seam: the ground point under the cursor, or (-1, -1) once the cursor leaves the map.
func hover(img: Vector2) -> void:
	_set_hover(piece_at(img))


func click(img: Vector2) -> void:
	var key: String = piece_at(img)
	_set_hover(key)
	if key != "":
		piece_clicked.emit(key)


func _set_hover(key: String) -> void:
	if key == _hover:
		return
	_hover = key
	if hall != null and is_instance_valid(hall):
		if key != "":
			hall.highlight(StringName(key))
			_lit_by_pick = true
		elif _lit_by_pick:
			hall.highlight(&"")
			_lit_by_pick = false
	piece_hovered.emit(key)
