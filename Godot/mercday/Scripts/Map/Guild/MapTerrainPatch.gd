@tool
class_name MapTerrainPatch
extends RefCounted

#Runtime earthworks over the baked terrain: the guild reserve levelled with a terraced blend ring, rail bed cuts and
#trees cleared around the hall, and the hall paths graded and painted as trails. Keeps a patched copy of the level
#image and rebuilt meshes of the touched chunks; baked files are never written. Only GuildHallState is saved.

const RESERVE_PX: Vector2i = Vector2i(81, 90)
const BLEND_PX: float = 30.0
const CLEAR_PX: float = 12.0
const FOLIAGE_LAYER: StringName = &"foliage"
const GROUND_LAYER: StringName = &"ground"
const TERRAIN_LAYER: StringName = &"terrain"
#Baked masks whose nonzero blocks keep their level: towns, landmarks, roads, trails, rail and water.
const KEEP_MASKS: Array[StringName] = [&"river_mask", &"pond_mask", &"trail_mask", &"rail_mask", &"settle_level",
	&"route_level", &"settle_hit", &"fort_occ", &"wall_occ", &"palisade_occ"]
const MIN_LEVEL: int = MapConst.LEVEL_SHORE + 1

#Callables run with an Array of chunk coords whose terrain mesh or prop filter changed.
static var changed_hooks: Array[Callable] = []
#False runs a headless remesh on the worker like the game does.
static var inline_headless: bool = true
#Callables run with no arguments when a worker remesh starts, so the terrain layer polls for it.
static var busy_hooks: Array[Callable] = []
#Worker ms of the last remesh.
static var last_remesh_ms: float = 0.0

static var _level: Image = null
static var _orig: Dictionary = {}
static var _dirty: Dictionary = {}
static var _meshes: Dictionary = {}
static var _clear_rects: Array[Rect2] = []
static var _reserves: Array[Rect2] = []
static var _hide_box: Rect2 = Rect2()
static var _preview: Rect2 = Rect2()
static var _job: Job = null
static var _job_task: int = -1
static var _rerun: bool = false
static var _state_key: String = ""
static var _bound: bool = false
static var _pending_before: Array[Vector2i] = []
static var _keep: Array[PackedByteArray] = []
static var _keep_src: Image = null
static var _filtered: Dictionary = {}
static var _path_cells: Dictionary = {}
static var _revision: int = 0
static var _changed: PackedInt32Array = PackedInt32Array()


#Inputs and results of one remesh; the worker reads only its own copies.
class Job:
	var level: Image
	var nation: Image
	var river: Image
	var pond: Image
	var trail: PackedByteArray
	var chunks: Array[Vector2i] = []
	var meshes: Array[ArrayMesh] = []
	var usec: int = 0

	func run() -> void:
		var t0: int = Time.get_ticks_usec()
		meshes.resize(chunks.size())
		for i: int in chunks.size():
			var c: Vector2i = chunks[i]
			meshes[i] = BakeTerrainWriter.build_chunk(BakeTerrainGreedy.merge_chunk(level, nation, c, river, pond, trail),
				BakeTerrainSides.sides_chunk(level, nation, river, c, pond, trail))
		usec = Time.get_ticks_usec() - t0


#Hooks the patch to hall changes and applies the current state; the map calls it once.
static func bind() -> void:
	if not _bound:
		_bound = true
		GuildHallState.changed_hooks.append(apply_state)
	apply_state()


#Rebuilds the patch from GuildHallState: level the reserve, clear trees, cut a built rail link, lay built paths.
#Same state, no work. A built link record holds cut_lines: an Array of {pts, y, br} lines in RailCutFill form.
static func apply_state() -> void:
	var link: Dictionary = GuildHallState.link()
	var lines: Array = link.get("cut_lines", []) as Array if bool(link.get("built", false)) else []
	var paths: Dictionary = GuildHallState.paths()
	var walks: Array = GuildPaths.pieces(paths)
	var key: String = ""
	if GuildHallState.is_placed():
		key = var_to_str([GuildHallState.origin(), GuildHallState.level_lo(), GuildHallState.level_hi(), lines, walks])
	if key == _state_key:
		return
	_state_key = key
	var before: Array[Vector2i] = _all_chunks()
	var prior: Array = _orig.keys()
	_reset_data()
	if GuildHallState.is_placed() and MapData.block_level() != null:
		var o: Vector2i = GuildHallState.origin()
		level_site(o, GuildHallState.level_lo(), GuildHallState.level_hi())
		clear_props(Rect2(Vector2(o), Vector2(RESERVE_PX)), CLEAR_PX)
		if not lines.is_empty():
			cut_rail(lines)
		if not walks.is_empty():
			lay_paths(walks)
	_bump(prior)
	if _dirty.is_empty():
		_emit(before)
		return
	_pending_before = before
	remesh()


#Raised by every apply_state that changes the patch and by a clear that removes one, before any remesh runs; level_site,
#lay_paths and cut_rail called directly do not raise it.
static func revision() -> int:
	return _revision


#Block indices whose level the last apply_state or clear changed or restored.
static func changed_blocks() -> PackedInt32Array:
	return _changed


static func _bump(prior: Array) -> void:
	var seen: Dictionary = {}
	for j: Variant in prior + _orig.keys():
		seen[int(j)] = true
	_changed = PackedInt32Array(seen.keys())
	_changed.sort()
	_revision += 1


#True while any block differs from the bake.
static func active() -> bool:
	return _level != null and not _orig.is_empty()


#The patched level image while active, else null; readers fall back to MapData.block_level().
static func patched_level() -> Image:
	return _level if active() else null


static func level_at_block(b: Vector2i) -> int:
	var img: Image = patched_level()
	if img == null:
		img = MapData.block_level()
	if img == null or b.x < 0 or b.y < 0 or b.x >= img.get_width() or b.y >= img.get_height():
		return 0
	return img.get_pixel(b.x, b.y).r8


#Rebuilt mesh of chunk c, or null when the baked chunk stands.
static func mesh_for(c: Vector2i) -> ArrayMesh:
	return _meshes.get(c) as ArrayMesh


static func changed_count() -> int:
	return _orig.size()


static func busy() -> bool:
	return _job != null


#Levels the reserve at origin (image px) to (lo + hi + 1) >> 1 with a BLEND_PX smoothstep ring snapped to whole
#terraces. Kept blocks (water, towns, landmarks, roads, trails, rail, shore) never change. Returns blocks changed.
static func level_site(origin: Vector2i, lo: int, hi: int) -> int:
	if not _ensure_level():
		return 0
	var g: int = maxi(MIN_LEVEL, (lo + hi + 1) >> 1)
	var rect: Rect2 = Rect2(Vector2(origin), Vector2(RESERVE_PX))
	var b0: Vector2i = MapSpace.img_to_block(rect.position - Vector2(BLEND_PX, BLEND_PX))
	var b1: Vector2i = MapSpace.img_to_block(rect.end + Vector2(BLEND_PX, BLEND_PX))
	var w: int = _level.get_width()
	var h: int = _level.get_height()
	var data: PackedByteArray = _level.get_data()
	var base: PackedByteArray = MapData.block_level().get_data()
	var keep: Array[PackedByteArray] = _keep_bytes(base.size())
	var n: int = 0
	var lo_b: Vector2i = Vector2i(w, h)
	var hi_b: Vector2i = Vector2i(-1, -1)
	for by: int in range(maxi(b0.y, 0), mini(b1.y + 1, h)):
		for bx: int in range(maxi(b0.x, 0), mini(b1.x + 1, w)):
			var j: int = by * w + bx
			var cur: int = data[j]
			if base[j] < MIN_LEVEL or _kept(keep, j):
				continue
			var p: Vector2 = Vector2(bx * MapConst.BLOCK_PX + 1, by * MapConst.BLOCK_PX + 1)
			var d: float = _rect_dist(rect, p)
			if d > BLEND_PX:
				continue
			var nv: int = blend_level(g, cur, d)
			if nv != cur:
				_set_block(data, j, nv, base[j], false)
				lo_b = lo_b.min(Vector2i(bx, by))
				hi_b = hi_b.max(Vector2i(bx, by))
				n += 1
	if n > 0:
		_mark(lo_b, hi_b)
	_level = Image.create_from_data(w, h, false, _level.get_format(), data)
	_reserves.append(rect)
	return n


#Level of a block at d px outside the reserve levelled to g, from its current level cur.
static func blend_level(g: int, cur: int, d: float) -> int:
	return clampi(roundi(lerpf(float(g), float(cur), smoothstep(0.0, BLEND_PX, d))), MIN_LEVEL, 255)


#Level of block b once the reserve at origin is levelled to g, read from the baked bytes base of width w.
static func levelled_at(b: Vector2i, origin: Vector2i, g: int, base: PackedByteArray, w: int) -> int:
	var j: int = b.y * w + b.x
	if b.x < 0 or b.y < 0 or b.x >= w or j >= base.size():
		return 0
	var cur: int = base[j]
	if cur < MIN_LEVEL or _kept(_keep_bytes(base.size()), j):
		return cur
	var d: float = _rect_dist(Rect2(Vector2(origin), Vector2(RESERVE_PX)), Vector2(b * MapConst.BLOCK_PX) + Vector2.ONE)
	return cur if d > BLEND_PX else blend_level(g, cur, d)


#True when baked block j keeps its level (KEEP_MASKS).
static func kept_at(j: int) -> bool:
	var base: Image = MapData.block_level()
	if base == null or j < 0 or j >= base.get_width() * base.get_height():
		return false
	return _kept(_keep_bytes(base.get_width() * base.get_height()), j)


#Lowers the cut blocks of each path link ({cut: [bx, by, level] flat, cells}) and paints its trail cells; trees and
#ground props on painted cells hide. Returns blocks changed.
static func lay_paths(links: Array) -> int:
	if not _ensure_level():
		return 0
	var w: int = _level.get_width()
	var h: int = _level.get_height()
	var data: PackedByteArray = _level.get_data()
	var base: PackedByteArray = MapData.block_level().get_data()
	var n: int = 0
	for lk: Variant in links:
		var cut: Array = (lk as Dictionary).get("cut", []) as Array
		for k: int in range(0, cut.size() - 2, 3):
			var bx: int = int(cut[k])
			var by: int = int(cut[k + 1])
			if bx < 0 or by < 0 or bx >= w or by >= h:
				continue
			var j: int = by * w + bx
			var nv: int = maxi(int(cut[k + 2]), MIN_LEVEL)
			if nv < data[j]:
				_set_block(data, j, nv, base[j])
				n += 1
		var cells: Array = (lk as Dictionary).get("cells", []) as Array
		for k: int in range(0, cells.size() - 2, 3):
			_path_cells[int(cells[k + 1]) * w + int(cells[k])] = true
	_level = Image.create_from_data(w, h, false, _level.get_format(), data)
	var painted: Rect2i = MapTrailPatch.apply(links)
	if painted.has_area():
		_mark(painted.position, painted.end - Vector2i.ONE)
	return n


#Cuts rail beds into the patched field (RailCutFill rules: lower only, never water). Returns blocks changed.
static func cut_rail(lines: Array) -> int:
	if not _ensure_level():
		return 0
	var sea: Image = MapData.baked_image(&"sea_frac")
	var river: Image = MapData.baked_image(&"river_mask")
	var w: int = _level.get_width()
	var h: int = _level.get_height()
	if sea == null or river == null or sea.get_size() != _level.get_size() or river.get_size() != _level.get_size():
		push_warning("MapTerrainPatch: sea_frac or river_mask missing; rail cut skipped")
		return 0
	var data: PackedByteArray = _level.get_data()
	var before: PackedByteArray = data.duplicate()
	var base: PackedByteArray = MapData.block_level().get_data()
	RailCutFill.cut(data, lines, sea.get_data(), river.get_data(), w, h)
	var n: int = 0
	var j: int = 0
	while j < data.size():
		if data[j] != before[j]:
			var nv: int = data[j]
			data[j] = before[j]
			_set_block(data, j, nv, base[j])
			n += 1
		j += 1
	_level = Image.create_from_data(w, h, false, _level.get_format(), data)
	return n


#Hides trees in rect grown by ring and every prop on a changed block or inside the reserve.
static func clear_props(rect: Rect2, ring: float) -> void:
	_clear_rects.append(rect.grow(ring))
	_grow_hide_box(rect.grow(ring))


#Hides trees and ground props in rect grown by CLEAR_PX while a site is only planned; an empty rect shows them again.
static func preview_clear(rect: Rect2) -> void:
	var next: Rect2 = rect.grow(CLEAR_PX) if rect.has_area() else Rect2()
	if next == _preview:
		return
	var before: Array[Vector2i] = _all_chunks()
	_preview = next
	_emit(before)


#Rebuilds the meshes of every dirty chunk: inline when headless or now is true, else on one worker task that
#poll() collects. A remesh asked while one runs starts again when it ends.
static func remesh(now: bool = false) -> void:
	if _dirty.is_empty() or _level == null:
		return
	if _job != null:
		_rerun = true
		return
	_job = Job.new()
	_job.level = _level.duplicate() as Image
	_job.nation = MapData.block_lift()
	_job.river = _match(MapData.baked_image(&"river_mask"))
	_job.pond = _match(MapData.baked_image(&"pond_mask"))
	var trail: PackedByteArray = MapTrailPatch.trail_bytes()
	_job.trail = trail if trail.size() == _level.get_width() * _level.get_height() else PackedByteArray()
	for c: Variant in _dirty.keys():
		_job.chunks.append(c as Vector2i)
	_job.chunks.sort()
	_dirty.clear()
	if now or (inline_headless and DisplayServer.get_name() == "headless"):
		_job.run()
		_finish()
		return
	_job_task = WorkerThreadPool.add_task(_job.run, false, "map_terrain_patch")
	for hook: Callable in busy_hooks.duplicate():
		if hook.is_valid():
			hook.call()


#Collects a finished worker remesh; true when meshes changed. The terrain layer calls it each frame while busy.
static func poll() -> bool:
	if _job == null or _job_task < 0 or not WorkerThreadPool.is_task_completed(_job_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_job_task)
	_job_task = -1
	_finish()
	return true


#Blocks until a running remesh ends and collects it.
static func wait() -> void:
	while _job != null:
		if _job_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_job_task)
			_job_task = -1
		_finish()


#True when layer must filter the instances of chunk c.
static func filters(layer: StringName, c: Vector2i) -> bool:
	if layer != FOLIAGE_LAYER and layer != GROUND_LAYER:
		return false
	var r: Rect2 = Rect2(MapSpace.chunk_rect_img(c))
	return _hide_box.has_area() and r.intersects(_hide_box) or _preview.has_area() and r.intersects(_preview)


#True when the prop of layer standing at image px p is hidden.
static func hides(layer: StringName, p: Vector2) -> bool:
	if (layer == FOLIAGE_LAYER or layer == GROUND_LAYER) and _preview.has_point(p):
		return true
	if layer == FOLIAGE_LAYER:
		for r: Rect2 in _clear_rects:
			if r.has_point(p):
				return true
	elif layer == GROUND_LAYER:
		for r: Rect2 in _reserves:
			if r.has_point(p):
				return true
	else:
		return false
	if _level == null:
		return false
	var b: Vector2i = MapSpace.img_to_block(p)
	var j: int = b.y * _level.get_width() + b.x
	return _orig.has(j) or _path_cells.has(j)


#mm without the instances hides() drops for layer; mm itself when none is dropped.
static func filter_multimesh(layer: StringName, mm: MultiMesh) -> MultiMesh:
	var keep: PackedInt32Array = PackedInt32Array()
	for i: int in mm.instance_count:
		if not hides(layer, MapSpace.world_to_img(mm.get_instance_transform(i).origin)):
			keep.append(i)
	if keep.size() == mm.instance_count:
		return mm
	var out: MultiMesh = MultiMesh.new()
	out.transform_format = mm.transform_format
	out.use_colors = mm.use_colors
	out.use_custom_data = mm.use_custom_data
	out.mesh = mm.mesh
	out.custom_aabb = mm.custom_aabb
	out.instance_count = keep.size()
	for k: int in keep.size():
		var i: int = keep[k]
		out.set_instance_transform(k, mm.get_instance_transform(i))
		if mm.use_colors:
			out.set_instance_color(k, mm.get_instance_color(i))
		if mm.use_custom_data:
			out.set_instance_custom_data(k, mm.get_instance_custom_data(i))
	return out


#mesh without the props hides() drops for layer, cached per chunk c until the patch changes; mesh itself when none is
#dropped. Each merged prop is a run of vertices sharing UV2.y (its hash spin); the run centre stands for its anchor.
static func filter_mesh(layer: StringName, mesh: ArrayMesh, c: Vector2i) -> ArrayMesh:
	var key: Array = [layer, c]
	var hit: Array = _filtered.get(key, []) as Array
	if not hit.is_empty() and hit[0] == mesh:
		return hit[1] as ArrayMesh
	var out: ArrayMesh = ArrayMesh.new()
	var dropped: bool = false
	for s: int in mesh.get_surface_count():
		var a: Array = mesh.surface_get_arrays(s)
		var keep: PackedInt32Array = _kept_verts(layer, a)
		var n: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if keep.is_empty() and n > 0:
			dropped = true
			continue
		if keep.size() < n:
			dropped = true
			a = _slice_arrays(a, keep, n)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mesh.surface_get_format(s) & PixelMeshBuilder.CUSTOM_KEEP)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(s))
	var res: ArrayMesh = out if dropped else mesh
	_filtered[key] = [mesh, res]
	return res


#Vertex indices of a whose prop run survives hides().
static func _kept_verts(layer: StringName, a: Array) -> PackedInt32Array:
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv2: Variant = a[Mesh.ARRAY_TEX_UV2]
	var spin: PackedVector2Array = uv2 as PackedVector2Array if uv2 is PackedVector2Array else PackedVector2Array()
	var keep: PackedInt32Array = PackedInt32Array()
	var n: int = pos.size()
	if spin.size() != n:
		keep.resize(n)
		for j: int in n:
			keep[j] = j
		return keep
	var start: int = 0
	while start < n:
		var end: int = start + 1
		var sum: Vector3 = pos[start]
		while end < n and spin[end].y == spin[start].y:
			sum += pos[end]
			end += 1
		if not hides(layer, MapSpace.world_to_img(sum / float(end - start))):
			for j: int in range(start, end):
				keep.append(j)
		start = end
	return keep


#a reduced to the vertices in keep (ascending); triangles touching a dropped vertex go.
static func _slice_arrays(a: Array, keep: PackedInt32Array, n: int) -> Array:
	var remap: PackedInt32Array = PackedInt32Array()
	remap.resize(n)
	remap.fill(-1)
	for k: int in keep.size():
		remap[keep[k]] = k
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for slot: int in Mesh.ARRAY_MAX:
		var v: Variant = a[slot]
		if v == null or slot == Mesh.ARRAY_INDEX:
			continue
		var src_len: int = v.size()
		if src_len == 0:
			continue
		var stride: int = src_len / n
		var dst: Variant = v.duplicate()
		dst.resize(keep.size() * stride)
		for k: int in keep.size():
			for e: int in stride:
				dst[k * stride + e] = v[keep[k] * stride + e]
		out[slot] = dst
	var src_idx: Variant = a[Mesh.ARRAY_INDEX]
	if src_idx is PackedInt32Array:
		var idx: PackedInt32Array = src_idx
		var ni: PackedInt32Array = PackedInt32Array()
		for t: int in range(0, idx.size() - 2, 3):
			var i0: int = remap[idx[t]]
			var i1: int = remap[idx[t + 1]]
			var i2: int = remap[idx[t + 2]]
			if i0 >= 0 and i1 >= 0 and i2 >= 0:
				ni.append_array([i0, i1, i2])
		out[Mesh.ARRAY_INDEX] = ni
	return out


#Drops the whole patch; the baked chunks and props come back.
static func clear() -> void:
	if _job != null:
		wait()
	var before: Array[Vector2i] = _all_chunks()
	var prior: Array = _orig.keys()
	var stood: bool = active()
	_reset_data()
	_preview = Rect2()
	_state_key = ""
	if stood or not prior.is_empty():
		_bump(prior)
	_emit(before)


static func _reset_data() -> void:
	if _job != null:
		wait()
	_level = null
	_orig.clear()
	_dirty.clear()
	_meshes.clear()
	_clear_rects.clear()
	_reserves.clear()
	_hide_box = Rect2()
	_filtered.clear()
	_path_cells.clear()
	_rerun = false
	MapTrailPatch.clear()


static func _finish() -> void:
	var job: Job = _job
	_job = null
	if job == null:
		return
	last_remesh_ms = float(job.usec) / 1000.0
	for i: int in job.chunks.size():
		_meshes[job.chunks[i]] = job.meshes[i]
	var before: Array[Vector2i] = _pending_before
	_pending_before = []
	_emit(before + job.chunks)
	if _rerun:
		_rerun = false
		remesh()


static func _emit(extra: Array[Vector2i]) -> void:
	_filtered.clear()
	var seen: Dictionary = {}
	for c: Vector2i in extra + _all_chunks():
		seen[c] = true
	var out: Array[Vector2i] = []
	for c: Variant in seen.keys():
		out.append(c as Vector2i)
	if out.is_empty():
		return
	for hook: Callable in changed_hooks.duplicate():
		if hook.is_valid():
			hook.call(out)


#Chunks with a rebuilt mesh plus chunks under the prop hide box and the planned site.
static func _all_chunks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Variant in _meshes.keys():
		out.append(c as Vector2i)
	for box: Rect2 in [_hide_box, _preview]:
		if box.has_area():
			for c: Vector2i in MapSpace.chunks_in_rect(box):
				if not out.has(c):
					out.append(c)
	return out


static func _ensure_level() -> bool:
	if _level != null:
		return true
	var base: Image = MapData.block_level()
	if base == null:
		return false
	_level = base.duplicate() as Image
	return true


#Writes nv at block j, tracking the baked value; track marks the chunks and hide box at once, else the caller does.
static func _set_block(data: PackedByteArray, j: int, nv: int, baked: int, track: bool = true) -> void:
	data[j] = nv
	if nv == baked:
		_orig.erase(j)
	else:
		_orig[j] = baked
	if track:
		var w: int = _level.get_width()
		var b: Vector2i = Vector2i(j % w, j / w)
		_mark(b, b)


#Dirties the chunks whose mesh reads blocks lo..hi (sides look one block out) and hides props over them.
static func _mark(lo: Vector2i, hi: Vector2i) -> void:
	var c0: Vector2i = MapSpace.block_to_chunk(lo - Vector2i.ONE).max(Vector2i.ZERO)
	var last: Vector2i = Vector2i(MapConst.CHUNKS_X - 1, MapConst.CHUNKS_Y - 1)
	var c1: Vector2i = MapSpace.block_to_chunk(hi + Vector2i.ONE).min(last)
	for cy: int in range(c0.y, c1.y + 1):
		for cx: int in range(c0.x, c1.x + 1):
			_dirty[Vector2i(cx, cy)] = true
	var p: Vector2 = Vector2(lo * MapConst.BLOCK_PX)
	_grow_hide_box(Rect2(p, Vector2((hi - lo + Vector2i.ONE) * MapConst.BLOCK_PX)))


static func _grow_hide_box(r: Rect2) -> void:
	_filtered.clear()
	_hide_box = r if not _hide_box.has_area() else _hide_box.merge(r)


#Kept mask bytes, read again only when MapData reloads the level image.
static func _keep_bytes(size: int) -> Array[PackedByteArray]:
	var src: Image = MapData.block_level()
	if src == _keep_src:
		return _keep
	_keep_src = src
	_keep = []
	for key: StringName in KEEP_MASKS:
		var img: Image = MapData.baked_image(key)
		if img != null and img.get_width() * img.get_height() == size and img.get_format() == Image.FORMAT_R8:
			_keep.append(img.get_data())
	return _keep


static func _kept(keep: Array[PackedByteArray], j: int) -> bool:
	for bytes: PackedByteArray in keep:
		if bytes[j] != 0:
			return true
	return false


static func _rect_dist(r: Rect2, p: Vector2) -> float:
	var dx: float = maxf(0.0, maxf(r.position.x - p.x, p.x - r.end.x))
	var dy: float = maxf(0.0, maxf(r.position.y - p.y, p.y - r.end.y))
	return sqrt(dx * dx + dy * dy)


#img when it matches the level image size, else null (the bake helpers then skip it).
static func _match(img: Image) -> Image:
	return img if img != null and _level != null and img.get_size() == _level.get_size() else null
