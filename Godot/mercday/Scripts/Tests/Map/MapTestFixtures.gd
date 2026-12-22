class_name MapTestFixtures extends RefCounted

#Synthetic level, nation, height and water images, a cropped real-source context, a baked-data guard and a shader check.
#Fixture layout in image px: sea ring, land x16..143 y16..103 split at x80 into nations 1 and 2, an islet of
#nation 1 at x4..11 y4..11, a plateau and a lake in nation 2, and a river column in nation 1.

const FIX_W: int = 160
const FIX_H: int = 120
const LAND_GRAY: int = 140
const PLATEAU_GRAY: int = 200
const BASE_LEVEL: int = 5
const RIVER_COLOR: Color = Color("#689cb2")
const LAKE_COLOR: Color = Color("#40808c")
const NATION_COLORS: Array = [Color("#e6194b"), Color("#f58231")]
const SPLIT_X: int = 80
const LAND_RECT: Rect2i = Rect2i(16, 16, 128, 88)
const ISLET_RECT: Rect2i = Rect2i(4, 4, 8, 8)
const PLATEAU_RECT: Rect2i = Rect2i(100, 40, 20, 40)
const RIVER_RECT: Rect2i = Rect2i(40, 16, 4, 88)
const LAKE_RECT: Rect2i = Rect2i(120, 88, 4, 4)


#Memory-only context: put_image never writes under Baked/.
class MemoryCtx extends MapBakeContext:
	func put_image(key: String, img: Image, _save: bool) -> void:
		put_value(key, img)


	func put_json(key: String, v: Variant) -> void:
		put_value(key, v)


	func put_resource(key: String, res: Resource) -> void:
		put_value(key, res)


class StubMerc extends MapMercVehicles:
	var active: bool = false
	var at: Vector2 = Vector2.ZERO

	func link_count() -> int:
		return 1 if active else 0

	func pose_at(_minute: int, _frac: float = 0.0) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		if active:
			out.append({"entry_id": 9, "kind": &"coach", "img": at, "heading": 0.0, "moving": true, "state": 2, "shared": 0,
				"id": 0})
		return out


static func height_image() -> Image:
	var img: Image = _blank(FIX_W, FIX_H, Color8(MapConst.SEA_GRAY, MapConst.SEA_GRAY, MapConst.SEA_GRAY))
	img.fill_rect(LAND_RECT, Color8(LAND_GRAY, LAND_GRAY, LAND_GRAY))
	img.fill_rect(ISLET_RECT, Color8(LAND_GRAY, LAND_GRAY, LAND_GRAY))
	img.fill_rect(PLATEAU_RECT, Color8(PLATEAU_GRAY, PLATEAU_GRAY, PLATEAU_GRAY))
	return img


static func water_image() -> Image:
	var img: Image = _blank(FIX_W, FIX_H, Color(0, 0, 0, 0))
	img.fill_rect(RIVER_RECT, RIVER_COLOR)
	img.fill_rect(LAKE_RECT, LAKE_COLOR)
	return img


#Opaque land colour over the land and islet so wcol only fires where both layers say so.
static func land_image() -> Image:
	var img: Image = _blank(FIX_W, FIX_H, Color(0, 0, 0, 0))
	img.fill_rect(LAND_RECT, Color8(LAND_GRAY, LAND_GRAY, LAND_GRAY))
	img.fill_rect(ISLET_RECT, Color8(LAND_GRAY, LAND_GRAY, LAND_GRAY))
	return img


static func water_palette() -> Dictionary:
	var river: String = "#" + RIVER_COLOR.to_html(false)
	var lake: String = "#" + LAKE_COLOR.to_html(false)
	return {"layer": "Water Color", "classes": [
		{"id": 2, "name": "Shallows", "light": river, "base": river, "dark": river},
		{"id": 3, "name": "Lake", "light": lake, "base": lake, "dark": lake}],
		"lookup": {river: {"class": "Shallows", "tone": "base"}, lake: {"class": "Lake", "tone": "base"}}}


static func nations_image() -> Image:
	var img: Image = _blank(FIX_W, FIX_H, Color(0, 0, 0, 0))
	var left: Rect2i = Rect2i(LAND_RECT.position, Vector2i(SPLIT_X - LAND_RECT.position.x, LAND_RECT.size.y))
	img.fill_rect(left, NATION_COLORS[0])
	img.fill_rect(Rect2i(SPLIT_X, LAND_RECT.position.y, LAND_RECT.end.x - SPLIT_X, LAND_RECT.size.y), NATION_COLORS[1])
	img.fill_rect(ISLET_RECT, NATION_COLORS[0])
	return img


static func nations_json() -> Dictionary:
	return {"canvas": [FIX_W, FIX_H], "nations": [
		{"id": 1, "name": "Alpha", "color": "#" + NATION_COLORS[0].to_html(false)},
		{"id": 2, "name": "Beta", "color": "#" + NATION_COLORS[1].to_html(false)}]}


#A context holding the synthetic height, water and nation sources under their src/ keys.
static func fixture_ctx() -> MapBakeContext:
	var ctx: MapBakeContext = MemoryCtx.new()
	ctx.put_value("src/map-height.png", height_image())
	ctx.put_value("src/map-color-water.png", water_image())
	ctx.put_value("src/map-color-land.png", land_image())
	ctx.put_value("src/map-water-palette.json", water_palette())
	ctx.put_value("src/map-nations.png", nations_image())
	ctx.put_value("src/map-nations.json", nations_json())
	ctx.put_value("src/map-bridges.json", {"bridges": []})
	return ctx


#BakeNations needs the full canvas: the fixture nations sit at the play rect origin of a canvas-sized image.
static func full_nations_ctx() -> MapBakeContext:
	var ctx: MapBakeContext = fixture_ctx()
	var canvas: Image = _blank(MapConst.IMG_W, MapConst.IMG_H, Color(0, 0, 0, 0))
	canvas.blit_rect(nations_image(), Rect2i(0, 0, FIX_W, FIX_H), Vector2i(MapConst.PAD_L, MapConst.PAD_T))
	ctx.put_value("src/map-nations.png", canvas)
	ctx.put_value("block_level", Image.create_empty(MapConst.BLOCKS_X, MapConst.BLOCKS_Y, false, Image.FORMAT_R8))
	return ctx


static func crop(src: Image, rect: Rect2i) -> Image:
	var out: Image = src.get_region(rect)
	out.convert(Image.FORMAT_RGBA8)
	return out


#A context holding the real height, water and land layers and palette cropped to rect (image px); null without the sources.
static func crop_ctx(rect: Rect2i) -> MapBakeContext:
	var ctx: MapBakeContext = MemoryCtx.new()
	for key: String in ["src/map-height.png", "src/map-color-water.png", "src/map-color-land.png"]:
		var img: Image = ctx.get_image(key)
		if img == null:
			return null
		ctx.put_value(key, crop(img, rect))
	if ctx.get_value("src/map-water-palette.json") == null:
		return null
	return ctx


#R8 block level image: &"flat", &"step" (right half one higher), &"islet" (centre block two higher),
#&"river" (centre column one lower).
static func level_image(w: int, h: int, pattern: StringName) -> Image:
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_R8)
	for y: int in h:
		for x: int in w:
			var v: int = BASE_LEVEL
			if pattern == &"step" and x >= w / 2:
				v += 1
			elif pattern == &"islet" and x == w / 2 and y == h / 2:
				v += 2
			elif pattern == &"river" and x == w / 2:
				v -= 1
			img.set_pixel(x, y, Color8(v, 0, 0))
	return img


#R8 nation image: id 1 left of split, id 2 from split on.
static func nation_image(w: int, h: int, split: int) -> Image:
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_R8)
	for y: int in h:
		for x: int in w:
			img.set_pixel(x, y, Color8(1 if x < split else 2, 0, 0))
	return img


#Fails one check with a clear message when the baked file for key is missing; true when present.
static func require_baked(res: Dictionary, key: String) -> bool:
	var found: bool = has_baked(key)
	TestFixtures.check(res, "baked " + key, found, "needs a Bake Map run: no %s under Baked/" % key)
	return found


#One check that the shader source at path holds every needle; the detail lists the missing ones.
static func shader_calls(res: Dictionary, label: String, path: String, needles: Array[String]) -> void:
	var src: String = FileAccess.get_file_as_string(path)
	var missing: Array[String] = []
	for needle: String in needles:
		if not src.contains(needle):
			missing.append(needle)
	TestFixtures.check(res, label, not src.is_empty() and missing.is_empty(), ", ".join(missing))


static func has_baked(key: String) -> bool:
	for ext: String in ["", ".res", ".tres", ".json"]:
		if FileAccess.file_exists(MapData.BAKED_DIR + key + ext):
			return true
	return false


#Every file under dir, keyed by path, with its modified time and size, and every directory keyed by its path with
#an empty value; a suite compares it before and after.
static func baked_listing(dir: String = MapData.BAKED_DIR) -> Dictionary:
	var out: Dictionary = {}
	for d: String in DirAccess.get_directories_at(dir):
		out[dir + d + "/"] = []
		out.merge(baked_listing(dir + d + "/"))
	for f: String in DirAccess.get_files_at(dir):
		out[dir + f] = [FileAccess.get_modified_time(dir + f), FileAccess.get_size(dir + f)]
	return out


static func node(host: Node, n: Node) -> Node:
	host.add_child(n)
	return n


static func drop(n: Node) -> void:
	if n == null:
		return
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	n.free()

#The bytes of the baked grid image Baked/<key>.res.
static func baked_bytes(key: String) -> PackedByteArray:
	return SettlementGrid.bytes_of(load(MapData.BAKED_DIR + key + ".res") as Image)

#One check per [label, got, want] row.
static func rows(res: Dictionary, table: Array) -> void:
	for row: Array in table:
		TestFixtures.check(res, str(row[0]), row[1] == row[2], "got %s want %s" % [str(row[1]), str(row[2])])


static func ints(v: Variant) -> Array:
	var out: Array = []
	for x: Variant in (v if v != null else []):
		out.append(int(x))
	return out


#A mesh of nq unit quads, each nudged 0.01 along x, with white color, back normals and corner UVs.
static func quads(nq: int) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: int in nq:
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_color(Color.WHITE)
			st.set_normal(Vector3.BACK)
			st.set_uv(c)
			st.add_vertex(Vector3(c.x + q * 0.01, c.y, 0.0))
		for t: int in [0, 1, 2, 0, 2, 3]:
			st.add_index(q * 4 + t)
	return st.commit()


#The parsed JSON at path, or null when the file is missing.
static func json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


#The baked key.json as a Dictionary; {} when it is missing or holds no object.
static func baked_json(key: String) -> Dictionary:
	var d: Variant = json(MapData.BAKED_DIR + key + ".json")
	return d as Dictionary if d is Dictionary else {}


static func baked_rows(res: Dictionary, key: String, list: String) -> Array:
	if not require_baked(res, key):
		return []
	return baked_json(key).get(list, [])


static func make_view(host: Node) -> MapView:
	return MapViewFactory.make_view(host)


#True when an anim clock under view holds a token other than the water token.
static func anim_busy(view: Node) -> bool:
	for n: Node in view.get_children():
		if n is MapAnimClock:
			for token: Variant in (n as MapAnimClock)._tokens.keys():
				if token != MapView.WATER_TOKEN:
					return true
	return false


#Disables (on) or restores each live fire clock, water clock, day/night writer and wind timer that writes the gate the
#pause check spies on.
static func hush_clocks(host: Node, on: bool) -> void:
	for type: String in ["MapAnimClock", "MapWaterClock", "MapDayNight", "MapWind"]:
		for n: Node in host.get_tree().root.find_children("*", type, true, false):
			if on and not n.has_meta(&"hush_mode"):
				n.set_meta(&"hush_mode", n.process_mode)
				n.process_mode = Node.PROCESS_MODE_DISABLED
			elif not on and n.has_meta(&"hush_mode"):
				n.process_mode = int(n.get_meta(&"hush_mode")) as Node.ProcessMode
				n.remove_meta(&"hush_mode")


static func sim_table() -> MapVehicleTimetable:
	var row: Dictionary = {"kind": "coach", "livery": "wood", "cycle_min": 1000, "offset_min": 0, "cum_km": [0.0, 125.86],
		"path": [0.0, 0.0, 200.0, 0.0], "seg": [0.0, 100.0, 0.0, 100.0, 100.0, 160.0, 100.0, 100.0, 160.0, 200.0, 100.0, 125.0,
			200.0, 1000.0, 125.0, 125.0]}
	return MapVehicleTimetable.from_data({"period_min": 1000, "vehicles": [row]})


static func _blank(w: int, h: int, color: Color) -> Image:
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return img
