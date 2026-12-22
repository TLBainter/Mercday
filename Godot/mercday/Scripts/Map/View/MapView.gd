@tool
class_name MapView extends Control
#Root of the map band: wires camera, gate, layers, picker and highlight, routes input and applies the HUD lock.

signal hovered(kind: int, id: int)
signal clicked(kind: int, id: int)
signal lock_changed(locked: bool)
signal labels_changed
#Sent only while nation_pick is on; nation 0 is open water or unclaimed ground.
signal nation_hovered(nation: int, screen_pos: Vector2)
signal nation_pressed(nation: int)
#Sent when is_covered() changes, and when quiet changes.
signal covered_changed(on: bool)
#Sent once, after the last build step.
signal built

const CLICK_SLOP: float = 4.0
#Device id of the events a scripted series sends; set_scripted_input(true) lets only these reach _gui_input.
const SCRIPT_DEVICE: int = InputEvent.DEVICE_ID_EMULATION
const NO_BAKE_WARNING: String = "MapView: no baked terrain at " + MapData.TERRAIN_INDEX + "; the map stays hidden"
#MINIMAL's band px per render px.
const LOW_SHRINK: int = 2
#Held on the anim clock while the map shows (MINIMAL water loops on it) and on the gate above MINIMAL (the water clock runs).
const WATER_TOKEN: StringName = &"water"
const WATER_FINE: StringName = &"WaterFine"
const ROW_HEIGHT: StringName = &"ld_height"
const ROW_NATIONS: StringName = &"ld_nations"
const ROW_SETTLEMENTS: StringName = &"ld_settlements"
const ROW_AUDIO: StringName = &"ld_audio"
const ROW_WATER: StringName = &"ld_shaders_water"
const ROW_FX: StringName = &"ld_shaders_fx"
#Loading.tsv row of each chunk layer's first view, by layer node name.
const LAYER_ROWS: Dictionary = {
	"Terrain": ROW_HEIGHT, "Foliage": &"ld_biomes", "Ground": &"ld_biomes", "Settlements": ROW_SETTLEMENTS,
	"Forts": ROW_SETTLEMENTS, "Structures": ROW_SETTLEMENTS, "Routes": &"ld_routes", "Rail": &"ld_routes",
}

@export var nation_pick: bool = false:
	set(v):
		nation_pick = v
		_pick_nation = 0

@onready var _container: SubViewportContainer = $Container
@onready var _vp: SubViewport = $Container/Viewport
@onready var _camera: MapCamera = $Container/Viewport/World/Camera
@onready var _gate: MapRenderGate = $Gate
@onready var _input: MapCameraInput = $Input
@onready var _picker: MapPicker = $Picker
@onready var _highlight: MapHighlight = $Highlight
var _layers: Array[MapLayer] = []
var _locked: bool = false
var _hold: bool = false
var _hold_covers: bool = true
var _covered: bool = false
var _quiet: bool = false
#While set, a paused clock does not duck the ambience.
var live_paused: bool = false
var _scripted: bool = false
var _menu_open: bool = false
var _saved_filters: Dictionary = {}
var _press_at: Vector2 = Vector2.ZERO
#kind, id and 1 when the cursor is over the map image (0 is off the map).
var _hover: Vector3i = Vector3i.ZERO
var _mouse_in: bool = false
#F7/F8/F9 debug readouts, built on the first key press after the map readies.
var _debug: MapDebugReadout = null
#Label overlay; while it holds a hovered or pinned record the map hover follows that record.
var _labels: MapLabels = null
var _labels_shown: bool = true
var _pick_nation: int = 0
#Band px per render px; MapPicker divides by it.
var render_scale: Vector2 = Vector2(LOW_SHRINK, LOW_SHRINK)
#Night driver, fire frame clock and fire cards; game branch only.
var _day: MapDayNight = null
var _anim: MapAnimClock = null
var _sprites: MapInstanceLayer = null
var _vehicle_hit: Callable = Callable()
var _rig: MapVehicleRig = null
#The rig a step list holds until its step adds it; freed with the view when no step ran.
var _rig_pending: MapVehicleRig = null
var _water_cover: MapWaterCover = null
var _water_quality: int = GameSettings.MapQuality.MINIMAL
var _water_clock: MapWaterClock = null
#Clipmap sea mesh around the camera target, shown at water ULTRA for the vertex swell.
var _water_fine: MapWaterMesh = null
var _stings: MapStings = null
#The map tool that takes the hover and the click while set; it answers hover(img) and click(img).
var _tool: Object = null
var _ambience: MapAmbience = null
var _deferred: bool = false
var _steps_given: bool = false
var _built: bool = false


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
		push_warning(NO_BAKE_WARNING)
		_container.visible = false
		_gate.set_locked(true)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)
		return
	if _deferred:
		set_process(false)
		return
	LoadPace.new().run_inline(build_steps())


#Call before the view enters the tree: _ready then only finds the layers and checks the bake, and the caller runs
#build_steps() through a LoadPace.
func defer_build() -> void:
	_deferred = true
	var picker: MapPicker = get_node_or_null(^"Picker") as MapPicker
	if picker != null:
		picker.deferred = true
	var world: MapWorld = get_node_or_null(^"Container/Viewport/World") as MapWorld
	if world != null:
		world.defer_bind = true


#The whole build as Loading.tsv rows and slices, in the order a plain _ready runs it; empty in the editor, without a bake,
#before the view is ready and on every call after the first.
func build_steps() -> Array[LoadStep]:
	var steps: Array[LoadStep] = []
	if _steps_given or not is_node_ready() or Engine.is_editor_hint() or not MapData.has_bake():
		return steps
	_steps_given = true
	var picker: MapPicker = get_node_or_null(^"Picker") as MapPicker
	if picker != null and picker.deferred:
		steps.append(LoadStep.of(ROW_HEIGHT, _setup_picker.bind(picker.setup_levels)))
		steps.append(LoadStep.of(ROW_NATIONS, _setup_picker.bind(picker.setup_nations)))
		steps.append(LoadStep.of(ROW_SETTLEMENTS, _setup_picker.bind(picker.setup_settlements)))
	var look: MapNationLookTable = MapNationLookTable.shared()
	for field: Callable in [look.cloud_field, look.grade_field.bind(false), look.grade_field.bind(true)]:
		steps.append(LoadStep.of(ROW_NATIONS, _warm_field.bind(field)))
	steps.append(LoadStep.of(ROW_NATIONS, _bind_world))
	steps.append(LoadStep.of(ROW_HEIGHT, _bind_gate))
	for layer: MapLayer in _layers:
		steps.append(LoadStep.of(LAYER_ROWS.get(String(layer.name), ROW_HEIGHT), _first_view.bind(layer)))
	steps.append(LoadStep.of(ROW_HEIGHT, _wire))
	steps.append(LoadStep.of(ROW_SETTLEMENTS, _build_fires))
	steps.append(LoadStep.of(ROW_FX, _build_day))
	var rig: MapVehicleRig = MapVehicleRig.new()
	_rig_pending = rig
	steps.append(LoadStep.of(MapVehicleRig.ROW, _add_rig.bind(rig)))
	steps.append_array(rig.setup_steps())
	for work: Callable in [_build_water_clock, _build_water_fine, _build_water_cover]:
		steps.append(LoadStep.of(ROW_WATER, work))
	steps.append(LoadStep.of(ROW_HEIGHT, _build_view_distance))
	for work: Callable in [_warm_field.bind(look.rain_field), _warm_field.bind(look.glow_field),
			_warm_shaders.bind(MapWeatherPools), _build_atmosphere, _warm_shaders.bind(MapWeatherMasses), _build_climate,
			_build_weather_sim, _build_weather, _build_nation_look, _warm_shaders.bind(MapGroundMist), _build_ground_mist,
			_warm_shaders.bind(MapCyfrolaefMist), _warm_shaders.bind(MapCyfrolaefPuffs), _build_cyf_mist,
			_warm_shaders.bind(MapCyfrolaefTendrils), _build_tendrils, _build_glow]:
		steps.append(LoadStep.of(ROW_FX, work))
	steps.append(LoadStep.of(MapSway.ROW, _build_sway))
	for work: Callable in [_build_ambience, _build_weather_sound, _build_stings, _build_train_sound, _finish]:
		steps.append(LoadStep.of(ROW_AUDIO, work))
	return steps


#True once the last build step has run.
func is_built() -> bool:
	return _built


func _setup_picker(_pace: LoadPace, part: Callable) -> void:
	part.call()


#Builds one cached nation look field ahead of the step that binds it.
func _warm_field(_pace: LoadPace, field: Callable) -> void:
	field.call()


#Driven, compiles each Shader constant of script on a throwaway material, one shader a frame since the compile lands
#in the frame after the request, so the child that holds them pays no first use in its own step; inline it does nothing.
func _warm_shaders(pace: LoadPace, script: Script) -> void:
	if not pace.driven:
		return
	for value: Variant in script.get_script_constant_map().values():
		if value is Shader:
			var material: ShaderMaterial = ShaderMaterial.new()
			material.shader = value as Shader
			material.get_rid()
			await pace.frame()


func _build_climate(_pace: LoadPace) -> void:
	MapWeather.prepare_climate()


func _build_weather_sim(_pace: LoadPace) -> void:
	MapWeather.sim()


func _bind_world(_pace: LoadPace) -> void:
	var world: MapWorld = get_node_or_null(^"Container/Viewport/World") as MapWorld
	if world != null:
		world.finish_bind()


func _bind_gate(_pace: LoadPace) -> void:
	MapUniforms.set_gate(_gate)
	_camera.set_gate(_gate)


#Inline the in-view chunks load blocking; driven they load on threads and the step waits, a frame at a time, until every
#one is resident, so none fades in after the build.
func _first_view(pace: LoadPace, layer: MapLayer) -> void:
	layer.set_gate(_gate)
	layer.load_margin = MapConst.VIEW_DIST_CHUNKS[GameSettings.map_view_distance]
	_camera.view_rect_changed.connect(layer.set_view_rect)
	layer.block_first = not pace.driven
	layer.set_view_rect(_camera.view_rect_img())
	while layer.first_view_left() > 0:
		if not (layer.is_inside_tree() and layer.can_process()):
			layer.finish_first_view()
			break
		pace.report(layer.first_view_progress())
		await pace.frame()
	layer.block_first = true


func _wire(_pace: LoadPace) -> void:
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


func _build_fires(_pace: LoadPace) -> void:
	_sprites = get_node("Container/Viewport/Sprites") as MapInstanceLayer
	_anim = MapAnimClock.new()
	_day = MapDayNight.new()
	add_child(_anim)
	add_child(_day)
	_sprites.setup_fires()
	_camera.view_rect_changed.connect(_sprites.set_window)
	_sprites.set_window(_camera.view_rect_img())


func _build_day(_pace: LoadPace) -> void:
	_day.bind(_anim, _sprites)
	if GameState.clock != null:
		_day.bind_clock(GameState.clock)
	else:
		_day.refresh(CampaignClock.now(), true)
	MapUniforms.set_light_quality(GameSettings.map_light_quality)
	if not GameSettings.map_light_quality_changed.is_connected(MapUniforms.set_light_quality):
		GameSettings.map_light_quality_changed.connect(MapUniforms.set_light_quality)


func _add_rig(_pace: LoadPace, rig: MapVehicleRig) -> void:
	_rig = rig
	_rig_pending = null
	add_child(_rig)
	_rig.bind_parts(self, _camera, _anim, _sprites)


func _build_water_clock(_pace: LoadPace) -> void:
	_water_clock = MapWaterClock.new()
	_water_clock.wind = _rig.wind()
	add_child(_water_clock)


func _build_water_fine(_pace: LoadPace) -> void:
	_water_fine = _make_water_fine()


func _build_water_cover(_pace: LoadPace) -> void:
	_water_cover = MapWaterCover.new()
	_camera.view_rect_changed.connect(_water_cover.update)
	_water_cover.update(_camera.view_rect_img())
	visibility_changed.connect(_hold_water)
	apply_water_quality(GameSettings.map_water_quality)
	GameSettings.map_water_quality_changed.connect(apply_water_quality)


func _build_view_distance(_pace: LoadPace) -> void:
	apply_view_distance(GameSettings.map_view_distance)
	GameSettings.map_view_distance_changed.connect(apply_view_distance)


#Weather look, weather simulation, nation look, ground mist, Cyfrolaef mist and tendrils, glow and foliage sway children,
#one step each; MapShot and the tests reach them by node name.
func _build_atmosphere(_pace: LoadPace) -> void:
	var atmosphere: MapAtmosphere = MapAtmosphere.new()
	add_child(atmosphere)
	atmosphere.setup(self, _camera, _gate)


func _build_weather(_pace: LoadPace) -> void:
	var weather: MapWeather = MapWeather.new()
	add_child(weather)
	weather.setup(self, _camera, _gate, _atmosphere())


func _build_nation_look(_pace: LoadPace) -> void:
	var look: MapNationLook = MapNationLook.new()
	add_child(look)
	look.setup(self, _gate, _atmosphere(), get_node("Weather") as MapWeather)


func _build_ground_mist(_pace: LoadPace) -> void:
	var mist: MapGroundMist = MapGroundMist.new()
	_camera.get_parent().add_child(mist)
	mist.setup(self, _camera, _gate)


func _build_cyf_mist(_pace: LoadPace) -> void:
	var cyf_mist: MapCyfrolaefMist = MapCyfrolaefMist.new()
	_camera.get_parent().add_child(cyf_mist)
	cyf_mist.setup(self, _camera, _gate)


func _build_tendrils(_pace: LoadPace) -> void:
	var tendrils: MapCyfrolaefTendrils = MapCyfrolaefTendrils.new()
	_camera.get_parent().add_child(tendrils)
	tendrils.setup(self, _camera, _gate)


func _build_glow(_pace: LoadPace) -> void:
	var glow: MapGlow = MapGlow.new()
	add_child(glow)
	glow.setup(($Container/Viewport/World/Env as WorldEnvironment).environment, _camera, _atmosphere())


func _build_sway(_pace: LoadPace) -> void:
	var sway: MapSway = MapSway.new()
	add_child(sway)
	sway.setup(self, _camera, _gate, $Container/Viewport/World/Foliage as MapLayer)


func _build_ambience(_pace: LoadPace) -> void:
	_ambience = MapAmbience.new()
	add_child(_ambience)
	_ambience.setup(self, _camera, _day)


func _build_weather_sound(_pace: LoadPace) -> void:
	var weather_sound: MapWeatherSound = MapWeatherSound.new()
	_ambience.add_child(weather_sound)
	weather_sound.ambience = _ambience
	weather_sound.setup(self, _camera, _atmosphere())


func _build_stings(_pace: LoadPace) -> void:
	_stings = MapStings.new()
	add_child(_stings)
	_stings.setup(self, MapStings.camera_nation.bind(_camera))
	_ambience.stings = _stings


func _build_train_sound(_pace: LoadPace) -> void:
	var train_sound: MapTrainSound = MapTrainSound.new()
	add_child(train_sound)
	train_sound.setup(self, _camera, _rig.sim())


func _finish(_pace: LoadPace) -> void:
	if MapAmbienceDebug.launch_flag():
		MapAmbienceDebug.attach(self)
	if MapStormShowcase.on():
		MapStormShowcase.attach(self)
		GameState.game_started.connect(snap_day)
	_refresh_lock()
	_built = true
	built.emit()


func _atmosphere() -> MapAtmosphere:
	return get_node("Atmosphere") as MapAtmosphere


#The editor tab shows the start pose only: no gate statics, dirty hook, frame hooks, picker or input.
func _editor_preview() -> void:
	set_process(false)
	if not MapData.has_bake():
		push_warning(NO_BAKE_WARNING)
	_camera.set_gate(_gate)
	for layer: MapLayer in _layers:
		layer.set_gate(_gate)


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	GuiFrameStack.remove_changed_hook(_on_frames_changed)
	MapGroupState.set_dirty_hook(Callable())
	if _day != null:
		_day.unbind_clock()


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


#Image px of the ground under the cursor; (-1, -1) when the cursor is off the map or the map is locked.
func cursor_img() -> Vector2:
	if not _mouse_in or _locked or _picker == null:
		return Vector2(-1.0, -1.0)
	return _picker.band_to_img(get_local_mouse_position())


func layers() -> Array[MapLayer]:
	return _layers


#True while any layer still loads or waits to add a chunk.
func streaming() -> bool:
	for layer: MapLayer in _layers:
		if layer.streaming():
			return true
	return false


#The vehicle rig's hit_pose; a linked vehicle under the cursor takes the hover and the click.
func set_vehicle_hit(f: Callable) -> void:
	_vehicle_hit = f


func highlight() -> MapHighlight:
	return _highlight


#The card layer of the foot parties on the vehicle rig; null before the rig exists.
func walker_cards() -> MapCardLayer:
	return _rig.walkers() if _rig != null else null


#While a tool is set, settlement, vehicle and nation picks and clicks are off; the tool gets the ground point under the
#cursor on every hover and on every click. The tool answers hover(img: Vector2) and click(img: Vector2).
func set_tool(tool: Object) -> void:
	_tool = tool
	_set_hover(0, 0, false)
	if tool != null:
		repick()


func active_tool() -> Object:
	return _tool


func is_locked() -> bool:
	return _locked


#MapLabels registers itself; a label hover change re-resolves the map hover without mouse motion.
func set_labels(labels: MapLabels) -> void:
	if _labels != null and _labels.label_hover_changed.is_connected(repick):
		_labels.label_hover_changed.disconnect(repick)
	_labels = labels
	if labels != null:
		labels.label_hover_changed.connect(repick)
		_sync_labels()
	labels_changed.emit()


func labels() -> MapLabels:
	return _labels


#Off hides the name labels and their tooltips; settlement, temple and point of interest hover falls to the nation.
func set_labels_shown(on: bool) -> void:
	_labels_shown = on
	_sync_labels()
	repick()


#The labels draw only while they are shown and the main menu is closed.
func _sync_labels() -> void:
	if _labels != null:
		_labels.visible = _labels_shown and not _menu_open


func labels_shown() -> bool:
	return _labels_shown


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
	var even: bool = MapRenderScale.is_integer_ratio(ws / f)
	_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if even else CanvasItem.TEXTURE_FILTER_LINEAR
	render_scale = band / Vector2(_vp.size)
	_gate.mark_dirty()


#Water shader tier; above MINIMAL the shown water holds the gate and runs the water clock; ULTRA shows the fine mesh.
func apply_water_quality(q: int) -> void:
	_water_quality = clampi(q, GameSettings.MapQuality.MINIMAL, GameSettings.MapQuality.ULTRA)
	MapUniforms.set_water_quality(_water_quality)
	if _water_fine != null:
		_water_fine.visible = _water_quality == GameSettings.MapQuality.ULTRA
	_hold_water()
	_gate.mark_dirty()


func water_clock() -> MapWaterClock:
	return _water_clock


#The clipmap sea mesh beside the Water plane, sharing its material and following the camera.
func _make_water_fine() -> MapWaterMesh:
	var water: MeshInstance3D = get_node_or_null(^"Container/Viewport/World/Water") as MeshInstance3D
	if water == null:
		return null
	var fine: MapWaterMesh = MapWaterMesh.new()
	fine.name = WATER_FINE
	fine.visible = false
	water.get_parent().add_child(fine)
	fine.setup(water, _camera)
	return fine


#Level indexes MapConst.VIEW_DIST_CHUNKS and VIEW_DIST_PX for the chunk layers, the label fade edge, fires and
#vehicles; the camera then re-sends its view rect to all of them.
func apply_view_distance(level: int) -> void:
	var i: int = clampi(level, 0, MapConst.VIEW_DIST_CHUNKS.size() - 1)
	var px: float = MapConst.VIEW_DIST_PX[i]
	for layer: MapLayer in _layers:
		layer.load_margin = MapConst.VIEW_DIST_CHUNKS[i]
	if _sprites != null:
		_sprites.window_margin_px = px
	if _rig != null:
		_rig.window_margin_px = px
	_camera.set_view_margin(px)


func _hold_water() -> void:
	if _anim == null:
		return
	var shown: bool = is_visible_in_tree()
	(_anim.acquire if shown else _anim.release).call(WATER_TOKEN)
	var dynamic: bool = shown and _water_quality > GameSettings.MapQuality.MINIMAL
	MapRenderGate.hold(_gate, WATER_TOKEN, _gate.is_held(WATER_TOKEN), dynamic)
	if _water_clock != null:
		(_water_clock.start if dynamic else _water_clock.stop).call()


func _requality() -> void:
	apply_quality(GameSettings.map_quality)


#MainMenuToggle calls it when the main menu shows or hides; the menu locks input, the gate follows frames only.
func set_menu_open(v: bool) -> void:
	_menu_open = v
	_sync_labels()
	if MapData.has_bake():
		_refresh_lock()


func is_menu_open() -> bool:
	return _menu_open


#A scripted hold: the map stays shut through frame and menu changes until the hold is released. A hold with covers
#off takes the input only: weather, ambience and sounds treat the map as shown.
func set_locked(v: bool, covers: bool = true) -> void:
	_hold = v
	_hold_covers = covers
	_apply_shut()


#True while a frame, the main menu or a covering hold hides the map from the player.
func is_covered() -> bool:
	return GuiFrameStack.depth() > 0 or _menu_open or (_hold and _hold_covers)


#While quiet the ambience stays off; set while an opaque cover hides the whole screen.
func set_quiet(on: bool) -> void:
	if on == _quiet:
		return
	_quiet = on
	covered_changed.emit(is_covered())


func is_quiet() -> bool:
	return _quiet


#True once the weather shows and the ambience plays uncovered with its emitters built; true with no ambience.
func scene_live() -> bool:
	if not MapWeather.view_shown(self):
		return false
	if _ambience == null:
		return true
	return _ambience.is_active() and not _ambience.is_covered() and _ambience.emitters != null \
		and _ambience.emitters.is_ready()


#Lights nation n as the hovered nation while the map is locked under its card; n of 0 or less clears it.
func mark_nation(n: int) -> void:
	if _highlight == null:
		return
	if n <= 0:
		_hover = Vector3i.ZERO
		_highlight.clear()
	else:
		_hover = Vector3i(MapGroupState.Kind.NATION, n, 1)
		_highlight.set_hover(MapGroupState.Kind.NATION, n)
	set_process(true)


#Mouse filters go to IGNORE recursively and come back as they were; nothing is ever disabled.
func _apply_lock(v: bool) -> void:
	if _locked == v:
		return
	_locked = v
	_camera.locked = v
	lock_changed.emit(v)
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
	if _day != null:
		_day.refresh(CampaignClock.now())


#Snaps the day and night look and the date and time of every TimeMenu to the clock minute.
func snap_day() -> void:
	var now: int = CampaignClock.now()
	if _day != null:
		_day.refresh(now, true)
	if not is_inside_tree():
		return
	for n: Node in get_tree().root.find_children("TimeMenu", "", true, false):
		var menu: TimeMenu = n as TimeMenu
		if menu != null and menu.date_label() != null:
			menu.date_label().text = TrynnCalendar.date_text(now)
			menu.time_label().text = TrynnCalendar.time_text(now)


func _refresh_lock() -> void:
	_gate.set_locked(GuiFrameStack.depth() > 0)
	_apply_shut()


#An open frame, the shown menu and a scripted hold each shut the map; the stings follow is_covered(). A cover change
#with the lock held is also sent on lock_changed for the atmosphere layers that listen there.
func _apply_shut() -> void:
	var shut: bool = GuiFrameStack.depth() > 0 or _menu_open or _hold
	var was: bool = _locked
	_apply_lock(shut)
	var covered: bool = is_covered()
	if _stings != null:
		_stings.set_covered(covered)
	if covered == _covered:
		return
	_covered = covered
	if was == _locked:
		lock_changed.emit(_locked)
	covered_changed.emit(covered)


#While on, _gui_input takes only events whose device is SCRIPT_DEVICE; every other mouse event is dropped.
func set_scripted_input(on: bool) -> void:
	_scripted = on


func is_scripted_input() -> bool:
	return _scripted


#A drag button release within CLICK_SLOP of its press flies to the hovered label's record, else clicks the map.
func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not _built:
		return
	if _locked:
		return
	if _scripted and event.device != SCRIPT_DEVICE:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index == MapCameraInput.DRAG_BUTTON:
		if mb.pressed:
			_press_at = mb.position
		elif mb.position.distance_to(_press_at) <= CLICK_SLOP:
			if _tool != null:
				_tool.call(&"click", _picker.band_to_img(mb.position))
				_input.handle(event)
				accept_event()
				return
			var rec: int = _labels.hovered_record() if _labels != null else -1
			if rec >= 0 and nation_pick:
				var picked: int = _pick_record(rec).y
				if picked > 0:
					nation_pressed.emit(picked)
			elif rec >= 0:
				_camera.fly_to(_labels.ground_of(rec))
			else:
				_click_at(mb.position)
	if _input.handle(event):
		accept_event()
	if event is InputEventMouse and not _input.is_dragging():
		_hover_at((event as InputEventMouse).position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rig_pending != null:
		_rig_pending.free()
	if Engine.is_editor_hint():
		return
	if what == NOTIFICATION_MOUSE_ENTER:
		_mouse_in = true
	elif what == NOTIFICATION_MOUSE_EXIT:
		_mouse_in = false
		if nation_pick and _pick_nation != 0:
			_pick_nation = 0
			nation_hovered.emit(0, Vector2.ZERO)
		if not _locked:
			_set_hover(0, 0, false)
			if _tool != null:
				_tool.call(&"hover", Vector2(-1.0, -1.0))


#The ground moves under a still cursor on zoom, key pan and fly, and a label hover can start or end; the hover is picked again.
func repick() -> void:
	if _built and _mouse_in and not _locked and not _input.is_dragging():
		_hover_at(get_local_mouse_position())


func _hover_at(band_px: Vector2) -> void:
	if not _built:
		return
	if _tool != null:
		_tool.call(&"hover", _picker.band_to_img(band_px))
		return
	var rec: int = _labels.hovered_record() if _labels != null and _labels_shown else -1
	var hit: Vector3i = _pick_record(rec) if rec >= 0 else _pick(band_px)
	var n: int = MapData.nation_at_img(_picker.band_to_img(band_px)) if nation_pick or not _labels_shown else 0
	if nation_pick and rec >= 0 and hit.x == MapGroupState.Kind.NATION:
		n = hit.y
	var site: bool = hit.x in [MapGroupState.Kind.SETTLEMENT, MapGroupState.Kind.TEMPLE, MapGroupState.Kind.POI]
	if site and (nation_pick or not _labels_shown):
		hit = Vector3i(MapGroupState.Kind.NATION, n, hit.z) if n > 0 else Vector3i(0, 0, hit.z)
	_set_hover(hit.x, hit.y, hit.z != 0)
	if nation_pick and n != _pick_nation:
		_pick_nation = n
		nation_hovered.emit(n, get_global_transform() * band_px)
	if _debug != null:
		_debug.hover(band_px)


func _unhandled_key_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not _built:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _debug == null:
		_debug = MapDebugReadout.new(self, _picker)
	if _debug.press(key.keycode):
		get_viewport().set_input_as_handled()


#A vehicle or mask hit emits clicked. Nation ground, water and unclaimed ground on the map glide the camera to the
#clicked point; nation ground also emits its nation. Vehicles and the masks above nations do not glide.
func _click_at(band_px: Vector2) -> void:
	if nation_pick:
		var n: int = MapData.nation_at_img(_picker.band_to_img(band_px))
		if n > 0:
			nation_pressed.emit(n)
			return
	var hit: Vector3i = _vehicle_vec(band_px)
	if hit.y != 0:
		clicked.emit(hit.x, hit.y)
		return
	var picked: Dictionary = _picker.pick(band_px)
	hit = _vec_of(picked)
	if hit.y != 0:
		clicked.emit(hit.x, hit.y)
	var ground: bool = hit.y == 0 or hit.x == MapGroupState.Kind.NATION
	if hit.z != 0 and ground:
		_camera.fly_to(picked["img"])


func _pick(band_px: Vector2) -> Vector3i:
	var v: Vector3i = _vehicle_vec(band_px)
	return v if v.y != 0 else _vec_of(_picker.pick(band_px))


#The linked vehicle or walker under band_px as a pick vector (the hit gk and gid, else the vehicle row of its id);
#zero when none.
func _vehicle_vec(band_px: Vector2) -> Vector3i:
	if _vehicle_hit.is_valid():
		var h: Dictionary = _vehicle_hit.call(band_px)
		var id: int = int(h.get("id", -1))
		if id >= 0:
			return Vector3i(int(h.get("gk", MapGroupState.Kind.VEHICLE)), int(h.get("gid", mini(id + 1, 255))), 1)
	return Vector3i.ZERO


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
