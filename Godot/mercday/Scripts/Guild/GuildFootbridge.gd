class_name GuildFootbridge
extends RefCounted

#Footbridges where a hall path crosses a narrow river or pond: the span record in PixelKitBridges form, and the meshes
#merged per chunk like the baked road bridges.

const MODEL_PREFIX: String = "ub_fb"
const NO_TAG_NATION: int = 0


#Span record from bank point a to bank point b (image px) with the deck at level code deck, over level bytes of
#width w; PixelKitBridges.build and BridgeFit.torch_pos read it.
static func record(id: String, a: Vector2, b: Vector2, deck: int, level: PackedByteArray, w: int, h: int) -> Dictionary:
	var len_px: float = a.distance_to(b)
	var n: int = maxi(2, roundi(len_px) + 1)
	var u: Vector2 = (b - a) / maxf(len_px, 1e-6)
	var wk: int = deck + MapConst.LEVEL_TERRACE_OFFSET
	var pts: Array = []
	var gc: Array = []
	var on_b: Array[bool] = []
	for i: int in n:
		var p: Vector2 = a.lerp(b, float(i) / float(n - 1))
		pts.append_array([p.x, p.y])
		var j: int = BridgeFit.cell(p.x, p.y, w, h)
		gc.append(-1 if j < 0 else int(level[j]) & 127)
		on_b.append(float(wk) - BridgeFit.ground_t(int(gc[i])) >= 0.8)
	var s: int = on_b.find(true) if on_b.has(true) else n
	var e: int = n - 1
	while e > s and not on_b[e]:
		e -= 1
	var mid: Vector2 = (a + b) * 0.5
	return {"id": id, "a": [a.x, a.y], "b": [b.x, b.y], "ux": u.x, "uz": u.y, "cx": mid.x, "cz": mid.y,
		"yaw": atan2(-u.y, u.x), "len": len_px, "n": n, "e1": n >> 1, "e2": n - 1 - (n >> 1), "arch": [s, e], "gc": gc,
		"walk_level": deck, "hump_max": minf(0.12 * float(n - 1), 6.0), "pts": pts, "no_fire": true,
		"deck_y": MapSpace.level_to_y(deck) + 0.6}


#Span records of every built path link, in link order.
static func records(links: Array) -> Array:
	var out: Array = []
	for lk: Variant in links:
		out.append_array((lk as Dictionary).get("bridges", []) as Array)
	return out


#One merged mesh per chunk that holds a span of recs.
static func chunk_meshes(recs: Array) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	if recs.is_empty():
		return out
	var work: MapPlacementSet = MapPlacementSet.new()
	var kits: Dictionary = {}
	for i: int in recs.size():
		var rec: Dictionary = recs[i]
		var id: StringName = StringName("%s_%d" % [MODEL_PREFIX, i])
		kits[id] = PixelKitBridges.build(rec)
		work.add(id, Vector3(float(rec["cx"]), float(rec["deck_y"]), float(rec["cz"])), float(rec["yaw"]), 1.0,
			Vector4i(NO_TAG_NATION, MapGroupState.Kind.ROUTE, 0, 0))
	work.sort_by_chunk()
	for c: Vector2i in BakeChunkMerge.chunks_of(work):
		var mesh: ArrayMesh = BakeChunkMerge.merge(work, c, kits, MapData.block_nation(), true, MapConst.STRUCT_CHUNK_VERTS)
		if mesh != null and mesh.get_surface_count() > 0:
			out.append(mesh)
	return out
