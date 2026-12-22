class_name GuildWalkers
extends Node3D

#The guild hall residents walking inside their rooms, as two MultiMeshes: legs and head, and the tunic in the
#tradition colour. Drawn only in the roofless close hall view. Each walker strolls to random points of its room and
#pauses there; a new room from the rotation sends it to a point of that room.

const NODE_NAME: String = "GuildWalkers"
const TOKEN: StringName = &"guild_walkers"
#Authored units a walker keeps from the room walls, and from the plaza edge.
const ROOM_INSET: float = 2.2
const PLAZA_INSET: float = 1.0
#Authored units per second.
const WALK_SPEED: float = 3.2
const WAIT_MIN: float = 0.8
const WAIT_SPAN: float = 2.6
const BOB: float = 0.25
const BOB_MS: float = 120.0
const DT_MAX: float = 0.2
#Seconds between rereads of the roster and the room rotation.
const REFRESH_SEC: float = 1.0
const FLOOR_Y: float = GuildKitCommon.FLOOR_Y
#Floor height of the yard rooms; every other room stands on the hall floor.
const YARD_Y: Dictionary = {&"sparring": 0.4, &"obstacle": 0.4}
const SKIN: Color = Color("#e0b08a")

#Set by attach; walking marks it every frame.
var gate: MapRenderGate = null
var camera: MapCamera = null
#Returns the resident rows (GuildResidents.entry form); unset reads GuildResidents.gather.
var source: Callable = Callable()

var _base: MultiMeshInstance3D = null
var _tunic: MultiMeshInstance3D = null
var _material: ShaderMaterial = null
#Resident id -> {key, rect, y, pos, to, wait, color}.
var _walkers: Dictionary = {}
var _rects: Dictionary = {}
var _since: float = INF
var _holding: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


#Adds the walkers beside the map camera of view, once; returns them, or null when view has no camera yet.
static func attach(view: MapView) -> GuildWalkers:
	var cam: MapCamera = view.camera() if view != null else null
	if cam == null or cam.get_parent() == null:
		return null
	var parent: Node = cam.get_parent()
	var found: GuildWalkers = parent.get_node_or_null(NODE_NAME) as GuildWalkers
	if found != null:
		return found
	var out: GuildWalkers = GuildWalkers.new()
	out.name = NODE_NAME
	out.gate = view.gate()
	out.camera = cam
	parent.add_child(out)
	return out


#Room key -> authored-unit rect a walker keeps inside: built rooms from the hall pieces, and the plaza.
static func room_rects() -> Dictionary:
	var out: Dictionary = {}
	var specs: Dictionary = GuildHall.specs()
	for key: Variant in specs:
		var spec: Dictionary = specs[key] as Dictionary
		var rects: Array[Rect2i] = spec["rects"] as Array[Rect2i]
		if bool(spec["scaffold"]) or rects.is_empty() or key == GuildHall.KEY_HALLS or key == GuildHall.KEY_GROUNDS:
			continue
		out[str(key)] = GuildKitCommon.rect_units(rects[0]).grow(-ROOM_INSET)
	out[GuildResidents.KEY_PLAZA] = GuildKitCommon.rect_units(GuildHall.PLAZA).grow(-PLAZA_INSET)
	return out


static func figure_mesh(kit: GuildKitCommon, tunic: bool) -> ArrayMesh:
	var b: GuildKitCommon.Buf = GuildKitCommon.Buf.new()
	if tunic:
		kit.box(b, -1.2, -0.7, 1.2, 0.7, 1.8, 4.2, Color.WHITE)
	else:
		kit.box(b, -1.1, -0.6, 1.1, 0.6, 0.0, 1.8, GuildKitCommon.WDK)
		kit.box(b, -0.8, -0.7, 0.8, 0.7, 4.2, 5.8, SKIN)
	return b.mesh()


func _ready() -> void:
	_rng.seed = 1
	_material = ShaderMaterial.new()
	_material.shader = GuildHall.SHADER
	var kit: GuildKitCommon = GuildKitCommon.new(GuildHall.style_for(0))
	_base = _layer("Figures", figure_mesh(kit, false), false)
	_tunic = _layer("Tunics", figure_mesh(kit, true), true)
	GuildHallState.changed_hooks.append(_stale)
	GuildBuild.changed_hooks.append(_stale)
	visible = false


func _exit_tree() -> void:
	GuildHallState.changed_hooks.erase(_stale)
	GuildBuild.changed_hooks.erase(_stale)
	_holding = MapRenderGate.hold(gate, TOKEN, _holding, false)


func _layer(node_name: String, mesh: ArrayMesh, colors: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = _material
	mi.extra_cull_margin = MapConst.CURVE_CULL_MARGIN
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _stale() -> void:
	_since = INF


func _process(delta: float) -> void:
	var show: bool = camera != null and is_instance_valid(camera) \
		and GuildZoom.wants_roofless(camera.target(), camera.zoom())
	if not show:
		if visible:
			visible = false
			_mark()
		_holding = MapRenderGate.hold(gate, TOKEN, _holding, false)
		_since = INF
		return
	_since += delta
	if _since >= REFRESH_SEC:
		_since = 0.0
		_reread()
	step(minf(delta, DT_MAX))
	visible = not _walkers.is_empty()
	_holding = MapRenderGate.hold(gate, TOKEN, _holding, visible)
	_mark()


#Rereads the residents and their rooms; walkers keep their spot unless their room changed.
func _reread() -> void:
	position = MapSpace.img_to_world(Vector2(GuildHallState.origin()), GuildHall.floor_y() + GuildHall.LIFT)
	_material.set_shader_parameter(&"lift_group", GuildHallState.group_id())
	_rects = room_rects()
	var rows: Array[Dictionary] = []
	rows.assign(source.call() if source.is_valid() else GuildResidents.gather())
	var placed: Dictionary = GuildResidents.assign(rows, GuildResidents.now_sec())
	var next: Dictionary = {}
	for r: Dictionary in rows:
		var id: int = int(r["id"])
		var key: String = GuildResidents.room_of(id, placed)
		if not _rects.has(key):
			key = GuildResidents.KEY_PLAZA
		var rect: Rect2 = _rects[key] as Rect2
		var w: Dictionary = _walkers.get(id, {}) as Dictionary
		if w.is_empty():
			var p: Vector2 = _point_in(rect)
			w = {"pos": p, "to": p, "wait": _rng.randf() * 2.0}
		elif str(w["key"]) != key or not (w["rect"] as Rect2).has_point(w["to"] as Vector2):
			w["to"] = _point_in(rect)
			w["wait"] = 0.0
		w["key"] = key
		w["rect"] = rect
		w["y"] = float(YARD_Y.get(GuildResidents.kind_of(key), FLOOR_Y))
		w["color"] = r["color"]
		next[id] = w
	_walkers = next
	var n: int = _walkers.size()
	for mi: MultiMeshInstance3D in [_base, _tunic]:
		if mi.multimesh.instance_count != n:
			mi.multimesh.instance_count = n


#Moves every walker dt seconds and writes the instances.
func step(dt: float) -> void:
	var ms: float = float(Time.get_ticks_msec())
	var i: int = 0
	for id: Variant in _walkers:
		var w: Dictionary = _walkers[id] as Dictionary
		var pos: Vector2 = w["pos"] as Vector2
		var to: Vector2 = w["to"] as Vector2
		var wait: float = float(w["wait"])
		if wait > 0.0:
			wait -= dt
		else:
			var d: float = pos.distance_to(to)
			var stride: float = WALK_SPEED * dt
			if d <= stride:
				pos = to
				wait = WAIT_MIN + _rng.randf() * WAIT_SPAN
				to = _point_in(w["rect"] as Rect2)
			else:
				pos += (to - pos) / d * stride
		w["pos"] = pos
		w["to"] = to
		w["wait"] = wait
		var bob: float = 0.0 if wait > 0.0 else absf(sin(ms / BOB_MS + pos.x)) * BOB
		var at: Vector3 = Vector3(pos.x * GuildKitCommon.SX, (float(w["y"]) + bob) * GuildKitCommon.SY,
			pos.y * GuildKitCommon.SX)
		if i < _base.multimesh.instance_count:
			_base.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
			_tunic.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
			_tunic.multimesh.set_instance_color(i, w["color"] as Color)
		i += 1


#Resident id -> {key, pos}: the room and authored-unit position of each walker.
func walkers() -> Dictionary:
	var out: Dictionary = {}
	for id: Variant in _walkers:
		var w: Dictionary = _walkers[id] as Dictionary
		out[id] = {"key": w["key"], "pos": w["pos"], "rect": w["rect"]}
	return out


func _point_in(r: Rect2) -> Vector2:
	return r.position + Vector2(_rng.randf() * maxf(0.0, r.size.x), _rng.randf() * maxf(0.0, r.size.y))


func _mark() -> void:
	if gate != null and is_instance_valid(gate):
		gate.mark_dirty()
