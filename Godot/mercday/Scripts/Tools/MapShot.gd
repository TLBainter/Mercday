extends RefCounted
class_name MapShot

#Renders what the designer sees around one placed kit: the map band at LOW and MAX quality, the whole window,
#and a top and side close-up of the kit model with the map prop material. Needs a window (not headless).
#Run through the harness: godot --path . -- --map-shot=f_cactus --map-shot-out=<dir>
#A label of the form @x,z (map px) shoots the map band around that point and skips the kit close-ups.

const BAND: Vector2i = Vector2i(1280, 644)
const KIT_SIZE: Vector2i = Vector2i(512, 512)
const GATE_TIMEOUT: int = 60
const KIT_FRAMES: int = 4
const FRAME_MARGIN: float = 1.15
const SET_FILES: Array[String] = ["place_foliage.res", "place_settlement.res", "place_fort.res", "place_bridge.res",
	"place_trail.res"]
const PROP_MATERIAL: String = "res://Resources/Map/Materials/map_prop.tres"
#GameSettings.MapQuality LOW and MAX, as ints.
const QUALITIES: Array[int] = [0, 3]

var _label: String = "f_cactus"
var _out: String = "user://mapshot"
var _rendered: bool = false


static func run(host: Node, label: String, out: String) -> bool:
	var s: MapShot = MapShot.new()
	if label != "":
		s._label = label
	if out != "":
		s._out = out
	return await s._shoot(host)


func _shoot(host: Node) -> bool:
	var err: String = await _shoot_all(host)
	if err != "":
		print("MAPSHOT FAIL " + err)
		return false
	return true


func _shoot_all(host: Node) -> String:
	var tree: SceneTree = host.get_tree() if host != null else null
	if tree == null:
		return "host is not in the scene tree"
	if DisplayServer.get_name() == "headless":
		return "needs a window; run without --headless"
	if DirAccess.make_dir_recursive_absolute(_out) != OK and not DirAccess.dir_exists_absolute(_out):
		return "cannot create out dir " + _out
	var settings: Node = _settings(host)
	if settings == null:
		return "no GameSettings autoload"
	if _label.begins_with("@"):
		return await _shoot_point(host, settings)
	var sets: Array[MapPlacementSet] = []
	for file: String in SET_FILES:
		var path: String = MapData.BAKED_DIR + file
		if ResourceLoader.exists(path):
			var loaded: MapPlacementSet = ResourceLoader.load(path) as MapPlacementSet
			if loaded != null:
				sets.append(loaded)
	if sets.is_empty():
		return "no placement set under " + MapData.BAKED_DIR + "; run Bake Map"
	var ps: MapPlacementSet = null
	var at: int = -1
	for candidate: MapPlacementSet in sets:
		for i: int in candidate.count():
			if candidate.model_of(i) == _label:
				ps = candidate
				at = i
				break
		if ps != null:
			break
	if ps == null:
		return "no placement with model label " + _label + _similar(sets)
	var p: Vector3 = ps.pos(at)
	#Placement x and z are already image px (MapPlacementSet), so no world_to_img is needed.
	var px: Vector2 = Vector2(p.x, p.z)
	print("MAPSHOT %s index %d img px %.1f,%.1f" % [_label, at, px.x, px.y])
	if not MapData.has_bake():
		return "no baked terrain at " + MapData.TERRAIN_INDEX
	var err: String = await _shoot_map(host, settings, px, MapConst.ZOOM_MAX)
	if err != "":
		return err
	return await _shoot_kit(host)


func _shoot_point(host: Node, settings: Node) -> String:
	var parts: PackedStringArray = _label.substr(1).split(",")
	if parts.size() != 2 or not parts[0].is_valid_float() or not parts[1].is_valid_float():
		return "bad point '%s'; expected @x,z in map px" % _label
	var map_px: Vector2 = Vector2(parts[0].to_float(), parts[1].to_float())
	if map_px.x < 0.0 or map_px.y < 0.0 or map_px.x >= MapConst.PLAY_W or map_px.y >= MapConst.PLAY_H:
		return "point %s is outside the play area %dx%d" % [_label, MapConst.PLAY_W, MapConst.PLAY_H]
	if not MapData.has_bake():
		return "no baked terrain at " + MapData.TERRAIN_INDEX
	_label = "at_%d_%d" % [roundi(map_px.x), roundi(map_px.y)]
	print("MAPSHOT %s map px %.1f,%.1f" % [_label, map_px.x, map_px.y])
	return await _shoot_map(host, settings, map_px + Vector2(MapConst.PAD_L, MapConst.PAD_T), MapConst.ZOOM_DEFAULT)


func _similar(sets: Array[MapPlacementSet]) -> String:
	var stem: String = _label.get_slice("#", 0).get_slice("@", 0)
	var found: PackedStringArray = PackedStringArray()
	for candidate: MapPlacementSet in sets:
		for id: String in candidate.models:
			if id.begins_with(stem) and not found.has(id):
				found.append(id)
				if found.size() >= 10:
					return "; similar ids: " + ", ".join(found)
	if found.is_empty():
		return ""
	return "; similar ids: " + ", ".join(found)


func _settings(host: Node) -> Node:
	return host.get_node_or_null("/root/GameSettings")


func _shoot_map(host: Node, settings: Node, px: Vector2, zoom: float) -> String:
	var tree: SceneTree = host.get_tree()
	var view: MapView = MapTestFixtures.make_view(host)
	if view == null:
		return "MapView.tscn did not instance"
	view.position = Vector2.ZERO
	view.size = Vector2(BAND)
	await tree.process_frame
	var cam: MapCamera = view.camera()
	var gate: MapRenderGate = view.gate()
	if cam == null or gate == null:
		return "MapView has no camera or gate"
	cam.set_target(px)
	var steps: int = roundi((zoom - cam.zoom_target()) / MapConst.ZOOM_STEP)
	for i: int in absi(steps):
		cam.zoom_step(signi(steps))
	cam.settle()
	gate.frame_rendered.connect(_on_rendered)
	for q: int in QUALITIES:
		settings.call("set_map_quality", q, false)
		view.apply_quality(q)
		cam.settle()
		if not await _await_gate(tree, gate):
			print("MAPSHOT note: quality %d gate timeout after %d frames; saving anyway" % [q, GATE_TIMEOUT])
		await tree.process_frame
		var err: String = _save(view._vp.get_texture().get_image(), "%s_q%d.png" % [_label, q])
		if err != "":
			return err
	_hide_hud_menu(tree)
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var err_w: String = _save(tree.root.get_viewport().get_texture().get_image(), _label + "_window.png")
	if err_w != "":
		return err_w
	view.queue_free()
	await tree.process_frame
	return ""


#The harness boot skips GameHUD._wire, so the menu grid would show as blank tiles; hide it and any open popup.
func _hide_hud_menu(tree: SceneTree) -> void:
	for node: Node in tree.root.find_children("*", "", true, false):
		if node is MainMenuToggle:
			(node as MainMenuToggle).set_menu_visible(false)
		elif node is GameHUD and (node as GameHUD).popup() != null and (node as GameHUD).popup().is_open():
			(node as GameHUD).popup().close()


func _on_rendered() -> void:
	_rendered = true


#Marks the gate dirty and arms it, then waits for frame_rendered or the timeout; false on timeout.
func _await_gate(tree: SceneTree, gate: MapRenderGate) -> bool:
	_rendered = false
	gate.reapply()
	for i: int in GATE_TIMEOUT:
		await tree.process_frame
		if _rendered:
			return true
	return false


func _shoot_kit(host: Node) -> String:
	var tree: SceneTree = host.get_tree()
	var id: String = _label.get_slice("#", 0)
	var v: int = int(_label.get_slice("#", 1)) if _label.contains("#") else -1
	var m: PixelModel = PixelKitBuilder.build(StringName(id), &"buern", 0.4, v)
	if m == null:
		return "PixelKitBuilder.build gave no model for %s variant %d" % [id, v]
	var atlas: PixelAtlas = PixelAtlas.load_default()
	if atlas == null:
		return "PixelAtlas.load_default failed"
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(atlas)
	var mesh: ArrayMesh = b.build(m, 1.0, 0)
	if mesh == null:
		return "PixelMeshBuilder.build gave no mesh"
	var mat: Material = load(PROP_MATERIAL) as Material if ResourceLoader.exists(PROP_MATERIAL) else null
	if mat == null:
		return "missing " + PROP_MATERIAL
	MapWorldBind.bind_globals()
	MapUniforms.bind_texture(&"map_prop_atlas", atlas.texture)
	MapUniforms.bind_texture(&"map_prop_light", atlas.light)
	MapUniforms.bind_texture(&"map_group_state", MapGroupState.texture())
	var vp: SubViewport = SubViewport.new()
	vp.size = KIT_SIZE
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var model: MeshInstance3D = MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = mat
	vp.add_child(model)
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	host.add_child(vp)
	cam.current = true
	for shot: Array in [["top", MapConst.CAM_PITCH_DEG], ["side", 15.0]]:
		_frame(cam, mesh.get_aabb(), float(shot[1]))
		for i: int in KIT_FRAMES:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		var err: String = _save(vp.get_texture().get_image(), "%s_kit_%s.png" % [_label, shot[0]])
		if err != "":
			return err
	vp.queue_free()
	return ""


#Pitches the camera down by pitch_deg and sizes the orthographic view to the box corners in camera space.
func _frame(cam: Camera3D, box: AABB, pitch_deg: float) -> void:
	var basis: Basis = Basis.from_euler(Vector3(-deg_to_rad(pitch_deg), 0.0, 0.0))
	var c: Vector3 = box.get_center()
	var dist: float = box.get_longest_axis_size() * 2.0 + 10.0
	cam.transform = Transform3D(basis, c + basis.z * dist)
	var half: float = 0.0
	for i: int in 8:
		var q: Vector3 = (box.get_endpoint(i) - c) * basis
		half = maxf(half, maxf(absf(q.x), absf(q.y)))
	cam.size = maxf(0.01, half * 2.0 * FRAME_MARGIN)
	cam.near = 0.05
	cam.far = dist * 2.0 + box.get_longest_axis_size()


func _save(img: Image, file: String) -> String:
	if img == null or img.is_empty():
		return "empty image for " + file
	var path: String = _out.path_join(file)
	if img.save_png(path) != OK:
		return "cannot write " + path
	var shown: String = ProjectSettings.globalize_path(path) if path.begins_with("user://") else path
	print("SHOT %s %dx%d" % [shown, img.get_width(), img.get_height()])
	return ""
