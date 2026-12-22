@tool
class_name MapTrailPatch
extends RefCounted

#Guild paths over the baked trails: a patched copy of the trail mask for the terrain carve and of the palette index
#image the terrain shader reads, so a path shows like a baked trail. Baked files are never written.

const PALETTE_FILE: String = "palette_table.json"

static var _trail: PackedByteArray = PackedByteArray()
static var _cells: Image = null
static var _slots: Dictionary = {}
static var _revision: int = 0
#Block indices the standing patch painted.
static var _painted: PackedInt32Array = PackedInt32Array()
#Sorted block indices the last raising apply or clear changed.
static var _changed: PackedInt32Array = PackedInt32Array()


#Raised by a clear that removes a standing patch and by an apply that leaves one standing; an idle clear, or an apply
#that paints nothing while nothing stands, keeps it.
static func revision() -> int:
	return _revision


#Sorted block indices painted by the last raising apply plus those the clear before it restored, or those the last
#raising clear restored; an idle clear, or an apply that paints nothing while nothing stands, keeps the list.
static func changed_blocks() -> PackedInt32Array:
	return _changed


#Paints the cells of every link ([bx, by, trail code] flat) in the trail palette; returns the bbox in blocks
#(an empty Rect2i when nothing was painted). With no patch standing, the blocks the preceding clear restored count as
#changed too.
static func apply(links: Array) -> Rect2i:
	var prior: PackedInt32Array = _changed if _cells == null and _painted.is_empty() else _painted
	clear()
	var res: Rect2i = _paint(links)
	if _cells != null or not _painted.is_empty():
		_revision += 1
	_changed = _union(prior, _painted)
	return res


#Sorted indices found in a or b, each once.
static func _union(a: PackedInt32Array, b: PackedInt32Array) -> PackedInt32Array:
	var seen: Dictionary = {}
	for j: int in a:
		seen[j] = true
	for j: int in b:
		seen[j] = true
	var out: PackedInt32Array = PackedInt32Array(seen.keys())
	out.sort()
	return out


static func _paint(links: Array) -> Rect2i:
	var base_trail: Image = MapData.baked_image(&"trail_mask")
	var base_cells: Image = MapData.cell_color()
	if links.is_empty() or base_trail == null or base_cells == null or base_trail.get_size() != base_cells.get_size():
		return Rect2i()
	var w: int = base_trail.get_width()
	var h: int = base_trail.get_height()
	_trail = base_trail.get_data()
	var idx: PackedByteArray = base_cells.get_data()
	var slots: Dictionary = _slot_table()
	var names: PackedStringArray = _class_names(slots)
	var all: Rect2i = Rect2i()
	for lk: Variant in links:
		var cells: Array = (lk as Dictionary).get("cells", []) as Array
		if cells.size() < 3:
			continue
		var lo: Vector2i = Vector2i(w, h)
		var hi: Vector2i = Vector2i(-1, -1)
		for k: int in range(0, cells.size() - 2, 3):
			var b: Vector2i = Vector2i(int(cells[k]), int(cells[k + 1]))
			if b.x >= 0 and b.y >= 0 and b.x < w and b.y < h:
				lo = lo.min(b)
				hi = hi.max(b)
		if hi.x < lo.x:
			continue
		lo = (lo - Vector2i(RouteTrailColor.BLUR_R, RouteTrailColor.BLUR_R)).max(Vector2i.ZERO)
		hi = (hi + Vector2i(RouteTrailColor.BLUR_R, RouteTrailColor.BLUR_R)).min(Vector2i(w - 1, h - 1))
		var cw: int = hi.x - lo.x + 1
		var ch: int = hi.y - lo.y + 1
		var trail: PackedByteArray = PackedByteArray()
		trail.resize(cw * ch)
		var crop: PackedByteArray = PackedByteArray()
		crop.resize(cw * ch)
		for y: int in ch:
			for x: int in cw:
				crop[y * cw + x] = idx[(lo.y + y) * w + lo.x + x]
		var groups: PackedByteArray = RouteLand.groups(_land_only(crop), names)
		for k: int in range(0, cells.size() - 2, 3):
			var b: Vector2i = Vector2i(int(cells[k]), int(cells[k + 1])) - lo
			if b.x >= 0 and b.y >= 0 and b.x < cw and b.y < ch and _trail[(b.y + lo.y) * w + b.x + lo.x] == RoutePaint.NONE:
				trail[b.y * cw + b.x] = int(cells[k + 2])
		RouteTrailColor.apply(crop, trail, groups, slots, cw)
		for y: int in ch:
			for x: int in cw:
				var j: int = (lo.y + y) * w + lo.x + x
				idx[j] = crop[y * cw + x]
				if trail[y * cw + x] != RoutePaint.NONE:
					_trail[j] = trail[y * cw + x]
					_painted.append(j)
		var r: Rect2i = Rect2i(lo, hi - lo + Vector2i.ONE)
		all = r if not all.has_area() else all.merge(r)
	if not all.has_area():
		_trail = PackedByteArray()
		_painted = PackedInt32Array()
		return Rect2i()
	_cells = Image.create_from_data(w, h, false, base_cells.get_format(), idx)
	_upload(_cells)
	return all


#Restores the baked trail mask and palette index image.
static func clear() -> void:
	var was: bool = _cells != null
	if was or not _painted.is_empty():
		_revision += 1
		_changed = _union(_painted, PackedInt32Array())
	_trail = PackedByteArray()
	_cells = null
	_painted = PackedInt32Array()
	if was:
		_upload(MapData.cell_color())


static func active() -> bool:
	return _cells != null


#Trail mask bytes with the paths painted, or the baked bytes while no path stands; empty without a bake.
static func trail_bytes() -> PackedByteArray:
	if not _trail.is_empty():
		return _trail
	var img: Image = MapData.baked_image(&"trail_mask")
	return img.get_data() if img != null else PackedByteArray()


#Trail code at block b with the paths painted.
static func trail_at(b: Vector2i) -> int:
	var img: Image = MapData.baked_image(&"trail_mask")
	if img == null or b.x < 0 or b.y < 0 or b.x >= img.get_width() or b.y >= img.get_height():
		return RoutePaint.NONE
	return _trail[b.y * img.get_width() + b.x] if not _trail.is_empty() else img.get_pixel(b.x, b.y).r8


#Palette index at block b with the paths painted.
static func cell_at(b: Vector2i) -> int:
	var img: Image = _cells if _cells != null else MapData.cell_color()
	if img == null or b.x < 0 or b.y < 0 or b.x >= img.get_width() or b.y >= img.get_height():
		return 0
	return img.get_pixel(b.x, b.y).r8


static func _upload(img: Image) -> void:
	var tex: ImageTexture = MapData.cell_index_texture() as ImageTexture
	if tex != null and img != null and Vector2i(tex.get_width(), tex.get_height()) == img.get_size():
		tex.update(img)


#Palette json class names by class id; the table maps a name to id * 4 + 1.
static func _class_names(table: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var classes: Dictionary = table.get("classes", {}) as Dictionary
	for cname: Variant in classes:
		var id: int = (int(classes[cname]) - 1) >> 2
		if id < 0:
			continue
		if out.size() <= id:
			out.resize(id + 1)
		out[id] = String(cname)
	return out


#Land tone indices kept, every other index unmatched.
static func _land_only(crop: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = crop.duplicate()
	for j: int in out.size():
		if out[j] > RouteLand.MAX_INDEX or (out[j] & 3) == 3:
			out[j] = RouteLand.NO_GROUP
	return out


static func _slot_table() -> Dictionary:
	if _slots.is_empty():
		var table: Variant = MapData.read_json(MapData.BAKED_DIR + PALETTE_FILE)
		_slots = table as Dictionary if table is Dictionary else {}
	return _slots
