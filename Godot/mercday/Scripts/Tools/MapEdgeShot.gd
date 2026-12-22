extends RefCounted

#Windowed look at the camera on the PLAY_RECT clamp edges: centres each corner and edge centre at ZOOM_MIN and ZOOM_MAX,
#and the south edge and south-west corner at ZOOM_DEFAULT; prints the edge tilt after FRAMES frames and saves each
#window to <out>/edge_<shot>.png.
#Run through the harness: godot --path . -- --map-edge-shot=<out dir>. Needs a window (not headless).

const BAND: Vector2i = Vector2i(1280, 644)
const FRAMES: int = 30
const STREAM_TIMEOUT: int = 600


static func run(host: Node, out: String) -> bool:
	var err: String = await _shoot(host, out)
	if err != "":
		print("EDGESHOT FAIL " + err)
		return false
	return true


static func _shoot(host: Node, out: String) -> String:
	var tree: SceneTree = host.get_tree() if host != null else null
	if tree == null:
		return "host is not in the scene tree"
	if DisplayServer.get_name() == "headless":
		return "needs a window; run without --headless"
	if out == "":
		return "no out dir; pass --map-edge-shot=<dir>"
	if DirAccess.make_dir_recursive_absolute(out) != OK and not DirAccess.dir_exists_absolute(out):
		return "cannot create out dir " + out
	if not MapData.has_bake():
		return "needs the terrain bake"
	var view: MapView = MapViewFactory.make_view(host)
	if view == null:
		return "MapView.tscn did not instance"
	view.position = Vector2.ZERO
	view.size = Vector2(BAND)
	await tree.process_frame
	MapShot.hide_hud_menu(tree)
	var r: Rect2i = MapConst.PLAY_RECT
	var c: Vector2 = Vector2(r.get_center())
	var lo: Vector2 = Vector2(r.position)
	var hi: Vector2 = Vector2(r.end - Vector2i.ONE)
	var spots: Array = [["north_west", lo], ["north", Vector2(c.x, lo.y)], ["north_east", Vector2(hi.x, lo.y)],
		["east", Vector2(hi.x, c.y)], ["south_east", hi], ["south", Vector2(c.x, hi.y)], ["south_west", Vector2(lo.x, hi.y)],
		["west", Vector2(lo.x, c.y)]]
	var south: Array = [spots[5], spots[6]]
	var err: String = ""
	for row: Array in [["min", MapConst.ZOOM_MIN, spots], ["mid", MapConst.ZOOM_DEFAULT, south],
			["max", MapConst.ZOOM_MAX, spots]]:
		for spot: Array in row[2]:
			err = await _one(tree, view, "%s_%s" % [spot[0], row[0]], spot[1], row[1], out)
			if err != "":
				break
		if err != "":
			break
	view.queue_free()
	await tree.process_frame
	return err


static func _one(tree: SceneTree, view: MapView, shot: String, at: Vector2, zoom: float, out: String) -> String:
	var cam: MapCamera = view.camera()
	for _i: int in 8:
		if is_equal_approx(cam.zoom_target(), zoom):
			break
		cam.zoom_step(1 if cam.zoom_target() < zoom else -1)
	cam.settle()
	cam.set_target(at)
	cam.settle()
	for _i: int in STREAM_TIMEOUT:
		if not view.streaming():
			break
		await tree.process_frame
	for _i: int in FRAMES:
		await tree.process_frame
	var tilt: Vector2 = MapCamera.edge_tilt(cam.target(), cam.zoom())
	print("EDGESHOT %s target %s zoom %.2f pitch %+.2f pose %.2f heading %.2f" % [shot, cam.target(), cam.zoom(), tilt.x,
		MapCamera.view_pitch(cam.zoom(), tilt.x), tilt.y])
	await RenderingServer.frame_post_draw
	var img: Image = tree.root.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return "empty window image for " + shot
	var path: String = out.path_join("edge_%s.png" % shot)
	if img.save_png(path) != OK:
		return "cannot write " + path
	print("SHOT %s %dx%d" % [path, img.get_width(), img.get_height()])
	return ""
