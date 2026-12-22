@tool
class_name BakeLiftGroups extends MapBakeStep

#R8 block_lift in the block_nation byte format: the hover lift group of every block. Ground under a placed object takes
#the object's nation, and an islet cluster an object stands on joins that nation whole. Islet bit 7 means no lift.
#Water never lifts and keeps its nation under the islet bit, except water under a bridge, route or rail span, which lifts
#with the span. Land fragments of at most STRAY_BLOCKS blocks take the lift group around them.
#Tagged props lift by their tag nation; route, foliage and rail tags are rewritten from the final lift bytes.
#Untagged props (bridge decks) follow block_lift per vertex. STRUCT props (great walls) never lift and claim nothing.

const STAGE := 12
const REPORT_FILE := "lift_report.json"
#Claim precedence: an earlier layer keeps a block a later one also wants.
const LAYERS: PackedStringArray = ["settlements", "forts", "routes", "foliage", "rail", "structures"]
#Layers whose tagged instances take the lift group already claimed under them; the others claim the ground they stand on.
const RETAG: PackedStringArray = ["routes", "foliage", "rail"]
#RETAG layers whose footing over water lifts with them (spans); foliage over water stays down.
const SPAN: PackedStringArray = ["routes", "rail"]
#A RETAG instance with at most this many footing blocks, all of one lift byte, retags whole; any other (a merged
#track run, or one across a group seam) retags per vertex.
const WHOLE_BLOCKS: int = 6
#Largest land fragment of one lift group, touching land of another group, that joins its neighbours.
const STRAY_BLOCKS: int = 4
#World units above the placement origin (COLOR.a height) that still count as an object's footing.
const FOOT_EPS: float = 0.75
#Image px between consecutive untagged vertices that starts a new instance.
const RUN_GAP: float = 8.0


func _init() -> void:
	inputs = PackedStringArray(["block_nation", "block_level"])
	optional = PackedStringArray(["river_mask", "pond_mask", "props/settlements/index", "props/forts/index",
		"props/routes/index", "props/foliage/index", "props/rail/index", "props/structures/index"])
	outputs = PackedStringArray(["block_lift"])
	run_last = true


func run(ctx: MapBakeContext) -> bool:
	var nation: Image = ctx.get_image("block_nation")
	var level: Image = ctx.get_image("block_level")
	if nation == null or level == null:
		return ctx.fail("BakeLiftGroups: block_nation or block_level missing")
	var t0: int = Time.get_ticks_msec()
	var river: Image = ctx.get_image("river_mask") if ctx.has("river_mask") else null
	var pond: Image = ctx.get_image("pond_mask") if ctx.has("pond_mask") else null
	var r: Dictionary = build(nation, level, true, river, pond)
	ctx.put_image("block_lift", r["image"], true)
	var file: FileAccess = FileAccess.open(MapData.BAKED_DIR + REPORT_FILE, FileAccess.WRITE)
	if file == null:
		return ctx.fail("BakeLiftGroups: cannot write %s" % REPORT_FILE)
	r.erase("image")
	file.store_string(JSON.stringify(r, "\t"))
	file.close()
	ctx.log("block_lift land moved %s water moved %s retagged %s strays %d conflicts %d, %d ms" % [r["land_moved"],
		r["water_moved"], r["retagged"], r["strays"], (r["conflicts"] as Array).size(), Time.get_ticks_msec() - t0])
	return not ctx.failed


#Lift class of a block byte: its nation, or 0 on an islet.
static func lift_class(b: int) -> int:
	return 0 if (b & BakeNations.ISLET_BIT) != 0 else b & MapData.NATION_MASK


#The byte of a block that never lifts: its nation under the islet bit, or 0 without a nation.
static func no_lift(b: int) -> int:
	return BakeNations.ISLET_BIT | (b & MapData.NATION_MASK) if (b & MapData.NATION_MASK) != 0 else 0


#1 per water block (BakeTerrainGreedy.water_block); river and pond may be null or of another size.
static func water_mask(level: Image, river: Image, pond: Image) -> PackedByteArray:
	var lvl: PackedByteArray = level.get_data()
	var rv: PackedByteArray = river.get_data() if river != null and river.get_size() == level.get_size() else PackedByteArray()
	var pd: PackedByteArray = pond.get_data() if pond != null and pond.get_size() == level.get_size() else PackedByteArray()
	var out: PackedByteArray = PackedByteArray()
	out.resize(lvl.size())
	for i: int in lvl.size():
		var lv: int = lvl[i] | (MapConst.POND_BIT if not pd.is_empty() and pd[i] != 0 else 0)
		out[i] = 1 if BakeTerrainGreedy.water_block(lv, rv[i] if not rv.is_empty() else 0) else 0
	return out


#Index of the block under image px (x, z), or -1 off the grid.
static func block_of(x: float, z: float, w: int, h: int) -> int:
	var bx: int = floori(x / MapConst.BLOCK_PX)
	var bz: int = floori(z / MapConst.BLOCK_PX)
	return -1 if bx < 0 or bz < 0 or bx >= w or bz >= h else bz * w + bx


static func img_of(p: Vector3) -> Vector2:
	return MapSpace.map_to_img(Vector2(p.x, p.z) / MapConst.WORLD_PER_PX)


#Distinct blocks under every vertex of pos[from..to) and along each step of at most RUN_GAP px between consecutive
#vertices, so a long deck quad covers the blocks between its ends.
static func vertex_blocks(pos: PackedVector3Array, from: int, to: int, w: int, h: int) -> PackedInt32Array:
	var seen: Dictionary = {}
	var last: Vector2 = Vector2.INF
	for i: int in range(from, to):
		var p: Vector2 = img_of(pos[i])
		var d: float = p.distance_to(last) if last != Vector2.INF else INF
		var steps: int = ceili(d / MapConst.BLOCK_PX) if d <= RUN_GAP else 0
		for s: int in range(steps + 1):
			var q: Vector2 = p if steps == 0 else last.lerp(p, float(s) / steps)
			var b: int = block_of(q.x, q.y, w, h)
			if b >= 0:
				seen[b] = true
		last = p
	return PackedInt32Array(seen.keys())


static func _is_struct(tags: PackedByteArray, i: int) -> bool:
	return (tags[4 * i + 3] & BakeWalls.STRUCT_BIT) != 0


#Calls fn(block, nation) for every tagged footing vertex of a prop layer: one at most FOOT_EPS above its placement origin.
#STRUCT vertices are skipped.
static func each_footing(layer: String, w: int, h: int, fn: Callable) -> void:
	for_each_surface(layer, func(a: Array) -> void:
		var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var tags: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
		var foot: float = FOOT_EPS / MapConst.PROP_H_MAX
		for i: int in pos.size():
			var c: int = tags[4 * i] & MapData.NATION_MASK
			if c == 0 or _is_struct(tags, i) or (col.size() == pos.size() and col[i].a > foot):
				continue
			var p: Vector2 = img_of(pos[i])
			var b: int = block_of(p.x, p.y, w, h)
			if b >= 0:
				fn.call(b, c))


#[layer, pos, from, to] per untagged instance.
static func untagged_runs(layer: String) -> Array:
	var out: Array = []
	for_each_surface(layer, func(a: Array) -> void:
		var r: PackedInt32Array = runs(a, false)
		for k: int in range(0, r.size(), 2):
			out.append([layer, a[Mesh.ARRAY_VERTEX], r[k], r[k + 1]]))
	return out


#Flat from, to pairs of instances in one surface: runs of equal tag nation (byte zero when not tagged, non-zero when
#tagged) and equal spin, split where consecutive vertices jump RUN_GAP image px. STRUCT vertices belong to no run.
static func runs(a: Array, tagged: bool) -> PackedInt32Array:
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var tags: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
	var out: PackedInt32Array = PackedInt32Array()
	var start: int = -1
	for i: int in pos.size() + 1:
		var c: int = tags[4 * i] & MapData.NATION_MASK if i < pos.size() else -1
		var open: bool = c >= 0 and (tags[4 * i] != 0) == tagged and not _is_struct(tags, i)
		if start >= 0 and (not open or c != (tags[4 * start] & MapData.NATION_MASK) or uv2[i].y != uv2[start].y
				or img_of(pos[i]).distance_to(img_of(pos[i - 1])) > RUN_GAP):
			out.append_array([start, i])
			start = -1
		if open and start < 0:
			start = i
	return out


#Calls fn(arrays) for every surface of every chunk mesh of a prop layer that carries CUSTOM0 tags.
static func for_each_surface(layer: String, fn: Callable) -> void:
	var path: String = "%sprops/%s/%s" % [MapData.BAKED_DIR, layer, BakeChunkMerge.INDEX_FILE]
	if not ResourceLoader.exists(path):
		return
	var idx: MapChunkIndex = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MapChunkIndex
	if idx == null:
		return
	for p: String in idx.paths:
		var mesh: ArrayMesh = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
		if mesh == null:
			continue
		for s: int in mesh.get_surface_count():
			var a: Array = mesh.surface_get_arrays(s)
			var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if a[Mesh.ARRAY_CUSTOM0] is PackedByteArray and (a[Mesh.ARRAY_CUSTOM0] as PackedByteArray).size() == 4 * pos.size() \
					and a[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
				fn.call(a)


#[fixed, span] block masks: fixed marks blocks under tagged footings of claiming layers and under untagged instances,
#span marks blocks under untagged instances and under any vertex of a SPAN layer.
static func footing_masks(w: int, h: int) -> Array:
	var fixed: PackedByteArray = PackedByteArray()
	fixed.resize(w * h)
	var span: PackedByteArray = fixed.duplicate()
	for layer: String in LAYERS:
		if not RETAG.has(layer):
			each_footing(layer, w, h, func(b: int, _c: int) -> void:
				fixed[b] = 1)
		elif SPAN.has(layer):
			for_each_surface(layer, func(a: Array) -> void:
				for b: int in vertex_blocks(a[Mesh.ARRAY_VERTEX], 0, (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), w, h):
					span[b] = 1)
		for run: Array in untagged_runs(layer):
			for b: int in vertex_blocks(run[1], run[2], run[3], w, h):
				fixed[b] = 1
				span[b] = 1
	return [fixed, span]


#{image, land_moved, water_moved, moves, retagged, strays, conflicts}: moved counts per destination nation, moves per
#"from>to", retagged instances per RETAG layer, strays the land blocks that joined their neighbours.
static func build(nation: Image, level: Image, write: bool = true, river: Image = null, pond: Image = null) -> Dictionary:
	var w: int = nation.get_width()
	var h: int = nation.get_height()
	var nat: PackedByteArray = nation.get_data()
	var lvl: PackedByteArray = level.get_data()
	var wet: PackedByteArray = water_mask(level, river, pond)
	var masks: Array = footing_masks(w, h)
	var claim: PackedByteArray = PackedByteArray()
	claim.resize(w * h)
	var conflicts: Dictionary = {}
	var untagged: Array = []
	for layer: String in LAYERS:
		if not RETAG.has(layer):
			each_footing(layer, w, h, func(b: int, c: int) -> void:
				_claim_one(claim, b, c, layer, conflicts))
		untagged.append_array(untagged_runs(layer))
	var waiting: Array = []
	for comp: Array in _components(untagged, w, h):
		if _claim_component(claim, nat, lvl, comp, conflicts, false) == 0:
			waiting.append(comp)
	var out: PackedByteArray = nat.duplicate()
	_join_islets(out, nat, lvl, claim, w, h)
	var unclaimed: Array = waiting.filter(func(comp: Array) -> bool:
		return _claim_component(claim, out, lvl, comp, conflicts, true) == 0)
	if not unclaimed.is_empty():
		var trial: PackedByteArray = claim.duplicate()
		for layer: String in RETAG:
			_retag(layer, trial, wet, w, h)
		for comp: Array in unclaimed:
			var best: int = _claim_component(trial, out, lvl, comp, {}, true)
			for b: int in comp[1]:
				claim[b] = best if claim[b] == 0 else claim[b]
	for layer: String in RETAG:
		_retag(layer, claim, wet, w, h)
	_join_islets(out, nat, lvl, claim, w, h)
	var span: PackedByteArray = masks[1]
	for b: int in claim.size():
		if wet[b] != 0:
			out[b] = claim[b] if span[b] != 0 and claim[b] != 0 else no_lift(nat[b])
		elif claim[b] != 0:
			out[b] = claim[b]
	var strays: int = strays_of(out, wet, masks[0], w, h, true)
	var retagged: Dictionary = {}
	for layer: String in RETAG:
		retagged[layer] = _write_tags(layer, out, wet, w, h, write)
	var land: Dictionary = {}
	var water: Dictionary = {}
	var moves: Dictionary = {}
	for b: int in out.size():
		var was: int = lift_class(nat[b])
		var now: int = lift_class(out[b])
		if was == now:
			continue
		var bucket: Dictionary = water if wet[b] != 0 else land
		bucket[str(now)] = int(bucket.get(str(now), 0)) + 1
		var key: String = "%d>%d" % [was, now]
		moves[key] = int(moves.get(key, 0)) + 1
	var list: Array = []
	for b: int in conflicts:
		list.append((conflicts[b] as Dictionary).merged({"x": (b % w) * MapConst.BLOCK_PX, "z": (b / w) * MapConst.BLOCK_PX}))
	return {"image": Image.create_from_data(w, h, false, Image.FORMAT_R8, out), "land_moved": land,
		"water_moved": water, "moves": moves, "retagged": retagged, "strays": strays, "conflicts": list}


#Land fragments (4-connected land of one lift class) of at most STRAY_BLOCKS blocks that touch land of another class and
#hold no fixed block. With fix set each takes the byte of the class it borders most, a lifting class first. Returns the
#number of fragment blocks.
static func strays_of(out: PackedByteArray, wet: PackedByteArray, fixed: PackedByteArray, w: int, h: int, fix: bool) -> int:
	var n: int = w * h
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(n)
	var count: int = 0
	for s: int in n:
		if wet[s] != 0 or seen[s] != 0:
			continue
		var c: int = lift_class(out[s])
		var frag: PackedInt32Array = PackedInt32Array([s])
		seen[s] = 1
		var nb: Dictionary = {}
		var keep: bool = false
		var k: int = 0
		while k < frag.size():
			var i: int = frag[k]
			k += 1
			keep = keep or fixed[i] != 0
			var x: int = i % w
			for j: int in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
				if j < 0 or j >= n or wet[j] != 0:
					continue
				var cj: int = lift_class(out[j])
				if cj != c:
					if not nb.has(cj):
						nb[cj] = [0, out[j]]
					nb[cj][0] += 1
				elif seen[j] == 0:
					seen[j] = 1
					frag.append(j)
		if keep or nb.is_empty() or frag.size() > STRAY_BLOCKS:
			continue
		count += frag.size()
		if not fix:
			continue
		var best: int = -1
		for cj: int in nb:
			if best < 0 or (best == 0 and cj != 0) or ((cj != 0) == (best != 0) and (nb[cj][0] > nb[best][0]
					or (nb[cj][0] == nb[best][0] and cj < best))):
				best = cj
		for i: int in frag:
			out[i] = nb[best][1]
	return count


#Tagged instances of a RETAG layer take the lift group already claimed under their footing (the majority when several)
#and claim the rest of it; a SPAN layer instance also claims the water under any of its vertices.
static func _retag(layer: String, claim: PackedByteArray, wet: PackedByteArray, w: int, h: int) -> void:
	var foot: float = FOOT_EPS / MapConst.PROP_H_MAX
	for_each_surface(layer, func(a: Array) -> void:
		if not (a[Mesh.ARRAY_COLOR] is PackedColorArray):
			return
		var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var tags: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var r: PackedInt32Array = runs(a, true)
		for k: int in range(0, r.size(), 2):
			var blocks: Dictionary = {}
			for i: int in range(r[k], r[k + 1]):
				if col[i].a <= foot:
					var q: Vector2 = img_of(pos[i])
					var b: int = block_of(q.x, q.y, w, h)
					if b >= 0:
						blocks[b] = true
			var votes: Dictionary = {}
			for b: int in blocks:
				if claim[b] != 0:
					votes[claim[b]] = true
			var best: int = int(votes.keys()[0]) if blocks.size() <= WHOLE_BLOCKS and votes.size() == 1 \
				else tags[4 * r[k]] & MapData.NATION_MASK
			if SPAN.has(layer):
				for b: int in vertex_blocks(pos, r[k], r[k + 1], w, h):
					if wet[b] != 0:
						blocks[b] = true
			for b: int in blocks:
				if claim[b] == 0:
					claim[b] = best)


#Tag byte for a prop over a block of lift byte b: b when it lifts, else no lift with b's nation or the prop's own.
static func _tag_byte(b: int, old: int) -> int:
	if lift_class(b) != 0:
		return b
	return BakeNations.ISLET_BIT | (b & MapData.NATION_MASK if (b & MapData.NATION_MASK) != 0 else old & MapData.NATION_MASK)


#Rewrites the CUSTOM0 nation byte of every tagged instance of a RETAG layer from the final lift bytes: an instance with at
#most WHOLE_BLOCKS footing blocks of one byte takes it whole, any other the byte under each vertex. Foliage with at least
#half its footing vertices on water takes the islet bit (debris in water never lifts) and votes by its land footing only.
#Saves changed meshes when write is set; returns the number of instances changed.
static func _write_tags(layer: String, out: PackedByteArray, wet: PackedByteArray, w: int, h: int, write: bool) -> int:
	var path: String = "%sprops/%s/%s" % [MapData.BAKED_DIR, layer, BakeChunkMerge.INDEX_FILE]
	if not ResourceLoader.exists(path):
		return 0
	var idx: MapChunkIndex = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MapChunkIndex
	if idx == null:
		return 0
	var foot: float = FOOT_EPS / MapConst.PROP_H_MAX
	var debris: bool = layer == "foliage"
	var count: int = 0
	for p: String in idx.paths:
		var mesh: ArrayMesh = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
		if mesh == null:
			continue
		var surfaces: Array = []
		var changed: bool = false
		for s: int in mesh.get_surface_count():
			var a: Array = mesh.surface_get_arrays(s)
			surfaces.append(a)
			var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if not (a[Mesh.ARRAY_CUSTOM0] is PackedByteArray and (a[Mesh.ARRAY_CUSTOM0] as PackedByteArray).size() == 4 * pos.size()
					and a[Mesh.ARRAY_TEX_UV2] is PackedVector2Array and a[Mesh.ARRAY_COLOR] is PackedColorArray):
				continue
			var tags: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
			var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
			var r: PackedInt32Array = runs(a, true)
			for k: int in range(0, r.size(), 2):
				var blocks: Dictionary = {}
				var wet_n: int = 0
				var dry_n: int = 0
				for i: int in range(r[k], r[k + 1]):
					var q: Vector2 = img_of(pos[i])
					var b: int = block_of(q.x, q.y, w, h)
					if col[i].a > foot or b < 0:
						continue
					if wet[b] != 0:
						wet_n += 1
					else:
						dry_n += 1
					if not debris or wet[b] == 0:
						blocks[b] = true
				var old: int = tags[4 * r[k]]
				var bytes: Dictionary = {}
				for b: int in blocks:
					bytes[out[b]] = true
				var still: bool = debris and wet_n > 0 and wet_n >= dry_n
				var whole: bool = still or blocks.is_empty() or (blocks.size() <= WHOLE_BLOCKS and bytes.size() == 1)
				var one: int = old if blocks.is_empty() else _tag_byte(int(bytes.keys()[0]), old)
				if still:
					one = BakeNations.ISLET_BIT | (old & MapData.NATION_MASK)
				var hit: bool = false
				for i: int in range(r[k], r[k + 1]):
					var c: int = one
					if not whole:
						var q: Vector2 = img_of(pos[i])
						var b: int = block_of(q.x, q.y, w, h)
						c = _tag_byte(out[b], old) if b >= 0 else old
					if c != tags[4 * i]:
						tags[4 * i] = c
						hit = true
				count += 1 if hit else 0
				changed = changed or hit
			a[Mesh.ARRAY_CUSTOM0] = tags
		if write and changed:
			var saved: ArrayMesh = ArrayMesh.new()
			for s: int in surfaces.size():
				saved.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces[s], [], {}, PixelMeshBuilder.FORMAT)
				saved.surface_set_material(s, mesh.surface_get_material(s))
			saved.custom_aabb = mesh.custom_aabb
			if ResourceSaver.save(saved, p, ResourceSaver.FLAG_COMPRESS) != OK:
				push_error("BakeLiftGroups: cannot save %s" % p)
	return count


static func _claim_one(claim: PackedByteArray, b: int, c: int, layer: String, conflicts: Dictionary) -> void:
	if claim[b] == 0:
		claim[b] = c
	elif claim[b] != c and not conflicts.has(b):
		conflicts[b] = {"layer": layer, "want": c, "kept": claim[b]}


#[layer, blocks] per set of untagged instances joined by shared blocks: a bridge, its ramps and its piers lift as one.
static func _components(untagged: Array, w: int, h: int) -> Array:
	var parent: PackedInt32Array = PackedInt32Array(range(untagged.size()))
	var owner: Dictionary = {}
	var blocks: Array = []
	for i: int in untagged.size():
		var item: Array = untagged[i]
		blocks.append(vertex_blocks(item[1], item[2], item[3], w, h))
		for b: int in blocks[i]:
			if owner.has(b):
				var x: int = _root(parent, owner[b])
				var y: int = _root(parent, i)
				parent[maxi(x, y)] = mini(x, y)
			else:
				owner[b] = i
	var by_root: Dictionary = {}
	var out: Array = []
	for i: int in untagged.size():
		var r: int = _root(parent, i)
		if not by_root.has(r):
			by_root[r] = out.size()
			out.append([untagged[i][0], {}])
		var bset: Dictionary = out[by_root[r]][1]
		for b: int in blocks[i]:
			bset[b] = true
	for comp: Array in out:
		comp[1] = PackedInt32Array((comp[1] as Dictionary).keys())
	return out


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


#An untagged component takes the class claimed most under it, else the land class most of its blocks have, and claims
#every block under it; returns that class, or 0 when it has none yet. The late pass runs after the first islet join
#and also votes by the water blocks' nations.
static func _claim_component(claim: PackedByteArray, bytes: PackedByteArray, lvl: PackedByteArray, comp: Array,
		conflicts: Dictionary, late: bool) -> int:
	var blocks: PackedInt32Array = comp[1]
	var best: int = 0
	for step: int in 3:
		var votes: Dictionary = {}
		for b: int in blocks:
			var c: int = claim[b] if step == 0 else lift_class(bytes[b])
			if c != 0 and (step != 1 or (lvl[b] & 63) >= MapConst.LEVEL_SHORE) and (step == 0 or claim[b] == 0):
				votes[c] = int(votes.get(c, 0)) + 1
		for c: int in votes:
			if best == 0 or votes[c] > votes[best] or (votes[c] == votes[best] and c < best):
				best = c
		if best != 0 or (step == 1 and not late):
			break
	if best == 0:
		return 0
	for b: int in blocks:
		_claim_one(claim, b, best, comp[0], conflicts)
	return best


#Every islet cluster (4-connected land of one islet byte) holding a claimed block takes its most claimed class whole.
static func _join_islets(out: PackedByteArray, nat: PackedByteArray, lvl: PackedByteArray, claim: PackedByteArray,
		w: int, h: int) -> void:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(w * h)
	for b: int in claim.size():
		if claim[b] == 0 or seen[b] != 0 or lift_class(nat[b]) != 0 or (lvl[b] & 63) < MapConst.LEVEL_SHORE:
			continue
		var cluster: PackedInt32Array = PackedInt32Array([b])
		seen[b] = 1
		var votes: Dictionary = {}
		var k: int = 0
		while k < cluster.size():
			var i: int = cluster[k]
			k += 1
			if claim[i] != 0:
				votes[claim[i]] = int(votes.get(claim[i], 0)) + 1
			var x: int = i % w
			for j: int in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
				if j >= 0 and j < w * h and seen[j] == 0 and nat[j] == nat[b] and (lvl[j] & 63) >= MapConst.LEVEL_SHORE:
					seen[j] = 1
					cluster.append(j)
		var best: int = 0
		for c: int in votes:
			if best == 0 or votes[c] > votes[best] or (votes[c] == votes[best] and c < best):
				best = c
		for i: int in cluster:
			out[i] = best
