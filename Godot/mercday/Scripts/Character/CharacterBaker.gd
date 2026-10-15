@tool
class_name CharacterBaker extends RefCounted

#Bakes a CharacterAppearance into one 9x6 SV sheet: each part recolored by its gradient rows, layered back to front.
#Attachment slots (CharacterParts.ATTACH_SLOTS) draw the body's attachments, never a rolled part.
#A rolled part of another pack than the body moves per frame by CharacterParts.align_between: the body's align
#offsets, else the negated align of the part pack's own body against the body's pack.
#Part sheets hold 64x64 frames (part space); a baked frame is HEADROOM rows taller above them (bake space).

const LAYER_ORDER: Array[String] = ["wings", "cloak1", "tail", "attach_back", "body", "facial_mark", "clothing1",
	"clothing2", "cloak2", "attach_front", "neck", "hair_back", "ears", "attach_ears", "beard", "attach_face", "hair_front",
	"beast_ears", "glasses", "mask", "accessory", "headband", "hat"]
#Layers cut away above the hat top edge in every column and frame band: hair, headbands and all ears sit under it.
const HAT_SLOT: String = "hat"
const HAT_CLIPPED: Array[String] = ["hair_back", "hair_front", "headband", "ears", "beast_ears", "attach_ears"]
const HAT_ALPHA: int = 128
#Under a hood or full helm (is_hood) these layers, rolled or attached, are not drawn; the rest of HAT_CLIPPED keeps the clip.
const HOOD_HIDDEN: Array[String] = ["hair_back", "ears", "beast_ears", "attach_ears"]
#is_hood side boxes on frame 0, from the reference body's eye row and head sides at that row (sprites face left).
const HOOD_FRONT_X: Vector2i = Vector2i(-2, 4)
const HOOD_BACK_X: Vector2i = Vector2i(-4, 2)
const HOOD_ROWS: Vector2i = Vector2i(-4, 6)
const HOOD_MIN_SIDE: int = 12
#A scarf or bandana covers only the back of the head; this many back box pixels make a hood on their own.
const HOOD_MIN_BACK: int = 64
const HOOD_FALLBACK_BODY: String = "MZ_M_SV_body_p01"
const EYES_KEY: int = 0x2C80CB
const SKIN_KEY: int = 0xF9C19D
const FRAME_ROWS: int = 6
const HEADROOM: int = 8
const PART_CELL: Vector2i = CharacterPartsBuilder.CELL
const PART_FRAME: int = 64
const FRAME_SIZE: Vector2i = Vector2i(64, 64 + HEADROOM)
const SHEET_SIZE: Vector2i = Vector2i(CharacterPartsBuilder.CELL.x, FRAME_SIZE.y * FRAME_ROWS)
const MOTION_FRAMES: int = 3
const TEXTURE_CAP: int = 256
const WHITE_KEY: int = CharacterPartsBuilder.WHITE_RGB

static var _textures: Dictionary = {}
static var _hat_tops: Dictionary = {}
static var _hoods: Dictionary = {}


static func bake_sheet(app: CharacterAppearance) -> Image:
	return bake_rect(app, Rect2i(Vector2i.ZERO, SHEET_SIZE))


static func bake_frame(app: CharacterAppearance, col: int, row: int) -> Image:
	return bake_rect(app, Rect2i(Vector2i(col, row) * FRAME_SIZE, FRAME_SIZE))


static func bake_rect(app: CharacterAppearance, rect: Rect2i) -> Image:
	var area: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, SHEET_SIZE))
	if not area.has_area():
		push_error("CharacterBaker: rect %s is outside the sheet" % rect)
		return null
	var out: Image = Image.create_empty(area.size.x, area.size.y, false, Image.FORMAT_RGBA8)
	if app == null:
		return out
	var body_id: String = app.part_id(CharacterParts.BODY_SLOT)
	var hat_id: String = app.part_id(HAT_SLOT)
	var tops: PackedInt32Array = _tops_on(hat_id, body_id) if not hat_id.is_empty() else PackedInt32Array()
	var hooded: bool = not hat_id.is_empty() and is_hood(hat_id)
	var attached: Array[String] = CharacterParts.attachments(body_id)
	for slot: String in LAYER_ORDER:
		var attach: bool = slot in CharacterParts.ATTACH_SLOTS
		for part_id: String in (_attached_in(attached, slot, hooded) if attach else _slot_ids(app, slot, hooded)):
			var offsets: Array[Vector2i] = []
			if not attach:
				offsets = CharacterParts.align_between(part_id, body_id)
			var pair: Array[Image] = _pair_on(part_id, offsets, area)
			if pair.is_empty() or pair[0] == null:
				continue
			var mask: Image = pair[1] if pair.size() > 1 else null
			var rows: Dictionary = _attach_rows(app, part_id) if attach else _rows_for(app, part_id)
			var layer: Image = recolor(pair[0], mask, area, rows)
			if not tops.is_empty() and slot in HAT_CLIPPED:
				layer = clip_under_hat(layer, area, tops)
			out.blend_rect(layer, Rect2i(Vector2i.ZERO, area.size), Vector2i.ZERO)
	return out


#[base, mask or null] of the part placed in bake space over the frames area touches; empty when the part has no base.
static func _pair_on(part_id: String, offsets: Array[Vector2i], area: Rect2i) -> Array[Image]:
	var placed: Array[Image] = []
	var pair: Array[Image] = CharacterParts.load_pair(part_id)
	if pair.is_empty() or pair[0] == null:
		return placed
	placed.append(place(pair[0], offsets, area))
	placed.append(place(pair[1] if pair.size() > 1 else null, offsets, area))
	return placed


#A part sheet in bake space: each 64x64 part frame lands HEADROOM rows down its bake cell, moved by offsets[f], and
#is clipped to that cell. Only frames whose cell meets area are drawn.
static func place(img: Image, offsets: Array[Vector2i], area: Rect2i) -> Image:
	if img == null:
		return null
	var src: Image = img
	if src.get_format() != Image.FORMAT_RGBA8:
		src = img.duplicate() as Image
		src.convert(Image.FORMAT_RGBA8)
	var out: Image = Image.create_empty(SHEET_SIZE.x, SHEET_SIZE.y, false, Image.FORMAT_RGBA8)
	var cols: int = PART_CELL.x / PART_FRAME
	for f: int in range(cols * FRAME_ROWS):
		var at: Vector2i = Vector2i(f % cols, floori(f / float(cols)))
		var cell: Rect2i = Rect2i(at * FRAME_SIZE, FRAME_SIZE)
		if not cell.intersects(area):
			continue
		var shift: Vector2i = offsets[f] if f < offsets.size() else Vector2i.ZERO
		var dest: Rect2i = Rect2i(cell.position + Vector2i(0, HEADROOM) + shift, Vector2i.ONE * PART_FRAME)
		var kept: Rect2i = dest.intersection(cell)
		if kept.has_area():
			out.blit_rect(src, Rect2i(at * PART_FRAME + kept.position - dest.position, kept.size), kept.position)
	return out


#Hat tops on the body: from the hat placed with align_between offsets (cached under hat|body) for another pack's hat.
static func _tops_on(hat_id: String, body_id: String) -> PackedInt32Array:
	var offsets: Array[Vector2i] = CharacterParts.align_between(hat_id, body_id)
	if offsets.is_empty():
		return hat_tops(hat_id)
	var cache_key: String = hat_id + "|" + body_id
	if not _hat_tops.has(cache_key):
		_hat_tops[cache_key] = _placed_tops(hat_id, offsets)
	return _hat_tops[cache_key]


static func _placed_tops(hat_id: String, offsets: Array[Vector2i]) -> PackedInt32Array:
	var pair: Array[Image] = CharacterParts.load_pair(hat_id)
	var base: Image = pair[0] if not pair.is_empty() else null
	return tops_of(place(base, offsets, Rect2i(Vector2i.ZERO, SHEET_SIZE)))


static func _slot_ids(app: CharacterAppearance, slot: String, hooded: bool) -> Array[String]:
	var ids: Array[String] = []
	var part_id: String = app.part_id(slot)
	if not part_id.is_empty() and not (hooded and slot in HOOD_HIDDEN):
		ids.append(part_id)
	return ids


#The body's attachments of one slot in id order; none for a HOOD_HIDDEN slot under a hood.
static func _attached_in(attached: Array[String], slot: String, hooded: bool) -> Array[String]:
	var ids: Array[String] = []
	if hooded and slot in HOOD_HIDDEN:
		return ids
	for id: String in attached:
		if String(CharacterParts.part(id).get("slot", "")) == slot:
			ids.append(id)
	return ids


#idle_only bakes just the motion 0 frames (all a portrait shows) into an otherwise empty sheet, about 1/18 the work.
static func texture(app: CharacterAppearance, idle_only: bool = false) -> ImageTexture:
	var cache_key: String = "%s|%s" % [app.cache_key(), "idle" if idle_only else "sheet"]
	if _textures.has(cache_key):
		return _textures[cache_key]
	var tex: ImageTexture = ImageTexture.create_from_image(_idle_sheet(app) if idle_only else bake_sheet(app))
	_textures[cache_key] = tex
	if _textures.size() > TEXTURE_CAP:
		_textures.erase(_textures.keys()[0])
	return tex


static func reset() -> void:
	_textures.clear()
	_hat_tops.clear()
	_hoods.clear()


#A PartOverrides.tsv hood cell decides first; else frame 0 of the hat covers both head sides at ear height, or the
#back side alone heavily, over the reference body of its pack and gender.
static func is_hood(hat_id: String) -> bool:
	if _hoods.has(hat_id):
		return _hoods[hat_id]
	var forced: int = CharacterParts.hood_override(hat_id)
	var hood: bool = forced == 1 if forced != -1 else _hood_shape(hat_id)
	_hoods[hat_id] = hood
	return hood


static func _hood_shape(hat_id: String) -> bool:
	var hat_pair: Array[Image] = CharacterParts.load_pair(hat_id)
	var body_pair: Array[Image] = CharacterParts.load_pair(reference_body(hat_id))
	if hat_pair.is_empty() or hat_pair[0] == null or body_pair.size() < 2 or body_pair[1] == null:
		return false
	var head: Vector3i = _head_sides(body_pair[0], body_pair[1])
	if head.x < 0:
		return false
	var rows: Vector2i = Vector2i(head.x + HOOD_ROWS.x, head.x + HOOD_ROWS.y)
	var front: int = _solid_in(hat_pair[0], Vector2i(head.y + HOOD_FRONT_X.x, head.y + HOOD_FRONT_X.y), rows)
	var back: int = _solid_in(hat_pair[0], Vector2i(head.z + HOOD_BACK_X.x, head.z + HOOD_BACK_X.y), rows)
	return (front >= HOOD_MIN_SIDE and back >= HOOD_MIN_SIDE) or back >= HOOD_MIN_BACK


#The first indexed body of the hat's pack and gender, else the first body fitting its gender, else the fallback.
static func reference_body(hat_id: String) -> String:
	var hat: Dictionary = CharacterParts.part(hat_id)
	var gender: String = String(hat.get("gender", ""))
	var bodies: Array[Dictionary] = CharacterParts.parts(CharacterParts.BODY_SLOT, gender)
	for b: Dictionary in bodies:
		if String(b.get("pack", "")) == String(hat.get("pack", "")) and String(b.get("gender", "")) == gender:
			return String(b.get("id", ""))
	return String(bodies[0].get("id", "")) if not bodies.is_empty() else HOOD_FALLBACK_BODY


#Frame 0 of a body: (eye center row, leftmost skin column at that row, rightmost skin column); x -1 when no eyes.
static func _head_sides(base: Image, mask: Image) -> Vector3i:
	var lo: int = PART_FRAME
	var hi: int = -1
	for y: int in range(PART_FRAME):
		for x: int in range(PART_FRAME):
			if _keyed(base, mask, x, y) == EYES_KEY:
				lo = mini(lo, y)
				hi = maxi(hi, y)
	if hi < 0:
		return Vector3i(-1, -1, -1)
	var ey: int = floori((lo + hi) / 2.0)
	var x0: int = -1
	var x1: int = -1
	for x: int in range(PART_FRAME):
		if _keyed(base, mask, x, ey) == SKIN_KEY:
			x1 = x
			if x0 < 0:
				x0 = x
	return Vector3i(ey if x0 >= 0 else -1, x0, x1)


#The mask key under a solid base pixel, else -1.
static func _keyed(base: Image, mask: Image, x: int, y: int) -> int:
	var m: Color = mask.get_pixel(x, y)
	if m.a8 == 0 or base.get_pixel(x, y).a8 < CharacterPartsBuilder.SOLID_ALPHA:
		return -1
	return (m.r8 << 16) | (m.g8 << 8) | m.b8


static func _solid_in(img: Image, xs: Vector2i, ys: Vector2i) -> int:
	var count: int = 0
	for y: int in range(maxi(ys.x, 0), mini(ys.y, PART_FRAME - 1) + 1):
		for x: int in range(maxi(xs.x, 0), mini(xs.y, PART_FRAME - 1) + 1):
			if img.get_pixel(x, y).a8 >= CharacterPartsBuilder.SOLID_ALPHA:
				count += 1
	return count


#Per frame band and sheet column (index band * sheet width + x), the bake y of the hat's topmost solid pixel; -1 for none.
static func hat_tops(hat_id: String) -> PackedInt32Array:
	if _hat_tops.has(hat_id):
		return _hat_tops[hat_id]
	var none: Array[Vector2i] = []
	var tops: PackedInt32Array = _placed_tops(hat_id, none)
	_hat_tops[hat_id] = tops
	return tops


static func tops_of(hat: Image) -> PackedInt32Array:
	var tops := PackedInt32Array()
	tops.resize(SHEET_SIZE.x * FRAME_ROWS)
	tops.fill(-1)
	if hat == null:
		return tops
	var img: Image = hat
	if img.get_format() != Image.FORMAT_RGBA8:
		img = hat.duplicate() as Image
		img.convert(Image.FORMAT_RGBA8)
	var width: int = mini(img.get_width(), SHEET_SIZE.x)
	var height: int = mini(img.get_height(), SHEET_SIZE.y)
	var px: PackedByteArray = img.get_data()
	for band: int in range(FRAME_ROWS):
		for x: int in range(width):
			for y: int in range(band * FRAME_SIZE.y, mini((band + 1) * FRAME_SIZE.y, height)):
				if px[(y * img.get_width() + x) * 4 + 3] >= HAT_ALPHA:
					tops[band * SHEET_SIZE.x + x] = y
					break
	for band: int in range(FRAME_ROWS):
		for cell_x: int in range(0, SHEET_SIZE.x, FRAME_SIZE.x):
			_fill_to_hat_edge(tops, band * SHEET_SIZE.x + cell_x)
	return tops


#In one frame cell, a column with no hat pixel takes the top of the nearest hat column (the smaller y on a tie).
static func _fill_to_hat_edge(tops: PackedInt32Array, start: int) -> void:
	var cell: PackedInt32Array = tops.slice(start, start + FRAME_SIZE.x)
	var hat_cols: Array[int] = []
	for x: int in range(FRAME_SIZE.x):
		if cell[x] != -1:
			hat_cols.append(x)
	if hat_cols.is_empty():
		return
	for x: int in range(FRAME_SIZE.x):
		if cell[x] != -1:
			continue
		var best_dist: int = FRAME_SIZE.x
		var best_top: int = -1
		for hx: int in hat_cols:
			var dist: int = absi(hx - x)
			if dist < best_dist or (dist == best_dist and cell[hx] < best_top):
				best_dist = dist
				best_top = cell[hx]
		tops[start + x] = best_top


#layer covers area of the sheet; its pixels above the hat top of their column and band turn transparent.
static func clip_under_hat(layer: Image, area: Rect2i, tops: PackedInt32Array) -> Image:
	var px: PackedByteArray = layer.get_data()
	var w: int = layer.get_width()
	var end_y: int = area.position.y + layer.get_height()
	var last_band: int = mini(floori((end_y - 1) / float(FRAME_SIZE.y)), FRAME_ROWS - 1)
	for band: int in range(floori(area.position.y / float(FRAME_SIZE.y)), last_band + 1):
		var from_y: int = maxi(band * FRAME_SIZE.y, area.position.y)
		for lx: int in range(w):
			var top: int = tops[band * SHEET_SIZE.x + area.position.x + lx]
			for sy: int in range(from_y, mini(top, end_y)):
				px[((sy - area.position.y) * w + lx) * 4 + 3] = 0
	return Image.create_from_data(w, layer.get_height(), false, Image.FORMAT_RGBA8, px)


static func _idle_sheet(app: CharacterAppearance) -> Image:
	var out: Image = Image.create_empty(SHEET_SIZE.x, SHEET_SIZE.y, false, Image.FORMAT_RGBA8)
	var strip: Image = bake_rect(app, Rect2i(0, 0, FRAME_SIZE.x * MOTION_FRAMES, FRAME_SIZE.y))
	out.blit_rect(strip, Rect2i(Vector2i.ZERO, strip.get_size()), Vector2i.ZERO)
	return out


static func _rows_for(app: CharacterAppearance, part_id: String) -> Dictionary:
	var rows: Dictionary = {}
	for region: Dictionary in CharacterParts.part(part_id).get("regions", []):
		var key_text: String = CharacterAppearance.region_key(region.get("key", []))
		var entry: Dictionary = app.region_row(part_id, key_text)
		if key_text.is_empty() or entry.is_empty():
			continue
		var row: Image = CharacterParts.palette_row(String(entry["group"]), int(entry["row"]))
		if row != null:
			rows[key_text] = row
	return rows


#An attachment has no element: its shared group regions take the body's shared rows and the rest stay as drawn.
static func _attach_rows(app: CharacterAppearance, part_id: String) -> Dictionary:
	var rows: Dictionary = {}
	for region: Dictionary in CharacterParts.part(part_id).get("regions", []):
		var key_text: String = CharacterAppearance.region_key(region.get("key", []))
		var group: String = String(region.get("group", CharacterParts.DEFAULT_GROUP))
		if key_text.is_empty() or not app.shared_colors.has(group):
			continue
		var row: Image = CharacterParts.palette_row(group, int(app.shared_colors[group]))
		if row != null:
			rows[key_text] = row
	return rows


#Returns the rect of base as RGBA8 with every masked pixel replaced from its region's 256x1 gradient row.
static func recolor(base: Image, mask: Image, rect: Rect2i, rows: Dictionary) -> Image:
	var out: Image = base.get_region(rect)
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	if mask == null or rows.is_empty():
		return out
	var keys: Image = mask.get_region(rect)
	if keys.get_format() != Image.FORMAT_RGBA8:
		keys.convert(Image.FORMAT_RGBA8)
	var ramps: Dictionary = {}
	var flipped: Dictionary = {}
	for key_text: String in rows:
		var rgb: PackedStringArray = key_text.split(",")
		if rgb.size() < 3:
			continue
		var packed: int = (int(rgb[0]) << 16) | (int(rgb[1]) << 8) | int(rgb[2])
		var ramp: Image = (rows[key_text] as Image).duplicate() as Image
		ramp.convert(Image.FORMAT_RGBA8)
		if ramp.get_width() != 256 or ramp.get_height() != 1:
			ramp.resize(256, 1, Image.INTERPOLATE_NEAREST)
		ramps[packed] = ramp.get_data()
		#Rows run dark to light or light to dark; a row lighter at x 0 than at x 255 is indexed by 1 - lum.
		flipped[packed] = ramp.get_pixel(0, 0).get_luminance() > ramp.get_pixel(255, 0).get_luminance()
	var px: PackedByteArray = out.get_data()
	var mk: PackedByteArray = keys.get_data()
	var i: int = 0
	var n: int = px.size()
	while i < n:
		if px[i + 3] != 0 and mk[i + 3] >= 128:
			var packed: int = (mk[i] << 16) | (mk[i + 1] << 8) | mk[i + 2]
			if packed != WHITE_KEY and ramps.has(packed):
				var sum: float = 0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2]
				var x: int = clampi(roundi(255.0 - sum if flipped[packed] else sum), 0, 255)
				var ramp_data: PackedByteArray = ramps[packed]
				px[i] = ramp_data[x * 4]
				px[i + 1] = ramp_data[x * 4 + 1]
				px[i + 2] = ramp_data[x * 4 + 2]
		i += 4
	return Image.create_from_data(out.get_width(), out.get_height(), false, Image.FORMAT_RGBA8, px)
