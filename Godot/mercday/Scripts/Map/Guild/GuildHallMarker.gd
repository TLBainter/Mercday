class_name GuildHallMarker
extends Node3D

#The plain Main Hall box: stands on the placed hall and follows GuildHallState. While the hall is unplaced the
#placement tool may show it at a planned site through preview(). The marker shader lifts it with the lift group of
#its site and lights it like the map props. A placed hall drawn by a GuildHall sibling hides the box.

const NODE_NAME: String = "GuildHallMarker"
const BOX_NAME: String = "GuildHallBox"
const BOX_SIZE: Vector3 = Vector3(34.0, 22.0, 30.0)
const BOX_COLOR: Color = Color(0.86, 0.72, 0.5)
const LIT_COLOR: Color = Color("#f2d33d")
const SHADER: Shader = preload("res://Scripts/Map/Shaders/map_marker.gdshader")

#Set by attach; every change marks it dirty so the map redraws.
var gate: MapRenderGate = null

var _preview: bool = false
var _preview_at: Vector2 = Vector2.ZERO
var _preview_y: float = 0.0
var _lit: bool = false


#Adds the marker beside the map camera of view, once; returns it, or null when view has no camera yet.
static func attach(view: MapView) -> GuildHallMarker:
	var camera: MapCamera = view.camera() if view != null else null
	if camera == null or camera.get_parent() == null:
		return null
	var parent: Node = camera.get_parent()
	var found: GuildHallMarker = parent.get_node_or_null(NODE_NAME) as GuildHallMarker
	if found != null:
		return found
	var out: GuildHallMarker = GuildHallMarker.new()
	out.name = NODE_NAME
	out.gate = view.gate()
	parent.add_child(out)
	return out


#Image px of the reserve centre at origin, where the box stands.
static func centre_of(origin: Vector2i) -> Vector2:
	return Vector2(origin + GuildSites.RESERVE_CENTRE)


func _ready() -> void:
	GuildHallState.changed_hooks.append(refresh)
	refresh()


func _exit_tree() -> void:
	GuildHallState.changed_hooks.erase(refresh)


func box() -> MeshInstance3D:
	return get_node_or_null(BOX_NAME) as MeshInstance3D


#Hover lift group the box rises with; 0 without a box.
func lift_group() -> int:
	var mi: MeshInstance3D = box()
	if mi == null:
		return 0
	return int((mi.mesh.surface_get_material(0) as ShaderMaterial).get_shader_parameter(&"lift_group"))


#World units the box stands raised this frame, as the marker shader lifts it.
func lift_px() -> float:
	return GuildHallState.group_lift_px(lift_group()) if box() != null else 0.0


#Shows the box at img on ground height ground_y while the hall is unplaced.
func preview(img: Vector2, ground_y: float) -> void:
	_preview = true
	_preview_at = img
	_preview_y = ground_y
	refresh()


#Tints the box yellow while a guild part is named, as the hall's only drawn building; an empty id clears it.
func highlight(id: StringName) -> void:
	_lit = id != &""
	_tint()
	_mark()


func is_lit() -> bool:
	return _lit


func end_preview() -> void:
	_preview = false
	refresh()


func refresh() -> void:
	_mark()
	var at: Vector2 = _preview_at
	var ground: float = _preview_y
	var group: int = GuildHallState.group_at(at)
	if GuildHallState.is_placed():
		_preview = false
		if get_parent() != null and get_parent().get_node_or_null(GuildHall.NODE_NAME) != null:
			_drop()
			return
		at = centre_of(GuildHallState.origin())
		ground = GuildHall.floor_y()
		group = GuildHallState.group_id()
	elif not _preview:
		_drop()
		return
	var mi: MeshInstance3D = box()
	if mi == null:
		mi = _make_box()
		add_child(mi)
	mi.position = MapSpace.img_to_world(at, ground + BOX_SIZE.y * 0.5)
	(mi.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter(&"lift_group", group)
	_tint()


func _tint() -> void:
	var mi: MeshInstance3D = box()
	if mi != null:
		(mi.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter(&"box_color",
			LIT_COLOR if _lit else BOX_COLOR)


func _mark() -> void:
	if gate != null and is_instance_valid(gate):
		gate.mark_dirty()


#Leaves the tree at once so a new box gets the same node name.
func _drop() -> void:
	var mi: MeshInstance3D = box()
	if mi == null:
		return
	remove_child(mi)
	mi.queue_free()


static func _make_box() -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = BOX_SIZE
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"box_color", BOX_COLOR)
	mesh.material = material
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = BOX_NAME
	mi.mesh = mesh
	mi.extra_cull_margin = MapConst.CURVE_CULL_MARGIN
	return mi
