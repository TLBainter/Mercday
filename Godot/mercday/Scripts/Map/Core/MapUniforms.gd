@tool
class_name MapUniforms extends RefCounted

#Sole writer of the map global shader uniforms. Unchanged values are skipped.
#Each real change marks the render gate dirty.
#Last written values are cached here: RenderingServer.global_shader_parameter_get is editor-only
#and errors every call at runtime.

const NAMES: Array = [&"map_daylight", &"map_night", &"map_anim_frame", &"map_wind", &"map_group_state",
	&"map_nation_glow", &"map_nation_rim", &"map_cell_index", &"map_palette", &"map_nation_field", &"map_prop_atlas",
	&"map_prop_light", &"map_show_relief", &"map_show_color", &"map_block_level", &"map_light_map",
	&"map_light_quality", &"map_camp_lights",
	&"map_camp_count", &"map_camp_near", &"map_curve", &"map_curve_k", &"map_sky_dip", &"map_wind_dir", &"map_water_quality",
	&"map_shore_dist", &"map_water_flow", &"map_water_cover", &"map_water_phase", &"map_water_drift", &"map_water_frame",
	&"map_water_tide", &"map_weather_grade", &"map_flash", &"map_cloud_cover", &"map_fog", &"map_glow", &"map_sway",
	&"map_settle_light", &"map_night_late", &"map_precip", &"map_rain_tint", &"map_weather_drift",
	&"map_sea_state", &"map_nation_cloud", &"map_wind_scroll", &"map_weather_grade_night", &"map_weather_drift_vel",
	&"map_precip_offset", &"map_weather_field", &"map_weather_box", &"map_nation_grade", &"map_nation_grade_night",
	&"map_strike", &"map_cyf_clear", &"map_guild_mask", &"map_guild_dim", &"map_guild_ghost",
	&"map_guild_ghost_color", &"map_block_lift"]

static var _gate: MapRenderGate = null
static var _last: Dictionary = {}


static func set_gate(gate: MapRenderGate) -> void:
	_gate = gate


static func last(name: StringName) -> Variant:
	return _last.get(name)


static func set_daylight(c: Vector3) -> void:
	_set_if_changed(&"map_daylight", c)


static func set_night(v: float) -> void:
	_set_if_changed(&"map_night", v)


#0 in the evening to 1 in the small hours: share of window light that has gone out.
static func set_night_late(v: float) -> void:
	_set_if_changed(&"map_night_late", v)


static func set_anim_frame(f: int) -> void:
	_set_if_changed(&"map_anim_frame", f)


static func set_wind(v: float) -> void:
	_set_if_changed(&"map_wind", v)


#Unit wind heading on the map plane.
static func set_wind_dir(v: Vector2) -> void:
	_set_if_changed(&"map_wind_dir", v)


#GameSettings.MapQuality tier of the water shader.
static func set_water_quality(q: int) -> void:
	_set_if_changed(&"map_water_quality", clampi(q, 0, 4))


#GameSettings.MapQuality tier of the night lights and the water flecks, fresnel and sun shading.
static func set_light_quality(q: int) -> void:
	_set_if_changed(&"map_light_quality", clampi(q, 0, 4))


#Number of filled texels in map_camp_lights, 0..MapCampPool.LIGHT_MAX.
static func set_camp_count(n: int) -> void:
	_set_if_changed(&"map_camp_count", clampi(n, 0, MapCampPool.LIGHT_MAX))


#Camp light strength 0..1 from camera nearness (MapCampPool.near_strength).
static func set_camp_near(v: float) -> void:
	_set_if_changed(&"map_camp_near", clampf(v, 0.0, 1.0))


#Water fraction 0..1 of the camera view rect.
static func set_water_cover(v: float) -> void:
	_set_if_changed(&"map_water_cover", clampf(v, 0.0, 1.0))


#MapWaterClock state; compared exactly since one frame's step on a wrapped offset is below the approximate tolerance.
static func set_water_phase(v: float) -> void:
	_set_exact(&"map_water_phase", v)


static func set_water_drift(v: Vector2) -> void:
	_set_exact(&"map_water_drift", v)


static func set_water_tide(v: float) -> void:
	_set_exact(&"map_water_tide", v)


#MINIMAL water loop frame 0..MapConst.WATER_LOW_FRAMES - 1.
static func set_water_frame(f: int) -> void:
	_set_if_changed(&"map_water_frame", f)


#xy bend centre world xz, z horizon fade start distance, w fade end distance.
static func set_curve(v: Vector4) -> void:
	_set_if_changed(&"map_curve", v)


#Bend amount 1 / (2 R), 0 = flat; compared exactly since one curvature step is below the approximate tolerance.
static func set_curve_k(v: float) -> void:
	_set_exact(&"map_curve_k", v)


#Eye offset from the bend centre (x, y = world x, z) and eye height over CURVE_REF_Y (z) for the sky horizon; w unused.
static func set_sky_dip(v: Vector4) -> void:
	_set_if_changed(&"map_sky_dip", v)


static func set_show_relief(on: bool) -> void:
	_set_if_changed(&"map_show_relief", on)


static func set_show_color(on: bool) -> void:
	_set_if_changed(&"map_show_color", on)


#rgb multiply, a desaturation 0..1; identity is (1, 1, 1, 0).
static func set_weather_grade(v: Vector4) -> void:
	_set_if_changed(&"map_weather_grade", v)


#rgb colour, a intensity 0..1.
static func set_flash(v: Vector4) -> void:
	_set_if_changed(&"map_flash", v)


static func set_cloud_cover(v: float) -> void:
	_set_if_changed(&"map_cloud_cover", clampf(v, 0.0, 1.0))


#rgb tint, a density 0..1.
static func set_fog(v: Vector4) -> void:
	_set_if_changed(&"map_fog", v)


#x rain, y snow amount 0..1 of the current weather kind.
static func set_precip(v: Vector2) -> void:
	_set_if_changed(&"map_precip", v.clamp(Vector2.ZERO, Vector2.ONE))


static func set_rain_tint(v: Vector3) -> void:
	_set_if_changed(&"map_rain_tint", v)


#xy centre image px, z radius px of the roughest sea near the view, w its state 0..1; a radius of 0 covers the map.
static func set_sea_state(v: Vector4) -> void:
	_set_if_changed(&"map_sea_state", Vector4(v.x, v.y, maxf(v.z, 0.0), clampf(v.w, 0.0, 1.0)))


#Wind heading summed over wind clock seconds; compared exactly since one step is below the approximate tolerance.
static func set_weather_drift(v: Vector2) -> void:
	_set_exact(&"map_weather_drift", v)


#xy wind scroll at the write, z shader TIME of the write, w unused; shaders extrapolate from z with the wind speed.
static func set_wind_scroll(v: Vector4) -> void:
	_set_exact(&"map_wind_scroll", v)


#Night weather grade in the map_weather_grade form: rgb multiply, a desaturation; identity is (1, 1, 1, 0).
static func set_weather_grade_night(v: Vector4) -> void:
	_set_if_changed(&"map_weather_grade_night", v)


#xy weather drift at the write time held in map_wind_scroll.z, zw drift velocity per second.
static func set_weather_drift_vel(v: Vector4) -> void:
	_set_exact(&"map_weather_drift_vel", v)


#xy precipitation offset at the write, zw offset velocity per second.
static func set_precip_offset(v: Vector4) -> void:
	_set_exact(&"map_precip_offset", v)


#xy MapWeatherField box origin image px, z edge px (0 = no field), w 0..1 blend from the shown cells to the new ones.
static func set_weather_box(v: Vector4) -> void:
	_set_if_changed(&"map_weather_box", v)


#xy lightning strike image px, z light radius px, w 0..1 share of the flash the sky shows.
static func set_strike(v: Vector4) -> void:
	_set_if_changed(&"map_strike", v)


#x HDR boost, y centre band radius in screen uv.
static func set_glow(v: Vector2) -> void:
	_set_if_changed(&"map_glow", v)


#0..1 strength of the building area tint and the dim of everything outside the areas.
static func set_guild_dim(v: float) -> void:
	_set_if_changed(&"map_guild_dim", clampf(v, 0.0, 1.0))


#xy reserve origin image px, zw size px; a zero size hides the ghost. color rgb fill, a fill strength 0..1.
static func set_guild_ghost(rect: Vector4, color: Color) -> void:
	_set_if_changed(&"map_guild_ghost", rect)
	_set_if_changed(&"map_guild_ghost_color", Vector4(color.r, color.g, color.b, color.a))


#xy camera target image px, z radius px, w tier 0..2.
static func set_sway(v: Vector4) -> void:
	_set_if_changed(&"map_sway", v)


static func bind_texture(name: StringName, tex: Texture2D) -> void:
	if not NAMES.has(name):
		push_warning("MapUniforms: unknown global " + String(name))
		return
	_write(name, tex)


#Floats, Vector2, Vector3 and Vector4 compare approximately; other values must match in type and value.
static func _set_if_changed(name: StringName, v: Variant) -> void:
	var cur: Variant = _last.get(name)
	if v is Vector2:
		if cur is Vector2 and (cur as Vector2).is_equal_approx(v):
			return
	elif v is Vector3:
		if cur is Vector3 and (cur as Vector3).is_equal_approx(v):
			return
	elif v is Vector4:
		if cur is Vector4 and (cur as Vector4).is_equal_approx(v):
			return
	elif v is float:
		if (cur is float or cur is int) and is_equal_approx(float(cur), v):
			return
	elif typeof(cur) == typeof(v) and cur == v:
		return
	_write(name, v)


static func _set_exact(name: StringName, v: Variant) -> void:
	var cur: Variant = _last.get(name)
	if typeof(cur) == typeof(v) and cur == v:
		return
	_write(name, v)


static func _write(name: StringName, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(name, value)
	_last[name] = value
	if _gate != null and is_instance_valid(_gate):
		_gate.mark_dirty()
