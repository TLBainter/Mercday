@tool
class_name MapUniforms extends RefCounted

#Sole writer of the map global shader uniforms. Unchanged values are skipped.
#Each real change marks the render gate dirty.
#Last written values are cached here: RenderingServer.global_shader_parameter_get is editor-only
#and errors every call at runtime.

const NAMES: Array = [&"map_daylight", &"map_night", &"map_anim_frame", &"map_wind", &"map_group_state",
	&"map_nation_glow", &"map_nation_rim", &"map_cell_index", &"map_palette", &"map_nation_field", &"map_prop_atlas",
	&"map_prop_light", &"map_show_relief", &"map_show_color", &"map_block_level", &"map_light_map",
	&"map_glow_level"]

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


static func set_anim_frame(f: int) -> void:
	_set_if_changed(&"map_anim_frame", f)


static func set_wind(v: float) -> void:
	_set_if_changed(&"map_wind", v)


static func set_glow_level(level: int) -> void:
	_set_if_changed(&"map_glow_level", clampi(level, MapConst.GLOW_NONE, MapConst.GLOW_MINIMAL))


static func set_show_relief(on: bool) -> void:
	_set_if_changed(&"map_show_relief", on)


static func set_show_color(on: bool) -> void:
	_set_if_changed(&"map_show_color", on)


static func bind_texture(name: StringName, tex: Texture2D) -> void:
	if not NAMES.has(name):
		push_warning("MapUniforms: unknown global " + String(name))
		return
	_write(name, tex)


#Floats and Vector3 compare approximately; other values must match in type and value.
static func _set_if_changed(name: StringName, v: Variant) -> void:
	var cur: Variant = _last.get(name)
	if v is Vector3:
		if cur is Vector3 and (cur as Vector3).is_equal_approx(v):
			return
	elif v is float:
		if (cur is float or cur is int) and is_equal_approx(float(cur), v):
			return
	elif typeof(cur) == typeof(v) and cur == v:
		return
	_write(name, v)


static func _write(name: StringName, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(name, value)
	_last[name] = value
	if _gate != null and is_instance_valid(_gate):
		_gate.mark_dirty()
