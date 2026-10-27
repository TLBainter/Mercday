class_name FireCards extends RefCounted
#Fire card meshes in world units with the origin at the flame base: two crossed torch quads and the brazier box
#(front, left, right; no top quad). UV (0, 0) is the top left of every quad; map_sprite picks the strip texel from it.

const TORCH_W: float = 1.9
const TORCH_H: float = 3.0
const BRAZIER_W: float = 5.32
const BRAZIER_H: float = 8.64


static func torch() -> ArrayMesh:
	var a: float = TORCH_W * 0.5
	var h: float = TORCH_H
	return _mesh(PackedVector3Array([
		Vector3(-a, h, 0.0), Vector3(a, h, 0.0), Vector3(-a, 0.0, 0.0), Vector3(a, 0.0, 0.0),
		Vector3(0.0, h, -a), Vector3(0.0, h, a), Vector3(0.0, 0.0, -a), Vector3(0.0, 0.0, a)]))


static func brazier() -> ArrayMesh:
	var a: float = BRAZIER_W * 0.5
	var h: float = BRAZIER_H
	return _mesh(PackedVector3Array([
		Vector3(-a, h, a), Vector3(a, h, a), Vector3(-a, 0.0, a), Vector3(a, 0.0, a),
		Vector3(-a, h, -a), Vector3(-a, h, a), Vector3(-a, 0.0, -a), Vector3(-a, 0.0, a),
		Vector3(a, h, a), Vector3(a, h, -a), Vector3(a, 0.0, a), Vector3(a, 0.0, -a)]))


#Keys equal the BakeFires model names.
static func meshes() -> Dictionary:
	return {&"fire_torch": torch(), &"fire_brazier": brazier()}


#Four corners per quad in the order top left, top right, bottom left, bottom right.
static func _mesh(v: PackedVector3Array) -> ArrayMesh:
	var uv: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()
	for b: int in range(0, v.size(), 4):
		uv.append_array(PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0)]))
		idx.append_array(PackedInt32Array([b, b + 1, b + 3, b, b + 3, b + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
