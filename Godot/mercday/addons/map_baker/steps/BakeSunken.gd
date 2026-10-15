@tool
class_name BakeSunken extends MapBakeStep

#Sunken ruins of ME.SUNKEN (MC:874-890): lattice over the named region, open sea footprints, occupancy 3, a sink below
#the water plane, a posed variant by hash, then the shallows ring as a full-res water code override (255 = none).
#Ruin cells go out as sunken_occ for BakeScatter to merge: modifying occupancy would pin BakeSettlementLayout (minutes).

const STAGE := 3
const SCATTER_KEY := "src/map-scatter.json"
const OCC_KEY := "sunken_occ"
const PLACE_KEY := "sunken_place"
const OVERRIDE_KEY := "water_override"
const SHALLOWS: Array = [["Deep sea", "Shallows"], ["Sea", "Shallows"], ["Icy deep sea", "Icy shallows"],
	["Icy sea", "Icy shallows"], ["Murky deep sea", "Murky shallows"], ["Murky sea", "Murky shallows"],
	["Violet deep sea", "Violet shallows"], ["Violet sea", "Violet shallows"]]


func _init() -> void:
	step_name = &"BakeSunken"
	stage = STAGE
	inputs = PackedStringArray([SCATTER_KEY, "scatter_rules", BakeCellColor.WATER_KEY, BakePalette.LAND_KEY,
		BakePalette.WATER_KEY, "block_level", "river_mask", "region_id", "regions"])
	optional = PackedStringArray(["occupancy"])
	outputs = PackedStringArray([PLACE_KEY, OCC_KEY, OVERRIDE_KEY])


func run(ctx: MapBakeContext) -> bool:
	var d2: Variant = ctx.get_value(SCATTER_KEY)
	var rules: Variant = ctx.get_value("scatter_rules")
	var land: Variant = ctx.get_value(BakePalette.LAND_KEY)
	var water: Variant = ctx.get_value(BakePalette.WATER_KEY)
	var region: Variant = ctx.get_value("regions")
	var water_img: Image = ctx.get_image(BakeCellColor.WATER_KEY)
	var levels: Image = ctx.get_image("block_level")
	var region_img: Image = ctx.get_image("region_id")
	if not (d2 is Dictionary) or not (rules is Dictionary) or not (land is Dictionary) or not (water is Dictionary) \
			or not (region is Dictionary):
		return ctx.fail("BakeSunken: scatter json, scatter_rules, palette or regions missing")
	if water_img == null or levels == null or region_img == null:
		return ctx.fail("BakeSunken: water colour, block_level or region_id image missing")
	if water_img.get_size() != levels.get_size() * 2 or region_img.get_size() != levels.get_size():
		return ctx.fail("BakeSunken: water colour is not twice block_level or region_id is not block size")
	var sk: Dictionary = (d2 as Dictionary).get("SUNKEN", {})
	var placed: MapPlacementSet = MapPlacementSet.new()
	var grid: ScatterGrid = ScatterGrid.new()
	grid.setup(levels, ctx.get_image("river_mask"), null, ctx.get_image("occupancy"), null, rules, placed)
	var codes: PackedByteArray = BakeScatter.codes(water_img, BakePalette.pack(land, water)["table"], true)
	var rid: int = region_id(region, String(sk.get("region", "")))
	var ids: PackedByteArray = region_img.get_data()
	var in_reg: Callable = func(x: int, z: int) -> bool:
		return ids[clampi(z >> 1, 0, grid.rh - 1) * grid.rw + clampi(x >> 1, 0, grid.rw - 1)] == rid
	var res: Dictionary = sink_ruins(sk, grid, in_reg if rid > 0 else Callable(), codes, shallows_map(water))
	ctx.put_value(PLACE_KEY, placed)
	if ResourceSaver.save(placed, ctx.path_of(PLACE_KEY)) != OK:
		return ctx.fail("BakeSunken: cannot save " + PLACE_KEY)
	_save(ctx, OCC_KEY, Image.create_from_data(grid.rw, grid.rh, false, Image.FORMAT_R8, res["occ"]))
	_save(ctx, OVERRIDE_KEY, Image.create_from_data(grid.w, grid.h, false, Image.FORMAT_R8, res["override"]))
	ctx.log("sunken %d ruins, %d ring cells" % [res["ruins"], res["ring"]])
	return not ctx.failed


#Large mostly-empty R8 images go out compressed instead of as a raw 16 MB .res.
static func _save(ctx: MapBakeContext, key: String, img: Image) -> void:
	ctx.put_value(key, img)
	var path: String = ctx.path_of(key)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if ResourceSaver.save(img, path, ResourceSaver.FLAG_COMPRESS) != OK:
		ctx.fail("BakeSunken: cannot save " + path)


static func kit_ids(d2: Variant) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var sk: Variant = (d2 as Dictionary).get("SUNKEN", {}) if d2 is Dictionary else {}
	for row: Variant in (sk as Dictionary).get("k", []):
		out.append(String((row as Array)[0]))
	return out


#region_id byte of a name in the BakeRegionIds table (list position + 1); 0 when absent.
static func region_id(regions: Dictionary, rname: String) -> int:
	for r: Dictionary in regions.get("regions", []):
		if String(r.get("name", "")) == rname:
			return int(r["index"]) + 1
	return 0


#Water class id to its shallows class id (MC:876).
static func shallows_map(water: Dictionary) -> Dictionary:
	var ids: Dictionary = {}
	for c: Dictionary in water.get("classes", []):
		ids[String(c["name"])] = int(c["id"])
	var out: Dictionary = {}
	for pair: Array in SHALLOWS:
		if ids.has(pair[0]) and ids.has(pair[1]):
			out[ids[pair[0]]] = ids[pair[1]]
	return out


#MC:877-888 on a set-up grid; codes are full-res water codes (class * 4 + tone, 255 none) and are repainted in place.
#Returns ruins, ring, occ (R8 block bytes, 3 on ruin cells), override (full-res bytes) and sinks (in TERRACE units).
static func sink_ruins(sk: Dictionary, grid: ScatterGrid, in_reg: Callable, codes: PackedByteArray,
		shmap: Dictionary) -> Dictionary:
	var occ: PackedByteArray = PackedByteArray()
	occ.resize(grid.rw * grid.rh)
	var ov: PackedByteArray = PackedByteArray()
	ov.resize(grid.w * grid.h)
	ov.fill(255)
	var out: Dictionary = {"ruins": 0, "ring": 0, "occ": occ, "override": ov, "sinks": []}
	var kits: Array = sk.get("k", [])
	if not in_reg.is_valid() or kits.is_empty():
		return out
	var tot: float = 0.0
	for row: Array in kits:
		tot += float(row[1])
	var step: int = int(sk.get("step", 11))
	var dens: float = float(sk.get("d", 0.0))
	var s0: float = float(sk["sink"][0])
	var s1: float = float(sk["sink"][1])
	var r: float = float(sk.get("pad", 2)) + 1.5
	for z: int in range(4, grid.h - 4, step):
		for x: int in range(4, grid.w - 4, step):
			var jx: int = x + floori(MapRng.hh(x, z + 3) * step * 0.6)
			var jz: int = z + floori(MapRng.hh(x + 3, z) * step * 0.6)
			if jx >= grid.w or jz >= grid.h or not bool(in_reg.call(jx, jz)) or MapRng.hh(jx * 3, jz * 7) > dens:
				continue
			var v: float = MapRng.hh(jx + 11, jz + 13) * tot
			var id: String = String(kits[0][0])
			for row: Array in kits:
				v -= float(row[1])
				if v <= 0.0:
					id = String(row[0])
					break
			var k: Dictionary = grid.kit_of(StringName(id))
			if k.is_empty():
				continue
			var fw: float = float(k["W"]) * ScatterGrid.K
			var fd: float = float(k["D"]) * ScatterGrid.K
			var x0: float = jx - fw / 2.0
			var z0: float = jz - fd / 2.0
			var cells: PackedInt32Array = PackedInt32Array()
			var ok: bool = true
			for zz: int in range(floori(z0 / 2.0), ceili((z0 + fd) / 2.0)):
				for xx: int in range(floori(x0 / 2.0), ceili((x0 + fw) / 2.0)):
					var j: int = zz * grid.rw + xx
					if xx < 0 or zz < 0 or xx >= grid.rw or zz >= grid.rh or grid.lvl[j] != MapConst.LEVEL_SEA \
							or grid.river[j] != 0 or grid.occ[j] != 0:
						ok = false
						break
					cells.append(j)
				if not ok:
					break
			if not ok:
				continue
			for j: int in cells:
				grid.occ[j] = 3
				occ[j] = 3
			out["ring"] = int(out["ring"]) + _ring(grid, codes, ov, shmap, r, Rect2(x0, z0, fw, fd))
			var sink: float = s0 + MapRng.hh(jx + 5, jz + 9) * (s1 - s0)
			var pose: int = floori(MapRng.hh(jx, jz + 21) * PixelKitRuins.POSES)
			var pid: StringName = StringName("%s%s%d" % [id, PixelKitRuins.POSE_SEP, pose])
			grid.place(pid, jx, MapConst.WATER_H - sink * MapConst.TERRACE, z0 + fd, -1)
			(out["sinks"] as Array).append(sink)
			out["ruins"] = int(out["ruins"]) + 1
	return out


#MC:883-885 rounded halo with a noisy dithered edge; each pixel keeps its tone. Returns repainted pixels.
static func _ring(grid: ScatterGrid, codes: PackedByteArray, ov: PackedByteArray, shmap: Dictionary, r: float,
		fp: Rect2) -> int:
	var n: int = 0
	var x1: float = fp.position.x + fp.size.x
	var z1: float = fp.position.y + fp.size.y
	for zz: int in range(floori(fp.position.y - r), ceili(z1 + r) + 1):
		for xx: int in range(floori(fp.position.x - r), ceili(x1 + r) + 1):
			if xx < 0 or zz < 0 or xx >= grid.w or zz >= grid.h:
				continue
			var pi: int = zz * grid.w + xx
			var cd: int = codes[pi]
			if cd == 255 or not shmap.has(cd >> 2):
				continue
			var dx: float = maxf(maxf(fp.position.x - xx, 0.0), xx - x1)
			var dz: float = maxf(maxf(fp.position.y - zz, 0.0), zz - z1)
			var dd: float = sqrt(dx * dx + dz * dz) + (MapRng.hh(xx * 5, zz * 3) - 0.5) * 1.6
			if dd > r or (dd > r - 1.5 and MapRng.hh(xx + 17, zz + 29) < (dd - (r - 1.5)) / 1.5):
				continue
			codes[pi] = (int(shmap[cd >> 2]) << 2) | (cd & 3)
			ov[pi] = codes[pi]
			n += 1
	return n
