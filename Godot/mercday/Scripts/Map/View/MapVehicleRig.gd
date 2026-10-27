class_name MapVehicleRig extends Node
#Builds the vehicle sim, wind, smoke, layer, camp pool and picker for a MapView; anim tokens for movers and camp fires.

signal contract_clicked(entry_id: int)

const TOKEN: StringName = &"vehicles"
const KITS_DIR: String = "res://Resources/Map/Baked/vehicle_kits"
const CAMP_TOKEN: StringName = &"camp_fires"

var _view: MapView = null
var _camera: MapCamera = null
var _anim: MapAnimClock = null
var _sprites: MapInstanceLayer = null
var _sim: MapVehicleSim = null
var _merc: MapMercVehicles = null
var _wind: MapWind = null
var _smoke: MapSmoke = null
var _layer: MapVehicleLayer = null
var _pushes: int = 0
var _pool: MapCampPool = null
var _camp_held: bool = false

func setup(view: MapView, camera: MapCamera, anim: MapAnimClock, sprites: MapInstanceLayer) -> void:
	name = "VehicleRig"
	_view = view
	_camera = camera
	_anim = anim
	_sprites = sprites
	_merc = MapMercVehicles.new()
	_sim = MapVehicleSim.new()
	add_child(_sim)
	_sim.setup(MapVehicleTimetable.load_default(), MapVehicleZones.load_default(), _merc)
	_wind = MapWind.new()
	add_child(_wind)
	var ground: Callable = view.picker().surface_y if view.picker() != null else Callable()
	_layer = MapVehicleLayer.new()
	_layer.ground = ground
	_layer.decks = MapVehicleGround.load_default()
	camera.get_parent().add_child(_layer)
	_layer.setup(KITS_DIR)
	_pool = MapCampPool.new()
	_pool.setup(MapData.light_map_texture(), MapCampPool.load_base())
	_smoke = MapSmoke.new()
	_smoke.ground = ground
	camera.get_parent().add_child(_smoke)
	_smoke.setup(_layer.mesh(&"vh_puff"), _layer.material_for("", true), _wind)
	var picker: MapVehiclePicker = MapVehiclePicker.new()
	add_child(picker)
	picker.decks = _layer.decks
	picker.setup(view, camera, _sim)
	view.set_vehicle_hit(picker.hit_pose)
	picker.clicked.connect(contract_clicked.emit)
	_sim.poses_changed.connect(_on_poses)
	camera.view_rect_changed.connect(_on_rect)
	view.visibility_changed.connect(_on_poses)
	GameState.dispatched.connect(_relink.unbind(1))
	GameState.contracts_changed.connect(_relink)
	GameState.game_started.connect(_relink)
	_relink()
	if GameState.clock != null:
		_sim.bind_clock(GameState.clock)
		GameState.clock.ticked.connect(_fires.unbind(2))
		GameState.clock.speed_changed.connect(_token.unbind(1))
	_on_rect(camera.view_rect_img())

func sim() -> MapVehicleSim:
	return _sim

func merc_img(entry_id: int) -> Vector2:
	return _merc.img_of(entry_id) if _merc != null else MapPartyLinks.home_img()

#Mid-tick (clock busy) the closing ticked eases from the shown pose; an idle clock snaps to the new links.
func _relink() -> void:
	_merc.rebuild(MapPartyLinks.new().sync(GameState.active_contracts.values(), GameState.board))
	if GameState.clock == null or not GameState.clock.busy:
		_sim.refresh(CampaignClock.now(), true)

func _on_rect(r: Rect2) -> void:
	_layer.set_window(r)
	var n: int = _pushes
	_sim.set_window(r)
	if _pushes == n:
		_on_poses()

func _on_poses() -> void:
	_pushes += 1
	_layer.push(_sim.poses())
	_pool.set_camps(_layer.camps_all())
	_smoke.feed(_layer.stacks())
	_fires()

func _fires() -> void:
	var night: Variant = MapUniforms.last(&"map_night")
	var on: bool = night != null and float(night) >= 0.5 and _camera.zoom() >= MapVehicleConst.FIRE_SMOKE_MIN_ZOOM
	var pts: PackedVector2Array = (_sprites.window_points() if _sprites != null else PackedVector2Array()).duplicate()
	pts.append_array(_layer.camps())
	_smoke.set_fires(pts, on and _view.is_visible_in_tree(),
		_sprites.window_heights() if _sprites != null else PackedFloat32Array())
	_token()

func _token() -> void:
	_wind.set_active(_view.is_visible_in_tree())
	var held: bool = _view.is_visible_in_tree() and _sim.is_processing() and _sim.moving_in_window()
	var toggle: Callable = _anim.acquire if held else _anim.release
	toggle.call(TOKEN)
	var night: Variant = MapUniforms.last(&"map_night")
	var camp: bool = _view.is_visible_in_tree() and night != null and float(night) >= 0.5 and not _layer.camps().is_empty()
	if camp != _camp_held:
		_camp_held = camp
		(_anim.acquire if camp else _anim.release).call(CAMP_TOKEN)
