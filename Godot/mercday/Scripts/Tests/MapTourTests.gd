extends RefCounted

#Map tour camera, label switch, nation rects and signals, the nation popup, the tour caption and the map hints.

const POPUP_SCENE: String = "res://Scenes/GUI/Onboarding/NationPopup.tscn"
const CAPTION_SCENE: String = "res://Scenes/GUI/Onboarding/TourCaption.tscn"
const HINTS_SCENE: String = "res://Scenes/GUI/Onboarding/MapHints.tscn"
const LABELS_SCENE: String = "res://Scenes/Map/MapLabels.tscn"
const DT: float = 0.05
const STEP_CAP: int = 1000


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_check_rects(res)
	_check_bounds(res, host)
	_check_frame(res, host)
	_check_sweep(res, host)
	await _check_view(res, host)
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(root)
	await _check_caption(res, root)
	_check_hints(res, root)
	await _check_popup(res, root)
	_check_popup_flags(res, root)
	root.queue_free()
	return TestFixtures.summarize(res, "MAP TOUR")


static func _rig(host: Node) -> MapCamera:
	var vp: SubViewport = SubViewport.new()
	vp.size = MapConst.RENDER_SIZE
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam: MapCamera = MapCamera.new()
	vp.add_child(cam)
	host.add_child(vp)
	cam.set_process(false)
	var w: int = ceili(float(MapConst.IMG_W) / MapConst.GRID) + 1
	var h: int = ceili(float(MapConst.IMG_H) / MapConst.GRID) + 1
	var field: Image = Image.create_empty(w, h, false, Image.FORMAT_RF)
	field.fill(Color(0.3, 0.0, 0.0))
	cam.field = field
	cam.set_target(Vector2(MapConst.PLAY_RECT.get_center()))
	cam.settle()
	cam.set_process(false)
	return cam


static func _drop(cam: MapCamera) -> void:
	cam.get_parent().queue_free()


static func _check_rects(res: Dictionary) -> void:
	var cyf: int = GuildSites.nation_id("Cyfrolaef")
	if not MapData.has_bake() or cyf <= 0:
		TestFixtures.skip(res, "nation rects", "needs the terrain bake and map-nations.json")
		return
	var t0: int = Time.get_ticks_usec()
	var r: Rect2 = MapNations.rect_of(cyf)
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var known: Vector2 = Vector2(1482.0, 1569.0)
	TestFixtures.check(res, "rect_of Cyfrolaef holds a known Cyfrolaef cell",
		r.has_area() and MapData.nation_at_img(known) == cyf and r.has_point(known),
		"%s %s first call %.1f ms" % [r, known, ms])
	TestFixtures.check(res, "rect_of Cyfrolaef has a Cyfrolaef block on each of its four edges", _edges_tight(r, cyf), str(r))
	TestFixtures.check(res, "rect_of is cached and an id with no cells returns Rect2()",
		MapNations.rect_of(cyf) == r and MapNations.rect_of(MapNations.COUNT + 5) == Rect2(), "")


static func _edges_tight(r: Rect2, id: int) -> bool:
	var img: Image = MapData.block_nation()
	var b0: Vector2i = Vector2i(r.position / float(MapConst.BLOCK_PX))
	var b1: Vector2i = Vector2i(r.end / float(MapConst.BLOCK_PX)) - Vector2i.ONE
	var hits: Array[bool] = [false, false, false, false]
	for y: int in range(b0.y, b1.y + 1):
		for x: int in range(b0.x, b1.x + 1):
			if img.get_pixel(x, y).r8 != id:
				continue
			hits[0] = hits[0] or x == b0.x
			hits[1] = hits[1] or x == b1.x
			hits[2] = hits[2] or y == b0.y
			hits[3] = hits[3] or y == b1.y
	return not hits.has(false)


static func _check_bounds(res: Dictionary, host: Node) -> void:
	var cam: MapCamera = _rig(host)
	var box: Rect2i = Rect2i(2000, 1200, 400, 300)
	cam.set_bounds(box)
	cam.settle()
	cam.set_target(Vector2(100.0, 100.0))
	var t: Vector2 = cam.target()
	cam.pan_by(Vector2(5000.0, 5000.0))
	var dragged: Vector2 = cam.target()
	cam.zoom_toward(1, Vector2(4000.0, 2500.0))
	cam.settle()
	var aimed: Vector2 = cam.target()
	var inside: Rect2 = Rect2(box)
	TestFixtures.check(res, "set_bounds clamps set_target, drag pans and the wheel aim to the rect",
		t == Vector2(box.position) and dragged == Vector2(box.end - Vector2i.ONE) and inside.has_point(aimed),
		"%s %s %s" % [t, dragged, aimed])
	cam.set_bounds(Rect2i())
	cam.set_target(Vector2(-50.0, -50.0))
	TestFixtures.check(res, "set_bounds with an empty rect restores PLAY_RECT",
		cam.target() == MapCamera.clamp_img(Vector2(-50.0, -50.0)), str(cam.target()))
	_drop(cam)


static func _check_frame(res: Dictionary, host: Node) -> void:
	var cam: MapCamera = _rig(host)
	var rect: Rect2 = Rect2(2600.0, 1300.0, 500.0, 300.0)
	cam.frame_rect(rect)
	cam.settle()
	var z: float = cam.zoom()
	TestFixtures.check(res, "frame_rect ends with the rect inside the view, zoom inside ZOOM_MIN and the cap",
		cam.view_rect_img().encloses(rect) and z >= MapConst.ZOOM_MIN and z <= cam.zoom_cap(cam.target()) + 0.001,
		"%s %.2f" % [cam.view_rect_img(), z])
	cam.set_target(Vector2(2850.0, 2400.0))
	cam.settle()
	cam.frame_rect(rect)
	cam.settle()
	TestFixtures.check(res, "frame_rect from a target outside the rect ends with the rect inside the view",
		cam.view_rect_img().encloses(rect), "%s %.2f" % [cam.view_rect_img(), cam.zoom()])
	TestFixtures.check(res, "frame_rect from a target outside the rect fits the zoom it fits from the rig start",
		absf(cam.zoom() - z) <= MapCamera.FIT_STEP, "%.2f %.2f" % [cam.zoom(), z])
	cam.set_target(Vector2(rect.get_center().x, float(MapConst.PLAY_RECT.position.y)))
	cam.settle()
	for _i: int in 4:
		cam.step(DT)
	cam.frame_rect(rect)
	cam.step(DT)
	var n: int = 1
	while cam.is_moving() and n < STEP_CAP:
		cam.step(DT)
		n += 1
	TestFixtures.check(res, "frame_rect after steps at the north edge rests with the rect inside the view at the same zoom",
		not cam.is_moving() and cam.view_rect_img().encloses(rect) and absf(cam.zoom() - z) <= MapCamera.FIT_STEP,
		"%s %.2f %.2f %d steps" % [cam.view_rect_img(), cam.zoom(), z, n])
	cam.fly_to(Vector2(2000.0, 1500.0), 2.0)
	var secs: float = _fly_time(cam)
	TestFixtures.check(res, "fly_to with seconds takes that time", absf(secs - 2.0) <= DT * 1.5, "%.2f s" % secs)
	cam.fly_to(Vector2(2600.0, 1500.0))
	var want: float = MapCamera.fly_seconds(600.0)
	secs = _fly_time(cam)
	TestFixtures.check(res, "fly_to without seconds takes fly_seconds", absf(secs - want) <= DT * 1.5,
		"%.2f of %.2f s" % [secs, want])
	_drop(cam)


static func _fly_time(cam: MapCamera) -> float:
	var n: int = 0
	while cam.is_flying() and n < STEP_CAP:
		cam.step(DT)
		n += 1
	return float(n) * DT


static func _check_sweep(res: Dictionary, host: Node) -> void:
	var cam: MapCamera = _rig(host)
	var rect: Rect2 = Rect2(1400.0, 1200.0, 2400.0, 400.0)
	var done := TestFixtures.count_signal(cam.sweep_finished)
	cam.sweep_rect(rect)
	var want: float = clampf(MapConst.SWEEP_ZOOM, MapConst.ZOOM_MIN, cam.zoom_cap(rect.get_center()))
	var z0: float = cam.zoom_target()
	var ends: Array[float] = []
	var holds: Array[float] = []
	var legs: Array[float] = []
	var leg: float = 0.0
	var hold: float = 0.0
	var n: int = 0
	while cam.is_sweeping() and n < STEP_CAP:
		var flying: bool = cam.is_flying()
		cam.step(DT)
		n += 1
		if flying:
			leg += DT
			if not cam.is_flying():
				ends.append(cam.target().x)
				legs.append(leg)
				leg = 0.0
		else:
			hold += DT
			if cam.is_flying():
				holds.append(hold)
				hold = 0.0
	var order: bool = ends.size() == 3 and ends[0] < ends[1] and is_equal_approx(ends[0], ends[2])
	TestFixtures.check(res, "sweep legs run left, right, left at the rect centre row",
		order and is_equal_approx(cam.target().y, rect.get_center().y), "%s y %.1f" % [ends, cam.target().y])
	var leg_ok: bool = legs.size() == 3
	for s: float in legs:
		leg_ok = leg_ok and absf(s - MapConst.SWEEP_LEG_S) <= DT * 1.5
	TestFixtures.check(res, "each sweep leg takes SWEEP_LEG_S", leg_ok, str(legs))
	var hold_ok: bool = holds.size() == 2
	for s: float in holds:
		hold_ok = hold_ok and absf(s - MapConst.SWEEP_HOLD_S) <= DT * 1.5
	TestFixtures.check(res, "a hold of SWEEP_HOLD_S follows the first two legs", hold_ok, str(holds))
	TestFixtures.check(res, "sweep_finished sends once and the zoom target is SWEEP_ZOOM under the cap",
		done.count == 1 and absf(z0 - want) <= 0.001, "%d %.2f %.2f" % [done.count, z0, want])
	done.count = 0
	cam.sweep_rect(rect)
	_steps(cam, 10)
	cam.stop_sweep()
	_steps(cam, 200)
	var stopped: bool = not cam.is_sweeping() and done.count == 0
	cam.sweep_rect(rect)
	_steps(cam, 10)
	cam.fly_to(Vector2(2000.0, 1500.0))
	_steps(cam, 200)
	TestFixtures.check(res, "stop_sweep and a public fly_to cancel the sweep with no signal",
		stopped and not cam.is_sweeping() and done.count == 0, str(done.count))
	cam.sweep_rect(rect)
	_steps(cam, 10)
	var aimed: bool = cam.zoom_toward(-1, rect.get_center())
	var cut: bool = not cam.is_sweeping()
	_steps(cam, 400)
	TestFixtures.check(res, "a wheel aim mid-leg cancels the sweep with no signal",
		aimed and cut and not cam.is_sweeping() and done.count == 0, "%s %s %d" % [aimed, cut, done.count])
	_drop(cam)


static func _steps(cam: MapCamera, n: int) -> void:
	for _i: int in n:
		cam.step(DT)


static func _check_view(res: Dictionary, host: Node) -> void:
	if not MapData.has_bake() or not ResourceLoader.exists(LABELS_SCENE):
		TestFixtures.skip(res, "label switch and nation signals", "needs the terrain bake and the MapLabels scene")
		return
	var view: MapView = MapTestFixtures.make_view(host)
	var labels: MapLabels = (load(LABELS_SCENE) as PackedScene).instantiate() as MapLabels
	labels.map_view_path = NodePath("../" + String(view.name))
	view.get_parent().add_child(labels)
	await TestFixtures.frames(host, 3)
	var kinds: Array[int] = []
	view.hovered.connect(func(kind: int, _id: int) -> void: kinds.append(kind))
	var places: Array[int] = [MapGroupState.Kind.SETTLEMENT, MapGroupState.Kind.TEMPLE, MapGroupState.Kind.POI]
	var place: Vector2 = _find_place(view, places)
	view.set_labels_shown(false)
	var hidden: bool = not labels.visible and not view.labels_shown() and bool(labels.call(&"_blocked"))
	TestFixtures.check(res, "set_labels_shown off hides and blocks the labels", hidden, "")
	view.set_labels_shown(true)
	TestFixtures.check(res, "set_labels_shown on restores the labels",
		labels.visible and view.labels_shown() and not bool(labels.call(&"_blocked")), "")
	if place.x < 0.0:
		TestFixtures.skip(res, "city hover gate", "no settlement, temple or point of interest under the test view")
	else:
		view.set_labels_shown(false)
		kinds.clear()
		view.call(&"_hover_at", place)
		var gated: bool = not kinds.is_empty() and kinds[-1] == MapGroupState.Kind.NATION
		view.set_labels_shown(true)
		kinds.clear()
		view.call(&"_hover_at", place)
		var back: bool = not kinds.is_empty() and kinds[-1] in places
		TestFixtures.check(res, "city hover falls to the nation while labels are off and returns when on",
			gated and back, "%s %s" % [place, kinds])
	var at: Vector2 = _find_nation(view)
	var nation: int = MapData.nation_at_img(view.picker().band_to_img(at)) if at.x >= 0.0 else 0
	if nation <= 0:
		TestFixtures.skip(res, "nation signals", "no nation ground under the test view")
	else:
		var hovers := TestFixtures.count_signal(view.nation_hovered)
		var presses := TestFixtures.count_signal(view.nation_pressed)
		view.call(&"_hover_at", at)
		view.call(&"_click_at", at)
		var silent: bool = hovers.count == 0 and presses.count == 0
		var got: Array[int] = []
		view.nation_pressed.connect(func(n: int) -> void: got.append(n))
		view.nation_pick = true
		view.call(&"_hover_at", at)
		view.call(&"_hover_at", at)
		view.call(&"_click_at", at)
		TestFixtures.check(res, "nation signals stay silent while nation_pick is off and send the nation once while on",
			silent and hovers.count == 1 and got == [nation], "%d %d %s" % [hovers.count, nation, got])
		var left: Array[int] = []
		view.nation_hovered.connect(func(n: int, _p: Vector2) -> void: left.append(n))
		view.notification(Control.NOTIFICATION_MOUSE_EXIT)
		TestFixtures.check(res, "mouse exit with nation_pick on sends one more nation_hovered with nation 0",
			hovers.count == 2 and left == [0], "%d %s" % [hovers.count, left])
		var point: Vector2 = view.get_global_rect().position + at
		got.clear()
		view.set_locked(true, false)
		var hold: Array = [view.is_locked(), view.is_covered()]
		await EventShieldTests.press_at(host, point)
		hold.append(got.duplicate())
		view.set_locked(false)
		await EventShieldTests.press_at(host, point)
		TestFixtures.check(res, "a hold without cover takes the clicks and leaves the map shown; released, a click picks",
			hold == [true, false, []] and got == [nation], "%s %s" % [hold, got])
		view.mark_nation(nation)
		var lit: Vector2i = view.highlight().hovered()
		view.mark_nation(0)
		TestFixtures.check(res, "mark_nation lights the nation and mark_nation(0) clears it",
			lit == Vector2i(MapGroupState.Kind.NATION, nation) and view.highlight().hovered() == Vector2i.ZERO,
			"%s %s" % [lit, view.highlight().hovered()])
		view.nation_pick = false
	await _check_title_pick(res, host, view, labels)
	await _check_caption_cover(res, host, labels)
	await _check_tour_overlap(res, host, view, labels)
	labels.queue_free()
	view.queue_free()
	await host.get_tree().process_frame


#At every tour stop no part (text rect, plus badge of a pinned tier) of a shown label meets a part of another, except
#a POI with a region name, a capital or city pin with a nation title and the guild label with a nation title.
static func _check_tour_overlap(res: Dictionary, host: Node, view: MapView, labels: MapLabels) -> void:
	labels.nations_only = false
	var cam: MapCamera = view.camera()
	var data: MapLabelSet = labels.label_set()
	var pairs: PackedStringArray = PackedStringArray()
	var pinned: PackedInt32Array = PackedInt32Array()
	for id: int in OnboardingFx.TOUR:
		cam.frame_rect(MapNations.rect_of(id))
		cam.settle()
		await host.get_tree().process_frame
		labels.refresh()
		var shown: PackedInt32Array = labels.visible_records()
		var count: int = 0
		for i: int in shown:
			count += 1 if MapLabelStyle.is_pinned(data.tiers[i]) else 0
		pinned.append(count)
		for a: int in shown.size():
			for b: int in range(a + 1, shown.size()):
				if _clash(labels, data, shown[a], shown[b]):
					pairs.append("stop %d: %s / %s" % [id, data.texts[shown[a]], data.texts[shown[b]]])
	var total: int = 0
	for n: int in pinned:
		total += n
	TestFixtures.check(res, "no shown label or pin meets another at any tour stop", pairs.is_empty() and total > 0,
		"pairs %s pinned per stop %s view %s labels %s" % [pairs, pinned, view.size, labels.size])


static func _clash(labels: MapLabels, data: MapLabelSet, a: int, b: int) -> bool:
	var t: Dictionary = MapLabelSet.Tier
	var ta: int = data.tiers[a]
	var tb: int = data.tiers[b]
	if (ta == t.POI and tb == t.REGION) or (ta == t.REGION and tb == t.POI):
		return false
	if (ta == t.NATION and data.categories[b] == MapLabelStyle.GUILD_CATEGORY) \
			or (tb == t.NATION and data.categories[a] == MapLabelStyle.GUILD_CATEGORY):
		return false
	var pa: Array[Rect2] = MapLabelTests._parts(labels, data, a)
	var pb: Array[Rect2] = MapLabelTests._parts(labels, data, b)
	for i: int in pa.size():
		for k: int in pb.size():
			var settled_pin: bool = (i == 1 and tb == t.NATION and (ta == t.CAPITAL or ta == t.CITY)) \
				or (k == 1 and ta == t.NATION and (tb == t.CAPITAL or tb == t.CITY))
			if not settled_pin and pa[i].intersects(pb[k]):
				return true
	return false


#With nation titles only, the overlay shows nation records alone, and a real click on a title during the pick sends that
#nation and leaves the camera where it is.
static func _check_title_pick(res: Dictionary, host: Node, view: MapView, labels: MapLabels) -> void:
	labels.nations_only = true
	if view.camera() != null:
		view.camera().settle()
	await TestFixtures.frames(host, 3)
	var nations: PackedInt32Array = (labels.get(&"_by_tier") as Array)[MapLabelSet.Tier.NATION]
	var shown: PackedInt32Array = labels.visible_records()
	var others: Array = Array(shown).filter(func(i: int) -> bool: return not nations.has(i))
	TestFixtures.check(res, "nations_only shows nation titles alone", labels.visible and not shown.is_empty()
		and others.is_empty(), "shown %d others %d" % [shown.size(), others.size()])
	if shown.is_empty():
		labels.nations_only = false
		return
	var rec: int = shown[0]
	var want: int = view.call(&"_pick_record", rec).y
	var got: Array[int] = []
	var hook: Callable = func(n: int) -> void: got.append(n)
	view.nation_pressed.connect(hook)
	view.nation_pick = true
	var cam: MapCamera = view.camera()
	var before: Vector2 = cam.target() if cam != null else Vector2.ZERO
	var point: Vector2 = labels.get_global_transform() * labels.text_rect(rec).get_center()
	await EventShieldTests.press_at(host, point)
	await TestFixtures.frames(host, 2)
	var still: bool = cam == null or cam.target().is_equal_approx(before)
	TestFixtures.check(res, "a click on a nation title during the pick sends that nation and the camera stays",
		want > 0 and got == [want] and still, "want %d got %s camera %s to %s" % [want, got, before,
		cam.target() if cam != null else Vector2.ZERO])
	view.nation_pressed.disconnect(hook)
	view.nation_pick = false
	labels.nations_only = false


#A band px whose pick has one of kinds; (-1, -1) when the coarse scan finds none.
static func _find_place(view: MapView, kinds: Array[int]) -> Vector2:
	for y: int in range(8, int(view.size.y), 12):
		for x: int in range(8, int(view.size.x), 12):
			var hit: Vector3i = view.call(&"_pick", Vector2(x, y))
			if hit.y != 0 and hit.x in kinds:
				return Vector2(x, y)
	return Vector2(-1.0, -1.0)


static func _find_nation(view: MapView) -> Vector2:
	for y: int in range(8, int(view.size.y), 16):
		for x: int in range(8, int(view.size.x), 16):
			if MapData.nation_at_img(view.picker().band_to_img(Vector2(x, y))) > 0:
				return Vector2(x, y)
	return Vector2(-1.0, -1.0)


static func _check_popup(res: Dictionary, root: Control) -> void:
	var popup: NationPopup = (load(POPUP_SCENE) as PackedScene).instantiate() as NationPopup
	root.add_child(popup)
	var stars: Stars = popup.get_node(popup.stars_path) as Stars
	var confirm: Button = popup.confirm_button()
	var desc: Label = popup.get_node(popup.desc_path) as Label
	var stars_bad: Array[String] = []
	var confirm_bad: Array[String] = []
	var desc_bad: Array[String] = []
	for n: int in range(1, MapNations.COUNT + 1):
		popup.open_for(n, Vector2(40.0, 200.0))
		if not is_equal_approx(float(stars.value), float(GuildSites.difficulty(n))):
			stars_bad.append(MapNations.name_of(n))
		if confirm.visible != GuildSites.is_legal(n):
			confirm_bad.append(MapNations.name_of(n))
		if desc.visible and (desc.text == "" or desc.text.begins_with("{")):
			desc_bad.append(MapNations.name_of(n))
		popup.close()
	TestFixtures.check(res, "popup Stars value equals GuildSites.difficulty for every nation", stars_bad.is_empty(),
		str(stars_bad))
	TestFixtures.check(res, "popup shows Confirm exactly on the legal nations", confirm_bad.is_empty(),
		str(confirm_bad))
	TestFixtures.check(res, "a placeholder or empty description is hidden",
		desc_bad.is_empty() and NationPopup.description("{nat_desc}") == "" and NationPopup.description(" Hills ")
		== "Hills", str(desc_bad))
	var kind: StringName = (confirm as BevelButton).kind if confirm is BevelButton else &""
	TestFixtures.check(res, "the Confirm button reads Confirm in the go colours of a confirm button",
		confirm.text == "Confirm" and kind == &"go", "%s %s" % [confirm.text, kind])
	var cyf: int = GuildSites.nation_id("Cyfrolaef")
	popup.open_for(cyf, Vector2(40.0, 200.0))
	var nobuild: Label = popup.get_node(popup.nobuild_path) as Label
	TestFixtures.check(res, "Cyfrolaef shows the cannot-build line and no Confirm",
		not confirm.visible and nobuild.visible and nobuild.text == EventBook.text(&"sys_nobuild"), nobuild.text)
	popup.close()
	var legal: int = GuildSites.legal_ids()[0]
	popup.open_for(legal, Vector2(40.0, 200.0))
	await TestFixtures.frames(root, 2)
	var mid: float = popup.get_global_rect().get_center().x
	var stars_off: float = absf(stars.get_global_rect().get_center().x - mid)
	var confirm_off: float = absf(confirm.get_global_rect().get_center().x - mid)
	TestFixtures.check(res, "stars and Confirm sit centred in the card", stars_off <= 1.0 and confirm_off <= 1.0,
		"%.1f %.1f" % [stars_off, confirm_off])
	popup.close()
	var view: Vector2 = root.get_viewport_rect().size
	popup.open_for(legal, view - Vector2(4.0, 4.0))
	await root.get_tree().process_frame
	var band: Rect2 = GuildHallPopup.band_of(popup)
	var box: Rect2 = popup.get_global_rect()
	TestFixtures.check(res, "popup opened near a screen edge ends inside the GuildHallPopup band",
		box.size.y < 600.0 and band.grow(0.5).encloses(box), "%s in %s" % [box, band])
	popup.close()
	var got: Array[int] = []
	popup.picked.connect(func(n: int) -> void: got.append(n))
	popup.open_for(legal, Vector2(40.0, 200.0))
	await TestFixtures.frames(root, 2)
	await EventShieldTests.press_at(root, confirm.get_global_rect().get_center())
	TestFixtures.check(res, "a Confirm click fires picked once with the nation and the popup closes",
		got == [legal] and not popup.is_open(), str(got))
	popup.open_for(legal, Vector2(40.0, 200.0))
	TestFixtures.push_cancel(root)
	await root.get_tree().process_frame
	var esc_closed: bool = not popup.is_open()
	popup.close()
	popup.open_for(legal, Vector2(40.0, 200.0))
	await TestFixtures.frames(root, 2)
	await EventShieldTests.press_at(root, popup.get_global_rect().end + Vector2(30.0, 30.0))
	var out_closed: bool = not popup.is_open()
	popup.close()
	TestFixtures.check(res, "Esc and a left press outside close the popup",
		esc_closed and out_closed and got.size() == 1, "%s %s" % [esc_closed, out_closed])
	popup.queue_free()
	for scale: int in [1, 3]:
		await _check_popup_window(res, root, scale)
	var order: Array[int] = OnboardingFx.TOUR
	TestFixtures.check(res, "NationCycle steps the tour order both ways, wraps, and starts an unknown nation at an end",
		NationCycle.next_of(order[0], 1) == order[1] and NationCycle.next_of(order[0], -1) == order.back()
		and NationCycle.next_of(order.back(), 1) == order[0] and NationCycle.next_of(-5, 1) == order[0]
		and NationCycle.next_of(-5, -1) == order.back(), str(order))


#The card in a view stretched scale window pixels per canvas pixel: real clicks on Next and Confirm at window pixels.
static func _check_popup_window(res: Dictionary, root: Control, scale: int) -> void:
	var size: Vector2i = EventShieldTests.VIEW_SIZE
	var view: SubViewport = EventShieldTests._view(root)
	view.size = size * scale
	view.size_2d_override = size
	view.size_2d_override_stretch = true
	var popup: NationPopup = (load(POPUP_SCENE) as PackedScene).instantiate() as NationPopup
	view.add_child(popup)
	await TestFixtures.frames(root, 2)
	var legal: int = GuildSites.legal_ids()[0]
	var steps: Array[int] = []
	var got: Array[int] = []
	popup.step_requested.connect(func(dir: int) -> void: steps.append(dir))
	popup.picked.connect(func(n: int) -> void: got.append(n))
	popup.set_cycling(true)
	popup.open_for(legal, Vector2(40.0, 60.0))
	await TestFixtures.frames(root, 2)
	EventShieldTests._send_window(view, popup.step_button(1).get_global_rect().get_center() * scale)
	EventShieldTests._send_window(view, popup.step_button(-1).get_global_rect().get_center() * scale)
	await TestFixtures.frames(root, 2)
	EventShieldTests._send_window(view, popup.confirm_button().get_global_rect().get_center() * scale)
	await TestFixtures.frames(root, 2)
	TestFixtures.check(res, "at scale %d window clicks on Next, Prev and Confirm step and pick the nation" % scale,
		steps == [1, -1] and got == [legal] and not popup.is_open(), "%s %s" % [steps, got])
	popup.set_cycling(true)
	popup.open_for(GuildSites.nation_id("Zukei"), Vector2(40.0, 60.0))
	await TestFixtures.frames(root, 2)
	var card: Rect2 = popup.get_global_rect()
	var inner: Rect2 = (popup.get_node(popup.name_path).get_parent().get_parent() as Control).get_global_rect()
	var pads: Array[float] = [inner.position.x - card.position.x, inner.position.y - card.position.y,
		card.end.x - inner.end.x, card.end.y - inner.end.y]
	var squares: Array[Vector2] = []
	var gaps: Array[float] = []
	for line: Node in popup.get_node(popup.groups_path).get_children():
		if line is HFlowContainer and line.get_child_count() > 0:
			var row: Rect2 = (line as Control).get_global_rect()
			var first: Rect2 = (line.get_child(0) as Control).get_global_rect()
			var last: Rect2 = (line.get_child(line.get_child_count() - 1) as Control).get_global_rect()
			gaps.append(absf((first.position.x - row.position.x) - (row.end.x - last.end.x)))
			for box: Node in line.get_children():
				if box is PanelContainer:
					squares.append((box as Control).size)
	var square: bool = not squares.is_empty() and squares.all(func(s: Vector2) -> bool:
		return is_equal_approx(s.x, s.y) and s.x >= NationPopup.SQUARE_SIDE)
	var centred: bool = not gaps.is_empty() and gaps.all(func(g: float) -> bool: return g <= 1.0)
	TestFixtures.check(res,
		"at scale %d the Zukei card keeps its content off the frame and its flag boxes square and centred" % scale,
		square and centred and pads.all(func(p: float) -> bool: return p >= NationPopup.CONTENT_PAD),
		"pads %s boxes %s side gaps %s" % [pads, squares, gaps])
	popup.close()
	view.queue_free()


#The groups a nation row should draw, banned first: [caption, [[icon id or "text", tooltip], ...]].
static func _flag_groups(nation: int) -> Array[Array]:
	var cell: String = String(EventBook.data(StringName(NationPopup.ROW_PREFIX + str(nation))).get("flags", ""))
	var by_kind: Dictionary = {}
	for token: String in cell.split(",", false):
		var pair: PackedStringArray = token.strip_edges().split(":", true, 1)
		if pair.size() == 2 and NationPopup.GROUP_WORDS.has(pair[0]):
			var id: String = NationPopup.flag_icon(pair[1])
			if not by_kind.has(pair[0]):
				by_kind[pair[0]] = []
			(by_kind[pair[0]] as Array).append([id if id != "" else "text", NationPopup.flag_tip(pair[1])])
	var out: Array[Array] = []
	for kind: String in NationPopup.GROUP_ORDER:
		if by_kind.has(kind):
			out.append([String(NationPopup.GROUP_WORDS[kind]), by_kind[kind]])
	return out


static func _drawn_groups(popup: NationPopup, nation: int) -> Array[Array]:
	var groups: VBoxContainer = popup.get_node(popup.groups_path) as VBoxContainer
	popup.open_for(nation, Vector2(40.0, 200.0))
	var out: Array[Array] = []
	var kids: Array[Node] = groups.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	for i: int in range(0, kids.size() - 1, 2):
		var head: SectionHead = kids[i] as SectionHead
		var line: HFlowContainer = kids[i + 1] as HFlowContainer
		var boxes: Array = []
		for box: Node in line.get_children():
			var icon: IconRect = box.get_child(0).get_child(0) as IconRect
			var shown: bool = icon != null and icon.source() != null
			boxes.append([icon.icon_id if shown else "text", (box as Control).tooltip_text])
		out.append([head.caption if head != null else "", boxes])
	popup.close()
	return out


static func _check_popup_flags(res: Dictionary, root: Control) -> void:
	var mapped: Array[String] = [NationPopup.flag_icon("tech"), NationPopup.flag_icon("train"),
		NationPopup.flag_icon("man"), NationPopup.flag_icon("woman"), NationPopup.flag_icon("ear"),
		NationPopup.flag_icon("no_such_token")]
	TestFixtures.check(res, "flag tokens map to the tech, train, man, woman and ear ids and an unknown token to none",
		mapped == ["promo_methods", "g_station", "man", "woman", "ear", ""], str(mapped))
	var popup: NationPopup = (load(POPUP_SCENE) as PackedScene).instantiate() as NationPopup
	root.add_child(popup)
	var bad: Array[String] = []
	var drawn: int = 0
	for n: int in range(1, MapNations.COUNT + 1):
		var want: Array[Array] = _flag_groups(n)
		var got: Array[Array] = _drawn_groups(popup, n)
		drawn += got.size()
		if got != want:
			bad.append("%s %s vs %s" % [MapNations.name_of(n), got, want])
	TestFixtures.check(res, "every nation row draws Banned then Allowed groups of boxed atlas icons with tooltips",
		bad.is_empty() and drawn > 0, str(bad))
	var named: Dictionary = {"Kathaya": [["Allowed", ["promo_methods"]]], "Buern": [["Banned", ["promo_methods"]]],
		"Aldurstein": [["Banned", ["man"]]], "Zukei": [["Banned", ["g_station", "ear"]]]}
	var named_bad: Array[String] = []
	for short_name: String in named:
		var lines: Array = []
		for group: Array in _drawn_groups(popup, GuildSites.nation_id(short_name)):
			lines.append([group[0], (group[1] as Array).map(func(b: Array) -> String: return String(b[0]))])
		if lines != named[short_name]:
			named_bad.append("%s %s" % [short_name, lines])
	TestFixtures.check(res, "Kathaya allows tech; Buern bans tech; Aldurstein bans man; Zukei bans train and ear",
		named_bad.is_empty(), str(named_bad))
	popup.queue_free()


static func _check_caption(res: Dictionary, root: Control) -> void:
	var caption: TourCaption = (load(CAPTION_SCENE) as PackedScene).instantiate() as TourCaption
	root.add_child(caption)
	caption.set_nation(GuildSites.legal_ids()[0], 3, 10)
	await root.get_tree().process_frame
	TestFixtures.check(res, "caption reads Nation 3 of 10 for index 3", caption.line() == "Nation 3 of 10", caption.line())
	await root.get_tree().process_frame
	var back: Rect2 = caption.drawn_backing()
	var text: Rect2 = caption.text_rect()
	TestFixtures.check(res, "the caption draws a dark backing around both text lines",
		text.has_area() and back.encloses(text) and back != text, "drawn %s text %s" % [back, text])
	var name_label: Label = caption.get_node(caption.name_path) as Label
	var floor_lum: float = TourCaption.BACK_COLOR.get_luminance() + 0.4
	var dim: Array[String] = []
	for nation: int in GuildSites.legal_ids():
		caption.set_nation(nation, 1, 10)
		var lum: float = name_label.get_theme_color(&"font_color").get_luminance()
		if lum < floor_lum:
			dim.append("%s %.2f" % [MapNations.name_of(nation), lum])
	TestFixtures.check(res, "every toured nation name is painted light enough to read on the caption backing",
		dim.is_empty(), "floor %.2f dim %s" % [floor_lum, dim])
	caption.queue_free()


#A shown caption hides the nation titles under its text, also when the labels show after it, outlines its text,
#and hiding it clears the cover. The rects are canvas units, which content scale 3 at 3840x2160 maps to 1280x720.
static func _check_caption_cover(res: Dictionary, host: Node, labels: MapLabels) -> void:
	labels.nations_only = true
	await TestFixtures.frames(host, 3)
	var shown: PackedInt32Array = labels.visible_records()
	if shown.is_empty():
		TestFixtures.skip(res, "the caption hides the titles under its text", "no nation title is shown")
		labels.nations_only = false
		return
	var under: Rect2 = labels.shown_rects()[0]
	var caption: TourCaption = (load(CAPTION_SCENE) as PackedScene).instantiate() as TourCaption
	host.add_child(caption)
	caption.anchor_right = 0.0
	caption.offset_left = under.get_center().x - 150.0
	caption.offset_right = under.get_center().x + 150.0
	caption.offset_top = under.position.y
	caption.offset_bottom = under.position.y + 54.0
	caption.set_nation(GuildSites.nation_id("Zukei"), 2, 10)
	await TestFixtures.frames(host, 3)
	var lit: Array[int] = _lit_under(labels, caption.text_rect())
	TestFixtures.check(res, "the caption hides every nation title under its text", lit[0] > 0 and lit.size() == 1,
		"met %d drawn %s" % [lit[0], lit.slice(1)])
	var name: Label = caption.get_node(caption.name_path) as Label
	var ink: Color = name.get_theme_color(&"font_outline_color")
	TestFixtures.check(res, "the caption name has a dark outline", name.get_theme_constant(&"outline_size") > 0
		and ink.a > 0.9 and ink.get_luminance() < 0.2, "size %d ink %s" % [name.get_theme_constant(&"outline_size"), ink])
	caption.hide()
	labels.hide()
	await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "a hidden caption clears its cover", not labels.faded(shown[0]), "")
	caption.set_nation(GuildSites.nation_id("Zukei"), 3, 10)
	await TestFixtures.frames(host, 2)
	labels.show()
	await TestFixtures.frames(host, 3)
	lit = _lit_under(labels, caption.text_rect())
	TestFixtures.check(res, "labels shown after the caption are hidden under its text", lit[0] > 0 and lit.size() == 1,
		"met %d drawn %s" % [lit[0], lit.slice(1)])
	caption.hide()
	caption.queue_free()
	labels.nations_only = false
	await TestFixtures.frames(host, 1)


#The count of shown labels under text, then each of them whose pooled Label still draws above alpha 0.
static func _lit_under(labels: MapLabels, text: Rect2) -> Array[int]:
	var shown: PackedInt32Array = labels.visible_records()
	var rects: Array[Rect2] = labels.shown_rects()
	var out: Array[int] = [0]
	for k: int in mini(shown.size(), rects.size()):
		if rects[k].intersects(text):
			out[0] += 1
			if labels.label_alpha(shown[k]) > 0.0:
				out.append(shown[k])
	return out


static func _check_hints(res: Dictionary, root: Control) -> void:
	var hints: MapHints = (load(HINTS_SCENE) as PackedScene).instantiate() as MapHints
	root.add_child(hints)
	var banner: NoticeBanner = hints.get_node(hints.banner_path) as NoticeBanner
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var drag: InputEventMouseMotion = InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	hints.show_hint(MapHints.DRAG)
	hints.call(&"_input", wheel)
	var held: bool = banner.showing() and banner.text() == EventBook.text(&"sys_hint_drag")
	hints.call(&"_input", drag)
	TestFixtures.check(res, "a drag hint stays through a wheel notch and clears on a drag",
		held and not banner.showing() and hints.hint() == &"", banner.text())
	hints.show_hint(MapHints.ZOOM)
	hints.call(&"_input", drag)
	var zoom_held: bool = banner.showing() and banner.text() == EventBook.text(&"sys_hint_zoom")
	hints.call(&"_input", wheel)
	TestFixtures.check(res, "a zoom hint stays through a drag and clears on a wheel notch",
		zoom_held and not banner.showing(), "")
	hints.queue_free()
