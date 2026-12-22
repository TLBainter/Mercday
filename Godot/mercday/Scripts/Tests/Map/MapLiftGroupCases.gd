class_name MapLiftGroupCases extends RefCounted
#Cases for MapTerrainTests: every placed prop lifts with the ground under it, for every nation highlight.

const SHADERS: String = "res://Scripts/Map/Shaders/"
#Name, image px centre, radius px and owning nation of the Austyg islets and the Zamstrov Isles.
const AREAS: Array = [["Austyg islets", Vector2(2600, 760), 200.0, 8], ["Zamstrov Isles", Vector2(1657, 585), 160.0, 1]]
#Block at the Tanskjol river mouth.
const TANSKJOL: Vector2i = Vector2i(1652, 464)


static func run_all(res: Dictionary) -> void:
	if not (MapTestFixtures.require_baked(res, "block_lift") and MapTestFixtures.require_baked(res, "block_nation")):
		return
	var lift: PackedByteArray = MapTestFixtures.baked_bytes("block_lift")
	var nat: PackedByteArray = MapTestFixtures.baked_bytes("block_nation")
	var w: int = MapData.block_lift().get_width()
	var h: int = MapData.block_lift().get_height()
	var wet: PackedByteArray = BakeLiftGroups.water_mask(MapData.block_level(), MapData.baked_image(&"river_mask"),
		MapData.baked_image(&"pond_mask"))
	var masks: Array = BakeLiftGroups.footing_masks(w, h)
	var foot: Dictionary = _footings(res, lift, wet, w, h)
	_untagged(res, lift, w, h)
	_areas(res, lift, nat, wet, foot, w, h)
	_moved(res, lift, nat, wet)
	_water(res, lift, wet, masks[1], w)
	_debris(res, lift, wet, w, h)
	_walls(res)
	var strays: int = BakeLiftGroups.strays_of(lift, wet, masks[0], w, h, false)
	TestFixtures.check(res, "no land fragment of %d blocks or fewer sits in another lift group" % BakeLiftGroups.STRAY_BLOCKS,
		strays == 0, "%d stray blocks" % strays)
	MapTestFixtures.shader_calls(res, "prop, ground and sprite shaders read the block lift", SHADERS + "map_common.gdshaderinc",
		["global uniform sampler2D map_block_lift", "float ground_lift(vec2 img)", "float prop_lift(vec4 tag, vec2 img)"])
	MapTestFixtures.shader_calls(res, "STRUCT props never lift; islet-tagged props follow the ground",
		SHADERS + "map_common.gdshaderinc", ["if ((int(tag.w) & STRUCT_BIT) != 0) {\n\t\treturn 0.0;",
		"tag_nation(tag) == 0 || tag_islet(tag) ? ground_lift(img)"])
	MapTestFixtures.shader_calls(res, "water terrain takes the nation rim without lifting", SHADERS + "map_terrain.gdshader",
		["nation > 0 && (water || v_own.z"])
	MapTestFixtures.shader_calls(res, "map_prop lifts by prop_lift", SHADERS + "map_prop.gdshader", ["prop_lift(tag, v_img)"])
	MapTestFixtures.shader_calls(res, "map_ground lifts by ground_lift", SHADERS + "map_ground.gdshader", ["ground_lift("])
	MapTestFixtures.shader_calls(res, "map_sprite lifts by prop_lift", SHADERS + "map_sprite.gdshader", ["prop_lift("])


#Every tagged footing vertex on land of every layer but foliage stands on a block of its own lift group; returns the
#footing blocks seen. Water never lifts, so footings over water are not compared.
static func _footings(res: Dictionary, lift: PackedByteArray, wet: PackedByteArray, w: int, h: int) -> Dictionary:
	var seen: Dictionary = {}
	for layer: String in BakeLiftGroups.LAYERS:
		var o: Dictionary = {"n": 0, "bad": {}, "first": ""}
		BakeLiftGroups.each_footing(layer, w, h, func(b: int, c: int) -> void:
			o["n"] += 1
			seen[b] = c
			if wet[b] == 0 and layer != "foliage" and lift[b] != c:
				o["bad"][c] = int(o["bad"].get(c, 0)) + 1
				o["first"] = o["first"] if o["first"] != "" else "block %d,%d byte %d want %d" % [b % w, b / w, lift[b], c])
		TestFixtures.check(res, "%s: tagged footing vertices found" % layer,
			layer == "forts" or o["n"] > 0, "%d footing vertices" % o["n"])
		TestFixtures.check(res, "%s: no footing mismatch for any nation highlight" % layer, (o["bad"] as Dictionary).is_empty(),
			"%d footing vertices, mismatches per nation %s %s" % [o["n"], o["bad"], o["first"]])
	return seen


#Untagged instances (bridge decks) lift per vertex with the ground: no instance may span two lift groups.
static func _untagged(res: Dictionary, lift: PackedByteArray, w: int, h: int) -> void:
	var n: int = 0
	var split: int = 0
	var first: String = ""
	for layer: String in BakeLiftGroups.LAYERS:
		for item: Array in BakeLiftGroups.untagged_runs(layer):
			n += 1
			var groups: Dictionary = {}
			for b: int in BakeLiftGroups.vertex_blocks(item[1], item[2], item[3], w, h):
				groups[BakeLiftGroups.lift_class(lift[b])] = true
			if groups.size() > 1:
				split += 1
				first = first if first != "" else "%s at img %s groups %s" % [layer,
					BakeLiftGroups.img_of((item[1] as PackedVector3Array)[item[2]]), groups.keys()]
	TestFixtures.check(res, "untagged instances (bridge decks) sit in one lift group, cross-group bridges included",
		n > 0 and split == 0, "%d instances, %d split %s" % [n, split, first])


#In each named area, every object-bearing land block that had no lift group now lifts with the area nation.
static func _areas(res: Dictionary, lift: PackedByteArray, nat: PackedByteArray, wet: PackedByteArray, foot: Dictionary,
		w: int, h: int) -> void:
	for area: Array in AREAS:
		var centre: Vector2 = area[1]
		var r: float = area[2]
		var joined: int = 0
		var bad: int = 0
		for bz: int in range(maxi(floori((centre.y - r) / MapConst.BLOCK_PX), 0), mini(ceili((centre.y + r) / MapConst.BLOCK_PX), h)):
			for bx: int in range(maxi(floori((centre.x - r) / MapConst.BLOCK_PX), 0), mini(ceili((centre.x + r) / MapConst.BLOCK_PX), w)):
				var b: int = bz * w + bx
				if BakeLiftGroups.lift_class(nat[b]) != 0 or wet[b] != 0 or not foot.has(b):
					continue
				joined += 1 if lift[b] == area[3] else 0
				bad += 0 if lift[b] == foot[b] else 1
		TestFixtures.check(res, "%s: islet blocks under objects lift with nation %d" % [area[0], area[3]],
			joined > 0 and bad == 0, "%d islet footing blocks joined nation %d, %d mismatched" % [joined, area[3], bad])


#Land blocks whose lift group changed, per destination nation; none may drop to no group.
static func _moved(res: Dictionary, lift: PackedByteArray, nat: PackedByteArray, wet: PackedByteArray) -> void:
	var land: Dictionary = {}
	for b: int in lift.size():
		var now: int = BakeLiftGroups.lift_class(lift[b])
		if wet[b] != 0 or now == BakeLiftGroups.lift_class(nat[b]):
			continue
		land[now] = int(land.get(now, 0)) + 1
	TestFixtures.check(res, "no land block loses its lift group to none", not land.has(0), "land %s" % land)


#Water never lifts except under a bridge, route or rail span; water keeps its nation for the highlight, in block_lift
#and in the terrain tops around the Tanskjol river mouth.
static func _water(res: Dictionary, lift: PackedByteArray, wet: PackedByteArray, span: PackedByteArray, w: int) -> void:
	var lifted: int = 0
	var spanned: int = 0
	var marked: int = 0
	var first: String = ""
	for b: int in lift.size():
		if wet[b] == 0:
			continue
		marked += 1 if lift[b] != 0 and BakeLiftGroups.lift_class(lift[b]) == 0 else 0
		if BakeLiftGroups.lift_class(lift[b]) == 0:
			continue
		if span[b] != 0:
			spanned += 1
		else:
			lifted += 1
			first = first if first != "" else "block %d,%d byte %d" % [b % w, b / w, lift[b]]
	TestFixtures.check(res, "water blocks never lift outside spans and keep their nation under the islet bit",
		lifted == 0 and marked > 0, "%d lifted %s, %d under spans, %d kept a nation" % [lifted, first, spanned, marked])
	var c: Vector2i = TANSKJOL / MapConst.CHUNK_BLOCKS
	var tops: PackedInt32Array = BakeTerrainGreedy.merge_chunk(MapData.block_level(), MapData.block_lift(), c,
		MapData.baked_image(&"river_mask"), MapData.baked_image(&"pond_mask"))
	var o: Dictionary = {"water": 0, "rim": 0, "lifts": 0, "land": 0}
	for k: int in range(0, tops.size(), 5):
		var key: int = tops[k + 4]
		var byte: int = (key >> 8) & 0xff
		if BakeTerrainGreedy.water_block(key & 0xff, key & BakeTerrainGreedy.WATER_FLAG):
			o["water"] += 1
			o["rim"] += 1 if (byte & MapData.NATION_MASK) != 0 else 0
			o["lifts"] += 1 if BakeLiftGroups.lift_class(byte) != 0 else 0
		elif BakeLiftGroups.lift_class(byte) != 0:
			o["land"] += 1
	TestFixtures.check(res, "Tanskjol chunk: water tops never lift and keep a nation to highlight, land tops lift",
		o["water"] > 0 and o["lifts"] == 0 and o["rim"] > 0 and o["land"] > 0, str(o))


#Debris (foliage) with at least half its footing over water carries the islet bit; debris on land lifts with the land.
static func _debris(res: Dictionary, lift: PackedByteArray, wet: PackedByteArray, w: int, h: int) -> void:
	var foot: float = BakeLiftGroups.FOOT_EPS / MapConst.PROP_H_MAX
	var o: Dictionary = {"wet": 0, "wet_bad": 0, "dry": 0, "dry_bad": 0, "first": ""}
	BakeLiftGroups.for_each_surface("foliage", func(a: Array) -> void:
		if not (a[Mesh.ARRAY_COLOR] is PackedColorArray):
			return
		var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var tags: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var r: PackedInt32Array = BakeLiftGroups.runs(a, true)
		for k: int in range(0, r.size(), 2):
			var dry: PackedInt32Array = PackedInt32Array()
			var wet_n: int = 0
			for i: int in range(r[k], r[k + 1]):
				var q: Vector2 = BakeLiftGroups.img_of(pos[i])
				var b: int = BakeLiftGroups.block_of(q.x, q.y, w, h)
				if col[i].a > foot or b < 0:
					continue
				if wet[b] != 0:
					wet_n += 1
				else:
					dry.append(i)
			var tag: int = BakeLiftGroups.lift_class(tags[4 * r[k]])
			if wet_n > 0 and wet_n >= dry.size():
				o["wet"] += 1
				o["wet_bad"] += 0 if tag == 0 else 1
				continue
			o["dry"] += 1
			for i: int in dry:
				var q: Vector2 = BakeLiftGroups.img_of(pos[i])
				var b: int = BakeLiftGroups.block_of(q.x, q.y, w, h)
				if BakeLiftGroups.lift_class(tags[4 * i]) != BakeLiftGroups.lift_class(lift[b]):
					o["dry_bad"] += 1
					o["first"] = o["first"] if o["first"] != "" else "img %s tag %d block %d" % [q, tags[4 * i], lift[b]]
					break)
	TestFixtures.check(res, "debris in water never lifts", o["wet"] > 0 and o["wet_bad"] == 0,
		"%d in water, %d tagged to lift" % [o["wet"], o["wet_bad"]])
	TestFixtures.check(res, "debris on land lifts with the land under it", o["dry"] > 0 and o["dry_bad"] == 0,
		"%d on land, %d mismatched %s" % [o["dry"], o["dry_bad"], o["first"]])


#Great wall vertices carry STRUCT_BIT, so they claim no ground and prop_lift keeps them down.
static func _walls(res: Dictionary) -> void:
	var o: Dictionary = {"struct": 0}
	BakeLiftGroups.for_each_surface("structures", func(a: Array) -> void:
		var tags: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
		for i: int in tags.size() / 4:
			o["struct"] += 1 if (tags[4 * i + 3] & BakeWalls.STRUCT_BIT) != 0 else 0)
	TestFixtures.check(res, "great walls never lift: STRUCT vertices found, none in a lift instance run",
		o["struct"] > 0 and _struct_free(), "%d STRUCT vertices" % o["struct"])


#True when no structures instance run holds a STRUCT vertex.
static func _struct_free() -> bool:
	var ok: Array = [true]
	BakeLiftGroups.for_each_surface("structures", func(a: Array) -> void:
		var tags: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
		for tagged: bool in [true, false]:
			var r: PackedInt32Array = BakeLiftGroups.runs(a, tagged)
			for k: int in range(0, r.size(), 2):
				for i: int in range(r[k], r[k + 1]):
					if (tags[4 * i + 3] & BakeWalls.STRUCT_BIT) != 0:
						ok[0] = false)
	return ok[0]
