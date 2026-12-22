class_name ActiveContracts extends VBoxContainer

#The column of contract modules at the top left of the map, one per active contract, kept by entry id. The list syncs on
#every contracts_changed, which fires each clock step, so it adds and frees by key and leaves the other modules alone.

signal module_added(module: HudContractModule)

const MODULE_SCENE: PackedScene = preload("res://Scenes/GUI/HUD/ContractModule.tscn")
const GAP_PX: int = 14
#Key of the cover that hides the map labels under the column while it holds a module.
const COVER: StringName = &"rail"

var _view: MapView = null
var _modules: Dictionary = {}
var _cover: MapLabelCover = MapLabelCover.new(COVER, 0.0, true)


func _ready() -> void:
	add_theme_constant_override("separation", GAP_PX)
	GameState.contracts_changed.connect(sync)
	GameState.dispatched.connect(sync.unbind(1))
	item_rect_changed.connect(cover_labels)
	visibility_changed.connect(cover_labels)
	sync()


func _exit_tree() -> void:
	_cover.clear()


func setup(view: MapView) -> void:
	_view = view
	view.labels_changed.connect(cover_labels)
	cover_labels()


func cover_labels() -> void:
	var shown: bool = is_visible_in_tree() and module_count() > 0
	_cover.put(_view.labels() if _view != null else null, get_global_rect() if shown else Rect2())


func module_count() -> int:
	return _modules.size()


func module_for(entry_id: int) -> HudContractModule:
	return _modules.get(entry_id) as HudContractModule


func sync() -> void:
	var ids: Array = GameState.active_contracts.keys()
	ids.sort()
	var changed: bool = false
	for id: Variant in _modules.keys():
		if not ids.has(id):
			var gone: HudContractModule = _modules[id]
			_modules.erase(id)
			remove_child(gone)
			gone.queue_free()
			changed = true
	for id: Variant in ids:
		var run: ActiveRun = GameState.active_contracts[id] as ActiveRun
		if run == null:
			continue
		var module: HudContractModule = _modules.get(id) as HudContractModule
		if module == null:
			module = MODULE_SCENE.instantiate()
			module.pressed.connect(fly_to_party)
			_modules[id] = module
			add_child(module)
			changed = true
		if module.bound_run() != run:
			module.bind(run)
			module_added.emit(module)
		elif module.is_expanded():
			module.refresh_phase()
	if changed:
		cover_labels()


func collapse_all() -> void:
	for module: HudContractModule in _modules.values():
		module.expand(false)


#The camera flies to the party's vehicle when the rig knows it, else to the guild home.
func fly_to_party(entry_id: int) -> void:
	if _view == null:
		return
	var img: Vector2 = LocationPoint.home().img_px
	var rig: Node = _view.get_node_or_null("VehicleRig")
	if rig != null and rig.has_method(&"merc_img"):
		var got: Vector2 = rig.call(&"merc_img", entry_id)
		if MapConst.PLAY_RECT.has_point(Vector2i(got)):
			img = got
	_view.camera().fly_to(img)
