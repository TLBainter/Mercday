class_name MapVehicleLayer extends Node3D
#One MultiMesh per kit frame and livery via a MapInstanceLayer; team, coach and cars trail the pose front (img).
#An airship flies at the pose alt_y, rolled by the pose bank; one standing at a dock (pose air_state hover) queues both prop
#frames on a hover material, and the shader shows one of them and sways it round the pose point.
#Merc and ambient coaches halted at night camp: the rig sets the camp in an L beside the road with a campfire kit and a
#night fire card.
#Kinds drawn by cards (MapMoverKinds.cards) go to a MapCardLayer child through a MapWalkerSource; a camped party sits
#round one fire beside the road, with the same kit, fire card and camp points as a coach camp.
#A pose flagged hidden (a night halt in or beside a city) draws nothing.

const SHADER: String = "res://Scripts/Map/Shaders/map_vehicle.gdshader"
const KP: float = MapTrainConsist.KP
const GAP: float = MapTrainConsist.GAP
const TEAM_BACK: float = MapCoachTow.TEAM_BACK
const COACH_BACK: float = MapCoachTow.COACH_BACK
const HORSE_SIDE: float = 0.85 * KP
const TRAIN: Array[StringName] = MapTrainConsist.CARS
const LEN: Dictionary = MapTrainConsist.LEN
const STACK_FWD: float = 4.0 * KP
const STACK_UP: float = 7.3 * 1.6
#Car class per TRAIN slot for the shader bogie half length: 1 = 13 long, 2 = 11, 3 = 10.
const CLASS: PackedInt32Array = [1, 1, 2, 2, 3]
#Odometer wrap: a whole even number of horse (1.7 px) and wheel (2 px) frames.
const ODO_WRAP: float = 4080.0
#Airship prop frame flips every this many px flown.
const PROP_PX: float = 0.5
const CAMP_DY_MAX: float = MapConst.TERRACE * MapConst.HEIGHT_SCALE + 0.01
const FIRE_BOX: Vector2 = Vector2(1.9 * PixelPrim.K / FireCards.BRAZIER_W, 4.0 * PixelPrim.KY / FireCards.BRAZIER_H)
const WALKER_SHADER: String = "res://Scripts/Map/Shaders/map_walker.gdshader"
#Party fire candidates in image px for the 4 unit card, scaled by MapCardSpec.WALKER_SCALE: x to y across the road in
#STEP steps on each side, each at 0 and +-ALONG along the heading.
const PARTY_FIRE_PX: Vector2 = Vector2(6.0, 16.0)
const PARTY_FIRE_STEP: float = 2.0
const PARTY_FIRE_ALONG: float = 4.0
#Wider party fire ring in image px, scaled like PARTY_FIRE_PX, tried by a halt inside a rail run when no spot of the
#base ring is clear.
const PARTY_FIRE_WIDE_PX: Vector2 = Vector2(18.0, 24.0)
#Least distance in image px, scaled by MapCardSpec.WALKER_SCALE, from the fire or a seat of a party halted inside a rail
#run to a rail cell.
const RAIL_CAMP_MARGIN_PX: float = 6.0

static var _party_offsets: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
static var _party_wide: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]

#Ground y at an image point (MapPicker.surface_y); unset puts vehicles on the water plane.
var ground: Callable = Callable()
#Bridge deck and rail heights by kind (MapVehicleGround); null keeps every vehicle on ground.
var decks: MapVehicleGround = null
var _inst: MapInstanceLayer = null
var _meshes: Dictionary = {}
var _mats: Dictionary = {}
var _atlas: PixelAtlas = null
var _shader: Shader = null
var _window: Rect2 = Rect2()
var _odo: Dictionary = {}
var _bufs: Dictionary = {}
var _stacks: PackedVector3Array = PackedVector3Array()
var _hovers: int = 0
var _fires_inst: MapInstanceLayer = null
var _camps: PackedVector2Array = PackedVector2Array()
var _camps_all: PackedVector2Array = PackedVector2Array()
var _flame: AABB = AABB()
var _river: Image = null
#Baked rail mask set in setup; a camp sample point on rail is refused. Null skips the check.
var rail: Image = null
#Baked trail and pond masks set in setup; a camp sample point on either is refused. Null skips the check.
var trail: Image = null
var pond: Image = null
#Level byte at an image point; unset reads MapData.level_at_img.
var level: Callable = Callable()
#Camp placements by pose key; a push over this size drops the keys of camps it does not carry.
var camp_cache_max: int = 4096
var _camp_cache: Dictionary = {}
var _camp_shape: Dictionary = MapCoachTow.camp_shape()
var _tow: MapCoachTow = MapCoachTow.new()
#The last pushed poses and which of them lay in the window, one byte each.
var _pushed: Array[Dictionary] = []
var _pushed_in: PackedByteArray = PackedByteArray()
var _walkers: MapCardLayer = null
var _walk_src: MapWalkerSource = null

func setup(kits_dir: String) -> bool:
	_meshes.clear()
	_mats.clear()
	_bufs = {&"fire_brazier": []}
	for id: String in PixelKitVehicles.ids():
		var path: String = kits_dir.path_join(id.replace("#", "_") + ".res")
		if ResourceLoader.exists(path) and load(path) is Mesh:
			_meshes[StringName(id)] = load(path)
	_shader = load(SHADER) as Shader
	_atlas = PixelAtlas.new()
	_atlas.json_path = PixelKitVehicles.ATLAS_JSON
	_atlas.reload()
	if _inst == null:
		_inst = MapInstanceLayer.new()
		_inst.name = "Instances"
		add_child(_inst)
		_fires_inst = MapInstanceLayer.new()
		_fires_inst.name = "CampFires"
		add_child(_fires_inst)
		#The rig's window already carries the view distance margin, so the inner windows take it as is.
		_inst.window_margin_px = 0.0
		_fires_inst.window_margin_px = 0.0
	_inst.setup(_meshes, material_for("merc"))
	_flame = (_meshes[&"campfire"] as Mesh).get_aabb() if _meshes.has(&"campfire") else AABB()
	var card: ShaderMaterial = ShaderMaterial.new()
	card.shader = load(MapInstanceLayer.SPRITE_SHADER) as Shader
	var st: SurfaceTool = SurfaceTool.new()
	st.append_from(FireCards.brazier(), 0, Transform3D.IDENTITY.scaled(Vector3(FIRE_BOX.x, FIRE_BOX.y, FIRE_BOX.x))
			.translated(Vector3.UP * (_flame.end.y - FIRE_BOX.y * FireCards.BRAZIER_H)))
	_fires_inst.setup({&"fire_brazier": st.commit()}, card)
	var river: String = MapData.BAKED_DIR + "river_mask.res"
	_river = load(river) as Image if ResourceLoader.exists(river) else null
	rail = MapData.baked_image(&"rail_mask")
	trail = MapData.baked_image(&"trail_mask")
	pond = MapData.baked_image(&"pond_mask")
	if _walkers == null:
		_walkers = MapCardLayer.new()
		_walkers.name = "Walkers"
		add_child(_walkers)
		_walk_src = MapWalkerSource.new()
		_walk_src.atlas = MapCardAtlas.new()
		_walk_src.y_of = _vy
		_walk_src.atlas.capacity = MapVehicleConst.MERC_FOOT_CAP * ContractView.MERC_CAP
		_walkers.setup(walker_spec(), _walk_src.atlas)
	clear_camp_cache()
	return _shader != null and _meshes.size() == PixelKitVehicles.ids().size()

func mesh(id: StringName) -> Mesh: return _meshes.get(id) as Mesh

#The card layer of the kinds drawn by cards; null before setup.
func walkers() -> MapCardLayer: return _walkers
func walker_source() -> MapWalkerSource: return _walk_src

static func walker_spec() -> MapCardSpec:
	var s: MapCardSpec = MapCardSpec.new()
	s.pose_kind = &"foot"
	s.group_kind = MapGroupState.Kind.WALKER
	s.card_size = MapCardSpec.WALKER_SIZE
	s.shader = load(WALKER_SHADER) as Shader
	s.camp_ring_radius = MapWalkerSource.RING_PX
	return s

#hover_frame 0 or 1 is the prop frame of a hovering airship mesh; -1 draws the vehicle as posed.
func material_for(livery: String, smoke: bool = false, train: bool = false, hover_frame: int = -1) -> ShaderMaterial:
	var key: String = "|smoke" if smoke else livery + ("|train" if train else "")
	if hover_frame >= 0:
		key += "|hover%d" % hover_frame
	if _mats.has(key):
		return _mats[key]
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader
	var atlas: PixelAtlas = PixelAtlas.load_default() if livery == "camp" else _atlas
	if atlas != null:
		mat.set_shader_parameter(&"vehicle_atlas", atlas.texture)
		mat.set_shader_parameter(&"vehicle_light", atlas.light)
		mat.set_shader_parameter(&"mane_offsets", PixelKitVehicles.hm_offsets(_atlas))
	var lc: Array = MapVehicleConst.livery_colors(livery)
	mat.set_shader_parameter(&"livery_body", lc[0])
	mat.set_shader_parameter(&"livery_trim", lc[1])
	mat.set_shader_parameter(&"smoke", smoke)
	mat.set_shader_parameter(&"train", train)
	mat.set_shader_parameter(&"air_hover_frame", hover_frame)
	_mats[key] = mat
	return mat

#r is the rig window in image px (view rect plus the view distance margin); trains keep a margin so trailing cars stay drawn.
#Returns true when the window holds a different set of the last pushed poses, so a push would draw something else.
func set_window(r: Rect2) -> bool:
	if not r.has_area():
		return false
	_window = r.grow(MapVehicleConst.TRAIN_MARGIN_PX)
	if _inst != null:
		_inst.set_window(r)
		_fires_inst.set_window(r)
	return _in_mask(_pushed) != _pushed_in

func _in_mask(poses: Array[Dictionary]) -> PackedByteArray:
	var m: PackedByteArray = PackedByteArray()
	m.resize(poses.size())
	for i: int in poses.size():
		m[i] = 1 if not _window.has_area() or _window.has_point(poses[i]["img"]) else 0
	return m

#Engine stacks of the moving trains from the last push: x, y image px, z world y.
func stacks() -> PackedVector3Array: return _stacks
func camps() -> PackedVector2Array: return _camps
func camps_all() -> PackedVector2Array: return _camps_all
#Hovering airships inside the window at the last push.
func hovers() -> int: return _hovers

#An airship standing at a dock.
static func is_hover(p: Dictionary) -> bool:
	var standing: bool = int(p.get("air_state", -1)) == AirshipTimeline.State.HOVER and not bool(p.get("moving", false))
	return standing and StringName(p.get("kind", &"")) == &"airship"

#A coach halted on the road: a merc coach out or back, or an ambient coach whose pose carries night_halt.
static func is_camp(p: Dictionary) -> bool:
	if StringName(p.get("kind", &"")) != &"coach" or bool(p.get("moving", true)):
		return false
	if bool(p.get("night_halt", false)):
		return true
	return int(p.get("entry_id", -1)) >= 0 and int(p.get("state", -1)) in [MapVehicleConst.State.OUT, MapVehicleConst.State.BACK]

#A party of a kind drawn by cards, halted on the night plan.
static func is_party_camp(p: Dictionary) -> bool:
	var kind: StringName = StringName(p.get("kind", &""))
	var halted: bool = not bool(p.get("moving", true)) and float(p.get("camp_k", 0.0)) > 0.0
	return halted and MapMoverKinds.cards(kind) and MapMoverKinds.camps(kind)

func push(poses: Array[Dictionary]) -> void:
	if _inst == null:
		return
	for model: StringName in _bufs:
		(_bufs[model] as Array).clear()
	_stacks = PackedVector3Array()
	_hovers = 0
	_camps = PackedVector2Array()
	_camps_all = PackedVector2Array()
	_pushed = poses
	_pushed_in = _in_mask(poses)
	_tow.begin()
	if _camp_cache.size() > camp_cache_max:
		var live: Dictionary = {}
		for p: Dictionary in poses:
			if is_camp(p) or is_party_camp(p):
				live[_camp_key(p)] = true
		for key: Vector4 in _camp_cache.keys():
			if not live.has(key):
				_camp_cache.erase(key)
	var party: Array[Dictionary] = []
	var fires: Dictionary = {}
	for p: Dictionary in poses:
		if bool(p.get("hidden", false)):
			continue
		var img: Vector2 = p["img"]
		var kind: StringName = StringName(p.get("kind", &"coach"))
		if MapMoverKinds.cards(kind):
			_party(p, party, fires)
			continue
		if not MapMoverKinds.has(kind):
			continue
		var camp: Dictionary = _camp_place(p) if is_camp(p) else {}
		if not camp.is_empty() and float(p.get("camp_k", 1.0)) >= 1.0:
			_camps_all.append(camp["fire"])
		if _window.has_area() and not _window.has_point(img):
			continue
		var id: int = int(p.get("id", 0))
		var dist: float = _odometer(id, img)
		var custom: Color = Color(0.0, MapGroupState.Kind.VEHICLE, mini(id + 1, 255), 0.0) / 255.0
		var liv: String = str(p.get("livery", "merc"))
		if kind == &"train":
			_train(p, custom, liv, int(floor(dist / 2.0)) & 1)
		elif kind == &"airship":
			_airship(p, custom, liv, dist)
		else:
			var hf: int = (int(floor(dist / 1.7)) & 1) if bool(p.get("moving", false)) else 2
			_coach(p, custom, liv, hf, id, camp)
	_tow.sweep()
	for model: StringName in _bufs:
		var list: Array = _bufs[model]
		var buf: PackedFloat32Array = PackedFloat32Array(list)
		buf.resize(maxi(4, nearest_po2(list.size() >> 4)) * 16)
		(_fires_inst if model == &"fire_brazier" else _inst).set_poses(model, buf, list.size() >> 4)
	if _walkers != null:
		_walkers.ground = ground
		_walkers.push(_walk_src.build(party, fires), _window)

#Queues airship p at its alt_y: the prop frame of the distance flown, or both frames of a hover on the hover material.
func _airship(p: Dictionary, custom: Color, liv: String, dist: float) -> void:
	var hover: bool = is_hover(p)
	var frames: Array[int] = [0, 1]
	if not hover:
		frames = [(int(floor(dist / PROP_PX)) & 1) if bool(p.get("moving", false)) else 0]
	_hovers += 1 if hover else 0
	for frame: int in frames:
		var model: StringName = StringName("vh_airship#%d|%s%s" % [frame, liv, "|hover" if hover else ""])
		if hover and not _bufs.has(model):
			_bufs[model] = []
			_inst.set_material(model, material_for(liv, false, false, frame))
		_add(model, liv, p["img"], float(p["heading"]), custom, Vector3(1, 1, 0), 0.0,
				float(p.get("alt_y", MapVehicleConst.AIRSHIP_ALT_Y)), -1, float(p.get("bank", 0.0)))

#Queues party p for the card layer; a camped party gets its fire, and at full camp_k its kit, fire card and camp points.
func _party(p: Dictionary, party: Array[Dictionary], fires: Dictionary) -> void:
	party.append(p)
	if not is_party_camp(p):
		return
	var place: Dictionary = _party_place(p)
	if place.is_empty():
		return
	var id: int = int(p.get("id", 0))
	var fire: Vector2 = place["fire"]
	fires[id] = fire
	if float(p.get("camp_k", 1.0)) < 1.0:
		return
	_camps_all.append(fire)
	if _window.has_area() and not _window.has_point(p["img"]):
		return
	var h: float = float(p["heading"])
	_emit_camp(fire, h, h, Color(0.0, MapGroupState.Kind.VEHICLE, 0.0, 0.0) / 255.0, id, MapCardSpec.WALKER_SCALE)

#Party fire offsets in image px (across the road toward side first, along the heading), nearest first; a tie keeps the
#first side, then no along offset, then ahead. _party_place lays them round the halt and round each rail slide anchor.
static func party_fire_offsets(first: float) -> PackedVector2Array:
	var side_key: int = 0 if first > 0.0 else 1
	if _party_offsets[side_key].is_empty():
		_party_offsets[side_key] = _build_party_offsets(1.0 if side_key == 0 else -1.0, PARTY_FIRE_PX)
	return _party_offsets[side_key]

#party_fire_offsets over the PARTY_FIRE_WIDE_PX ring.
static func party_wide_offsets(first: float) -> PackedVector2Array:
	var side_key: int = 0 if first > 0.0 else 1
	if _party_wide[side_key].is_empty():
		_party_wide[side_key] = _build_party_offsets(1.0 if side_key == 0 else -1.0, PARTY_FIRE_WIDE_PX)
	return _party_wide[side_key]

static func _build_party_offsets(first: float, ring: Vector2) -> PackedVector2Array:
	var keyed: Array[Vector3] = []
	var steps: int = roundi((ring.y - ring.x) / PARTY_FIRE_STEP)
	for s: int in steps + 1:
		var d: float = (ring.x + PARTY_FIRE_STEP * s) * MapCardSpec.WALKER_SCALE
		for side: float in [first, -first]:
			for a: float in [0.0, PARTY_FIRE_ALONG, -PARTY_FIRE_ALONG]:
				keyed.append(Vector3(side * d, a * MapCardSpec.WALKER_SCALE, keyed.size()))
	keyed.sort_custom(func(u: Vector3, v: Vector3) -> bool:
		var lu: float = Vector2(u.x, u.y).length()
		var lv: float = Vector2(v.x, v.y).length()
		return lu < lv - 0.0001 or (absf(lu - lv) <= 0.0001 and u.z < v.z))
	var out: PackedVector2Array = PackedVector2Array()
	for k: Vector3 in keyed:
		out.append(Vector2(k.x, k.y))
	return out

#Cached party fire ({fire}, plus trail true when only a trail spot was clear), or a search whose result ({} for a skip)
#is cached. Spots on trails are tried only when no other spot in range is clear. A halt inside a rail run (pose rail_camp)
#also tries the wide ring after the base ring, off-trail spots of both first, and keeps fire and seats RAIL_CAMP_MARGIN_PX
#off rails; with no such spot it runs the same search round each pose rail_slide anchor in order, rings turned to the
#anchor heading, and the first clear spot adds slid true and the anchor; with none anywhere the halt has no camp. Fire
#and seats stay off city and capital texels on every path.
func _party_place(p: Dictionary) -> Dictionary:
	var key: Vector4 = _camp_key(p)
	if _camp_cache.has(key):
		return _camp_cache[key]
	var img: Vector2 = p["img"]
	var h: float = float(p["heading"])
	var n: int = (p.get("members", PackedVector3Array()) as PackedVector3Array).size()
	var first: float = 1.0 if (int(p.get("id", 0)) & 1) == 0 else -1.0
	var head_y: float = _ground_y(img) if ground.is_valid() else 0.0
	var rail_run: bool = bool(p.get("rail_camp", false))
	var margin: float = RAIL_CAMP_MARGIN_PX * MapCardSpec.WALKER_SCALE if rail_run else 0.0
	var rings: Array[PackedVector2Array] = [party_fire_offsets(first)]
	if rail_run:
		rings.append(party_wide_offsets(first))
	var found: Dictionary = _ring_search(img, h, h, n, head_y, margin, rings)
	if found.is_empty() and rail_run:
		for a: Vector3 in p.get("rail_slide", PackedVector3Array()) as PackedVector3Array:
			var at: Vector2 = Vector2(a.x, a.y)
			found = _ring_search(at, a.z, h, n, head_y, margin, rings)
			if not found.is_empty():
				found["slid"] = true
				found["anchor"] = at
				break
	_camp_cache[key] = found
	return found

#First clear party fire round img over rings ({fire}, plus trail true for a trail spot), or {}: offsets turned to
#ring_heading, off-trail spots of every ring before trail spots, the fire and n seats at seat_heading margin off rails
#and off city and capital texels.
func _ring_search(img: Vector2, ring_heading: float, seat_heading: float, n: int, head_y: float, margin: float,
		rings: Array[PackedVector2Array]) -> Dictionary:
	var across: Vector2 = Vector2.from_angle(ring_heading + PI / 2.0)
	var ahead: Vector2 = Vector2.from_angle(ring_heading)
	var towns: MapSettlements = MapSettlements.load_default()
	for on_trail: bool in [false, true]:
		for offsets: PackedVector2Array in rings:
			for o: Vector2 in offsets:
				var fire: Vector2 = img + across * o.x + ahead * o.y
				var ok: bool = _camp_clear(fire, head_y, on_trail, margin) and towns.town_at(fire) < 0
				for i: int in n:
					var seat: Vector2 = MapWalkerSource.seat_of(fire, i, n, seat_heading)
					ok = ok and _camp_clear(seat, head_y, on_trail, margin) and towns.town_at(seat) < 0
				if ok:
					return {"fire": fire, "trail": true} if on_trail else {"fire": fire}
	return {}

func clear_camp_cache() -> void:
	_camp_cache.clear()

#The cached camp placement for the pose, or {} when it is skipped or not searched yet.
func camp_layout(p: Dictionary) -> Dictionary:
	return _camp_cache.get(_camp_key(p), {})

func camp_cached(p: Dictionary) -> bool:
	return _camp_cache.has(_camp_key(p))

func _camp_key(p: Dictionary) -> Vector4:
	var img: Vector2 = p["img"]
	return Vector4(float(p.get("id", 0)), img.x, img.y, float(p["heading"]))

#Cached placement, or a search of every camp tier in order whose result ({} for a skip) is cached under the pose key;
#the compact tier tests its coach box points with trail cells allowed. The pose img is never moved.
func _camp_place(p: Dictionary) -> Dictionary:
	var key: Vector4 = _camp_key(p)
	if _camp_cache.has(key):
		return _camp_cache[key]
	var img: Vector2 = p["img"]
	var first: float = 1.0 if (int(p.get("id", 0)) & 1) == 0 else -1.0
	var head_y: float = _ground_y(img) if ground.is_valid() else 0.0
	var found: Dictionary = MapCampLayout.find(img, float(p["heading"]), first, _camp_shape, _camp_clear.bind(head_y),
			_camp_clear_on_trail.bind(head_y))
	_camp_cache[key] = found["place"]
	return found["place"]

#A camp sample point off trails (unless on_trail), ponds, water, rivers, rails (and rail_margin px off any rail cell)
#and bridge decks, within a terrace of the head ground.
func _camp_clear(q: Vector2, head_y: float, on_trail: bool = false, rail_margin: float = 0.0) -> bool:
	if not on_trail and trail != null and MapPicker.sample(trail, q) != 0:
		return false
	if pond != null and MapPicker.sample(pond, q) != 0:
		return false
	var lv: int = int(level.call(q)) if level.is_valid() else MapData.level_at_img(q)
	if (lv & 63) < MapConst.LEVEL_SHORE:
		return false
	if ground.is_valid():
		var y: float = _ground_y(q)
		if y <= MapSpace.height_to_y(MapConst.WATER_H) + 0.05 or absf(y - head_y) > CAMP_DY_MAX:
			return false
	if _river != null and MapPicker.sample(_river, q) != 0:
		return false
	if rail != null and (MapPicker.sample(rail, q) != 0 or (rail_margin > 0.0 and _rail_near(q, rail_margin))):
		return false
	return decks == null or decks.deck_y(q) == -INF

#_camp_clear with trail cells allowed, for the coach box of the compact camp tier.
func _camp_clear_on_trail(q: Vector2, head_y: float) -> bool:
	return _camp_clear(q, head_y, true)

#True when a nonzero rail cell lies closer than r image px to q.
func _rail_near(q: Vector2, r: float) -> bool:
	var sx: float = float(rail.get_width()) / float(MapConst.IMG_W)
	var sy: float = float(rail.get_height()) / float(MapConst.IMG_H)
	var x0: int = maxi(floori((q.x - r) * sx), 0)
	var x1: int = mini(floori((q.x + r) * sx), rail.get_width() - 1)
	var y0: int = maxi(floori((q.y - r) * sy), 0)
	var y1: int = mini(floori((q.y + r) * sy), rail.get_height() - 1)
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			if rail.get_pixel(x, y).r8 == 0:
				continue
			var cell: Rect2 = Rect2(float(x) / sx, float(y) / sy, 1.0 / sx, 1.0 / sy)
			var d: Vector2 = Vector2(maxf(maxf(cell.position.x - q.x, 0.0), q.x - cell.end.x),
				maxf(maxf(cell.position.y - q.y, 0.0), q.y - cell.end.y))
			if d.length() < r:
				return true
	return false

func _coach(p: Dictionary, custom: Color, liv: String, hf: int, id: int, camp: Dictionary) -> void:
	var h: float = float(p["heading"])
	var ck: float = clampf(float(p.get("camp_k", 1.0)), 0.0, 1.0) if not camp.is_empty() else 0.0
	var lay: Dictionary = _tow.step(id, p["img"], h, bool(p.get("moving", false)))
	var body: Vector2 = lay["coach"]
	var team: Vector2 = lay["team"]
	var bh: float = float(lay["coach_heading"])
	var th: float = float(lay["team_heading"])
	if ck > 0.0:
		body = body.lerp(camp["coach"], ck)
		team = team.lerp(camp["team"], ck)
		bh = lerp_angle(bh, float(camp["coach_heading"]), ck)
		th = lerp_angle(th, float(camp["team_heading"]), ck)
	_add(StringName("vh_coach|" + liv), liv, body, bh, custom, Vector3(1, 1, 0), 0.0, _vy(body, &"coach"))
	_add(&"vh_team_bar", "", team, th, custom, Vector3(1, 1, 0), 0.0, _vy(team, &"coach"))
	var perp: Vector2 = Vector2.from_angle(th + PI / 2.0)
	for k: int in 2:
		var f: int = hf if hf == 2 or k == 0 else 1 - hf
		var w: Color = Color(custom.r, custom.g, custom.b, float(f | ((id * 5 + k * 4) % 9) << 2 | ((id * 3 + k) % 4) << 6) / 255.0)
		var hp: Vector2 = team + perp * HORSE_SIDE * (1.0 if k == 0 else -1.0)
		_add(StringName("vh_horse#%d" % f), "", hp, th, w, Vector3(1, 1, 0), 0.0, _vy(hp, &"coach"))
	if not camp.is_empty() and ck >= 1.0:
		_emit_camp(camp["fire"], float(camp["coach_heading"]), h, custom, id)

#A camp point at fire with its campfire kit turned to kh and its fire card at heading h, both scaled by s.
func _emit_camp(fire: Vector2, kh: float, h: float, custom: Color, id: int, s: float = 1.0) -> void:
	_camps.append(fire)
	var kit: Vector2 = fire - Vector2(_flame.get_center().x, _flame.get_center().z).rotated(kh) * s
	_add(&"campfire|camp", "camp", kit, kh, custom, Vector3(s, s, _ground_y(fire) - _ground_y(kit)))
	_add(&"fire_brazier", "", fire, h, Color(MapData.lift_byte_at_img(fire), MapGroupState.Kind.VEHICLE, 0, id % 4) / 255.0,
			Vector3(s, s, 0.0))

#Cars come from the pose "cars" (MapTrainConsist.place, image px); a pose without them trails straight back. With
#"bogies" a car centres on its bogie chord, yaws along it and pitches by the rail y at both bogies.
func _train(p: Dictionary, custom: Color, liv: String, wf: int) -> void:
	var cars: PackedVector3Array = p.get("cars", PackedVector3Array())
	var bog: PackedVector4Array = p.get("bogies", PackedVector4Array())
	for i: int in TRAIN.size():
		var at: Vector3 = cars[i] if i < cars.size() else _behind(p, MapTrainConsist.offset_px(i))
		var f: Vector2 = Vector2(at.x, at.y) if i >= bog.size() else Vector2(bog[i].x, bog[i].y)
		var b: Vector2 = Vector2(at.x, at.y) if i >= bog.size() else Vector2(bog[i].z, bog[i].w)
		var centre: Vector2 = (f + b) * 0.5
		var chord: float = f.distance_to(b)
		var yaw: float = atan2(f.y - b.y, f.x - b.x) if chord > 0.01 else at.z
		var yf: float = _vy(f, &"train")
		var yb: float = _vy(b, &"train")
		var pitch: float = clampf(atan2(yf - yb, chord), -MapTrainConsist.MAX_PITCH, MapTrainConsist.MAX_PITCH) \
				if chord > 0.01 else 0.0
		var rear: int = MapData.lift_byte_at_img(b)
		custom.a = float(wf | (CLASS[i] << 1) | ((rear & 15) << 3) | ((rear >> 7) << 7)) / 255.0
		_add(StringName("vh_%s#%d|%s" % [TRAIN[i], wf, liv]), liv, centre, yaw, custom, Vector3(1, 1, 0), pitch,
				(yf + yb) * 0.5, MapData.lift_byte_at_img(f))
		if i == 0 and bool(p.get("moving", false)):
			var sp: Vector2 = centre + Vector2.from_angle(yaw) * STACK_FWD
			_stacks.append(Vector3(sp.x, sp.y, _vy(sp, &"train") + STACK_UP))

#Image px and heading of the point d px straight behind the pose front (no rail; also read by the vehicle lift test).
func _behind(p: Dictionary, d: float) -> Vector3:
	var img: Vector2 = p["img"]
	var h: float = float(p["heading"])
	return Vector3(img.x - cos(h) * d, img.y - sin(h) * d, h)

#Distance moved per pose id in px, for the horse and wheel frames; a jump over 40 px adds nothing.
func _odometer(id: int, img: Vector2) -> float:
	var o: Vector3 = _odo.get(id, Vector3(img.x, img.y, 0.0))
	var d: float = img.distance_to(Vector2(o.x, o.y))
	var dist: float = fmod(o.z + (d if d < 40.0 else 0.0), ODO_WRAP)
	_odo[id] = Vector3(img.x, img.y, dist)
	return dist

#pitch: about local z, front up when positive; roll: about local x, top toward local +z when positive; y NAN takes the
#ground plus s.z; nb < 0 takes the nation byte at img.
func _add(model: StringName, livery: String, img: Vector2, h: float, custom: Color, s: Vector3 = Vector3(1, 1, 0),
		pitch: float = 0.0, y: float = NAN, nb: int = -1, roll: float = 0.0) -> void:
	if not _bufs.has(model):
		_bufs[model] = []
		var train: bool = String(model).begins_with("vh_") and TRAIN.has(StringName(String(model).substr(3).get_slice("#", 0)))
		_inst.set_material(model, material_for(livery, false, train) if livery != "" else null)
	var o: Vector3 = MapSpace.img_to_world(img, _ground_y(img) + s.z if is_nan(y) else y)
	var byte: int = MapData.lift_byte_at_img(img) if nb < 0 else nb
	(_bufs[model] as Array).append_array(MapInstancePack.pose16(o, h, Vector2(s.x, s.y), pitch, roll, byte, custom))

func _ground_y(img: Vector2) -> float:
	return MapSpace.ground_y(ground, img)

func _vy(img: Vector2, kind: StringName) -> float:
	return MapVehicleGround.lift(decks, img, kind, _ground_y(img))
