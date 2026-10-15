@tool
class_name MapView extends Control
#Root of the map band: wires camera, gate, layers, picker and highlight, routes input and applies the HUD lock.

signal hovered(kind: int, id: int)
signal clicked(kind: int, id: int)

const CLICK_SLOP: float = 4.0
const KIT_KEY: Key = KEY_F7
const QUALITY_KEY: Key = KEY_F8
const QUALITY_SHOW_SECS: float = 2.0
#LOW's band px per render px.
const LOW_SHRINK: int = 2

@onready var _container: SubViewportContainer = $Container
@onready var _vp: SubViewport = $Container/Viewport
@onready var _camera: MapCamera = $Container/Viewport/World/Camera
@onready var _gate: MapRenderGate = $Gate
@onready var _input: MapCameraInput = $Input
@onready var _picker: MapPicker = $Picker
@onready var _highlight: MapHighlight = $Highlight
var _layers: Array[MapLayer] = []
var _locked: bool = false
var _menu_open: bool = false
var _saved_filters: Dictionary = {}
var _press_at: Vector2 = Vector2.ZERO
#kind, id and 1 when the cursor is over the map image (0 is off the map).
var _hover: Vector3i = Vector3i.ZERO
var _mouse_in: bool = false
#Debug foliage kit readout, built on the first KIT_KEY press.
var _kit_label: Label = null
var _kit_readout: MapKitReadout = null
#Label overlay; while it holds a hovered or pinned record the map hover follows that record.
var _labels: MapLabels = null
#Debug map quality readout, built on the first QUALITY_KEY press.
var _quality_label: Label = null
var _quality_timer: Timer = null
#Band px per render px; MapPicker divides by it.
var render_scale: Vector2 = Vector2(LOW_SHRINK, LOW_SHRINK)


#The saved scene shares the editor world so the map shows in the 3D tab; the game gets a private world.
func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		(get_node("Container/Viewport") as SubViewport).own_world_3d = true


func _ready() -> void:
	for n: Node in $Container/Viewport/World.find_children("*", "MapLayer", true, false):
		_layers.append(n as MapLayer)
	if Engine.is_editor_hint():
		_editor_preview()
		return
	if not MapData.has_bake():
		push_warning("MapView: no baked terrain at " + MapData.TERRAIN_INDEX + "; the map stays hidden")
		_container.visible = false
		_gate.set_locked(true)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)
		return
	MapUniforms.set_gate(_gate)
	_camera.set_gate(_gate)
	for layer: MapLayer in _layers:
		layer.set_gate(_gate)
		_camera.view_rect_changed.connect(layer.set_view_rect)
		layer.set_view_rect(_camera.view_rect_img())
	MapGroupState.set_dirty_hook(set_process.bind(true))
	_camera.view_rect_changed.connect(repick.unbind(1))
	resized.connect(_gate.mark_dirty)
	_vp.msaa_3d = Viewport.MSAA_4X
	apply_quality(GameSettings.map_quality)
	GameSettings.map_quality_changed.connect(apply_quality)
	resized.connect(_requality)
	get_window().size_changed.connect(_requality)
	GuiFrameStack.add_changed_hook(_on_frames_changed)
	_on_frames_changed()


#The editor tab shows the start pose only: no gate statics, dirty hook, frame hooks, picker or input.
func _editor_preview() -> void:
	set_process(false)
	if not MapData.has_bake():
		push_warning("MapView: no baked terrain at " + MapData.TERRAIN_INDEX + "; the map stays hidden")
	_camera.set_gate(_gate)
	for layer: MapLayer in _layers:
		layer.set_gate(_gate)


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	GuiFrameStack.remove_changed_hook(_on_frames_changed)
	MapGroupState.set_dirty_hook(Callable())


#Runs after the highlight and lift eases; stops once no ease writes group state.
func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	MapGroupState.flush()
	set_process(_group_easing())


func _group_easing() -> bool:
	var lift: MapLift = _highlight.lift
	return _highlight.is_easing() or (lift != null and lift.is_easing())


func camera() -> MapCamera:
	return _camera


func gate() -> MapRenderGate:
	return _gate


func picker() -> MapPicker:
	return _picker


func highlight() -> MapHighlight:
	return _highlight


func is_locked() -> bool:
	return _locked


#MapLabels registers itself; a label hover change re-resolves the map hover without mouse motion.
func set_labels(labels: MapLabels) -> void:
	if _labels != null and _labels.label_hover_changed.is_connected(repick):
		_labels.label_hover_changed.disconnect(repick)
	_labels = labels
	if labels != null:
		labels.label_hover_changed.connect(repick)


#Sizes the viewport and scales the container to fill the band; nearest filtering only at a whole native px ratio.
func apply_quality(q: int) -> void:
	var band: Vector2 = size if size.x > 0.0 and size.y > 0.0 else Vector2(MapConst.BAND_SIZE)
	var ws: float = MapRenderScale.window_scale(get_window())
	var f: float = MapRenderScale.factor(q, ws)
	_container.stretch = false
	_vp.size = MapRenderScale.viewport_size(band, f)
	_container.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_container.position = Vector2.ZERO
	_container.size = Vector2(_vp.size)
	_container.scale = MapRenderScale.container_scale(band, _vp.size)
	var even: bool = MapRenderScale.is_integer_ratio(MapRenderScale.ratio(ws, f))
	_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if even else CanvasItem.TEXTURE_FILTER_LINEAR
	render_scale = band / Vector2(_vp.size)
	_gate.mark_dirty()


func _requality() -> void:
	apply_quality(GameSettings.map_quality)


#MainMenuToggle calls it (ESC now, MenuToggleButton in stage 9); the menu locks input, the gate follows frames only.
func set_menu_open(v: bool) -> void:
	_menu_open = v
	if MapData.has_bake():
		_refresh_lock()


func is_menu_open() -> bool:
	return _menu_open


#Mouse filters go to IGNORE recursively and come back as they were; nothing is ever disabled.
func set_locked(v: bool) -> void:
	if _locked == v:
		return
	_locked = v
	_camera.locked = v
	if v:
		_input.handle(InputEventMouseButton.new())
		_set_hover(0, 0, false)
		_saved_filters.clear()
		_ignore_mouse(self)
		return
	for key: Variant in _saved_filters.keys():
		if is_instance_valid(key):
			(key as Control).mouse_filter = _saved_filters[key]
	_saved_filters.clear()


func _on_frames_changed() -> void:
	_refresh_lock()


func _refresh_lock() -> void:
	var frames: bool = GuiFrameStack.depth() > 0
	_gate.set_locked(frames)
	set_locked(frames or _menu_open)


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if _locked:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index == MapCameraInput.DRAG_BUTTON:
		if mb.pressed:
			_press_at = mb.position
		elif mb.position.distance_to(_press_at) <= CLICK_SLOP:
			var hit: Vector3i = _pick(mb.position)
			if hit.y != 0:
				clicked.emit(hit.x, hit.y)
	if _input.handle(event):
		accept_event()
	if event is InputEventMouse and not _input.is_dragging():
		_hover_at((event as InputEventMouse).position)


func _notification(what: int) -> void:
	if Engine.is_editor_hint():
		return
	if what == NOTIFICATION_MOUSE_ENTER:
		_mouse_in = true
	elif what == NOTIFICATION_MOUSE_EXIT:
		_mouse_in = false
		if not _locked:
			_set_hover(0, 0, false)


#The ground moves under a still cursor on zoom, key pan and fly, and a label hover can start or end; the hover is picked again.
func repick() -> void:
	if _mouse_in and not _locked and not _input.is_dragging():
		_hover_at(get_local_mouse_position())


func _hover_at(band_px: Vector2) -> void:
	var rec: int = _labels.hovered_record() if _labels != null else -1
	var hit: Vector3i = _pick_record(rec) if rec >= 0 else _pick(band_px)
	_set_hover(hit.x, hit.y, hit.z != 0)
	if _kit_label != null and _kit_label.visible:
		_show_kit(_picker.band_to_img(band_px))


func _unhandled_key_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not MapData.has_bake():
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KIT_KEY:
		_toggle_kit()
	elif key.keycode == QUALITY_KEY:
		_cycle_quality()
	else:
		return
	get_viewport().set_input_as_handled()


func _toggle_kit() -> void:
	if _kit_label == null:
		_kit_readout = MapKitReadout.new()
		_kit_label = _debug_label(8.0)
	_kit_label.visible = not _kit_label.visible
	if _kit_label.visible:
		_show_kit(_picker.band_to_img(get_local_mouse_position()))


func _cycle_quality() -> void:
	GameSettings.set_map_quality((GameSettings.map_quality + 1) % GameSettings.QUALITY_NAMES.size())
	if _quality_label == null:
		_quality_label = _debug_label(28.0)
		_quality_timer = Timer.new()
		_quality_timer.one_shot = true
		_quality_timer.wait_time = QUALITY_SHOW_SECS
		_quality_timer.timeout.connect(_quality_label.hide)
		add_child(_quality_timer)
	_quality_label.text = "map quality " + GameSettings.QUALITY_NAMES[GameSettings.map_quality]
	_quality_label.show()
	_quality_timer.start()


func _debug_label(y: float) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = Vector2(8.0, y)
	label.add_theme_font_size_override("font_size", 12)
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.75)
	bg.set_content_margin_all(4.0)
	label.add_theme_stylebox_override("normal", bg)
	label.visible = false
	add_child(label)
	return label


func _show_kit(img: Vector2) -> void:
	var hit: Dictionary = _kit_readout.nearest(img)
	if hit.is_empty():
		_kit_label.text = "no foliage within %d px" % int(MapKitReadout.MAX_DIST)
		return
	var px: Vector2 = hit["px"]
	_kit_label.text = "kit %s  px %d,%d  dist %.1f" % [hit["model"], int(px.x), int(px.y), float(hit["dist"])]


func _pick(band_px: Vector2) -> Vector3i:
	return _vec_of(_picker.pick(band_px))


func _vec_of(hit: Dictionary) -> Vector3i:
	var img: Vector2 = hit.get("img", Vector2(-1.0, -1.0))
	var on_map: bool = Rect2(Vector2.ZERO, Vector2(MapConst.IMG_W, MapConst.IMG_H)).has_point(img)
	return Vector3i(int(hit.get("kind", 0)), int(hit.get("id", 0)), 1 if on_map else 0)


#A nation label holds its nation; any other label picks the image px of its record, which no camera or lift moves.
func _pick_record(rec: int) -> Vector3i:
	var data: MapLabelSet = _labels.label_set()
	if data.tiers[rec] == MapLabelSet.Tier.NATION and data.nations[rec] > 0:
		return Vector3i(MapGroupState.Kind.NATION, data.nations[rec], 1)
	return _vec_of(_picker.pick_img(Vector2(data.pos[rec].x, data.pos[rec].z)))


#Id 0 on the map is open water and dims every nation; off the map nothing dims.
func _set_hover(kind: int, id: int, on_map: bool) -> void:
	var next: Vector3i = Vector3i(kind, id, 1 if on_map else 0)
	if next == _hover:
		return
	_hover = next
	if on_map:
		_highlight.set_hover(kind, id)
	else:
		_highlight.clear()
	set_process(true)
	hovered.emit(kind, id)


func _ignore_mouse(node: Node) -> void:
	var c: Control = node as Control
	if c != null:
		_saved_filters[c] = c.mouse_filter
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_ignore_mouse(child)
