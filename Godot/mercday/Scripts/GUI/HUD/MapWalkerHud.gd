class_name MapWalkerHud extends Node

#The merc cards walking on the map: a hover shows the merc tip beside the cursor, a click opens the merc viewer with no
#roster, a merc hurt on a contract flashes its card and the campaign clock drives the card wobble. The card layer comes
#from MapView.walker_cards once it exists; its atlas keys are merc uids and its frames are the merc idle strips.

#Settable for fixtures; resolved from the view at setup and at each event until it exists.
var cards: MapCardLayer = null
#func() -> bool: true while the map widgets take no input; no tip shows then.
var locked: Callable = Callable()
#Parent of the merc viewer; unset uses this node.
var viewer_host: Node = null
var _view: MapView = null
var _tip: HudTooltip = null
var _fed: MapCardLayer = null
var _shown: bool = false


func setup(view: MapView, tip: HudTooltip, is_locked: Callable) -> void:
	_view = view
	_tip = tip
	locked = is_locked
	if view != null:
		view.hovered.connect(_on_hovered)
		view.clicked.connect(_on_clicked)
	GameState.merc_hurt.connect(_on_hurt)
	GameState.time_hold_changed.connect(_on_hold)
	GameState.speed_changed.connect(_on_speed)
	layer()
	sync_clock()


#The walker card layer, its atlas fed from the merc idle strips and rest frames the first time it is seen; null before
#it exists.
func layer() -> MapCardLayer:
	if cards == null and _view != null:
		cards = _view.walker_cards()
	if cards != null and cards != _fed and cards.atlas != null:
		_fed = cards
		cards.atlas.source = _strip_of
		cards.atlas.refill()
		sync_clock()
	return cards


#The merc uid on the walker card kind / id names (id = atlas slot + 1); -1 for any other hit or a free slot.
func uid_at(kind: int, id: int) -> int:
	var l: MapCardLayer = layer()
	if kind != MapGroupState.Kind.WALKER or l == null or l.atlas == null:
		return -1
	var key: Variant = l.atlas.key_of(id - 1)
	return int(key) if key != null else -1


func sync_clock() -> void:
	var l: MapCardLayer = cards
	var running: bool = MapTrainSound.clock_running()
	if l != null and l.clock_running() != running:
		l.set_clock_running(running)


func is_showing() -> bool:
	return _shown and _tip != null and _tip.visible


#Hides the tip only when this node showed it and no widget took it over since.
func hide_tip() -> void:
	if _shown and _tip != null and _tip.owner_widget() == null:
		_tip.hide_tip()
	_shown = false


func _is_locked() -> bool:
	return locked.is_valid() and bool(locked.call())


#Atlas frames of a merc uid key: the idle strip, then the rest frame; empty for no look.
static func _strip_of(key: Variant) -> Array:
	var out: Array = MercAppearance.idle_strip(int(key))
	var rest: Image = MercAppearance.rest_frame(int(key))
	if not out.is_empty() and rest != null:
		out.append(rest)
	return out


func _on_hovered(kind: int, id: int) -> void:
	var uid: int = uid_at(kind, id)
	var merc_view: MercView = GameState.view_by_uid(uid) if uid > 0 else null
	if merc_view == null or _tip == null or _is_locked():
		hide_tip()
		return
	_tip.show_tip(PartyTooltip.anchor_for(_tip.get_global_mouse_position()), DispatchRosterItem.merc_tip(merc_view))
	_shown = true


func _on_clicked(kind: int, id: int) -> void:
	var uid: int = uid_at(kind, id)
	if uid <= 0 or _is_locked():
		return
	var host: Node = viewer_host if viewer_host != null else self
	if ViewerPopup.show_merc(host, uid) != null:
		hide_tip()


func _on_hurt(_entry_id: int, uid: int) -> void:
	var l: MapCardLayer = layer()
	if l == null or l.atlas == null:
		return
	var slot: int = l.atlas.slot_of(uid)
	if slot >= 0:
		l.flash(slot)


func _on_hold(_held: bool) -> void:
	sync_clock()


func _on_speed(_level: int) -> void:
	sync_clock()
