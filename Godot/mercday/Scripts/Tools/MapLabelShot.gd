extends RefCounted

#Windowed look at the map labels: centres a wood or mountain region at ZOOM_MAX and ZOOM_DEFAULT and a POI, a city and
#a capital at ZOOM_MAX,
#prints the shown records by tier after FRAMES frames and saves each window to <out>/labels_<shot>.png.
#Run through the harness: godot --path . -- --map-label-shot=<out dir>. Needs a window (not headless).

const BAND: Vector2i = Vector2i(1280, 644)
const FRAMES: int = 30
const STREAM_TIMEOUT: int = 600
const NAMES_PER_TIER: int = 10
const LABELS_PATH: String = MapData.BAKED_DIR + "labels.tres"
const LAND_REGION: PackedStringArray = ["wood", "mountains"]
const TIER_NAMES: PackedStringArray = ["nation", "region", "capital", "city", "poi", "water"]


static func run(host: Node, out: String) -> bool:
	var err: String = await _shoot(host, out)
	if err != "":
		print("LABELSHOT FAIL " + err)
		return false
	return true


static func _shoot(host: Node, out: String) -> String:
	var tree: SceneTree = host.get_tree() if host != null else null
	if tree == null:
		return "host is not in the scene tree"
	if DisplayServer.get_name() == "headless":
		return "needs a window; run without --headless"
	if out == "":
		return "no out dir; pass --map-label-shot=<dir>"
	if DirAccess.make_dir_recursive_absolute(out) != OK and not DirAccess.dir_exists_absolute(out):
		return "cannot create out dir " + out
	if not MapData.has_bake() or not ResourceLoader.exists(LABELS_PATH):
		return "needs the terrain bake and labels.tres"
	var data: MapLabelSet = load(LABELS_PATH) as MapLabelSet
	var region: int = _pick(data, MapLabelSet.Tier.REGION, LAND_REGION, "")
	var poi: int = _pick(data, MapLabelSet.Tier.POI, PackedStringArray(), "Temple")
	poi = poi if poi >= 0 else _pick(data, MapLabelSet.Tier.POI, PackedStringArray(), "")
	if region < 0 or poi < 0:
		return "no wood or mountain region or no POI inside the camera bounds"
	var city: int = _pick(data, MapLabelSet.Tier.CITY, PackedStringArray(), "", MapConst.ZOOM_MAX)
	var capital: int = _pick(data, MapLabelSet.Tier.CAPITAL, PackedStringArray(), "", MapConst.ZOOM_MAX)
	if city < 0 or capital < 0:
		return "no city or capital inside the camera bounds"
	var view: MapView = MapViewFactory.make_view(host)
	if view == null:
		return "MapView.tscn did not instance"
	view.position = Vector2.ZERO
	view.size = Vector2(BAND)
	var labels: MapLabels = MapLabels.attach(view)
	await tree.process_frame
	MapShot.hide_hud_menu(tree)
	var shots: Array = [["region_max", region, MapConst.ZOOM_MAX], ["poi_max", poi, MapConst.ZOOM_MAX],
		["region_default", region, MapConst.ZOOM_DEFAULT], ["city_max", city, MapConst.ZOOM_MAX],
		["capital_max", capital, MapConst.ZOOM_MAX]]
	var err: String = ""
	for shot: Array in shots:
		err = await _one(tree, view, labels, data, shot[0], shot[1], shot[2], out)
		if err != "":
			break
	labels.queue_free()
	view.queue_free()
	await tree.process_frame
	return err


#First record of tier inside the camera bounds with a listed category (any when cats is empty) whose text contains word
#(any when word is empty); stations and junctions are skipped.
static func _pick(data: MapLabelSet, tier: int, cats: PackedStringArray, word: String) -> int:
	for i: int in data.of_tier(tier):
		var at: Vector2 = Vector2(data.pos[i].x, data.pos[i].z)
		var text: String = data.texts[i]
		if not MapCamera.clamp_img(at).is_equal_approx(at) or text.ends_with(" Station") or text.ends_with(" Junction"):
			continue
		if (cats.is_empty() or cats.has(data.categories[i])) and (word == "" or text.contains(word)):
			return i
	return -1


static func _one(tree: SceneTree, view: MapView, labels: MapLabels, data: MapLabelSet, shot: String, rec: int,
		zoom: float, out: String) -> String:
	var cam: MapCamera = view.camera()
	for _i: int in 8:
		if is_equal_approx(cam.zoom_target(), zoom):
			break
		cam.zoom_step(1 if zoom > cam.zoom_target() else -1)
	cam.set_target(Vector2(data.pos[rec].x, data.pos[rec].z))
	cam.settle()
	labels.refresh()
	for _i: int in STREAM_TIMEOUT:
		if not view.streaming():
			break
		await tree.process_frame
	for _i: int in FRAMES:
		await tree.process_frame
	print("LABELSHOT %s on %s (%s) zoom %.2f shown %s scale %.3f" % [shot, data.texts[rec], TIER_NAMES[data.tiers[rec]],
		cam.zoom(), labels.visible_records().has(rec), labels.scale_of(rec)])
	var by_tier: Array[PackedStringArray] = []
	for _t: int in TIER_NAMES.size():
		by_tier.append(PackedStringArray())
	for i: int in labels.visible_records():
		by_tier[data.tiers[i]].append("%s %.2f" % [data.texts[i], labels.scale_of(i)])
	for t: int in TIER_NAMES.size():
		var names: PackedStringArray = by_tier[t]
		print("LABELSHOT %s %s %d: %s" % [shot, TIER_NAMES[t], names.size(), ", ".join(names.slice(0, NAMES_PER_TIER))])
	await RenderingServer.frame_post_draw
	var img: Image = tree.root.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return "empty window image for " + shot
	var path: String = out.path_join("labels_%s.png" % shot)
	if img.save_png(path) != OK:
		return "cannot write " + path
	print("SHOT %s %dx%d" % [path, img.get_width(), img.get_height()])
	return ""
