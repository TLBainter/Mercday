class_name MapAtmosphere extends Node

#Weather look layer: writes the grade, cloud, fog, precipitation and rain tint uniforms from the current kind's
#MapWeatherKinds profile, or from a blended look MapWeather shows while no kind is pinned, pushes the wind, sets the
#lightning rate and drives MapWeatherPools per the GameSettings.map_weather tier. minimal: grade only; low: rain and snow
#at 60%, clouds, fog sheets, the screen lightning flash and pollen motes for the look Pollen; average and high: full counts, the
#haze quad and the heat shimmer quad from the look Shimmer; ultra: vignette, flash lit clouds, the largest cloud and
#pollen counts and full dust. The vignette grows with the cloud cover past clear and the fog density, so it rides any
#fade. Holds the "weather" token only while rain, snow, dust, pollen, clouds, fog sheets or the heat shimmer show on a
#visible map. Cloud and fog drift come from map_weather_drift_vel, which MapWind writes.
#A nation look from MapNationLook multiplies into the day and night grades and moves the fog and flash colours toward
#its tints; the rain takes the nation Rain Tint and Rain Glow per drop from fields MapWeatherPools binds. The rain count
#grows toward MapConst.RAIN_ZOOM_GAIN as the camera zooms in. The precipitation box grows when the framed ground outgrows
#it and shrinks only once the framed ground falls below 1 / PRECIP_SHRINK of it, so small zoom moves keep the drop layout.

signal fog_changed(density: float)

const TOKEN: StringName = &"weather"
const CLEAR: StringName = &"clear"
const IDENTITY_GRADE: Vector4 = Vector4(1.0, 1.0, 1.0, 0.0)
const VIGNETTE: float = 0.35
#Cloud cover past clear, or fog density, that gives the full vignette.
const VIGNETTE_FULL: float = 0.6
const PRECIP_MIN_PX: float = 256.0
#A new precipitation box edge is this multiple of the framed edge; a box this many times the framed edge shrinks.
const PRECIP_GROW: float = 1.25
const PRECIP_SHRINK: float = 1.6
const FLASH_LIT: float = 1.5
const FULL_DECK_COVER: float = 0.6
const SCATTER_MIN: float = 0.35
#Fog sheet alpha at ZOOM_MAX relative to ZOOM_MIN.
const FOG_ZOOM_THIN: float = 0.4
const FRAME_REACH: float = 2.5
#Look Shimmer under which the ripple quad stays hidden, so a fading tail never keeps the screen copy on.
const SHIMMER_MIN: float = 0.02

var pools: MapWeatherPools = null
var kind: StringName = CLEAR
#True once set_kind fixes the look; show_look is ignored until release.
var pinned: bool = false
var _look: Dictionary = {}
var tier: int = GameSettings.WEATHER_DEFAULT
var _view: Control = null
var _camera: MapCamera = null
var _gate: MapRenderGate = null
var _holding: bool = false
var _wind: MapWind = null
var lightning: MapLightning = null
#Nation grade (rgb multiplier, desaturate) and fog and flash tints (rgb, weight); identity and weight 0 when plain.
var nation_grade: Vector4 = IDENTITY_GRADE
var nation_grade_night: Vector4 = IDENTITY_GRADE
var nation_fog: Vector4 = Vector4.ZERO
var nation_flash: Vector4 = Vector4.ZERO
#Rain, snow and dust amounts the precipitation counts are drawn for.
var _precip_peak: Vector3 = Vector3.ZERO
var _pollen_peak: float = 0.0


func _init() -> void:
	name = "Atmosphere"


func setup(view: Control, camera: MapCamera, gate: MapRenderGate) -> void:
	_view = view
	_camera = camera
	_gate = gate
	pools = MapWeatherPools.new()
	camera.get_parent().add_child(pools)
	pools.attach_post(camera)
	lightning = MapLightning.new()
	add_child(lightning)
	lightning.setup(gate)
	lightning.screen = pools.flash
	lightning.camera = camera
	var rig: MapVehicleRig = view.get_node_or_null("VehicleRig") as MapVehicleRig
	_wind = rig.wind() if rig != null else null
	camera.moved.connect(_on_moved)
	view.visibility_changed.connect(refresh_token)
	if view is MapView:
		(view as MapView).lock_changed.connect(refresh_token.unbind(1))
	GameSettings.map_weather_changed.connect(set_tier)
	tier = GameSettings.map_weather
	_on_moved()
	pools.settle_box()
	apply()


#The pools live under World and the post quad under the camera, so both go with this node.
func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)
	if _wind != null and is_instance_valid(_wind):
		_wind.set_push(0.0)
	if pools != null and is_instance_valid(pools):
		if pools.post != null and is_instance_valid(pools.post):
			pools.post.queue_free()
		pools.queue_free()
	pools = null


func set_tier(q: int) -> void:
	tier = clampi(q, GameSettings.MapQuality.MINIMAL, GameSettings.MapQuality.ULTRA)
	apply()


static func kinds() -> MapWeatherKinds:
	return MapWeatherKinds.shared()


#Pins the kind's full look. Unknown kinds fall back to clear and return false.
func set_kind(k: StringName) -> bool:
	var known: bool = kinds().has(k)
	kind = k if known else CLEAR
	pinned = true
	_look = {}
	apply()
	return known


#A blended look led by kind k; ignored while pinned.
func show_look(look: Dictionary, k: StringName) -> void:
	if pinned:
		return
	kind = k if kinds().has(k) else CLEAR
	_look = look
	apply()


func release() -> void:
	pinned = false


func profile() -> Dictionary:
	return kinds().profile(kind)


func current_look() -> Dictionary:
	return profile() if _look.is_empty() else _look


#Light cover draws a scattered share of the pool; FULL_DECK_COVER and above draws all of it.
static func cloud_count(q: int, cover: float) -> int:
	if cover <= 0.0:
		return 0
	return roundi(MapConst.CLOUD_COUNT[clampi(q, 0, 4)] * clampf(cover / FULL_DECK_COVER, SCATTER_MIN, 1.0))


static func fog_count(q: int, density: float) -> int:
	return MapConst.FOG_SHEET_COUNT[clampi(q, 0, 4)] if density > 0.0 else 0


#zoom_t 0 at ZOOM_MIN, 1 at ZOOM_MAX scales the count up to MapConst.RAIN_ZOOM_GAIN.
static func rain_count(q: int, amount: float, zoom_t: float = 0.0) -> int:
	var gain: float = lerpf(1.0, MapConst.RAIN_ZOOM_GAIN, clampf(zoom_t, 0.0, 1.0))
	return roundi(MapConst.RAIN_COUNT[clampi(q, 0, 4)] * clampf(amount, 0.0, 1.0) * gain)


static func snow_count(q: int, amount: float) -> int:
	return roundi(MapConst.SNOW_COUNT[clampi(q, 0, 4)] * clampf(amount, 0.0, 1.0))


static func dust_count(q: int, amount: float) -> int:
	return roundi(MapConst.DUST_COUNT[clampi(q, 0, 4)] * clampf(amount, 0.0, 1.0))


#Pollen motes for the frame peak pollen; none below LOW or without pollen, so the pool costs nothing then.
static func pollen_count(q: int, amount: float) -> int:
	return roundi(MapConst.POLLEN_COUNT[clampi(q, 0, 4)] * clampf(amount, 0.0, 1.0))


#Vignette strength at tier q for a look's cloud cover and fog density; 0 below ULTRA.
static func vignette_for(q: int, cover: float, density: float) -> float:
	if q < GameSettings.MapQuality.ULTRA:
		return 0.0
	var clear: float = float(kinds().profile(CLEAR).get("cloud", 0.0))
	return VIGNETTE * clampf(maxf(cover - clear, density) / VIGNETTE_FULL, 0.0, 1.0)


#Ripple strength at tier q for the frame peak Shimmer; 0 below AVERAGE and under SHIMMER_MIN.
static func shimmer_for(q: int, amount: float) -> float:
	if q < GameSettings.MapQuality.AVERAGE or amount < SHIMMER_MIN:
		return 0.0
	return clampf(amount, 0.0, 1.0)


static func cloud_alpha(zoom: float) -> float:
	return 1.0 - smoothstep(MapConst.ZOOM_MIN, MapConst.CLOUD_FADE_ZOOM, zoom)


static func fog_alpha(zoom: float) -> float:
	return lerpf(1.0, FOG_ZOOM_THIN, clampf(inverse_lerp(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, zoom), 0.0, 1.0))


#The clear values stand in when the table has no row for the kind.
func apply() -> void:
	var look: Dictionary = current_look()
	var cover: float = float(look.get("cloud", 0.0))
	var fog: Vector4 = look.get("fog", Vector4.ZERO)
	var dust: float = float(look.get("dust", 0.0))
	var precip: Vector2 = Vector2(float(look.get("rain", 0.0)), float(look.get("snow", 0.0)))
	var peak: Vector3 = look.get("precip_peak", Vector3(precip.x, precip.y, dust))
	write_nation()
	MapUniforms.set_cloud_cover(cover)
	MapUniforms.set_precip(Vector2(peak.x, peak.y))
	if _wind != null:
		_wind.set_push(float(look.get("wind_push", 0.0)))
	if lightning != null:
		lightning.set_rate(float(look.get("flash_rate", 0.0)))
	if pools != null:
		var is_max: bool = tier == GameSettings.MapQuality.ULTRA
		pools.set_counts(cloud_count(tier, float(look.get("cloud_peak", cover))),
			fog_count(tier, float(look.get("fog_peak", fog.w))))
		_precip_peak = peak
		_pollen_peak = float(look.get("pollen_peak", look.get("pollen", 0.0)))
		_set_precip_counts()
		pools.set_field_peak(look.get("field_peak", Vector3.ZERO), _pollen_peak)
		pools.set_dust(look.get("dust_tint", kinds().dust_tint()), peak.z)
		pools.set_pollen(_pollen_peak)
		pools.set_cloud_tint(look.get("cloud_tint", Vector3.ONE))
		pools.set_flash_lit(FLASH_LIT if is_max else 0.0)
		if lightning != null:
			lightning.screen_on = tier >= GameSettings.MapQuality.LOW
		var vig: float = vignette_for(tier, cover, fog.w)
		pools.set_post(tier >= GameSettings.MapQuality.AVERAGE and (fog.w > 0.0 or vig > 0.001), vig)
		pools.set_shimmer(shimmer_for(tier, float(look.get("shimmer_peak", look.get("shimmer", 0.0)))))
	fog_changed.emit(fog.w)
	refresh_token()


func is_holding() -> bool:
	return _holding


#0 at ZOOM_MIN, 1 at ZOOM_MAX; 0 without a camera.
func zoom_t() -> float:
	if _camera == null:
		return 0.0
	return clampf(inverse_lerp(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, _camera.zoom()), 0.0, 1.0)


func _set_precip_counts() -> void:
	var p: Vector3 = _precip_peak
	pools.set_precip_counts(rain_count(tier, p.x, zoom_t()), snow_count(tier, p.y), dust_count(tier, p.z),
		pollen_count(tier, _pollen_peak))


#grade_night INF uses the day grade at night too.
func set_nation_look(grade: Vector4, fog: Vector4, flash: Vector4, grade_night: Vector4 = Vector4.INF) -> void:
	nation_grade = grade
	nation_grade_night = grade if not grade_night.is_finite() else grade_night
	nation_fog = fog
	nation_flash = flash
	write_nation()


#Writes only the uniforms the nation look touches: the frame day and night grades, fog colour and rain tint, and sets
#the flash colour. The rain tint is the weather kind's; the nation Rain Tint rides the per drop field, and the per point
#nation grades ride the MapNationLookTable grade fields.
func write_nation() -> void:
	var look: Dictionary = current_look()
	var grade: Vector4 = look.get("grade", IDENTITY_GRADE)
	MapUniforms.set_weather_grade(MapNationLookTable.combine_grade(grade, nation_grade))
	MapUniforms.set_weather_grade_night(MapNationLookTable.combine_grade(grade, nation_grade_night))
	var fog: Vector4 = look.get("fog", Vector4.ZERO)
	var fog_rgb: Vector3 = MapNationLookTable.tinted(Vector3(fog.x, fog.y, fog.z), nation_fog)
	MapUniforms.set_fog(Vector4(fog_rgb.x, fog_rgb.y, fog_rgb.z, fog.w))
	MapUniforms.set_rain_tint(look.get("rain_tint", _vec3(MapWeatherKinds.RAIN_TINT)))
	if lightning != null:
		lightning.color = MapNationLookTable.tinted(MapLightning.COLOR, nation_flash)


#Holds the token while weather moves on a shown map; screen lightning also stops while the map is locked.
func refresh_token() -> void:
	var shown: bool = _view != null and _view.is_visible_in_tree()
	var cloud_seen: bool = pools != null and pools.clouds.visible and (_camera == null or cloud_alpha(_camera.zoom()) > 0.0)
	var moving: bool = cloud_seen or (pools != null and (pools.fog.visible or pools.rain.visible or pools.snow.visible
		or pools.dust.visible or pools.pollen.visible or pools.shimmer.visible))
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, shown and moving)
	if lightning != null:
		lightning.set_shown(MapWeather.view_shown(_view))


func _on_moved() -> void:
	if pools == null or _camera == null:
		return
	var t: Vector2 = _camera.target()
	var half: float = MapConst.WEATHER_BOX_PX * 0.5
	pools.set_box(t - Vector2(half, half), _camera.ground_y(t))
	pools.set_zoom_alpha(cloud_alpha(_camera.zoom()), fog_alpha(_camera.zoom()))
	_place_precip(t)
	refresh_token()


#The precipitation box spans the ground the camera frames, so the on screen density holds at every zoom.
func _place_precip(t: Vector2) -> void:
	var ground: float = _camera.ground_y(t)
	var rect: Rect2 = framed_ground(_camera, ground)
	var framed: float = maxf(rect.size.x, rect.size.y) * MapConst.PRECIP_BOX_MUL
	var edge: float = float(pools.param(&"rain", &"box_size"))
	if framed > edge or framed * PRECIP_SHRINK < edge:
		edge = precip_edge(framed)
	var origin: Vector2 = rect.get_center() - Vector2(edge, edge) * 0.5
	var fall: float = clampf((_camera.global_position.y - ground) * 0.6, 20.0, MapConst.PRECIP_FALL_H)
	pools.set_precip_box(origin, edge, ground, zoom_t(), fall)
	_set_precip_counts()


#Box edge for a framed edge (the framed ground's longest side times PRECIP_BOX_MUL).
static func precip_edge(framed: float) -> float:
	return clampf(framed * PRECIP_GROW, PRECIP_MIN_PX, MapConst.PRECIP_BOX_PX)


#Image px rect where the four frame corner rays meet the bent ground at ground_y; rays that pass the horizon or reach
#past FRAME_REACH times the eye to look point distance stop there.
static func framed_ground(cam: Camera3D, ground_y: float) -> Rect2:
	var eye: Vector3 = cam.global_position
	var look: Vector3 = -cam.global_transform.basis.z
	var reach: float = FRAME_REACH * (eye.y - ground_y) / maxf(-look.y, 0.05)
	var size: Vector2 = Vector2(MapConst.RENDER_SIZE)
	if cam.is_inside_tree():
		size = cam.get_viewport().get_visible_rect().size
	var r: Rect2 = Rect2()
	var eye_img: Vector2 = MapSpace.world_to_img(eye)
	for i: int in 4:
		var px: Vector2 = Vector2(float(i & 1), float(i >> 1)) * size
		var d: Vector3 = cam.project_ray_normal(px) if cam.is_inside_tree() else look
		var cap: Vector3 = MapCurve.unbend(eye + d * reach)
		var p: Vector2 = MapSpace.world_to_img(Vector3(cap.x, ground_y, cap.z))
		var hit: Variant = MapCurve.ray_hit(eye, d, ground_y) if d.y < -0.0001 else null
		if hit != null and eye_img.distance_to(hit as Vector2) < eye_img.distance_to(p):
			p = hit as Vector2
		r = Rect2(p, Vector2.ZERO) if i == 0 else r.expand(p)
	return r


static func _vec3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
