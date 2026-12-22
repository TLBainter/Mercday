class_name MapCardLayer extends Node3D
#Upright cards on one MapInstanceLayer: a two-quad slab (front card, darker back card) per instance, looked up in a
#MapCardAtlas slot and styled by a MapCardSpec. The card group id is its atlas slot + 1 on the spec group row.
#A card is a Dictionary: slot, img (image px), heading; optional key (flip memory, default slot), y (world y, default
#ground), nb (nation byte, default the lift byte at img), moving, still (stopped: breathe, no wobble), seated,
#light (even camp light 0..1), camp (camp centre of a seated card, image px) or fire (party fire near a card off a seat,
#image px); a card lit by camp or fire takes the light from the side of the fire.

signal cards_changed(count: int)

const MODEL: StringName = &"card"
const TOKEN: StringName = &"cards"
const BACK_SHADE: float = 0.55
#Instance custom a: bit 0 moving, bit 1 still, bit 2 seated, bits 3-4 camp light, bit 5 lit from the fire side, bit 6
#the fire toward card local +x. The shader derives the wobble phase from the slot.
const BIT_MOVING: int = 1
const BIT_STILL: int = 2
const BIT_SEATED: int = 4
const LIGHT_SHIFT: int = 3
const BIT_FIRE_SIDE: int = 32
const BIT_FIRE_PLUS: int = 64

@export var gate_path: NodePath = NodePath()

#Settable for fixtures; resolved from gate_path on first use.
var gate: MapRenderGate = null
#Ground y at an image point; unset puts cards on the water plane.
var ground: Callable = Callable()
var spec: MapCardSpec = null
var atlas: MapCardAtlas = null
var _inst: MapInstanceLayer = null
var _mat: ShaderMaterial = null
var _flip: Dictionary = {}
var _flash: Dictionary = {}
var _running: bool = true
var _amp: float = 1.0
var _count: int = 0
var _any_still: bool = false
var _holding: bool = false


func _ready() -> void:
	set_process(is_easing())


func _process(delta: float) -> void:
	step(delta)


func _exit_tree() -> void:
	_set_holding(false)


func setup(s: MapCardSpec, a: MapCardAtlas) -> void:
	spec = s
	atlas = a
	_mat = ShaderMaterial.new()
	_mat.shader = s.shader
	_mat.set_shader_parameter(&"card_atlas", a.texture())
	_mat.set_shader_parameter(&"cell_size", a.cell_size)
	_mat.set_shader_parameter(&"frames", a.frames)
	_mat.set_shader_parameter(&"rest_frames", a.rest_frames)
	_mat.set_shader_parameter(&"atlas_columns", a.columns)
	_mat.set_shader_parameter(&"group_kind", s.group_kind)
	_mat.set_shader_parameter(&"hover_scale", s.hover_scale)
	_mat.set_shader_parameter(&"wobble_deg", s.wobble)
	_mat.set_shader_parameter(&"breathe", s.breathe)
	_mat.set_shader_parameter(&"clock_running", 1.0 if _running else 0.0)
	_mat.set_shader_parameter(&"wobble_amp", _amp)
	if _inst == null:
		_inst = MapInstanceLayer.new()
		_inst.name = "Instances"
		_inst.window_margin_px = 0.0
		add_child(_inst)
	_inst.setup({MODEL: slab(s.card_size, s.thickness)}, _mat)


func material() -> ShaderMaterial:
	return _mat


func count() -> int:
	return _count


#Front quad at +z, back quad at -z shaded by vertex colour; base on y 0, UV y 0 at the top.
static func slab(size: Vector2, thickness: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = size.x * 0.5
	for side: float in [1.0, -1.0]:
		var z: float = side * thickness * 0.5
		var shade: float = 1.0 if side > 0.0 else BACK_SHADE
		var corners: Array[Vector3] = [Vector3(-hw, 0, z), Vector3(hw, 0, z), Vector3(hw, size.y, z), Vector3(-hw, size.y, z)]
		var uvs: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(shade, shade, shade, 1.0))
			st.set_normal(Vector3(0, 0, side))
			st.set_uv(uvs[i])
			st.add_vertex(corners[i])
	return st.commit()


func push(cards: Array[Dictionary], window: Rect2) -> void:
	var buf: PackedFloat32Array = rows(cards, window)
	var n: int = buf.size() >> 4
	if _inst != null:
		if window.has_area():
			_inst.set_window(window)
		buf.resize(maxi(4, nearest_po2(n)) * 16)
		_inst.set_poses(MODEL, buf, n)
	_count = n
	_update()
	cards_changed.emit(n)


#Instance rows of the cards inside window (all of them when window has no area); updates the flip memory of every
#card in cards, drawn or not, and notes whether a drawn card stands still.
func rows(cards: Array[Dictionary], window: Rect2) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var yaw: float = deg_to_rad(spec.yaw_deg)
	var seen: Dictionary = {}
	_any_still = false
	for c: Dictionary in cards:
		var slot: int = int(c.get("slot", -1))
		if slot < 0 or slot >= MapGroupState.COLS - 1:
			continue
		var key: Variant = c.get("key", slot)
		var flip: bool = spec.flip_for(float(c.get("heading", 0.0)), bool(_flip.get(key, false)))
		_flip[key] = flip
		seen[key] = true
		var img: Vector2 = c["img"]
		if window.has_area() and not window.has_point(img):
			continue
		_any_still = _any_still or bool(c.get("still", false))
		var y: float = float(c["y"]) if c.has("y") else MapSpace.ground_y(ground, img)
		var nb: int = int(c["nb"]) if c.has("nb") else MapData.lift_byte_at_img(img)
		var custom: Color = Color(0.0, spec.group_kind, slot + 1, bits(c, spec, flip)) / 255.0
		var row: PackedFloat32Array = MapInstancePack.pose16(MapSpace.img_to_world(img, y), yaw,
				Vector2(-1.0 if flip else 1.0, 1.0), 0.0, 0.0, nb, custom)
		if flip:
			#pose16 scales local z with s.x; restoring it mirrors only local x and keeps the front quad toward the camera.
			for k: int in [2, 6, 10]:
				row[k] = -row[k]
		out.append_array(row)
	for key: Variant in _flip.keys():
		if not seen.has(key):
			_flip.erase(key)
	return out


#Instance custom a byte of card c drawn with spec s, mirrored when flip. The fire light fades out at twice the camp ring
#radius; a fire that outshines the even light sets the side bit and, toward card local +x, the plus bit.
static func bits(c: Dictionary, s: MapCardSpec, flip: bool) -> int:
	var w: int = (BIT_MOVING if bool(c.get("moving", false)) else 0) | (BIT_STILL if bool(c.get("still", false)) else 0)
	w |= BIT_SEATED if bool(c.get("seated", false)) else 0
	var level: int = _level(float(c.get("light", 0.0)))
	var fire: Variant = c.get("camp", c.get("fire"))
	if fire is Vector2 and s.camp_ring_radius > 0.0:
		var to: Vector2 = (fire as Vector2) - (c["img"] as Vector2)
		var lit: int = _level(1.0 - to.length() / (2.0 * s.camp_ring_radius))
		if lit > 0 and lit >= level:
			level = lit
			w |= BIT_FIRE_SIDE
			w |= BIT_FIRE_PLUS if (s.side_of(to.angle()) > 0.0) != flip else 0
	return w | (level << LIGHT_SHIFT)


static func _level(light: float) -> int:
	return clampi(roundi(clampf(light, 0.0, 1.0) * 3.0), 0, 3)


#Starts the flash of the card in slot: the A channel of its group texel jumps to 1 and decays over spec.flash_ms.
func flash(slot: int) -> void:
	if spec == null or slot < 0 or slot >= MapGroupState.COLS - 1:
		return
	_flash[slot] = 1.0
	MapGroupState.set_channel(spec.group_kind, slot + 1, MapGroupState.CH_FLASH, 1.0)
	_update()


func flash_value(slot: int) -> float:
	return float(_flash.get(slot, 0.0))


#A stopped clock eases the wobble to the rest pose over spec.rest_ms and plays the breathe.
func set_clock_running(running: bool) -> void:
	_running = running
	if _mat != null:
		_mat.set_shader_parameter(&"clock_running", 1.0 if running else 0.0)
	_update()


func clock_running() -> bool:
	return _running


func wobble_amp() -> float:
	return _amp


func is_easing() -> bool:
	return not _flash.is_empty() or not is_equal_approx(_amp, 1.0 if _running else 0.0)


#True while the map must redraw every frame: an ease or a flash is live, or a drawn card breathes (paused clock or a
#card that stands still).
func needs_redraw() -> bool:
	return is_easing() or (_count > 0 and (not _running or _any_still))


func is_holding() -> bool:
	return _holding


func step(delta: float) -> void:
	if spec == null:
		return
	var to: float = 1.0 if _running else 0.0
	_amp = move_toward(_amp, to, delta * 1000.0 / maxf(1.0, float(spec.rest_ms)))
	if _mat != null:
		_mat.set_shader_parameter(&"wobble_amp", _amp)
	for slot: int in _flash.keys():
		var v: float = maxf(0.0, float(_flash[slot]) - delta * 1000.0 / maxf(1.0, float(spec.flash_ms)))
		MapGroupState.set_channel(spec.group_kind, slot + 1, MapGroupState.CH_FLASH, v)
		if v <= 0.0:
			_flash.erase(slot)
		else:
			_flash[slot] = v
	_update()


func _gate() -> MapRenderGate:
	if gate == null and is_inside_tree() and not gate_path.is_empty():
		gate = get_node_or_null(gate_path) as MapRenderGate
	return gate


#Processing runs only while an ease or a flash is live; the gate token is held while needs_redraw().
func _update() -> void:
	set_process(is_easing())
	_set_holding(needs_redraw())


func _set_holding(v: bool) -> void:
	_holding = MapRenderGate.hold(_gate(), TOKEN, _holding, v)
