class_name MapWidgets extends Control

#The overlay on the map: the active contract modules, the coordinate readout and the guild home button. The open main
#menu hides the widgets. They stay visible but take no input while a window is open or the menu is switched off; this
#node owns that lock and puts every mouse filter back as it found it. It never takes input itself, so the map labels still see
#the map under it.

signal party_clicked(entry_id: int)

@export var map_view_path: NodePath
@export var menu_toggle_path: NodePath
@export var tooltip_path: NodePath

@onready var _contracts: ActiveContracts = $ActiveContracts
@onready var _coords: MapCoords = $MapCoords
@onready var _home: GuildHomeButton = $GuildHomeButton
@onready var _party: PartyTooltip = $PartyTip

var _view: MapView = null
var _walkers: MapWalkerHud = null
var _toggle: MainMenuToggle = null
var _locked: bool = false
var _saved: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view = get_node_or_null(map_view_path) as MapView
	_toggle = get_node_or_null(menu_toggle_path) as MainMenuToggle
	_walkers = MapWalkerHud.new()
	_walkers.name = "WalkerHud"
	_walkers.viewer_host = self
	add_child(_walkers)
	if _view != null:
		var tip: HudTooltip = get_node_or_null(tooltip_path) as HudTooltip
		_contracts.setup(_view)
		_coords.setup(_view)
		_home.setup(_view, tip)
		_link_rig(_view.get_node_or_null("VehicleRig"))
		_walkers.setup(_view, tip, is_locked)
	_contracts.module_added.connect(_on_module_added)
	if _toggle != null:
		_toggle.toggled.connect(_refresh_lock.unbind(1))
		_toggle.enabled_changed.connect(_refresh_lock.unbind(1))
	GuiFrameStack.add_changed_hook(_refresh_lock)
	tree_exiting.connect(GuiFrameStack.remove_changed_hook.bind(_refresh_lock))
	_refresh_lock()


func is_locked() -> bool:
	return _locked


func contracts() -> ActiveContracts:
	return _contracts


func coords() -> MapCoords:
	return _coords


func home_button() -> GuildHomeButton:
	return _home


func party_tip() -> PartyTooltip:
	return _party


func walker_hud() -> MapWalkerHud:
	return _walkers


func _refresh_lock() -> void:
	var menu_shut: bool = _toggle != null and (_toggle.is_menu_visible() or not _toggle.is_enabled())
	var want: bool = GuiFrameStack.depth() > 0 or menu_shut
	if want == _locked:
		return
	_locked = want
	_home.disabled = want
	if want:
		_contracts.collapse_all()
		_party.hide_tip()
		_walkers.hide_tip()
		_saved.clear()
		_ignore(_contracts)
		_ignore(_home)
		return
	for key: Variant in _saved.keys():
		if is_instance_valid(key):
			(key as Control).mouse_filter = _saved[key]
	_saved.clear()


func _ignore(node: Node) -> void:
	var control: Control = node as Control
	if control != null and not _saved.has(control):
		_saved[control] = control.mouse_filter
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_ignore(child)


func _on_module_added(module: HudContractModule) -> void:
	if _locked:
		_ignore(module)


#The vehicle rig is optional: without it the modules fly home and no party tip shows.
func _link_rig(rig: Node) -> void:
	if rig == null:
		return
	if rig.has_signal(&"contract_clicked"):
		rig.connect(&"contract_clicked", party_clicked.emit)
	for child: Node in rig.get_children():
		if child.has_signal(&"hovered"):
			child.connect(&"hovered", _on_party_hover)


func _on_party_hover(entry_id: int) -> void:
	var run: ActiveRun = GameState.active_contracts.get(entry_id) as ActiveRun
	if _locked or run == null:
		_party.hide_tip()
		return
	_party.map_area = _view.get_global_rect()
	_party.show_for(run, PartyTooltip.anchor_for(get_global_mouse_position()))
