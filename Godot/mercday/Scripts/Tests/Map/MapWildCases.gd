class_name MapWildCases extends RefCounted
#Wild mask cases against the baked wild_mask.res; reads only, never writes under Baked/.

const B: String = MapData.BAKED_DIR
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const SETTLE: float = BakeWildMask.SETTLE_PX
const LEGAL: Array[int] = [0, 2, 4, 10, 11]


static func run_all(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "wild_mask"):
		return
	var img: Image = load(B + "wild_mask.res") as Image
	var mask: PackedByteArray = img.get_data() if img != null else PackedByteArray()
	TestFixtures.check(res, "wild_mask is R8 2848x1480", img != null and img.get_format() == Image.FORMAT_R8
		and img.get_width() == RW and img.get_height() == RH and mask.size() == RW * RH, "")
	if mask.size() != RW * RH:
		return
	_region_totals(res, mask)
	_settlement_clearance(res, mask)
	_trail_rail_clearance(res, mask)
	_wild_bytes(res, mask)
	_coast_blocks(res, mask)
	_bits_at_reads(res, mask)


static func _bits_at(mask: PackedByteArray, img: Vector2) -> int:
	if mask.size() != RW * RH:
		return 0
	return mask[clampi(int(img.y) >> 1, 0, RH - 1) * RW + clampi(int(img.x) >> 1, 0, RW - 1)]


static func _bytes(res: Dictionary, key: String) -> PackedByteArray:
	var img: Image = (load(B + key + ".res") if MapTestFixtures.require_baked(res, key) else null) as Image
	return img.get_data() if img != null and img.get_width() == RW and img.get_height() == RH else PackedByteArray()


static func _region_totals(res: Dictionary, mask: PackedByteArray) -> void:
	var wr: Variant = MapTestFixtures.json(B + "wild_regions.json")
	var rg: Variant = MapTestFixtures.json(B + "regions.json")
	var rows: Array = (wr as Dictionary).get("regions", []) if wr is Dictionary else []
	var want: Array = (rg as Dictionary).get("regions", []) if rg is Dictionary else []
	var keys: bool = rows.size() == want.size() and not rows.is_empty()
	var sums: Vector4i = Vector4i.ZERO
	var bad: int = 0
	for i: int in rows.size():
		var r: Dictionary = rows[i]
		keys = keys and i < want.size() and String(r.get("key", "")) == String((want[i] as Dictionary).get("key", "?"))
		var v: Vector4i = Vector4i(int(r.get("land", 0)), int(r.get("wild", 0)), int(r.get("loose", 0)), int(r.get("coast", 0)))
		sums += v
		bad += 1 if v.y > v.z or v.z > v.x else 0
	TestFixtures.check(res, "wild_regions rows match regions.json keys", keys, "%d rows vs %d" % [rows.size(), want.size()])
	var wild: int = mask.count(11)
	var ok: bool = sums.y <= wild and sums.z <= wild + mask.count(10) and sums.x <= wild + mask.count(10) + mask.count(2)
	TestFixtures.check(res, "region totals fit the mask counts",
		ok and sums.w <= mask.count(4) and mini(sums.y, sums.w) > 0 and bad == 0,
		"wild %d/%d coast %d/%d bad %d" % [sums.y, wild, sums.w, mask.count(4), bad])


static func _settlement_clearance(res: Dictionary, mask: PackedByteArray) -> void:
	var sv: Variant = MapTestFixtures.json(B + "settlements.json") \
		if MapTestFixtures.require_baked(res, "settlements") else null
	var rows: Array = (sv as Dictionary).get("settlements", []) if sv is Dictionary else []
	var bad: int = 0
	var pad: int = ceili(SETTLE)
	var lim: float = (SETTLE - 0.01) * (SETTLE - 0.01)
	for row: Dictionary in rows:
		var rect: Array = row.get("rect", [])
		if rect.size() != 4:
			continue
		var r: Rect2 = Rect2(float(rect[0]), float(rect[1]), float(rect[2]) - float(rect[0]), float(rect[3]) - float(rect[1]))
		for bz: int in range(maxi(0, (int(r.position.y) - pad) >> 1), mini(RH - 1, (int(r.end.y) + pad) >> 1) + 1):
			var dz: float = maxf(maxf(r.position.y - (bz * 2 + 1), (bz * 2 + 1) - r.end.y), 0.0)
			for bx: int in range(maxi(0, (int(r.position.x) - pad) >> 1), mini(RW - 1, (int(r.end.x) + pad) >> 1) + 1):
				var dx: float = maxf(maxf(r.position.x - (bx * 2 + 1), (bx * 2 + 1) - r.end.x), 0.0)
				bad += 1 if dx * dx + dz * dz < lim and (mask[bz * RW + bx] & 1) != 0 else 0
	TestFixtures.check(res, "no wild block within 25 km of a settlement rect", not rows.is_empty() and bad == 0,
		"%d wild blocks near %d rows" % [bad, rows.size()])


static func _trail_rail_clearance(res: Dictionary, mask: PackedByteArray) -> void:
	var trail: PackedByteArray = _bytes(res, "trail_mask")
	var rv: Variant = MapTestFixtures.json(B + "rail_aligned.json") \
		if MapTestFixtures.require_baked(res, "rail_aligned") else null
	var cells: PackedInt32Array = PackedInt32Array()
	for z: int in range(0, RH, 4):
		for x: int in RW:
			if not trail.is_empty() and trail[z * RW + x] > 0:
				cells.append(z * RW + x)
	var step: int = maxi(1, floori(cells.size() / 40000.0))
	var near: PackedInt32Array = PackedInt32Array()
	for i: int in range(0, cells.size(), step): near.append(cells[i])
	for line: Variant in (rv as Array) if rv is Array else []:
		var pts: Array = (line as Dictionary).get("pts", [])
		for i: int in range(0, pts.size() - 1, 2):
			var bx: int = clampi(int(MapRng.jround(float(pts[i]))) >> 1, 0, RW - 1)
			near.append(clampi(int(MapRng.jround(float(pts[i + 1]))) >> 1, 0, RH - 1) * RW + bx)
	var bad: int = 0
	for j: int in near:
		for dz: int in range(-BakeWildMask.PATH_BLOCKS + 1, BakeWildMask.PATH_BLOCKS):
			for dx: int in range(-BakeWildMask.PATH_BLOCKS + 1, BakeWildMask.PATH_BLOCKS):
				var x: int = j % RW + dx
				var z: int = floori(j / float(RW)) + dz
				bad += 1 if x >= 0 and x < RW and z >= 0 and z < RH and (mask[z * RW + x] & 1) != 0 else 0
	TestFixtures.check(res, "no wild block within 4 blocks of a trail or rail", near.size() > 100 and bad == 0,
		"%d bad around %d samples" % [bad, near.size()])


static func _wild_bytes(res: Dictionary, mask: PackedByteArray) -> void:
	var legal: int = 0
	for v: int in LEGAL: legal += mask.count(v)
	TestFixtures.check(res, "bytes are only 0, 2, 4, 10 or 11", legal == mask.size(),
		"%d illegal bytes" % (mask.size() - legal))
	TestFixtures.check(res, "wild blocks exist, each also land and loose", mask.count(11) > 0 and mask.count(1) == 0,
		str(mask.count(11)))
	var stray: int = 0
	for v: int in 256: stray += mask.count(v) if (v & 9) == 1 else 0
	TestFixtures.check(res, "loose is a superset of wild: no wild byte lacks the loose bit", stray == 0,
		"%d stray bytes" % stray)


static func _coast_blocks(res: Dictionary, mask: PackedByteArray) -> void:
	var lv: PackedByteArray = _bytes(res, "block_level")
	var river: PackedByteArray = _bytes(res, "river_mask")
	if lv.is_empty() or river.is_empty():
		TestFixtures.check(res, "block_level and river_mask load", false, "missing or wrong size")
		return
	var hits: PackedInt32Array = PackedInt32Array()
	var j: int = mask.find(4)
	while j >= 0 and hits.size() < 60000:
		hits.append(j)
		j = mask.find(4, j + 1)
	var wet: int = 0
	for h: int in hits:
		wet += 1 if lv.is_empty() or lv[h] > MapConst.LEVEL_WATER else 0
	var far: int = 0
	var span: int = BakeWildMask.COAST_BLOCKS
	for k: int in range(0, hits.size(), maxi(1, floori(hits.size() / 1500.0))):
		var seen: bool = false
		for dz: int in range(-span, span + 1):
			for dx: int in range(-span, span + 1):
				var x: int = hits[k] % RW + dx
				var z: int = floori(hits[k] / float(RW)) + dz
				var q: int = z * RW + x
				seen = seen or (x >= 0 and x < RW and z >= 0 and z < RH and lv[q] >= MapConst.LEVEL_SHORE and river[q] == 0)
		far += 0 if seen else 1
	TestFixtures.check(res, "coast blocks are water within 8 blocks of land", not hits.is_empty() and wet == 0 and far == 0,
		"%d dry, %d without land near, of %d" % [wet, far, hits.size()])


static func _bits_at_reads(res: Dictionary, mask: PackedByteArray) -> void:
	var at: Callable = func(j: int) -> Vector2: return Vector2((j % RW) * 2 + 1, floori(j / float(RW)) * 2 + 1)
	var ok: bool = true
	for v: int in [11, 10, 2, 4, 0]:
		var j: int = mask.find(v)
		ok = ok and j >= 0 and _bits_at(mask, at.call(j)) == v
	TestFixtures.check(res, "bits_at reads the byte of the block", ok, "")
	var edge: bool = _bits_at(mask, Vector2(-50.0, -50.0)) == mask[0]
	edge = edge and _bits_at(mask, Vector2(1e6, 1e6)) == mask[mask.size() - 1]
	var small: int = _bits_at(PackedByteArray([1, 2]), Vector2.ZERO)
	TestFixtures.check(res, "bits_at clamps and rejects a wrong size", edge and small == 0, "")
	var sv: Variant = MapTestFixtures.json(B + "settlements.json")
	var rows: Array = (sv as Dictionary).get("settlements", []) if sv is Dictionary else []
	var wild: int = 0
	for row: Dictionary in rows:
		wild += _bits_at(mask, Vector2(float(row["x"]), float(row["z"]))) & BakeWildMask.BIT_WILD
	TestFixtures.check(res, "no settlement centre is wild", not rows.is_empty() and wild == 0, "%d wild centres" % wild)
