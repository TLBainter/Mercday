@tool
class_name BakeLabels extends MapBakeStep

#The 244 map label records in D44 order: 11 nations, the regions.json regions, then the label points in file order.
#Point anchors follow D50: temples, landmarks and stations move to their placed footprint, towns to the quantile midpoint.

const STAGE := 4
const LP_KEY := "src/map-label-points.json"
const RJ_KEY := "src/map-region.json"
const PLACEHOLDER := "Placeholder text."
const IYAAD_ANCHOR := Vector2i(2976, 1191)
const TYPE_OVERRIDES: Dictionary = {"mt_zakiya": "dormant volcano"}
const SNAP_PX := 48.0
const EXACT_KITS: Array[String] = ["lm_cave", "lm_cave_snow"]
const TIER_OF: Dictionary = {"capital": MapLabelSet.Tier.CAPITAL, "city": MapLabelSet.Tier.CITY,
	"poi": MapLabelSet.Tier.POI, "water": MapLabelSet.Tier.WATER}

var _lvl: PackedByteArray = PackedByteArray()
var _over: PackedByteArray = PackedByteArray()
var _nat: PackedByteArray = PackedByteArray()
var _rw: int = 0
var _rh: int = 0

func _init() -> void:
	step_name = &"BakeLabels"
	stage = STAGE
	inputs = PackedStringArray([LP_KEY, RJ_KEY, "regions", "settlements", "settle_layout", "structure_footprints",
		"block_level", "block_nation"])
	optional = PackedStringArray(["settle_level"])
	outputs = PackedStringArray(["labels"])

func run(ctx: MapBakeContext) -> bool:
	var js: Array = [LP_KEY, "regions", "settlements", "settle_layout", "structure_footprints"].map(ctx.get_value)
	var lvl_img: Image = ctx.get_image("block_level")
	var nat_img: Image = ctx.get_image("block_nation")
	if not js.all(func(v: Variant) -> bool: return v is Dictionary) or lvl_img == null or nat_img == null \
			or lvl_img.get_size() != nat_img.get_size():
		return ctx.fail("BakeLabels: label points, regions, settlement outputs or block images missing")
	_rw = lvl_img.get_width()
	_rh = lvl_img.get_height()
	_lvl = lvl_img.get_data()
	_nat = nat_img.get_data()
	var over_img: Image = ctx.get_image("settle_level") if ctx.has("settle_level") else null
	_over = over_img.get_data() if over_img != null and over_img.get_size() == lvl_img.get_size() else PackedByteArray()
	var out: MapLabelSet = MapLabelSet.new()
	_add_nations(out)
	var region_ix: Dictionary = {}
	for r_v: Variant in (js[1] as Dictionary).get("regions", []):
		var r: Dictionary = r_v
		var key: String = String(r["key"])
		var at: Vector2i = IYAAD_ANCHOR if key == "iyaads_pass" else Vector2i(int(r["x"]), int(r["z"]))
		region_ix[String(r["name"])] = int(r["index"])
		_add(out, "region_" + key, String(r["name"]), "", MapLabelSet.Tier.REGION, at, -1, int(r["nation"]),
			int(r["index"]), String(TYPE_OVERRIDES.get(key, r["category"])), String(r["category"]))
	_add_points(out, (js[0] as Dictionary).get("points", []), js[2], js[3], js[4], region_ix)
	var seen: Dictionary = {}
	for k: String in out.keys:
		seen[k] = true
	if seen.size() != out.count():
		return ctx.fail("BakeLabels: duplicate label keys")
	var n: Array = range(MapLabelSet.Tier.size()).map(func(t: int) -> int: return out.of_tier(t).size())
	ctx.put_resource("labels.tres", out)
	ctx.put_value("labels", out)
	ctx.log("labels %d nation %d region %d capital %d city %d poi %d water %d" % [out.count(), n[0], n[1], n[2], n[3],
		n[4], n[5]])
	return not ctx.failed

#[lead through the first " of ", title rest] or ["", name].
static func split_lead(name: String) -> PackedStringArray:
	var k: int = name.find(" of ")
	if k < 0:
		return PackedStringArray(["", name])
	return PackedStringArray([name.substr(0, k + 3), name.substr(k + 4)])

#Midpoint of the 5% and 95% quantiles (MC:587-591); 0 for an empty list.
static func quantile_mid(xs: PackedFloat32Array) -> float:
	if xs.is_empty():
		return 0.0
	var s: PackedFloat32Array = xs.duplicate()
	s.sort()
	var n: int = s.size()
	return (s[mini(n - 1, floori(n * 0.05))] + s[mini(n - 1, floori(n * 0.95))]) / 2.0

#Nation anchor: the nation block nearest the centroid of its blocks, as the block centre in image px.
func _add_nations(out: MapLabelSet) -> void:
	var sums: PackedFloat64Array = []
	sums.resize((MapNations.COUNT + 1) * 3)
	for j: int in _nat.size():
		var id: int = _nat[j] & MapData.NATION_MASK
		if id > 0 and id <= MapNations.COUNT:
			sums[id * 3] += j % _rw
			sums[id * 3 + 1] += floori(float(j) / _rw)
			sums[id * 3 + 2] += 1.0
	var best: PackedInt32Array = []
	best.resize(MapNations.COUNT + 1)
	var best_d: PackedFloat64Array = []
	best_d.resize(MapNations.COUNT + 1)
	best_d.fill(INF)
	for j: int in _nat.size():
		var id: int = _nat[j] & MapData.NATION_MASK
		if id > 0 and id <= MapNations.COUNT:
			var c: float = maxf(sums[id * 3 + 2], 1.0)
			var d: float = Vector2(j % _rw - sums[id * 3] / c, floori(float(j) / _rw) - sums[id * 3 + 1] / c).length_squared()
			if d < best_d[id]:
				best_d[id] = d
				best[id] = j
	for id: int in range(1, MapNations.COUNT + 1):
		var parts: PackedStringArray = split_lead(MapNations.name_of(id))
		var at: Vector2i = Vector2i((best[id] % _rw) * 2 + 1, floori(float(best[id]) / _rw) * 2 + 1)
		_add(out, "nation_" + MapNations.short_name_of(id).to_lower(), parts[1], parts[0], MapLabelSet.Tier.NATION, at,
			MapGroupState.Kind.NATION << 8 | id, id, -1, "nation", "nation")

func _add_points(out: MapLabelSet, pts: Array, sj: Dictionary, sl: Dictionary, fp: Dictionary, rix: Dictionary) -> void:
	var set_ix: Dictionary = {}
	var standalone: Dictionary = {}
	for b_v: Variant in sl.get("stations", []):
		standalone[String((b_v as Dictionary)["id"])] = b_v
	for s_v: Variant in sj.get("settlements", []):
		set_ix[String((s_v as Dictionary)["id"])] = s_v
	var mains: Dictionary = {}
	for site_v: Variant in sl.get("sites", []):
		var site: Dictionary = site_v
		if String(site.get("parent", "")).is_empty():
			mains[String(site["name"])] = site
	for p_v: Variant in pts:
		var p: Dictionary = p_v
		var kind: String = String(p["type"])
		var name: String = String(p["name"])
		var at: Vector2i = Vector2i(int(p["x"]), int(p["y"]))
		var group: int = -1
		var nation: int = -1
		var typ: String = "volcano" if p.get("volcano", false) else kind
		var cat: String = String(p.get("sub", typ))
		if kind == "water":
			typ = String(p.get("sub", "lake"))
			nation = 0
		if kind == "capital" or kind == "city":
			var site: Dictionary = mains.get(name, {})
			var rec: Dictionary = set_ix.get(String(site.get("id", "")), {})
			if not rec.is_empty():
				group = MapGroupState.Kind.SETTLEMENT << 8 | int(rec["index"])
				nation = int(rec["nation"])
				at = _recentre(site, at)
		elif kind == "poi":
			var stn: bool = name.ends_with(" Station") or name.ends_with(" Junction")
			var hit: Dictionary = standalone.get("stn_" + name.replace(" ", "_"), {}) if stn else {}
			if stn:
				typ = "station"
			elif typ != "volcano":
				hit = _nearest(fp.get("rows", []), at, "castle")
			if not hit.is_empty():
				if not stn:
					typ = String(hit["kind"])
				var own: Dictionary = set_ix.get(String(hit.get("id", "")), {})
				if String(own.get("name", "")) == name:
					group = MapGroupState.Kind.SETTLEMENT << 8 | int(own["index"])
					nation = int(own["nation"])
				if not name.containsn("junction"):
					at = _pin(hit, not stn and EXACT_KITS.has(String(hit.get("kit", ""))))
		if nation < 0:
			nation = _nat[_cell(at)] & MapData.NATION_MASK
		_add(out, kind + "_" + name.to_lower().replace(" ", "_"), name, "", TIER_OF[kind], at, group, nation,
			int(rix.get(String(p.get("region", "")), -1)), typ, cat)

#MC:587-591 on the main site's non-station buildings (centre z = z - pb / 2); authored anchor under 3 elements.
static func _recentre(site: Dictionary, at: Vector2i) -> Vector2i:
	var xs: PackedFloat32Array = []
	var zs: PackedFloat32Array = []
	for b: Dictionary in site.get("buildings", []):
		if b.get("gen", "") != "station":
			xs.append(float(b["x"]))
			zs.append(float(b["z"]) - float(b["pb"]) / 2.0)
	if xs.size() < MapConst.SETTLE_LABEL_MIN_ELEMENTS:
		return at
	return Vector2i(int(MapRng.jround(quantile_mid(xs))), int(MapRng.jround(quantile_mid(zs))))

#MC:553, 561, 585: pin sits 0.4 of the footprint depth north of the south edge z (0.15 for an exact landmark).
static func _pin(hit: Dictionary, exact: bool) -> Vector2i:
	var depth: float = float(hit.get("pb", hit.get("d", 0)))
	var z: float = float(hit["z"]) - depth * (0.15 if exact else 0.4)
	return Vector2i(int(MapRng.jround(float(hit["x"]))), int(MapRng.jround(z)))

#Nearest row within SNAP_PX of the anchor, skipping rows of kind skip; empty when none.
static func _nearest(rows: Array, at: Vector2i, skip: String) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = SNAP_PX * SNAP_PX
	for r: Dictionary in rows:
		var d: float = Vector2(float(r["x"]) - at.x, float(r["z"]) - at.y).length_squared()
		if r.get("kind", "") != skip and d <= best_d:
			best = r
			best_d = d
	return best

func _cell(at: Vector2i) -> int:
	return clampi(at.y >> 1, 0, _rh - 1) * _rw + clampi(at.x >> 1, 0, _rw - 1)

#Merged level code at the anchor; sea bed reads as the water surface and water-tier labels sit on level 1.
func _add(out: MapLabelSet, key: String, text: String, lead: String, tier: int, at: Vector2i, group: int,
		nation: int, region: int, typ: String, cat: String) -> void:
	var j: int = _cell(at)
	var lv: int = _over[j] - 1 if not _over.is_empty() and _over[j] > 0 else _lvl[j]
	if tier == MapLabelSet.Tier.WATER or lv == MapConst.LEVEL_SEA:
		lv = MapConst.LEVEL_WATER
	out.keys.append(key)
	out.texts.append(text)
	out.leads.append(lead)
	out.tiers.append(tier)
	out.pos.append(Vector3(at.x, lv, at.y))
	out.groups.append(group)
	out.nations.append(clampi(nation, 0, 255))
	out.regions.append(region)
	out.types.append(typ)
	out.categories.append(cat)
	out.bodies.append(PLACEHOLDER)
