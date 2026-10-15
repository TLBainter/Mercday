@tool
class_name MapLabels extends Control

#Map label overlay (D41, D42, D49, D52): per-frame projection, stable cull, pooled Labels; hover, pin and click in _input.

#The hovered record changed: entered, left, culled, Esc or a lock; MapView picks its hover again.
signal label_hover_changed

const POOL_SIZE := 256  #every baked record plus its nation lead; the truncation in refresh is a safety net
const PRIORITY: PackedInt32Array = [0, 2, 3, 1, 4, 5]  #tiers in cull order
const NDC_X := 1.2
const NDC_Y := Vector2(-1.2, 1.3)  #screen-down NDC band; the reference keeps cy in -1.3..1.2 with y up
const CELL := 64.0
const STEM := 18.0
const BADGE := 36.0
const LEAD_GAP := 3.0
const HOT_GROW := 5.0
const TIP_SLACK := 8.0
const FADE := 0.25
const INK := Color("#0a0f1c")
const CHIP := Color("#0e1628")
const ORANGE := Color("#f28c28")
const ICON_COLOR: Dictionary = {"capital": Color("#f2d33d"), "city": Color("#f3ead7"), "poi": Color("#9cc6ef"),
	"volcano": Color("#ff7a1a")}
const ICON_ID: Dictionary = {"capital": "map_capital", "city": "map_city", "poi": "map_poi", "volcano": "map_poi",
	"station": "map_station"}

@export var map_view_path: NodePath

var _view: MapView = null
var _set: MapLabelSet = null
var _region: MapRegion = null
var _pool: Array[Label] = []
var _measure: Label = null
#One chip box per pool slot, plus one for the measure Label, so a hovered border colour never leaks between slots.
var _chips: Array[StyleBoxFlat] = []
var _measure_chip: StyleBoxFlat = null
var _warned: Dictionary = {}
#The _visible order the pool Labels are stacked in; the last record draws on top, like its pin.
var _stacked: PackedInt32Array = []
var _sizes: Dictionary = {}
var _hot_sizes: Dictionary = {}
var _anchors: PackedVector2Array = []
#Full rect (text, badge and stem) for hit tests; text rect alone for the cull.
var _rects: Array[Rect2] = []
var _text_rects: Array[Rect2] = []
var _by_tier: Array[PackedInt32Array] = []
var _order: PackedInt32Array = []
var _visible: PackedInt32Array = []
var _shown: PackedByteArray = []
#Per pool slot: record * 2, plus 1 for a nation lead line; -1 when the slot needs restyling.
var _slot_key: PackedInt32Array = []
#Slot key -> pool slot, so a record keeps its Label while the shown order changes.
var _slot_of: Dictionary = {}
var _free: PackedInt32Array = []
var _faded: Dictionary = {}
#A second box that fades the labels under it, set by a tooltip outside the map (HudTooltip).
var _cover: Rect2 = Rect2()
var _hover: int = -1
var _hover_t: float = 0.0
#The record the hover just left, easing back to rest; _leave_t runs 1 to 0 on the same curve as _hover_t.
var _leaving: int = -1
var _leave_t: float = 0.0
var _pinned_tip: int = -1
var _entered_tip: bool = false
var _press_on_label: bool = false
var _queued: bool = false
#Whole px only while the camera is at rest; fractional while it moves, so labels glide instead of stepping.
var _snap: bool = true
@onready var _text_view: SubViewport = $Text/Viewport
@onready var _pool_root: Control = $Text/Viewport/Pool
@onready var _tip: LabelTooltip = $Tooltip

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	if Engine.is_editor_hint():
		return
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
	for s: int in range(POOL_SIZE - 1, -1, -1):
		_free.append(s)
	_anchors.resize(_set.count())
	_rects.resize(_set.count())
	_text_rects.resize(_set.count())
	_shown.resize(_set.count())
	for t: int in MapLabelSet.Tier.size():
		_by_tier.append(_set.of_tier(t))
	resized.connect(_repaint)
	visibility_changed.connect(_repaint)
	_view.gate().frame_rendered.connect(_queue_refresh)
	_view.camera().moved.connect(_queue_refresh)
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
		hit = _hover if _hover >= 0 and _hover_rect(_hover).has_point(at) else _hit(at)
	if event is InputEventMouseMotion:
		if _pinned_tip >= 0 and _keeps_pin(at, in_box):
			return
		_set_hover(hit)
	elif mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		var held: bool = in_box and _pinned_tip >= 0
		if mb.pressed and hit >= 0:
			_set_hover(hit)
			_pinned_tip = hit
			_entered_tip = false
		elif mb.pressed and not held and _pinned_tip >= 0:
			_set_hover(-1)
		if (hit >= 0 or held) if mb.pressed else _press_on_label:
			_press_on_label = mb.pressed
			get_viewport().set_input_as_handled()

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
	if dirty:
		_fill_pool()
	set_process(_hover_t < 1.0 or _hover >= 0 or _leaving >= 0)
func _draw() -> void:
	for i: int in _visible:
		if _pinned(i):
			_draw_pin(i)

func _queue_refresh() -> void:
	if _queued:
		return
	_queued = true
	refresh.call_deferred()

#Projects and culls every record; queued by camera moves and MapRenderGate.frame_rendered, at most once a frame.
func refresh() -> void:
	_queued = false
	if _set == null or _view == null:
		return
	var cam: MapCamera = _view.camera()
	var vp: Vector2 = cam.get_viewport().get_visible_rect().size
	var off: Vector2 = (_view.get_node("Container") as Control).position + _view.global_position - global_position
	_snap = cam.is_settled()
	var tiers: Array[PackedInt32Array] = []
	for tier: int in PRIORITY:
		var cands: PackedInt32Array = []
		for i: int in _by_tier[tier]:
			var p: Vector3 = _set.pos[i]
			var lift: float = MapGroupState.get_channel(MapGroupState.Kind.NATION, _set.nations[i],
				MapGroupState.CH_LIFT) * MapConst.LIFT
			var world: Vector3 = MapSpace.img_to_world(Vector2(p.x, p.z), MapSpace.level_to_y(int(p.y)) + lift)
			if cam.is_position_behind(world):
				continue
			var px: Vector2 = cam.unproject_position(world)
			if not in_ndc(px, vp):
				continue
			_anchors[i] = _px(px * _view.render_scale + off)
			var sz: Vector2 = _size_of(i)
			_text_rects[i] = Rect2(_text_pos(i, sz), sz)
			_rects[i] = _rect_of(i)
			cands.append(i)
		tiers.append(cands)
	_order = stable_order(tiers, _shown)
	_visible = cull(_text_rects, _order, _set.tiers)
	var slots: int = 0
	for k: int in _visible.size():
		slots += 2 if _has_lead(_visible[k]) else 1
		if slots > POOL_SIZE:
			_visible.resize(k)
			break
	_shown.fill(0)
	for i: int in _visible:
		_shown[i] = 1
	if _hover >= 0 and (_blocked() or _shown[_hover] == 0):
		_set_hover(-1)
	if _leaving >= 0 and _shown[_leaving] == 0:
		_leaving = -1
	_fill_pool()
	if _hover >= 0:
		open_tooltip(_hover)
	_fade()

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

#Shown labels under rect fade like those under the label tooltip; Rect2() clears it.
func set_cover(rect: Rect2) -> void:
	_cover = rect
	_fade()

func faded(i: int) -> bool:
	return _faded.has(i)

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

#Greedy, first in order wins; kept rects sit in a CELL px grid so each test reads only nearby rects.
#A POI record tests only against kept POI, capital and city rects, so a POI chip never covers a settlement name
#(tiers indexed by record; empty means every record tests every rect).
static func cull(rects: Array[Rect2], order: PackedInt32Array, tiers: PackedByteArray = PackedByteArray()) -> PackedInt32Array:
	var kept: PackedInt32Array = []
	var grid: Dictionary = {}
	var poi_grid: Dictionary = {}
	for i: int in order:
		var r: Rect2 = rects[i]
		var tier: int = tiers[i] if i < tiers.size() else -1
		var poi: bool = tier == MapLabelSet.Tier.POI
		var blocks_poi: bool = poi or tier == MapLabelSet.Tier.CAPITAL or tier == MapLabelSet.Tier.CITY
		var near: Dictionary = poi_grid if poi else grid
		var lo: Vector2i = Vector2i((r.position / CELL).floor())
		var hi: Vector2i = Vector2i((r.end / CELL).floor())
		var clear: bool = true
		for cy: int in range(lo.y, hi.y + 1):
			for cx: int in range(lo.x, hi.x + 1):
				for k: int in near.get(Vector2i(cx, cy), PackedInt32Array()):
					clear = clear and not rects[k].intersects(r)
		if not clear:
			continue
		kept.append(i)
		for g: Dictionary in ([grid, poi_grid] if blocks_poi else [grid]):
			for cy: int in range(lo.y, hi.y + 1):
				for cx: int in range(lo.x, hi.x + 1):
					var cell: PackedInt32Array = g.get(Vector2i(cx, cy), PackedInt32Array())
					cell.append(i)
					g[Vector2i(cx, cy)] = cell
	return kept
func _blocked() -> bool:
	return _view.is_locked() or _view.is_menu_open()
func _over_map() -> bool:
	var h: Control = get_viewport().gui_get_hovered_control()
	return h != null and (h == _view or _view.is_ancestor_of(h))

#Top-most shown record whose rect holds the point (pins draw in _visible order); -1 when none.
func _hit(at: Vector2) -> int:
	for k: int in range(_visible.size() - 1, -1, -1):
		if _rects[_visible[k]].has_point(at):
			return _visible[k]
	return -1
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
	set_process(i >= 0 or _leaving >= 0)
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
	return _set.tiers[i] == MapLabelSet.Tier.NATION and not _set.leads[i].strip_edges().is_empty()

#Size of the text block (lead line, gap and title for a nation; chip included) at rest or fully hovered, measured once.
func _size_of(i: int, hot: bool = false) -> Vector2:
	var cache: Dictionary = _hot_sizes if hot else _sizes
	if not cache.has(i):
		var t: float = 1.0 if hot else 0.0
		MapLabelStyle.apply(_measure, _set, i, t, _measure_chip)
		var s: Vector2 = _measure.get_minimum_size()
		if _has_lead(i):
			MapLabelStyle.apply_lead(_measure, _set, i, t)
			var l: Vector2 = _measure.get_minimum_size()
			s = Vector2(maxf(s.x, l.x), s.y + l.y + LEAD_GAP)
		cache[i] = s
	return cache[i]

#Top-left of a text block: a pinned chip starts at the badge ink edge, 2 px right of the badge; else centred on the anchor.
func _text_pos(i: int, sz: Vector2) -> Vector2:
	var a: Vector2 = _anchors[i]
	if _pinned(i):
		return _px(Vector2(a.x + BADGE * 0.5 + 2.0, a.y - STEM - (BADGE + sz.y) * 0.5))
	return _px(a - sz * 0.5)

func _px(v: Vector2) -> Vector2:
	return v.round() if _snap else v
func _rect_of(i: int, hot: bool = false) -> Rect2:
	var sz: Vector2 = _size_of(i, hot)
	var r: Rect2 = Rect2(_text_pos(i, sz), sz)
	if _pinned(i):
		r = r.merge(badge_rect(_anchors[i]))
	return r

#Badge and stem above an anchor; the pin part of a record's hit rect.
static func badge_rect(anchor: Vector2) -> Rect2:
	return Rect2(anchor.x - BADGE * 0.5, anchor.y - STEM - BADGE, BADGE, BADGE + STEM)

#Fully hovered rect with the pin and chip, grown by HOT_GROW px of slack; the tooltip anchors on it.
func _hover_rect(i: int) -> Rect2:
	return _rect_of(i, true).grow(HOT_GROW)

#Shown records keep their pool slots; a nation lead line takes a second slot.
func _fill_pool() -> void:
	var want: Dictionary = {}
	for i: int in _visible:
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
	for i: int in _visible:
		if _free.size() < (2 if _has_lead(i) else 1) and not _slot_of.has(i * 2):
			break
		var t: float = _ease_of(i)
		var title: Label = _style(i * 2, t)
		title.position = _text_pos(i, title.size)
		if _has_lead(i):
			var lead: Label = _style(i * 2 + 1, t)
			var top: Vector2 = _px(_anchors[i] - Vector2(lead.size.x, lead.size.y + LEAD_GAP + title.size.y) * 0.5)
			lead.position = top
			title.position.y = top.y + lead.size.y + LEAD_GAP
	if _visible != _stacked:
		_stacked = _visible.duplicate()
		for i: int in _visible:
			for key: int in [i * 2, i * 2 + 1]:
				if _slot_of.has(key):
					_pool_root.move_child(_pool[int(_slot_of[key])], -1)
	_repaint()
	queue_redraw()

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

#Restyles a slot when its record is new to it or while its record is hovered or leaving.
func _style(key: int, t: float) -> Label:
	if not _slot_of.has(key):
		_slot_of[key] = _free[_free.size() - 1]
		_free.resize(_free.size() - 1)
		_slot_key[int(_slot_of[key])] = -1
	var slot: int = _slot_of[key]
	var l: Label = _pool[slot]
	if _slot_key[slot] != key or key >> 1 == _hover or key >> 1 == _leaving:
		if key % 2 == 1:
			MapLabelStyle.apply_lead(l, _set, key >> 1, t)
		else:
			MapLabelStyle.apply(l, _set, key >> 1, t, _chips[slot])
		l.reset_size()
		_slot_key[slot] = key
	l.visible = true
	return l

#Shown labels under the open tooltip box or the cover drop to FADE alpha; the tooltip owner never fades.
func _fade() -> void:
	_faded.clear()
	var box: Rect2 = _tip.get_global_rect() if _tip != null and _tip.visible else Rect2()
	for i: int in _visible:
		var r: Rect2 = Rect2(global_position + _rects[i].position, _rects[i].size)
		if (box.has_area() and i != _hover and box.intersects(r)) or (_cover.has_area() and _cover.intersects(r)):
			_faded[i] = true
		var a: float = FADE if _faded.has(i) else 1.0
		for key: int in [i * 2, i * 2 + 1]:
			if _slot_of.has(key):
				_pool[int(_slot_of[key])].modulate.a = a
	_repaint()
	queue_redraw()

#Atlas icon id of a pin: a station or volcano type wins over the category; anything unlisted is a point of interest.
static func icon_id_for(typ: String, cat: String) -> String:
	var key: String = typ if typ == "station" or typ == "volcano" else cat
	return String(ICON_ID.get(key, ICON_ID["poi"]))

#Type colour of a pin's ring and chip border at rest; a volcano keeps its own colour, anything unlisted is a POI.
static func pin_color(typ: String, cat: String) -> Color:
	var key: String = "volcano" if typ == "volcano" else cat
	return ICON_COLOR.get(key, ICON_COLOR["poi"]) as Color

#Stem, dot, badge with type ring and icon; the chip behind the name is the pooled Label's own stylebox.
func _draw_pin(i: int) -> void:
	var a: Vector2 = _anchors[i]
	var f: float = FADE if _faded.has(i) else 1.0
	var ring: Color = pin_color(_set.types[i], _set.categories[i]).lerp(ORANGE, _ease_of(i))
	ring.a = f
	var ink: Color = Color(INK, f)
	var chip: Color = Color(CHIP, f)
	draw_rect(Rect2(a.x - 1.0, a.y - STEM, 2.0, STEM), ink)
	draw_rect(Rect2(a.x - 5.0, a.y - 5.0, 10.0, 10.0), ink)
	draw_rect(Rect2(a.x - 3.0, a.y - 3.0, 6.0, 6.0), ring)
	var b: Rect2 = Rect2(a.x - BADGE * 0.5, a.y - STEM - BADGE, BADGE, BADGE)
	draw_rect(b.grow(2.0), ink)
	draw_rect(b, ring)
	draw_rect(b.grow(-2.0), chip)
	var id: String = icon_id_for(_set.types[i], _set.categories[i])
	var art: Texture2D = Icons.tinted(id, Color(ring, 1.0))
	if art == null:
		if not _warned.has(id):
			_warned[id] = true
			push_warning("MapLabels: no atlas icon for pin id %s" % id)
		return
	draw_texture(art, _px(b.get_center() - art.get_size() * 0.5), Color(1.0, 1.0, 1.0, f))
