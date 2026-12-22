class_name GuildRailLayer
extends Node3D

#Draws the built guild hall rail branch with the rail prop look; rebuilt after every hall change.

const RAIL_DIR: String = "/rail/"
const NODE_NAME: String = "GuildRailLayer"

#Rail track material; when empty, the material of a sibling MapLayer that streams the rail props.
@export var material: Material = null
#Set by attach; every rebuild marks it dirty so the map redraws.
var gate: MapRenderGate = null


#Adds a layer beside the rail MapLayer of view, once; returns the layer, or null when view has no rail layer.
static func attach(view: MapView) -> GuildRailLayer:
	return attach_beside(view, GuildRailLayer.new())


#Adds layer beside the MapLayer whose index path holds its prop_dir(), once; returns the layer standing there, or null
#when view has no such MapLayer.
static func attach_beside(view: MapView, layer: GuildRailLayer) -> GuildRailLayer:
	if view == null:
		layer.free()
		return null
	for sib: MapLayer in view.layers():
		if sib == null or not sib.index_path.contains(layer.prop_dir()):
			continue
		var parent: Node = sib.get_parent()
		var found: GuildRailLayer = parent.get_node_or_null(layer.node_name()) as GuildRailLayer
		if found != null:
			layer.free()
			return found
		layer.name = layer.node_name()
		layer.gate = view.gate()
		parent.add_child(layer)
		return layer
	layer.free()
	return null


#Folder of the prop MapLayer whose material this layer draws with.
func prop_dir() -> String:
	return RAIL_DIR


func node_name() -> String:
	return NODE_NAME


func meshes() -> Array[ArrayMesh]:
	return GuildRailLink.chunk_meshes()


func _ready() -> void:
	GuildHallState.changed_hooks.append(refresh)
	refresh()


func _exit_tree() -> void:
	GuildHallState.changed_hooks.erase(refresh)


func refresh() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var mat: Material = material if material != null else _rail_material()
	for mesh: ArrayMesh in meshes():
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.extra_cull_margin = MapConst.CURVE_CULL_MARGIN
		add_child(mi)
	if gate != null and is_instance_valid(gate):
		gate.mark_dirty()


#Lift group byte of every track vertex, as CUSTOM0 byte 0 carries it to the rail shader.
func lift_groups() -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for child: Node in get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var tags: PackedByteArray = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_CUSTOM0]
			for i: int in range(0, tags.size(), 4):
				out.append(tags[i])
	return out


func _rail_material() -> Material:
	var parent: Node = get_parent()
	if parent == null:
		return null
	for sib: Node in parent.get_children():
		var layer: MapLayer = sib as MapLayer
		if layer != null and layer.index_path.contains(prop_dir()):
			return layer.material
	return null
