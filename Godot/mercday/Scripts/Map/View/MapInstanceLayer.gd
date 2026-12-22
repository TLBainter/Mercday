class_name MapInstanceLayer extends Node3D
#One MultiMeshInstance3D per model; fire cards count window points; set_poses draws 16-float instances per kit|livery.

signal visible_changed(count: int)

const FIRE_FILE: String = "fire_placements.res"
const SPRITE_SHADER: String = "res://Scripts/Map/Shaders/map_sprite.gdshader"

#Map px past the camera view rect that still counts as the window; MapView sets it from the view distance.
var window_margin_px: float = MapConst.VIEW_DIST_PX[MapConst.VIEW_DIST_DEFAULT]
var _meshes: Dictionary = {}
var _mat: Material = null
var _model_mats: Dictionary = {}
var _nodes: Dictionary = {}
var _points: Dictionary = {}
var _window: Rect2 = Rect2()
var _in: PackedVector2Array = PackedVector2Array()
var _in_y: PackedFloat32Array = PackedFloat32Array()

func setup(meshes: Dictionary, mat: Material) -> void:
	for model: StringName in _nodes.keys():
		_drop(model)
	_meshes = meshes
	_mat = mat
	_recount()

#colors with one entry per instance turn on MultiMesh instance colours (the shader COLOR).
func set_static(model: StringName, xforms: Array[Transform3D], customs: PackedColorArray = PackedColorArray(),
		colors: PackedColorArray = PackedColorArray()) -> void:
	if not _meshes.has(model):
		push_warning("MapInstanceLayer: unknown model %s" % model)
		return
	_drop(model)
	var mm: MultiMesh = _instance(model, _meshes[model], _mat).multimesh
	var tinted: bool = colors.size() == xforms.size() and not xforms.is_empty()
	mm.use_colors = tinted
	mm.instance_count = xforms.size()
	var own: bool = customs.size() == xforms.size()
	var pts: PackedVector3Array = PackedVector3Array()
	for i: int in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_custom_data(i, customs[i] if own else Color(0, 0, 0, 0))
		if tinted:
			mm.set_instance_color(i, colors[i])
		var o: Vector2 = MapSpace.world_to_img(xforms[i].origin)
		pts.append(Vector3(o.x, o.y, xforms[i].origin.y))
	_points[model] = pts
	_recount()

#Material for the MultiMesh that set_poses makes next for model; null uses the setup material.
func set_material(model: StringName, mat: Material) -> void:
	_model_mats[model] = mat

func set_poses(model: StringName, buffer: PackedFloat32Array, count: int) -> void:
	var kit: StringName = StringName(String(model).get_slice("|", 0))
	if not _nodes.has(model) and _meshes.get(kit) is Mesh:
		_instance(model, _meshes[kit], _model_mats[model] if _model_mats.get(model) != null else _mat)
	if not _nodes.has(model):
		return
	var mm: MultiMesh = (_nodes[model] as MultiMeshInstance3D).multimesh
	if mm.instance_count != buffer.size() >> 4:
		mm.instance_count = buffer.size() >> 4
	RenderingServer.multimesh_set_buffer(mm.get_rid(), buffer)
	mm.visible_instance_count = mini(count, mm.instance_count)
	mm.custom_aabb = _window_box()

#r is the camera view rect in image px (MapCamera.view_rect_changed). Posed models cull against the new window.
func set_window(r: Rect2) -> void:
	_window = r.grow(window_margin_px)
	var box: AABB = _window_box()
	for model: StringName in _nodes:
		if not _points.has(model):
			(_nodes[model] as MultiMeshInstance3D).multimesh.custom_aabb = box
	_recount()

func _window_box() -> AABB:
	var w: Rect2 = _window
	return AABB(MapSpace.img_to_world(w.position, -64.0), Vector3(w.size.x, 512.0, w.size.y)) if w.has_area() else AABB()

func visible_count() -> int:
	return _in.size()

func window_points() -> PackedVector2Array:
	return _in

#World y of each window point (flame base), same order.
func window_heights() -> PackedFloat32Array:
	return _in_y

func instance_count() -> int:
	var n: int = 0
	for pts: PackedVector3Array in _points.values():
		n += pts.size()
	return n

func setup_fires() -> bool:
	var path: String = MapData.BAKED_DIR + FIRE_FILE
	if not ResourceLoader.exists(path):
		push_warning("MapInstanceLayer: no fire_placements; fires off")
		return false
	var ps: MapPlacementSet = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as MapPlacementSet
	if ps == null:
		return false
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(SPRITE_SHADER) as Shader
	setup(FireCards.meshes(), mat)
	place_fires(ps)
	return true

#Fire cards from ps on the meshes set up, coloured by fire_colors.
func place_fires(ps: MapPlacementSet) -> void:
	for key: StringName in _meshes:
		var xforms: Array[Transform3D] = []
		var customs: PackedColorArray = PackedColorArray()
		for i: int in ps.count():
			if ps.model_of(i) != String(key):
				continue
			var p: Vector3 = ps.pos(i)
			var origin: Vector3 = MapSpace.img_to_world(Vector2(p.x, p.z), p.y)
			xforms.append(Transform3D(Basis(Vector3.UP, ps.xform[5 * i + 3]), origin))
			customs.append(Color(ps.tag[4 * i], ps.tag[4 * i + 1], ps.tag[4 * i + 2], ps.tag[4 * i + 3]) / 255.0)
		set_static(key, xforms, customs, fire_colors(ps, key))

#Instance colours of the key placements of ps in order: r is fire_height, g 0 marks a baked height for map_sprite.
static func fire_colors(ps: MapPlacementSet, key: StringName) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for i: int in ps.count():
		if ps.model_of(i) == String(key):
			colors.append(Color(fire_height(ps, i), 0.0, 0.0, 1.0))
	return colors

#Flame base height above its prop ground from the BakeFires colour bytes (r + g / 255); 0 when ps has no colours.
static func fire_height(ps: MapPlacementSet, i: int) -> float:
	if ps.color.size() != 4 * ps.count():
		return 0.0
	return float(ps.color[4 * i]) + float(ps.color[4 * i + 1]) / 255.0

func _instance(model: StringName, mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = String(model)
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	#The vertex shader lifts hovered nations above the instance AABB and drops far instances below it.
	mmi.extra_cull_margin = MapConst.CURVE_CULL_MARGIN
	add_child(mmi)
	_nodes[model] = mmi
	return mmi

func _drop(model: StringName) -> void:
	if _nodes.has(model) and is_instance_valid(_nodes[model]):
		var old: Node = _nodes[model]
		remove_child(old)
		old.queue_free()
	_nodes.erase(model)
	_points.erase(model)

#CPU count of stored points inside the window; signals only when the total crosses 0.
func _recount() -> void:
	var was: int = _in.size()
	_in = PackedVector2Array()
	_in_y = PackedFloat32Array()
	for model: StringName in _points:
		var pts: PackedVector3Array = _points[model]
		for j: int in pts.size():
			var q: Vector2 = Vector2(pts[j].x, pts[j].y)
			if _window.has_point(q):
				_in.append(q)
				_in_y.append(pts[j].z)
	if (was == 0) != (_in.size() == 0):
		visible_changed.emit(_in.size())
