class_name MapNationLookTable extends RefCounted
#Per nation look rows from TSVs/MapNationLook.tsv, keyed by nation id. Day Grade and Night Grade multiply the weather
#grade by day and by night, Desaturate adds to the weather desaturation, the tints replace the weather kind tints, and
#Rain Glow (0..1) moves the rain toward a self lit Rain Tint. Thunder names the loop (under MapAmbienceTable.SOUND_DIR)
#MapWeatherSound plays for its thunder layer over the nation. A blank cell, or a nation with no row, leaves the generic
#weather look and sound as they are: grades read as white, tints carry weight 0. Cloud Tint over Cyfrolaef is weighted by
#its baked walled-area mask (MapCyfrolaefTable.mask_at), so the dark canopy fades in from the walls. Rain Tint and Rain
#Glow reach the rain, and Day Grade and Night Grade the ground, water, clouds and mist, as map wide fields sampled at
#each world point; over Cyfrolaef they fade in over WALL_EDGE px inside the walls, so the sea and the land past the walls
#keep the generic look.

const PATH: String = "res://TSVs/MapNationLook.tsv"
const COLUMNS: PackedStringArray = ["Nation", "Day Grade", "Night Grade", "Desaturate", "Cloud Tint", "Rain Tint",
	"Flash Colour", "Fog Tint", "Thunder", "Rain Glow"]
const NONE: Vector4 = Vector4(1.0, 1.0, 1.0, 0.0)
const CLEAR: Color = Color(0.0, 0.0, 0.0, 0.0)

static var _shared: MapNationLookTable = null
#Nation ids of the baked nation field, scaled nearest to CLOUD_FIELD_PX on the long side, one id per byte.
static var _field_ids: PackedByteArray = PackedByteArray()
static var _field_size: Vector2i = Vector2i.ZERO

const CLOUD_FIELD_PX: int = 512
#Image px inside the Cyfrolaef walls over which the rain tint and glow and the grades fade in.
const WALL_EDGE: float = 96.0
const NATION_FIELD: String = "nation_field.res"

#id -> {"day" Vector4 (rgb multiplier, desaturate), "night" Vector4, "cloud", "rain", "flash", "fog" Vector4 (rgb, weight),
#"rain_glow" Vector4 (glow in x), "thunder" String (res path, "" when blank)}.
var _by_id: Dictionary = {}
var errors: PackedStringArray = PackedStringArray()
var _cloud_tex: ImageTexture = null
var _cloud_field: ImageTexture = null
var _rain_field: ImageTexture = null
var _glow_field: ImageTexture = null
var _grade_fields: Array[ImageTexture] = [null, null]


static func shared() -> MapNationLookTable:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(PATH))
	return _shared


static func from_rows(rows: Array[Dictionary]) -> MapNationLookTable:
	var t: MapNationLookTable = MapNationLookTable.new()
	for d: Dictionary in rows:
		var nation: String = str(d.get("Nation", "")).strip_edges()
		if nation.is_empty():
			continue
		var id: int = MapAmbienceTable.nation_id(nation)
		if id <= 0:
			t.errors.append("MapNationLook: unknown nation " + nation)
			continue
		var desat: float = MapWeatherKinds._unit(d, "Desaturate")
		var day: Color = MapWeatherKinds._color(d, "Day Grade", MapWeatherKinds.WHITE)
		var night: Color = MapWeatherKinds._color(d, "Night Grade", MapWeatherKinds.WHITE)
		var look: Dictionary = {
			"day": Vector4(day.r, day.g, day.b, desat),
			"night": Vector4(night.r, night.g, night.b, desat),
			"cloud": _tint(d, "Cloud Tint"),
			"rain": _tint(d, "Rain Tint"),
			"flash": _tint(d, "Flash Colour"),
			"fog": _tint(d, "Fog Tint"),
			"rain_glow": Vector4(MapWeatherKinds._unit(d, "Rain Glow"), 0.0, 0.0, 0.0),
			"thunder": _sound(d, "Thunder"),
		}
		t._by_id[id] = look
	return t


static func _sound(d: Dictionary, col: String) -> String:
	var file: String = str(d.get(col, "")).strip_edges()
	return MapAmbienceTable.SOUND_DIR + file if not file.is_empty() else ""


#The generic look every field falls back to.
static func plain() -> Dictionary:
	return {"day": NONE, "night": NONE, "cloud": Vector4.ZERO, "rain": Vector4.ZERO, "flash": Vector4.ZERO,
		"fog": Vector4.ZERO, "rain_glow": Vector4.ZERO, "thunder": ""}


func has(id: int) -> bool:
	return _by_id.has(id)


#The nation's look, or plain() for a nation with no row.
func look_of(id: int) -> Dictionary:
	return _by_id.get(id, plain())


#Every Thunder loop path the table names.
func thunder_paths() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for id: int in _by_id:
		var path: String = _by_id[id]["thunder"]
		if not path.is_empty() and not out.has(path):
			out.append(path)
	return out


#256 x 1 row: pixel id holds the nation's Cloud Tint rgb with its weight in alpha; pixel 0 and rowless nations are 0.
func cloud_texture() -> ImageTexture:
	if _cloud_tex == null:
		var img: Image = Image.create_empty(MapNations.TEX_SIZE, 1, false, Image.FORMAT_RGBA8)
		img.fill(CLEAR)
		for id: int in _by_id:
			var c: Vector4 = _by_id[id]["cloud"]
			if id > 0 and id < MapNations.TEX_SIZE:
				img.set_pixel(id, 0, Color(c.x, c.y, c.z, c.w))
		_cloud_tex = ImageTexture.create_from_image(img)
	return _cloud_tex


#Map wide cloud tint field for linear sampling by image uv: each texel holds its nation's Cloud Tint rgb premultiplied
#by the weight, with the weight in alpha, so a border blends the tints; 1 x 1 clear when the nation field is not baked.
func cloud_field() -> ImageTexture:
	if _cloud_field == null:
		var cyf: MapCyfrolaefTable = MapCyfrolaefTable.shared() if MapCyfrolaefTable.has_mask() else null
		_cloud_field = _field(_premul(_tints("cloud")), CLEAR, Callable() if cyf == null else cyf.cloud_weight)
	return _cloud_field


#Rain Tint field laid out as cloud_field; Cyfrolaef texels weigh wall_weight.
func rain_field() -> ImageTexture:
	if _rain_field == null:
		_rain_field = _field(_premul(_tints("rain")), CLEAR, wall_weight)
	return _rain_field


#Rain Glow field laid out as cloud_field: r holds the glow times the weight, alpha the weight.
func glow_field() -> ImageTexture:
	if _glow_field == null:
		var glows: Dictionary = {}
		for id: int in _by_id:
			var g: float = (_by_id[id]["rain_glow"] as Vector4).x
			glows[id] = Vector4(g, 0.0, 0.0, 1.0 if g > 0.0 else 0.0)
		_glow_field = _field(_premul(glows), CLEAR, wall_weight)
	return _glow_field


#Day Grade (or Night Grade) field laid out as cloud_field for the shaders' nation_grade_at: rgb holds the grade multiplier
#clamped to 0..1 and alpha 1 - Desaturate, so a white texel grades nothing and a border blends the grades; Cyfrolaef
#texels fade in by wall_weight. 1 x 1 white when the nation field is not baked.
func grade_field(night: bool) -> ImageTexture:
	var i: int = 1 if night else 0
	if _grade_fields[i] == null:
		var grades: Dictionary = {}
		for id: int in _by_id:
			var g: Vector4 = _by_id[id]["night" if night else "day"]
			grades[id] = Color(g.x, g.y, g.z, 1.0 - g.w)
		_grade_fields[i] = _field(grades, Color.WHITE, wall_weight)
	return _grade_fields[i]


#0..1 share of the Cyfrolaef look at image px img: ramps over WALL_EDGE inside the walls; 1 without a mask bake.
static func wall_weight(img: Vector2) -> float:
	if not MapCyfrolaefTable.has_mask():
		return 1.0
	return smoothstep(0.0, WALL_EDGE, MapCyfrolaefTable.inside_px(img))


func _tints(key: String) -> Dictionary:
	var out: Dictionary = {}
	for id: int in _by_id:
		out[id] = _by_id[id][key]
	return out


#Tints (rgb, weight) as colours with the rgb premultiplied by the weight.
static func _premul(tints: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: int in tints:
		var c: Vector4 = tints[id]
		var w: float = clampf(c.w, 0.0, 1.0)
		out[id] = Color(clampf(c.x, 0.0, 1.0) * w, clampf(c.y, 0.0, 1.0) * w, clampf(c.z, 0.0, 1.0) * w, w)
	return out


#Field over the nation field: a texel of a nation in texels (id -> Color) holds bg moved toward that colour by the
#weight, weigh(img px) for Cyfrolaef texels when valid and 1 otherwise; every other texel holds bg.
func _field(texels: Dictionary, bg: Color, weigh: Callable) -> ImageTexture:
	_load_field_ids()
	var size: Vector2i = Vector2i.ONE if _field_ids.is_empty() else _field_size
	var img: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(bg)
	if _field_ids.is_empty():
		return ImageTexture.create_from_image(img)
	var lut: PackedColorArray = PackedColorArray()
	lut.resize(256)
	var has: PackedByteArray = PackedByteArray()
	has.resize(256)
	for id: int in texels:
		if id > 0 and id < 256:
			lut[id] = texels[id]
			has[id] = 1
	var px: Vector2 = Vector2(float(MapConst.IMG_W) / size.x, float(MapConst.IMG_H) / size.y)
	var out: PackedByteArray = img.get_data()
	for i: int in _field_ids.size():
		var id: int = _field_ids[i]
		if has[id] == 0:
			continue
		var w: float = 1.0
		if id == MapCyfrolaefTable.NATION and weigh.is_valid():
			w = weigh.call(Vector2(i % size.x + 0.5, floorf(float(i) / size.x) + 0.5) * px)
		var c: Color = bg.lerp(lut[id], w)
		out[i * 4] = roundi(clampf(c.r, 0.0, 1.0) * 255.0)
		out[i * 4 + 1] = roundi(clampf(c.g, 0.0, 1.0) * 255.0)
		out[i * 4 + 2] = roundi(clampf(c.b, 0.0, 1.0) * 255.0)
		out[i * 4 + 3] = roundi(clampf(c.a, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, out))


static func _load_field_ids() -> void:
	if not _field_ids.is_empty():
		return
	var path: String = MapData.BAKED_DIR + NATION_FIELD
	var field: Image = load(path) as Image if ResourceLoader.exists(path) else null
	if field == null or field.is_empty():
		return
	var img: Image = field.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	var k: float = float(CLOUD_FIELD_PX) / float(maxi(img.get_width(), img.get_height()))
	if k < 1.0:
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_NEAREST)
	img.convert(Image.FORMAT_RGBA8)
	var data: PackedByteArray = img.get_data()
	var ids: PackedByteArray = PackedByteArray()
	ids.resize(img.get_width() * img.get_height())
	for i: int in ids.size():
		ids[i] = data[i * 4 + 1]
	_field_ids = ids
	_field_size = Vector2i(img.get_width(), img.get_height())


func bind() -> void:
	MapUniforms.bind_texture(&"map_nation_cloud", cloud_field())
	MapUniforms.bind_texture(&"map_nation_grade", grade_field(false))
	MapUniforms.bind_texture(&"map_nation_grade_night", grade_field(true))


#base moved toward the tint rgb by its weight.
static func tinted(base: Vector3, tint: Vector4) -> Vector3:
	return base.lerp(Vector3(tint.x, tint.y, tint.z), clampf(tint.w, 0.0, 1.0))


#Weather grade a times nation grade b: rgb multiply, desaturation combined as 1 - (1 - a)(1 - b).
static func combine_grade(a: Vector4, b: Vector4) -> Vector4:
	return Vector4(a.x * b.x, a.y * b.y, a.z * b.z, 1.0 - (1.0 - a.w) * (1.0 - b.w))


static func _tint(d: Dictionary, col: String) -> Vector4:
	var raw: String = str(d.get(col, "")).strip_edges()
	if not (raw.begins_with("#") and Color.html_is_valid(raw)):
		return Vector4.ZERO
	var c: Color = Color.html(raw)
	return Vector4(c.r, c.g, c.b, 1.0)
