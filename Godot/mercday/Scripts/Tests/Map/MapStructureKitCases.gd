class_name MapStructureKitCases extends RefCounted
#PixelKitWalls kit cases: ids, textures, deterministic emit, vertex layout; MapStructureLayerCases runs them.


static func run_all(res: Dictionary) -> void:
	_wall_ids(res)
	_kit_textures(res)
	_emit_deterministic(res)
	_no_flame_texture(res)
	_vertex_layout(res)
static func _wall_ids(res: Dictionary) -> void:
	var ids: PackedStringArray = PixelKitWalls.ids()
	var sorted: Array = Array(ids)
	sorted.sort()
	var empty: Array[String] = []
	for id: String in ids:
		if PixelKitWalls.parts(id).is_empty():
			empty.append(id)
	TestFixtures.check(res, "PixelKitWalls ids equal IDS: 17, sorted, unique, every kit has parts",
		ids == PixelKitWalls.IDS and ids.size() == 17 and Array(ids) == sorted and sorted.size() == _uniq(sorted)
		and empty.is_empty(), "%s empty %s" % [ids, empty])
static func _uniq(a: Array) -> int:
	var seen: Dictionary = {}
	for v: Variant in a:
		seen[v] = true
	return seen.size()
static func _tex_ids(id: String) -> Array[String]:
	var out: Array[String] = []
	for p: PixelPart in PixelKitWalls.parts(id):
		for face: Variant in p.tex:
			if p.tex[face] is Dictionary:
				out.append(String((p.tex[face] as Dictionary).get("id", "")))
	return out
static func _kit_textures(res: Dictionary) -> void:
	var atlas: PixelAtlas = PixelAtlas.load_default()
	var bad: Array[String] = []
	for id: String in PixelKitWalls.ids():
		for t: String in _tex_ids(id):
			if not PixelKitWalls.TEXTURES.has(t) or atlas == null or not atlas.has_entry(StringName(t)):
				bad.append("%s texture %s" % [id, t])
	TestFixtures.check(res, "every kit texture is in TEXTURES and in the atlas", atlas != null and bad.is_empty(),
		TestFixtures.detail(bad, 17, "kits"))
static func _arrays(id: String, tilt: float, pitch: float) -> Array:
	var b: PixelMeshBuilder = PixelKitWalls.new_builder()
	PixelKitWalls.emit(b, id, Vector3(100.0, 20.0, 60.0), 1.0, 0.0, tilt, pitch)
	return b.commit().surface_get_arrays(0) if b.vertex_count() > 0 else []
static func _emit_deterministic(res: Dictionary) -> void:
	var bad: Array[String] = []
	for c: Array in [["gw_tower", 0.0, 0.0], ["pal_3", 0.1, 0.03]]:
		var a: Array = _arrays(c[0], c[1], c[2])
		var b: Array = _arrays(c[0], c[1], c[2])
		var same: bool = not a.is_empty() and a.size() == b.size()
		for i: int in mini(a.size(), b.size()):
			same = same and a[i] == b[i]
		if not same:
			bad.append(String(c[0]))
	TestFixtures.check(res, "emit of gw_tower and pal_3 twice gives identical commit arrays", bad.is_empty(), str(bad))
static func _no_flame_texture(res: Dictionary) -> void:
	var bad: Array[String] = []
	for t: String in _tex_ids("gw_brazier"):
		if t.contains("fire") or t.contains("flame"):
			bad.append("brazier texture " + t)
	var civic: PackedStringArray = PixelKitBuilder.ids()
	civic.append_array(PixelKitBuilder.building_ids())
	for id: String in PixelKitWalls.ids():
		if civic.has(id):
			bad.append("shared id " + id)
	TestFixtures.check(res, "gw_brazier has no flame texture; no wall kit id is a PixelKitBuilder id", bad.is_empty(),
		str(bad))
static func _seg(fy: float) -> Array:
	var b: PixelMeshBuilder = PixelKitWalls.new_builder()
	PixelKitWalls.emit(b, "gw_seg", Vector3(40.0, 10.0, 40.0), fy)
	return b.commit().surface_get_arrays(0) if b.vertex_count() > 0 else []
static func _near_tint(c: Color, tints: Array[Color]) -> bool:
	for t: Color in tints:
		if absf(t.r - c.r) <= 0.01 and absf(t.g - c.g) <= 0.01 and absf(t.b - c.b) <= 0.01:
			return true
	return false
static func _vertex_layout(res: Dictionary) -> void:
	var atlas: PixelAtlas = PixelAtlas.load_default()
	if atlas == null:
		TestFixtures.check(res, "vertex layout of gw_seg", false, "atlas missing")
		return
	var tints: Array[Color] = [Color.WHITE]
	for p: PixelPart in PixelKitWalls.parts("gw_seg"):
		if not p.tint_color.is_empty():
			tints.append(Color.html(p.tint_color))
	var stone: Rect2i = atlas.rect_of(&"stone_tile")
	var plain: Rect2i = atlas.rect_of(&"plain_white")
	var spans: Array[float] = []
	var bad: Array[String] = []
	var tiles: int = 0
	for fy: float in [1.0, 2.0]:
		var a: Array = _seg(fy)
		var span: float = 0.0
		spans.append(span)
		if a.is_empty():
			bad.append("no mesh at fy %.0f" % fy)
			continue
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var c0: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
		var c1: PackedByteArray = a[Mesh.ARRAY_CUSTOM1]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		for v: int in cols.size():
			if not _near_tint(cols[v], tints) or c0[4 * v] != 0 or c0[4 * v + 1] != 0 or c0[4 * v + 2] != 0 or c0[4 * v + 3] > 7:
				bad.append("fy %.0f vertex %d colour or tag" % [fy, v])
				break
		for q: int in cols.size() >> 2:
			var o: int = 32 * q
			var rect: Rect2i = Rect2i(int(c1.decode_half(o)), int(c1.decode_half(o + 2)), int(c1.decode_half(o + 4)),
				int(c1.decode_half(o + 6)))
			if rect == stone:
				tiles += 1
				span += maxf(maxf(uv[4 * q].y, uv[4 * q + 1].y), maxf(uv[4 * q + 2].y, uv[4 * q + 3].y)) \
					- minf(minf(uv[4 * q].y, uv[4 * q + 1].y), minf(uv[4 * q + 2].y, uv[4 * q + 3].y))
			elif rect != plain:
				bad.append("fy %.0f quad %d rect %s" % [fy, q, rect])
		spans[spans.size() - 1] = span
	TestFixtures.check(res, "gw_seg colours are part tints, tags clean, stone_tile rect exact, v span grows with fy",
		bad.is_empty() and tiles > 0 and spans.size() == 2 and spans[1] > spans[0],
		"spans %s tiles %d; %s" % [spans, tiles, str(bad)])
