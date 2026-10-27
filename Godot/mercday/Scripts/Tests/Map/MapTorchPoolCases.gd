class_name MapTorchPoolCases extends RefCounted
#Torch pool cases for MapDayNightTests: light_map G base y, pool_at and torch_pool; never writes Baked/.

const B: String = MapData.BAKED_DIR
const SH: String = "res://Scripts/Map/Shaders/"
const STEPS: String = "res://addons/map_baker/steps/"


static func run_all(res: Dictionary) -> void:
	var light: GDScript = load(STEPS + "BakeLightMap.gd") as GDScript
	_pool_falloff(res, light)
	_baked_torch_y(res, light)
	_shader_torch_pool(res)


#Rows of Baked/fire_list.json, or [] when absent.
static func rows() -> Array:
	return MapTestFixtures.baked_json("fire_list").get("rows", [])


#Baked/light_map.res, an empty Image when it does not load; null, after a failed check, until fire_list and light_map are baked.
static func light_map(res: Dictionary) -> Image:
	if not (MapTestFixtures.require_baked(res, "fire_list") and MapTestFixtures.require_baked(res, "light_map")):
		return null
	var img: Image = ResourceLoader.load(B + "light_map.res") as Image
	return img if img != null else Image.new()


#Block (bx, bz) holds R of the strongest splat of rows and G of a fire at that R, within 1 for rounding; ruin blocks pass.
static func block_ok(light: GDScript, rows_in: Array, data: PackedByteArray, w: int, bx: int, bz: int) -> bool:
	var j: int = bz * w + bx
	if data[2 * j + 1] == 255:
		return true
	var drop: float = float(light.get("BRAZIER_DECK_DROP"))
	var rad_brazier: float = float(light.get("RADIUS_BRAZIER"))
	var rad_torch: float = float(light.get("RADIUS_TORCH"))
	var c: Vector2 = Vector2(2 * bx + 1, 2 * bz + 1)
	var vs: PackedInt32Array = PackedInt32Array()
	var gs: PackedInt32Array = PackedInt32Array()
	for r: Dictionary in rows_in:
		if bool(r.get("out", false)):
			continue
		var brazier: bool = str(r.get("kind", "")) == "BRAZIER"
		var rad: float = rad_brazier if brazier else rad_torch
		var d: float = Vector2(float(r.get("x", 0.0)), float(r.get("z", 0.0))).distance_to(c)
		vs.append(roundi(clampf(1.0 - (d / rad) * (d / rad), 0.0, 1.0) * 255.0))
		gs.append(clampi(roundi(float(r.get("y", 0.0)) - (drop if brazier else 0.0)), 1, 254))
	var best: int = 0
	for v: int in vs:
		best = maxi(best, v)
	if absi(data[2 * j] - best) > 1 or (best == 0) != (data[2 * j] == 0):
		return false
	for k: int in vs.size():
		if vs[k] > 0 and vs[k] >= best - 1 and gs[k] == data[2 * j + 1]:
			return true
	return best == 0 and data[2 * j + 1] == 0


static func _pool_falloff(res: Dictionary, light: GDScript) -> void:
	var pool: Callable = func(l: float, dy: float) -> float: return float(light.call("pool_at", l, dy))
	TestFixtures.check(res, "pool ends at POOL_RY below a torch",
		pool.call(1.0, 10.0) == 0.0 and pool.call(1.0, 7.9) > 0.0)
	var w: int = int(light.get("W"))
	var buf: PackedByteArray = PackedByteArray()
	buf.resize(w * int(light.get("H")))
	var gy: PackedByteArray = buf.duplicate()
	light.call("splat", buf, gy, 101.0, 90.0, 101.0, float(light.get("RADIUS_TORCH")))
	var a: int = 50 * w + 52
	var b: int = 50 * w + 50
	TestFixtures.check(res, "fragment 4 px from a torch gets over half", buf[a] / 255.0 > 0.5
		and pool.call(buf[a] / 255.0, 0.0) > 0.5 and pool.call(buf[b] / 255.0, 4.0) > 0.5 and gy[a] == 90 and gy[b] == 90,
		"R %d %d G %d %d" % [buf[a], buf[b], gy[a], gy[b]])


static func _baked_torch_y(res: Dictionary, light: GDScript) -> void:
	var img: Image = light_map(res)
	if img == null:
		return
	var list: Array = rows()
	if list.is_empty() or img.get_format() != Image.FORMAT_RG8:
		TestFixtures.check(res, "fire_list and an RG8 light_map readable", false, "%d rows" % list.size())
		return
	var data: PackedByteArray = img.get_data()
	var w: int = img.get_width()
	var n: int = 0
	var bad: int = 0
	var off: int = 0
	for r: Dictionary in list:
		var y: float = float(r.get("y", -1.0))
		off += 0 if y >= 1.0 and y <= 254.0 else 1
		if str(r.get("kind", "")) == "TORCH" and not bool(r.get("out", false)):
			n += 1
			bad += 0 if block_ok(light, list, data, w, int(float(r.get("x", 0.0))) >> 1, int(float(r.get("z", 0.0))) >> 1) else 1
	TestFixtures.check(res, "baked torch texels hold the torch y", n > 0 and bad == 0,
		"%d of %d" % [bad, n])
	var unset: int = 0
	for j: int in range(0, data.size(), 2):
		unset += 1 if data[j] > 0 and data[j + 1] == 0 else 0
	TestFixtures.check(res, "no lit block has G 0; every fire y in 1..254", unset == 0 and off == 0,
		"%d blocks %d fires" % [unset, off])


static func _shader_torch_pool(res: Dictionary) -> void:
	MapTestFixtures.shader_calls(res, "map_common defines torch_pool", SH + "map_common.gdshaderinc",
		["float torch_pool(vec4 lm, float wy)"])
	for f: String in ["map_prop.gdshader", "map_terrain.gdshader"]:
		MapTestFixtures.shader_calls(res, f + " pools torches at the vertex height", SH + f,
			["v_wy = VERTEX.y;", "torch_pool(lm, v_wy)"])
