class_name MapFlowCases extends RefCounted
#River and lake motion: the terrain shader runs on the water clock, and the baked water_flow points every river cell
#downstream into the sea or a river or lake cell no farther from the mouth and no higher than itself.

const TERRAIN_SHADER: String = "res://Scripts/Map/Shaders/map_terrain.gdshader"
const FLOW_PATH: String = "res://Resources/Map/Baked/water_flow.res"
const FLOW_NEEDLES: Array[String] = ["global uniform sampler2D map_water_flow : filter_nearest;",
	"col = river_streaks(col, v_img, float(fr & 63) * 6.28318531 / 64.0, m);", "col = lake_shimmer(col, v_img, cell);",
	"col = fall_bands(col, (face == 1 || face == 4) ? v_img.x : v_img.y, v_own.y * fall_h, m);",
	"map_water_phase * 2.0 * m", "floor(map_water_phase * 3.0)", "col *= water_side_mul;"]
const INPUTS: PackedStringArray = ["river_mask", "sea_frac", "pond_mask", "block_level", "settle_level", "route_level"]


static func run(res: Dictionary) -> void:
	MapTestFixtures.shader_calls(res, "terrain shader streams rivers, lakes and waterfalls", TERRAIN_SHADER, FLOW_NEEDLES)
	var src: String = FileAccess.get_file_as_string(TERRAIN_SHADER)
	TestFixtures.check(res, "terrain shader animates by the water clock only", not src.is_empty() and not src.contains("TIME"),
		"")
	var img: Image = ResourceLoader.load(FLOW_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as Image \
		if ResourceLoader.exists(FLOW_PATH) else null
	if img == null:
		print("SKIP river flow bake | water_flow.res not baked")
		return
	var w: int = img.get_width()
	var h: int = img.get_height()
	var sized: bool = img.get_format() == Image.FORMAT_RG8 and w == MapConst.BLOCKS_X and h == MapConst.BLOCKS_Y
	TestFixtures.check(res, "water_flow is one RG8 texel per map cell", sized, "%dx%d" % [w, h])
	if not sized:
		return
	var got: Dictionary = {}
	for key: String in INPUTS:
		got[key] = MapTestFixtures.baked_bytes(key)
		if (got[key] as PackedByteArray).size() != w * h:
			print("SKIP river flow downstream | %s not baked at the map size" % key)
			return
	var lv: PackedByteArray = MapData.merge_levels(MapData.merge_levels(got["block_level"], got["settle_level"]),
		got["route_level"])
	BakeTerrainGreedy.mark_pond(lv, got["pond_mask"])
	var cls: PackedByteArray = BakeWaterFlow.classes(got["river_mask"], got["sea_frac"], got["pond_mask"])
	_downstream(res, img.get_data(), w, h, lv, BakeWaterFlow.distances(cls, lv, w, h))


static func _downstream(res: Dictionary, d: PackedByteArray, w: int, h: int, lv: PackedByteArray,
		dist: PackedInt32Array) -> void:
	var rivers: int = 0
	var cells: int = w * h
	var slow: Array[String] = []
	var wrong: Array[String] = []
	var moving: Array[String] = []
	for i: int in cells:
		var r: int = d[i * 2]
		var speed: int = d[i * 2 + 1]
		if r >> 6 != BakeWaterFlow.RIVER:
			if speed != 0:
				moving.append("%d,%d class %d speed %d" % [i % w, i / w, r >> 6, speed])
			continue
		rivers += 1
		if speed == 0:
			slow.append("%d,%d" % [i % w, i / w])
		var k: int = BakeWaterFlow.octant(r & 63)
		var x: int = i % w + BakeWaterFlow.DX[k]
		var y: int = i / w + BakeWaterFlow.DY[k]
		var j: int = y * w + x
		var c: int = d[j * 2] >> 6 if x >= 0 and y >= 0 and x < w and y < h else BakeWaterFlow.NONE
		if c == BakeWaterFlow.SEA:
			continue
		if c == BakeWaterFlow.NONE or dist[i] == BakeWaterFlow.UNSET or dist[j] > dist[i] \
				or MapSpace.level_height(lv[j]) > MapSpace.level_height(lv[i]):
			wrong.append("%d,%d step %d into class %d, distance %d to %d, level %d to %d" % [i % w, i / w, r & 63, c,
				dist[i], dist[j], lv[i], lv[j]])
	TestFixtures.check(res, "water_flow river cells all move", rivers > 0 and slow.is_empty(),
		TestFixtures.detail(slow, rivers, "river cells"))
	TestFixtures.check(res,
		"water_flow river cells point into sea or a river or lake cell no farther from the mouth and no higher, never land",
		wrong.is_empty(), TestFixtures.detail(wrong, rivers, "river cells"))
	TestFixtures.check(res, "water_flow lakes, sea and land are still", moving.is_empty(),
		TestFixtures.detail(moving, cells, "cells"))
