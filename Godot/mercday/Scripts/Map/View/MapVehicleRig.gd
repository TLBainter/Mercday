class_name MapVehicleRig extends Node
#Builds the vehicle sim, wind, smoke, layer, camp pool and picker for a MapView; anim tokens for movers, camp fires and hovering airships.

signal contract_clicked(entry_id: int)

const TOKEN: StringName = &"vehicles"
const KITS_DIR: String = "res://Resources/Map/Baked/vehicle_kits"
const CAMP_TOKEN: StringName = &"camp_fires"
const HOVER_TOKEN: StringName = &"hover"
const ROW: StringName = &"ld_vehicles"

var _view: MapView = null
var _camera: MapCamera = null
var _anim: MapAnimClock = null
var _sprites: MapInstanceLayer = null
var _sim: MapVehicleSim = null
var _merc: MapMercVehicles = null
var _yield: MapTrainYield = null
var _yield_hash: int = 0
var _wind: MapWind = null
var _smoke: MapSmoke = null
var _layer: MapVehicleLayer = null
#Kit meshes loaded ahead of the layer build and held until it takes them.
var _kits: Array[Resource] = []
var _pushes: int = 0
var _pool: MapCampPool = null
var _picker: MapVehiclePicker = null
var _card_picker: MapCardPicker = null
var _camp_held: bool = false
var _hover_held: bool = false
var _cam_rect: Rect2 = Rect2()  #camera view rect grown by TRAIN_MARGIN_PX; empty for the whole map
#MapView sets it from the view distance.
var window_margin_px: float = MapConst.VIEW_DIST_PX[MapConst.VIEW_DIST_DEFAULT]

func setup(view: MapView, camera: MapCamera, anim: MapAnimClock, sprites: MapInstanceLayer) -> void:
	bind_parts(view, camera, anim, sprites)
	LoadPace.new().run_inline(setup_steps())

#The parts setup_steps builds on; the rig is in the tree by then.
func bind_parts(view: MapView, camera: MapCamera, anim: MapAnimClock, sprites: MapInstanceLayer) -> void:
	name = "VehicleRig"
	_view = view
	_camera = camera
	_anim = anim
	_sprites = sprites

#The setup in slices a loading screen can drive, each reporting the vehicles row; run after bind_parts.
func setup_steps() -> Array[LoadStep]:
	var steps: Array[LoadStep] = []
	for work: Callable in [_build_sim, _load_kits, _build_layer, _build_effects, _build_pickers, _link]:
		steps.append(LoadStep.of(ROW, work))
	return steps

func _build_sim(_pace: LoadPace) -> void:
	_merc = MapMercVehicles.new()
	_sim = MapVehicleSim.new()
	add_child(_sim)
	_sim.setup(MapVehicleTimetable.load_default(), MapVehicleZones.load_default(), _merc)
	_yield = MapTrainYield.new(MapVehicleTimetable.load_default(), MapTrainCrossings.new(MapVehicleTimetable.load_default(),
		MapMercVehicles.points()))
	_sim.set_yield_plan(_yield)
	_wind = MapWind.new()
	add_child(_wind)

func _load_kits(pace: LoadPace) -> void:
	for id: String in PixelKitVehicles.ids():
		var path: String = KITS_DIR.path_join(id.replace("#", "_") + ".res")
		if ResourceLoader.exists(path):
			_kits.append(load(path))
		if pace.due():
			await pace.frame()

func _build_layer(_pace: LoadPace) -> void:
	_layer = MapVehicleLayer.new()
	_layer.ground = _ground()
	_layer.decks = MapVehicleGround.load_default()
	_camera.get_parent().add_child(_layer)
	_layer.setup(KITS_DIR)
	_kits.clear()

func _build_effects(_pace: LoadPace) -> void:
	_pool = MapCampPool.new()
	_pool.setup(MapData.light_map_texture(), MapCampPool.load_base())
	_smoke = MapSmoke.new()
	_smoke.ground = _ground()
	_camera.get_parent().add_child(_smoke)
	_smoke.setup(_layer.mesh(&"vh_puff"), _layer.material_for("", true), _wind)
	_smoke.gate = _view.gate()
	_smoke.anim = _anim
	GameSettings.map_particles_changed.connect(_smoke.set_particles)
	_layer.walkers().gate = _view.gate()

func _build_pickers(_pace: LoadPace) -> void:
	var picker: MapVehiclePicker = MapVehiclePicker.new()
	add_child(picker)
	picker.decks = _layer.decks
	picker.setup(_view, _camera, _sim)
	_picker = picker
	_card_picker = MapCardPicker.new()
	_card_picker.name = "WalkerPicker"
	add_child(_card_picker)
	_card_picker.spec = _layer.walkers().spec
	_card_picker.ground = _ground()
	_card_picker.project = picker.band_point
	picker.hit_source = hit_pose

func _link(_pace: LoadPace) -> void:
	_view.set_vehicle_hit(hit_pose)
	_picker.clicked.connect(contract_clicked.emit)
	_sim.poses_changed.connect(_on_poses.bind(true))
	_camera.view_rect_changed.connect(_on_rect)
	_view.visibility_changed.connect(_on_poses)
	GameState.dispatched.connect(_relink.unbind(1))
	GameState.contracts_changed.connect(_relink)
	GameState.game_started.connect(_relink)
	_relink()
	if GameState.clock != null:
		GameState.clock.ticked.connect(_take_halts.unbind(2))
		_sim.bind_clock(GameState.clock)
		GameState.clock.ticked.connect(_fires.unbind(2))
		GameState.clock.speed_changed.connect(_token.unbind(1))
	_on_rect(_camera.view_rect_img())

func _ground() -> Callable:
	return _view.picker().surface_y if _view.picker() != null else Callable()

func sim() -> MapVehicleSim:
	return _sim

func wind() -> MapWind:
	return _wind

#The card layer of the foot parties; null before setup.
func walkers() -> MapCardLayer:
	return _layer.walkers() if _layer != null else null

#The walker card under band_px, else the nearest linked vehicle (MapVehiclePicker.hit_pose); {} none.
func hit_pose(band_px: Vector2) -> Dictionary:
	var w: Dictionary = _layer.walker_source().hit(_card_picker, band_px) if _layer != null else {}
	if not w.is_empty() or _picker == null:
		return w
	return _picker.hit_pose(band_px)

func merc_img(entry_id: int) -> Vector2:
	return _merc.img_of(entry_id) if _merc != null else MapPartyLinks.home_img()

#Hands the view the halt lists the scheduler of each link's board entry holds now, ahead of the sim's poses of the tick.
func _take_halts() -> void:
	if _merc == null or GameState.board == null:
		return
	var fresh: Dictionary = {}
	for id: int in _merc.link_ids():
		fresh[id] = MapPartyLinks.entry_halts(GameState.board.entry(id))
	_merc.take_halts(fresh)

#Mid-tick (clock busy) the closing ticked eases from the shown pose; an idle clock snaps to the new links.
func _relink() -> void:
	_merc.rebuild(MapPartyLinks.new().sync(GameState.active_contracts.values(), GameState.board))
	var wins: Array[Dictionary] = _merc.crossing_windows()
	var h: int = hash(wins)
	if _yield != null and h != _yield_hash:
		_yield_hash = h
		_yield.build(wins, CampaignClock.now())
	_sim.relink_windows()
	if GameState.clock == null or not GameState.clock.busy:
		_sim.refresh(CampaignClock.now(), true)

#The vehicle windows grow past the camera view rect by window_margin_px; an empty rect stays empty (whole map). The poses
#are pushed again only when the window holds a different set of them; the fires follow the sprite window either way.
func _on_rect(r: Rect2) -> void:
	var w: Rect2 = r.grow(window_margin_px) if r.has_area() else r
	_cam_rect = r.grow(MapVehicleConst.TRAIN_MARGIN_PX) if r.has_area() else Rect2()
	var differs: bool = _layer.set_window(w)
	var n: int = _pushes
	_sim.set_window(w)
	if _pushes != n:
		return
	if differs:
		_on_poses()
	else:
		_fires()

#Pushes the poses to the layer, camps and smoke and marks the render gate; a sim push marks it only when a changed pose
#lies inside _cam_rect.
func _on_poses(sim_push: bool = false) -> void:
	_pushes += 1
	MapTickTiming.enter(MapTickTiming.PUSH)
	_layer.push(_sim.poses())
	_pool.set_camps(_layer.camps_all())
	_smoke.feed(_layer.stacks())
	_fires()
	var gate: MapRenderGate = _view.gate() if _view != null else null
	var seen: bool = not sim_push or not _cam_rect.has_area() or _cam_rect.intersects(_sim.changed_rect(), true)
	if gate != null and seen:
		gate.mark_dirty()
	MapTickTiming.leave(MapTickTiming.PUSH)

func _fires() -> void:
	var night: Variant = MapUniforms.last(&"map_night")
	var on: bool = night != null and float(night) >= 0.5 and _camera.zoom() >= MapVehicleConst.FIRE_SMOKE_MIN_ZOOM
	var pts: PackedVector2Array = (_sprites.window_points() if _sprites != null else PackedVector2Array()).duplicate()
	pts.append_array(_layer.camps())
	_smoke.zoom = _camera.zoom()
	_pool.set_lights(_layer.camps(), _cam_rect.get_center(), _camera.zoom())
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
	var hover: bool = _view.is_visible_in_tree() and _layer.hovers() > 0
	if hover != _hover_held:
		_hover_held = hover
		(_anim.acquire if hover else _anim.release).call(HOVER_TOKEN)
