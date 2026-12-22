class_name GuildHud
extends Control

#Runs the founding of the guild hall on the game HUD: plants one build site flag per site, shows the placement card and
#drives the placement tool while the hall is unplaced; the board stays empty and the clock held until the hall stands.
#Nothing shows in a default game.

signal founded
signal highlight_changed(id: StringName)

const CARD_SCENE: PackedScene = preload("res://Scenes/GUI/Guild/GuildPlacementCard.tscn")
const FLAG_SCENE: PackedScene = preload("res://Scenes/GUI/Guild/BuildSiteFlag.tscn")
const VIEWER_SCENE: PackedScene = preload("res://Scenes/GUI/Guild/GuildViewer.tscn")
const WINDOW_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/SubWindow.tscn")
const PEEK_SCENE: PackedScene = preload("res://Scenes/GUI/Guild/GuildPeek.tscn")
const POPUP_SCENE: PackedScene = preload("res://Scenes/GUI/Guild/GuildHallPopup.tscn")
const TAB_KEY: StringName = &"guild"
const TAB_PATH: NodePath = ^"Margin/Rows/TabRowPad/TabRow"
const PAGE_PATH: NodePath = ^"Margin/Rows/PagePanel/PagePad/Pages/TreePage"
const HUD_Z: int = 30
const MANAGE_RADIUS: float = 700.0
const MANAGE_ZOOM: float = 2.0
const MANAGE_ZOOM_STEPS: int = 8

var _view: MapView = null
var _home: GuildHomeButton = null
var _card: GuildPlacementCard = null
var _tool: GuildPlacementTool = null
var _flags: Array[BuildSiteFlag] = []
var _shelved: Array[BoardEntry] = []
var _window: SubWindow = null
var _viewer: Control = null
var _near: bool = false
var _label: GuildHallLabel = null
var _label_lit: bool = false
var _zoom: GuildZoom = null
var _peek: GuildPeek = null
var _popup: GuildHallPopup = null
var _menu_up: bool = false


#Adds a hud under parent and wires it to the map view and the home button found there.
static func attach(parent: Control) -> GuildHud:
	var hud: GuildHud = GuildHud.new()
	hud.name = "GuildHud"
	parent.add_child(hud)
	hud.setup(_find_view(parent), _find_home(parent))
	return hud


static func _find_view(parent: Node) -> MapView:
	for child: Node in parent.get_children():
		if child is MapView:
			return child as MapView
	return null


static func _find_home(parent: Node) -> GuildHomeButton:
	for child: Node in parent.get_children():
		var widgets: MapWidgets = child as MapWidgets
		if widgets != null:
			return widgets.home_button()
	return null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = HUD_Z


func setup(view: MapView, home: GuildHomeButton) -> void:
	_view = view
	_home = home
	if _home != null:
		_home.pressed.connect(open_manage)
	_label = GuildHallLabel.attach(self, _view)
	_label.opened.connect(open_manage)
	_label.lit.connect(_on_label_lit)
	_peek = PEEK_SCENE.instantiate() as GuildPeek
	_peek.source = residents_source()
	add_child(_peek)
	_popup = POPUP_SCENE.instantiate() as GuildHallPopup
	_popup.source = _peek.source
	add_child(_popup)
	_popup.manage_requested.connect(_on_manage_requested)
	hook_zoom()
	var menu: MainMenuToggle = _menu()
	if menu != null:
		menu.toggled.connect(_on_menu)
		_menu_up = menu.is_menu_visible()
	if Onboarding.enabled() and not GuildHallState.is_placed():
		start()


func peek() -> GuildPeek:
	return _peek


func popup() -> GuildHallPopup:
	return _popup


#Resident rows for the peek and popup: the walkers' source when one is set, else the roster.
func residents_source() -> Callable:
	return func() -> Array[Dictionary]:
		var walkers: GuildWalkers = _walkers()
		if walkers != null and walkers.source.is_valid():
			var out: Array[Dictionary] = []
			out.assign(walkers.source.call())
			return out
		return GuildResidents.gather()


func _walkers() -> GuildWalkers:
	var hall: GuildHall = GuildHall.attach(_view) if _view != null else null
	if hall == null or hall.get_parent() == null:
		return null
	return hall.get_parent().get_node_or_null(GuildWalkers.NODE_NAME) as GuildWalkers


#Connects the hover and click of the hall zoom to the peek and popup, once the zoom stands.
func hook_zoom() -> void:
	if _view == null or (_zoom != null and is_instance_valid(_zoom)):
		return
	var hall: GuildHall = GuildHall.attach(_view)
	if hall == null or hall.get_parent() == null:
		return
	_zoom = hall.get_parent().get_node_or_null(GuildZoom.NODE_NAME) as GuildZoom
	if _zoom == null:
		return
	_zoom.piece_hovered.connect(_on_piece_hovered)
	_zoom.piece_clicked.connect(_on_piece_clicked)


func zoom() -> GuildZoom:
	return _zoom


func _on_piece_hovered(key: String) -> void:
	if key == "" or _popup.is_open():
		_peek.hide_peek()
		return
	_peek.show_for(key, get_viewport().get_mouse_position())


func _on_piece_clicked(key: String) -> void:
	_peek.hide_peek()
	_popup.open_for(key, get_viewport().get_mouse_position())


func _on_manage_requested(id: StringName) -> void:
	open_manage()
	var p: UpgradeTreePage = page()
	if p != null:
		p.focus_upgrade(String(id), GuildBuild.level(id) + 1)


func _input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _peek != null and _peek.visible:
		_peek.follow(motion.position)


func is_placing() -> bool:
	return _tool != null and _tool.is_active()


func card() -> GuildPlacementCard:
	return _card


func tool() -> GuildPlacementTool:
	return _tool


func flags() -> Array[BuildSiteFlag]:
	return _flags


#Shows the card and plants the flags of the sites of nation; with nation -1 the --onboarding dev path plants the flags
#of every legal nation and a press founds at once, else the flags of the hall nation stand.
func start(nation: int = -1) -> void:
	if is_placing() or _view == null:
		return
	_card = CARD_SCENE.instantiate() as GuildPlacementCard
	add_child(_card)
	_card.set_cost(int(GuildBuild.can_upgrade(GuildHallSetup.PART_MAIN)["cost"]))
	_tool = GuildPlacementTool.new()
	_tool.info_changed.connect(_on_info_changed)
	_tool.founded.connect(_on_founded)
	_tool.rejected.connect(UiSfx.reject_press)
	_card.move_pressed.connect(_tool.move)
	_card.build_pressed.connect(_tool.build)
	_close_menu()
	if _home != null:
		_home.set_placing(true)
	_shelve_board()
	_tool.begin(_view)
	_plant_flags(nation)
	_sync_card()
	if not Onboarding.changed_hooks.has(_sync_card):
		Onboarding.changed_hooks.append(_sync_card)
	UiSfx.play_summon()


func _plant_flags(nation: int) -> void:
	_clear_flags()
	var dev: bool = nation < 0 and not Onboarding.active()
	var nations: PackedInt32Array = GuildSites.legal_ids() if dev else PackedInt32Array([
		nation if nation >= 0 else GuildHallState.nation_id()])
	for n: int in nations:
		for site: Dictionary in GuildSites.sites(n):
			var flag: BuildSiteFlag = FLAG_SCENE.instantiate() as BuildSiteFlag
			flag.site_id = String(site["id"])
			add_child(flag)
			flag.set_label(String(site["name"]))
			flag.held = _menu_up
			flag.follow(_view, GuildHallMarker.centre_of(site["origin"]))
			flag.chosen.connect(_on_flag_chosen.bind(dev))
			_flags.append(flag)


#A press plans the site; on the dev path it founds at once.
func _on_flag_chosen(id: String, dev: bool) -> void:
	if not is_placing() or not _tool.choose(id):
		return
	if dev:
		_tool.build()


#The card hides while the new-game script runs and while the main menu is open.
func _sync_card() -> void:
	if _card != null and is_instance_valid(_card):
		_card.visible = not Onboarding.active() and not _menu_up


#The open main menu hides the card, the site flags, the peek and the popup.
func _on_menu(menu_visible: bool) -> void:
	_menu_up = menu_visible
	_sync_card()
	for flag: BuildSiteFlag in _flags:
		if is_instance_valid(flag):
			flag.held = menu_visible
	if menu_visible:
		_peek.hide_peek()
		if _popup.is_open():
			_popup.close()


func _clear_flags() -> void:
	for flag: BuildSiteFlag in _flags:
		if is_instance_valid(flag):
			flag.queue_free()
	_flags.clear()
	Onboarding.changed_hooks.erase(_sync_card)


func _exit_tree() -> void:
	if is_placing():
		_tool.end()
	_clear_flags()
	_restore_board()


#Esc, Enter and Space go to the placement tool before any menu sees them.
func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or not is_placing():
		return
	if _tool.key(key.keycode):
		get_viewport().set_input_as_handled()


func _on_info_changed(state: int, info: Dictionary) -> void:
	var was_pending: bool = _card.build_button().disabled == false
	_card.set_info(state, card_info(info))
	if state == GuildPlacementTool.STATE_PENDING and not was_pending:
		UiSfx.play_click(_card.build_button())


#The tool's site record with the nation's difficulty and name added for the card.
static func card_info(info: Dictionary) -> Dictionary:
	var out: Dictionary = info.duplicate()
	var nation: int = int(info.get("nation", 0))
	if nation > 0:
		out["stars"] = float(GuildSites.difficulty(nation))
		out["nation_name"] = MapNations.name_of(nation)
	return out


func _close_menu() -> void:
	var menu: MainMenuToggle = _menu()
	if menu != null:
		menu.set_menu_visible(false)


func _menu() -> MainMenuToggle:
	for sibling: Node in get_parent().get_children():
		if sibling is MainMenuToggle:
			return sibling as MainMenuToggle
	return null


func _shelve_board() -> void:
	var board: ContractBoard = GameState.board
	if board == null or not _shelved.is_empty():
		return
	_shelved.assign(board.entries)
	board.entries.clear()
	GameState.refresh_views()
	GameState.contracts_changed.emit()


func _restore_board() -> void:
	var board: ContractBoard = GameState.board
	if board == null or _shelved.is_empty():
		return
	board.entries.append_array(_shelved)
	_shelved.clear()
	GameState.refresh_views()
	GameState.contracts_changed.emit()


#Ends a placement that has not founded: the tool stops, the card and the site flags go and the board returns.
func clear_sites() -> void:
	if is_placing():
		_tool.end()
	_tool = null
	if _card != null and is_instance_valid(_card):
		_card.queue_free()
	_card = null
	_clear_flags()
	_restore_board()
	if _home != null:
		_home.set_placing(false)


func _on_founded() -> void:
	UiSfx.play_dismiss()
	_clear_flags()
	_restore_board()
	if _home != null:
		_home.set_placing(false)
	_card.queue_free()
	_card = null
	hook_zoom()
	founded.emit()


#The open guild viewer, or null while the build tree is closed.
func viewer() -> Control:
	return _viewer if is_managing() else null


func page() -> UpgradeTreePage:
	var v: Control = viewer()
	return v.get_node(PAGE_PATH) as UpgradeTreePage if v != null else null


func tree() -> UpgradeTree:
	var p: UpgradeTreePage = page()
	return p.tree_node() if p != null else null


func config() -> GuildTreeConfig:
	var p: UpgradeTreePage = page()
	return p.get_node(^"Config") as GuildTreeConfig if p != null else null


func is_managing() -> bool:
	return _viewer != null and is_instance_valid(_viewer) and _window != null and _window.current() == _viewer


#Opens the build tree in the HUD window and brings the camera to the hall at a close zoom; nothing opens while the hall is
#being placed.
func open_manage() -> void:
	if is_placing():
		return
	_close_menu()
	if not is_managing():
		_open_viewer()
	_near = false
	if _view != null:
		var cam: MapCamera = _view.camera()
		cam.fly_to(GuildHallState.img())
		for i in MANAGE_ZOOM_STEPS:
			if cam.zoom_target() >= MANAGE_ZOOM:
				break
			cam.zoom_step(1)
	set_process(true)


func close_manage() -> void:
	if is_managing():
		_window.close()
	_on_closed()


func _open_viewer() -> void:
	_window = _find_window()
	_viewer = _window.open(VIEWER_SCENE) as Control
	(_viewer.get_node(TAB_PATH) as TabStrip).set_active(TAB_KEY)
	var p: UpgradeTreePage = _viewer.get_node(PAGE_PATH) as UpgradeTreePage
	p.hovered.connect(_on_hover_changed)
	if not _window.closed.is_connected(_on_closed):
		_window.closed.connect(_on_closed)


#The HUD popup window beside this hud, else a window of its own.
func _find_window() -> SubWindow:
	if _window != null and is_instance_valid(_window):
		return _window
	for sibling: Node in get_parent().get_children():
		if sibling is SubWindow:
			return sibling as SubWindow
	var own: SubWindow = WINDOW_SCENE.instantiate() as SubWindow
	add_child(own)
	return own


func _on_closed() -> void:
	_on_highlight(&"")
	set_process(false)


func _on_hover_changed(kind: String, key: String) -> void:
	_on_highlight(StringName(key) if kind == "block" else &"")


func _on_label_lit(on: bool) -> void:
	if on:
		_label_lit = true
		_on_highlight(GuildBuild.PART_MAIN)
	elif _label_lit:
		_label_lit = false
		_on_highlight(&"")


func _on_highlight(id: StringName) -> void:
	var marker: GuildHallMarker = GuildHallMarker.attach(_view)
	if marker != null:
		marker.highlight(id)
	var hall: GuildHall = GuildHall.attach(_view)
	if hall != null:
		hall.highlight(id)
	highlight_changed.emit(id)


func _process(_delta: float) -> void:
	if _view == null or not is_managing():
		return
	var far: bool = _view.camera().target().distance_to(GuildHallState.img()) > MANAGE_RADIUS
	if not far:
		_near = true
	elif _near:
		close_manage()
