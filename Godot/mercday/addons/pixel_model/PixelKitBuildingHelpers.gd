@tool
class_name PixelKitBuildingHelpers extends RefCounted

#Building kit part makers with JS key order in js_keys. A tint of UNSET is a JS undefined tint: the key
#is left out; "" is a JS null tint. Texture ids: "" is pise_plain, "sw0".."sw3" the swatches subs, else a module id.

const UNSET: String = "-"
const BUERN_FAMILY: PackedStringArray = ["buern", "vaernebo", "rossade"]
const BOX: String = "kind,x,z,y,w,d,h,tex,tint"
const ROOF: String = "kind,x,z,y,w,d,h,tint,tex"
const SW: PackedStringArray = ["swatch_house_top", "swatch_chimney_cap", "swatch_fence_top", "swatch_fence_end"]
const ONION: PackedVector2Array = [Vector2(0, 0.78), Vector2(0.2, 0.98), Vector2(0.42, 0.92), Vector2(0.62, 0.62),
	Vector2(0.8, 0.28), Vector2(1, 0)]
const DOME: PackedVector2Array = [Vector2(0, 1), Vector2(0.35, 0.94), Vector2(0.65, 0.75), Vector2(0.85, 0.48), Vector2(1, 0)]
const CYL: PackedVector2Array = [Vector2(0, 1), Vector2(1, 1)]
const CONE: PackedVector2Array = [Vector2(0, 1), Vector2(1, 0.04)]
const PALS: Dictionary = {
	"buern": {"wall": "#e8a684", "dome": "#3f9a62", "roof": "#3f9a62", "tent": "#2f7a4a", "awn": "#c9452f",
		"stripe": "#c9452f", "street": ["#b48660", "#a87b56"], "plaza": ["#d4b48e", "#c8a882"]},
	"vaernebo": {"wall": "#ead29c", "dome": "#e8b440", "roof": "#2f8a5a", "tent": "#2f6a4a", "awn": "#3f6fb0",
		"stripe": "#3f9a62", "street": ["#b09670", "#a48a66"], "plaza": ["#d8c49a", "#ccb88e"]},
	"rossade": {"wall": "#d8c4a4", "dome": "#4a7ac8", "roof": "#4a7ac8", "tent": "#2f6a4a", "awn": "#c9452f",
		"stripe": "#e8b440", "street": ["#9a8e80", "#8e8274"], "plaza": ["#bdb2a4", "#b2a698"]},
	"kathaya": {"dome": "#3f9a62", "roof": "#b0583a", "tent": "#2f7a4a", "awn": "#c9452f", "stripe": "#c9452f",
		"wall": "#e2b88a", "wood": "#b07a4a", "tin": "#a8aeb2", "boards": ["#c8a070", "#a87850", "#d8c8a8", "#8a6040"],
		"street": ["#c9a06a", "#bd9460"], "plaza": ["#dcc094", "#d0b488"]},
	"aldurstein": {"dome": "#3f9a62", "roof": "#3e4a3c", "tent": "#2f7a4a", "awn": "#c9452f", "stripe": "#c9452f",
		"wall": "#ece6da", "falu": "#8a3a2a", "wood": "#6a4a32", "turf": "#5a7040", "stone": "#ece6da", "lead": "#7a92a8",
		"tile": "#b0503a", "block": "#e4ded2", "street": ["#8a8680", "#7e7a74"], "plaza": ["#b4aea4", "#a8a298"]},
	"zukei": {"dome": "#3f9a62", "roof": "#3c4452", "tent": "#2f7a4a", "awn": "#c9452f", "stripe": "#c9452f",
		"wall": "#efece4", "thatch": "#9a8a5c", "plaster": "#efece4", "red": "#b0302a", "stone": "#a8a49a",
		"gray": "#c8c4bc", "street": ["#a89a84", "#9c8e78"], "plaza": ["#cfc6b4", "#c4baa8"]},
	"suorr": {"dome": "#3f9a62", "roof": "#3f9a62", "tent": "#2f7a4a", "awn": "#c9452f", "stripe": "#c9452f",
		"wall": "#ece2cc", "slate": "#4a4e58", "stucco": "#ece2cc", "terra": "#b85a38", "soot": "#3a3634",
		"iron": "#5a5e64", "street": ["#5e5a56", "#54504c"], "plaza": ["#8a8278", "#7e766c"]},
	"miliim": {"dome": "#3f9a62", "roof": "#3f9a62", "tent": "#2f7a4a", "awn": "#c9452f", "stripe": "#c9452f",
		"wall": "#b8744a", "mud": "#b8744a", "thatch": "#c8a050", "ochre": "#d0905a", "lime": "#ece0c4",
		"wood": "#4a3220", "street": ["#b0703e", "#a46636"], "plaza": ["#c8885a", "#bc7c4e"]},
	"aerdis": {"dome": "#3f9a62", "roof": "#3f9a62", "tent": "#2f7a4a", "awn": "#c9452f", "stripe": "#c9452f",
		"wall": "#a8a69c", "white": "#f0ece0", "thatch": "#c8a860", "stone": "#a8a69c", "slate": "#46505c",
		"magic": "#5a6ad0", "fronts": ["#2f7a4a", "#b03a32", "#3a5a9a", "#e0b040", "#7a3a7a"],
		"street": ["#8a8a7e", "#7e7e72"], "plaza": ["#aeae9e", "#a2a292"]},
	"copari": {"dome": "#3f9a62", "roof": "#3f9a62", "tent": "#2f7a4a", "awn": "#c9452f", "stripe": "#c9452f",
		"wall": "#d8ccb4", "plaster": "#d8ccb4", "slate": "#4a5058", "rust": "#8a5a3a", "iron": "#6a6e72",
		"bau": "#f0f0ec", "terra": "#a85a3a", "pastels": ["#a8c0b0", "#d8b0a0", "#c8c0e0", "#e0d0a0"],
		"street": ["#6a6460", "#605a56"], "plaza": ["#948c84", "#888078"]},
}

#tests set 0.4 for oracle parity; -1 uses the rng
static var fixed_r: float = -1.0


static func rnd(rng: MapRng) -> float:
	if fixed_r >= 0.0 or rng == null:
		return fixed_r if fixed_r >= 0.0 else 0.5
	return rng.next()


#An unknown style falls back to buern; a key the palette lacks is ""
static func pal(style: StringName, key: String) -> String:
	var v: Variant = (PALS.get(String(style), PALS["buern"]) as Dictionary).get(key, "")
	return v if v is String else ""


static func pal_list(style: StringName, key: String) -> Array:
	var v: Variant = (PALS.get(String(style), PALS["buern"]) as Dictionary).get(key, [])
	return v if v is Array else []


#pick(r, a)
static func pick(arr: Array, rng: MapRng) -> Variant:
	return arr[int(floorf(rnd(rng) * arr.size())) % arr.size()]


static func tx(id: String) -> Dictionary:
	if id.is_empty():
		return PixelKitHelpers.tex("")
	if id.length() == 3 and id.begins_with("sw"):
		var i: int = int(id.substr(2))
		return {"id": &"swatches", "sub": StringName(SW[i]), "r": Rect2i(i, 0, 1, 1)}
	return {"id": StringName(id)}


static func faces(names: String, ids: Array) -> Dictionary:
	var out: Dictionary = {}
	var fs: PackedStringArray = names.split(",")
	for i: int in fs.size():
		out[fs[i]] = tx(ids[mini(i, ids.size() - 1)])
	return out


#Numbers fill the PixelPart.FLOATS keys of keys in order; UNSET drops the tint key.
static func part(kind: StringName, keys: String, n: Array, tint: String, tex: Dictionary) -> PixelPart:
	var p: PixelPart = PixelPart.new()
	p.kind = kind
	var ks: PackedStringArray = keys.split(",")
	var i: int = 0
	for k: String in ks:
		if k in PixelPart.FLOATS:
			p.set(k, float(n[i]))
			i += 1
	if tint == UNSET:
		if ks.has("tint"):
			ks.remove_at(ks.find("tint"))
	else:
		p.tint_color = tint
	p.tex = tex
	p.js_keys = ks
	return p


#box and tb: top "" is pise_plain
static func box(x: float, z: float, y: float, w: float, d: float, h: float, side: String, tint: String,
		top: String = "") -> PixelPart:
	return part(&"box", BOX, [x, z, y, w, d, h], tint, faces("top,front,left,right", [top, side]))


#bbox: brick sides, sw1 top, no tint key
static func bbox(x: float, z: float, y: float, w: float, d: float, h: float) -> PixelPart:
	return box(x, z, y, w, d, h, "brick_red", UNSET, "sw1")


#gb and py; kind gable or pyr
static func roofp(kind: StringName, x: float, z: float, y: float, w: float, d: float, h: float, tex_id: String,
		tint: String) -> PixelPart:
	return part(kind, ROOF, [x, z, y, w, d, h], tint, faces("s,n,l,r", [tex_id]))


#card: z is the front face, set 0.12 in front of it
static func card(x: float, z: float, y: float, w: float, h: float, tint: String, tex_id: String) -> PixelPart:
	return part(&"card", "kind,x,z,y,w,h,tint,tex", [x, z - 0.12, y, w, h], tint, {"front": tx(tex_id)})


#fin: gold finial card, no tint key
static func fin(x: float, z: float, y: float) -> PixelPart:
	return part(&"card", "kind,x,z,y,w,h,tex", [x, z, y, 1, 3], UNSET, {"front": tx("finial_gold")})


#lathe(x, z, y, w, h, prof, tex, tint); lt: a sub-rect texture becomes plain_white
static func lathe_w(x: float, z: float, y: float, w: float, h: float, prof: PackedVector2Array, tex_id: String,
		tint: String) -> PixelPart:
	var t: Dictionary = tx(tex_id)
	if t.has("r"):
		t = tx("plain_white")
	var p: PixelPart = part(&"lathe", "kind,x,z,y,w,d,h,prof,tint,tex", [x, z, y, w, w, h], tint, {"side": t})
	var flat: PackedFloat32Array = PackedFloat32Array()
	for q: Vector2 in prof:
		flat.append(q.x)
		flat.append(q.y)
	p.prof = flat
	return p


#profile[0] is (radius, height), the rest the unit [t, r] pairs
static func lathe(x: float, z: float, y: float, profile: PackedVector2Array, tint: String,
		tex_id: String = "plain_white") -> PixelPart:
	return lathe_w(x, z, y, profile[0].x * 2.0, profile[0].y, profile.slice(1), tex_id, tint)


static func prof(r: float, h: float, unit: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([Vector2(r, h)])
	out.append_array(unit)
	return out


static func cyl(r: float, h: float) -> PackedVector2Array:
	return prof(r, h, CYL)


static func cone(r: float, h: float) -> PackedVector2Array:
	return prof(r, h, CONE)


static func onion(r: float, h: float) -> PackedVector2Array:
	return prof(r, h, ONION)


#Sets a JS boolean flag key, placed before the key named before ("" appends).
static func flag(p: PixelPart, key: String, before: String) -> PixelPart:
	p.extra[key] = true
	var at: int = p.js_keys.find(before)
	if at < 0:
		p.js_keys.append(key)
	else:
		p.js_keys.insert(at, key)
	return p
