class_name WorldParts

#Save sections clock (campaign minute, clock speed, rolling penalties) and weather (map weather and camera).

static var _camera: MapCamera = null


static func register() -> void:
	SaveParts.register(&"clock", _write_clock, _read_clock, &"world")
	SaveParts.register(&"weather", _write_weather, _read_weather, &"map")


#A held clock reads PAUSE, so a save made under a dialog loads paused.
static func _write_clock(ctx: SaveContext) -> Dictionary:
	var speed: int = GameState.clock.speed if GameState.clock != null else ClockRunner.Speed.PAUSE
	return {
		"minute": CampaignClock.minutes,
		"speed": speed,
		"penalties": SaveWalk.pack(RollingPenalties.snapshot(), ctx),
	}


static func _read_clock(data: Dictionary, ctx: SaveContext) -> void:
	CampaignClock.minutes = int(data.get("minute", 0))
	GameState.set_speed(int(data.get("speed", ClockRunner.Speed.PAUSE)))
	if data.has("penalties"):
		RollingPenalties.restore(SaveWalk.restore(data["penalties"], ctx))


static func _write_weather(_ctx: SaveContext) -> Dictionary:
	var out: Dictionary = {"state": GameState.weather_state()}
	var cam: MapCamera = camera()
	if cam != null:
		out["camera"] = cam.target()
		out["zoom"] = cam.zoom_target()
	return out


static func _read_weather(data: Dictionary, _ctx: SaveContext) -> void:
	GameState.restore_weather(data.get("state", {}) as Dictionary)
	var cam: MapCamera = camera()
	if cam != null and data.has("camera"):
		cam.start_zoom = float(data.get("zoom", cam.zoom_target()))
		cam.set_target(data["camera"] as Vector2)
		cam.settle()


#Where the map camera looks, as an image point; null when no map is open.
static func camera_point() -> Variant:
	var cam: MapCamera = camera()
	return cam.target() if cam != null else null


#The map camera of the running scene; null when no map is open. The camera sits in the map's own viewport, so one
#search of the tree finds it and the hit is reused while it stays in the tree.
static func camera() -> MapCamera:
	if is_instance_valid(_camera) and _camera.is_inside_tree():
		return _camera
	var loop: MainLoop = Engine.get_main_loop()
	_camera = null
	if loop is SceneTree:
		var found: Array[Node] = (loop as SceneTree).root.find_children("*", "MapCamera", true, false)
		_camera = found[0] as MapCamera if not found.is_empty() else null
	return _camera
