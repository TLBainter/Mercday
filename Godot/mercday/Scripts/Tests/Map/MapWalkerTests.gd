class_name MapWalkerTests extends RefCounted

#Card render kit: instance pack parity with the vehicle layer, card rows, flip dead band, atlas slots and free list,
#group rows, hover pick on the grown, seated and lifted rect, clock uniforms, render gate hold, flash decay, hover ease
#per kind and the card shader text; foot pose wiring: mover kind columns, the walker source, the walker hit and the
#vehicle layer handing foot poses and party camps to its card layer.
#Fire side bits of seated, flipped and walking cards and the shader phase per slot.
#Run: godot --headless --path . -- --map-walker-tests

const SHADER: String = "res://Scripts/Map/Shaders/map_walker.gdshader"
const COMMON: String = "res://Scripts/Map/Shaders/map_common.gdshaderinc"
const WALKER: int = MapGroupState.Kind.WALKER
const DT: float = 0.01
const TOL: float = 0.006
#Party cap times the merc cap of a contract view.
const ATLAS_SLOTS: int = 160


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_group_rows(res)
	_case_pack_parity(res)
	_case_flip(res)
	_case_atlas(res)
	_case_rows(res)
	_case_fire_side(res)
	_case_pick(res)
	_case_clock(res)
	_case_hold(res)
	_case_flash(res)
	_case_hover_ease(res)
	_case_shader(res)
	_case_kinds(res)
	_case_source(res)
	_case_wire_pick(res)
	_case_layer(res, host)
	_case_card_hit(res)
	_case_atlas_keys(res)
	_case_look(res, host)
	_case_size(res, host)
	_reset_rows()
	return TestFixtures.summarize(res, "MAP WALKER")


#Walker card size: screen px at ZOOM_MIN and ZOOM_MAX, and the seat ring, member spacing and party fire distances
#scaled by the card scale.
static func _case_size(res: Dictionary, host: Node) -> void:
	_reset_rows()
	var s: MapCardSpec = MapVehicleLayer.walker_spec()
	var cam: MapCamera = _rig_camera(host)
	var at: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	var p: MapCardPicker = MapCardPicker.new()
	p.spec = s
	p.project = func(w: Vector3) -> Variant: return MapCurve.screen_point(cam, w)
	var card: Dictionary = {"img": at, "slot": 0, "nb": 0, "y": cam.ground_y(at)}
	var px: Array[Vector2] = []
	for z: float in [MapConst.ZOOM_MIN, MapConst.ZOOM_MAX]:
		_aim(cam, at, z)
		var size: Vector2 = p.rect_of(card).size * float(MapView.LOW_SHRINK)
		px.append(size)
	p.free()
	cam.get_parent().queue_free()
	TestFixtures.check(res, "size: the walker card draws 7 x 8.8 px at ZOOM_MIN and 20.3 x 17.5 px at ZOOM_MAX within 1 px",
		s.card_size == MapCardSpec.WALKER_SIZE and absf(px[0].x - 7.0) <= 1.0 and absf(px[0].y - 8.8) <= 1.0
		and absf(px[1].x - 20.3) <= 1.0 and absf(px[1].y - 17.5) <= 1.0 and is_equal_approx(s.hover_scale, 2.0),
		"zoom min %s zoom max %s card %s" % [px[0], px[1], s.card_size])
	var k: float = MapCardSpec.WALKER_SCALE
	var offs: PackedVector2Array = MapVehicleLayer.party_fire_offsets(1.0)
	var far: float = 0.0
	for o: Vector2 in offs:
		far = maxf(far, absf(o.x))
	TestFixtures.check(res, "size: seat ring 6.5, member spacing 2.5 and party fire 6 to 16 px scale with card width / BASE_WIDTH",
		is_equal_approx(k, s.card_size.x / MapCardSpec.BASE_WIDTH) and is_equal_approx(MapWalkerSource.RING_PX, 6.5 * k)
		and is_equal_approx(MapMoverKinds.FOOT_SPACING_PX, 2.5 * k) and is_equal_approx(absf(offs[0].x), 6.0 * k)
		and is_equal_approx(far, 16.0 * k) and is_equal_approx(s.camp_ring_radius, MapWalkerSource.RING_PX),
		"scale %.3f ring %.3f spacing %.3f fire %.3f..%.3f" % [k, MapWalkerSource.RING_PX,
		MapMoverKinds.FOOT_SPACING_PX, absf(offs[0].x), far])
	_reset_rows()


static func _reset_rows() -> void:
	for kind: int in [WALKER, MapGroupState.Kind.GATE]:
		for id: int in 12:
			for ch: int in 4:
				MapGroupState.set_channel(kind, id, ch, 0.0)
	MapGroupState.flush()


static func _spec() -> MapCardSpec:
	var s: MapCardSpec = MapCardSpec.new()
	s.pose_kind = &"walk"
	s.group_kind = WALKER
	s.card_size = MapCardSpec.WALKER_SIZE
	s.shader = load(SHADER) as Shader
	s.camp_ring_radius = MapWalkerSource.RING_PX
	return s


static func _atlas(cap: int) -> MapCardAtlas:
	var a: MapCardAtlas = MapCardAtlas.new()
	a.capacity = cap
	a.source = func(key: Variant) -> Array:
		var out: Array = []
		for f: int in 4:
			var img: Image = Image.create_empty(32, 36, false, Image.FORMAT_RGBA8)
			img.fill(Color(float(int(key) % 7) / 7.0, float(f % 2), 0.125 + 0.25 * float(f), 1.0))
			out.append(img)
		var rest: Image = Image.create_empty(32, 36, false, Image.FORMAT_RGBA8)
		rest.fill_rect(Rect2i(0, 16, 32, 20), Color(1.0, 0.5, 0.0, 1.0))
		out.append(rest)
		return out
	return a


static func _case_group_rows(res: Dictionary) -> void:
	_reset_rows()
	TestFixtures.check(res, "group kinds: WALKER 6, GATE 7, CH_FLASH 3, ROWS 8", WALKER == 6
		and MapGroupState.Kind.GATE == 7 and MapGroupState.CH_FLASH == 3 and MapGroupState.ROWS == 8,
		"%d %d %d %d" % [WALKER, MapGroupState.Kind.GATE, MapGroupState.CH_FLASH, MapGroupState.ROWS])
	MapGroupState.set_channel(WALKER, 9, MapGroupState.CH_FLASH, 0.5)
	MapGroupState.set_channel(MapGroupState.Kind.GATE, 3, MapGroupState.CH_HIGHLIGHT, 1.0)
	var f: float = MapGroupState.get_channel(WALKER, 9, MapGroupState.CH_FLASH)
	var g: float = MapGroupState.get_channel(MapGroupState.Kind.GATE, 3, MapGroupState.CH_HIGHLIGHT)
	var other: float = MapGroupState.get_channel(MapGroupState.Kind.VEHICLE, 9, MapGroupState.CH_FLASH)
	TestFixtures.check(res, "walker and gate rows round-trip; other rows untouched", absf(f - 128.0 / 255.0) < 1e-4
		and is_equal_approx(g, 1.0) and other == 0.0 and MapGroupState.texture().get_height() == MapGroupState.ROWS,
		"flash %.4f gate %.2f vehicle %.2f" % [f, g, other])
	_reset_rows()


static func _case_pack_parity(res: Dictionary) -> void:
	var vl: MapVehicleLayer = MapVehicleLayer.new()
	vl._inst = MapInstanceLayer.new()
	vl._bufs = {}
	var worst: float = 0.0
	var cases: Array = [[Vector2(310.0, 412.5), 0.0, Vector3(1, 1, 0), 0.0, 0.0],
		[Vector2(1200.25, 77.0), 2.1, Vector3(-1, 1, 0), 0.0, 0.0],
		[Vector2(55.0, 900.0), -0.7, Vector3(1.3, 0.8, 0), 0.12, -0.3],
		[Vector2(640.0, 640.0), PI, Vector3(1, 1, 0), -0.2, 0.25]]
	for i: int in cases.size():
		var c: Array = cases[i]
		var model: StringName = StringName("parity_%d" % i)
		var custom: Color = Color(0.0, 4.0, float(i + 2), float(i * 9)) / 255.0
		var y: float = 30.0 + float(i)
		vl._add(model, "", c[0], c[1], custom, c[2], c[3], y, 17 + i, c[4])
		var want: PackedFloat32Array = PackedFloat32Array(vl._bufs[model])
		var s: Vector3 = c[2]
		var got: PackedFloat32Array = MapInstancePack.pose16(MapSpace.img_to_world(c[0], y), c[1], Vector2(s.x, s.y), c[3],
				c[4], 17 + i, custom)
		if want.size() != got.size():
			worst = INF
			continue
		for k: int in got.size():
			worst = maxf(worst, absf(want[k] - got[k]))
	vl._inst.free()
	vl.free()
	TestFixtures.check(res, "pose16 matches the vehicle layer instance layout", worst < 1e-5, "max diff %.8f" % worst)


static func _case_flip(res: Dictionary) -> void:
	var s: MapCardSpec = _spec()
	s.flip_dead_band = 0.2
	var east: bool = s.flip_for(0.0, true)
	var west: bool = s.flip_for(PI, false)
	var band_keep_a: bool = s.flip_for(PI / 2.0 - 0.1, true)
	var band_keep_b: bool = s.flip_for(PI / 2.0 + 0.1, false)
	var past: bool = s.flip_for(PI / 2.0 + 0.3, false)
	s.flip_rule = MapCardSpec.FlipRule.NONE
	var none: bool = s.flip_for(PI, true)
	TestFixtures.check(res, "flip: east plain, west mirrored, dead band keeps the last state, NONE never flips",
		not east and west and band_keep_a and not band_keep_b and past and not none,
		"%s %s %s %s %s %s" % [east, west, band_keep_a, band_keep_b, past, none])
	s.flip_rule = MapCardSpec.FlipRule.HEADING
	s.yaw_deg = 90.0
	TestFixtures.check(res, "flip follows the card yaw", not s.flip_for(PI / 2.0, true) and s.flip_for(-PI / 2.0, false),
		"side %.2f" % s.side_of(PI / 2.0))


static func _case_atlas(res: Dictionary) -> void:
	var a: MapCardAtlas = _atlas(3)
	var s0: int = a.acquire(10)
	var s1: int = a.acquire(11)
	var again: int = a.acquire(10)
	var s2: int = a.acquire(12)
	var over: int = a.acquire(13)
	TestFixtures.check(res, "atlas: one slot per key, -1 past capacity", s0 == 0 and s1 == 1 and again == 0 and s2 == 2
		and over == -1 and a.held() == 3, "%d %d %d %d %d" % [s0, s1, again, s2, over])
	a.release(11)
	a.release(11)
	var free_one: bool = a.free_slots().size() == 1 and a.slot_of(11) == -1
	var reuse: int = a.acquire(14)
	TestFixtures.check(res, "atlas: released slot goes on the free list and fills again first", free_one and reuse == 1
		and a.free_slots().is_empty() and a.slot_of(14) == 1, "reuse %d" % reuse)
	var img: Image = a.image()
	var o: Vector2i = a.cell_origin(1, 1)
	var px: Color = img.get_pixel(o.x + 3, o.y + 4)
	var spill: Color = img.get_pixel(a.cell_origin(1, 0).x + a.cell_size.x - 1, o.y + a.cell_size.y - 1)
	TestFixtures.check(res, "atlas: source frames resized to the 16 x 18 cell at fill", a.cell_size == Vector2i(16, 18)
		and is_equal_approx(px.g, 1.0) and absf(px.r - 0.0) < 0.01 and is_equal_approx(spill.g, 0.0) and spill.a > 0.9,
		"frame 1 %s frame 0 edge %s" % [px, spill])
	var o2: Vector2i = a.cell_origin(1, 2)
	var o3: Vector2i = a.cell_origin(1, 3)
	var px2: Color = img.get_pixel(o2.x + 3, o2.y + 4)
	var px3: Color = img.get_pixel(o3.x + 3, o3.y + 4)
	TestFixtures.check(res, "atlas: frames 2 and 3 each fill from their own source frame", absf(px2.b - 0.625) < 0.01
		and absf(px2.g - 0.0) < 0.01 and absf(px3.b - 0.875) < 0.01 and is_equal_approx(px3.g, 1.0),
		"frame 2 %s frame 3 %s" % [px2, px3])
	var o4: Vector2i = a.cell_origin(1, a.frames)
	var top: Color = img.get_pixel(o4.x + 3, o4.y + 2)
	var low: Color = img.get_pixel(o4.x + 3, o4.y + a.cell_size.y - 2)
	var next_slot: bool = a.cell_origin(2, 0).x == o4.x + a.cell_size.x
	TestFixtures.check(res, "atlas: the rest frame follows the walk frames in its slot with its lower rows filled",
		a.rest_frames == 1 and next_slot and top.a == 0.0 and low.a > 0.9 and absf(low.g - 0.5) < 0.01,
		"top %s low %s" % [top, low])
	var walk_only: MapCardAtlas = MapCardAtlas.new()
	walk_only.capacity = 1
	walk_only.source = func(_key: Variant) -> Array:
		var out: Array = []
		for f: int in 3:
			var walk: Image = Image.create_empty(16, 18, false, Image.FORMAT_RGBA8)
			walk.fill(Color(0.25 * float(f + 1), 0.0, 0.0, 1.0))
			out.append(walk)
		return out
	var wslot: int = walk_only.acquire(5)
	var wimg: Image = walk_only.image()
	var w0: Color = wimg.get_pixelv(walk_only.cell_origin(wslot, 0))
	var w3: Color = wimg.get_pixelv(walk_only.cell_origin(wslot, 3))
	var wrest: Color = wimg.get_pixelv(walk_only.cell_origin(wslot, walk_only.frames))
	TestFixtures.check(res, "atlas: a source with no rest frame repeats its last walk frame and puts frame 0 in the rest cell",
		absf(w3.r - 0.75) < 0.01 and absf(wrest.r - w0.r) < 0.01 and absf(w0.r - 0.25) < 0.01,
		"frame 0 %s frame 3 %s rest %s" % [w0, w3, wrest])
	var short: MapCardAtlas = MapCardAtlas.new()
	short.capacity = 1
	var n_short: int = short.frames
	short.source = func(_key: Variant) -> Array:
		var out: Array = []
		for f: int in n_short:
			var frame: Image = Image.create_empty(16, 18, false, Image.FORMAT_RGBA8)
			frame.fill(Color(0.2 * float(f + 1), 0.0, 0.0, 1.0))
			out.append(frame)
		return out
	var sslot: int = short.acquire(6)
	var s_last: Color = short.image().get_pixelv(short.cell_origin(sslot, n_short - 1))
	var s_rest: Color = short.image().get_pixelv(short.cell_origin(sslot, n_short))
	TestFixtures.check(res, "atlas: a source of exactly frames images is all walk frames and its rest cell takes frame 0",
		absf(s_last.r - 0.2 * float(n_short)) < 0.01 and absf(s_rest.r - 0.2) < 0.01,
		"last walk %s rest %s" % [s_last, s_rest])
	var odd: MapCardAtlas = MapCardAtlas.new()
	odd.frames = 0
	odd.rest_frames = -2
	TestFixtures.check(res, "atlas: the slot stride counts at least one walk cell and no negative rest cells",
		odd.stride() == 1 and MapCardAtlas.new().stride() == 5, "stride %d" % odd.stride())
	var full: MapCardAtlas = MapCardAtlas.new()
	var neutral: int = full.capacity
	full.capacity = ATLAS_SLOTS
	var tex: ImageTexture = full.texture()
	var last: int = full.frames + full.rest_frames - 1
	TestFixtures.check(res, "atlas: 160 slots of 4 walk frames and 1 rest frame fit one texture", tex.get_width() == 1280
		and tex.get_height() == 180 and full.frames == 4 and full.rest_frames == 1
		and full.cell_origin(159, last).x + full.cell_size.x <= tex.get_width()
		and full.cell_origin(159, last).y + full.cell_size.y <= tex.get_height(), "%dx%d" % [tex.get_width(), tex.get_height()])
	TestFixtures.check(res, "card components default to no group row and a small atlas", MapCardSpec.new().group_kind == 0
		and neutral == 64, "kind %d capacity %d" % [MapCardSpec.new().group_kind, neutral])


static func _card(slot: int, img: Vector2, heading: float, extra: Dictionary = {}) -> Dictionary:
	var c: Dictionary = {"slot": slot, "img": img, "heading": heading, "y": 20.0, "nb": 5}
	c.merge(extra, true)
	return c


static func _case_rows(res: Dictionary) -> void:
	var layer: MapCardLayer = MapCardLayer.new()
	var a: MapCardAtlas = _atlas(8)
	layer.setup(_spec(), a)
	var cards: Array[Dictionary] = [_card(0, Vector2(100, 100), 0.0, {"moving": true}),
		_card(3, Vector2(104, 100), PI, {"still": true, "seated": true, "camp": Vector2(104, 105)}),
		_card(5, Vector2(900, 900), 0.0)]
	var buf: PackedFloat32Array = layer.rows(cards, Rect2(0, 0, 200, 200))
	var n: int = buf.size() >> 4
	var kind0: int = roundi(buf[13] * 255.0)
	var gid0: int = roundi(buf[14] * 255.0)
	var w0: int = roundi(buf[15] * 255.0)
	var gid1: int = roundi(buf[16 + 14] * 255.0)
	var w1: int = roundi(buf[16 + 15] * 255.0)
	var nb: int = roundi(buf[12] * 255.0)
	TestFixtures.check(res, "card rows: window cull, group kind, gid = slot + 1, nation byte", n == 2 and kind0 == WALKER
		and gid0 == 1 and gid1 == 4 and nb == 5, "n %d kind %d gid %d %d nb %d" % [n, kind0, gid0, gid1, nb])
	var bits_ok: bool = (w0 & MapCardLayer.BIT_MOVING) != 0 and (w0 & MapCardLayer.BIT_STILL) == 0 \
		and (w1 & MapCardLayer.BIT_STILL) != 0 and (w1 & MapCardLayer.BIT_SEATED) != 0 \
		and ((w1 >> MapCardLayer.LIGHT_SHIFT) & 3) == 2 and (w1 & MapCardLayer.BIT_FIRE_SIDE) != 0 and (w0 >> 5) == 0
	TestFixtures.check(res, "card rows: moving, still, seated, camp light and fire side bits", bits_ok, "w %d %d" % [w0, w1])
	var o: Vector3 = MapSpace.img_to_world(Vector2(100, 100), 20.0)
	TestFixtures.check(res, "card rows: plain card faces the yaw, west card mirrors x", is_equal_approx(buf[0], 1.0)
		and is_equal_approx(buf[16], -1.0) and is_equal_approx(buf[5], 1.0) and is_equal_approx(buf[3], o.x)
		and is_equal_approx(buf[7], o.y) and is_equal_approx(buf[11], o.z), "xx %.2f %.2f" % [buf[0], buf[16]])
	TestFixtures.check(res, "card rows: west card keeps its front quad toward +z", is_equal_approx(buf[10], 1.0)
		and is_equal_approx(buf[16 + 10], 1.0) and is_equal_approx(buf[16 + 2], 0.0) and is_equal_approx(buf[16 + 6], 0.0),
		"zz %.2f %.2f" % [buf[10], buf[16 + 10]])
	var away: Array[Dictionary] = [_card(3, Vector2(904, 900), PI / 2.0)]
	var gone: int = layer.rows(away, Rect2(0, 0, 200, 200)).size()
	var back: PackedFloat32Array = layer.rows([_card(3, Vector2(104, 100), PI / 2.0)], Rect2(0, 0, 200, 200))
	TestFixtures.check(res, "card rows: a card outside the window keeps its flip inside the dead band", gone == 0
		and is_equal_approx(back[0], -1.0), "xx %.2f" % [back[0] if back.size() > 0 else 0.0])
	var heard: Array[int] = []
	layer.cards_changed.connect(func(c: int) -> void: heard.append(c))
	layer.push(cards, Rect2())
	TestFixtures.check(res, "push draws every card with no window and signals the count", heard.size() == 1 and heard[0] == 3
		and layer.count() == 3, "heard %s" % [heard])
	var mesh: Mesh = MapCardLayer.slab(Vector2(2, 3), 0.2)
	var aabb: AABB = mesh.get_aabb()
	TestFixtures.check(res, "slab: two quads, base on y 0, thickness on z", mesh.surface_get_array_len(0) == 12
		and is_equal_approx(aabb.size.y, 3.0) and is_equal_approx(aabb.position.y, 0.0) and is_equal_approx(aabb.size.z, 0.2),
		"%s" % aabb)
	layer.free()


#Fire side bits: seated cards lit from the fire edge, flipped cards invert the plus bit, walking cards near a party fire,
#even light without a fire, and the wobble phase derived from the slot in the shader.
static func _case_fire_side(res: Dictionary) -> void:
	var s: MapCardSpec = _spec()
	var r: float = MapWalkerSource.RING_PX
	var at: Vector2 = Vector2(100.0, 100.0)
	var right: Dictionary = _card(2, at, 0.0, {"seated": true, "camp": at + Vector2(r, 0.0)})
	var left: Dictionary = _card(2, at, PI, {"seated": true, "camp": at - Vector2(r, 0.0)})
	var wr: int = MapCardLayer.bits(right, s, false)
	var wl: int = MapCardLayer.bits(left, s, false)
	TestFixtures.check(res, "fire side: a seated card with the fire to screen right sets side and plus, to the left side only",
		_fire_bits(wr) == "side plus" and _fire_bits(wl) == "side" and ((wr >> MapCardLayer.LIGHT_SHIFT) & 3) == 2
		and ((wl >> MapCardLayer.LIGHT_SHIFT) & 3) == 2, "w %d %d" % [wr, wl])
	var fr: int = MapCardLayer.bits(right, s, true)
	var fl: int = MapCardLayer.bits(left, s, true)
	TestFixtures.check(res, "fire side: the same cards flipped invert the plus bit", _fire_bits(fr) == "side"
		and _fire_bits(fl) == "side plus", "w %d %d" % [fr, fl])
	var layer: MapCardLayer = MapCardLayer.new()
	layer.setup(s, _atlas(8))
	var buf: PackedFloat32Array = layer.rows([left] as Array[Dictionary], Rect2())
	var wrow: int = roundi(buf[15] * 255.0) if buf.size() >= 16 else -1
	layer.free()
	TestFixtures.check(res, "fire side: a seated card facing a fire on its left flips and reads the fire on card +x",
		buf.size() == 16 and buf[0] < 0.0 and _fire_bits(wrow) == "side plus", "w %d" % wrow)
	var src: MapWalkerSource = MapWalkerSource.new()
	var walk: Dictionary = _foot(true, MapVehicleConst.State.OUT, 0.0)
	var img: Vector2 = walk["img"]
	var near: Dictionary = src.build([walk] as Array[Dictionary], {99: img + Vector2(r, 0.0)})[0]
	var far: Dictionary = src.build([walk] as Array[Dictionary], {99: img + Vector2(2.0 * r + 0.5, 0.0)})[0]
	var wn: int = MapCardLayer.bits(near, s, false)
	var wf: int = MapCardLayer.bits(far, s, false)
	TestFixtures.check(res, "fire side: a walking card inside 2 * RING_PX of a party fire is lit from it, one outside is dark",
		near.has("fire") and ((wn >> MapCardLayer.LIGHT_SHIFT) & 3) > 0 and _fire_bits(wn) == "side plus"
		and not far.has("fire") and ((wf >> MapCardLayer.LIGHT_SHIFT) & 3) == 0 and _fire_bits(wf) == "",
		"near %d far %d" % [wn, wf])
	var plain: int = MapCardLayer.bits(_card(1, at, 0.0, {"light": 1.0}), s, false)
	TestFixtures.check(res, "fire side: a card with light and no fire is lit evenly",
		((plain >> MapCardLayer.LIGHT_SHIFT) & 3) == 3 and _fire_bits(plain) == "", "w %d" % plain)
	var code: String = s.shader.code if s.shader != null else ""
	var seen: Dictionary = {}
	var free_bits: bool = true
	for slot: int in 16:
		seen[(slot * 5) & 7] = true
		free_bits = free_bits and (MapCardLayer.bits(_card(slot, at, 0.0), s, false) >> 5) == 0
	TestFixtures.check(res, "fire side: the phase is not packed and the shader derives it per slot as (slot * 5) & 7",
		free_bits and seen.size() == 8 and code.contains("float((v_slot * 5) & 7) / 8.0")
		and code.contains("BIT_FIRE_SIDE = %d;" % MapCardLayer.BIT_FIRE_SIDE)
		and code.contains("BIT_FIRE_PLUS = %d;" % MapCardLayer.BIT_FIRE_PLUS) and code.contains("fire_side(UV.x, v_side)"),
		"phases %d" % seen.size())


static func _fire_bits(w: int) -> String:
	if w < 0:
		return "none"
	var out: Array[String] = []
	if (w & MapCardLayer.BIT_FIRE_SIDE) != 0:
		out.append("side")
	if (w & MapCardLayer.BIT_FIRE_PLUS) != 0:
		out.append("plus")
	return " ".join(out)


static func _project(w: Vector3) -> Variant:
	return Vector2(w.x, w.z - w.y) * 10.0


static func _case_pick(res: Dictionary) -> void:
	_reset_rows()
	var p: MapCardPicker = MapCardPicker.new()
	p.spec = _spec()
	p.project = _project
	var a: Dictionary = _card(1, Vector2(100.0, 100.0), 0.0)
	var b: Dictionary = _card(2, Vector2(100.5, 100.4), 0.0)
	var cards: Array[Dictionary] = [a, b]
	var ra: Rect2 = p.rect_of(a)
	var rb: Rect2 = p.rect_of(b)
	var seated: Rect2 = p.rect_of(_card(1, Vector2(100.0, 100.0), 0.0, {"seated": true}))
	MapGroupState.set_channel(MapGroupState.Kind.NATION, 5, MapGroupState.CH_LIFT, 1.0)
	var lifted: Rect2 = p.rect_of(a)
	var islet: Rect2 = p.rect_of(_card(1, Vector2(100.0, 100.0), 0.0, {"nb": 5 | 128}))
	MapGroupState.set_channel(MapGroupState.Kind.NATION, 5, MapGroupState.CH_LIFT, 0.0)
	var rise: float = ra.position.y - lifted.position.y
	TestFixtures.check(res, "pick: seated rect is the lower card share, nation lift raises the rect, islets stay down",
		is_equal_approx(seated.size.x, ra.size.x) and is_equal_approx(seated.end.y, ra.end.y)
		and is_equal_approx(seated.size.y, ra.size.y * MapCardPicker.REST_HEIGHT_SHARE)
		and is_equal_approx(MapCardPicker.REST_HEIGHT_SHARE, 0.55)
		and is_equal_approx(rise, MapConst.LIFT * 10.0) and is_equal_approx(islet.position.y, ra.position.y),
		"seated %s rise %.2f" % [seated.size, rise])
	var both: Vector2 = ra.intersection(rb).get_center()
	var heard: Array = []
	p.hit_changed.connect(func(h: Dictionary) -> void: heard.append(h.get("gid", 0)))
	var first: Dictionary = p.pick(cards, both)
	TestFixtures.check(res, "pick: lowest card on screen wins an overlap, hit carries gk and gid",
		int(first.get("gid", 0)) == 3 and int(first.get("gk", -1)) == WALKER, "%s" % [first])
	MapGroupState.set_channel(WALKER, 2, MapGroupState.CH_HIGHLIGHT, 1.0)
	var grown: Rect2 = p.rect_of(a)
	var sticky: Dictionary = p.pick(cards, both)
	p.clear()
	var outside: Vector2 = Vector2(ra.position.x - 4.0, ra.get_center().y)
	var grown_hit: Dictionary = p.pick(cards, outside)
	MapGroupState.set_channel(WALKER, 2, MapGroupState.CH_HIGHLIGHT, 0.0)
	var base_miss: Dictionary = p.pick(cards, outside)
	var sticky_low: Dictionary = p.pick(cards, both)
	TestFixtures.check(res, "pick: rect grows by hover_scale; the hovered card is sticky inside it",
		is_equal_approx(grown.size.x, ra.size.x * 2.0) and int(sticky.get("gid", 0)) == 3 and int(grown_hit.get("gid", 0)) == 2
		and base_miss.is_empty() and int(sticky_low.get("gid", 0)) == 3, "grown %s hit %s" % [grown.size, grown_hit.get("gid")])
	MapGroupState.set_channel(WALKER, 3, MapGroupState.CH_HIGHLIGHT, 1.0)
	p.clear()
	p.pick(cards, rb.get_center())
	var keep: Dictionary = p.pick(cards, ra.get_center())
	TestFixtures.check(res, "pick: a hovered grown card keeps the hover over a card it covers", int(keep.get("gid", 0)) == 3
		and heard.size() >= 4, "gid %d heard %s" % [int(keep.get("gid", 0)), heard])
	p.free()
	_reset_rows()


static func _case_clock(res: Dictionary) -> void:
	var layer: MapCardLayer = MapCardLayer.new()
	var s: MapCardSpec = _spec()
	s.rest_ms = 400
	layer.setup(s, _atlas(4))
	var mat: ShaderMaterial = layer.material()
	var on0: float = float(mat.get_shader_parameter(&"clock_running"))
	layer.set_clock_running(false)
	var off: float = float(mat.get_shader_parameter(&"clock_running"))
	for _i: int in 20:
		layer.step(DT)
	var half: float = float(mat.get_shader_parameter(&"wobble_amp"))
	for _i: int in 30:
		layer.step(DT)
	var rest: float = layer.wobble_amp()
	var settled: bool = not layer.is_easing()
	layer.set_clock_running(true)
	var on1: float = float(mat.get_shader_parameter(&"clock_running"))
	for _i: int in 45:
		layer.step(DT)
	TestFixtures.check(res, "clock_running uniform set and cleared; wobble eases to rest and back over rest_ms",
		on0 == 1.0 and off == 0.0 and absf(half - 0.5) < 0.02 and rest == 0.0 and settled and on1 == 1.0
		and layer.wobble_amp() == 1.0, "on %.1f off %.1f half %.3f rest %.2f back %.2f" % [on0, off, half, rest,
		layer.wobble_amp()])
	layer.free()


static func _case_hold(res: Dictionary) -> void:
	var gate: MapRenderGate = MapRenderGate.new()
	var layer: MapCardLayer = MapCardLayer.new()
	layer.gate = gate
	var s: MapCardSpec = _spec()
	s.rest_ms = 400
	layer.setup(s, _atlas(4))
	var walking: Array[Dictionary] = [_card(0, Vector2(100, 100), 0.0, {"moving": true})]
	layer.push(walking, Rect2())
	var run_free: bool = not gate.is_held(MapCardLayer.TOKEN)
	layer.set_clock_running(false)
	for _i: int in 60:
		layer.step(DT)
	var paused_held: bool = not layer.is_easing() and gate.is_held(MapCardLayer.TOKEN)
	var empty: Array[Dictionary] = []
	layer.push(empty, Rect2())
	var empty_free: bool = not gate.is_held(MapCardLayer.TOKEN)
	layer.set_clock_running(true)
	for _i: int in 60:
		layer.step(DT)
	layer.push([_card(0, Vector2(100, 100), 0.0, {"still": true})], Rect2())
	var still_held: bool = gate.is_held(MapCardLayer.TOKEN)
	layer.push(walking, Rect2())
	var walk_free: bool = not gate.is_held(MapCardLayer.TOKEN)
	TestFixtures.check(res, "gate: held for the breathe after the ease ends (paused clock or a still card), free when empty",
		run_free and paused_held and empty_free and still_held and walk_free, "%s %s %s %s %s" % [run_free, paused_held,
		empty_free, still_held, walk_free])
	layer.free()
	gate.free()


static func _case_flash(res: Dictionary) -> void:
	_reset_rows()
	var layer: MapCardLayer = MapCardLayer.new()
	var s: MapCardSpec = _spec()
	s.flash_ms = 1000
	layer.setup(s, _atlas(4))
	layer.flash(3)
	var start: float = MapGroupState.get_channel(WALKER, 4, MapGroupState.CH_FLASH)
	for _i: int in 50:
		layer.step(DT)
	var mid: float = MapGroupState.get_channel(WALKER, 4, MapGroupState.CH_FLASH)
	for _i: int in 60:
		layer.step(DT)
	var end: float = MapGroupState.get_channel(WALKER, 4, MapGroupState.CH_FLASH)
	var hl: float = MapGroupState.get_channel(WALKER, 4, MapGroupState.CH_HIGHLIGHT)
	TestFixtures.check(res, "flash: A channel jumps to 1 and decays to 0 over flash_ms", is_equal_approx(start, 1.0)
		and absf(mid - 0.5) < TOL and end == 0.0 and hl == 0.0 and layer.flash_value(3) == 0.0 and not layer.is_easing(),
		"start %.3f mid %.3f end %.3f" % [start, mid, end])
	layer.free()
	_reset_rows()


static func _case_hover_ease(res: Dictionary) -> void:
	_reset_rows()
	var hl: MapHighlight = MapHighlight.new()
	hl.ease_ms[WALKER] = 400
	hl.set_hover(WALKER, 5)
	for _i: int in 14:
		hl.step(DT)
	var walker_mid: float = MapGroupState.get_channel(WALKER, 5, MapGroupState.CH_HIGHLIGHT)
	for _i: int in 30:
		hl.step(DT)
	var walker_end: float = MapGroupState.get_channel(WALKER, 5, MapGroupState.CH_HIGHLIGHT)
	TestFixtures.check(res, "highlight: per-kind ease, other kinds on LIFT_MS", walker_mid > 0.05 and walker_mid < 0.6
		and walker_end > 0.99 and hl.hover_ms(WALKER) == 400 and hl.hover_ms(MapGroupState.Kind.POI) == MapConst.LIFT_MS,
		"mid %.3f end %.3f" % [walker_mid, walker_end])
	hl.clear()
	for _i: int in 50:
		hl.step(DT)
	hl.free()
	_reset_rows()


static func _case_shader(res: Dictionary) -> void:
	var sh: Shader = load(SHADER) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	var code: String = sh.code if sh != null else ""
	var terms: Array[String] = ["wobble_amp", "wobble_deg", "breathe", "BREATHE_S", "clock_running", "CH_FLASH", "FLASH_RED",
		"map_anim_frame & 1", "light_pool", "rest_frames", "hover_scale", "hover_tint(", "group_state(group_kind",
		"moving && clock_running > 0.5", "still ? 1.0 : 1.0 - wobble_amp"]
	var missing: Array[String] = []
	for t: String in terms:
		if not code.contains(t):
			missing.append(t)
	TestFixtures.check(res, "card shader loads into a ShaderMaterial and holds wobble, breathe, flash and camp light terms",
		sh != null and mat.shader == sh and missing.is_empty(), "missing %s" % [missing])
	var spec: MapCardSpec = MapCardSpec.new()
	var frames: Variant = _uniform_default(sh, "frames")
	var rests: Variant = _uniform_default(sh, "rest_frames")
	var grow: Variant = _uniform_default(sh, "hover_scale")
	TestFixtures.check(res, "card shader defaults of frames, rest frames and hover scale match the card spec defaults",
		frames != null and rests != null and grow != null and int(frames) == spec.frames
		and int(rests) == spec.rest_frames and is_equal_approx(float(grow), spec.hover_scale),
		"frames %s rest %s hover_scale %s spec %d %d %.2f" % [str(frames), str(rests), str(grow), spec.frames,
		spec.rest_frames, spec.hover_scale])
	var full_size: bool = code.contains("vec2 p = VERTEX.xy * mix(1.0, hover_scale, v_hover) * breath;")
	TestFixtures.check(res, "card shader: a seated card reads the first rest cell and keeps its full size",
		code.contains("v_frame = seated ? nf : ") and full_size,
		"seated select %s full size %s" % [code.contains("v_frame = seated ? nf : "), full_size])
	TestFixtures.check(res, "card shader: the walk loop wraps at frames and the slot stride counts the rest frames",
		code.contains("int nf = max(frames, 1);") and code.contains("% nf : 0")
		and code.contains("(max(frames, 1) + max(rest_frames, 0))"), "")
	var common: String = FileAccess.get_file_as_string(COMMON)
	TestFixtures.check(res, "shared hover function in the common include", common.contains("vec3 hover_tint(vec3 rgb"),
		"%d chars" % common.length())


#Default of a shader uniform from the rendering server, or from its declaration where the server keeps none (headless).
static func _uniform_default(sh: Shader, uniform: String) -> Variant:
	if sh == null:
		return null
	var value: Variant = RenderingServer.shader_get_parameter_default(sh.get_rid(), StringName(uniform))
	if value != null:
		return value
	var m: RegExMatch = RegEx.create_from_string("uniform \\w+ %s = ([-0-9.]+);" % uniform).search(sh.code)
	return m.get_string(1) if m != null else null


static func _foot(moving: bool, state: int, ck: float) -> Dictionary:
	var at: Vector2 = Vector2(500.0, 500.0)
	var sp: float = MapMoverKinds.FOOT_SPACING_PX
	var members: PackedVector3Array = PackedVector3Array([Vector3(at.x, at.y, 0.0), Vector3(at.x - sp, at.y, 0.0),
		Vector3(at.x - 2.0 * sp, at.y, 0.0)])
	return {"kind": &"foot", "id": 30, "entry_id": 7, "img": at, "heading": 0.0, "moving": moving, "state": state,
		"camp_k": ck, "shared": 0, "members": members, "uids": PackedInt32Array([11, 12, 13]), "count": 3, "leader_uid": 11}


static func _coach_pose() -> Dictionary:
	return {"kind": &"coach", "id": 2, "entry_id": 4, "img": Vector2(600.0, 500.0), "heading": 0.0, "moving": true,
		"state": MapVehicleConst.State.OUT, "camp_k": 0.0, "livery": "merc", "shared": 0}


static func _rows_of(layer: MapVehicleLayer, prefix: String) -> int:
	var n: int = 0
	for model: StringName in layer._bufs:
		if String(model).begins_with(prefix):
			n += (layer._bufs[model] as Array).size() >> 4
	return n


static func _case_kinds(res: Dictionary) -> void:
	var cards: Array[bool] = []
	var waits: Array[bool] = []
	for k: StringName in [&"coach", &"train", &"airship", &"foot", &"sled"]:
		cards.append(MapMoverKinds.cards(k))
		waits.append(MapMoverKinds.draws_waiting(k))
	TestFixtures.check(res, "mover kinds: cards only for foot, drawn while waiting for all but foot, no row neither",
		cards == [false, false, false, true, false] and waits == [true, true, true, false, false], "%s %s" % [cards, waits])
	var foot: Dictionary = _foot(true, MapVehicleConst.State.OUT, 0.0)
	var coach: Dictionary = foot.merged({"kind": &"coach"}, true)
	TestFixtures.check(res, "vehicle picker: a linked coach is pickable, a linked foot party and an unlinked coach are not",
		MapVehiclePicker.pickable(coach) and not MapVehiclePicker.pickable(foot)
		and not MapVehiclePicker.pickable(coach.merged({"entry_id": -1}, true)), "")


static func _case_source(res: Dictionary) -> void:
	var src: MapWalkerSource = MapWalkerSource.new()
	src.atlas = _atlas(ATLAS_SLOTS)
	var poses: Array[Dictionary] = [_foot(true, MapVehicleConst.State.OUT, 0.0)]
	var walk: Array[Dictionary] = src.build(poses, {})
	var ok: bool = walk.size() == 3
	for i: int in walk.size():
		var m: Vector3 = (poses[0]["members"] as PackedVector3Array)[i]
		ok = ok and int(walk[i]["key"]) == 11 + i and int(walk[i]["slot"]) == i and bool(walk[i]["moving"])
		ok = ok and (walk[i]["img"] as Vector2) == Vector2(m.x, m.y) and not walk[i].has("seated")
	TestFixtures.check(res, "source: one card per member keyed by uid in its own slot, at the member point, moving",
		ok and int(src.pose_of(12).get("entry_id", -1)) == 7 and src.atlas.held() == 3, str(walk).left(300))
	var fire: Vector2 = Vector2(500.0, 500.0 + 6.0 * MapCardSpec.WALKER_SCALE)
	var sat: Array[Dictionary] = MapWalkerSource.cards_of(_foot(false, MapVehicleConst.State.OUT, 1.0), fire)
	var bad: String = ""
	for c: Dictionary in sat:
		var at: Vector2 = c["img"]
		var face: float = cos(float(c["heading"]) - (fire - at).angle())
		if absf(at.distance_to(fire) - MapWalkerSource.RING_PX) > 0.001 or face < 0.999 or not bool(c["seated"]):
			bad += "%s %.3f " % [at, face]
	TestFixtures.check(res, "source: a camped party sits on the %.1f px ring round its fire, facing it" % MapWalkerSource.RING_PX,
		sat.size() == 3 and bad == "", bad)
	var easing: Dictionary = _foot(false, MapVehicleConst.State.OUT, 0.5)
	var half: Dictionary = MapWalkerSource.cards_of(easing, fire)[1]
	var m1: Vector3 = (easing["members"] as PackedVector3Array)[1]
	var seat: Vector2 = MapWalkerSource.seat_of(fire, 1, 3, float(easing["heading"]))
	var want: Vector2 = Vector2(m1.x, m1.y).lerp(seat, 0.5)
	var still: Array[Dictionary] = MapWalkerSource.cards_of(_foot(false, MapVehicleConst.State.AT_TARGET, 0.0))
	TestFixtures.check(res, "source: camp_k 0.5 half way to the seat, unlit and not seated; stopped at the target stands still",
		not bool(half["seated"]) and not half.has("camp") and (half["img"] as Vector2).distance_to(want) < 0.001
		and bool(still[0]["still"]) and not still[0].has("camp") and (sat[0]["camp"] as Vector2) == fire,
		"%s want %s" % [half, want])
	src.build([] as Array[Dictionary], {})
	TestFixtures.check(res, "source: slots of uids left out are released", src.atlas.held() == 0
		and src.atlas.free_slots().size() == 3 and src.cards().is_empty(), "held %d" % src.atlas.held())


static func _case_wire_pick(res: Dictionary) -> void:
	_reset_rows()
	var src: MapWalkerSource = MapWalkerSource.new()
	src.atlas = _atlas(ATLAS_SLOTS)
	src.build([_foot(true, MapVehicleConst.State.OUT, 0.0)] as Array[Dictionary], {})
	var p: MapCardPicker = MapCardPicker.new()
	p.spec = _spec()
	p.project = _project
	var at: Vector2 = p.rect_of(src.cards()[2]).get_center()
	var h: Dictionary = src.hit(p, at)
	var none: Dictionary = src.hit(p, at + Vector2(5000.0, 0.0))
	TestFixtures.check(res, "walker hit: the party pose with the card gk WALKER, gid slot + 1 and key; nothing off the cards",
		int(h.get("entry_id", -1)) == 7 and int(h.get("id", -1)) == 30 and int(h.get("gk", -1)) == WALKER
		and int(h.get("gid", -1)) == 3 and int(h.get("key", -1)) == 13 and none.is_empty()
		and src.hit(null, at).is_empty(), str(h).left(200))
	var bare: MapWalkerSource = MapWalkerSource.new()
	bare.build([_foot(true, MapVehicleConst.State.OUT, 0.0)] as Array[Dictionary], {})
	TestFixtures.check(res, "walker hit: a card without an atlas slot is not hit", bare.cards().size() == 3
		and bare.hit(p, p.rect_of(bare.cards()[2]).get_center()).is_empty(), "")
	var full: MapWalkerSource = MapWalkerSource.new()
	full.atlas = _atlas(1)
	var pair: Dictionary = _foot(true, MapVehicleConst.State.OUT, 0.0).merged({"count": 2,
		"members": PackedVector3Array([Vector3(500.0, 500.0, 0.0), Vector3(500.0, 500.4, 0.0)]),
		"uids": PackedInt32Array([11, 12])}, true)
	full.build([pair] as Array[Dictionary], {})
	var both: Vector2 = p.rect_of(full.cards()[0]).intersection(p.rect_of(full.cards()[1])).get_center()
	var front: Dictionary = full.hit(p, both)
	TestFixtures.check(res, "walker hit: a card without a slot in front of a drawn card does not block it",
		full.cards().size() == 2 and int(full.cards()[1]["slot"]) < 0 and int(front.get("key", -1)) == 11, str(front).left(160))
	p.free()


static func _case_layer(res: Dictionary, host: Node) -> void:
	_reset_rows()
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	MapCampCases._flat(layer)
	var cl: MapCardLayer = layer.walkers()
	layer.push([_coach_pose(), _foot(true, MapVehicleConst.State.OUT, 0.0)] as Array[Dictionary])
	var coach: int = _rows_of(layer, "vh_coach")
	var vh: int = _rows_of(layer, "vh_")
	TestFixtures.check(res, "layer: a foot pose draws 3 cards and no coach rows beside one coach",
		cl != null and cl.count() == 3 and coach == 1 and vh == 4 and cl.spec.group_kind == WALKER
		and layer.camps_all().is_empty(), "cards %d coach %d vh %d" % [cl.count() if cl != null else -1, coach, vh])
	layer.push([_coach_pose().merged({"kind": &"sled", "id": 5}, true)] as Array[Dictionary])
	TestFixtures.check(res, "layer: a pose of a kind without a row draws nothing", _rows_of(layer, "vh_") == 0
		and _rows_of(layer, "campfire") == 0 and cl.count() == 0, "vh %d cards %d" % [_rows_of(layer, "vh_"), cl.count()])
	var camp: Dictionary = _foot(false, MapVehicleConst.State.OUT, 1.0)
	layer.push([camp] as Array[Dictionary])
	var place: Dictionary = layer._party_place(camp)
	var fire: Vector2 = place.get("fire", Vector2.ZERO)
	var seated: int = 0
	for c: Dictionary in layer.walker_source().cards():
		seated += 1 if bool(c.get("seated", false)) and (c["camp"] as Vector2) == fire else 0
	TestFixtures.check(res, "layer: a camped party sits round one fire with one camp point, kit and fire card, no coach",
		not place.is_empty() and layer.camps_all() == PackedVector2Array([fire]) and layer.camps() == layer.camps_all()
		and _rows_of(layer, "fire_brazier") == 1 and _rows_of(layer, "campfire") == 1 and _rows_of(layer, "vh_") == 0
		and seated == 3 and not MapVehicleLayer.is_camp(camp) and MapVehicleLayer.is_party_camp(camp), str(place))
	layer.push([camp.merged({"camp_k": 0.5}, true)] as Array[Dictionary])
	TestFixtures.check(res, "layer: camp_k 0.5 has no camp point and no fire card yet",
		layer.camps_all().is_empty() and _rows_of(layer, "fire_brazier") == 0 and cl.count() == 3, "")
	var day0: int = 1440 * 20
	var mv: MapMercVehicles = MapCampCases._foot_road(day0 + 480, 1000)
	var real: Array[Dictionary] = mv.pose_at(day0 + 520)
	layer.push(real)
	var n: int = int(real[0].get("count", 0)) if not real.is_empty() else 0
	var lead_uid: int = int((real[0]["uids"] as PackedInt32Array)[0]) if n > 0 else -1
	TestFixtures.check(res, "layer: a real foot pose of MapMercVehicles reaches only the card layer",
		real.size() == 1 and n == 4 and cl.count() == n and _rows_of(layer, "vh_") == 0
		and int(layer.walker_source().pose_of(lead_uid).get("entry_id", -1)) == 3, "n %d cards %d" % [n, cl.count()])
	var keep: MapVehicleGround = layer.decks
	var at: Vector2 = MapCampCases.AT
	layer.decks = MapVehicleGround.from_docs({}, {"bridges": [{"pts": [at.x + 10.0, at.y, at.x + 70.0, at.y],
		"ux": 1.0, "uz": 0.0, "len": 60.0, "deck_y": layer._ground_y(at) + 30.0, "hump_max": 4.0}]})
	layer.push(real)
	var off_deck: String = "" if cl.count() == n and n > 0 else "cards %d " % cl.count()
	for c: Dictionary in layer.walker_source().cards():
		var deck: float = layer.decks.deck_y(c["img"])
		if deck <= layer._ground_y(c["img"]) or absf(float(c.get("y", -INF)) - deck) > 0.0001:
			off_deck += "%s y %.2f deck %.2f " % [c["img"], float(c.get("y", -INF)), deck]
	TestFixtures.check(res, "layer: party cards on a bridge carry the deck y", off_deck == "", off_deck.left(200))
	layer.decks = keep
	var hall: int = mv.pose_at(day0 + 400).size()
	var coach_hall: int = MapCampCases._road(day0 + 480, 1000).pose_at(day0 + 400).size()
	TestFixtures.check(res, "foot draws nothing at the hall, a coach still does", hall == 0 and coach_hall == 1,
		"foot %d coach %d" % [hall, coach_hall])
	layer.push([] as Array[Dictionary])
	TestFixtures.check(res, "layer: an empty push clears the cards and frees the slots", cl.count() == 0
		and layer.walker_source().atlas.held() == 0, "")
	MapTestFixtures.drop(layer)


#The party picker reads no card hit: a walker under the cursor gives no party hover or click.
static func _case_card_hit(res: Dictionary) -> void:
	_reset_rows()
	var src: MapWalkerSource = MapWalkerSource.new()
	src.atlas = _atlas(ATLAS_SLOTS)
	src.build([_foot(true, MapVehicleConst.State.OUT, 0.0)] as Array[Dictionary], {})
	var p: MapCardPicker = MapCardPicker.new()
	p.spec = _spec()
	p.project = _project
	var picker: MapVehiclePicker = MapVehiclePicker.new()
	var box: Dictionary = {"hit": null}
	picker.hit_source = func(at: Vector2) -> Dictionary:
		return src.hit(p, at) if box["hit"] == null else box["hit"]
	var at: Vector2 = p.rect_of(src.cards()[1]).get_center()
	var walker: int = picker.hit(at)
	var card_seen: bool = not src.hit(p, at).is_empty()
	box["hit"] = {"entry_id": 4, "id": 2}
	var coach: int = picker.hit(at)
	box["hit"] = {"entry_id": 4, "id": 2, "gk": WALKER, "gid": 1}
	var tagged: int = picker.hit(at)
	box["hit"] = {}
	var none: int = picker.hit(at)
	TestFixtures.check(res, "vehicle picker hit: a card hit (gk) is no party, a vehicle hit keeps its entry_id",
		card_seen and walker == -1 and tagged == -1 and coach == 4 and none == -1,
		"walker %d tagged %d coach %d none %d" % [walker, tagged, coach, none])
	picker.free()
	p.free()


static func _case_atlas_keys(res: Dictionary) -> void:
	var a: MapCardAtlas = _atlas(3)
	var s0: int = a.acquire(10)
	var s1: int = a.acquire(11)
	var named: bool = a.key_of(s0) == 10 and a.key_of(s1) == 11
	var empty: bool = a.key_of(2) == null and a.key_of(-1) == null and a.key_of(99) == null
	a.release(11)
	var freed: bool = a.key_of(s1) == null
	var s2: int = a.acquire(14)
	TestFixtures.check(res, "atlas key_of: the key in a held slot, null for a free or out of range slot, the new key on reuse",
		named and empty and freed and s2 == s1 and a.key_of(s1) == 14, "%s %s %s slot %d key %s" % [named, empty, freed, s2,
		a.key_of(s1)])
	var o: Vector2i = a.cell_origin(s0, 0)
	var before: Color = a.image().get_pixel(o.x + 2, o.y + 2)
	a.source = func(_key: Variant) -> Array:
		var img: Image = Image.create_empty(32, 36, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 1.0, 1.0))
		return [img]
	a.refill()
	var after: Color = a.image().get_pixel(o.x + 2, o.y + 2)
	var o2: Vector2i = a.cell_origin(s2, 1)
	var second: Color = a.image().get_pixel(o2.x + 2, o2.y + 2)
	var spare: Color = a.image().get_pixel(a.cell_origin(2, 0).x + 2, a.cell_origin(2, 0).y + 2)
	TestFixtures.check(res, "atlas refill: every held slot fills again from source, a free slot stays clear",
		absf(before.b - 0.125) < 0.01 and is_equal_approx(after.b, 1.0) and is_equal_approx(second.b, 1.0)
		and after.r == 0.0 and spare.a == 0.0 and a.held() == 2, "before %s after %s spare %s" % [before, after, spare])


static func _party_at(at: Vector2, moving: bool, state: int, ck: float) -> Dictionary:
	var sp: float = MapMoverKinds.FOOT_SPACING_PX
	return _foot(moving, state, ck).merged({"img": at, "members": PackedVector3Array([Vector3(at.x, at.y, 0.0),
		Vector3(at.x - sp, at.y, 0.0), Vector3(at.x - 2.0 * sp, at.y, 0.0)])}, true)


static func _rig_camera(host: Node) -> MapCamera:
	var vp: SubViewport = SubViewport.new()
	vp.size = MapConst.RENDER_SIZE
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam: MapCamera = MapCamera.new()
	vp.add_child(cam)
	host.add_child(vp)
	cam.set_process(false)
	var field: Image = Image.create_empty(ceili(float(MapConst.IMG_W) / MapConst.GRID) + 1,
		ceili(float(MapConst.IMG_H) / MapConst.GRID) + 1, false, Image.FORMAT_RF)
	field.fill(Color(0.3, 0.0, 0.0))
	cam.field = field
	return cam


static func _aim(cam: MapCamera, at: Vector2, zoom: float) -> void:
	cam.start_zoom = zoom
	cam.set_target(at)
	cam.settle()
	cam.set_process(false)


#Screen rects of seated cards round fire for 2 to 5 mercs at 8 headings and 3 zooms: the count of intersecting pairs,
#the first few of them and the tightest gap in screen px per zoom.
static func _seat_overlaps(host: Node, s: MapCardSpec, fire: Vector2) -> Dictionary:
	var cam: MapCamera = _rig_camera(host)
	var p: MapCardPicker = MapCardPicker.new()
	p.spec = s
	p.project = func(w: Vector3) -> Variant: return MapCurve.screen_point(cam, w)
	var y: float = cam.ground_y(fire)
	var overlaps: int = 0
	var hits: Array[String] = []
	var gaps: Array[float] = []
	for z: float in [MapConst.ZOOM_MIN, MapConst.ZOOM_DEFAULT, MapConst.ZOOM_MAX]:
		_aim(cam, fire, z)
		var tight: float = INF
		for n: int in range(2, 6):
			for step: int in 8:
				var heading: float = deg_to_rad(45.0 * float(step))
				var members: PackedVector3Array = PackedVector3Array()
				var uids: PackedInt32Array = PackedInt32Array()
				for i: int in n:
					members.append(Vector3(fire.x, fire.y, heading))
					uids.append(i)
				var party: Dictionary = {"members": members, "uids": uids, "moving": false, "camp_k": 1.0,
					"heading": heading}
				var rects: Array[Rect2] = []
				for card: Dictionary in MapWalkerSource.cards_of(party, fire):
					card.merge({"slot": 0, "nb": 0, "y": y}, true)
					rects.append(p.rect_of(card))
				for i: int in n:
					for j: int in range(i + 1, n):
						var a: Rect2 = rects[i]
						var b: Rect2 = rects[j]
						var gap: float = maxf(maxf(b.position.x - a.end.x, a.position.x - b.end.x),
							maxf(b.position.y - a.end.y, a.position.y - b.end.y)) * float(MapView.LOW_SHRINK)
						tight = minf(tight, gap)
						if a.intersects(b) or a.size.x <= 0.0 or b.size.x <= 0.0:
							overlaps += 1
							if hits.size() < 3:
								hits.append("n %d heading %d seats %d,%d zoom %.2f" % [n, step * 45, i, j, z])
		gaps.append(snappedf(tight, 0.01))
	p.free()
	cam.get_parent().queue_free()
	return {"overlaps": overlaps, "hits": hits, "gaps": gaps}


#Look of a foot party: card size per zoom, hover growth, camp seats for 1 to 5 mercs, the paused clock and the stop.
static func _case_look(res: Dictionary, host: Node) -> void:
	_reset_rows()
	var s: MapCardSpec = _spec()
	var cam: MapCamera = _rig_camera(host)
	var at: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	var p: MapCardPicker = MapCardPicker.new()
	p.spec = s
	p.project = func(w: Vector3) -> Variant: return MapCurve.screen_point(cam, w)
	var card: Dictionary = MapWalkerSource.cards_of(_party_at(at, true, MapVehicleConst.State.OUT, 0.0))[0]
	card.merge({"slot": 0, "nb": 0, "y": cam.ground_y(at)}, true)
	var cell: Vector2 = Vector2(s.cell_size)
	var per: Array[float] = []
	for z: float in [MapConst.ZOOM_MIN, MapConst.ZOOM_DEFAULT, MapConst.ZOOM_MAX]:
		_aim(cam, at, z)
		var r: Rect2 = p.rect_of(card)
		var screen: Vector2 = r.size * float(MapView.LOW_SHRINK)
		per.append(screen.y / cell.y)
	var ordered: bool = (per[0] < per[1] and per[1] < per[2]) or (per[0] > per[1] and per[1] > per[2])
	TestFixtures.check(res, "zoom: the card has a screen rect at every zoom and its texel size follows the zoom",
		per[0] > 0.0 and ordered, "%s" % [per])
	_aim(cam, at, MapConst.ZOOM_DEFAULT)
	var base: Rect2 = p.rect_of(card)
	var hl: MapHighlight = MapHighlight.new()
	hl.set_hover(WALKER, 1)
	var ms: int = hl.hover_ms(WALKER)
	var steps: Array[String] = []
	var dt: float = 0.02
	for _i: int in ceili(float(ms) / 1000.0 / dt) + 2:
		hl.step(dt)
		steps.append("%.3f" % s.grow(MapGroupState.get_channel(WALKER, 1, MapGroupState.CH_HIGHLIGHT)))
	var grown: Rect2 = p.rect_of(card)
	TestFixtures.check(res, "hover: the card grows to 2x over the ease", is_equal_approx(s.hover_scale, 2.0)
		and steps[steps.size() - 1] == "2.000" and float(steps[0]) < 2.0 and base.size.y > 0.0
		and absf(grown.size.y / base.size.y - 2.0) < 0.05, "steps %s" % [steps])
	hl.clear()
	for _i: int in 100:
		hl.step(dt)
	hl.free()
	p.free()
	cam.get_parent().queue_free()
	var fire: Vector2 = at + Vector2(0.0, 6.0 * MapCardSpec.WALKER_SCALE)
	var seats: Array[String] = []
	var facing: bool = true
	for c: Dictionary in MapWalkerSource.cards_of(_party_at(at, false, MapVehicleConst.State.OUT, 1.0), fire):
		var off: Vector2 = (c["img"] as Vector2) - fire
		facing = facing and bool(c.get("seated", false)) and cos(float(c["heading"]) - (-off).angle()) > 0.999
		seats.append("(%.2f, %.2f) facing %.1f deg" % [off.x, off.y, rad_to_deg(float(c["heading"]))])
	TestFixtures.check(res, "night camp: three seats round the fire, each facing it", seats.size() == 3 and facing,
		", ".join(seats))
	var width: float = s.card_size.x / MapConst.WORLD_PER_PX
	var apart: bool = MapWalkerSource.RING_PX >= width * 0.5
	var gaps: Array[String] = []
	for n: int in range(1, 6):
		var near: float = INF
		for i: int in n:
			var at_i: Vector2 = MapWalkerSource.seat_of(fire, i, n, 0.0)
			for j: int in range(i + 1, n):
				near = minf(near, at_i.distance_to(MapWalkerSource.seat_of(fire, j, n, 0.0)))
		apart = apart and near >= width
		gaps.append("%d: %s" % [n, "%.2f" % near if n > 1 else "-"])
	TestFixtures.check(res, "night camp: seats of 1 to 5 mercs sit a seated card width apart on the ground, clear of the fire",
		apart, "width %.2f ring %.2f spacing %s" % [width, MapWalkerSource.RING_PX, ", ".join(gaps)])
	var screen: Dictionary = _seat_overlaps(host, s, fire)
	TestFixtures.check(res, "night camp: seated cards of 2 to 5 mercs never overlap on screen at 8 headings and 3 zooms",
		int(screen["overlaps"]) == 0, "overlaps %d %s; tightest gap per zoom %s" % [int(screen["overlaps"]),
		", ".join(screen["hits"]), str(screen["gaps"])])
	var layer: MapCardLayer = MapCardLayer.new()
	layer.setup(s, _atlas(4))
	layer.set_clock_running(false)
	for _i: int in ceili(float(s.rest_ms) / 1000.0 / DT) + 5:
		layer.step(DT)
	var mat: ShaderMaterial = layer.material()
	var m: RegExMatch = RegEx.create_from_string("BREATHE_S = ([0-9.]+)").search(s.shader.code)
	var period: float = float(m.get_string(1)) if m != null else 0.0
	var breathe: float = float(mat.get_shader_parameter(&"breathe"))
	var amp: float = layer.wobble_amp()
	TestFixtures.check(res, "paused: the wobble rests at 0 and the breathe runs", amp == 0.0
		and float(mat.get_shader_parameter(&"clock_running")) == 0.0 and breathe > 0.0 and period > 0.0,
		"amp %.3f breathe %.3f period %.2f" % [amp, breathe, period])
	layer.free()
	var flags: Array[String] = []
	var still: bool = true
	var stopped: Array[Dictionary] = MapWalkerSource.cards_of(_party_at(at, false, MapVehicleConst.State.AT_TARGET, 0.0))
	for i: int in stopped.size():
		var w: int = MapCardLayer.bits(stopped[i], s, false)
		var moving: bool = (w & MapCardLayer.BIT_MOVING) != 0
		var standing: bool = (w & MapCardLayer.BIT_STILL) != 0
		var seated: bool = (w & MapCardLayer.BIT_SEATED) != 0
		still = still and not moving and standing and not seated
		flags.append("moving %d still %d seated %d" % [int(moving), int(standing), int(seated)])
	TestFixtures.check(res, "stopped at the target: still bit set, moving and seated clear", stopped.size() == 3 and still,
		" | ".join(flags))
	_reset_rows()
