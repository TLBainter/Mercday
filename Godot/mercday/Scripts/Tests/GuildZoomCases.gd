class_name GuildZoomCases

#Close zoom over the guild hall: the zoom cap and its ease, the roof fade and front wall drop, and the piece pick.
#run on a host with a map reads the attached zoom only; unit builds its own camera and hall.

const DT: float = 1.0 / 60.0
const ORIGIN: Vector2i = Vector2i(2000, 1400)


class ViewStub extends MapView:
	var cam: MapCamera = null
	var tool: Object = null

	func _ready() -> void:
		pass

	func camera() -> MapCamera:
		return cam

	func gate() -> MapRenderGate:
		return null

	func set_tool(t: Object) -> void:
		tool = t

	func active_tool() -> Object:
		return tool


static func run(res: Dictionary, host: Node) -> void:
	var live: MapView = host.get_node_or_null("Root/MapView") as MapView if host != null else null
	if live != null:
		_case_live(res, live)
		return
	unit(res, host)


#The cases on a camera and hall of their own, added under host.
static func unit(res: Dictionary, host: Node) -> void:
	_case_ease(res)
	_case_front(res)
	_case_towers(res)
	GuildBuild.reset()
	GuildHallState.clear()
	TestFixtures.check(res, "the cap stays at ZOOM_MAX while the hall is unplaced",
		GuildZoom.cap_at(Vector2(ORIGIN), MapConst.ZOOM_MAX) == MapConst.ZOOM_MAX, "")
	_place()
	_case_cap(res)
	_case_pick(res)
	var rig: SubViewport = _rig(host)
	var cam: MapCamera = rig.get_node("Camera") as MapCamera
	_case_camera(res, cam)
	_case_node(res, cam)
	rig.queue_free()
	GuildHallState.clear()
	GuildBuild.reset()


static func _place() -> void:
	GuildHallState.place({"origin": ORIGIN, "lo": 2, "hi": 2, "nation": 1, "group": 0, "place_name": "Test"})


static func _rig(host: Node) -> SubViewport:
	var vp: SubViewport = SubViewport.new()
	vp.size = MapConst.RENDER_SIZE
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam: MapCamera = MapCamera.new()
	cam.name = "Camera"
	vp.add_child(cam)
	host.add_child(vp)
	cam.set_process(false)
	var w: int = ceili(float(MapConst.IMG_W) / MapConst.GRID) + 1
	var h: int = ceili(float(MapConst.IMG_H) / MapConst.GRID) + 1
	var field: Image = Image.create_empty(w, h, false, Image.FORMAT_RF)
	field.fill(Color(0.3, 0.0, 0.0))
	cam.field = field
	cam.set_target(GuildZoom.centre() if GuildHallState.is_placed() else Vector2(MapConst.PLAY_RECT.get_center()))
	cam.settle()
	return cam.get_parent() as SubViewport


static func _steps(cam: MapCamera, secs: float) -> void:
	for _i: int in roundi(secs / DT):
		cam.step(DT)


static func _case_ease(res: Dictionary) -> void:
	var e: Callable = MapEase.ease_in_out_quad
	TestFixtures.check(res, "the roof fade eases in-out quad",
		e.call(0.0) == 0.0 and is_equal_approx(e.call(0.25), 0.125) and is_equal_approx(e.call(0.5), 0.5)
		and is_equal_approx(e.call(0.75), 0.875) and e.call(1.0) == 1.0, "")


#Front (south) wall quads carry colour alpha 0 on the body only, and sit on the south side of the Main Hall.
static func _case_front(res: Dictionary) -> void:
	GuildBuild.reset()
	var spec: Dictionary = GuildHall.specs()[String(GuildBuild.PART_MAIN)]
	var kit: GuildKitCommon = GuildHall.build(String(GuildBuild.PART_MAIN), spec)
	var front: int = 0
	var north: int = 0
	var mid: float = kit.body.bounds().get_center().z
	for i: int in kit.body.col.size():
		if kit.body.col[i].a < 0.5:
			front += 1
			if kit.body.pos[i].z < mid:
				north += 1
	var roof_front: int = 0
	for c: Color in kit.roof.col:
		if c.a < 0.5:
			roof_front += 1
	TestFixtures.check(res, "the Main Hall body marks its south walls as front and its roof marks none",
		front > 0 and north == 0 and roof_front == 0, "front %d north %d roof %d" % [front, north, roof_front])


#The tall north pieces (wizard tower, mooring masts and their airships, station clock tower) keep no body above the
#Main Hall body at any stage or level, so they stand cut down with the roofs off; their tops land in the roof.
static func _case_towers(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	for st: int in GuildHall.KITS.size():
		var hall: GuildKitCommon = GuildKitCommon.new(GuildHall.style_for(st))
		hall.build_part(String(GuildBuild.PART_MAIN), 1, GuildHall.units(GuildBuild.part(GuildBuild.PART_MAIN).rects_at(1)),
			[] as Array[Rect2])
		var wall: float = hall.body.bounds().end.y
		for id: StringName in [GuildBuild.PART_STATION, GuildBuild.PART_SKYDOCKS, GuildBuild.PART_TELEPORT]:
			var p: GuildPartData = GuildBuild.part(id)
			for lv: int in range(1, p.max_level + 1):
				var kit: GuildKitCommon = GuildKitCommon.new(GuildHall.style_for(st))
				kit.build_part(String(id), lv, GuildHall.units(p.rects_at(lv)), [] as Array[Rect2])
				var body_top: float = kit.body.bounds().end.y
				var roof_top: float = kit.roof.bounds().end.y
				if body_top > wall + 0.001 or roof_top <= body_top or kit.cut_y != INF:
					bad.append("%d %s %d body %.2f roof %.2f hall %.2f" % [st, id, lv, body_top, roof_top, wall])
	TestFixtures.check(res, "the north towers keep no body above the Main Hall walls; their tops go with the roofs",
		bad.is_empty(), "; ".join(bad))
	var tall: PackedStringArray = PackedStringArray()
	var statue: GuildPartData = GuildBuild.part(&"statue")
	for st: int in GuildHall.KITS.size():
		var base: GuildKitCommon = GuildKitCommon.new(GuildHall.style_for(st))
		base.build_part("statue", 1, GuildHall.units(statue.rects_at(1)), [] as Array[Rect2])
		var cut: float = base.body.bounds().end.y
		if absf(cut - GuildKitCommon.STATUE_CUT) > 0.001:
			tall.append("%d level 1 top %.2f cut %.2f" % [st, cut, GuildKitCommon.STATUE_CUT])
		for lv: int in range(2, statue.max_level + 1):
			var kit: GuildKitCommon = GuildKitCommon.new(GuildHall.style_for(st))
			kit.build_part("statue", lv, GuildHall.units(statue.rects_at(lv)), [] as Array[Rect2])
			var body_top: float = kit.body.bounds().end.y
			var roof_top: float = kit.roof.bounds().end.y
			if body_top > cut + 0.001 or kit.roof.vertex_count() == 0 or roof_top <= body_top or kit.cut_y != INF:
				tall.append("%d %d body %.2f roof %.2f cut %.2f" % [st, lv, body_top, roof_top, cut])
	TestFixtures.check(res, "the statue keeps no body above the level 1 statue; the rest goes with the roofs",
		tall.is_empty() and statue.max_level >= 2, "; ".join(tall))


static func _case_cap(res: Dictionary) -> void:
	var c: Vector2 = GuildZoom.centre()
	var near: float = GuildZoom.cap_at(c + Vector2(GuildZoom.CAP_RADIUS_PX - 1.0, 0.0), MapConst.ZOOM_MAX)
	var far: float = GuildZoom.cap_at(c + Vector2(GuildZoom.CAP_RADIUS_PX + 1.0, 0.0), MapConst.ZOOM_MAX)
	TestFixtures.check(res, "the cap is 3 within 240 px of the hall centre and ZOOM_MAX past it",
		near == GuildZoom.CAP_ZOOM and far == MapConst.ZOOM_MAX, "near %s far %s" % [near, far])
	var r: float = GuildZoom.ROOF_RADIUS_PX
	TestFixtures.check(res, "roofs fade from zoom 2.8 within 300 px of the hall centre",
		GuildZoom.wants_roofless(c, 2.8) and not GuildZoom.wants_roofless(c, 2.75)
		and GuildZoom.wants_roofless(c + Vector2(0.0, r - 1.0), 3.0)
		and not GuildZoom.wants_roofless(c + Vector2(0.0, r + 1.0), 3.0), "")


static func _img_of(r: Rect2i) -> Vector2:
	return Vector2(ORIGIN) + Vector2(r.get_center()) * GuildZoom.TILE_PX


static func _case_pick(res: Dictionary) -> void:
	GuildBuild.reset()
	var all: Dictionary = GuildHall.specs()
	var bad: Array[String] = []
	for key: Variant in all:
		var k: String = str(key)
		if k == GuildHall.KEY_GROUNDS or k == GuildHall.KEY_HALLS:
			continue
		var r: Rect2i = ((all[key] as Dictionary)["rects"] as Array[Rect2i])[0]
		var got: String = GuildZoom.piece_at(_img_of(r))
		if got != k:
			bad.append("%s picked %s" % [k, got])
	TestFixtures.check(res, "a point inside a piece picks that piece", bad.is_empty() and all.size() > 1, "; ".join(bad))
	var main: Rect2i = ((all[String(GuildBuild.PART_MAIN)] as Dictionary)["rects"] as Array[Rect2i])[0]
	var edge: Vector2 = Vector2(ORIGIN) + Vector2(main.position.x - 0.5, main.get_center().y) * GuildZoom.TILE_PX
	var miss: Vector2 = Vector2(ORIGIN) - Vector2(30.0, 30.0)
	var plaza: Vector2 = _img_of(GuildHall.PLAZA)
	TestFixtures.check(res, "a point just off a piece picks it; far points, the plaza and off-map pick nothing",
		GuildZoom.piece_at(edge) == String(GuildBuild.PART_MAIN) and GuildZoom.piece_at(miss) == ""
		and GuildZoom.piece_at(Vector2(-1.0, -1.0)) == "" and GuildZoom.piece_at(plaza) in ["", "tavern"],
		"edge %s miss %s plaza %s" % [GuildZoom.piece_at(edge), GuildZoom.piece_at(miss), GuildZoom.piece_at(plaza)])


static func _case_camera(res: Dictionary, cam: MapCamera) -> void:
	var c: Vector2 = GuildZoom.centre()
	cam.zoom_cap_hook = GuildZoom.cap_at
	cam.set_target(c)
	cam.settle()
	for _i: int in 8:
		cam.zoom_step(1)
	_steps(cam, 3.0)
	TestFixtures.check(res, "the camera zooms to 3 over the hall", is_equal_approx(cam.zoom(), GuildZoom.CAP_ZOOM),
		"zoom %s" % cam.zoom())
	cam.set_target(c + Vector2(GuildZoom.CAP_RADIUS_PX + 60.0, 0.0))
	cam.step(DT)
	var easing: bool = cam.is_cap_easing()
	_steps(cam, MapCamera.CAP_EASE_S * 0.5 - DT)
	var half: float = cam.zoom()
	_steps(cam, MapCamera.CAP_EASE_S * 0.5 + 2.0 * DT)
	TestFixtures.check(res, "leaving the hall eases the zoom down to ZOOM_MAX over 0.9 s",
		easing and absf(half - 2.5) < 0.05 and cam.zoom() == MapConst.ZOOM_MAX and not cam.is_cap_easing(),
		"easing %s half %s end %s" % [easing, half, cam.zoom()])
	cam.zoom_cap_hook = Callable()
	cam.set_target(c)
	cam.settle()
	for _i: int in 8:
		cam.zoom_step(1)
	TestFixtures.check(res, "without the hook the zoom stops at ZOOM_MAX", cam.zoom_target() == MapConst.ZOOM_MAX,
		str(cam.zoom_target()))


static func _case_node(res: Dictionary, cam: MapCamera) -> void:
	GuildBuild.reset()
	var parent: Node3D = Node3D.new()
	var hall: GuildHall = GuildHall.new()
	hall.name = GuildHall.NODE_NAME
	parent.add_child(hall)
	hall._ready()
	var view: ViewStub = ViewStub.new()
	view.cam = cam
	var zoom: GuildZoom = GuildZoom.new()
	zoom.view = view
	zoom.hall = hall
	parent.add_child(zoom)
	zoom._ready()
	var hovered: Array[String] = []
	var clicked: Array[String] = []
	zoom.piece_hovered.connect(func(k: String) -> void: hovered.append(k))
	zoom.piece_clicked.connect(func(k: String) -> void: clicked.append(k))
	var c: Vector2 = GuildZoom.centre()
	cam.set_target(c)
	cam.settle()
	for _i: int in 8:
		cam.zoom_step(1)
	cam.settle()
	TestFixtures.check(res, "the zoom hooks the cap into the camera", cam.zoom() == GuildZoom.CAP_ZOOM, str(cam.zoom()))
	zoom.step(0.2)
	var early: bool = zoom.fade() > 0.0 and zoom.fade() < GuildZoom.PICK_FADE and view.active_tool() == null
	zoom.step(0.2)
	var mid: bool = zoom.fade() < 1.0 and view.active_tool() == zoom
	zoom.step(0.06)
	var roofs_hidden: bool = true
	var bodies_shown: bool = true
	for child: Node in hall.get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi == null:
			continue
		if mi.has_meta(&"roof"):
			roofs_hidden = roofs_hidden and not mi.visible
		else:
			bodies_shown = bodies_shown and mi.visible
	TestFixtures.check(res, "roofs fade over 0.45 s; the pick takes the tool slot past half and roofs hide at full",
		early and mid and zoom.fade() == 1.0 and hall.roof_fade() == 1.0 and roofs_hidden and bodies_shown,
		"early %s mid %s fade %s hidden %s" % [early, mid, zoom.fade(), roofs_hidden])
	var main: Rect2i = (GuildHall.specs()[String(GuildBuild.PART_MAIN)]["rects"] as Array[Rect2i])[0]
	zoom.hover(_img_of(main))
	zoom.click(_img_of(main))
	TestFixtures.check(res, "hover and click name the piece and tint it",
		hovered == [String(GuildBuild.PART_MAIN)] and clicked == [String(GuildBuild.PART_MAIN)]
		and hall.lit() == GuildBuild.PART_MAIN, "hovered %s clicked %s lit %s" % [hovered, clicked, hall.lit()])
	var other: Object = RefCounted.new()
	cam.set_target(c + Vector2(GuildZoom.ROOF_RADIUS_PX + 40.0, 0.0))
	cam.settle()
	zoom.step(0.45)
	TestFixtures.check(res, "leaving the hall brings the roofs back and frees the tool slot and the tint",
		zoom.fade() == 0.0 and view.active_tool() == null and hall.lit() == &"" and hovered.back() == ""
		and hall.get_node("main_roof").visible, "fade %s tool %s lit %s" % [zoom.fade(), view.active_tool(), hall.lit()])
	view.set_tool(other)
	cam.set_target(c)
	cam.settle()
	zoom.step(0.45)
	TestFixtures.check(res, "the pick leaves a tool set by another owner in place", view.active_tool() == other, "")
	view.set_tool(null)
	zoom._exit_tree()
	hall._exit_tree()
	TestFixtures.check(res, "leaving the tree removes the camera hook", not cam.zoom_cap_hook.is_valid(), "")
	parent.free()
	view.free()


#A drawn hall brings its zoom, and the live camera then caps at 3 over the placed hall.
static func _case_live(res: Dictionary, view: MapView) -> void:
	var parent: Node = view.camera().get_parent()
	var zoom: GuildZoom = parent.get_node_or_null(GuildZoom.NODE_NAME) as GuildZoom
	var drawn: bool = parent.get_node_or_null(GuildHall.NODE_NAME) != null
	var c: Vector2 = GuildZoom.centre()
	var cap: float = view.camera().zoom_cap(c) if zoom != null and c != Vector2.INF else GuildZoom.CAP_ZOOM
	TestFixtures.check(res, "the live map has the guild zoom beside a drawn hall, capping at 3 over it",
		(zoom != null) == drawn and cap == GuildZoom.CAP_ZOOM, "zoom %s drawn %s cap %s" % [zoom != null, drawn, cap])
