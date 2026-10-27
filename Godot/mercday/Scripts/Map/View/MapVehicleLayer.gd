class_name MapVehicleLayer extends Node3D
#One MultiMesh per kit frame and livery via a MapInstanceLayer; team, coach and cars trail the pose front (img).
#Merc coaches halted at night camp: the rig sidesteps off the road beside a campfire kit and a night fire card.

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
const CAMP_SIDE_PX: float = 7.0
const CAMP_FIRE_PX: float = 6.0
const CAMP_DY_MAX: float = MapConst.TERRACE * MapConst.HEIGHT_SCALE + 0.01
const FIRE_BOX: Vector2 = Vector2(1.9 * PixelPrim.K / FireCards.BRAZIER_W, 4.0 * PixelPrim.KY / FireCards.BRAZIER_H)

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
var _fires_inst: MapInstanceLayer = null
var _camps: PackedVector2Array = PackedVector2Array()
var _camps_all: PackedVector2Array = PackedVector2Array()
var _flame: AABB = AABB()
var _river: Image = null
var _tow: MapCoachTow = MapCoachTow.new()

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
	return _shader != null and _meshes.size() == PixelKitVehicles.ids().size()

func mesh(id: StringName) -> Mesh: return _meshes.get(id) as Mesh

func material_for(livery: String, smoke: bool = false, train: bool = false) -> ShaderMaterial:
	var key: String = "|smoke" if smoke else livery + ("|train" if train else "")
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
	_mats[key] = mat
	return mat

#r is the camera view rect in image px; trains keep a margin so trailing cars stay drawn.
func set_window(r: Rect2) -> void:
	if not r.has_area():
		return
	_window = r.grow(MapVehicleConst.TRAIN_MARGIN_PX)
	if _inst != null:
		_inst.set_window(r)
		_fires_inst.set_window(r)

#Engine stacks of the moving trains from the last push: x, y image px, z world y.
func stacks() -> PackedVector3Array: return _stacks
func camps() -> PackedVector2Array: return _camps
func camps_all() -> PackedVector2Array: return _camps_all

static func is_camp(p: Dictionary) -> bool:
	return int(p.get("entry_id", -1)) >= 0 and StringName(p.get("kind", &"")) == &"coach" and not bool(p.get("moving", true)) \
			and int(p.get("state", -1)) in [MapVehicleConst.State.OUT, MapVehicleConst.State.BACK]

func push(poses: Array[Dictionary]) -> void:
	if _inst == null:
		return
	for model: StringName in _bufs:
		(_bufs[model] as Array).clear()
	_stacks = PackedVector3Array()
	_camps = PackedVector2Array()
	_camps_all = PackedVector2Array()
	_tow.begin()
	for p: Dictionary in poses:
		var img: Vector2 = p["img"]
		var camp: Vector3 = _camp_side(p, img) if is_camp(p) else Vector3.ZERO
		if _window.has_area() and not _window.has_point(img):
			continue
		var id: int = int(p.get("id", 0))
		var dist: float = _odometer(id, img)
		var custom: Color = Color(0.0, MapGroupState.Kind.VEHICLE, mini(id + 1, 255), 0.0) / 255.0
		var liv: String = str(p.get("livery", "merc"))
		if StringName(p.get("kind", &"coach")) == &"train":
			_train(p, custom, liv, int(floor(dist / 2.0)) & 1)
		else:
			var hf: int = (int(floor(dist / 1.7)) & 1) if bool(p.get("moving", false)) else 2
			_coach(p, custom, liv, hf, id, Vector2(camp.x, camp.y), camp.z)
	_tow.sweep()
	for model: StringName in _bufs:
		var list: Array = _bufs[model]
		var buf: PackedFloat32Array = PackedFloat32Array(list)
		buf.resize(maxi(4, nearest_po2(list.size() >> 4)) * 16)
		(_fires_inst if model == &"fire_brazier" else _inst).set_poses(model, buf, list.size() >> 4)

func _camp_side(p: Dictionary, img: Vector2) -> Vector3:
	for side: float in ([1.0, -1.0] if (int(p.get("id", 0)) & 1) == 0 else [-1.0, 1.0]):
		var fire: Vector2 = img + Vector2(-COACH_BACK * 0.5, side * (CAMP_SIDE_PX + CAMP_FIRE_PX)).rotated(float(p["heading"]))
		if not ground.is_valid() or (_ground_y(fire) > MapSpace.height_to_y(MapConst.WATER_H) + 0.05
				and absf(_ground_y(fire) - _ground_y(img)) <= CAMP_DY_MAX and (MapData.level_at_img(fire) & MapConst.POND_BIT) == 0
				and (_river == null or MapPicker.sample(_river, fire) == 0)):
			if float(p.get("camp_k", 1.0)) >= 1.0:
				_camps_all.append(fire)
			return Vector3(fire.x, fire.y, side)
	return Vector3.ZERO

func _coach(p: Dictionary, custom: Color, liv: String, hf: int, id: int, fire: Vector2, side: float) -> void:
	var h: float = float(p["heading"])
	var dir: Vector2 = Vector2.from_angle(h)
	var ck: float = clampf(float(p.get("camp_k", 1.0)), 0.0, 1.0) if side != 0.0 else 0.0
	var head: Vector2 = (p["img"] as Vector2) + Vector2(-dir.y, dir.x) * side * CAMP_SIDE_PX * ck
	var lay: Dictionary = _tow.reseed(id, head, h) if side != 0.0 else _tow.step(id, head, h, bool(p.get("moving", false)))
	var body: Vector2 = lay["coach"]
	var team: Vector2 = lay["team"]
	var th: float = float(lay["team_heading"])
	_add(StringName("vh_coach|" + liv), liv, body, float(lay["coach_heading"]), custom, Vector3(1, 1, 0), 0.0,
			_vy(body, &"coach"))
	_add(&"vh_team_bar", "", team, th, custom, Vector3(1, 1, 0), 0.0, _vy(team, &"coach"))
	var perp: Vector2 = Vector2.from_angle(th + PI / 2.0)
	for k: int in 2:
		var f: int = hf if hf == 2 or k == 0 else 1 - hf
		var w: Color = Color(custom.r, custom.g, custom.b, float(f | ((id * 5 + k * 4) % 9) << 2 | ((id * 3 + k) % 4) << 6) / 255.0)
		var hp: Vector2 = team + perp * HORSE_SIDE * (1.0 if k == 0 else -1.0)
		_add(StringName("vh_horse#%d" % f), "", hp, th, w, Vector3(1, 1, 0), 0.0, _vy(hp, &"coach"))
	if side != 0.0 and ck >= 1.0:
		_camps.append(fire)
		var kit: Vector2 = fire - Vector2(_flame.get_center().x, _flame.get_center().z).rotated(h)
		_add(&"campfire|camp", "camp", kit, h, custom, Vector3(1, 1, _ground_y(fire) - _ground_y(kit)))
		_add(&"fire_brazier", "", fire, h, Color(MapData.nation_byte_at_img(fire), MapGroupState.Kind.VEHICLE, 0, id % 4) / 255.0)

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
		var rear: int = MapData.nation_byte_at_img(b)
		custom.a = float(wf | (CLASS[i] << 1) | ((rear & 15) << 3) | ((rear >> 7) << 7)) / 255.0
		_add(StringName("vh_%s#%d|%s" % [TRAIN[i], wf, liv]), liv, centre, yaw, custom, Vector3(1, 1, 0), pitch,
				(yf + yb) * 0.5, MapData.nation_byte_at_img(f))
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

#pitch: about local z, front up when positive; y NAN takes the ground plus s.z; nb < 0 takes the nation byte at img.
func _add(model: StringName, livery: String, img: Vector2, h: float, custom: Color, s: Vector3 = Vector3(1, 1, 0),
		pitch: float = 0.0, y: float = NAN, nb: int = -1) -> void:
	if not _bufs.has(model):
		_bufs[model] = []
		var train: bool = String(model).begins_with("vh_") and TRAIN.has(StringName(String(model).substr(3).get_slice("#", 0)))
		_inst.set_material(model, material_for(livery, false, train) if livery != "" else null)
	var o: Vector3 = MapSpace.img_to_world(img, _ground_y(img) + s.z if is_nan(y) else y)
	var c: float = cos(h)
	var sn: float = sin(h)
	var cp: float = cos(pitch)
	var sp: float = sin(pitch)
	(_bufs[model] as Array).append_array([c * cp * s.x, -c * sp * s.y, -sn * s.x, o.x, sp * s.x, cp * s.y, 0.0, o.y,
			sn * cp * s.x, -sn * sp * s.y, c * s.x, o.z, float(MapData.nation_byte_at_img(img) if nb < 0 else nb) / 255.0,
			custom.g, custom.b, custom.a])

func _ground_y(img: Vector2) -> float:
	return MapSpace.ground_y(ground, img)

func _vy(img: Vector2, kind: StringName) -> float:
	return MapVehicleGround.lift(decks, img, kind, _ground_y(img))
