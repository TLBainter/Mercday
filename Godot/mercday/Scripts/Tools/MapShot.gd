extends RefCounted
class_name MapShot

#Renders the view around one placed kit: the map band at LOW and MAX quality, the whole window,
#and a top and side close-up of the kit model with the map prop material. Needs a window (not headless).
#Run through the harness: godot --path . -- --map-shot=f_cactus --map-shot-out=<dir>
#A label of the form @x,z (map px) shoots the map band around that point and skips the kit close-ups.
#Suffixes, any order, once each: :night :min=N (minute) :lift=N (nation lift only, no hover dim) :zoom=Z (@x,z)
#:probe=x,y,z;... (y or g) :warm=M (needs :min >= M; steps the vehicle sim from min - M so runtime yields show).

const BAND: Vector2i = Vector2i(1280, 644)
const KIT_SIZE: Vector2i = Vector2i(512, 512)
const GATE_TIMEOUT: int = 60
const LIFT_TIMEOUT: int = 120
const MAX_PROBES: int = 24
const WARM_MAX: int = 1440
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
var _spec: Dictionary = parse("")


static func run(host: Node, label: String, out: String) -> bool:
	var spec: Dictionary = parse(label)
	if String(spec["error"]) != "":
		print("MAPSHOT FAIL " + String(spec["error"]))
		return false
	var s: MapShot = MapShot.new()
	s._spec = spec
	s._label = spec["label"] if String(spec["label"]) != "" else s._label
	s._out = out if out != "" else s._out
	return await s._shoot(host)


#zoom 0.0 is none given; ground[i] puts probe i on the camera ground (its y is then 0). error is "" when valid.
static func parse(label: String) -> Dictionary:
	var parts: PackedStringArray = label.split(":")
	var d: Dictionary = {"label": parts[0], "night": false, "min": -1, "warm": 0, "lift": 0, "zoom": 0.0, "probes": [],
		"ground": [], "error": ""}
	for raw: String in parts.slice(1):
		var key: String = raw.get_slice("=", 0)
		var val: String = raw.substr(key.length() + 1)
		if label.count(":" + key) > 1:
			d["error"] = "suffix :%s given twice in '%s'" % [key, label]
		elif raw == "night":
			d["night"] = true
		elif key == "min" and val.is_valid_int():
			d["min"] = val.to_int()
		elif key == "warm" and val.is_valid_int() and val.to_int() <= WARM_MAX \
				and val.to_int() >= MapVehicleConst.STEP_CHECK_MIN and val.to_int() % MapVehicleConst.STEP_CHECK_MIN == 0:
			d["warm"] = val.to_int()
		elif key == "lift" and val.is_valid_int() and val.to_int() >= 1 and val.to_int() <= MapNations.COUNT:
			d["lift"] = val.to_int()
		elif key == "zoom" and val.is_valid_float() and parts[0].begins_with("@"):
			d["zoom"] = clampf(snappedf(val.to_float(), MapConst.ZOOM_STEP), MapConst.ZOOM_MIN, MapConst.ZOOM_MAX)
		elif key != "probe" or not _parse_probes(d["probes"], d["ground"], val):
			d["error"] = "bad suffix :%s in '%s' (lift 1..%d, warm %d..%d step %d with :min, 1..%d probes x,y,z)" % [raw,
				label, MapNations.COUNT, MapVehicleConst.STEP_CHECK_MIN, WARM_MAX, MapVehicleConst.STEP_CHECK_MIN, MAX_PROBES]
	if d["error"] == "" and int(d["warm"]) > maxi(0, int(d["min"])):
		d["error"] = "bad suffix :warm=%d in '%s' (needs :min=N with N >= warm)" % [d["warm"], label]
	return d


static func delay_list(d: PackedInt32Array) -> String:
	var out: PackedStringArray = PackedStringArray()
	for i: int in d.size():
		if d[i] != 0:
			out.append("%d:%d" % [i, d[i]])
	return "none" if out.is_empty() else ";".join(out)


static func _parse_probes(probes: Array, ground: Array, val: String) -> bool:
	for p: String in val.split(";", false):
		var c: PackedStringArray = p.split(",")
		var g: bool = c.size() == 3 and c[1] == "g"
		if c.size() != 3 or not c[0].is_valid_float() or not c[2].is_valid_float() or not (g or c[1].is_valid_float()):
			return false
		probes.append(Vector3(c[0].to_float(), 0.0 if g else c[1].to_float(), c[2].to_float()))
		ground.append(g)
	return ground.size() >= 1 and ground.size() <= MAX_PROBES


func _shoot(host: Node) -> bool:
	var clock_was: int = CampaignClock.minutes
	CampaignClock.minutes = _spec["min"] if _spec["min"] >= 0 else TrynnCalendar.START_MINUTE + (960 if _spec["night"] else 0)
	var err: String = await _shoot_all(host)
	CampaignClock.minutes = clock_was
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
	var zoom: float = _spec["zoom"] if _spec["zoom"] > 0.0 else MapConst.ZOOM_DEFAULT
	return await _shoot_map(host, settings, map_px + Vector2(MapConst.PAD_L, MapConst.PAD_T), zoom)


func _similar(sets: Array[MapPlacementSet]) -> String:
	var stem: String = _label.get_slice("#", 0).get_slice("@", 0)
	var found: PackedStringArray = PackedStringArray()
	for candidate: MapPlacementSet in sets:
		for id: String in candidate.models:
			if id.begins_with(stem) and not found.has(id):
				found.append(id)
				if found.size() >= 10:
					return "; similar ids: " + ", ".join(found)
	return "" if found.is_empty() else "; similar ids: " + ", ".join(found)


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
	if _spec["warm"] > 0:
		var warm_err: String = await _warm(tree, view, _spec["min"])
		if warm_err != "":
			view.queue_free()
			return warm_err
	MapUniforms.set_night(1.0 if _spec["night"] else 0.0)
	var cam: MapCamera = view.camera()
	var gate: MapRenderGate = view.gate()
	var lift: MapLift = (view.highlight().get_node_or_null(view.highlight().lift_path) as MapLift) if _spec["lift"] > 0 else null
	if cam == null or gate == null or (_spec["lift"] > 0 and lift == null):
		return "MapView has no camera, gate or lift"
	cam.set_target(px)
	var steps: int = roundi((zoom - cam.zoom_target()) / MapConst.ZOOM_STEP)
	for i: int in absi(steps):
		cam.zoom_step(signi(steps))
	cam.settle()
	gate.frame_rendered.connect(_on_rendered)
	for q: int in QUALITIES:
		settings.call("set_map_quality", q, false)
		view.apply_quality(q)
		if lift != null:
			lift.set_lift(MapGroupState.Kind.NATION, _spec["lift"])
		var waited: int = 0
		while lift != null and waited < LIFT_TIMEOUT and lift.is_easing():
			await tree.process_frame
			waited += 1
		cam.settle()
		if not await _await_gate(tree, gate):
			print("MAPSHOT note: quality %d gate timeout after %d frames; saving anyway" % [q, GATE_TIMEOUT])
		if lift != null and (lift.is_easing() or lift.lifted() != Vector2i(MapGroupState.Kind.NATION, _spec["lift"])):
			print("MAPSHOT note: quality %d lift %d moved by a hover or still easing; saving anyway" % [q, _spec["lift"]])
		if not (_spec["probes"] as Array).is_empty():
			_print_probes(cam, px, q)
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


#The first refresh at min - warm clears every delay, then STEP_CHECK_MIN refreshes step the yields up to min.
func _warm(tree: SceneTree, view: MapView, to: int) -> String:
	var rig: MapVehicleRig = view.get_node_or_null("VehicleRig") as MapVehicleRig
	if rig == null:
		return "MapView has no VehicleRig"
	for m: int in range(to - int(_spec["warm"]), to + 1, MapVehicleConst.STEP_CHECK_MIN):
		CampaignClock.minutes = m
		rig.sim().refresh(m, true)
	CampaignClock.minutes = to
	rig.sim().refresh(to, true)
	await tree.process_frame
	print("MAPSHOT warm %d from %d to %d delays %s" % [_spec["warm"], to - int(_spec["warm"]), to, delay_list(rig.sim().delays())])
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


#Screen px are the SubViewport px of the saved <label>_q<q> image; px is the shot point in image px.
func _print_probes(cam: MapCamera, px: Vector2, q: int) -> void:
	var probes: Array = _spec["probes"]
	for i: int in probes.size():
		var p: Vector3 = probes[i]
		var img: Vector2 = Vector2(p.x, p.z) + Vector2(MapConst.PAD_L, MapConst.PAD_T)
		var s: Vector2 = cam.unproject_position(MapSpace.img_to_world(img, cam.ground_y(img) if _spec["ground"][i] else p.y))
		var xyz: String = "%s,%s,%s" % [String.num(p.x, 3), "g" if _spec["ground"][i] else String.num(p.y, 3), String.num(p.z, 3)]
		print("MAPSHOT probe %d %s -> %.1f,%.1f q%d" % [i, xyz, s.x, s.y, q])
	var c: Vector2 = cam.unproject_position(MapSpace.img_to_world(px, cam.ground_y(px)))
	print("MAPSHOT centre -> %.1f,%.1f q%d" % [c.x, c.y, q])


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
	var m: PixelModel = KitProbe.build(id, v)
	if m == null:
		return "PixelKitBuilder.build gave no model for %s variant %d" % [id, v]
	var atlas: PixelAtlas = PixelAtlas.load_default()
	if atlas == null:
		return "PixelAtlas.load_default failed"
	var mesh: ArrayMesh = KitProbe.mesh(m, 1.0, atlas)
	if mesh == null:
		return "PixelMeshBuilder.build gave no mesh"
	var mat: Material = load(PROP_MATERIAL) as Material if ResourceLoader.exists(PROP_MATERIAL) else null
	if mat == null:
		return "missing " + PROP_MATERIAL
	MapWorldBind.bind_globals()
	MapUniforms.bind_texture(&"map_prop_atlas", atlas.texture)
	MapUniforms.bind_texture(&"map_prop_light", atlas.light)
	MapUniforms.bind_texture(&"map_group_state", MapGroupState.texture())
	MapUniforms.set_night(1.0 if _spec["night"] else 0.0)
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
	var path: String = _out.path_join(file.trim_suffix(".png") + "_night.png" if _spec["night"] else file)
	if img.save_png(path) != OK:
		return "cannot write " + path
	var shown: String = ProjectSettings.globalize_path(path) if path.begins_with("user://") else path
	print("SHOT %s %dx%d" % [shown, img.get_width(), img.get_height()])
	return ""
