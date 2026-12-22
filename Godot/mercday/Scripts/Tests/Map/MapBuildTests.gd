class_name MapBuildTests extends RefCounted
#The map built in steps: a deferred _ready builds nothing heavy, a driven run over the SceneTree ends in the same children,
#chunk residency and rig state as an inline build, a frame passes between steps, progress only rises, the step list is given
#once and covers every map row, and input, process and signals during a half-built map raise no error. Each case runs at
#1280x720 and at 3840x2160, where the canvas_items stretch gives content scale 3 over the same logical size.
#Run: godot --headless --path . -- --map-build-tests

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(3840, 2160)]
const MAP_ROWS: Array[StringName] = [&"ld_height", &"ld_biomes", &"ld_nations", &"ld_settlements", &"ld_routes",
	&"ld_vehicles", &"ld_audio", &"ld_shaders_terrain", &"ld_shaders_water", &"ld_shaders_fx"]
const LOADING_TSV: String = "res://TSVs/Loading.tsv"
const SETTLE_FRAMES: int = 900
const SLICE_CEILING_MSEC: float = 100.0
const STUCK_FRAMES: int = 600


class HoverTap extends RefCounted:
	var hovers: int = 0

	func hover(_img: Vector2) -> void:
		hovers += 1


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var win: Window = host.get_window()
	var keep_size: Vector2i = win.size
	var keep_scale: float = win.content_scale_factor
	var logical: Array[Vector2] = []
	for size: Vector2i in SIZES:
		win.size = size
		win.content_scale_factor = 1.0
		await TestFixtures.frames(host, 2)
		logical.append(host.get_viewport().get_visible_rect().size)
		var tag: String = "%dx%d scale %.0f" % [win.size.x, win.size.y, float(win.size.x) / logical.back().x]
		await _case_deferred(res, host, tag)
		await _case_stuck(res, host, tag)
		var inline: Dictionary = await _inline_state(res, host, tag)
		var driven: Dictionary = await _driven_state(res, host, tag)
		_compare(res, tag, inline, driven)
	TestFixtures.check(res, "every size lays the map out over the same logical size", logical.size() == SIZES.size()
		and logical.count(logical[0]) == logical.size(), "logical sizes %s" % [logical])
	win.size = keep_size
	win.content_scale_factor = keep_scale
	await TestFixtures.frames(host, 2)
	return TestFixtures.summarize(res, "MAP BUILD")


static func _case_deferred(res: Dictionary, host: Node, tag: String) -> void:
	var view: MapView = _deferred_view(host)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "%s deferred _ready builds no rig, no atmosphere child and is not built" % tag,
		_rig_of(view) == null and view.get_node_or_null(^"Atmosphere") == null and view.get_node_or_null(^"Weather") == null
			and not view.is_built() and not view.is_processing(),
		"rig %s atmosphere %s built %s" % [_rig_of(view), view.get_node_or_null(^"Atmosphere"), view.is_built()])
	var none: bool = true
	for layer: MapLayer in view._layers:
		none = none and layer.resident_count() == 0 and not layer.streaming()
	TestFixtures.check(res, "%s deferred _ready loads no chunk" % tag, none)
	var picker: MapPicker = view.get_node(^"Picker") as MapPicker
	TestFixtures.check(res, "%s deferred _ready leaves the picker levels unloaded" % tag, picker.levels == null)
	MapTestFixtures.drop(view)


static func _inline_state(res: Dictionary, host: Node, tag: String) -> Dictionary:
	CampaignClock.minutes = maxi(CampaignClock.minutes, TrynnCalendar.START_MINUTE)
	var view: MapView = (load("res://Scenes/Map/MapView.tscn") as PackedScene).instantiate() as MapView
	var count: Array[int] = [0]
	view.built.connect(func() -> void: count[0] += 1)
	host.add_child(view)
	TestFixtures.check(res, "%s inline build is whole when add_child returns and emits built once" % tag,
		view.is_built() and count[0] == 1 and _rig_of(view) != null and view.get_node_or_null(^"Atmosphere") != null,
		"built %s emits %d" % [view.is_built(), count[0]])
	TestFixtures.check(res, "%s inline build gives no second step list" % tag, view.build_steps().is_empty())
	await _settle(host, view)
	TestFixtures.check(res, "%s inline build emits built once only" % tag, count[0] == 1, "emits %d" % count[0])
	var state: Dictionary = _state(view)
	MapTestFixtures.drop(view)
	return state


static func _driven_state(res: Dictionary, host: Node, tag: String) -> Dictionary:
	var view: MapView = _deferred_view(host)
	var count: Array[int] = [0]
	view.built.connect(func() -> void: count[0] += 1)
	var steps: Array[LoadStep] = view.build_steps()
	TestFixtures.check(res, "%s second build_steps returns an empty list" % tag,
		view.build_steps().is_empty() and steps.size() > 0, "steps %d" % steps.size())
	_case_rows(res, tag, steps)
	var link_at: int = -1
	for i: int in steps.size():
		if steps[i].work.get_method() == &"_link":
			link_at = i
	var log: Dictionary = {"frames": [], "progress": [], "pokes": 0, "link_wrong": [], "layer_wait": [], "input_taken": [],
		"hovered": []}
	var tap: HarnessPlays.ErrorTap = HarnessPlays.ErrorTap.new()
	var pace: LoadPace = LoadPace.new(host.get_tree())
	pace.step_started.connect(func(index: int, _n: int, _row: StringName) -> void:
		(log["frames"] as Array).append(Engine.get_process_frames())
		(log["progress"] as Array).append([])
		if index > 0:
			_after_step(steps[index - 1], log)
		var rig: MapVehicleRig = _rig_of(view)
		var linked: bool = rig != null and GameState.game_started.is_connected(rig._relink)
		if linked != (link_at >= 0 and index > link_at):
			(log["link_wrong"] as Array).append(index)
		view._press_at = Vector2(-1.0, -1.0)
		_poke(view, host, true)
		if view._press_at != Vector2(-1.0, -1.0) or view._debug != null:
			(log["input_taken"] as Array).append(index)
		if _repick_hovers(view) > 0:
			(log["hovered"] as Array).append(index)
		log["pokes"] = int(log["pokes"]) + 1)
	pace.progressed.connect(func(f: float) -> void: ((log["progress"] as Array).back() as Array).append(f))
	OS.add_logger(tap)
	await pace.run(steps)
	var unsettled: Array = []
	for layer: MapLayer in view._layers:
		if layer.waiting_in_view() > 0 or layer.is_fading():
			unsettled.append("%s wait %d fading %s" % [layer.name, layer.waiting_in_view(), layer.is_fading()])
	TestFixtures.check(res, "%s when the run ends no layer waits on an in-view chunk or fades one in" % tag,
		unsettled.is_empty(), "%s" % [unsettled])
	_poke(view, host, false)
	OS.remove_logger(tap)
	log["timings"] = pace.timings
	_case_pace(res, tag, view, steps, log)
	TestFixtures.check(res, "%s the hover is picked only once the build ends" % tag,
		(log["hovered"] as Array).is_empty() and (view._locked or _repick_hovers(view) == 1),
		"picked at steps %s, locked %s" % [log["hovered"], view._locked])
	TestFixtures.check(res, "%s input, process and signals on a half-built map raise no error" % tag,
		tap.seen.is_empty() and int(log["pokes"]) == steps.size(), "%d errors %s" % [tap.seen.size(), tap.seen.slice(0, 3)])
	TestFixtures.check(res, "%s clicks and keys before the build ends are dropped" % tag,
		(log["input_taken"] as Array).is_empty(), "taken at steps %s" % [log["input_taken"]])
	TestFixtures.check(res, "%s the rig listens to game_started only once its link step has run" % tag,
		link_at >= 0 and (log["link_wrong"] as Array).is_empty(), "link step %d wrong at %s" % [link_at, log["link_wrong"]])
	TestFixtures.check(res, "%s driven run ends built with built emitted once" % tag, view.is_built() and count[0] == 1,
		"built %s emits %d" % [view.is_built(), count[0]])
	await _settle(host, view)
	var state: Dictionary = _state(view)
	_case_reload(res, tag, view)
	MapTestFixtures.drop(view)
	return state


static func _case_reload(res: Dictionary, tag: String, view: MapView) -> void:
	var layer: MapLayer = view._layers[0]
	layer.reload()
	layer.set_view_rect(view.camera().view_rect_img())
	TestFixtures.check(res, "%s a reload after a driven build loads the in-view chunks blocking" % tag,
		layer.block_first and layer.waiting_in_view() == 0 and layer.first_view_left() == 0 and layer.resident_count() > 0,
		"%s block_first %s waiting %d resident %d" % [layer.name, layer.block_first, layer.waiting_in_view(),
			layer.resident_count()])


static func _case_rows(res: Dictionary, tag: String, steps: Array[LoadStep]) -> void:
	var known: Dictionary = {}
	for row: PackedStringArray in TsvReader.load_tsv(LOADING_TSV):
		if row.size() > 0:
			known[StringName(row[0].strip_edges())] = true
	var seen: Dictionary = {}
	var unknown: Array = []
	for step: LoadStep in steps:
		seen[step.row] = true
		if not known.has(step.row):
			unknown.append(step.row)
	var missing: Array = []
	for row: StringName in MAP_ROWS:
		if not seen.has(row):
			missing.append(row)
	TestFixtures.check(res, "%s every map row is reported by a step and every step row is in Loading.tsv" % tag,
		missing.is_empty() and unknown.is_empty(), "missing %s unknown %s" % [missing, unknown])


static func _case_pace(res: Dictionary, tag: String, view: MapView, steps: Array[LoadStep], log: Dictionary) -> void:
	var frames: Array = log["frames"]
	var gaps: Array = []
	for i: int in range(1, frames.size()):
		if int(frames[i]) <= int(frames[i - 1]):
			gaps.append(i)
	TestFixtures.check(res, "%s at least one frame passes between consecutive steps" % tag,
		frames.size() == steps.size() and gaps.is_empty(), "steps %d same frame at %s" % [frames.size(), gaps])
	var falls: Array = []
	for i: int in (log["progress"] as Array).size():
		var seq: Array = log["progress"][i]
		for k: int in range(1, seq.size()):
			if float(seq[k]) < float(seq[k - 1]):
				falls.append(i)
				break
	TestFixtures.check(res, "%s progress within each step only rises" % tag, falls.is_empty(), "falls in steps %s" % [falls])
	var timings: Array = log["timings"]
	var slow: Array = []
	var deferred: int = 0
	for i: int in steps.size():
		var layer: MapLayer = _layer_of(steps[i])
		if layer == null or layer._snap_wanted == 0:
			continue
		deferred += 1
		var msec: float = float(timings[i]["msec"]) if i < timings.size() else INF
		if msec >= SLICE_CEILING_MSEC:
			slow.append("%s %.1f ms" % [layer.name, msec])
	TestFixtures.check(res, "%s first view chunks are deferred to later frames, no first view slice over %d ms" % [tag,
		int(SLICE_CEILING_MSEC)], deferred > 0 and slow.is_empty(), "deferred layers %d slow %s" % [deferred, slow])
	TestFixtures.check(res, "%s each first view step ends with no in-view chunk waiting or snapping" % tag,
		(log["layer_wait"] as Array).is_empty(), "waiting %s" % [log["layer_wait"]])


static func _after_step(step: LoadStep, log: Dictionary) -> void:
	var layer: MapLayer = _layer_of(step)
	if layer != null and (layer.waiting_in_view() > 0 or layer.first_view_left() > 0):
		(log["layer_wait"] as Array).append(String(layer.name))


#Everything a frame can bring while the build is part way: input, a process tick, resizes, frame stack hooks, every
#map setting signal, game_started and a day snap. keys false skips the key press that opens the debug readout.
static func _poke(view: MapView, host: Node, keys: bool) -> void:
	var at: Vector2 = view.size * 0.5
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	view._gui_input(motion)
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		view._gui_input(click)
	if keys:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_F9
		key.pressed = true
		view._unhandled_key_input(key)
	view._notification(Control.NOTIFICATION_MOUSE_ENTER)
	view._notification(Control.NOTIFICATION_MOUSE_EXIT)
	view._process(0.016)
	view.resized.emit()
	host.get_window().size_changed.emit()
	for hook: Callable in GuiFrameStack.changed_hooks.duplicate():
		hook.call()
	GameSettings.map_quality_changed.emit(GameSettings.map_quality)
	GameSettings.map_water_quality_changed.emit(GameSettings.map_water_quality)
	GameSettings.map_light_quality_changed.emit(GameSettings.map_light_quality)
	GameSettings.map_view_distance_changed.emit(GameSettings.map_view_distance)
	GameSettings.map_particles_changed.emit(GameSettings.map_particles)
	GameSettings.map_weather_changed.emit(GameSettings.map_weather)
	GameState.game_started.emit()
	view.snap_day()
	view.set_menu_open(false)


#A hover pick with the cursor inside the view; the count of picks it made.
static func _repick_hovers(view: MapView) -> int:
	var probe: HoverTap = HoverTap.new()
	var keep_tool: Object = view._tool
	var keep_in: bool = view._mouse_in
	view._tool = probe
	view._mouse_in = true
	view.repick()
	view._tool = keep_tool
	view._mouse_in = keep_in
	return probe.hovers


#A driven run over a view that cannot process: the first view steps load what is left blocking instead of waiting forever.
static func _case_stuck(res: Dictionary, host: Node, tag: String) -> void:
	await _idle_layers(host)
	var view: MapView = _deferred_view(host)
	view.process_mode = Node.PROCESS_MODE_DISABLED
	var done: Array[bool] = [false]
	var runner: Callable = func() -> void:
		await LoadPace.new(host.get_tree()).run(view.build_steps())
		done[0] = true
	runner.call()
	var waited: int = 0
	while not done[0] and waited < STUCK_FRAMES:
		await host.get_tree().process_frame
		waited += 1
	var ended: bool = done[0]
	view.process_mode = Node.PROCESS_MODE_INHERIT
	while not done[0]:
		await host.get_tree().process_frame
	var left: int = 0
	var resident: int = 0
	for layer: MapLayer in view._layers:
		left += layer.first_view_left()
		resident += layer.resident_count()
	TestFixtures.check(res, "%s a driven run over a view that cannot process ends with the first view loaded" % tag,
		ended and view.is_built() and left == 0 and resident > 0,
		"ended %s after %d frames, left %d resident %d" % [ended, waited, left, resident])
	MapTestFixtures.drop(view)


#Waits until no map layer in the tree processes, so none drains the chunks of the view built next.
static func _idle_layers(host: Node) -> void:
	for f: int in SETTLE_FRAMES:
		var busy: bool = false
		for n: Node in host.get_tree().root.find_children("*", "MapLayer", true, false):
			busy = busy or n.is_processing()
		if not busy:
			return
		await host.get_tree().process_frame


static func _deferred_view(host: Node) -> MapView:
	CampaignClock.minutes = maxi(CampaignClock.minutes, TrynnCalendar.START_MINUTE)
	var view: MapView = (load("res://Scenes/Map/MapView.tscn") as PackedScene).instantiate() as MapView
	view.defer_build()
	host.add_child(view)
	return view


static func _settle(host: Node, view: MapView) -> void:
	for f: int in SETTLE_FRAMES:
		var busy: bool = false
		for layer: MapLayer in view._layers:
			busy = busy or layer.streaming() or layer.is_fading()
		if not busy:
			return
		await host.get_tree().process_frame


static func _state(view: MapView) -> Dictionary:
	var residency: Dictionary = {}
	for layer: MapLayer in view._layers:
		var keys: Array = layer._resident.keys()
		keys.sort()
		residency[String(layer.name)] = keys
	var rig: MapVehicleRig = _rig_of(view)
	return {
		"picker levels": (view.get_node(^"Picker") as MapPicker).levels != null,
		"view": _names(view),
		"world": _names(view.camera().get_parent()),
		"rig": _names(rig) if rig != null else [],
		"rig_linked": rig != null and GameState.game_started.is_connected(rig._relink),
		"residency": residency,
	}


static func _compare(res: Dictionary, tag: String, inline: Dictionary, driven: Dictionary) -> void:
	for key: String in ["view", "world", "rig", "rig_linked"]:
		TestFixtures.check(res, "%s driven and inline builds match: %s" % [tag, key], inline[key] == driven[key],
			"inline %s driven %s" % [inline[key], driven[key]])
	var differ: Array = []
	var res_in: Dictionary = inline["residency"]
	var res_dr: Dictionary = driven["residency"]
	for layer: String in res_in.keys():
		if res_in[layer] != res_dr.get(layer, []):
			differ.append("%s %d/%d" % [layer, (res_in[layer] as Array).size(), (res_dr.get(layer, []) as Array).size()])
	TestFixtures.check(res, "%s driven and inline builds hold the same chunks per layer" % tag,
		differ.is_empty() and res_in.size() == res_dr.size() and not res_in.is_empty(), "differ %s" % [differ])


#Child names in order, with an engine-made name replaced by its class so two builds compare.
static func _names(n: Node) -> Array:
	var out: Array = []
	for c: Node in n.get_children():
		out.append("@" + c.get_class() if String(c.name).begins_with("@") else String(c.name))
	return out


static func _rig_of(view: MapView) -> MapVehicleRig:
	for c: Node in view.get_children():
		if c is MapVehicleRig:
			return c as MapVehicleRig
	return null


static func _layer_of(step: LoadStep) -> MapLayer:
	if step.work.get_method() != &"_first_view":
		return null
	var args: Array = step.work.get_bound_arguments()
	return args[0] as MapLayer if not args.is_empty() else null
