class_name MercdaveLayer extends Control

#The MercDave overlay of one HUD: scans the topmost scope for Mercdave, marks unread targets, focuses the shown one and
#places the card. Only the newest layer is live; it moves last in its parent on each scan so its parts take input first.
#While its Runner plays an event the runner drives the card, the focus and the shield, and the layer only places the card.

const MARK_OFFSET: Vector2 = Vector2(-17, -17)
const OUTLINE_PX: int = 4
const EVENT_DIR: String = "res://Resources/Mercdave/Events/"
const DEV_SCENE: String = "res://Scenes/GUI/Mercdave/EventDevPanel.tscn"
const PLAY_FLAG: String = "--event-play"
const FROM_FLAG: String = "--event-from"
const DEV_FLAG: String = "--event-dev"
const SHOT_FLAG: String = "--event-shot"
const PANEL_SHARE: float = 0.5
const POLL_SECONDS: float = 0.25

static var _layers: Array[MercdaveLayer] = []

@onready var shield: HintShield = $Shield
@onready var focus: HintFocus = $Focus
@onready var outline: Panel = $Focus/Outline
@onready var card: HintCard = $Card
@onready var pool: HintMarkers = $Markers
@onready var shake: ScreenShake = $Shake
@onready var _runner: DialogueRunner = $Runner

var markers: Array[HintMarker]:
	get:
		return pool.buttons if pool != null else ([] as Array[HintMarker])

var _root: Control = null
#The box of the top frame the card docks beside; empty for the HUD and scope panels.
var _dock: Rect2 = Rect2()
var _controls: Dictionary = {}
var _placed: Rect2 = Rect2()
var _event_pos: StringName = &""
var _event_pos_rect: Rect2 = Rect2()
var _event_target: Rect2 = Rect2()
var _event_rect: Rect2 = Rect2()
#The top frame and its box at the last event placement; a change of either places the event card again.
var _placed_window: Control = null
var _placed_window_rect: Rect2 = Rect2()
#The content rects the placed event card covers, read again every POLL_SECONDS; a different set places the card again.
var _under: Array[Rect2] = []
var _poll: float = 0.0
#The widest the next event placement may take; each placement lowers it to the width it took, a fresh one resets it.
var _width_cap: float = HintCard.EVENT_W
var _jitter: Vector2 = Vector2.ZERO
var _dev: Control = null
var _labels: MapLabels = null
var _hud_root: Control = null
var _root_rest: Vector2 = Vector2.ZERO
#The key of this layer's card in MapLabels.set_cover.
var _cover_by: StringName = &""


static func live() -> MercdaveLayer:
	for i: int in range(_layers.size() - 1, -1, -1):
		if is_instance_valid(_layers[i]) and _layers[i].is_inside_tree():
			return _layers[i]
	return null


#True on a shown marker, or anywhere while the card is visible (the shield owns the screen), so a click there closes no panel.
static func has_point(point: Vector2) -> bool:
	var layer: MercdaveLayer = live()
	if layer == null or not layer.is_node_ready() or not layer.is_visible_in_tree():
		return false
	return layer.card.visible or layer.pool.has_point(point)


func _enter_tree() -> void:
	_layers.append(self)
	Mercdave.request_scan()


func _exit_tree() -> void:
	_layers.erase(self)
	if is_instance_valid(_labels):
		_labels.set_cover(Rect2(), _cover_by)
	if Mercdave.is_inside_tree():
		Mercdave.request_scan()


func _ready() -> void:
	top_level = true
	z_index = GuiFrameStack.HINT_Z
	mouse_filter = MOUSE_FILTER_IGNORE
	add_to_group(Mercdave.LAYER_GROUP)
	_cover_by = StringName("card%d" % get_instance_id())
	outline.add_theme_stylebox_override(&"panel", GuiStyle.flat(GuiColors.CLEAR, OUTLINE_PX, GuiColors.AMBER))
	pool.marker_pressed.connect(_on_marker)
	card.resized.connect(_place_card)
	if not get_viewport().size_changed.is_connected(Mercdave.request_scan):
		get_viewport().size_changed.connect(Mercdave.request_scan)
	Mercdave.changed.connect(_refresh)
	GuiFrameStack.add_changed_hook(Mercdave.request_scan)
	_aim_shake()
	if _runner.targets != null:
		for row: EventTargetRow in _runner.targets.rows:
			if row.speed >= 0 and row.until != &"":
				_runner.register_until(row.until, _at_speed.bind(row.speed))
	_refresh()
	_launch.call_deferred()


func runner() -> DialogueRunner:
	return _runner


#The global rect of the control with the event id time; empty when none shows.
func time_rect() -> Rect2:
	var c: Control = EventTargets.find(&"time")
	return c.get_global_rect() if c != null else Rect2()


#The screen rect of the guild hall map label; empty while the hall has no label on screen, so the line falls back to auto.
func guild_rect() -> Rect2:
	var labels: MapLabels = _map_labels()
	return label_rect(labels, GuildHallLabel.KEY) if labels != null else Rect2()


#The shown map labels, kept from the last call while they stay visible; none while this layer is outside the tree.
func _map_labels() -> MapLabels:
	if not is_inside_tree():
		return null
	if not is_instance_valid(_labels) or not _labels.is_visible_in_tree():
		_labels = MapLabels.shown_in(get_tree())
	return _labels


#The shown map labels under the visible card hide; a hidden card shows them again.
func _cover_labels() -> void:
	var rect: Rect2 = card.get_global_rect() if card.visible and is_live() else Rect2()
	var was: MapLabels = _labels
	var labels: MapLabels = _map_labels()
	if is_instance_valid(was) and was != labels:
		was.set_cover(Rect2(), _cover_by)
	if labels != null:
		labels.set_cover(rect, _cover_by, 0.0)


#The global rect of the shown label of record key, or Rect2() when that label is not shown.
static func label_rect(labels: MapLabels, key: String) -> Rect2:
	var shown: int = labels.visible_records().find(labels.record_of(key))
	var rects: Array[Rect2] = labels.shown_rects()
	return rects[shown] if shown >= 0 and shown < rects.size() else Rect2()


func dev_rect() -> Rect2:
	return _dev.get_global_rect() if is_instance_valid(_dev) and _dev.is_visible_in_tree() else Rect2()


func refresh() -> void:
	_refresh()


#Where the card of an event line goes: an anchor or auto pos, the rect a time or guild pos sits beside, and the
#target rect of a click line.
func place_line(pos: StringName, pos_rect: Rect2, target: Rect2) -> void:
	_event_pos = pos
	_event_pos_rect = pos_rect
	_event_target = target
	_replace()


#Moves the placed event card by offset; a zero offset puts it back.
func jitter(offset: Vector2) -> void:
	if offset == _jitter:
		return
	_jitter = offset
	if card.visible and card.event_mode:
		_put_event_card()


#Adds the event dev panel bound to the card, the shake and the runner; null and one warning without the scene.
func mount_dev() -> Control:
	if is_instance_valid(_dev):
		return _dev
	if not ResourceLoader.exists(DEV_SCENE):
		_runner.warn("MercdaveLayer: no event dev panel at %s" % DEV_SCENE)
		return null
	_dev = (load(DEV_SCENE) as PackedScene).instantiate() as Control
	add_child(_dev)
	_dev.call(&"bind", card, shake)
	_dev.connect(&"pos_picked", _runner.place_at)
	_dev.connect(&"shake_picked", shake.shake)
	_runner.line_shown.connect(_on_dev_line)
	return _dev


func _on_dev_line(id: StringName) -> void:
	if is_instance_valid(_dev):
		_dev.call(&"show_row", id, EventBook.data(id))


#The shake moves the HUD root of the GameHUD this layer sits in; the top level event card follows the root's offset.
func _aim_shake() -> void:
	var node: Node = get_parent()
	while node != null and not (node is GameHUD):
		node = node.get_parent()
	_hud_root = node.get_node_or_null(^"Root") as Control if node != null else null
	if _hud_root != null:
		_root_rest = _hud_root.position
		var paths: Array[NodePath] = [shake.get_path_to(_hud_root)]
		shake.targets = paths


#How far the running shake has moved the HUD root from where it rests.
func _shake_offset() -> Vector2:
	if not is_instance_valid(_hud_root):
		return Vector2.ZERO
	if shake.moving() == 0:
		_root_rest = _hud_root.position
		return Vector2.ZERO
	return _hud_root.position - _root_rest


func _put_event_card() -> void:
	card.global_position = _event_rect.position + _jitter + _shake_offset()
	_cover_labels()


func _at_speed(_node: EventNode, speed: int) -> bool:
	return GameState.clock != null and GameState.clock.speed == speed


func _launch() -> void:
	if OS.get_cmdline_user_args().has(DEV_FLAG):
		mount_dev()
	var event_name: String = HarnessHook.auto_spec(PLAY_FLAG)
	if event_name == "":
		return
	var path: String = EVENT_DIR + event_name + ".tres"
	var script: EventScript = load(path) as EventScript if ResourceLoader.exists(path) else null
	if script == null:
		_runner.warn("MercdaveLayer: no event script at %s" % path)
		return
	var shot: String = HarnessHook.auto_spec(SHOT_FLAG)
	if shot != "":
		_runner.line_shown.connect(_shoot.bind(shot), CONNECT_ONE_SHOT)
	_runner.play(script, StringName(HarnessHook.auto_spec(FROM_FLAG)))


#Saves the screen once the first line has typed out, then quits.
func _shoot(_id: StringName, path: String) -> void:
	while card.is_typing():
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		_runner.warn("MercdaveLayer: shot not saved to %s (error %d)" % [path, error])
	get_tree().quit()


func is_live() -> bool:
	return live() == self and visible


#The rescan Mercdave.request_scan delivers; a hidden or shadowed layer only hides its parts.
func scan() -> void:
	if not is_live():
		_refresh()
		return
	var parent: Node = get_parent()
	if get_index() < parent.get_child_count() - 1:
		parent.move_child(self, -1)
	var found: Dictionary = HintScope.collect(parent)
	var present: Array[StringName] = found["present"]
	var shown: Array[StringName] = found["visible"]
	_root = found["root"] as Control
	_dock = CardPlacement.box_of(_root) if _root == GuiFrameStack.top() else Rect2()
	_controls = found["controls"]
	Mercdave.set_scope(StringName(found["key"]), present, shown)
	_refresh()


#The control that carries the marker of id, or null when it is gone.
func control_for(id: StringName) -> Control:
	var raw: Variant = _controls.get(id)
	if not is_instance_valid(raw):
		return null
	return raw as Control


func _refresh() -> void:
	if not is_node_ready():
		return
	var on: bool = is_live()
	card.visible = on and (Mercdave.card_open or card.event_mode)
	pool.visible = not Mercdave.hints_suppressed
	if card.visible:
		card.fill()
	_follow()
	_replace()
	if not card.visible:
		_cover_labels()
	set_process(on and (card.visible or not Mercdave.marks.is_empty()))


func _process(delta: float) -> void:
	_follow()
	if card.event_mode:
		if card.visible:
			_keep_event_card(delta)
		return
	var shown: Control = control_for(Mercdave.current)
	if card.visible and (shown.get_global_rect() if shown != null else Rect2()) != _placed:
		_place_card()


#A new top frame or frame box places the event card from scratch; a different set of content under it places it again
#with the width limit kept, so the card never widens between two fresh placements. Neither is read while the HUD shakes:
#the card follows the shake offset.
func _keep_event_card(delta: float) -> void:
	if shake.moving() == 0:
		var top: Control = _top_window()
		if top != _placed_window or CardPlacement.box_of(top) != _placed_window_rect:
			_replace()
			return
		if _content_changed(delta):
			_place_card()
			return
	_put_event_card()


#Markers at the top left of their targets, hidden while a target is clipped; the focus wraps the shown one.
func _follow() -> void:
	pool.follow(self, is_live() and not Mercdave.hints_suppressed)
	if card.event_mode:
		return
	var shown: Control = control_for(Mercdave.current)
	var on: bool = card.visible and shown != null and shown.is_visible_in_tree() and HintScope.on_screen(shown)
	focus.follow(shown.get_global_rect() if on else Rect2(), Mercdave.current, on)


#A placement from scratch: an event card may take the full width again. The card's own resizes place with the cap kept.
func _replace() -> void:
	_width_cap = HintCard.EVENT_W
	_place_card()


func _place_card() -> void:
	if not is_node_ready() or not card.visible:
		return
	if card.event_mode:
		_place_event()
		return
	var marks: Array[Rect2] = []
	for id: StringName in Mercdave.marks:
		var box: Control = control_for(id)
		marks.append(box.get_global_rect() if box != null else Rect2())
	var at: int = Mercdave.marks.find(Mercdave.current)
	var shown: Control = control_for(Mercdave.current)
	if at < 0 and shown != null:
		marks.append(shown.get_global_rect())
		at = marks.size() - 1
	var pos: StringName = HintBook.pos(Mercdave.current)
	var rect: Rect2 = CardPlacement.place(card.size.y, _dock, marks, at, HintScope.control_rects(_root
		if is_instance_valid(_root) else get_parent(), self), CardPlacement.band(get_viewport_rect().size), pos,
		time_rect() if pos == &"time" else Rect2())
	if card.custom_minimum_size.x != rect.size.x:
		card.custom_minimum_size.x = rect.size.x
		card.reset_size()
	card.global_position = rect.position
	_placed = shown.get_global_rect() if shown != null else Rect2()
	_cover_labels()


func _place_event() -> void:
	var marks: Array[Rect2] = []
	if _event_target.has_area():
		marks.append(_event_target)
	var band: Rect2 = CardPlacement.band(get_viewport_rect().size)
	_placed_window = _top_window()
	_placed_window_rect = CardPlacement.box_of(_placed_window)
	var content: Array[Rect2] = _content()
	_event_rect = CardPlacement.place(card.size.y, Rect2(), marks, marks.size() - 1,
		HintScope.control_rects(get_parent(), self), band, _event_pos,
		_event_pos_rect, _width_cap, avoid_rects(band), get_viewport_rect(), content)
	_width_cap = CardPlacement.capped(_width_cap, _event_rect)
	_under = _covered(content, _event_rect)
	_poll = 0.0
	if card.custom_minimum_size.x != _event_rect.size.x:
		card.custom_minimum_size.x = _event_rect.size.x
		card.reset_size()
	_put_event_card()


#The rects of what an event card keeps off in the top frame, or in the HUD when no frame shows, the map labels left out.
func _content() -> Array[Rect2]:
	var skip: Array[Node] = [self]
	var labels: MapLabels = _map_labels()
	if labels != null:
		skip.append(labels)
	var window: Control = _top_window()
	return HintScope.content_rects(window if window != null else get_parent(), skip)


#The rects of content that rect touches.
static func _covered(content: Array[Rect2], rect: Rect2) -> Array[Rect2]:
	return content.filter(func(item: Rect2) -> bool: return item.intersects(rect))


#True when, at most once per POLL_SECONDS, the content the placed event card covers is not what it was at its placement.
func _content_changed(delta: float) -> bool:
	_poll += delta
	if _poll < POLL_SECONDS:
		return false
	_poll = 0.0
	return _covered(_content(), _event_rect) != _under


#The top frame of the stack while it shows, else null (the HUD).
static func _top_window() -> Control:
	var top: Control = GuiFrameStack.top()
	return top if top != null and top.is_visible_in_tree() else null


#What an event card keeps clear of, the first kept longest: the panel of the top modal (it holds the lit target), the
#open menu grid, then each outermost shown panel of the HUD, with the rects that hold the event target ahead of the
#rest. A HUD rect over PANEL_SHARE of band is a backdrop and is left out, as is one inside a rect already listed; the
#modal panel is kept at any size.
func avoid_rects(band: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var top: Control = GuiFrameStack.top()
	if top is GuiModal and top.is_visible_in_tree():
		var modal: Rect2 = (top as GuiModal).panel_rect()
		if modal.has_area():
			out.append(modal)
	var hud: Node = get_parent()
	for grid: Node in hud.find_children("*", "MenuGrid", true, false):
		if (grid as Control).is_visible_in_tree():
			_add_avoid(out, (grid as Control).get_global_rect(), band)
	for node: Node in hud.find_children("*", "PanelContainer", true, false):
		var panel: Control = node as Control
		if panel.is_visible_in_tree() and not is_ancestor_of(panel) and _outermost(panel, hud):
			_add_avoid(out, panel.get_global_rect(), band)
	if not _event_target.has_area():
		return out
	var holders: Array[Rect2] = out.filter(func(r: Rect2) -> bool: return r.encloses(_event_target))
	var rest: Array[Rect2] = out.filter(func(r: Rect2) -> bool: return not r.encloses(_event_target))
	holders.append_array(rest)
	return holders


func _add_avoid(out: Array[Rect2], rect: Rect2, band: Rect2) -> void:
	if not rect.has_area() or not rect.intersects(band) or rect.get_area() > band.get_area() * PANEL_SHARE:
		return
	for kept: Rect2 in out:
		if kept.encloses(rect):
			return
	out.append(rect)


static func _outermost(panel: Control, hud: Node) -> bool:
	var walk: Node = panel.get_parent()
	while walk != null and walk != hud:
		if walk is PanelContainer:
			return false
		walk = walk.get_parent()
	return true


func _on_marker(index: int) -> void:
	if index < Mercdave.marks.size():
		Mercdave.show_hint(Mercdave.marks[index])
