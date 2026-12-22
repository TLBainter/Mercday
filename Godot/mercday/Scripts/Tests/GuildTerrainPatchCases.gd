class_name GuildTerrainPatchCases

#Runtime terrain patch: levelled reserve, blend ring, untouched chunks, baked files, pick height, tree clearing,
#rail cut, remesh cost, clear and the rebuild from hall state.

const SEARCH_FROM: Vector2 = Vector2(3033.0, 1464.0)
const SEARCH_STEP: int = 30
const SEARCH_RINGS: int = 14
#Main thread ms for one patch change outside the worker: level edit, prop rects and the remesh start.
const MAIN_BUDGET_MS: float = 16.0
#Worker ms a touched chunk may take; the main thread never waits for it.
const WORKER_CHUNK_MS: float = 250.0


static func run(res: Dictionary) -> void:
	MapTerrainPatch.clear()
	if MapData.block_level() == null:
		TestFixtures.check(res, "the terrain patch has baked levels to work on", false, "no bake")
		return
	var site: Dictionary = find_site()
	if site.is_empty():
		TestFixtures.check(res, "a sloped clear reserve exists near the anchor settlement", false, "none found")
		return
	var md5_before: Dictionary = _md5s(site)
	_case_preview(res, site)
	_case_level(res, site)
	_case_chunks(res, site)
	_case_pick(res, site)
	_case_props(res, site)
	_case_foliage_chunks(res, site)
	_case_rail(res, site)
	_case_cost(res, site)
	_case_clear(res, site, md5_before)
	_case_state(res, site)
	MapTerrainPatch.clear()


#A reserve near the anchor settlement with 2 to 6 terraces of relief and no kept block inside; {} when none.
static func find_site() -> Dictionary:
	var level: Image = MapData.block_level()
	var keep: Array[PackedByteArray] = []
	for key: StringName in MapTerrainPatch.KEEP_MASKS:
		var img: Image = MapData.baked_image(key)
		if img != null and img.get_size() == level.get_size() and img.get_format() == Image.FORMAT_R8:
			keep.append(img.get_data())
	var lv: PackedByteArray = level.get_data()
	var w: int = level.get_width()
	for ring: int in range(1, SEARCH_RINGS):
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var o: Vector2i = Vector2i(SEARCH_FROM) + Vector2i(dx, dy) * SEARCH_STEP
				var span: Vector2i = _span(o, lv, w, level.get_height(), keep)
				if span.x >= 0 and span.y - span.x >= 2 and span.y - span.x <= 6:
					return {"origin": o, "lo": span.x, "hi": span.y, "g": (span.x + span.y + 1) >> 1}
	return {}


#(lo, hi) level of the reserve at o, or (-1, -1) when a block is kept, too low or off the map.
static func _span(o: Vector2i, lv: PackedByteArray, w: int, h: int, keep: Array[PackedByteArray]) -> Vector2i:
	var lo: int = 255
	var hi: int = 0
	var b0: Vector2i = MapSpace.img_to_block(Vector2(o))
	var b1: Vector2i = MapSpace.img_to_block(Vector2(o + MapTerrainPatch.RESERVE_PX))
	if b0.x < 0 or b0.y < 0 or b1.x >= w or b1.y >= h:
		return Vector2i(-1, -1)
	for by: int in range(b0.y, b1.y + 1):
		for bx: int in range(b0.x, b1.x + 1):
			var j: int = by * w + bx
			if lv[j] < MapTerrainPatch.MIN_LEVEL:
				return Vector2i(-1, -1)
			for bytes: PackedByteArray in keep:
				if bytes[j] != 0:
					return Vector2i(-1, -1)
			lo = mini(lo, lv[j])
			hi = maxi(hi, lv[j])
	return Vector2i(lo, hi)


static func _reserve(site: Dictionary) -> Rect2:
	return Rect2(Vector2(site["origin"]), Vector2(MapTerrainPatch.RESERVE_PX))


static func _apply(site: Dictionary) -> int:
	MapTerrainPatch.clear()
	var n: int = MapTerrainPatch.level_site(site["origin"], int(site["lo"]), int(site["hi"]))
	MapTerrainPatch.clear_props(_reserve(site), MapTerrainPatch.CLEAR_PX)
	MapTerrainPatch.remesh()
	return n


static func _case_level(res: Dictionary, site: Dictionary) -> void:
	var n: int = _apply(site)
	var g: int = int(site["g"])
	var base: Image = MapData.block_level()
	var r: Rect2 = _reserve(site)
	var flat: bool = true
	var ring_ok: bool = true
	var ring_steps: Dictionary = {}
	var far_same: bool = true
	var b0: Vector2i = MapSpace.img_to_block(r.position - Vector2(60.0, 60.0))
	var b1: Vector2i = MapSpace.img_to_block(r.end + Vector2(60.0, 60.0))
	for by: int in range(b0.y, b1.y + 1):
		for bx: int in range(b0.x, b1.x + 1):
			var b: Vector2i = Vector2i(bx, by)
			var p: Vector2 = Vector2(b * MapConst.BLOCK_PX) + Vector2.ONE
			var orig: int = base.get_pixel(bx, by).r8
			var now: int = MapTerrainPatch.level_at_block(b)
			var d: float = MapTerrainPatch._rect_dist(r, p)
			if d == 0.0:
				flat = flat and now == g
			elif d <= MapTerrainPatch.BLEND_PX:
				ring_ok = ring_ok and absi(now - g) <= absi(orig - g) and (now - g) * (orig - g) >= 0
				ring_steps[now] = true
			else:
				far_same = far_same and now == orig
	TestFixtures.check(res, "the levelled reserve is flat at the middle level of its range",
		n > 0 and flat and MapTerrainPatch.active(), "g %d lo %d hi %d changed %d" % [g, site["lo"], site["hi"], n])
	TestFixtures.check(res, "the blend ring steps whole terraces between the reserve level and the old ground",
		ring_ok and ring_steps.size() >= 2, "%d ring levels" % ring_steps.size())
	TestFixtures.check(res, "ground past the blend ring keeps its baked level", far_same)


static func _case_chunks(res: Dictionary, site: Dictionary) -> void:
	_apply(site)
	var idx: MapChunkIndex = MapData.chunk_index()
	var touched: Array[Vector2i] = []
	var others_baked: bool = true
	for i: int in idx.coords.size():
		var c: Vector2i = Vector2i(idx.coords[i])
		if MapTerrainPatch.mesh_for(c) != null:
			touched.append(c)
	var expect: Dictionary = {}
	var span: Rect2i = MapSpace.chunk_span(_reserve(site).grow(MapTerrainPatch.BLEND_PX + 2.0))
	for cy: int in range(span.position.y, span.end.y):
		for cx: int in range(span.position.x, span.end.x):
			expect[Vector2i(cx, cy)] = true
	for c: Vector2i in touched:
		others_baked = others_baked and expect.has(c)
	TestFixtures.check(res, "only chunks under the site and its blend ring get a rebuilt mesh",
		not touched.is_empty() and others_baked, "touched %s" % [touched])
	var c0: Vector2i = MapSpace.block_to_chunk(MapSpace.img_to_block(_reserve(site).get_center()))
	if not touched.has(c0) or idx.find(c0) < 0:
		TestFixtures.check(res, "a touched chunk has a baked mesh to compare", false, "touched %s" % [touched])
		return
	var baked: ArrayMesh = load(idx.paths[idx.find(c0)]) as ArrayMesh
	var patched: ArrayMesh = MapTerrainPatch.mesh_for(c0)
	TestFixtures.check(res, "a touched chunk mesh differs from the baked one",
		patched != null and _surface(patched) != _surface(baked), "chunk %s" % c0)
	var far: Vector2i = Vector2i(idx.coords[0])
	var level: Image = MapData.block_level()
	var river: Image = MapData.baked_image(&"river_mask")
	var pond: Image = MapData.baked_image(&"pond_mask")
	var trail: Image = MapData.baked_image(&"trail_mask")
	var tb: PackedByteArray = trail.get_data() if trail != null else PackedByteArray()
	var rebuilt: ArrayMesh = BakeTerrainWriter.build_chunk(
		BakeTerrainGreedy.merge_chunk(level, MapData.block_lift(), c0, river, pond, tb),
		BakeTerrainSides.sides_chunk(level, MapData.block_lift(), river, c0, pond, tb))
	TestFixtures.check(res, "an unpatched runtime rebuild matches the baked chunk, so rebuilt chunks have no seam",
		_surface(rebuilt) == _surface(baked) and (_surface(baked)[2] as PackedByteArray).size() > 0,
		"chunk %s bytes %d" % [c0, (_surface(baked)[2] as PackedByteArray).size()])
	TestFixtures.check(res, "a chunk away from the site keeps its baked mesh", MapTerrainPatch.mesh_for(far) == null,
		"chunk %s" % far)


static func _case_pick(res: Dictionary, site: Dictionary) -> void:
	_apply(site)
	var centre: Vector2 = _reserve(site).get_center()
	var picker: MapPicker = MapPicker.new()
	picker.levels = MapData.block_level()
	var want: float = MapSpace.level_to_y(int(site["g"]))
	var got: float = picker.surface_y(centre)
	TestFixtures.check(res, "pick height and level reads follow the levelled ground",
		is_equal_approx(got, want) and MapData.level_at_img(centre) == int(site["g"]),
		"y %.3f want %.3f level %d" % [got, want, MapData.level_at_img(centre)])
	picker.free()


static func _case_preview(res: Dictionary, site: Dictionary) -> void:
	MapTerrainPatch.clear()
	var r: Rect2 = _reserve(site)
	var c: Vector2i = MapSpace.block_to_chunk(MapSpace.img_to_block(r.get_center()))
	var seen: Array = []
	var hook: Callable = func(chunks: Array[Vector2i]) -> void: seen.append(chunks.has(c))
	MapTerrainPatch.changed_hooks.append(hook)
	MapTerrainPatch.preview_clear(r)
	TestFixtures.check(res, "a planned site hides trees and ground props in the reserve before any levelling",
		MapTerrainPatch.hides(MapTerrainPatch.FOLIAGE_LAYER, r.get_center())
		and MapTerrainPatch.hides(MapTerrainPatch.GROUND_LAYER, r.get_center())
		and MapTerrainPatch.filters(MapTerrainPatch.FOLIAGE_LAYER, c) and not MapTerrainPatch.active()
		and seen == [true], str(seen))
	MapTerrainPatch.preview_clear(Rect2())
	TestFixtures.check(res, "dropping the planned site shows the trees again and refreshes their chunk",
		not MapTerrainPatch.hides(MapTerrainPatch.FOLIAGE_LAYER, r.get_center())
		and not MapTerrainPatch.filters(MapTerrainPatch.FOLIAGE_LAYER, c) and seen == [true, true], str(seen))
	MapTerrainPatch.changed_hooks.erase(hook)


static func _case_props(res: Dictionary, site: Dictionary) -> void:
	_apply(site)
	var r: Rect2 = _reserve(site)
	var in_ring: Vector2 = Vector2(r.end.x + 6.0, r.get_center().y)
	var past: Vector2 = Vector2(r.end.x + MapTerrainPatch.BLEND_PX + 8.0, r.get_center().y)
	TestFixtures.check(res, "trees inside the reserve and the clear ring are hidden",
		MapTerrainPatch.hides(MapTerrainPatch.FOLIAGE_LAYER, r.get_center())
		and MapTerrainPatch.hides(MapTerrainPatch.FOLIAGE_LAYER, in_ring))
	TestFixtures.check(res, "props past the blend ring stay",
		not MapTerrainPatch.hides(MapTerrainPatch.FOLIAGE_LAYER, past)
		and not MapTerrainPatch.hides(MapTerrainPatch.GROUND_LAYER, past)
		and not MapTerrainPatch.hides(&"settlements", r.get_center()))
	TestFixtures.check(res, "ground props inside the reserve are hidden",
		MapTerrainPatch.hides(MapTerrainPatch.GROUND_LAYER, r.get_center()))
	var c: Vector2i = MapSpace.block_to_chunk(MapSpace.img_to_block(r.get_center()))
	TestFixtures.check(res, "the foliage layer filters the chunk under the site and not a far one",
		MapTerrainPatch.filters(MapTerrainPatch.FOLIAGE_LAYER, c)
		and not MapTerrainPatch.filters(MapTerrainPatch.FOLIAGE_LAYER, Vector2i(0, 0))
		and not MapTerrainPatch.filters(MapTerrainPatch.TERRAIN_LAYER, c))
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = 3
	var spots: Array[Vector2] = [r.get_center(), in_ring, past]
	for i: int in 3:
		mm.set_instance_transform(i, Transform3D(Basis(), MapSpace.img_to_world(spots[i], 0.0)))
		mm.set_instance_custom_data(i, Color(0.1 * i, 0.0, 0.0, 1.0))
	if DisplayServer.get_name() == "headless":
		return
	var out: MultiMesh = MapTerrainPatch.filter_multimesh(MapTerrainPatch.FOLIAGE_LAYER, mm)
	var kept: Vector2 = Vector2.ZERO
	if out.instance_count > 0:
		kept = MapSpace.world_to_img(out.get_instance_transform(0).origin)
	TestFixtures.check(res, "a filtered tree MultiMesh keeps only the instances past the clear ring",
		out != mm and out.instance_count == 1 and kept.distance_to(past) < 0.5
		and is_equal_approx(out.get_instance_custom_data(0).r, 0.2), "kept %d" % out.instance_count)


#The streamed foliage layer itself: merged tree meshes under the reserve lose their trees for a planned and for a
#levelled site, and clear() brings every vertex back.
static func _case_foliage_chunks(res: Dictionary, site: Dictionary) -> void:
	MapTerrainPatch.clear()
	var r: Rect2 = _reserve(site)
	var layer: MapLayer = MapLayer.new()
	layer.index_path = MapData.BAKED_DIR + "props/foliage/index.tres"
	layer._ready()
	var chunks: Array[Vector2i] = []
	for c: Vector2i in MapSpace.chunks_in_rect(r):
		var i: int = layer._index.find(c) if layer._index != null else -1
		if i >= 0:
			layer._add(c, load(layer._index.paths[i]))
			chunks.append(c)
	var baked: Vector2i = _trees_in(layer, chunks, r)
	MapTerrainPatch.preview_clear(r)
	var planned: Vector2i = _trees_in(layer, chunks, r)
	var planned_all: int = _verts_in(layer, chunks)
	MapTerrainPatch.clear()
	var shown: Vector2i = _trees_in(layer, chunks, r)
	_apply(site)
	var built: Vector2i = _trees_in(layer, chunks, r)
	var built_all: int = _verts_in(layer, chunks)
	MapTerrainPatch.clear()
	var back: Vector2i = _trees_in(layer, chunks, r)
	var total: int = _verts_in(layer, chunks)
	layer._exit_tree()
	layer.free()
	var why: String = "trees/verts baked %s planned %s shown %s built %s back %s; chunk verts %d %d %d" % [baked,
		planned, shown, built, back, total, planned_all, built_all]
	TestFixtures.check(res, "merged foliage chunks drop every tree in a planned reserve and keep trees outside it",
		baked.x > 0 and planned == Vector2i.ZERO and planned_all > 0 and planned_all < total, why)
	TestFixtures.check(res, "merged foliage chunks drop every tree in a levelled reserve", built == Vector2i.ZERO
		and built_all > 0 and built_all < total, why)
	TestFixtures.check(res, "clearing the patch restores every tree vertex of the foliage chunks",
		shown == baked and back == baked and total > 0, why)


#Trees (x) and vertices (y) of the resident foliage chunks whose run centre lies in r.
static func _trees_in(layer: MapLayer, chunks: Array[Vector2i], r: Rect2) -> Vector2i:
	var out: Vector2i = Vector2i.ZERO
	for c: Vector2i in chunks:
		var mi: MeshInstance3D = layer._resident.get(c) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(s)
			var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var spin: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
			var start: int = 0
			while start < pos.size():
				var end: int = start + 1
				var sum: Vector3 = pos[start]
				while end < pos.size() and spin[end].y == spin[start].y:
					sum += pos[end]
					end += 1
				if r.has_point(MapSpace.world_to_img(sum / float(end - start))):
					out += Vector2i(1, end - start)
				start = end
	return out


static func _verts_in(layer: MapLayer, chunks: Array[Vector2i]) -> int:
	var n: int = 0
	for c: Vector2i in chunks:
		var mi: MeshInstance3D = layer._resident.get(c) as MeshInstance3D
		if mi != null and mi.mesh != null:
			for s: int in mi.mesh.get_surface_count():
				n += mi.mesh.surface_get_array_len(s)
	return n


static func _case_rail(res: Dictionary, site: Dictionary) -> void:
	_apply(site)
	var r: Rect2 = _reserve(site)
	var g: int = int(site["g"])
	var y: float = float(g - 2 + MapConst.LEVEL_TERRACE_OFFSET) * RailGrade.T_W
	var pts: Array = []
	var ys: Array = []
	var br: Array = []
	for k: int in 20:
		pts.append(r.position.x + 4.0 * k)
		pts.append(r.get_center().y)
		ys.append(y)
		br.append(0)
	var before: PackedByteArray = MapTerrainPatch.patched_level().get_data()
	var n: int = MapTerrainPatch.cut_rail([{"pts": pts, "y": ys, "br": br}])
	var after: PackedByteArray = MapTerrainPatch.patched_level().get_data()
	var raised: int = 0
	for j: int in after.size():
		raised += 1 if after[j] > before[j] else 0
	var at: Vector2 = Vector2(r.position.x + 20.0, r.get_center().y)
	var want: int = RailCutFill.target_code(y)
	TestFixtures.check(res, "a rail cut lowers the bed in the patched field and never raises it",
		n > 0 and raised == 0 and MapData.level_at_img(at) == mini(g, want),
		"cut %d level %d want %d" % [n, MapData.level_at_img(at), want])


static func _case_cost(res: Dictionary, site: Dictionary) -> void:
	MapTerrainPatch.clear()
	var t0: int = Time.get_ticks_usec()
	MapTerrainPatch.level_site(site["origin"], int(site["lo"]), int(site["hi"]))
	MapTerrainPatch.clear_props(_reserve(site), MapTerrainPatch.CLEAR_PX)
	MapTerrainPatch.inline_headless = false
	MapTerrainPatch.remesh()
	var main_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var was_busy: bool = MapTerrainPatch.busy()
	var calls: Array = []
	var hook: Callable = func(chunks: Array[Vector2i]) -> void: calls.append(chunks.size())
	MapTerrainPatch.changed_hooks.append(hook)
	MapTerrainPatch.wait()
	MapTerrainPatch.changed_hooks.erase(hook)
	MapTerrainPatch.inline_headless = true
	var n: int = 0
	for c: Vector2i in MapSpace.chunks_in_rect(_reserve(site).grow(MapTerrainPatch.BLEND_PX + 2.0)):
		n += 1 if MapTerrainPatch.mesh_for(c) != null else 0
	TestFixtures.check(res, "a patch change costs the main thread under one frame; the remesh runs on a worker",
		main_ms < MAIN_BUDGET_MS and was_busy, "main %.2f ms" % main_ms)
	TestFixtures.check(res, "the worker remesh finishes within its per chunk budget and reports its chunks once",
		n > 0 and MapTerrainPatch.last_remesh_ms < WORKER_CHUNK_MS * n and calls.size() == 1 and int(calls[0]) >= n,
		"%d chunks %.1f ms" % [n, MapTerrainPatch.last_remesh_ms])


static func _case_clear(res: Dictionary, site: Dictionary, md5_before: Dictionary) -> void:
	_apply(site)
	var touched: Array[Vector2i] = []
	for c: Vector2i in MapSpace.chunks_in_rect(_reserve(site).grow(MapTerrainPatch.BLEND_PX + 2.0)):
		if MapTerrainPatch.mesh_for(c) != null:
			touched.append(c)
	var got: Array = []
	var hook: Callable = func(chunks: Array[Vector2i]) -> void: got.append_array(chunks)
	MapTerrainPatch.changed_hooks.append(hook)
	MapTerrainPatch.clear()
	MapTerrainPatch.changed_hooks.erase(hook)
	var all_back: bool = not touched.is_empty()
	for c: Vector2i in touched:
		all_back = all_back and got.has(c) and MapTerrainPatch.mesh_for(c) == null
	var centre: Vector2 = _reserve(site).get_center()
	var base: int = MapData.block_level().get_pixel(MapSpace.img_to_block(centre).x, MapSpace.img_to_block(centre).y).r8
	TestFixtures.check(res, "clear restores the baked chunks and levels and names every chunk it gives back",
		all_back and not MapTerrainPatch.active() and MapData.level_at_img(centre) == base
		and not MapTerrainPatch.hides(MapTerrainPatch.FOLIAGE_LAYER, centre), "%d chunks" % touched.size())
	TestFixtures.check(res, "the baked level image and chunk files on disk are unchanged", _md5s(site) == md5_before)


static func _case_state(res: Dictionary, site: Dictionary) -> void:
	MapTerrainPatch.clear()
	GuildHallState.clear()
	var r: Rect2 = _reserve(site)
	GuildHallState.place({"origin": site["origin"], "img": r.get_center(), "lo": site["lo"], "hi": site["hi"]})
	MapTerrainPatch.apply_state()
	var first: int = MapTerrainPatch.changed_count()
	var level: int = MapData.level_at_img(r.get_center())
	var calls: Array[int] = [0]
	var hook: Callable = func(_chunks: Array[Vector2i]) -> void: calls[0] += 1
	MapTerrainPatch.changed_hooks.append(hook)
	MapTerrainPatch.apply_state()
	var again: int = calls[0]
	GuildHallState.clear()
	MapTerrainPatch.apply_state()
	MapTerrainPatch.changed_hooks.erase(hook)
	TestFixtures.check(res, "the patch rebuilds from the hall state and the same state does no work",
		first > 0 and level == int(site["g"]) and again == 0, "changed %d level %d" % [first, level])
	TestFixtures.check(res, "an unplaced hall leaves no patch", not MapTerrainPatch.active() and calls[0] == 1)


static func _md5s(site: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var paths: Array[String] = [MapData.BAKED_DIR + "block_level.res"]
	var idx: MapChunkIndex = MapData.chunk_index()
	for c: Vector2i in MapSpace.chunks_in_rect(_reserve(site).grow(MapTerrainPatch.BLEND_PX + 2.0)):
		var i: int = idx.find(c)
		if i >= 0:
			paths.append(idx.paths[i])
	for p: String in paths:
		out[p] = FileAccess.get_md5(p)
	return out


#Raw vertex, attribute and index bytes of surface 0, readable under any renderer; empty without a surface.
static func _surface(mesh: ArrayMesh) -> Array:
	if mesh == null or mesh.get_surface_count() == 0:
		return []
	var d: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	return [d.get("format"), d.get("vertex_count"), d.get("vertex_data"), d.get("attribute_data"), d.get("index_data")]
