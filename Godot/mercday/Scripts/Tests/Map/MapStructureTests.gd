class_name MapStructureTests extends RefCounted
#Wall and palisade bake outputs on the baked data plus unit cases; reads Baked/ and Art/Map/Source only.
#Run: godot --headless --path . -- --map-structure-tests

const KEYS: Array[String] = ["wall_runs", "wall_placements", "wall_tower_placements", "fire_sources_walls", "wall_occ",
	"wall_meshes", "palisade_placements", "palisade_occ", "palisade_meshes", "props/structures/index", "wall_gates"]
const MW_KEY: String = "src/map-walls.json"
const NAT_KEY: String = "src/map-nations.json"


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var d: Dictionary = {"ctx": MapTestFixtures.MemoryCtx.new()}
	need(res, d, KEYS)
	_docs(d)
	TestFixtures.check(res, "source map-walls.json and map-nations.json load", d["mw"] is Dictionary and d["nations"] != null,
		MW_KEY + ", " + NAT_KEY)
	MapStructureCases.run_all(res, d)
	MapStructureLayerCases.run_all(res, d)
	return TestFixtures.summarize(res, "MAP STRUCTURE")


#One require_baked row per key per run; true when every key is present.
static func need(res: Dictionary, d: Dictionary, keys: Array) -> bool:
	var ok: bool = true
	for key: String in keys:
		var hk: String = "have:" + key
		if not d.has(hk):
			d[hk] = MapTestFixtures.require_baked(res, key)
		ok = bool(d[hk]) and ok
	return ok


#Raw bytes of a baked image, cached in d; empty when the image is absent.
static func bytes(d: Dictionary, key: String) -> PackedByteArray:
	var ck: String = "img:" + key
	if not d.has(ck):
		var img: Image = (d["ctx"] as MapBakeContext).get_image(key)
		d[ck] = SettlementGrid.bytes_of(img) if img != null else PackedByteArray()
	return d[ck]


#Ascending indices of the non-zero cells of a baked R8 image, cached in d.
static func nonzero(d: Dictionary, key: String) -> PackedInt32Array:
	var ck: String = "nz:" + key
	if not d.has(ck):
		var src: PackedByteArray = bytes(d, key)
		var out: PackedInt32Array = PackedInt32Array()
		for j: int in src.size():
			if src[j] != 0:
				out.append(j)
		d[ck] = out
	return d[ck]


static func _docs(d: Dictionary) -> void:
	var ctx: MapBakeContext = d["ctx"]
	d["mw"] = ctx.get_value(MW_KEY)
	d["nations"] = ctx.get_value(NAT_KEY)
	d["runs"] = _list(ctx.get_value("wall_runs"), "walls")
	d["pieces"] = _list(ctx.get_value("wall_placements"), "pieces")
	d["towers"] = _list(ctx.get_value("wall_tower_placements"), "pieces")
	d["pcount"] = _count(ctx.get_value("wall_placements"))
	d["tcount"] = _count(ctx.get_value("wall_tower_placements"))
	d["wall_meshes"] = _list(ctx.get_value("wall_meshes"), "meshes")
	d["pal"] = _list(ctx.get_value("palisade_placements"), "walls")
	d["pal_meshes"] = _list(ctx.get_value("palisade_meshes"), "meshes")
	var fires: Variant = ctx.get_value("fire_sources_walls")
	d["fires_ok"] = fires is Array
	d["fires"] = (fires as Array) if fires is Array else []
	d["wall_occ"] = bytes(d, "wall_occ")
	d["pal_occ"] = bytes(d, "palisade_occ")


static func _list(doc: Variant, key: String) -> Array:
	var v: Variant = (doc as Dictionary).get(key, []) if doc is Dictionary else []
	return (v as Array) if v is Array else []


static func _count(doc: Variant) -> int:
	return int((doc as Dictionary).get("count", -1)) if doc is Dictionary else -1
