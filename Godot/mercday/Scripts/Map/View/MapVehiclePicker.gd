class_name MapVehiclePicker extends Node
#Hover and click on party-linked vehicles (entry_id >= 0) in band px, the MapView local space.
#The timer runs only while the mouse is over the map and a linked vehicle is in the camera window: at POLL_S when the
#map shows unlocked with no menu, else at SLOW_S with no hover, only to notice the change (MapView has no such signal).
#MapView._pick asks hit_pose first, so a vehicle hit takes the hover and the click.

signal hovered(entry_id: int)
signal clicked(entry_id: int)

const SLOW_S: float = 0.5

#Ground y at an image point; unset at setup takes MapView.picker().surface_y, else the water plane.
var ground: Callable = Callable()
var decks: MapVehicleGround = null
#Callable(band_px) -> pose Dictionary read by hover and click; unset reads hit_pose.
var hit_source: Callable = Callable()
var _view: MapView = null
var _camera: MapCamera = null
var _sim: MapVehicleSim = null
var _container: Control = null
var _timer: Timer = null
var _hover: int = -1
var _inside: bool = false
var _open: bool = false
var _press: Vector2 = Vector2.ZERO

func _ready() -> void:
	set_process(false)
	refresh()

func setup(view: MapView, camera: MapCamera, sim: MapVehicleSim) -> void:
	_view = view
	_camera = camera
	_sim = sim
	if not ground.is_valid() and view.picker() != null:
		ground = view.picker().surface_y
	_container = view.get_node_or_null("Container") as Control
	if _timer == null:
		_timer = Timer.new()
		_timer.wait_time = MapVehicleConst.POLL_S
		_timer.timeout.connect(_poll)
		add_child(_timer)
	view.mouse_entered.connect(_on_mouse.bind(true))
	view.mouse_exited.connect(_on_mouse.bind(false))
	view.gui_input.connect(_on_gui_input)
	sim.poses_changed.connect(refresh)
	camera.view_rect_changed.connect(refresh.unbind(1))

#The pose of the nearest linked vehicle within its hit radius of band_px; {} none. Kinds drawn by cards are left to the
#card picker.
func hit_pose(band_px: Vector2) -> Dictionary:
	var best: Dictionary = {}
	if _sim == null or _camera == null or _view == null:
		return best
	var best_d: float = INF
	for p: Dictionary in _sim.poses():
		if not pickable(p):
			continue
		var kind: StringName = StringName(p.get("kind", &""))
		var at: Variant = screen_point(p["img"], kind, float(p.get("alt_y", NAN)), int(p.get("id", -1)))
		if at == null:
			continue
		var r: float = hit_px(kind)
		var d: float = (at as Vector2).distance_to(band_px)
		if d <= r and d < best_d:
			best = p
			best_d = d
	return best

#A linked pose of a kind this picker hits; kinds drawn by cards are not.
static func pickable(p: Dictionary) -> bool:
	return int(p.get("entry_id", -1)) >= 0 and not MapMoverKinds.cards(StringName(p.get("kind", &"")))

#Hit radius in band px for a vehicle of kind (MapMoverKinds); 0 for a kind without a row.
static func hit_px(kind: StringName) -> float:
	return MapMoverKinds.hit_px(kind)

#The entry_id of the hit_source (else hit_pose) pose; -1 none or a card hit (one carrying gk).
func hit(band_px: Vector2) -> int:
	var h: Dictionary = hit_source.call(band_px) if hit_source.is_valid() else hit_pose(band_px)
	return -1 if h.has("gk") else int(h.get("entry_id", -1))

#World point of a vehicle of kind at img: the ground (else the water plane), lifted onto rails or decks by decks;
#a given alt_y wins. Vehicle id adds the nation or group hover lift the vehicle shader draws.
func world_of(img: Vector2, kind: StringName = &"", alt_y: float = NAN, id: int = -1) -> Vector3:
	var lift: float = MapCardPicker.lift_of(MapData.lift_byte_at_img(img), MapGroupState.Kind.VEHICLE, mini(id + 1, 255))
	if not is_nan(alt_y):
		return MapSpace.img_to_world(img, alt_y + lift)
	return MapSpace.img_to_world(img, MapVehicleGround.lift(decks, img, kind, MapSpace.ground_y(ground, img)) + lift)

#Band px of a vehicle of kind at an image point (world_of), or null behind the camera.
func screen_point(img: Vector2, kind: StringName = &"", alt_y: float = NAN, id: int = -1) -> Variant:
	return band_point(world_of(img, kind, alt_y, id))

#Band px of a world point, or null behind the camera.
func band_point(world: Vector3) -> Variant:
	var at: Variant = MapCurve.screen_point(_camera, world)
	if at == null:
		return null
	var off: Vector2 = _container.position if _container != null else Vector2.ZERO
	return (at as Vector2) * _view.render_scale + off

#Starts, slows or stops the poll timer for the current mouse, lock, menu, visibility and window state.
func refresh() -> void:
	if _timer == null or not _timer.is_inside_tree():
		return
	var live: bool = _inside and _view != null and _linked_in_window()
	_open = live and not _view.is_locked() and not _view.is_menu_open() and _view.is_visible_in_tree()
	_timer.wait_time = MapVehicleConst.POLL_S if _open else SLOW_S
	if live and _timer.is_stopped():
		_timer.start()
	elif not live and not _timer.is_stopped():
		_timer.stop()
	if not _open:
		_set_hover(-1)

func _linked_in_window() -> bool:
	var r: Rect2 = _camera.view_rect_img().grow(MapVehicleConst.HIT_PX_AIRSHIP) if _camera != null else Rect2()
	for p: Dictionary in _sim.poses():
		if int(p.get("entry_id", -1)) >= 0 and (not r.has_area() or r.has_point(p["img"])):
			return true
	return false

func _poll() -> void:
	refresh()
	if _open:
		_set_hover(hit(_view.get_local_mouse_position()))

func _on_mouse(on: bool) -> void:
	_inside = on
	refresh()

func _on_gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or mb.button_index != MapCameraInput.DRAG_BUTTON or _view.is_locked():
		return
	if mb.pressed:
		_press = mb.position
		return
	if mb.position.distance_to(_press) > MapView.CLICK_SLOP:
		return
	var id: int = hit(mb.position)
	if id >= 0:
		clicked.emit(id)

func _set_hover(id: int) -> void:
	if id == _hover:
		return
	_hover = id
	hovered.emit(id)
	if _view != null:
		_view.repick()
