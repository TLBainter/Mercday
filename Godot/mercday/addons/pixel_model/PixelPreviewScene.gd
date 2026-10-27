@tool
class_name PixelPreviewScene extends Node3D

#Preview world: orbit pivot, orthographic camera, floor grid and the model mesh.

const CAM_DIST: float = 100.0
const GRID_HALF: int = 10
const SIZE_MIN: float = 4.0
const SIZE_MAX: float = 160.0
const PITCH_LIMIT: float = 1.553343
const FRAME_MARGIN: float = 1.3

var _atlas: PixelAtlas
var _verts: int = 0
var _parts: int = 0
var _night: bool = false
var _wind: bool = false

@onready var _pivot: Node3D = $Pivot
@onready var _camera: Camera3D = $Pivot/Camera
@onready var _grid: MeshInstance3D = $Grid
@onready var _model: MeshInstance3D = $Model


func _ready() -> void:
	_pivot.rotation_degrees = Vector3(-35.0, 45.0, 0.0)
	_camera.rotation = Vector3.ZERO
	_camera.position = Vector3(0.0, 0.0, CAM_DIST)
	_grid.mesh = _grid_mesh()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.5, 0.5, 0.5, 1.0)
	_grid.material_override = mat
	visibility_changed.connect(apply_update_mode)
	apply_update_mode()


func show_model(m: PixelModel, nation: int, frame: bool = false) -> void:
	if m == null:
		_model.mesh = null
		_verts = 0
		_parts = 0
		return
	if _atlas == null:
		set_atlas(PixelAtlas.load_default())
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(_atlas)
	_model.mesh = b.build(m, 1.0, nation)
	_verts = b.vertex_count()
	_parts = m.parts.size()
	bind_globals()
	if frame:
		frame_model()


func set_atlas(a: PixelAtlas) -> void:
	if a == null or a == _atlas:
		return
	_atlas = a
	bind_globals()


func bind_globals() -> void:
	if _atlas != null:
		MapUniforms.bind_texture(&"map_prop_atlas", _atlas.texture)
		MapUniforms.bind_texture(&"map_prop_light", _atlas.light)
	MapNations.bind_all()
	MapUniforms.bind_texture(&"map_group_state", MapGroupState.texture())
	MapUniforms.set_night(1.0 if _night else 0.0)
	MapUniforms.set_daylight(Vector3.ONE)
	MapUniforms.set_wind(1.0 if _wind else 0.0)


func atlas_bound() -> bool:
	if _atlas == null or _atlas.texture == null:
		return false
	var cur: Variant = RenderingServer.global_shader_parameter_get(&"map_prop_atlas")
	return cur is Texture2D and cur == _atlas.texture


func orbit(delta: Vector2) -> void:
	_pivot.rotation.y -= delta.x * 0.01
	_pivot.rotation.x = clampf(_pivot.rotation.x - delta.y * 0.01, -PITCH_LIMIT, PITCH_LIMIT)


func pan(delta: Vector2, view_height: float) -> void:
	var per_px: float = _camera.size / maxf(view_height, 1.0)
	var b: Basis = _camera.global_transform.basis
	_pivot.global_position += (-b.x * delta.x + b.y * delta.y) * per_px


static func frame_size(box: AABB) -> float:
	return clampf(box.get_longest_axis_size() * FRAME_MARGIN, SIZE_MIN, SIZE_MAX)


func frame_model() -> void:
	if _model.mesh == null:
		return
	var box: AABB = _model.mesh.get_aabb()
	_pivot.position = box.get_center()
	_camera.size = frame_size(box)


func zoom(dir: int) -> void:
	var f: float = 0.9 if dir > 0 else 1.1
	_camera.size = clampf(_camera.size * f, SIZE_MIN, SIZE_MAX)


func set_night(v: bool) -> void:
	_night = v
	MapUniforms.set_night(1.0 if v else 0.0)


func set_wind(v: bool) -> void:
	_wind = v
	MapUniforms.set_wind(1.0 if v else 0.0)


func counts() -> Vector2i:
	return Vector2i(_verts, _parts)


func apply_update_mode() -> void:
	bind_globals()
	var vp: SubViewport = get_viewport() as SubViewport
	if vp == null:
		return
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


func _grid_mesh() -> ArrayMesh:
	var pts: PackedVector3Array = PackedVector3Array()
	var h: float = float(GRID_HALF)
	for i: int in range(-GRID_HALF, GRID_HALF + 1):
		var f: float = float(i)
		pts.append(Vector3(f, 0.0, -h))
		pts.append(Vector3(f, 0.0, h))
		pts.append(Vector3(-h, 0.0, f))
		pts.append(Vector3(h, 0.0, f))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh
