@tool
class_name PixelKitVehicles extends RefCounted

#Vehicle kits in vehicle mode; models run along +x, shifted 50 so W is 100. Horse parts carry
#CUSTOM0 y = VK role and z = 1 on a front leg; the shader swaps coat rects of the bay base (COAT_STRIDE per coat, hm_offsets(),
#hhb on face codes 0 and 3, hls on a sock leg). Face codes 6 and 7 are box back and bottom.

const ATLAS_JSON: String = "res://Art/Map/Atlases/atlas_vehicles.json"
const IDS: Array[String] = ["vh_engine#0", "vh_engine#1", "vh_boxcar#0", "vh_boxcar#1", "vh_flatcar#0", "vh_flatcar#1",
	"vh_passenger#0", "vh_passenger#1", "vh_caboose#0", "vh_caboose#1", "vh_horse#0", "vh_horse#1", "vh_horse#2",
	"vh_team_bar", "vh_coach", "vh_puff", "campfire", "vh_airship#0", "vh_airship#1"]
const COATS: Array[String] = ["bay", "chestnut", "black", "dapple", "palomino", "pinto", "appaloosa", "buckskin", "grey"]
const COAT_STRIDE: Dictionary = {"hb": 9, "hh": 8, "hl": 4, "hhb": 4, "hls": 2}
enum VK { BODY = 1, HEAD, LEG, MANE }
const SHIFT: float = 50.0
const D: float = 3.8
const DC: float = 3.0
const HL: float = 1.4 / 1.6
const IR: String = "vh_iron"
const GD: String = "vh_gold"
const WD: String = "vh_wood"
const RF: String = "vh_roof"
const CR: String = "vh_crate"
const DOME: PackedFloat32Array = [0, 1, 0.35, 0.94, 0.65, 0.75, 0.85, 0.48, 1, 0]
const BARREL: PackedFloat32Array = [0, 0.85, 0.5, 1, 1, 0.85]
const ENV: PackedFloat32Array = [0, 0.2, 0.06, 0.6, 0.18, 0.88, 0.35, 1, 0.7, 1, 0.86, 0.85, 0.95, 0.5, 1, 0.12]
const WHEEL_X: PackedFloat32Array = [-3.6, -1.0, 1.6, 4.6, -5.7]
const WHEEL_D: PackedFloat32Array = [2.3, 2.3, 2.3, 1.3, 1.3]

static func ids() -> PackedStringArray: return PackedStringArray(IDS)

#Offset of each coat hm rect from the bay hm rect, in COATS order (the hm rects are not on a uniform stride).
static func hm_offsets(atlas: PixelAtlas) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for c: String in COATS:
		out.append(Vector2(atlas.rect_of(StringName("vh_hm_" + c)).position - atlas.rect_of(&"vh_hm_bay").position))
	return out

static func build(id: String, atlas: PixelAtlas) -> ArrayMesh:
	var fire: bool = id == "campfire"
	var parts: Array[PixelPart] = parts_of(id)
	if parts.is_empty(): return ArrayMesh.new()
	var m: PixelModel = PixelKitHelpers.model(4.4 if fire else 100.0, 4.4 if fire else 6.0, parts, false)
	m.id = StringName(id)
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.vehicle = true
	b.begin(PixelAtlas.load_default() if fire else atlas)
	return b.build(m)

static func parts_of(id: String) -> Array[PixelPart]:
	var n: int = int(id.get_slice("#", 1)) if id.contains("#") else 0
	var o: Array[PixelPart] = []
	match id.get_slice("#", 0):
		"vh_engine": o = _engine(n)
		"vh_boxcar": o = _boxcar(n)
		"vh_flatcar": o = _flatcar(n)
		"vh_passenger": o = _passenger(n)
		"vh_caboose": o = _caboose(n)
		"vh_horse": o = _horse(n)
		"vh_coach": o = _coach()
		"vh_airship": o = _airship(n)
		"vh_team_bar": o = [_b(-0.6, 0, 1.6, 4.2, 0.2, 0.18, WD), _b(-1.9, 0, 1.6, 0.3, 2.4, 0.2, WD)]
		"vh_puff": o = [_b(0, 0, -HL / 2.0, 1, 1, HL, "vh_smoke")]
		"campfire": return _campfire()
	for p: PixelPart in o:
		p.x += SHIFT
		if p.has_pivot: p.pivot.x += SHIFT
	return o

static func _f(t: String, over: Dictionary = {}) -> Dictionary:
	var f: Dictionary = {"top": t, "front": t, "back": t, "left": t, "right": t}
	f.merge(over, true)
	return f

static func _b(x: float, z: float, y: float, w: float, d: float, h: float, t: Variant, kind: StringName = &"box") -> PixelPart:
	var p: PixelPart = PixelKitHelpers.tb(x, z, y, w, d, h, WD, "")
	var f: Dictionary = t if t is Dictionary else _f(str(t))
	p.kind = kind
	p.tex = {}
	for k: String in f:
		p.tex[k] = {"id": StringName(f[k])}
	if f.has("top"): p.tex["bottom"] = p.tex["top"]
	return p

static func _s(side: String, ends: String) -> Dictionary: return _f(ends, {"front": side, "back": side})

static func _rot(p: PixelPart, tilt: float, px: float, py: float, pz: float, role: int = 0, idx: int = 0) -> PixelPart:
	p.tilt = tilt
	p.pivot = Vector3(px, py, pz)
	p.has_pivot = px != 0.0 or py != 0.0 or pz != 0.0
	if role != 0:
		p.extra["vk"] = role
		p.extra["vi"] = idx
	return p

static func _lv(x: float, z: float, y: float, w: float, h: float, prof: PackedFloat32Array, t: String) -> PixelPart:
	var p: PixelPart = _b(x, z, y, w, w, h, {"side": t}, &"lathe")
	p.prof = prof
	return p

static func _lh(x0: float, z: float, y: float, ln: float, dia: float, prof: PackedFloat32Array, t: String) -> PixelPart:
	return _rot(_lv(x0, z, y, dia, ln * HL, prof, t), -PI / 2.0, x0, y, z)

static func _wheels(x: float, dia: float, wf: int, dd: float = D) -> Array[PixelPart]:
	var f: Dictionary = _f(IR, {"front": "vh_wheel%d" % wf, "back": "vh_wheel%d" % wf})
	return [_b(x, -dd / 2.0 - 0.15, 0, dia, 0.3, dia * HL, f), _b(x, dd / 2.0 + 0.15, 0, dia, 0.3, dia * HL, f)]

static func _chassis(ln: float, bx: float, wf: int) -> Array[PixelPart]:
	var o: Array[PixelPart] = [_b(0, 0, 1.0, ln, D - 0.4, 0.5, IR)]
	for x: float in [-bx, bx]:
		o.append(_b(x, 0, 0.3, 3, D - 0.4, 0.7, IR))
		o.append_array(_wheels(x - 0.9, 1.3, wf))
		o.append_array(_wheels(x + 0.9, 1.3, wf))
	return o

static func _coupler(x: float) -> PixelPart: return _b(x, 0, 0.95, 0.9, 0.6, 0.5, IR)

static func _steps(xs: float, o: Array[PixelPart]) -> void:
	for s: int in [-1, 1]:
		o.append(_b(s * xs, 0, 1.5, 0.5, D - 0.6, 0.25, WD))
		for q: int in [-1, 1]:
			o.append(_b(s * (xs + 0.15), q * (D / 2.0 - 0.5), 1.75, 0.2, 0.15, 0.8, GD))

static func _engine(wf: int) -> Array[PixelPart]:
	var o: Array[PixelPart] = [_b(0, 0, 1.0, 13, D - 0.4, 0.8, IR), _b(0.8, 0, 1.8, 9.4, D + 0.6, 0.2, _f(GD, {"top": WD}))]
	for i: int in 5:
		o.append_array(_wheels(WHEEL_X[i], WHEEL_D[i], wf))
	for s: int in [-1, 1]:
		o.append(_b(-1.0, s * (D / 2.0 + 0.35), 1.25 if wf == 1 else 0.75, 5.6, 0.15, 0.25, GD))
	for s: int in [-1, 1]:
		o.append(_b(3.5, s * (D / 2.0 + 0.05), 1.1, 1.8, 0.5, 0.9, "vh_brass"))
	o.append(_lh(-3.4, 0, 3.4, 8.6, 3.4, PackedFloat32Array([0, 1, 0.96, 1, 1, 0]), "vh_boiler"))
	o.append(_lv(4.0, 0, 4.7, 1.5, 2.6, PackedFloat32Array([0, 0.55, 0.5, 0.45, 0.75, 0.85, 0.9, 1, 1, 0.95]), "vh_stack"))
	o.append_array([_lv(0.8, 0, 4.7, 1.6, 1.1, DOME, "vh_brass"), _lv(-1.4, 0, 4.75, 1.2, 0.8, DOME, "vh_brass"),
		_b(-2.6, 0, 4.8, 0.3, 0.3, 0.8, GD), _b(5.0, 0, 4.9, 0.9, 0.9, 0.8, _f(GD, {"right": "vh_lamp"})),
		_b(6.3, 0, 0.2, 0.8, D - 0.4, 0.9, GD), _b(6.9, 0, 0.2, 0.6, D - 1.2, 0.5, IR),
		_b(-5, 0, 1.8, 3.2, D, 3.6, _s("vh_cabside", "vh_cabside")), _b(-5, 0, 5.3, 3.9, D + 0.6, 0.12, GD),
		_b(-5, 0, 5.42, 3.8, D + 0.5, 0.35, RF), _coupler(-6.9)])
	return o

static func _boxcar(wf: int) -> Array[PixelPart]:
	var o: Array[PixelPart] = _chassis(11, 3.6, wf)
	o.append_array([_b(0, 0, 1.5, 11, D, 3.4, _s("vh_boxside", "vh_woodv")), _b(0, 0, 4.9, 11.4, D + 0.4, 0.35, RF),
		_b(0, 0, 5.25, 10.6, 0.8, 0.12, WD)])
	for s: int in [-1, 1]:
		for q: int in [-1, 1]:
			o.append(_b(s * 5.45, q * D / 2.0, 1.5, 0.2, 0.2, 3.4, GD))
	o.append_array([_coupler(-5.8), _coupler(5.8)])
	return o

static func _flatcar(wf: int) -> Array[PixelPart]:
	var o: Array[PixelPart] = _chassis(11, 3.6, wf)
	o.append(_b(0, 0, 1.5, 11, D, 0.45, _f(WD, {"top": "vh_deck", "front": GD, "back": GD})))
	for x: float in [-5.2, -1.7, 1.7, 5.2]:
		for q: int in [-1, 1]:
			o.append(_b(x, q * (D / 2.0 - 0.1), 1.95, 0.25, 0.25, 1.0, GD))
	o.append_array([_b(-3.2, 0, 1.95, 2.6, 2.6, 2.3, CR), _b(-3.0, 0.2, 4.25, 1.7, 1.7, 1.5, CR),
		_lv(0.1, -0.85, 1.95, 1.5, 1.9, BARREL, "vh_barrel"), _lv(0.1, 0.85, 1.95, 1.5, 1.9, BARREL, "vh_barrel"),
		_lv(1.8, 0, 1.95, 1.5, 1.9, BARREL, "vh_barrel"), _b(3.9, 0, 1.95, 2.4, 3.0, 1.6, "vh_tarp"),
		_coupler(-5.8), _coupler(5.8)])
	return o

static func _passenger(wf: int) -> Array[PixelPart]:
	var o: Array[PixelPart] = _chassis(13, 4.4, wf)
	o.append(_b(0, 0, 1.5, 12, D, 3.3, _s("vh_passside", "vh_passend")))
	_steps(6.25, o)
	var roof: Dictionary = {"s": RF, "n": RF, "l": WD, "r": WD}
	o.append_array([_b(0, 0, 4.75, 12.2, D + 0.15, 0.15, GD), _b(0, 0, 4.8, 12.8, D + 0.5, 1.0, roof, &"gable"),
		_coupler(-6.9), _coupler(6.9)])
	return o

static func _caboose(wf: int) -> Array[PixelPart]:
	var o: Array[PixelPart] = _chassis(10, 3.2, wf)
	o.append_array([_b(0, 0, 1.5, 9, D, 3.0, _s("vh_cbside", "vh_passend")), _b(0, 0, 4.4, 9.7, D + 0.6, 0.12, GD),
		_b(0, 0, 4.5, 9.6, D + 0.5, 0.35, RF), _b(0.6, 0, 4.85, 3.2, D - 0.8, 1.5, _s("vh_cupola", "vh_cupola")),
		_b(0.6, 0, 6.35, 3.6, D - 0.4, 0.3, RF), _lv(-2.6, 0.8, 4.85, 0.5, 1.3, PackedFloat32Array([0, 1, 1, 1]), "vh_stack")])
	_steps(4.75, o)
	for q: int in [-1, 1]:
		o.append(_b(-4.75, q * 1.3, 3.6, 0.4, 0.4, 0.5, _f(GD, {"left": "vh_lampr"})))
	o.append_array([_coupler(-5.4), _coupler(5.4)])
	return o

static func _horse(fr: int) -> Array[PixelPart]:
	var dy: float = 0.1 if fr == 1 else 0.0
	var o: Array[PixelPart] = []
	for i: int in 4:
		var fx: int = 1 if i < 2 else -1
		var sz: int = -1 if i % 2 == 0 else 1
		var a: float = 0.0 if fr == 2 else (0.38 if (fx == 1) == (sz == -1) == (fr == 0) else -0.32)
		o.append(_rot(_b(fx * 1.05, sz * 0.25, 0, 0.35, 0.3, 1.6, "vh_hl_bay"), a, fx * 1.05, 1.6, sz * 0.25, VK.LEG, maxi(fx, 0)))
	o.append(_rot(_b(0, 0, 1.55 + dy, 3.0, 0.95, 1.15, "vh_hb_bay"), 0.0, 0, 0, 0, VK.BODY))
	o.append(_rot(_b(1.55, 0, 2.3 + dy, 0.6, 0.6, 1.4, "vh_hb_bay"), -0.55, 1.3, 2.3 + dy, 0, VK.BODY))
	o.append(_rot(_b(1.2, 0, 2.6 + dy, 0.22, 0.26, 1.3, "vh_hm_bay"), -0.55, 1.3, 2.3 + dy, 0, VK.MANE))
	o.append(_rot(_b(2.45, 0, 3.0 + dy, 1.1, 0.5, 0.55, "vh_hh_bay"), -0.45, 2.0, 3.3 + dy, 0, VK.HEAD))
	o.append(_rot(_b(2.05, 0, 3.7 + dy, 0.15, 0.36, 0.3, "vh_hm_bay"), 0.0, 0, 0, 0, VK.MANE))
	o.append(_rot(_b(-1.62, 0, 1.5 + dy, 0.28, 0.3, 1.2, "vh_hm_bay"), -0.42 if fr == 1 else -0.28, -1.5, 2.7 + dy, 0, VK.MANE))
	o.append_array([_b(1.15, 0, 2.15 + dy, 0.35, 1.05, 0.95, IR), _b(0.2, 0, 1.5 + dy, 0.3, 1.02, 1.25, IR),
		_b(0.1, 0, 2.7 + dy, 0.8, 0.9, 0.12, GD)])
	return o

static func _coach() -> Array[PixelPart]:
	var o: Array[PixelPart] = _wheels(-2.2, 2.6, 0, DC + 0.2)
	o.append_array(_wheels(2.0, 2.0, 0, DC + 0.2))
	o.append_array([_b(0, 0, 0.9, 6, 1.0, 0.35, IR), _b(-2.2, 0, 1.1, 0.6, DC + 0.3, 0.4, IR),
		_b(2.0, 0, 1.1, 0.6, DC + 0.3, 0.4, IR), _b(-0.4, 0, 1.05, 3.8, DC - 0.4, 0.4, IR),
		_b(-0.4, 0, 1.4, 4.6, DC, 3.0, _s("vh_coach", "vh_coachend")), _b(-0.4, 0, 4.4, 5.0, DC + 0.3, 0.35, RF)])
	for q: int in [-1, 1]:
		o.append(_b(-0.4, q * (DC / 2.0 + 0.05), 4.75, 4.6, 0.12, 0.35, "vh_rail"))
	o.append_array([_b(-1.0, 0, 4.75, 1.6, 1.6, 0.8, CR), _b(2.5, 0, 2.1, 1.4, DC - 0.4, 0.9, WD),
		_b(3.3, 0, 1.6, 0.5, DC - 0.4, 0.15, WD), _b(2.55, 0, 3.0, 0.7, 0.8, 1.0, "vh_coat"),
		_b(2.6, 0, 4.0, 0.5, 0.5, 0.5, "vh_skin"), _b(2.6, 0, 4.45, 0.85, 0.85, 0.08, RF), _b(2.6, 0, 4.5, 0.6, 0.6, 0.45, RF)])
	for q: int in [-1, 1]:
		o.append(_b(1.9, q * (DC / 2.0 + 0.1), 3.4, 0.4, 0.4, 0.6, "vh_lantern"))
	o.append(_b(4.6, 0, 1.4, 2.6, 0.25, 0.2, WD))
	return o

#Envelope along +x with the bow at +x, fins at the stern, gondola on chains, a pusher prop and two side props per frame.
static func _airship(f: int) -> Array[PixelPart]:
	var prop: Dictionary = _f(IR, {"left": "vh_prop%d" % f, "right": "vh_prop%d" % f})
	var o: Array[PixelPart] = [
		_lh(-11.0, 0, 10.0, 22.0, 7.0, ENV, "vh_env"),
		_b(0, 0, 12.9, 14.0, 0.4, 0.3, IR),
		_b(-10.4, 0, 11.0, 2.6, 0.25, 3.0, "vh_fin"),
		_b(-10.4, 0, 6.0, 2.6, 0.25, 3.0, "vh_fin"),
		_b(-10.4, -3.2, 9.9, 2.6, 2.2, 0.25, _f(IR, {"top": "vh_fin"})),
		_b(-10.4, 3.2, 9.9, 2.6, 2.2, 0.25, _f(IR, {"top": "vh_fin"})),
		_b(0, 0, 0.0, 9.0, 2.6, 1.6, _s("vh_hull", "vh_hull2")),
		_b(-0.5, 0, 1.6, 5.0, 2.0, 1.4, _s("vh_cabin", "vh_hull2")),
		_b(-0.5, 0, 3.0, 5.4, 2.4, 0.25, RF),
		_b(4.7, 0, 0.5, 0.4, 0.6, 0.6, _f(GD, {"right": "vh_spot"})),
		_b(-5.0, 0, 0.7, 1.0, 0.3, 0.3, IR),
		_b(-5.6, 0, -0.6, 0.15, 3.0, 3.0, prop),
		_b(-11.8, 0, 13.4, 1.2, 0.1, 0.6, "vh_pennant")]
	for x: float in [-3.0, 3.0]:
		for q: int in [-1, 1]:
			o.append(_b(x, q * 1.1, 3.25, 0.15, 0.15, 3.8, "vh_chain"))
	for q: int in [-1, 1]:
		o.append(_b(-1.0, q * 2.6, 1.0, 2.2, 0.25, 0.25, IR))
		o.append(_b(-1.0, q * 3.6, 0.0, 0.15, 2.4, 2.4, prop))
	return o

static func _log(c: float, w: float, d: float, h: float, tint: String, tilt: float, pitch: float) -> PixelPart:
	var p: PixelPart = _rot(PixelKitHelpers.tb(c, c, 0.05, w, d, h, "bark_g", tint, "bark_g"), tilt, c, 0.25, c)
	p.pitch = pitch
	return p

#p_campfire on atlas_map_elements: nine stones, three logs, coal bed and the fire part.
static func _campfire() -> Array[PixelPart]:
	var c: float = 2.2
	var o: Array[PixelPart] = []
	for k: int in 9:
		var a: float = float(k) / 9.0 * TAU
		o.append(PixelKitHelpers.rk(c + cos(a) * 1.75, c + sin(a) * 1.55, 0, 0.75, 0.65, 0.5, "#7a7670" if k & 1 == 1 else "#8e8a82"))
	o.append_array([_log(c, 3.0, 0.45, 0.42, "#5e4228", 0.22, 0.0), _log(c, 0.45, 3.0, 0.42, "#4e3620", 0.0, 0.22),
		_log(c, 2.6, 0.42, 0.4, "#6a4a2e", -0.25, 0.0)])
	o.append(PixelKitHelpers.tb(c, c, 0, 2.0, 1.8, 0.25, "coals", "", "coals"))
	var fire: PixelPart = PixelKitHelpers.tb(c, c, 0.2, 1.7, 1.7, 3.8, "fire_anim", "", "fire_anim")
	for f: String in fire.tex.keys():
		fire.tex[f] = {"id": &"fire_anim", "r": Rect2i(0, 0, 5, 8)}
	fire.extra["fire"] = true
	o.append(fire)
	for p: PixelPart in o:
		p.tex["back"] = p.tex["front"]
		p.tex["bottom"] = p.tex["top"]
	return o
