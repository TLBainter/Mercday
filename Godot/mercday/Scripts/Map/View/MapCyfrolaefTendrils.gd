class_name MapCyfrolaefTendrils extends Node3D

#Eldritch smoke tendrils, plumes and wall wisps over Cyfrolaef: one MultiMesh of view facing ribbons (map_cyf_tendril)
#whose custom data holds spawn time, life, seed and kind, so the shader grows, sways and fades each one with no
#per-frame CPU work. A TICK_S timer spawns Tendril Rate per second (scaled by the particle tier) at points drawn by
#Cyfrolaef source strength at least SPAWN_INSIDE px inside the framed walled ground, reusing the oldest slot; heights stay
#under the wall top near a wall, and tendrils near a wall become wisps leaning at it no further than the wall face.
#When the framed ground first shows none, a batch starts at past spawn times under an eased fade. The "cyf_tendril"
#token is held while a live one shows.

const TOKEN: StringName = &"cyf_tendril"
const SHADER: Shader = preload("res://Scripts/Map/Shaders/map_cyf_tendril.gdshader")
const POOL: int = 160
const VISIBLE: PackedInt32Array = [24, 48, 96, 128, 160]
const RATE_MUL: PackedFloat32Array = [0.4, 1.0, 1.6, 1.9, 2.2]
const TICK_S: float = 1.0 / 3.0
const FADE_IN: float = 1.5
const FADE_OUT: float = 2.5
#Card size ranges in world units: x width, y height.
const TENDRIL_W: Vector2 = Vector2(12.0, 20.0)
const TENDRIL_H: Vector2 = Vector2(8.0, 18.0)
const PLUME_W: Vector2 = Vector2(18.0, 30.0)
const PLUME_H: Vector2 = Vector2(16.0, 30.0)
#Lean of the stalk top as a share of its height: random for tendrils, toward the wall for wisps; the shader bends a
#wisp a further WISP_BEND of its lean.
const LEAN: float = 0.25
const WISP_LEAN: float = 0.5
const WISP_BEND: float = 0.5
#Least inside distance in px of a spawn point, and of a wisp tip.
const SPAWN_INSIDE: float = 16.0
const TIP_INSIDE: float = 10.0
#Least card height in world units where the wall top caps it, and the highest top as Wall Height multiples far from
#a wall.
const MIN_H: float = 6.0
const CAP_FAR: float = 3.0
const EDGE_RISE: float = 0.8
const SPAWN_TRIES: int = 12
#Spawn chance away from the sources, the rest growing with the square of source strength; plume chance as Plume Share
#times PLUME_RISE at full rise.
const ACCEPT_FLOOR: float = 0.12
const PLUME_RISE: float = 2.5
const PROBE_GROW: float = 0.1
#Share of the steady live count started at once when the framed ground shows none.
const PREWARM: float = 0.7

var multimesh: MultiMesh = null
var mesh: MultiMeshInstance3D = null
var table: MapCyfrolaefTable = null
var tier: int = GameSettings.PARTICLES_DEFAULT
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _mat: ShaderMaterial = null
var _timer: Timer = null
var _view: Control = null
var _camera: MapCamera = null
var _gate: MapRenderGate = null
var _holding: bool = false
var _next: int = 0
var _carry: float = 0.0
var _fade_tween: Tween = null
#Shader time each slot stops showing, -1 for an empty slot.
var _ends: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	name = "CyfrolaefTendrils"
	table = MapCyfrolaefTable.shared()
	rng.randomize()
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = Material.RENDER_PRIORITY_MAX - 1
	_mat.set_shader_parameter(&"base_tint", _rgb(table.color("Tendril Base")))
	_mat.set_shader_parameter(&"tip_tint", _rgb(table.color("Tendril Tip")))
	_mat.set_shader_parameter(&"cyf_tint", _rgb(table.color("Tint")))
	_mat.set_shader_parameter(&"fade_in", FADE_IN)
	_mat.set_shader_parameter(&"fade_out", FADE_OUT)
	_mat.set_shader_parameter(&"fade", 1.0)
	_mat.set_shader_parameter(&"cyf_mask", MapCyfrolaefTable.mask_texture())
	_mat.set_shader_parameter(&"cyf_ground", MapCyfrolaefTable.ground_texture())
	_mat.set_shader_parameter(&"cyf_plume_h", table.num("Plume Height"))
	_mat.set_shader_parameter(&"cyf_wall", Vector2(table.num("Wall Reach"), table.num("Wall Height")))
	_mat.set_shader_parameter(&"cyf_glow", _rgb(table.color("Glow")))
	var level: Texture2D = MapData.block_level_texture()
	var nation: Texture2D = MapData.block_lift_texture()
	if level != null and nation != null:
		_mat.set_shader_parameter(&"ground_level", level)
		_mat.set_shader_parameter(&"cyf_nation", nation)
		_mat.set_shader_parameter(&"has_ground", true)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = card_mesh()
	multimesh.instance_count = POOL
	multimesh.visible_instance_count = 0
	_ends.resize(POOL)
	_ends.fill(-1.0)
	for i: int in POOL:
		multimesh.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	mesh = MultiMeshInstance3D.new()
	mesh.name = "Cards"
	mesh.multimesh = multimesh
	mesh.material_override = _mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.extra_cull_margin = 4096.0
	mesh.visible = false
	add_child(mesh)
	_timer = Timer.new()
	_timer.wait_time = TICK_S
	_timer.timeout.connect(_tick)
	add_child(_timer)


func setup(view: Control, camera: MapCamera, gate: MapRenderGate = null) -> void:
	_view = view
	_camera = camera
	_gate = gate
	view.visibility_changed.connect(_refresh)
	if view is MapView:
		(view as MapView).lock_changed.connect(_refresh.unbind(1))
	GameSettings.map_particles_changed.connect(set_tier)
	set_tier(GameSettings.map_particles)
	_refresh()


func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)


static func _rgb(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


#One unit ribbon, x -0.5..0.5, y 0..1, 12 rows so the sway bends it; UV.y 0 at the base. The shader turns it to the
#view.
static func card_mesh() -> ArrayMesh:
	var rows: int = 12
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()
	for r: int in rows + 1:
		var y: float = float(r) / rows
		verts.append(Vector3(-0.5, y, 0.0))
		verts.append(Vector3(0.5, y, 0.0))
		uvs.append(Vector2(0.0, y))
		uvs.append(Vector2(1.0, y))
	for r: int in rows:
		var a: int = r * 2
		idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func set_tier(q: int) -> void:
	tier = clampi(q, GameSettings.MapQuality.MINIMAL, GameSettings.MapQuality.ULTRA)
	_next = _next % VISIBLE[tier]
	for i: int in range(VISIBLE[tier], POOL):
		_clear(i)
	multimesh.visible_instance_count = VISIBLE[tier]
	_mat.set_shader_parameter(&"block_px", table.tier_num("Block Px", tier))
	_mat.set_shader_parameter(&"alpha_steps", table.tier_num("Alpha Steps", tier))
	_mat.set_shader_parameter(&"shade_steps", table.tier_num("Shade Steps", tier))
	_refresh()


static func pool_for(q: int) -> int:
	return VISIBLE[clampi(q, 0, VISIBLE.size() - 1)]


#Opacity share at age s of a life of life s, matching the shader fades.
static func life_alpha(age: float, life: float) -> float:
	if life <= 0.0 or age < 0.0 or age > life:
		return 0.0
	return smoothstep(0.0, FADE_IN, age) * (1.0 - smoothstep(life - FADE_OUT, life, age))


#Cards alive now.
func live_count() -> int:
	var now: float = MapWind.shader_time()
	var n: int = 0
	for e: float in _ends:
		n += 1 if e > now else 0
	return n


func is_holding() -> bool:
	return _holding


func param(key: StringName) -> Variant:
	return _mat.get_shader_parameter(key)


#Image px point inside rect with mist, drawn toward the sources, or Vector2.INF when SPAWN_TRIES draws all miss.
func spawn_point(rect: Rect2) -> Vector2:
	var r: Rect2 = rect.intersection(MapCyfrolaefTable.bbox())
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return Vector2.INF
	for _t: int in SPAWN_TRIES:
		var p: Vector2 = r.position + Vector2(rng.randf(), rng.randf()) * r.size
		if MapCyfrolaefTable.inside_px(p) <= SPAWN_INSIDE:
			continue
		var g: float = MapCyfrolaefTable.mask_at(p).g
		if table.density_at(p) > 0.0 and rng.randf() < ACCEPT_FLOOR + (1.0 - ACCEPT_FLOOR) * g * g:
			return p
	return Vector2.INF


#Starts one ribbon at img px p, born at shader time born (now when NAN); plume picks the wide kind, and a tendril
#within Wall Reach * 1.5 of a wall becomes a wisp leaning at it with its tip TIP_INSIDE px short of the edge. The
#height stays under the wall cap at p. The basis x length is the width, y the stalk with its lean.
func spawn_at(p: Vector2, plume: bool, now: float, born: float = NAN) -> int:
	var slot: int = _next
	_next = (_next + 1) % VISIBLE[tier]
	var w: Vector2 = PLUME_W if plume else TENDRIL_W
	var h: Vector2 = PLUME_H if plume else TENDRIL_H
	var m: Color = MapCyfrolaefTable.mask_at(p)
	var height: float = rng.randf_range(h.x, h.y) * (1.0 + m.a * 0.4)
	height = maxf(minf(height, height_cap(m.b * 255.0, m.r * 255.0)), MIN_H)
	var life: float = rng.randf_range(table.num("Tendril Life Min"), maxf(table.num("Tendril Life Min"),
		table.num("Tendril Life Max")))
	var lean: Vector2 = Vector2.from_angle(rng.randf() * TAU) * rng.randf() * LEAN
	var kind: float = 1.0 if plume else 0.0
	var to_wall: Vector2 = wall_dir(p)
	if not plume and m.b * 255.0 < table.num("Wall Reach") * 1.5 and to_wall != Vector2.ZERO:
		kind = 2.0
		var room: float = maxf(m.r * 255.0 - TIP_INSIDE, 0.0) / (height * (1.0 + WISP_BEND))
		lean = to_wall * minf(WISP_LEAN, room)
	var basis: Basis = Basis(Vector3(rng.randf_range(w.x, w.y), 0.0, 0.0), Vector3(lean.x, 1.0, lean.y) * height,
		Vector3(0.0, 0.0, 1.0))
	var start: float = now if is_nan(born) else born
	multimesh.set_instance_transform(slot, Transform3D(basis, MapSpace.img_to_world(p, 0.0)))
	multimesh.set_instance_custom_data(slot, Color(start, life, rng.randf(), kind))
	_ends[slot] = start + life
	return slot


#Chance a spawn at img px p is a plume: Plume Share rising with the rise there to PLUME_RISE times it.
func plume_chance(p: Vector2) -> float:
	return clampf(table.num("Plume Share") * lerpf(0.4, PLUME_RISE, MapCyfrolaefTable.mask_at(p).a), 0.0, 1.0)


#Highest card top in world units at wall distance b px and inside distance r px: Wall Height at the wall, rising to
#CAP_FAR times it at five Wall Reach, and no taller than EDGE_RISE times r, so smoke by the open coast stays low; the
#shader fades smoke out under the wall cap.
func height_cap(b: float, r: float = INF) -> float:
	var reach: float = table.num("Wall Reach")
	var wall: float = table.num("Wall Height")
	return minf(lerpf(wall, wall * CAP_FAR, smoothstep(reach * 0.5, reach * 5.0, b)), r * EDGE_RISE)


#Unit image px direction from p toward the nearest wall piece, zero where the wall distance is flat.
static func wall_dir(p: Vector2) -> Vector2:
	var d: float = MapCyfrolaefTable.MASK_TEXEL * 2.0
	var g: Vector2 = Vector2(
		MapCyfrolaefTable.mask_at(p + Vector2(d, 0.0)).b - MapCyfrolaefTable.mask_at(p - Vector2(d, 0.0)).b,
		MapCyfrolaefTable.mask_at(p + Vector2(0.0, d)).b - MapCyfrolaefTable.mask_at(p - Vector2(0.0, d)).b)
	return -g.normalized() if g.length_squared() > 1e-8 else Vector2.ZERO


func _clear(slot: int) -> void:
	_ends[slot] = -1.0
	multimesh.set_instance_custom_data(slot, Color(0.0, 0.0, 0.0, 0.0))


func _tick() -> void:
	if not _shown():
		_refresh()
		return
	var now: float = MapWind.shader_time()
	var ground: float = _camera.ground_y(_camera.target())
	var framed: Rect2 = MapAtmosphere.framed_ground(_camera, ground)
	framed = framed.grow(framed.size.x * PROBE_GROW)
	if MapCyfrolaefTable.has_mask() and framed.intersects(MapCyfrolaefTable.bbox()):
		var rate: float = table.num("Tendril Rate") * RATE_MUL[tier]
		if live_count() == 0:
			_prewarm(framed, rate, now)
		_carry += rate * TICK_S
		while _carry >= 1.0:
			_carry -= 1.0
			var p: Vector2 = spawn_point(framed)
			if p != Vector2.INF:
				spawn_at(p, rng.randf() < plume_chance(p), now)
	else:
		_carry = 0.0
	_refresh()


#Starts PREWARM of the steady live count inside framed at past spawn times, the material fade easing in over FADE_IN.
func _prewarm(framed: Rect2, rate: float, now: float) -> void:
	var life_min: float = table.num("Tendril Life Min")
	var life_mean: float = (life_min + maxf(life_min, table.num("Tendril Life Max"))) * 0.5
	var n: int = mini(roundi(rate * life_mean * PREWARM), VISIBLE[tier])
	for i: int in n:
		var p: Vector2 = spawn_point(framed)
		if p != Vector2.INF:
			spawn_at(p, rng.randf() < plume_chance(p), now, now - rng.randf() * life_min * 0.8)
	if n == 0 or not is_inside_tree():
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_set_fade(0.0)
	_fade_tween = create_tween()
	_fade_tween.tween_method(_set_fade, 0.0, 1.0, FADE_IN).set_trans(Tween.TRANS_SINE)


func _set_fade(v: float) -> void:
	_mat.set_shader_parameter(&"fade", v)


func _shown() -> bool:
	return _camera != null and MapWeather.view_shown(_view) and MapCyfrolaefTable.has_mask()


#The spawn tick runs only while the map is shown and unlocked.
func _refresh() -> void:
	var shown: bool = _shown()
	if not shown:
		_timer.stop()
	elif _timer.is_stopped() and _timer.is_inside_tree():
		_timer.start()
	var live: bool = shown and live_count() > 0
	mesh.visible = live
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, live)


func timer_running() -> bool:
	return not _timer.is_stopped()
