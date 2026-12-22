@tool
class_name MapData extends RefCounted
#Loads baked map images and the terrain chunk index on first use; headless-safe, needs no map scene.
#A missing bake returns null or 0 everywhere; callers decide whether to warn.

const BAKED_DIR: String = "res://Resources/Map/Baked/"
const TERRAIN_INDEX: String = BAKED_DIR + "terrain/index.tres"
const WORLD_SCENE: String = "res://Scenes/Map/World.tscn"
const TERRAIN_MATERIAL: String = "res://Resources/Map/Materials/terrain.tres"
const WATER_MATERIAL: String = "res://Resources/Map/Materials/water.tres"
const NATION_MASK: int = 0x7F
const SETTLE_LEVEL_FILE: String = "settle_level.res"
const ROUTE_LEVEL_FILE: String = "route_level.res"
const SHORTCUTS_FILE: String = "route_shortcuts.json"

static var _cache: Dictionary = {}


static func block_level() -> Image:
	return _image(&"block_level")


static func block_nation() -> Image:
	return _image(&"block_nation")


static func block_nation_texture() -> Texture2D:
	if _cache.has(&"nation_tex"):
		return _cache[&"nation_tex"]
	return _texture(&"nation_tex", block_nation())


#Hover lift group per block (BakeLiftGroups) in the block_nation byte format; block_nation without that bake.
static func block_lift() -> Image:
	if not _cache.has(&"block_lift"):
		_cache[&"block_lift"] = _image(&"block_lift") if ResourceLoader.exists(BAKED_DIR + "block_lift.res") else block_nation()
	return _cache[&"block_lift"]


static func block_lift_texture() -> Texture2D:
	if _cache.has(&"lift_tex"):
		return _cache[&"lift_tex"]
	return _texture(&"lift_tex", block_lift())


static func cam_field() -> Image:
	return _image(&"cam_field")


#Palette index per block (BakePalette); index 128 and up is water. Null without a bake.
static func cell_color() -> Image:
	return _image(&"cell_color")


static func cell_index_texture() -> Texture2D:
	if _cache.has(&"cell_tex"):
		return _cache[&"cell_tex"]
	var img: Image = _image(&"cell_color")
	if img == null:
		img = _level_to_palette(block_level())
	return _texture(&"cell_tex", img)


#Editor layer view only: the merged block levels as one R8 texture; null without a bake.
static func block_level_texture() -> Texture2D:
	if _cache.has(&"level_tex"):
		return _cache[&"level_tex"]
	return _texture(&"level_tex", block_level())


#Light pool bytes per block (BakeLightMap); 1x1 black without a bake so the global is always bound.
static func light_map_texture() -> Texture2D:
	if _cache.has(&"light_tex"):
		return _cache[&"light_tex"]
	var img: Image = _image(&"light_map")
	if img == null:
		img = Image.create_empty(1, 1, false, Image.FORMAT_R8)
	return _texture(&"light_tex", img)


#Settlement night light RGBA8 (BakeSettleLight); 1x1 dark without a bake so the global is always bound.
static func settle_light_texture() -> Texture2D:
	if _cache.has(&"settle_light_tex"):
		return _cache[&"settle_light_tex"]
	var img: Image = _image(&"settle_light")
	if img == null:
		img = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	return _texture(&"settle_light_tex", img)


#Shore distance per block (BakeShoreDist); 1x1 open sea without a bake so the global is always bound.
static func shore_dist_texture() -> Texture2D:
	if _cache.has(&"shore_tex"):
		return _cache[&"shore_tex"]
	var img: Image = _image(&"shore_dist")
	if img == null:
		img = Image.create_empty(1, 1, false, Image.FORMAT_R8)
		img.fill(Color8(255, 0, 0))
	return _texture(&"shore_tex", img)


#River flow angle, class and speed per block (BakeWaterFlow); 1x1 class 0 without a bake so the global is always bound.
static func water_flow_texture() -> Texture2D:
	if _cache.has(&"flow_tex"):
		return _cache[&"flow_tex"]
	var img: Image = _image(&"water_flow")
	if img == null:
		img = Image.create_empty(1, 1, false, Image.FORMAT_RG8)
	return _texture(&"flow_tex", img)


#Texture of img (null for a null img), cached under key.
static func _texture(key: StringName, img: Image) -> Texture2D:
	var tex: Texture2D = ImageTexture.create_from_image(img) if img != null else null
	_cache[key] = tex
	return tex


static func chunk_index() -> MapChunkIndex:
	if _cache.has(&"terrain_index"):
		return _cache[&"terrain_index"]
	var idx: MapChunkIndex = null
	if ResourceLoader.exists(TERRAIN_INDEX):
		idx = load(TERRAIN_INDEX) as MapChunkIndex
	_cache[&"terrain_index"] = idx
	return idx


#Nation id 0..11 under image px p; islet blocks report their nation (bit 7 cleared).
static func nation_at_img(p: Vector2) -> int:
	return _byte_at(block_nation(), p) & NATION_MASK


#Raw block_nation byte under image px p: nation id in bits 0-6, islet bit 7.
static func nation_byte_at_img(p: Vector2) -> int:
	return _byte_at(block_nation(), p)


#Raw block_lift byte under image px p, the byte the map shaders lift ground by: nation bits 0-6, no-lift bit 7.
static func lift_byte_at_img(p: Vector2) -> int:
	return _byte_at(block_lift(), p)


#Reads the runtime terrain patch while one is active.
static func level_at_img(p: Vector2) -> int:
	var patched: Image = MapTerrainPatch.patched_level()
	return _byte_at(patched if patched != null else block_level(), p)


#Level codes of the image level_at_img reads, one byte per block, BLOCKS_X per row; empty without a bake.
static func level_bytes() -> PackedByteArray:
	var patched: Image = MapTerrainPatch.patched_level()
	var img: Image = patched if patched != null else block_level()
	if img == null:
		return PackedByteArray()
	var hit: Array = _cache.get(&"level_bytes", [])
	if hit.size() == 2 and hit[0] == img:
		return hit[1]
	var bytes: PackedByteArray = img.get_data()
	_cache[&"level_bytes"] = [img, bytes]
	return bytes


#Any baked image by file stem (river_mask, sea_frac, ...); null when absent.
static func baked_image(key: StringName) -> Image:
	return _image(key)


#Baked route network with the baked foot connectors added once as MODE_CUT edges, or null when absent. The instance
#is private, so a later RouteNetwork.load_baked() leaves its runtime edges in place.
static func routes() -> RouteNetwork:
	if not _cache.has(&"routes"):
		var net: RouteNetwork = RouteNetwork.load_baked(ResourceLoader.CACHE_MODE_IGNORE)
		if net != null:
			net.apply_shortcuts(read_json(BAKED_DIR + SHORTCUTS_FILE))
		_cache[&"routes"] = net
		RouteMeasure.reset()
	return _cache[&"routes"]


static func has_bake() -> bool:
	return ResourceLoader.exists(TERRAIN_INDEX)


#Drops every cached load so the next call reads the files again (after a bake).
static func reset() -> void:
	_cache.clear()
	RouteMeasure.reset()
	MapVehicleGround.reset()
	MapVehicleTimetable.reset()


static func merge_levels(level: PackedByteArray, over: PackedByteArray) -> PackedByteArray:
	if over.size() != level.size():
		return level
	var out: PackedByteArray = level.duplicate()
	for j: int in out.size():
		out[j] = over[j] - 1 if over[j] > 0 else level[j]
	return out


#The parsed JSON of a file, or null when the file is missing.
static func read_json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


static func _image(key: StringName) -> Image:
	if _cache.has(key):
		return _cache[key]
	var path: String = BAKED_DIR + String(key) + ".res"
	var img: Image = null
	if ResourceLoader.exists(path):
		img = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image
	if img != null and key == &"block_level":
		for file: String in [SETTLE_LEVEL_FILE, ROUTE_LEVEL_FILE]:
			if not ResourceLoader.exists(BAKED_DIR + file):
				continue
			var over: Image = ResourceLoader.load(BAKED_DIR + file, "", ResourceLoader.CACHE_MODE_REPLACE) as Image
			if over != null:
				img = Image.create_from_data(img.get_width(), img.get_height(), false, img.get_format(),
					merge_levels(img.get_data(), over.get_data()))
	_cache[key] = img
	return img


#Maps sea and water level codes to the palette water slots; terrace levels keep their own index.
#Sea uses a native masked blit (each byte doubled into LA8 so alpha = level); only river bytes loop in script.
static func _level_to_palette(levels: Image) -> Image:
	if levels == null:
		return null
	var w: int = levels.get_width()
	var h: int = levels.get_height()
	var doubled: Image = levels.duplicate() as Image
	doubled.resize(w * 2, h, Image.INTERPOLATE_NEAREST)
	var land_mask: Image = Image.create_from_data(w, h, false, Image.FORMAT_LA8, doubled.get_data())
	var out: Image = Image.create_empty(w, h, false, levels.get_format())
	out.fill(Color8(MapPalette.SEA_INDEX, MapPalette.SEA_INDEX, MapPalette.SEA_INDEX))
	out.blit_rect_mask(levels, land_mask, Rect2i(0, 0, w, h), Vector2i.ZERO)
	var data: PackedByteArray = out.get_data()
	var i: int = data.find(MapConst.LEVEL_WATER)
	while i >= 0:
		data[i] = MapPalette.RIVER_INDEX
		i = data.find(MapConst.LEVEL_WATER, i + 1)
	return Image.create_from_data(w, h, false, out.get_format(), data)


static func _byte_at(img: Image, p: Vector2) -> int:
	if img == null:
		return 0
	var b: Vector2i = MapSpace.img_to_block(p)
	if b.x < 0 or b.y < 0 or b.x >= img.get_width() or b.y >= img.get_height():
		return 0
	return img.get_pixel(b.x, b.y).r8
