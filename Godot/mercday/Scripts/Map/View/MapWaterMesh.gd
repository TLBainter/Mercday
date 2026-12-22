class_name MapWaterMesh extends MeshInstance3D
#ULTRA sea surface: a clipmap of square vertex grids around the camera target, each level twice the step of the one inside.
#The node sits on the target snapped to the outer step so vertices keep their world spots; water_focus carries the rest,
#and the vertex shader morphs each level toward the next across its outer band (UV x step, y morph start, UV2 x end).

#Morph band width in cells of the level's own step.
const MORPH_CELLS: float = 16.0
#Morph start of the outer level, which never morphs; a multiple of 64 so its band edges stay exact in float32.
const NO_MORPH: float = 1.0e9

static var _shared: ArrayMesh = null

var _camera: MapCamera = null
var _y: float = 0.0


#Outer level step in world units; the node position snaps to it.
static func snap_px() -> float:
	return level_step(MapConst.WATER_MESH_RINGS - 1)


static func level_step(level: int) -> float:
	return MapConst.WATER_MESH_PX * float(1 << level)


#Half the side of a level's grid in world units.
static func level_half(level: int) -> float:
	return level_step(level) * float(MapConst.WATER_MESH_CELLS) * 0.5


#Level 0 is a full grid; every later level leaves out the interior the level inside it covers.
static func level_vertices(level: int) -> int:
	var side: int = MapConst.WATER_MESH_CELLS + 1
	var hole: int = 0 if level == 0 else MapConst.WATER_MESH_CELLS / 2 - 1
	return side * side - hole * hole


static func vertex_total() -> int:
	var total: int = 0
	for level: int in MapConst.WATER_MESH_RINGS:
		total += level_vertices(level)
	return total


#Distance from the target where level morphing ends; every vertex on the level's outer edge lies past it.
static func morph_end(level: int) -> float:
	if level == MapConst.WATER_MESH_RINGS - 1:
		return NO_MORPH + morph_band(level)
	return level_half(level) - snap_px() * 0.5 - MapConst.WATER_MESH_PX


static func morph_start(level: int) -> float:
	if level == MapConst.WATER_MESH_RINGS - 1:
		return NO_MORPH
	return morph_end(level) - morph_band(level)


static func morph_band(level: int) -> float:
	return MORPH_CELLS * level_step(level)


static func shared_mesh() -> ArrayMesh:
	if _shared == null:
		_shared = _build()
	return _shared


static func _build() -> ArrayMesh:
	var n: int = MapConst.WATER_MESH_CELLS
	var side: int = n + 1
	var lo: int = n / 4
	var hi: int = n - lo
	var verts: PackedVector3Array = PackedVector3Array()
	var uv: PackedVector2Array = PackedVector2Array()
	var uv2: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()
	var at: PackedInt32Array = PackedInt32Array()
	at.resize(side * side)
	for level: int in MapConst.WATER_MESH_RINGS:
		var step: float = level_step(level)
		var half: float = level_half(level)
		var tag: Vector2 = Vector2(step, morph_start(level))
		var tag2: Vector2 = Vector2(morph_end(level), 0.0)
		for j: int in side:
			for i: int in side:
				if level > 0 and i > lo and i < hi and j > lo and j < hi:
					at[j * side + i] = -1
					continue
				at[j * side + i] = verts.size()
				verts.append(Vector3(-half + float(i) * step, 0.0, -half + float(j) * step))
				uv.append(tag)
				uv2.append(tag2)
		for j: int in n:
			for i: int in n:
				if level > 0 and i >= lo and i < hi and j >= lo and j < hi:
					continue
				var a: int = at[j * side + i]
				var b: int = at[j * side + i + 1]
				var c: int = at[(j + 1) * side + i]
				var d: int = at[(j + 1) * side + i + 1]
				idx.append(a)
				idx.append(b)
				idx.append(d)
				idx.append(a)
				idx.append(d)
				idx.append(c)
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


#Shares the material of water and follows camera; call once the node is in the tree.
func setup(water: MeshInstance3D, camera: MapCamera) -> void:
	mesh = shared_mesh()
	material_override = water.material_override
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = MapConst.WATER_LIFT + MapConst.WATER_HEIGHT
	_y = MapWorldBind.water_position().y
	_camera = camera
	set_instance_shader_parameter(&"water_fine", 1.0)
	if not camera.moved.is_connected(follow):
		camera.moved.connect(follow)
	follow()


func follow() -> void:
	if _camera == null:
		return
	var w: Vector3 = MapSpace.img_to_world(_camera.target(), _y)
	var t: Vector2 = Vector2(w.x, w.z)
	var snap: float = snap_px()
	var c: Vector2 = (t / snap).round() * snap
	position = Vector3(c.x, _y, c.y)
	set_instance_shader_parameter(&"water_focus", t - c)
