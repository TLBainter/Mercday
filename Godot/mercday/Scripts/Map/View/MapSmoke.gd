class_name MapSmoke extends Node3D
#Train and fire smoke: a ring of SMOKE_POOL puffs in one vh_puff MultiMesh; a new puff past the cap takes the oldest slot.
#_process runs only while a puff is live; train puffs come with vehicle pushes; with no puff live a fire kicks one.
#The particle amount setting scales the puff rate; the pool size never changes, so a higher rate reuses slots sooner.

const MODEL: StringName = &"vh_puff"
const LIFE_S: float = 3.0
const TRAIN_DT: float = 0.09
const FIRE_DT_LO: float = 0.4
const FIRE_DT_HI: float = 0.6
#Puff rate per GameSettings.MapQuality particle tier; the puff intervals divide by it.
const PARTICLE_RATE: PackedFloat32Array = [0.5, 1.0, 1.5, 1.75, 2.0]
const DRIFT_PX: float = 4.0
const FIRE_UP: float = 4.0
const STRIDE: int = 16
#Fire puff size in world units: kind scale, growth from FIRE_GROW_FROM over the first 1 / FIRE_GROW_RATE of life, fade
#over the last FIRE_FADE share, and a gain of 1 + FIRE_FAR_GAIN at ZOOM_MIN falling to 1 at ZOOM_MAX. FIRE_FAR_GAIN
#below 0.5 keeps the on-screen size rising with zoom. Shown sizes clamp to FIRE_SIZE_FLOOR and FIRE_SIZE_CAP; a puff
#under FIRE_SIZE_CULL is not drawn.
const FIRE_SIZE_BRAZIER: float = 1.0
const FIRE_SIZE_CAMP: float = 1.6
const FIRE_GROW_FROM: float = 0.3
const FIRE_GROW_RATE: float = 1.6
const FIRE_FADE: float = 0.3
const FIRE_FAR_GAIN: float = 0.35
const FIRE_SIZE_FLOOR: float = 0.25
const FIRE_SIZE_CAP: float = 3.0
const FIRE_SIZE_CULL: float = 0.12

#Ground y at an image point (MapPicker.surface_y); unset uses the water plane.
var ground: Callable = Callable()
var wind: MapWind = null
#Marked dirty on each upload while a train puff is live, and with only fire puffs live on each new anim fire frame.
var gate: MapRenderGate = null
#Fire frame clock; unset marks fire puffs on every upload.
var anim: MapAnimClock = null
var _anim_frame: int = -1
var _inst: MapInstanceLayer = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _pos: PackedVector3Array = PackedVector3Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _age: PackedFloat32Array = PackedFloat32Array()
var _base: PackedFloat32Array = PackedFloat32Array()
var _nat: PackedByteArray = PackedByteArray()
var _buf: PackedFloat32Array = PackedFloat32Array()
var _head: int = 0
var _live: int = 0
var _fires: PackedVector2Array = PackedVector2Array()
var _fire_t: PackedFloat32Array = PackedFloat32Array()
var _fire_on: bool = false
var _fire_y: PackedFloat32Array = PackedFloat32Array()
var _train_t: float = 0.0
var _fed_us: int = 0
var _rate: float = 1.0
var _camp: PackedByteArray = PackedByteArray()
#Camera zoom the fire puff size reads; the rig sets it with the fires.
var zoom: float = MapConst.ZOOM_MAX

func _ready() -> void:
	set_process(false)

func setup(mesh: Mesh, mat: Material, wind_src: MapWind) -> void:
	wind = wind_src
	set_particles(GameSettings.map_particles)
	_rng.seed = MapVehicleConst.WIND_SEED + 1
	var n: int = MapVehicleConst.SMOKE_POOL
	_pos.resize(n)
	_vel.resize(n)
	_age.resize(n)
	_age.fill(LIFE_S)
	_base.resize(n)
	_nat.resize(n)
	_camp.resize(n)
	_buf.resize(n * STRIDE)
	_head = 0
	_live = 0
	_fed_us = 0
	if _inst == null:
		_inst = MapInstanceLayer.new()
		_inst.name = "Puffs"
		add_child(_inst)
	_inst.setup({MODEL: mesh} if mesh != null else {}, mat)

func live() -> int:
	return _live

#Particle tier 0..4 into PARTICLE_RATE.
func set_particles(tier: int) -> void:
	_rate = PARTICLE_RATE[clampi(tier, 0, PARTICLE_RATE.size() - 1)]

func rate() -> float:
	return _rate

#Fire puff size in world units at life share k for a camp fire or a brazier at camera zoom z.
static func fire_size(k: float, camp: bool, z: float) -> float:
	var far: float = MapConst.ZOOM_MAX - clampf(z, MapConst.ZOOM_MIN, MapConst.ZOOM_MAX)
	var t: float = far / (MapConst.ZOOM_MAX - MapConst.ZOOM_MIN)
	var grow: float = FIRE_GROW_FROM + (1.0 - FIRE_GROW_FROM) * minf(1.0, k * FIRE_GROW_RATE)
	var fade: float = (1.0 - k) / FIRE_FADE if k > 1.0 - FIRE_FADE else 1.0
	return (FIRE_SIZE_CAMP if camp else FIRE_SIZE_BRAZIER) * grow * fade * (1.0 + FIRE_FAR_GAIN * t)

#Drawn scale of a fire puff of world size sz.
static func shown_size(sz: float) -> float:
	return clampf(sz, FIRE_SIZE_FLOOR, FIRE_SIZE_CAP)

#One puff at image px img, world y; shade is the start shade step 0..7 (train 0, fire 2), which also picks the motion.
#camp marks a camp fire puff, sized larger than a brazier puff.
func spawn(img: Vector2, y: float, shade: float, camp: bool = false) -> void:
	if _age.is_empty():
		return
	var i: int = _head
	_head = (_head + 1) % _age.size()
	if _age[i] >= LIFE_S:
		_live += 1
	_age[i] = 0.0
	_base[i] = shade
	_camp[i] = 1 if camp else 0
	_nat[i] = MapData.lift_byte_at_img(img)
	_pos[i] = Vector3(img.x, y, img.y)
	if shade < 1.0:
		_vel[i] = Vector3(_rng.randf_range(-1.0, 1.0) + 2.0, _rng.randf_range(6.0, 9.0), _rng.randf_range(-1.0, 1.0) - 1.0)
	else:
		_vel[i] = Vector3(0.6 + _rng.randf_range(-0.4, 0.4), _rng.randf_range(3.0, 4.5), -0.3 + _rng.randf_range(-0.3, 0.3))
	set_process(true)

#Train stacks from MapVehicleLayer.stacks(): one puff per stack every TRAIN_DT / rate of real time since the last feed.
#The first feed after setup only starts the clock.
func feed(stacks: PackedVector3Array) -> void:
	var now: int = Time.get_ticks_usec()
	_train_t = 0.0 if stacks.is_empty() or _fed_us == 0 else minf(_train_t + float(now - _fed_us) / 1e6, 0.5)
	_fed_us = now
	var dt: float = TRAIN_DT / _rate
	while _train_t >= dt:
		_train_t -= dt
		for s: Vector3 in stacks:
			spawn(Vector2(s.x, s.y), s.z, 0.0)

#Fire points in the window and whether fire smoke may spawn (zoom >= FIRE_SMOKE_MIN_ZOOM and night >= 0.5).
#ys holds each point's flame base world y; points past its end (camps) start at the ground.
func set_fires(points: PackedVector2Array, on: bool, ys: PackedFloat32Array = PackedFloat32Array()) -> void:
	if points != _fires:
		_fire_t.resize(points.size())
		for k: int in points.size():
			_fire_t[k] = _rng.randf_range(0.0, FIRE_DT_HI) / _rate
	_fires = points
	_fire_y = ys
	_fire_on = on and not points.is_empty()
	if _fire_on and _live == 0:
		_spawn_fire(0)

#The puff starts FIRE_UP over the flame base and bends with the same placement as the flame card.
func _spawn_fire(k: int) -> void:
	var p: Vector2 = _fires[k]
	var camp: bool = k >= _fire_y.size()
	spawn(p, (MapSpace.ground_y(ground, p) if camp else _fire_y[k]) + FIRE_UP, 2.0, camp)

func _process(delta: float) -> void:
	if _fire_on:
		for k: int in _fires.size():
			_fire_t[k] -= delta
			if _fire_t[k] <= 0.0:
				_fire_t[k] += _rng.randf_range(FIRE_DT_LO, FIRE_DT_HI) / _rate
				_spawn_fire(k)
	var drift: float = (wind.wind() if wind != null else 0.5) * DRIFT_PX
	var damp_h: float = pow(0.7, delta)
	var damp_v: float = pow(0.6, delta)
	var damp_f: float = pow(0.75, delta)
	var n: int = 0
	var alive: int = 0
	var trains: int = 0
	var pad: Vector2 = Vector2(MapConst.PAD_L, MapConst.PAD_T)
	for i: int in _age.size():
		if _age[i] >= LIFE_S:
			continue
		_age[i] += delta
		var age: float = _age[i]
		if age >= LIFE_S:
			continue
		alive += 1
		var v: Vector3 = _vel[i]
		var p: Vector3 = _pos[i] + Vector3(v.x + drift, v.y, v.z) * delta
		_pos[i] = p
		var k: float = age / LIFE_S
		var base: float = _base[i]
		var q: float
		if base < 1.0:
			trains += 1
			_vel[i] = Vector3(v.x * damp_h, v.y * damp_v, v.z * damp_h)
			var sz: float = (0.9 + 2.4 * k) * ((1.0 - k) / 0.25 if k > 0.75 else 1.0)
			if sz < 0.15:
				continue
			q = maxf(1.0, roundf(sz * 4.0)) / 4.0
		else:
			_vel[i] = Vector3(v.x, v.y * damp_f, v.z)
			var fs: float = fire_size(k, _camp[i] == 1, zoom)
			if fs < FIRE_SIZE_CULL:
				continue
			q = shown_size(fs)
		var shade: float = minf(7.0, base + floorf(k * (8.0 - base)))
		#MapSpace.img_to_world inlined.
		var m: Vector2 = (Vector2(p.x, p.z) - pad) * MapConst.WORLD_PER_PX
		var o: Vector3 = Vector3(m.x, p.y, m.y)
		var b: int = n * STRIDE
		#The basis off-diagonals and custom g, b are never written, so they stay 0 from the resize.
		_buf[b] = q
		_buf[b + 3] = o.x
		_buf[b + 5] = q
		_buf[b + 7] = o.y
		_buf[b + 10] = q
		_buf[b + 11] = o.z
		_buf[b + 12] = float(_nat[i]) / 255.0
		_buf[b + 15] = shade / 255.0
		n += 1
	_live = alive
	if _inst != null:
		_inst.set_poses(MODEL, _buf, n)
	var frame: int = anim.last_frame() if anim != null else _anim_frame + 1
	if gate != null and (trains > 0 or (alive > 0 and frame != _anim_frame)):
		gate.mark_dirty()
	_anim_frame = frame
	if alive == 0:
		set_process(false)
