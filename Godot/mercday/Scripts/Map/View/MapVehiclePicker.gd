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

#The pose of the nearest linked vehicle within its hit radius of band_px; {} none.
func hit_pose(band_px: Vector2) -> Dictionary:
	var best: Dictionary = {}
	if _sim == null or _camera == null or _view == null:
		return best
	var best_d: float = INF
	for p: Dictionary in _sim.poses():
		if int(p.get("entry_id", -1)) < 0:
			continue
		var at: Variant = screen_point(p["img"], StringName(p.get("kind", &"")))
		if at == null:
			continue
		var r: float = MapVehicleConst.HIT_PX_TRAIN if StringName(p.get("kind", &"")) == &"train" else MapVehicleConst.HIT_PX_COACH
		var d: float = (at as Vector2).distance_to(band_px)
		if d <= r and d < best_d:
			best = p
			best_d = d
	return best

#The entry_id of the hit_pose vehicle; -1 none.
func hit(band_px: Vector2) -> int:
	return int(hit_pose(band_px).get("entry_id", -1))

#World point of a vehicle of kind at img: the ground (else the water plane), lifted onto rails or decks by decks.
func world_of(img: Vector2, kind: StringName = &"") -> Vector3:
	return MapSpace.img_to_world(img, MapVehicleGround.lift(decks, img, kind, MapSpace.ground_y(ground, img)))

#Band px of an image point on the ground, or null behind the camera.
func screen_point(img: Vector2, kind: StringName = &"") -> Variant:
	var world: Vector3 = world_of(img, kind)
	if _camera.is_position_behind(world):
		return null
	var off: Vector2 = _container.position if _container != null else Vector2.ZERO
	return _camera.unproject_position(world) * _view.render_scale + off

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
	var r: Rect2 = _camera.view_rect_img().grow(MapVehicleConst.HIT_PX_TRAIN) if _camera != null else Rect2()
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
