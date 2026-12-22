class_name MapCyfrolaefPuffs extends Node3D

#Roaming low cloud puffs over Cyfrolaef: one MultiMesh of CLOUD_POOL unit boxes (map_cyf_puff) on the mist layer,
#allocated once, whose custom data holds spawn time, life, seed and heading, so the shader drifts, shapes and fades each
#puff with no per-frame CPU work. Cloud Count puffs show (scaled by the weather tier, none at the lowest); a TICK_S
#timer, running only while the mist draws, respawns each finished puff at a point drawn over the framed ground, well
#inside the walls, heading downwind with some spread. Cloud Size, the life range and
#Cloud Drift come from TSVs/MapCyfrolaefMist.tsv. The first fill starts at past spawn times.

const SHADER: Shader = preload("res://Scripts/Map/Shaders/map_cyf_puff.gdshader")
const POOL: int = MapCyfrolaefTable.CLOUD_POOL
const COUNT_MUL: PackedFloat32Array = [0.0, 0.5, 1.0, 1.0, 1.0]
const TICK_S: float = 0.5
#Share of the life each fade spans, as PUFF_FADE in map_cyf_puff.
const FADE_SHARE: float = 0.25
#Least inside distance in px of a spawn point and its least wall distance in Wall Reach.
const SPAWN_INSIDE: float = 24.0
const SPAWN_WALL: float = 1.5
const SPAWN_TRIES: int = 16
const PROBE_GROW: float = 0.25
#Image px wind heading and the spread about it in radians.
const WIND: Vector2 = Vector2(0.8, -0.6)
const HEAD_SPREAD: float = 0.9
const SIZE_SPREAD: Vector2 = Vector2(0.75, 1.25)

var multimesh: MultiMesh = null
var mesh: MultiMeshInstance3D = null
var material: ShaderMaterial = null
var table: MapCyfrolaefTable = null
var tier: int = GameSettings.WEATHER_DEFAULT
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _timer: Timer = null
var _camera: MapCamera = null
var _running: bool = false
#Shader time each slot ends, -1 for an empty slot.
var _ends: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	name = "CyfrolaefPuffs"
	table = MapCyfrolaefTable.shared()
	rng.randomize()
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = Material.RENDER_PRIORITY_MAX - 3
	material.set_shader_parameter(&"puff_drift", table.num("Cloud Drift"))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3.ONE
	multimesh.mesh = box
	multimesh.instance_count = POOL
	multimesh.visible_instance_count = 0
	_ends.resize(POOL)
	_ends.fill(-1.0)
	for i: int in POOL:
		multimesh.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	mesh = MultiMeshInstance3D.new()
	mesh.name = "Puffs"
	mesh.multimesh = multimesh
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.extra_cull_margin = 4096.0
	mesh.visible = false
	add_child(mesh)
	_timer = Timer.new()
	_timer.wait_time = TICK_S
	_timer.timeout.connect(_tick)
	add_child(_timer)


func setup(camera: MapCamera) -> void:
	_camera = camera


#Puffs shown at weather tier q.
func count_for(q: int) -> int:
	return roundi(table.num("Cloud Count") * COUNT_MUL[clampi(q, 0, COUNT_MUL.size() - 1)])


func set_tier(q: int) -> void:
	tier = clampi(q, GameSettings.MapQuality.MINIMAL, GameSettings.MapQuality.ULTRA)
	var n: int = count_for(tier)
	for i: int in range(n, POOL):
		_clear(i)
	multimesh.visible_instance_count = n
	set_running(_running)


#Runs the respawn tick and shows the puffs while on holds and the tier shows any.
func set_running(on: bool) -> void:
	_running = on
	var live: bool = on and count_for(tier) > 0 and MapCyfrolaefTable.has_mask()
	mesh.visible = live
	if not live:
		_timer.stop()
	elif _timer.is_stopped() and _timer.is_inside_tree():
		_timer.start()
		_tick()


func timer_running() -> bool:
	return not _timer.is_stopped()


#Opacity share at age s of a life of life s, matching the shader fades.
static func life_alpha(age: float, life: float) -> float:
	if life <= 0.0 or age < 0.0 or age > life:
		return 0.0
	var u: float = age / life
	return smoothstep(0.0, FADE_SHARE, u) * (1.0 - smoothstep(1.0 - FADE_SHARE, 1.0, u))


#Puffs alive now.
func live_count() -> int:
	var now: float = MapWind.shader_time()
	var n: int = 0
	for i: int in multimesh.visible_instance_count:
		n += 1 if _ends[i] > now else 0
	return n


#True where a puff may start at img px p: SPAWN_INSIDE px inside and SPAWN_WALL Wall Reach from a wall.
func can_spawn(p: Vector2) -> bool:
	var m: Color = MapCyfrolaefTable.mask_at(p)
	return m.r * 255.0 > SPAWN_INSIDE and m.b * 255.0 > table.num("Wall Reach") * SPAWN_WALL


#Image px spawn point inside rect, or Vector2.INF when SPAWN_TRIES draws all miss.
func spawn_point(rect: Rect2) -> Vector2:
	var r: Rect2 = rect.intersection(MapCyfrolaefTable.bbox())
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return Vector2.INF
	for _t: int in SPAWN_TRIES:
		var p: Vector2 = r.position + Vector2(rng.randf(), rng.randf()) * r.size
		if can_spawn(p):
			return p
	return Vector2.INF


#Starts the puff in slot at img px p at shader time now, already aged share of its life.
func spawn_at(slot: int, p: Vector2, now: float, share: float = 0.0) -> void:
	var size: float = table.num("Cloud Size") * rng.randf_range(SIZE_SPREAD.x, SIZE_SPREAD.y)
	var life_min: float = table.num("Cloud Life Min")
	var life: float = rng.randf_range(life_min, maxf(life_min, table.num("Cloud Life Max")))
	var head: float = WIND.angle() + rng.randf_range(-HEAD_SPREAD, HEAD_SPREAD)
	var born: float = now - share * life
	multimesh.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ONE * size),
		MapSpace.img_to_world(p, 0.0)))
	multimesh.set_instance_custom_data(slot, Color(born, life, rng.randf(), fposmod(head, TAU) / TAU))
	_ends[slot] = born + life


func _clear(slot: int) -> void:
	_ends[slot] = -1.0
	multimesh.set_instance_custom_data(slot, Color(0.0, 0.0, 0.0, 0.0))


func _framed() -> Rect2:
	if _camera == null:
		return MapCyfrolaefTable.bbox()
	var framed: Rect2 = MapAtmosphere.framed_ground(_camera, _camera.ground_y(_camera.target()))
	return framed.grow(framed.size.x * PROBE_GROW)


#Respawns each finished slot; a slot never used starts at a past time within its life.
func _tick() -> void:
	var now: float = MapWind.shader_time()
	var framed: Rect2 = _framed()
	for i: int in multimesh.visible_instance_count:
		if _ends[i] > now:
			continue
		var p: Vector2 = spawn_point(framed)
		if p == Vector2.INF:
			continue
		spawn_at(i, p, now, rng.randf() * 0.7 if _ends[i] < 0.0 else 0.0)
