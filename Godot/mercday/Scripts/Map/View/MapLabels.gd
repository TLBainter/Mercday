@tool
class_name MapLabels extends Control

#Map label overlay: per-frame projection, distance scale, stable cull, presence fades, pooled Labels; hover and pin
#in _input. A press over a label passes on to MapView, which pans on a drag and flies to the record on a click.
#Text draws in a SubViewport at window px with whole font sizes and positions; rects and hit tests stay in canvas px.

#The hovered record changed: entered, left, culled, Esc or a lock; MapView picks its hover again.
signal label_hover_changed
signal record_clicked(key: String)

const POOL_SIZE := 256  #every baked record plus its nation lead; the truncation in refresh is a safety net
const PRIORITY: PackedInt32Array = [0, 2, 3, 1, 4, 5]  #tiers in cull order
const NDC_X := 1.2
const NDC_Y := Vector2(-1.2, 1.3)  #screen-down NDC band; the reference keeps cy in -1.3..1.2 with y up
const CELL := 64.0
const STEM := 18.0
const BADGE := 36.0
const PIN_INK := 2.0
const PIN_DOT := 10.0
const LEAD_GAP := 3.0
const HOT_GROW := 5.0
const TIP_SLACK := 8.0
const FADE := 0.25
const CAM_SLACK := 0.05  #world units the camera may move from the last refresh pose before labels project again
const GROUP: StringName = &"map_labels"

@export var map_view_path: NodePath

#While on, only nation titles show, at no less than LABEL_PICK_SCALE, and a click never pins a tooltip.
var nations_only: bool = false:
	set(on):
		nations_only = on
		close_tooltip()
		_queue_refresh()

var _view: MapView = null
var _set: MapLabelSet = null
var _baked: MapLabelSet = null
var _region: MapRegion = null
var _pool: Array[Label] = []
var _measure: Label = null
#One chip box per pool slot, plus one for the measure Label, so a hovered border colour never leaks between slots.
var _chips: Array[StyleBoxFlat] = []
var _measure_chip: StyleBoxFlat = null
var _warned: Dictionary = {}
#The _visible order the pool Labels are stacked in; the last record draws on top, like its pin.
var _stacked: PackedInt32Array = []
#Measured text px size per Vector4i(record, font step, hot + 2 * lead, packed MapLabelStyle.widths).
var _sizes: Dictionary = {}
#Per record ground point in canvas px, on a whole window px.
var _anchors: PackedVector2Array = []
#Per record alpha from the horizon fade of its ground point, set by refresh.
var _horizon_a: PackedFloat32Array = []
#Per record size factor from its view depth past the nearest ground in view, set by refresh.
var _scale: PackedFloat32Array = []
#Per record admission factor from the view depth of its flat image point, set by refresh; the cull admits by it.
var _admit_scale: PackedFloat32Array = []
#Per record whole rest font size in text px: the base size times the depth scale times _ws, rounded.
var _steps: PackedInt32Array = []
#Per record presence 0..1: eases toward 1 while the cull admits the record and toward 0 after it drops.
var _presence: PackedFloat32Array = []
#Dropped records still easing out, then the shown ones; each holds pool slots until its presence reaches 0.
var _drawn: PackedInt32Array = []
#Full rect (text and pin) for hit tests; text rect and pin rect (pin_rect, empty when unpinned) for the cull.
var _rects: Array[Rect2] = []
var _text_rects: Array[Rect2] = []
var _pin_rects: Array[Rect2] = []
var _by_tier: Array[PackedInt32Array] = []
var _order: PackedInt32Array = []
var _visible: PackedInt32Array = []
var _shown: PackedByteArray = []
#Per pool slot: record * 2, plus 1 for a nation lead line; -1 when the slot needs restyling.
var _slot_key: PackedInt32Array = []
#Per pool slot: the record font step and the MapLabelStyle.widths its Label was styled at.
var _slot_step: PackedInt32Array = []
var _slot_widths: Array[Vector4i] = []
#Per pool slot: the font_k and _ws of its last resting style pass over _slot_set; NAN styles it again.
var _slot_k: PackedFloat64Array = []
var _slot_ws: PackedFloat64Array = []
var _slot_set: MapLabelSet = null
#Slot key -> pool slot, so a record keeps its Label while the shown order changes.
var _slot_of: Dictionary = {}
var _free: PackedInt32Array = []
#Label record -> the alpha it fades to.
var _faded: Dictionary = {}
#Owner -> box that fades the labels under it, set by a tooltip, card or caption outside the map.
var _covers: Dictionary = {}
#Owner -> the alpha its cover fades labels to.
var _cover_alpha: Dictionary = {}
#Owners whose hiding cover also takes the pointer from the labels it hides.
var _cover_blocks: Dictionary = {}
var _hover: int = -1
var _hover_t: float = 0.0
#The record the hover just left, easing back to rest; _leave_t runs 1 to 0 on the same curve as _hover_t.
var _leaving: int = -1
var _leave_t: float = 0.0
var _pinned_tip: int = -1
var _entered_tip: bool = false
#A left press that began in the pinned tooltip box; its press and release stay with the box.
var _press_in_box: bool = false
var _press_at: Vector2 = Vector2.ZERO
var _queued: bool = false
#What the last refresh read (see _key); a camera move or a rendered map frame refreshes only when it differs.
var _view_key: Array = []
#Text px per canvas px: the window scale the text viewport renders at.
var _ws: float = 1.0
#Per record facts of _prep_set the projection reads: lead line, pin, title, always admitted, rest title font size.
var _prep_set: MapLabelSet = null
var _lead_of: PackedByteArray = []
var _pin_of: PackedByteArray = []
var _title_of: PackedByteArray = []
var _open_of: PackedByteArray = []
#Per record 1 when the cull keeps it on a nation title (the Guild Hall label).
var _over_titles: PackedByteArray = []
var _base_of: PackedInt32Array = []
#Per record rest text block size and the font_k it was taken at; NAN takes it again.
var _size_k: PackedFloat64Array = []
var _size_rest: PackedVector2Array = []
#Per record world anchor, flat image point at y 0 and edge fade, for the record positions and lift serial they hold.
var _world_pos: PackedVector3Array = []
var _world_serial: int = -1
var _worlds: PackedVector3Array = []
var _flats: PackedVector3Array = []
var _edges: PackedFloat64Array = []
@onready var _text: SubViewportContainer = $Text
@onready var _text_view: SubViewport = $Text/Viewport
@onready var _pool_root: Control = $Text/Viewport/Pool
@onready var _tip: LabelTooltip = $Tooltip
@onready var _pins: Control = $Pins

#Instances the label overlay as a sibling of view, bound to it; returns it.
static func attach(view: MapView) -> MapLabels:
	var out: MapLabels = (load("res://Scenes/Map/MapLabels.tscn") as PackedScene).instantiate() as MapLabels
	out.map_view_path = NodePath("../" + String(view.name))
	view.get_parent().add_child(out)
	return out

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pins.draw.connect(_draw_pins)
	set_process(false)
	if Engine.is_editor_hint():
		return
	add_to_group(GROUP)
	_view = get_node_or_null(map_view_path) as MapView
	var path: String = MapData.BAKED_DIR + "labels.tres"
	_set = load(path) as MapLabelSet if ResourceLoader.exists(path) else null
	if _view == null or _set == null:
		return
	_region = MapRegion.load_default()
	for _k: int in POOL_SIZE + 1:
		var l: Label = Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pool_root.add_child(l)
		_pool.append(l)
	_measure = _pool.pop_back()
	_measure.visible = false
	_measure_chip = MapLabelStyle.new_chip()
	for _k: int in POOL_SIZE:
		_chips.append(MapLabelStyle.new_chip())
	_slot_key.resize(POOL_SIZE)
	_slot_key.fill(-1)
	_slot_step.resize(POOL_SIZE)
	_slot_step.fill(-1)
	_slot_widths.resize(POOL_SIZE)
	_slot_k.resize(POOL_SIZE)
	_slot_k.fill(NAN)
	_slot_ws.resize(POOL_SIZE)
	for s: int in range(POOL_SIZE - 1, -1, -1):
		_free.append(s)
	_baked = _set
	_size_records()
	_prep()
	resized.connect(_resize_text)
	get_window().size_changed.connect(_resize_text)
	visibility_changed.connect(_repaint)
	_view.gate().frame_rendered.connect(_refresh_if_changed)
	_view.camera().moved.connect(_refresh_if_changed)
	_resize_text()
	_view.set_labels(self)

func _exit_tree() -> void:
	if _view != null and is_instance_valid(_view):
		_view.set_labels(null)

func _input(event: InputEvent) -> void:
	if _set == null or _view == null:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_ESCAPE and _pinned_tip >= 0:
		_set_hover(-1)
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouse):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index >= MOUSE_BUTTON_WHEEL_UP and mb.button_index <= MOUSE_BUTTON_WHEEL_RIGHT:
		return
	var at: Vector2 = (make_input_local(event) as InputEventMouse).position
	var in_box: bool = _tip != null and _tip.visible and _tip.get_global_rect().has_point(global_position + at)
	var hit: int = -1
	if not _blocked() and _over_map() and not in_box:
		hit = _hover if _hover >= 0 and not _hidden(_hover) and _hover_rect(_hover).has_point(at) else _hit(at)
	if event is InputEventMouseMotion:
		if _pinned_tip >= 0 and _keeps_pin(at, in_box):
			return
		_set_hover(hit)
	elif mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		var held: bool = in_box and _pinned_tip >= 0
		if mb.pressed:
			_press_in_box = held
			_press_at = at
			if hit >= 0:
				_set_hover(hit)
			elif not held and _pinned_tip >= 0:
				_set_hover(-1)
		elif hit >= 0 and at.distance_to(_press_at) <= MapView.CLICK_SLOP and not nations_only:
			_set_hover(hit)
			_pinned_tip = hit
			_entered_tip = false
			record_clicked.emit(_set.keys[hit])
		if _press_in_box:
			_press_in_box = mb.pressed
			get_viewport().set_input_as_handled()

#Shows one label after the baked records on a copy of the baked set; a later call replaces it and clear_extra removes
#it. rec holds key, text, img (image px), level (level code), nation, type, optional category and body.
func set_extra(rec: Dictionary) -> void:
	if _baked == null:
		return
	_set_hover(-1)
	var out: MapLabelSet = _baked.copy()
	var img: Vector2 = rec["img"]
	out.keys.append(String(rec["key"]))
	out.texts.append(String(rec["text"]))
	out.leads.append("")
	out.tiers.append(MapLabelSet.Tier.POI)
	out.pos.append(Vector3(img.x, float(rec.get("level", 0)), img.y))
	out.groups.append(-1)
	out.nations.append(int(rec.get("nation", 0)))
	out.regions.append(-1)
	out.types.append(String(rec.get("type", "")))
	out.categories.append(String(rec.get("category", "")))
	out.bodies.append(String(rec.get("body", "")))
	_set = out
	_size_records()
	_prep()
	_queue_refresh()


func clear_extra() -> void:
	if _baked == null or _set == _baked:
		return
	_set_hover(-1)
	_set = _baked
	_size_records()
	_prep()
	_queue_refresh()


#Index of the record with this key, -1 when absent.
func record_of(key: String) -> int:
	return _set.index_of_key(key) if _set != null else -1


#Per record arrays sized to _set; records already there keep their values.
#The record indexes below limit, in order.
static func _below(ids: PackedInt32Array, limit: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for i: int in ids:
		if i < limit:
			out.append(i)
	return out


func _size_records() -> void:
	var n: int = _set.count()
	var old: int = _anchors.size()
	_anchors.resize(n)
	_horizon_a.resize(n)
	_scale.resize(n)
	_admit_scale.resize(n)
	_steps.resize(n)
	_presence.resize(n)
	_rects.resize(n)
	_text_rects.resize(n)
	_pin_rects.resize(n)
	_shown.resize(n)
	_drawn = _below(_drawn, n)
	_visible = _below(_visible, n)
	for i: int in range(mini(old, n), n):
		_horizon_a[i] = 1.0
		_scale[i] = 1.0
		_admit_scale[i] = 1.0
		_presence[i] = 0.0
	_sizes.clear()
	_by_tier.clear()
	for t: int in MapLabelSet.Tier.size():
		_by_tier.append(_set.of_tier(t))
	_view_key = []


#A pinned tooltip holds over its label or box; before the box is entered the label rect has TIP_SLACK px of slack.
func _keeps_pin(at: Vector2, in_box: bool) -> bool:
	if in_box:
		_entered_tip = true
		return true
	return _hover_rect(_pinned_tip).grow(0.0 if _entered_tip else TIP_SLACK).has_point(at)

func _process(delta: float) -> void:
	if _hover >= 0 and _blocked():
		_set_hover(-1)
		return
	var step: float = delta * 1000.0 / MapConst.POPUP_MS
	var dirty: bool = _leaving >= 0
	if _hover_t < 1.0:
		_hover_t = minf(1.0, _hover_t + step)
		dirty = true
	if _leaving >= 0:
		_leave_t = maxf(0.0, _leave_t - step)
		if _leave_t <= 0.0:
			_restyle(_leaving)
			_leaving = -1
	var eased: bool = _ease_presence(delta)
	if dirty or eased:
		_fill_pool()
	if eased:
		_fade()
	set_process(_wants_process())

#Hover eases and presence eases run per frame; a resting map with nothing hovered does not process.
func _wants_process() -> bool:
	return _hover_t < 1.0 or _hover >= 0 or _leaving >= 0 or _easing()

func _easing() -> bool:
	for i: int in _drawn:
		if _presence[i] != float(_shown[i]):
			return true
	return false

#Moves each drawn record's presence toward 1 if shown, else 0, over LABEL_EASE_S; a dropped record at 0 leaves _drawn.
func _ease_presence(delta: float) -> bool:
	var step: float = delta / MapConst.LABEL_EASE_S
	var moved: bool = false
	var kept: PackedInt32Array = []
	for i: int in _drawn:
		var goal: float = float(_shown[i])
		if _presence[i] != goal:
			_presence[i] = move_toward(_presence[i], goal, step)
			moved = true
		if _shown[i] != 0 or _presence[i] > 0.0:
			kept.append(i)
	_drawn = kept
	return moved

#Finishes every presence ease at once: shown records at 1, dropped ones released.
func settle_presence() -> void:
	for i: int in _drawn:
		_presence[i] = float(_shown[i])
	_ease_presence(0.0)
	_fill_pool()
	_fade()

#Pins draw on the clipped Pins child, so a pin below the map edge is cut there.
func _draw_pins() -> void:
	for i: int in _drawn:
		if _pinned(i):
			_draw_pin(i)

func _queue_refresh() -> void:
	if _queued:
		return
	_queued = true
	_timed_refresh.call_deferred()

#A camera move or a rendered map frame refreshes only when something the projection reads has changed since the last
#refresh.
func _refresh_if_changed() -> void:
	if _view_changed(_key()):
		_queue_refresh()

#The camera pose counts as changed on a turn of its basis or past CAM_SLACK of travel; a settle ends with an exact refresh.
func _view_changed(k: Array) -> bool:
	if _view_key.size() != k.size():
		return true
	var a: Transform3D = k[0]
	var b: Transform3D = _view_key[0]
	if not a.basis.is_equal_approx(b.basis) or a.origin.distance_to(b.origin) > CAM_SLACK:
		return true
	return k.slice(1) != _view_key.slice(1)

#Every input of refresh: camera pose, settle, zoom, curve, sizes, offset, lift, text scale.
func _key() -> Array:
	var cam: MapCamera = _view.camera()
	return [cam.transform, cam.is_settled(), cam.zoom(), MapCurve.k, MapCurve.center, MapCurve.fade_start,
		MapCurve.fade_end, cam.get_viewport().get_visible_rect().size, _view.render_scale, _offset(),
		MapGroupState.lift_serial, _ws]

#MapLabels px of the map render's top-left.
func _offset() -> Vector2:
	return (_view.get_node("Container") as Control).position + _view.global_position - global_position

#The text viewport renders at window px: its size follows the window and the container scales it back to canvas px.
func _resize_text() -> void:
	var band: Vector2 = size if size.x > 0.0 and size.y > 0.0 else Vector2(MapConst.BAND_SIZE)
	_ws = MapRenderScale.window_scale(get_window())
	_text.stretch = false
	_text_view.size = MapRenderScale.viewport_size(band, _ws)
	_text.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_text.position = Vector2.ZERO
	_text.size = Vector2(_text_view.size)
	_text.scale = MapRenderScale.container_scale(band, _text_view.size)
	_sizes.clear()
	_size_k.fill(NAN)
	_slot_key.fill(-1)
	for i: int in _set.count():
		_set_scale(i, _scale[i])
	_repaint()
	_queue_refresh()

#Text px per canvas px of the label text.
func text_scale() -> float:
	return _ws


func _timed_refresh() -> void:
	MapTickTiming.enter(MapTickTiming.LABELS)
	refresh()
	MapTickTiming.leave(MapTickTiming.LABELS)

#Projects and culls every record; queued by camera moves and rendered map frames whose view key changed, at most once
#a frame.
func refresh() -> void:
	_queued = false
	if _set == null or _view == null:
		return
	_view_key = _key()
	if _prep_set != _set:
		_prep()
	_prep_worlds()
	var cam: MapCamera = _view.camera()
	var vp: Vector2 = cam.get_viewport().get_visible_rect().size
	var off: Vector2 = _offset()
	var rs: Vector2 = _view.render_scale
	var near: float = near_depth(cam)
	#ground_depth and anchor_depth with the camera read once.
	var eye: Vector3 = cam.transform.origin
	var fwd: Vector3 = -cam.transform.basis.z
	var zoom: float = cam.zoom()
	var plane: float = eye.y - MapConst.CAM_HEIGHT / zoom
	#MapCurve.fade with the edge part taken per record from _edges.
	var center: Vector2 = MapCurve.center
	var f0: float = MapCurve.fade_start
	var f1: float = maxf(MapCurve.fade_end, MapCurve.fade_start + 1.0)
	var projected: PackedByteArray = PackedByteArray()
	projected.resize(_set.count())
	var tiers: Array[PackedInt32Array] = []
	for tier: int in PRIORITY:
		var cands: PackedInt32Array = []
		if nations_only and tier != MapLabelSet.Tier.NATION:
			tiers.append(cands)
			continue
		for i: int in _by_tier[tier]:
			var world: Vector3 = _worlds[i]
			var fade: float = maxf(smoothstep(f0, f1, Vector2(world.x, world.z).distance_to(center)), _edges[i])
			var ha: float = 0.0 if fade >= MapConst.LABEL_FADE_HIDE else 1.0 - fade / MapConst.LABEL_FADE_HIDE
			if ha <= 0.0:
				continue
			var at: Variant = MapCurve.screen_point(cam, world)
			if at == null:
				continue
			_horizon_a[i] = ha
			var px: Vector2 = at
			if not in_ndc(px, vp):
				continue
			var title: bool = _title_of[i] != 0
			var flat: Vector3 = _flats[i]
			_admit_scale[i] = distance_scale((Vector3(flat.x, plane, flat.z) - eye).dot(fwd) - near, tier, title)
			var drop: float = eye.y - world.y
			var depth: float = (world - eye).dot(fwd) * MapConst.CAM_HEIGHT / zoom / drop if drop > 0.0 else INF
			var drawn: float = distance_scale(depth - near, tier, title)
			if nations_only:
				drawn = maxf(drawn, MapConst.LABEL_PICK_SCALE)
			var admitted: bool = _open_of[i] != 0 or _admit_scale[i] >= MapConst.LABEL_VANISH_MIN_SCALE
			#An admitted or fading record draws at no less than LABEL_DRAWN_MIN_SCALE.
			var floored: bool = admitted or _presence[i] > 0.0
			_set_scale(i, maxf(drawn, MapConst.LABEL_DRAWN_MIN_SCALE) if floored else drawn)
			_anchors[i] = _px(px * rs + off)
			var sz: Vector2 = _rest_size(i)
			if _pin_of[i] != 0:
				var b: Rect2 = badge_of(i)
				_text_rects[i] = Rect2(_pin_text_pos(i, sz, b) / _ws, sz / _ws)
				_pin_rects[i] = pin_rect(i)
				_rects[i] = _text_rects[i].merge(_pin_rects[i])
			else:
				_text_rects[i] = Rect2((_anchors[i] * _ws - sz * 0.5).round() / _ws, sz / _ws)
				_rects[i] = _text_rects[i]
				_pin_rects[i] = Rect2()
			projected[i] = 1
			if admitted:
				cands.append(i)
		tiers.append(cands)
	_order = stable_order(tiers, _shown)
	_visible = cull(_text_rects, _order, _set.tiers, _pin_rects, _over_titles)
	var slots: int = 0
	for k: int in _visible.size():
		var need: int = 2 if _has_lead(_visible[k]) else 1
		if slots + need > POOL_SIZE:
			_visible.resize(k)
			break
		slots += need
	_shown.fill(0)
	for i: int in _visible:
		_shown[i] = 1
	_drawn = _with_dropping(projected, slots)
	if _hover >= 0 and (_blocked() or _shown[_hover] == 0):
		_set_hover(-1)
	if _leaving >= 0 and _shown[_leaving] == 0:
		_restyle(_leaving)
		_leaving = -1
	_fill_pool()
	if _hover >= 0:
		open_tooltip(_hover)
	_fade()
	set_process(_wants_process())

#Dropped records still on screen keep easing out under the shown ones while pool slots remain; when they would
#overflow the pool the lowest presence ones release first. Records off screen or past the horizon release at once.
func _with_dropping(projected: PackedByteArray, slots: int) -> PackedInt32Array:
	var left: Array[int] = []
	var need: int = 0
	for i: int in _drawn:
		if _shown[i] != 0:
			continue
		if projected[i] != 0 and _presence[i] > 0.0:
			left.append(i)
			need += 2 if _has_lead(i) else 1
		else:
			_presence[i] = 0.0
	if slots + need > POOL_SIZE:
		left.sort_custom(func(a: int, b: int) -> bool: return _presence[a] > _presence[b])
	var out: PackedInt32Array = []
	for i: int in left:
		var n: int = 2 if _has_lead(i) else 1
		if slots + n > POOL_SIZE:
			_presence[i] = 0.0
			continue
		slots += n
		out.append(i)
	out.append_array(_visible)
	return out

#Nations and regions drawn at sea size: they always show and keep the LABEL_FAR_SCALE floor.
static func is_title(tier: int, category: String) -> bool:
	if tier == MapLabelSet.Tier.NATION:
		return true
	return tier == MapLabelSet.Tier.REGION and MapLabelStyle.font_size(tier, category, false) >= MapConst.LABEL_REGION_SEA

#Size factor at view depth d past the nearest ground: 1 within LABEL_NEAR_PX. Titles and tiers without a vanish depth
#ease to LABEL_FAR_SCALE at LABEL_FAR_PX; the others shrink to 0 at their LABEL_TIER_VANISH_PX.
static func distance_scale(d: float, tier: int, title: bool) -> float:
	var vanish: float = MapConst.LABEL_TIER_VANISH_PX[tier]
	if title or not is_finite(vanish):
		var f: float = clampf((d - MapConst.LABEL_NEAR_PX) / (MapConst.LABEL_FAR_PX - MapConst.LABEL_NEAR_PX), 0.0, 1.0)
		return lerpf(1.0, MapConst.LABEL_FAR_SCALE, f)
	return 1.0 - smoothstep(MapConst.LABEL_NEAR_PX, vanish, d)

#Titles and tiers without a vanish depth always enter the cull; a shrinking tier needs size factor s of at least
#LABEL_VANISH_MIN_SCALE, at any zoom.
static func admits(tier: int, category: String, s: float = 1.0) -> bool:
	if is_title(tier, category):
		return true
	return not is_finite(MapConst.LABEL_TIER_VANISH_PX[tier]) or s >= MapConst.LABEL_VANISH_MIN_SCALE

#Depth along the view axis of image px p on the plane through the camera target; one screen row is one depth.
#The cull admits a record by this depth of its flat image point, so height and nation lift never change admission.
static func ground_depth(cam: MapCamera, p: Vector2) -> float:
	var eye: Vector3 = cam.transform.origin
	var plane: float = eye.y - MapConst.CAM_HEIGHT / cam.zoom()
	return (MapSpace.img_to_world(p, plane) - eye).dot(-cam.transform.basis.z)

#Depth of the ground on that plane that world point w covers on screen: where the eye ray through w meets the plane.
#A label draws at the size of this depth of its anchor, so a raised one sizes like the ground at its screen row; INF
#when w sits at or above the eye.
static func anchor_depth(cam: MapCamera, w: Vector3) -> float:
	var eye: Vector3 = cam.transform.origin
	var drop: float = eye.y - w.y
	if drop <= 0.0:
		return INF
	return (w - eye).dot(-cam.transform.basis.z) * MapConst.CAM_HEIGHT / cam.zoom() / drop

#Unbent world point of record i: its image anchor at its level height plus its nation's lift.
func world_anchor_of(i: int) -> Vector3:
	var p: Vector3 = _set.pos[i]
	var lift: float = MapGroupState.get_channel(MapGroupState.Kind.NATION, _set.nations[i],
		MapGroupState.CH_LIFT) * MapConst.LIFT
	return MapSpace.img_to_world(Vector2(p.x, p.z), MapSpace.level_to_y(int(p.y)) + lift)

#View depth of the ground under the bottom frame edge on that plane: the nearest ground in view. The pitch comes from
#the camera basis, so the edge tilt counts; the heading turn does not change the depth.
static func near_depth(cam: MapCamera) -> float:
	var p: float = asin(clampf(cam.transform.basis.z.y, -1.0, 1.0))
	var ty: float = tan(deg_to_rad(MapConst.CAM_FOV) * 0.5)
	return MapConst.CAM_HEIGHT / cam.zoom() / (sin(p) + ty * cos(p))

func visible_records() -> PackedInt32Array:
	return _visible

#Records that passed projection and the screen test on the last refresh, in cull order.
func candidate_records() -> PackedInt32Array:
	return _order

func text_rect(i: int) -> Rect2:
	return _text_rects[i]

func slot_of(i: int) -> int:
	return int(_slot_of.get(i * 2, -1))

func hovered_record() -> int:
	return _hover

func label_set() -> MapLabelSet:
	return _set

#A record's ground point in MapLabels px, as projected on the last refresh.
func anchor_of(i: int) -> Vector2:
	return _anchors[i]

#A record's ground point in map px, the point its label projects from.
func ground_of(i: int) -> Vector2:
	return Vector2(_set.pos[i].x, _set.pos[i].z)

func scale_of(i: int) -> float:
	return _scale[i]

#The factor the cull admitted record i by on the last refresh: the depth scale of its flat image point.
func admit_scale_of(i: int) -> float:
	return _admit_scale[i]

#The scale record i draws at: its depth scale.
func drawn_scale_of(i: int) -> float:
	return _scale[i]

#Font size factor of record i's Labels in text px; its rest title font step is _steps[i].
func font_k(i: int) -> float:
	return _scale[i] * _ws

func font_step_of(i: int) -> int:
	return _steps[i]

func presence_of(i: int) -> float:
	return _presence[i]

#Badge and stem of a pinned record at its drawn scale, in MapLabels px on whole window px.
func badge_of(i: int) -> Rect2:
	var r: Rect2 = badge_rect(_anchors[i], drawn_scale_of(i))
	return Rect2(_px(r.position), _px(r.size))

#Drawn extent of record i's pin: badge and stem with their ink edge, plus the anchor dot.
func pin_rect(i: int) -> Rect2:
	return badge_of(i).grow(PIN_INK).merge(pin_dot(_anchors[i]))

#Anchor dot of a pin at anchor a.
static func pin_dot(a: Vector2) -> Rect2:
	return Rect2(a - Vector2.ONE * PIN_DOT * 0.5, Vector2.ONE * PIN_DOT)

func pinned_record() -> int:
	return _pinned_tip

func open_tooltip(i: int) -> void:
	if _tip == null or _set == null or i < 0 or i >= _set.count():
		return
	var rid: int = _set.regions[i]
	if rid < 0 and _region != null:
		rid = _region.id_at(Vector2(_set.pos[i].x, _set.pos[i].z))
	var n: int = _set.nations[i]
	var avoid: Array[Rect2] = []
	for k: int in _visible:
		if k != i:
			avoid.append(Rect2(global_position + _rects[k].position, _rects[k].size))
	var hot: Rect2 = _hover_rect(i)
	_tip.show_record(_set, i, _region.name_of(rid) if _region != null else "", MapNations.name_of(n) if n > 0 else "",
		Rect2(global_position + hot.position, hot.size), get_global_rect(), avoid)

#The global rects of the shown labels, pin included; what a tooltip outside the map keeps clear of.
func shown_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for k: int in _visible:
		out.append(Rect2(global_position + _rects[k].position, _rects[k].size))
	return out

#Shown labels under rect fade to alpha, 0 hides them; Rect2() clears the cover of by. With blocks_pointer a label it
#hides takes no hover or click and loses an open one.
func set_cover(rect: Rect2, by: StringName = &"tip", alpha: float = FADE, blocks_pointer: bool = false) -> void:
	if _covers.get(by, Rect2()) == rect and _cover_alpha.get(by, FADE) == alpha \
			and _cover_blocks.has(by) == blocks_pointer:
		return
	_cover_blocks.erase(by)
	if rect.has_area():
		_covers[by] = rect
		_cover_alpha[by] = alpha
		if blocks_pointer:
			_cover_blocks[by] = true
	else:
		_covers.erase(by)
		_cover_alpha.erase(by)
	_fade()

#The first MapLabels of tree that is visible, or null.
static func shown_in(tree: SceneTree) -> MapLabels:
	for node: Node in tree.get_nodes_in_group(GROUP):
		if (node as MapLabels).is_visible_in_tree():
			return node as MapLabels
	return null

func faded(i: int) -> bool:
	return _faded.has(i)

#The alpha the label of record i is drawn with.
func label_alpha(i: int) -> float:
	return _alpha(i)

func close_tooltip() -> void:
	if _tip != null:
		_tip.hide_tip()

static func in_ndc(px: Vector2, vp: Vector2) -> bool:
	var y: float = px.y / vp.y * 2.0 - 1.0
	return absf(px.x / vp.x * 2.0 - 1.0) <= NDC_X and y >= NDC_Y.x and y <= NDC_Y.y

#Per tier in PRIORITY order: records shown last refresh first, then the rest, each in record order.
static func stable_order(tiers: Array[PackedInt32Array], shown: PackedByteArray) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for cands: PackedInt32Array in tiers:
		for want: int in [1, 0]:
			for i: int in cands:
				if (1 if i < shown.size() and shown[i] != 0 else 0) == want:
					out.append(i)
	return out

#Greedy, first in order wins; a record is its text rect plus its pin rect, kept parts sit in a CELL px grid. A POI
#tests only kept POI, capital, city and nation title parts; a POI marked in over_titles and a capital or city pin pass
#nation titles. tiers, pins and over_titles are indexed by record; empty tiers means every record tests every part.
static func cull(rects: Array[Rect2], order: PackedInt32Array, tiers: PackedByteArray = PackedByteArray(),
		pins: Array[Rect2] = [], over_titles: PackedByteArray = PackedByteArray()) -> PackedInt32Array:
	var kept: PackedInt32Array = []
	var grid: Dictionary = {}
	var poi_grid: Dictionary = {}
	for i: int in order:
		var tier: int = tiers[i] if i < tiers.size() else -1
		var poi: bool = tier == MapLabelSet.Tier.POI
		var settled: bool = tier == MapLabelSet.Tier.CAPITAL or tier == MapLabelSet.Tier.CITY
		var blocks_poi: bool = poi or settled or tier == MapLabelSet.Tier.NATION
		var near: Dictionary = poi_grid if poi else grid
		var over: bool = poi and i < over_titles.size() and over_titles[i] != 0
		var pin: Rect2 = _pin_part(pins, i)
		if not _clear(rects[i], near, rects, pins, tiers, over):
			continue
		if pin.has_area() and not _clear(pin, near, rects, pins, tiers, over or settled):
			continue
		kept.append(i)
		for g: Dictionary in ([grid, poi_grid] if blocks_poi else [grid]):
			_enter(g, rects[i], i)
			if pin.has_area():
				_enter(g, pin, i)
	return kept

static func _pin_part(pins: Array[Rect2], i: int) -> Rect2:
	return pins[i] if i < pins.size() else Rect2()

#True when r meets no part of a kept record in the cells of r; with pass_titles kept nation titles do not count.
static func _clear(r: Rect2, near: Dictionary, rects: Array[Rect2], pins: Array[Rect2], tiers: PackedByteArray,
		pass_titles: bool) -> bool:
	var lo: Vector2i = Vector2i((r.position / CELL).floor())
	var hi: Vector2i = Vector2i((r.end / CELL).floor())
	for cy: int in range(lo.y, hi.y + 1):
		for cx: int in range(lo.x, hi.x + 1):
			for k: int in near.get(Vector2i(cx, cy), PackedInt32Array()):
				if pass_titles and k < tiers.size() and tiers[k] == MapLabelSet.Tier.NATION:
					continue
				var pin: Rect2 = _pin_part(pins, k)
				if rects[k].intersects(r) or (pin.has_area() and pin.intersects(r)):
					return false
	return true

static func _enter(grid: Dictionary, r: Rect2, i: int) -> void:
	var lo: Vector2i = Vector2i((r.position / CELL).floor())
	var hi: Vector2i = Vector2i((r.end / CELL).floor())
	for cy: int in range(lo.y, hi.y + 1):
		for cx: int in range(lo.x, hi.x + 1):
			var cell: PackedInt32Array = grid.get(Vector2i(cx, cy), PackedInt32Array())
			if not cell.is_empty() and cell[-1] == i:
				continue
			cell.append(i)
			grid[Vector2i(cx, cy)] = cell
func _blocked() -> bool:
	return not visible or _view.is_locked() or _view.is_menu_open()
func _over_map() -> bool:
	var h: Control = get_viewport().gui_get_hovered_control()
	return h != null and (h == _view or _view.is_ancestor_of(h))

#Top-most shown record whose rect holds the point (pins draw in _visible order) and no pointer cover hides; -1 when none.
func _hit(at: Vector2) -> int:
	for k: int in range(_visible.size() - 1, -1, -1):
		if _rects[_visible[k]].has_point(at) and not _hidden(_visible[k]):
			return _visible[k]
	return -1

#True when a cover set with blocks_pointer and alpha 0 meets the rect of record i.
func _hidden(i: int) -> bool:
	var r: Rect2 = Rect2(global_position + _rects[i].position, _rects[i].size)
	for by: StringName in _cover_blocks:
		if float(_cover_alpha[by]) <= 0.0 and (_covers[by] as Rect2).intersects(r):
			return true
	return false
func _set_hover(i: int) -> void:
	if i != _pinned_tip:
		_pinned_tip = -1
	if i == _hover:
		return
	var back: float = 0.0
	if i >= 0 and i == _leaving:
		back = _leave_t
		_leaving = -1
	if _hover >= 0:
		_restyle(_leaving)
		_leaving = _hover
		_leave_t = _hover_t
	_restyle(_hover)
	_restyle(i)
	_hover = i
	_hover_t = back
	if i < 0:
		close_tooltip()
	else:
		open_tooltip(i)
	set_process(i >= 0 or _leaving >= 0 or _easing())
	_fill_pool()
	_fade()
	label_hover_changed.emit()
func _restyle(i: int) -> void:
	for key: int in [i * 2, i * 2 + 1]:
		if i >= 0 and _slot_of.has(key):
			_slot_key[int(_slot_of[key])] = -1
func _pinned(i: int) -> bool:
	return MapLabelStyle.is_pinned(_set.tiers[i])
func _has_lead(i: int) -> bool:
	if _prep_set != _set:
		_prep()
	return _lead_of[i] != 0

#Rest title font size of record i in canvas px at scale 1.
func _base(i: int) -> int:
	return MapLabelStyle.font_size(_set.tiers[i], _set.categories[i], false)

#Reads the per record facts of _set; a new set also takes every rest size and world anchor again.
func _prep() -> void:
	_prep_set = _set
	var n: int = _set.count()
	_lead_of.resize(n)
	_pin_of.resize(n)
	_title_of.resize(n)
	_open_of.resize(n)
	_over_titles.resize(n)
	_base_of.resize(n)
	_size_k.resize(n)
	_size_k.fill(NAN)
	_size_rest.resize(n)
	_world_serial = -1
	for i: int in n:
		var tier: int = _set.tiers[i]
		var title: bool = is_title(tier, _set.categories[i])
		_lead_of[i] = 1 if tier == MapLabelSet.Tier.NATION and not _set.leads[i].strip_edges().is_empty() else 0
		_pin_of[i] = 1 if MapLabelStyle.is_pinned(tier) else 0
		_title_of[i] = 1 if title else 0
		_open_of[i] = 1 if title or not is_finite(MapConst.LABEL_TIER_VANISH_PX[tier]) else 0
		_over_titles[i] = 1 if _set.categories[i] == MapLabelStyle.GUILD_CATEGORY else 0
		_base_of[i] = _base(i)

#World anchors, flat points and edge fades of every record, taken again when a position or a lift changed.
func _prep_worlds() -> void:
	if _world_serial == MapGroupState.lift_serial and _world_pos == _set.pos:
		return
	_world_serial = MapGroupState.lift_serial
	_world_pos = _set.pos.duplicate()
	var n: int = _set.count()
	_worlds.resize(n)
	_flats.resize(n)
	_edges.resize(n)
	for i: int in n:
		var p: Vector3 = _set.pos[i]
		var w: Vector3 = world_anchor_of(i)
		_worlds[i] = w
		_flats[i] = MapSpace.img_to_world(Vector2(p.x, p.z), 0.0)
		_edges[i] = MapCurve.edge_fade(Vector2(w.x, w.z) + Vector2(MapConst.PAD_L, MapConst.PAD_T))

#Rest text block size of record i, taken again only when its font_k changed.
func _rest_size(i: int) -> Vector2:
	var k: float = font_k(i)
	if _size_k[i] != k:
		_size_rest[i] = _size_of(i)
		_size_k[i] = k
	return _size_rest[i]

func _set_scale(i: int, s: float) -> void:
	_scale[i] = s
	_steps[i] = maxi(1, roundi(_base_of[i] * s * _ws))

func _lead_gap(i: int) -> float:
	return LEAD_GAP * font_k(i)

#Drawn text px size of the text block (lead line, gap and title for a nation; chip included) at the record's exact
#size, at rest or fully hovered.
func _size_of(i: int, hot: bool = false) -> Vector2:
	var s: Vector2 = _line_size(i, false, hot)
	if _has_lead(i):
		var l: Vector2 = _line_size(i, true, hot)
		s = Vector2(maxf(s.x, l.x), s.y + l.y + _lead_gap(i))
	return s

#Drawn text px size of record i's title or lead line: its size at its font step and outline and chip widths,
#measured once per step and widths, times the Label scale that draws the step at the exact size.
func _line_size(i: int, lead: bool, hot: bool) -> Vector2:
	var pair: Vector2i = MapLabelStyle.sizes(_set, i, lead)
	var t: float = 1.0 if hot else 0.0
	var k: float = font_k(i)
	var sc: Vector2 = MapLabelStyle.step_scale(pair.x, pair.y, t, k)
	var w: Vector4i = MapLabelStyle.line_widths(pair.x, pair.y, t, k, _ws)
	var key: Vector4i = Vector4i(i, MapLabelStyle.font_step(pair.x, pair.y, t, k), (1 if hot else 0) + (2 if lead else 0),
		w.x | w.y << 8 | w.z << 16 | w.w << 24)
	if not _sizes.has(key):
		if lead:
			MapLabelStyle.apply_lead(_measure, _set, i, t, k, _ws)
		else:
			MapLabelStyle.apply(_measure, _set, i, t, _measure_chip, k, _ws)
		_sizes[key] = _measure.get_minimum_size()
	return _sizes[key] * sc

#Whole text px top-left of a text block of text px size sz: a pinned chip starts at the badge ink edge, 2 px right of
#the badge (both at the drawn scale); else centred on the anchor.
func _text_pos(i: int, sz: Vector2) -> Vector2:
	if _pinned(i):
		return _pin_text_pos(i, sz, badge_of(i))
	return (_anchors[i] * _ws - sz * 0.5).round()

#_text_pos of a pinned record whose badge_of is b.
func _pin_text_pos(i: int, sz: Vector2, b: Rect2) -> Vector2:
	var k: float = font_k(i)
	var a: Vector2 = _anchors[i] * _ws
	return Vector2(b.end.x * _ws + 2.0 * k, a.y - (STEM + BADGE * 0.5) * k - sz.y * 0.5).round()

#Text block rect of record i in MapLabels px, at rest or fully hovered.
func _text_rect_of(i: int, hot: bool = false) -> Rect2:
	var sz: Vector2 = _size_of(i, hot)
	return Rect2(_text_pos(i, sz) / _ws, sz / _ws)

#Snaps MapLabels px to whole window px.
func _px(v: Vector2) -> Vector2:
	return (v * _ws).round() / _ws

func _rect_of(i: int, hot: bool = false) -> Rect2:
	var r: Rect2 = _text_rect_of(i, hot)
	if _pinned(i):
		r = r.merge(pin_rect(i))
	return r

#Badge and stem above an anchor at drawn scale s; the pin part of a record's hit rect.
static func badge_rect(anchor: Vector2, s: float = 1.0) -> Rect2:
	return Rect2(anchor.x - BADGE * 0.5 * s, anchor.y - (STEM + BADGE) * s, BADGE * s, (BADGE + STEM) * s)

#Fully hovered rect with the pin and chip, grown by HOT_GROW px of slack; the tooltip anchors on it.
func _hover_rect(i: int) -> Rect2:
	return _rect_of(i, true).grow(HOT_GROW)

#Drawn records keep their pool slots; a nation lead line takes a second slot. Labels sit on whole text px and draw
#their font step at the exact size through their scale, so a resting Label's drawn rect is the text rect the cull saw.
func _fill_pool() -> void:
	var want: Dictionary = {}
	for i: int in _drawn:
		want[i * 2] = true
		if _has_lead(i):
			want[i * 2 + 1] = true
	for key: int in _slot_of.keys():
		if not want.has(key):
			var s: int = _slot_of[key]
			_slot_of.erase(key)
			_pool[s].visible = false
			_slot_key[s] = -1
			_free.append(s)
	for i: int in _drawn:
		if _free.size() < (2 if _has_lead(i) else 1) and not _slot_of.has(i * 2):
			break
		var t: float = _ease_of(i)
		var title: Label = _style(i * 2, t)
		var tsz: Vector2 = title.size * title.scale
		title.position = _text_pos(i, tsz)
		if _has_lead(i):
			var lead: Label = _style(i * 2 + 1, t)
			var lsz: Vector2 = lead.size * lead.scale
			var gap: float = _lead_gap(i)
			var top: Vector2 = (_anchors[i] * _ws - Vector2(lsz.x, lsz.y + gap + tsz.y) * 0.5).round()
			lead.position = top
			title.position = Vector2(title.position.x, roundf(top.y + lsz.y + gap))
	if _drawn != _stacked:
		_stacked = _drawn.duplicate()
		for i: int in _drawn:
			for key: int in [i * 2, i * 2 + 1]:
				if _slot_of.has(key):
					_pool_root.move_child(_pool[int(_slot_of[key])], -1)
	_repaint()
	_pins.queue_redraw()

#The label bitmap is rendered on demand: the viewport sits idle between changes, like the map view at rest.
func _repaint() -> void:
	if _text_view != null:
		_text_view.render_target_update_mode = SubViewport.UPDATE_ONCE

#Eased hover amount of a record: rising for the hovered one, falling for the one it left, 0 for every other.
func _ease_of(i: int) -> float:
	if i < 0:
		return 0.0
	if i == _hover:
		return smoothstep(0.0, 1.0, _hover_t)
	return smoothstep(0.0, 1.0, _leave_t) if i == _leaving else 0.0

#Restyles a slot when its record is new to it, when its line's font step or outline and chip widths changed, or
#while it is hovered or leaving; otherwise only the Label scale follows the exact size.
func _style(key: int, t: float) -> Label:
	if not _slot_of.has(key):
		_slot_of[key] = _free[_free.size() - 1]
		_free.resize(_free.size() - 1)
		_slot_key[int(_slot_of[key])] = -1
	var slot: int = _slot_of[key]
	var l: Label = _pool[slot]
	var i: int = key >> 1
	var lead: bool = key % 2 == 1
	var k: float = font_k(i)
	if _slot_set != _set:
		_slot_set = _set
		_slot_k.fill(NAN)
	var rest: bool = t == 0.0 and i != _hover and i != _leaving
	if rest and _slot_key[slot] == key and _slot_k[slot] == k and _slot_ws[slot] == _ws:
		l.visible = true
		return l
	_slot_k[slot] = k if rest else NAN
	_slot_ws[slot] = _ws
	var pair: Vector2i = MapLabelStyle.sizes(_set, i, lead)
	var step: int = MapLabelStyle.font_step(pair.x, pair.y, t, k)
	var sc: Vector2 = MapLabelStyle.step_scale(pair.x, pair.y, t, k)
	var w: Vector4i = MapLabelStyle.line_widths(pair.x, pair.y, t, k, _ws)
	if _slot_key[slot] != key or _slot_step[slot] != step or _slot_widths[slot] != w or i == _hover or i == _leaving:
		if lead:
			MapLabelStyle.apply_lead(l, _set, i, t, k, _ws)
		else:
			MapLabelStyle.apply(l, _set, i, t, _chips[slot], k, _ws)
		l.reset_size()
		_slot_key[slot] = key
		_slot_step[slot] = step
		_slot_widths[slot] = w
	else:
		l.scale = sc
	l.visible = true
	return l

#Shown labels under the open tooltip box or the cover drop to FADE alpha; the tooltip owner never fades.
func _fade() -> void:
	_faded.clear()
	var box: Rect2 = _tip.get_global_rect() if _tip != null and _tip.visible else Rect2()
	for i: int in _visible:
		var r: Rect2 = Rect2(global_position + _rects[i].position, _rects[i].size)
		var a: float = FADE if box.has_area() and i != _hover and box.intersects(r) else 1.0
		a = minf(a, _covered(r))
		if a < 1.0:
			_faded[i] = a
	for i: int in _drawn:
		for key: int in [i * 2, i * 2 + 1]:
			if _slot_of.has(key):
				_pool[int(_slot_of[key])].modulate.a = _alpha(i)
	_repaint()
	_pins.queue_redraw()
	if _hover >= 0 and _hidden(_hover):
		_set_hover(-1)

#The lowest alpha of the covers over r, 1 when none.
func _covered(r: Rect2) -> float:
	var a: float = 1.0
	for by: StringName in _covers:
		if (_covers[by] as Rect2).intersects(r):
			a = minf(a, float(_cover_alpha[by]))
	return a

#Tooltip or cover fade times the horizon fade alpha times the smoothed presence.
func _alpha(i: int) -> float:
	return float(_faded.get(i, 1.0)) * _horizon_a[i] * smoothstep(0.0, 1.0, _presence[i])

#1 at horizon fade 0 falling to 0 at MapConst.LABEL_FADE_HIDE; 0 hides the label.
static func horizon_alpha(world: Vector3) -> float:
	var f: float = MapCurve.fade(Vector2(world.x, world.z))
	return 0.0 if f >= MapConst.LABEL_FADE_HIDE else 1.0 - f / MapConst.LABEL_FADE_HIDE

#Colour of record i's pin dot, badge ring and icon at its current hover ease.
func pin_ring(i: int) -> Color:
	return MapLabelStyle.pin_tint(_set, i, _ease_of(i))

#Stem, dot, badge ring and icon in the pin tint at the drawn scale; the chip behind the name is the pooled Label's stylebox.
func _draw_pin(i: int) -> void:
	var a: Vector2 = _anchors[i]
	var s: float = drawn_scale_of(i)
	var f: float = _alpha(i)
	var ring: Color = pin_ring(i)
	ring.a = f
	var ink: Color = Color(MapLabelStyle.OUTLINE_COLOR, f)
	var chip: Color = Color(MapLabelStyle.CHIP, f)
	_pins.draw_rect(Rect2(a.x - 1.0, a.y - STEM * s, 2.0, STEM * s), ink)
	_pins.draw_rect(pin_dot(a), ink)
	_pins.draw_rect(Rect2(a.x - 3.0, a.y - 3.0, 6.0, 6.0), ring)
	var b: Rect2 = badge_of(i)
	b.size.y = BADGE * s
	_pins.draw_rect(b.grow(PIN_INK), ink)
	_pins.draw_rect(b, ring)
	_pins.draw_rect(b.grow(-2.0), chip)
	var id: String = MapLabelStyle.icon_id_for(_set.types[i], _set.categories[i])
	var art: Texture2D = Icons.tinted(id, MapLabelStyle.icon_tint(_set, i, ring))
	if art == null:
		if not _warned.has(id):
			_warned[id] = true
			push_warning("MapLabels: no atlas icon for pin id %s" % id)
		return
	var sz: Vector2 = art.get_size() * s
	_pins.draw_texture_rect(art, Rect2(_px(b.get_center() - sz * 0.5), sz), false, Color(1.0, 1.0, 1.0, f))
