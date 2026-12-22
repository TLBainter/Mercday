class_name MapCyfrolaefTable extends RefCounted
#The Cyfrolaef mist: sources from TSVs/MapCyfrolaefSources.tsv, look and spread values from TSVs/MapCyfrolaefMist.tsv
#and the baked walled-area mask (BakeCyfrolaefMask). Source rows are points or segments in image px; Strength (0..1)
#holds full out to Radius and fades to 0 over Spread beyond it, Rise (0..1) lifts the mist and the plumes there.
#Mask texels cover MASK_TEXEL image px from MASK_ORIGIN: R inside distance to the walled-area edge, G source strength,
#B distance to a placed piece of either wall, A the rise weighted strength; R and B are image px clamped to 255 and are
#0 outside, so nothing reads past the walls. The ground image (GROUND_KEY) holds the ground height smoothed over
#GROUND_FINE texels (R) and GROUND_BROAD texels (G) in world y, so the mist layer follows the land without terrace steps
#and pools where the land lies under its surroundings, and the highest land (B) and source strength (A) within
#GROUND_REACH texels, which bound the mist top a ray can meet. The spill image (SPILL_KEY) holds the coastal spill
#weight 0..1 over the same texels: outside the walls, the share of the spill over the water past an open coast, 1 at
#the cliff easing out over Coast Spill px; inside, the weight just past the nearest edge, so the mist runs on over an
#open coast and stops at a wall. Block Px, Alpha Steps and Shade Steps hold one value per map quality tier from MINIMAL to
#ULTRA, comma separated, or one value for every tier.

const SOURCES_PATH: String = "res://TSVs/MapCyfrolaefSources.tsv"
const PARAMS_PATH: String = "res://TSVs/MapCyfrolaefMist.tsv"
const MASK_KEY: String = "cyf_mask"
const META_KEY: String = "cyf_mask_meta"
const GROUND_KEY: String = "cyf_ground"
const SPILL_KEY: String = "cyf_spill"
#Most cloud puffs a map holds; Cloud Count clamps to it.
const CLOUD_POOL: int = 12
#Box blur radii in mask texels for the two ground heights.
const GROUND_FINE: int = 3
const GROUND_BROAD: int = 16
const GROUND_REACH: int = 12
const FLAT_Y: float = 87.5 / 255.0 * MapConst.HEIGHT_SCALE
const NATION: int = 3
const MASK_ORIGIN: Vector2 = Vector2(560.0, 1160.0)
const MASK_TEXEL: float = 4.0
const MASK_SIZE: Vector2i = Vector2i(380, 240)
#World y of the sea surface, where the coastal spill floor ends.
const SEA_Y: float = 79.625 / 255.0 * MapConst.HEIGHT_SCALE
#Rise spreads over this share of Spread.
const RISE_REACH: float = 0.5
#Coverage patch mean, layer and plume shape and the shader source row cap, as in map_cyf_common.gdshaderinc.
const MEAN_PATCH: float = 0.5
const WALL_EASE: float = 10.0
const THIN: float = 2.2
const SINK: float = 5.0
const TOP_SHARE: Vector2 = Vector2(0.2, 1.3)
const ERODE: Vector2 = Vector2(0.3, 0.85)
const PLUME_GAIN: float = 1.0
const SEG_PLUME: float = 0.6
const PLUME_R: Vector2 = Vector2(0.12, 0.3)
const MAX_SOURCES: int = 8
#Wall distance in px where the wall climb band is full and where it ends; least spill weight that shows.
const FACE: Vector2 = Vector2(6.0, 28.0)
const SPILL_MIN: float = 0.004
#Spill fray billow thresholds at full and at no spill, the spill weight where it is full and the threshold ease.
const FRAY: Vector4 = Vector4(0.4, 0.85, 0.6, 0.15)
#Source strength past which the mist runs on outside the walled edge, and where it is full there.
const SRC_OUT: Vector2 = Vector2(0.84, 0.96)
#Cloud tint eases in over this inside distance in image px.
const CLOUD_EDGE: float = 200.0
#Image px per texel of the cloud clear field and mask samples along each texel side.
const CLEAR_PX: float = 128.0
const CLEAR_SUB: int = 4
const KINDS: PackedStringArray = ["point", "segment"]
const DEFAULTS: Dictionary = {
	"Tint": Color("#6a5592"), "Shadow Tint": Color("#0e0915"), "Glow": Color("#6e48a8"),
	"Canopy Tint": Color("#1a1222"), "Tendril Base": Color("#07040a"), "Tendril Tip": Color("#55407f"),
	"Band Top": 16.0, "Thin Height": 5.0, "Pooling": 0.5, "Spread": 300.0, "Base Density": 0.1,
	"Border Pressure": 0.9, "Border Width": 10.0, "Wind Drift": 2.0, "Noise Scale": 90.0, "Density": 1.0,
	"Canopy Alpha": 0.28, "Canopy Height": 130.0, "Cloud Darken": 0.45, "Tendril Rate": 3.0,
	"Tendril Life Min": 6.0, "Tendril Life Max": 14.0, "Plume Share": 0.3, "Plume Height": 110.0,
	"Wall Reach": 60.0, "Wall Height": 30.0, "Coast Spill": 200.0, "Coast Density": 0.6, "Wall Climb": 0.75,
	"Climb Density": 1.0, "Cloud Count": 6.0, "Cloud Size": 70.0, "Cloud Life Min": 20.0, "Cloud Life Max": 45.0,
	"Cloud Drift": 5.0,
}
const CLAMPS: Dictionary = {
	"Band Top": Vector2(1.0, 64.0), "Thin Height": Vector2(1.0, 30.0), "Pooling": Vector2(0.0, 1.0),
	"Spread": Vector2(1.0, 1200.0), "Base Density": Vector2(0.0, 1.0), "Border Pressure": Vector2(0.0, 4.0),
	"Border Width": Vector2(4.0, 200.0), "Wind Drift": Vector2(0.0, 40.0), "Noise Scale": Vector2(10.0, 400.0),
	"Density": Vector2(0.0, 4.0), "Canopy Alpha": Vector2(0.0, 0.6), "Canopy Height": Vector2(60.0, 400.0),
	"Cloud Darken": Vector2(0.0, 1.0), "Tendril Rate": Vector2(0.0, 10.0), "Tendril Life Min": Vector2(1.0, 60.0),
	"Tendril Life Max": Vector2(1.0, 60.0), "Plume Share": Vector2(0.0, 1.0), "Plume Height": Vector2(0.0, 200.0),
	"Wall Reach": Vector2(4.0, 120.0), "Wall Height": Vector2(1.0, 64.0), "Coast Spill": Vector2(0.0, 300.0),
	"Coast Density": Vector2(0.0, 1.0), "Wall Climb": Vector2(0.0, 0.95), "Climb Density": Vector2(0.0, 4.0),
	"Cloud Count": Vector2(0.0, CLOUD_POOL), "Cloud Size": Vector2(10.0, 200.0), "Cloud Life Min": Vector2(4.0, 120.0),
	"Cloud Life Max": Vector2(4.0, 120.0), "Cloud Drift": Vector2(0.0, 40.0),
	"Block Px": Vector2(0.0, 16.0), "Alpha Steps": Vector2(0.0, 32.0), "Shade Steps": Vector2(0.0, 32.0),
}
#Per tier keys: block edge in image px for the mist and world units for the tendrils (0 smooth), and the alpha and
#brightness levels (0 uncut).
const TIER_DEFAULTS: Dictionary = {
	"Block Px": [2.0, 2.0, 2.0, 2.0, 2.0], "Alpha Steps": [3.0, 3.0, 4.0, 4.0, 4.0],
	"Shade Steps": [4.0, 5.0, 6.0, 6.0, 6.0],
}
const TIERS: int = 5

static var _shared: MapCyfrolaefTable = null
static var _mask: Image = null
static var _ground: Image = null
static var _spill: Image = null
static var _land_top: float = -1.0

#Each: "name", "kind" String, "a", "b" Vector2 (b == a for a point), "strength", "radius", "rise" float.
var sources: Array[Dictionary] = []
var params: Dictionary = DEFAULTS.duplicate()
var tier_params: Dictionary = TIER_DEFAULTS.duplicate(true)
var errors: PackedStringArray = PackedStringArray()


static func shared() -> MapCyfrolaefTable:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(SOURCES_PATH), TsvReader.load_header_rows(PARAMS_PATH))
	return _shared


static func from_rows(source_rows: Array[Dictionary], param_rows: Array[Dictionary]) -> MapCyfrolaefTable:
	var t: MapCyfrolaefTable = MapCyfrolaefTable.new()
	for d: Dictionary in source_rows:
		var name: String = str(d.get("Name", "")).strip_edges()
		if name.is_empty():
			continue
		var kind: String = str(d.get("Kind", "")).strip_edges().to_lower()
		if not KINDS.has(kind):
			t.errors.append("MapCyfrolaefSources: %s has unknown kind %s" % [name, kind])
			continue
		var a: Vector2 = Vector2(MapWeatherKinds._num(d, "X"), MapWeatherKinds._num(d, "Y"))
		var b: Vector2 = Vector2(MapWeatherKinds._num(d, "X2"), MapWeatherKinds._num(d, "Y2")) if kind == "segment" else a
		var radius: float = MapWeatherKinds._num(d, "Radius")
		if radius <= 0.0:
			t.errors.append("MapCyfrolaefSources: %s needs a Radius above 0" % name)
			continue
		t.sources.append({"name": name, "kind": kind, "a": a, "b": b, "radius": radius,
			"strength": MapWeatherKinds._unit(d, "Strength"), "rise": MapWeatherKinds._unit(d, "Rise")})
	for d: Dictionary in param_rows:
		var key: String = str(d.get("Key", "")).strip_edges()
		if key.is_empty():
			continue
		if TIER_DEFAULTS.has(key):
			t._read_tiers(key, str(d.get("Value", "")).strip_edges())
			continue
		if not DEFAULTS.has(key):
			t.errors.append("MapCyfrolaefMist: unknown key " + key)
			continue
		var raw: String = str(d.get("Value", "")).strip_edges()
		if DEFAULTS[key] is Color:
			if raw.begins_with("#") and Color.html_is_valid(raw):
				t.params[key] = Color.html(raw)
			else:
				t.errors.append("MapCyfrolaefMist: %s needs a #colour" % key)
		elif raw.is_valid_float():
			var lim: Vector2 = CLAMPS[key]
			t.params[key] = clampf(raw.to_float(), lim.x, lim.y)
		else:
			t.errors.append("MapCyfrolaefMist: %s needs a number" % key)
	t.params["Tendril Life Max"] = maxf(float(t.params["Tendril Life Max"]), float(t.params["Tendril Life Min"]))
	t.params["Cloud Life Max"] = maxf(float(t.params["Cloud Life Max"]), float(t.params["Cloud Life Min"]))
	return t


func _read_tiers(key: String, raw: String) -> void:
	var parts: PackedStringArray = raw.split(",", false)
	if parts.size() != 1 and parts.size() != TIERS:
		errors.append("MapCyfrolaefMist: %s needs 1 or %d numbers" % [key, TIERS])
		return
	var lim: Vector2 = CLAMPS[key]
	var vals: Array = []
	for i: int in TIERS:
		var part: String = parts[mini(i, parts.size() - 1)].strip_edges()
		if not part.is_valid_float():
			errors.append("MapCyfrolaefMist: %s needs numbers" % key)
			return
		vals.append(clampf(part.to_float(), lim.x, lim.y))
	tier_params[key] = vals


#Value of a per tier key at map quality tier q.
func tier_num(key: String, q: int) -> float:
	var vals: Array = tier_params.get(key, TIER_DEFAULTS[key])
	return float(vals[clampi(q, 0, TIERS - 1)])


func param(key: String) -> Variant:
	return params.get(key, DEFAULTS.get(key))


func num(key: String) -> float:
	return float(param(key))


func color(key: String) -> Color:
	return param(key) as Color


#Mask rect in image px.
static func bbox() -> Rect2:
	return Rect2(MASK_ORIGIN, Vector2(MASK_SIZE) * MASK_TEXEL)


#x source strength and y rise weighted strength at img, from the rows alone.
func strength_at(img: Vector2) -> Vector2:
	var spread: float = num("Spread")
	var out: Vector2 = Vector2.ZERO
	for s: Dictionary in sources:
		var d: float = img.distance_to(Geometry2D.get_closest_point_to_segment(img, s["a"], s["b"]))
		var over: float = maxf(d - float(s["radius"]), 0.0)
		var fall: float = pow(1.0 - clampf(over / spread, 0.0, 1.0), 2.0)
		var rise_fall: float = pow(1.0 - clampf(over / (spread * RISE_REACH), 0.0, 1.0), 2.0)
		out.x = maxf(out.x, float(s["strength"]) * fall)
		out.y = maxf(out.y, float(s["strength"]) * float(s["rise"]) * rise_fall)
	return out


#Hash of every table value the bake reads; the bake stores it in META_KEY.
func source_hash() -> String:
	var parts: PackedStringArray = PackedStringArray([str(num("Spread")), str(num("Coast Spill"))])
	for s: Dictionary in sources:
		parts.append("%s|%s|%s|%s|%s|%s" % [s["a"], s["b"], s["radius"], s["strength"], s["rise"], s["kind"]])
	return "\n".join(parts).md5_text()


static func mask_image() -> Image:
	if _mask == null:
		_mask = _baked(MASK_KEY, Image.FORMAT_RGBA8)
	return _mask


#The smoothed ground heights, null without a bake.
static func ground_image() -> Image:
	if _ground == null:
		_ground = _baked(GROUND_KEY, Image.FORMAT_RGBAF)
	return _ground


#World y of the highest land over the mask rect, FLAT_Y without a bake.
static func land_top() -> float:
	if _land_top < 0.0:
		var g: Image = ground_image()
		_land_top = FLAT_Y
		if g != null:
			for y: int in g.get_height():
				for x: int in g.get_width():
					_land_top = maxf(_land_top, g.get_pixel(x, y).b)
	return _land_top


#The coastal spill weights, null without a bake.
static func spill_image() -> Image:
	if _spill == null:
		_spill = _baked(SPILL_KEY, Image.FORMAT_R8)
	return _spill


#A copy of the baked image key in format, null when it is missing or empty.
static func _baked(key: String, format: Image.Format) -> Image:
	var path: String = MapData.BAKED_DIR + key + ".res"
	var img: Image = load(path) as Image if ResourceLoader.exists(path) else null
	if img == null or img.is_empty():
		return null
	var out: Image = img.duplicate() as Image
	if out.is_compressed():
		out.decompress()
	out.convert(format)
	return out


#World y of the top of a block_level code, as level_top_y in map_common.gdshaderinc reads it.
static func level_y(code: int) -> float:
	var lv: int = code & 63
	if lv < 2:
		return SEA_Y
	if lv == 2:
		return 84.0 / 255.0 * MapConst.HEIGHT_SCALE
	if lv == 3:
		return FLAT_Y
	return float(lv + 5) * MapConst.TERRACE * MapConst.HEIGHT_SCALE


#The ground heights as a texture for linear sampling; 1 x 1 at the flat land height without a bake.
static func ground_texture() -> ImageTexture:
	var img: Image = ground_image()
	if img == null:
		img = Image.create_empty(1, 1, false, Image.FORMAT_RGBAF)
		img.fill(Color(FLAT_Y, FLAT_Y, FLAT_Y, 0.0))
	return ImageTexture.create_from_image(img)


#The mask as a texture for linear sampling; 1 x 1 clear without a bake, which hides every Cyfrolaef effect.
static func mask_texture() -> ImageTexture:
	var img: Image = mask_image()
	if img == null:
		img = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(img)


#The spill weights as a texture for linear sampling; 1 x 1 with no spill without a bake.
static func spill_texture() -> ImageTexture:
	var img: Image = spill_image()
	if img == null:
		img = Image.create_empty(1, 1, false, Image.FORMAT_R8)
	return ImageTexture.create_from_image(img)


#Map wide share of each CLEAR_PX texel inside the walls, from CLEAR_SUB x CLEAR_SUB mask samples, for linear sampling
#by image uv: the weather clouds clear over Cyfrolaef and its walls, where the canopy stands in for them.
static func clear_texture() -> ImageTexture:
	var size: Vector2i = Vector2i(roundi(MapConst.IMG_W / CLEAR_PX), roundi(MapConst.IMG_H / CLEAR_PX))
	var px: Vector2 = Vector2(float(MapConst.IMG_W) / size.x, float(MapConst.IMG_H) / size.y)
	var img: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_L8)
	if has_mask():
		var area: Rect2 = Rect2(MASK_ORIGIN, Vector2(MASK_SIZE) * MASK_TEXEL)
		for y: int in size.y:
			for x: int in size.x:
				var cell: Rect2 = Rect2(Vector2(x, y) * px, px)
				if not cell.intersects(area):
					continue
				var hits: int = 0
				for sy: int in CLEAR_SUB:
					for sx: int in CLEAR_SUB:
						var at: Vector2 = cell.position + (Vector2(sx, sy) + Vector2(0.5, 0.5)) * px / CLEAR_SUB
						hits += 1 if mask_at(at).r > 0.0 else 0
				var v: float = float(hits) / (CLEAR_SUB * CLEAR_SUB)
				img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)


static func has_mask() -> bool:
	return mask_image() != null


#Bilinear mask sample at img in 0..1 channels; clear outside the mask rect or without a bake.
static func mask_at(img: Vector2) -> Color:
	return _sample(mask_image(), img)


#Bilinear coastal spill weight at img; 0 outside the mask rect or without a bake.
static func spill_at(img: Vector2) -> float:
	return _sample(spill_image(), img).r


static func _sample(m: Image, img: Vector2) -> Color:
	if m == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	var f: Vector2 = (img - MASK_ORIGIN) / MASK_TEXEL - Vector2(0.5, 0.5)
	if f.x < -0.5 or f.y < -0.5 or f.x > m.get_width() - 0.5 or f.y > m.get_height() - 0.5:
		return Color(0.0, 0.0, 0.0, 0.0)
	var i: Vector2i = Vector2i(floori(f.x), floori(f.y))
	var u: Vector2 = f - Vector2(i)
	var c00: Color = _texel(m, i.x, i.y)
	var c10: Color = _texel(m, i.x + 1, i.y)
	var c01: Color = _texel(m, i.x, i.y + 1)
	var c11: Color = _texel(m, i.x + 1, i.y + 1)
	return c00.lerp(c10, u.x).lerp(c01.lerp(c11, u.x), u.y)


static func _texel(m: Image, x: int, y: int) -> Color:
	return m.get_pixel(clampi(x, 0, m.get_width() - 1), clampi(y, 0, m.get_height() - 1))


#True where img lies on a land block (always without a terrain bake), as cyf_land in map_cyf_common.gdshaderinc.
static func is_land(img: Vector2) -> bool:
	return not MapData.has_bake() or (MapData.level_at_img(img) & 63) > MapConst.LEVEL_WATER


#Inside distance to the walled-area edge in image px, 0 outside.
static func inside_px(img: Vector2) -> float:
	return mask_at(img).r * 255.0


#Source rows for the shader: [xy start and zw end in image px, x strength, y radius, z rise, w 1 for a segment], at
#most MAX_SOURCES rows.
func source_uniforms() -> Array[PackedVector4Array]:
	var ab: PackedVector4Array = PackedVector4Array()
	var k: PackedVector4Array = PackedVector4Array()
	for s: Dictionary in sources.slice(0, MAX_SOURCES):
		var sa: Vector2 = s["a"]
		var sb: Vector2 = s["b"]
		ab.append(Vector4(sa.x, sa.y, sb.x, sb.y))
		k.append(Vector4(float(s["strength"]), float(s["radius"]), float(s["rise"]), 1.0 if s["kind"] == "segment" else 0.0))
	return [ab, k]


#Mist density at img and h world units over the ground (over the spill floor past the coast), at billow noise n and
#mean coverage on level land, the plumes held still; the CPU mirror of cyf_density in map_cyf_common.gdshaderinc.
func density_at(img: Vector2, h: float = 1.0, n: float = 0.5) -> float:
	var m: Color = mask_at(img)
	var r: float = m.r * 255.0
	var s: float = spill_at(img)
	var w: float = 0.0
	var e: float = num("Coast Density") * s
	if r > 0.0:
		w = walled(r, m.b * 255.0)
		e = maxf(edge_ease(r, m.b * 255.0, m.g), s * lerpf(num("Coast Density"), 1.0, smoothstep(0.0, num("Border Width"), r)))
	elif (s <= SPILL_MIN and m.g <= SRC_OUT.x) or not is_land(img):
		return 0.0
	if r <= 0.0:
		e *= _fray(s, n)
		if m.g > SRC_OUT.x:
			var k: float = smoothstep(SRC_OUT.x, SRC_OUT.y, m.g)
			e = maxf(e, k * _fray(k, n))
	h = maxf(h, 0.0)
	var b: float = m.b * 255.0
	var amt: float = amount(m.g, MEAN_PATCH)
	var u: float = (h + SINK) / top_held(layer_top(amt, e, MEAN_PATCH, n))
	var body: float = e * amt * profile(u) * erode(n, u)
	var near: float = 1.0 - smoothstep(0.0, num("Wall Reach") * 3.0, b)
	var ridge: float = 1.0 - absf(2.0 * n - 1.0)
	var pu: float = clampf(h / tongue_top(near, ridge, MEAN_PATCH), 0.0, 1.0)
	var press: float = (num("Border Pressure") * near * w * smoothstep(0.0, 4.0, r) * (1.0 - pu) * (1.0 - pu)
		* erode(n, 0.35 + 0.65 * pu))
	var hc: float = h / maxf(num("Wall Height") * num("Wall Climb"), 0.5)
	var climb: float = (num("Climb Density") * wall_face(b) * w * smoothstep(0.0, 4.0, r) * (1.0 - smoothstep(0.0, 1.0, hc))
		* erode(n, 0.2 + 0.5 * minf(hc, 1.0)))
	var plume: float = plume_at(img, h) * e * smoothstep(0.25, 0.6, n) * PLUME_GAIN
	var wall_h: float = num("Wall Height")
	var held: float = 1.0 - (1.0 - _hold(b)) * smoothstep(wall_h * 0.8, wall_h, h + SINK)
	var cap: float = minf(held, 1.0 - smoothstep(wall_h * 0.6, wall_h, h))
	return ((body + press + climb) * cap + plume * held) * num("Density")


#Share 0..1 of the spill that billow noise n keeps at spill weight s, so the far reach ends in ragged tongues.
static func _fray(s: float, n: float) -> float:
	var thr: float = lerpf(FRAY.y, FRAY.x, smoothstep(0.0, FRAY.z, s))
	return smoothstep(thr - FRAY.w, thr + FRAY.w, n)


#Share 0..1 of the wall climb band at wall distance b px: full at the face, gone FACE.y px from a wall piece.
static func wall_face(b: float) -> float:
	return 1.0 - smoothstep(FACE.x, FACE.y, b)


#Layer profile at u, the height over the level ground as a share of the layer top, as cyf_profile.
func profile(u: float) -> float:
	var k: float = maxf(u, 0.0)
	return exp(-THIN * k) * (1.0 - smoothstep(0.45, 1.0, k))


#Share of billow noise n kept at layer height share u, as cyf_erode.
static func erode(n: float, u: float) -> float:
	var thr: float = lerpf(ERODE.x, ERODE.y, clampf(u, 0.0, 1.0))
	return smoothstep(thr - 0.1, thr + 0.2, n)


#Layer top in world units over the level ground, as cyf_top.
func layer_top(amt: float, e: float, patch: float, n: float) -> float:
	return depth(amt, e, patch) * lerpf(TOP_SHARE.x, TOP_SHARE.y, n) + num("Thin Height")


#Wall tongue top in world units, as cyf_tongue_top.
func tongue_top(near: float, ridge: float, patch: float) -> float:
	return num("Wall Height") * (0.25 + 0.5 * near) * (0.4 + 0.6 * ridge * (0.5 + 0.5 * patch))


#Layer top t in world units over the floor eased toward Wall Height over the ground, as cyf_top_held.
func top_held(t: float) -> float:
	return t / pow(1.0 + pow(t / (num("Wall Height") + SINK), 4.0), 0.25)


#Plume height of source s in world units: Plume Height times its Rise, less on a segment.
func plume_top(s: Dictionary) -> float:
	return num("Plume Height") * float(s["rise"]) * (SEG_PLUME if s["kind"] == "segment" else 1.0)


#Plume share at img and hp world units over the ground with no sway, puffs or segment breaks, as cyf_plume.
func plume_at(img: Vector2, hp: float) -> float:
	var best: float = 0.0
	for s: Dictionary in sources:
		var top: float = plume_top(s)
		if top < 1.0 or hp >= top:
			continue
		var u: float = maxf(hp, 0.0) / top
		var d: float = img.distance_to(Geometry2D.get_closest_point_to_segment(img, s["a"], s["b"]))
		var rad: float = float(s["radius"]) * lerpf(PLUME_R.x, PLUME_R.y, u) * (SEG_PLUME if s["kind"] == "segment" else 1.0)
		var fade: float = (1.0 - 0.45 * u) * (1.0 - smoothstep(0.55, 1.0, u))
		best = maxf(best, float(s["strength"]) * exp(-d * d / (rad * rad)) * fade)
	return best


#Edge ease 0..1 at inside distance r and wall distance b px and source strength src: over WALL_EASE where the nearest
#edge is a wall face, eased in slowly over Border Width where it is open coast, narrower near a source, as cyf_edge at
#mean front and noise.
func edge_ease(r: float, b: float, src: float = 0.0) -> float:
	var w: float = walled(r, b)
	var k: float = smoothstep(0.0, lerpf(num("Border Width") * 1.1 * (1.0 - 0.7 * src), WALL_EASE, w), r)
	return lerpf(k * k, k, w)


#Share 0..1 of the nearest walled-area edge at inside distance r and wall distance b px that is a wall face rather than
#open coast or cliff.
static func walled(r: float, b: float) -> float:
	return 1.0 - smoothstep(12.0, 60.0, b - r)


#Mist amount 0..1 at source strength src and coverage patch: the sources or the patchy base, cut back in thin patches.
func amount(src: float, patch: float) -> float:
	return maxf(src, num("Base Density") * lerpf(0.1, 1.6, patch)) * lerpf(0.35, 1.0, patch)


#Layer depth over the level ground at amount amt, edge ease e and coverage patch.
func depth(amt: float, e: float = 1.0, patch: float = MEAN_PATCH) -> float:
	return num("Band Top") * (0.2 + 0.8 * amt) * (0.7 + 0.6 * patch) * e


#Share of the full mist height allowed at wall distance b px: none past the wall top at the face.
func _hold(b: float) -> float:
	var reach: float = num("Wall Reach")
	return smoothstep(reach * 0.5, reach * 2.5, b)


#Highest h over the ground with any mist at img on level land: the layer at full coverage and noise or a wall tongue,
#never past Wall Height, or a plume.
func top_at(img: Vector2) -> float:
	if mask_at(img).r <= 0.0:
		return 0.0
	var layer: float = top_held(layer_top(amount(mask_at(img).g, 1.0), 1.0, 1.0, 1.0)) - SINK
	var plume: float = 0.0
	for s: Dictionary in sources:
		plume = maxf(plume, plume_top(s))
	return maxf(minf(maxf(layer, num("Wall Height") * 0.8), num("Wall Height")), plume)


#Cloud tint weight at img: 0 outside the walls, easing to Cloud Darken over CLOUD_EDGE px inside.
func cloud_weight(img: Vector2) -> float:
	return smoothstep(0.0, CLOUD_EDGE, inside_px(img)) * num("Cloud Darken")
