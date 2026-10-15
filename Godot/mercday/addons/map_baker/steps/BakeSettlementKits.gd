@tool
class_name BakeSettlementKits extends MapBakeStep

#Town, standalone station and fort placements (yaw 0, scale 1, D35, D36) and settlements.json from settle_layout.
#y is the settle_level (else block_level) level at (x, z - 1), docks the plot ground (plot_ground), an exact (nf) landmark
#its structure_footprints level (the MC:559 35% footprint quantile; its cells are never flattened).
#Temples and landmarks place their t_* and lm_* kits as forts (an exact landmark kit is built at 2x). The mound is not placed.
#Temples, landmarks and standalone stations get their own rows after the sites (MC:616-620), up to MAX_ROWS.

const STAGE := 4
const RW: int = SettlementGrid.RW
const RH: int = SettlementGrid.RH
const FORT_KINDS: PackedStringArray = ["castle", "bridge", "temple", "landmark"]
const KIND_SETTLEMENT: int = MapGroupState.Kind.SETTLEMENT
const POI_KINDS: PackedStringArray = ["temple", "landmark"]
const MAX_ROWS := 255

func _init() -> void:
	step_name = &"BakeSettlementKits"
	stage = STAGE
	inputs = PackedStringArray(["settle_layout", "fort_layout", "structure_footprints", "settle_level", "block_level",
		"block_nation", "kits/*"])
	outputs = PackedStringArray(["place_settlement", "place_fort", "settlements"])

func run(ctx: MapBakeContext) -> bool:
	var lay: Variant = ctx.get_value("settle_layout")
	var fl: Variant = ctx.get_value("fort_layout")
	var sf: Variant = ctx.get_value("structure_footprints")
	var block: Image = ctx.get_image("block_level")
	var nat_img: Image = ctx.get_image("block_nation")
	if not (lay is Dictionary) or not (fl is Dictionary) or not (sf is Dictionary) or block == null or nat_img == null:
		return ctx.fail("BakeSettlementKits: settle_layout, fort_layout, structure_footprints, block_level or block_nation missing")
	var lv: PackedByteArray = MapData.merge_levels(SettlementGrid.bytes_of(block),
		SettlementGrid.bytes_of(ctx.get_image("settle_level")))
	var known: Dictionary = {}
	var town: MapPlacementSet = MapPlacementSet.new()
	var rows: Array[Dictionary] = []
	var sites: Array = (lay as Dictionary).get("sites", [])
	for i: int in sites.size():
		var s: Dictionary = sites[i]
		var own: int = int(s.get("owner", i + 1))
		var style: StringName = StringName(String(s.get("style", "buern")))
		var blds: Array = s.get("buildings", [])
		for b: Variant in blds:
			_place(ctx, town, b, style, lv, tag_of(int(s.get("nation", 0)), own), known)
		rows.append(_row(i, own, s, blds))
	var sites_n: int = rows.size()
	var fort_own: Dictionary = {}
	for e: Variant in (fl as Dictionary).get("elements", []):
		if POI_KINDS.has(String((e as Dictionary).get("kind", ""))) and rows.size() < MAX_ROWS:
			rows.append(_poi_row(rows.size(), e))
			fort_own[String(rows.back()["id"])] = int(rows.back()["owner"])
	var poi_n: int = rows.size() - sites_n
	var nat: PackedByteArray = SettlementGrid.bytes_of(nat_img)
	for b: Variant in (lay as Dictionary).get("stations", []):
		var t: Vector4i = tag_of(0, 0)
		if rows.size() < MAX_ROWS:
			rows.append(_station_row(rows.size(), b, nat))
			t = tag_of(int(rows.back()["nation"]), int(rows.back()["owner"]))
		_place(ctx, town, b, &"buern", lv, t, known)
	var fort_rows: Array[Dictionary] = []
	for f: Variant in (lay as Dictionary).get("forts", []):
		fort_own[String(f["id"])] = int(f["owner"])
		fort_rows.append({"id": String(f["id"]), "owner": int(f["owner"])})
	var fp_level: Dictionary = {}
	for r: Variant in (sf as Dictionary).get("rows", []):
		fp_level[String(r["id"])] = int(r["level"])
	var forts: MapPlacementSet = MapPlacementSet.new()
	for e: Variant in (fl as Dictionary).get("elements", []):
		var el: Dictionary = e
		if FORT_KINDS.has(String(el.get("kind", ""))) and not String(el.get("kit", "")).is_empty():
			var own: int = int(fort_own.get(String(el["id"]), 0))
			var at: int = -1
			if bool(el.get("nf", false)) and el["kind"] == "landmark":
				if not fp_level.has(String(el["id"])):
					return ctx.fail("BakeSettlementKits: exact landmark %s has no structure_footprints level" % el["id"])
				at = int(fp_level[String(el["id"])])
			_place(ctx, forts, {"kit": el["kit"], "x": el["x"], "z": el["z"], "dir": "", "variant": 0}, &"", lv,
				tag_of(int(el.get("nation", 0)), own), known, at)
	var missing: PackedStringArray = PackedStringArray()
	for id: String in known:
		if not known[id]:
			missing.append(id)
	if not missing.is_empty():
		missing.sort()
		return ctx.fail("BakeSettlementKits: %d models missing in kits/: %s" % [missing.size(),
			", ".join(missing.slice(0, 12))])
	if ctx.failed:
		return false
	town.sort_by_chunk()
	forts.sort_by_chunk()
	ctx.put_resource("place_settlement", town)
	ctx.put_resource("place_fort", forts)
	ctx.put_json("settlements", {"version": 1, "settlements": rows, "forts": fort_rows})
	ctx.log("BakeSettlementKits: settlements %d (sites %d temples+landmarks %d stations %d) placements %d forts %d models %d"
		% [rows.size(), sites_n, poi_n, rows.size() - sites_n - poi_n, town.count(), forts.count(), known.size()])
	return not ctx.failed

#Kit, "@" style copy (buern family in vaernebo or rossade; docks in every non-buern palette), oriented suffix, variant.
static func model_id(kit: String, style: StringName, variant: int, dir: String) -> StringName:
	return _model(kit, style, variant, dir, 0)

#A dock on a plot level >= DOCK_LEVEL_MIN picks its "_l<level>" copy (D35, ME:1171).
static func _model(kit: String, style: StringName, variant: int, dir: String, level: int) -> StringName:
	var st: String = String(style)
	var id: String = kit
	if kit == "walled_core":
		id = kit + "_" + (st if not st.is_empty() else "buern")
	elif not dir.is_empty():
		id = kit + "_" + dir
	var dock: bool = PixelKitCivic.DOCKS.has(kit)
	if dock and level >= PixelKitCivic.DOCK_LEVEL_MIN:
		id += "_l%d" % level
	if (PixelKitBuern.IDS.has(kit) and PixelKitBuern.COPIES.has(st)) \
			or (dock and st != "buern" and PixelKitBuildingHelpers.PALS.has(st)):
		id += "@" + st
	if PixelKitBuilder.variant_count(StringName(id)) > 0:
		id += "#%d" % variant
	return StringName(id)

#Dock plot ground: lowest merged level >= LEVEL_SHORE over the plot rect, else LEVEL_WATER.
static func plot_ground(lv: PackedByteArray, b: Dictionary) -> int:
	var x: float = float(b["x"])
	var z: float = float(b["z"])
	var px: float = float(b.get("px", int(b["w"]) >> 1))
	var r: Rect2i = BakeSettlementFlatten._cells(x - px, z - float(b.get("pb", b["d"])), x + px, z)
	var lo: int = 256
	for cz: int in range(r.position.y, r.end.y):
		for cx: int in range(r.position.x, r.end.x):
			var v: int = lv[cz * RW + cx]
			if v >= MapConst.LEVEL_SHORE and v < lo:
				lo = v
	return lo if lo < 256 else MapConst.LEVEL_WATER

#A dock plot above DOCK_LEVEL_MAX has no "_l<level>" kit copy; the bake stops on it instead of missing a mesh.
static func dock_level_error(x: int, z: int, level: int) -> String:
	if level <= PixelKitCivic.DOCK_LEVEL_MAX:
		return ""
	return "BakeSettlementKits: dock plot at (%d, %d) level %d above DOCK_LEVEL_MAX %d" % [x, z, level,
		PixelKitCivic.DOCK_LEVEL_MAX]

static func tag_of(nation: int, own: int) -> Vector4i:
	return Vector4i(nation, KIND_SETTLEMENT, own, 0) if own > 0 else Vector4i(nation, 0, 0, 0)

static func _place(ctx: MapBakeContext, ps: MapPlacementSet, b: Dictionary, style: StringName, lv: PackedByteArray,
		t: Vector4i, known: Dictionary, at: int = -1) -> void:
	var x: int = int(b["x"])
	var z: int = int(b["z"])
	var kit: String = String(b["kit"])
	var level: int = at if at >= 0 else lv[(clampi(z - 1, 0, RH * 2 - 1) >> 1) * RW + (clampi(x, 0, RW * 2 - 1) >> 1)]
	if PixelKitCivic.DOCKS.has(kit):
		level = plot_ground(lv, b)
		var err: String = dock_level_error(x, z, level)
		if not err.is_empty():
			ctx.fail(err)
			return
	var id: String = String(_model(kit, style, int(b.get("variant", 0)), String(b.get("dir", "")), level))
	if not known.has(id):
		known[id] = ctx.has("kits/%s.res" % id)
	if known[id]:
		ps.add(StringName(id), Vector3(x, MapSpace.level_to_y(level), z), 0.0, 1.0, t)

#Section 2 settlements.json row; rect spans the building footprints (the site point when it has none).
static func _row(i: int, own: int, s: Dictionary, blds: Array) -> Dictionary:
	var rect: Array[int] = [int(s["x"]), int(s["z"]), int(s["x"]), int(s["z"])]
	if not blds.is_empty():
		rect = [1 << 30, 1 << 30, -(1 << 30), -(1 << 30)]
	for b: Variant in blds:
		var x: int = int(b["x"])
		var z: int = int(b["z"])
		var hw: int = int(b["w"]) >> 1
		rect = [mini(rect[0], x - hw), mini(rect[1], z - int(b["d"])), maxi(rect[2], x + hw), maxi(rect[3], z)]
	return {"index": i, "owner": own, "id": String(s["id"]), "name": String(s["name"]), "kind": String(s["kind"]),
		"nation": int(s["nation"]), "style": String(s["style"]), "x": int(s["x"]), "z": int(s["z"]),
		"label_x": int(s.get("label_x", s["x"])), "label_z": int(s.get("label_z", s["z"])), "buildings": blds.size(),
		"ruin": bool(s.get("ruin", false)), "rect": rect}

#Temple or landmark row; rect is the fort_layout keep cells in px (MC:618 fpOf).
static func _poi_row(i: int, e: Dictionary) -> Dictionary:
	var k: Array = e.get("keep", [])
	var x: int = int(e["x"])
	var z: int = int(e["z"])
	var hw: int = int(e["w"]) >> 1
	var rect: Array[int] = [x - hw, z - int(e["d"]), x + hw, z]
	if k.size() == 4:
		rect = [int(k[0]) * 2, int(k[1]) * 2, int(k[2]) * 2 + 2, int(k[3]) * 2 + 2]
	return {"index": i, "owner": i + 1, "id": String(e["id"]), "name": String(e["name"]), "kind": String(e["kind"]),
		"nation": int(e.get("nation", 0)), "style": "", "x": x, "z": z, "label_x": x, "label_z": z, "buildings": 0,
		"ruin": false, "rect": rect}

#Standalone station row; name is the label name rebuilt from the "stn_" id, nation is block_nation at (x, z - 1).
static func _station_row(i: int, b: Dictionary, nat: PackedByteArray) -> Dictionary:
	var x: int = int(b["x"])
	var z: int = int(b["z"])
	var px: int = int(b.get("px", int(b["w"]) >> 1))
	var j: int = (clampi(z - 1, 0, RH * 2 - 1) >> 1) * RW + (clampi(x, 0, RW * 2 - 1) >> 1)
	var id: String = String(b["id"])
	return {"index": i, "owner": i + 1, "id": id, "name": id.trim_prefix("stn_").replace("_", " "), "kind": "station",
		"nation": nat[j] & MapData.NATION_MASK, "style": "", "x": x, "z": z, "label_x": x, "label_z": z, "buildings": 1,
		"ruin": false, "rect": [x - px, z - int(b.get("pb", b["d"])), x + px, z]}
