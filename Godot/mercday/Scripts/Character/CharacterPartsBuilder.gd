@tool
class_name CharacterPartsBuilder extends RefCounted

#Builds the parts library from the RPG Maker SV generator folders: one sheet per part (base at x 0,
#mask twin at x 576), deduped gradient palettes, parts_index.json, keep import twins, and a copy of the
#item icon atlases with their index.
#K bodies of a pack with no M body carry "align": per reference pack, per frame eye offsets the baker shifts parts by.
#Align x comes from the skull-top center (head width a few rows under its top), align y from the eye center.

const CELL: Vector2i = Vector2i(576, 384)
const SOURCE_DIR: String = "U:/Game Design/MyProjects/MercManager/Art/RPG Maker/Character"
const ITEMS_DIR: String = "U:/Game Design/MyProjects/MercManager/Art/RPG Maker Atlases/Items"
const ITEMS_INDEX: String = "U:/Game Design/MyProjects/MercManager/Art/RPG Maker Atlases/atlas_index_items.json"
const KEEP_IMPORT: String = "[remap]\n\nimporter=\"keep\"\n"
const NAME_PATTERN: String = "^([A-Za-z0-9]+)_([FMKU])_SV_(.+)_p(\\d+)$"
const SLOTS: Array[String] = ["body", "ears", "beast_ears", "tail", "wings", "facial_mark", "hair_front",
	"hair_back", "beard", "clothing1", "clothing2", "cloak1", "cloak2", "hat", "headband", "mask", "glasses",
	"neck", "accessory", "attach_back", "attach_front", "attach_face", "attach_ears"]
const SLOT_FOLDERS: Dictionary = {
	"body": "Body/Body", "ears": "Body/Ears", "beast_ears": "Body/Beast Ears", "tail": "Body/Tail",
	"wings": "Body/Wings", "facial_mark": "Body/Facial Mark", "attach_back": "Body/Attach Back",
	"attach_front": "Body/Attach Front", "attach_face": "Body/Attach Face", "attach_ears": "Body/Attach Ears",
	"hair_front": "Hair/Hair Front",
	"hair_back": "Hair/Hair Back", "beard": "Hair/Beard", "clothing1": "Clothing/Clothing 1",
	"clothing2": "Clothing/Clothing 2", "cloak1": "Clothing/Cloak 1", "cloak2": "Clothing/Cloak 2",
	"hat": "Clothing/Hat", "headband": "Clothing/Headband and Horns", "mask": "Clothing/Mask",
	"glasses": "Clothing/Glasses", "neck": "Clothing/Neck", "accessory": "Clothing/Other Accessory",
}
const KEY_GROUPS: Dictionary = {
	"249,193,157": "skin", "44,128,203": "eyes", "252,203,10": "hair", "79,65,60": "hair",
	"100,87,82": "hair", "184,146,197": "hair", "211,206,199": "hair", "230,214,189": "hair",
	"250,249,249": "hair", "250,250,240": "eye_white",
}
const PALETTE_SOURCES: Dictionary = {
	"skin": ["HC9_grad_skin.png"], "hair": ["MZ_grad_hair.png"], "eyes": ["MZ_grad_eyes.png"],
	"common": ["MZ_grad_common.png", "MZ_gradients.png"],
}
const NEAR_WHITE: int = 247
const WHITE_PX: int = -1
const WHITE_RGB: int = 0xFFFFFF
#RGB distance within which a leftover mask key folds into the part's nearest real key.
const STRAY_FOLD: int = 64
#Two name families of a slot fold into one when a same-gender pair of frame 0 alphas overlaps this much (IoU).
const SHAPE_FOLD: float = 0.85
#Slots whose families also fold across genders within one pack, by bounding-box aligned shape plus color.
const CROSS_FOLD_SLOTS: Array[String] = ["facial_mark"]
const CROSS_IOU: float = 0.6
const CROSS_COLOR: float = 0.6
const FRAME: Vector2i = Vector2i(64, 64)
const SOLID_ALPHA: int = 128
const GRID: Vector2i = Vector2i(9, 6)
const REF_PACK: String = "MZ"

static var _pop16: PackedByteArray = PackedByteArray()


static func build(source_dir: String, items_dir: String, items_index: String,
		out_dir: String = "res://Art/Character/Parts", items_out: String = "res://Art/Items/Atlases") -> Dictionary:
	var started: int = Time.get_ticks_msec()
	var errors: Array[String] = []
	var out_abs: String = ProjectSettings.globalize_path(out_dir)
	var counts: Dictionary = {}
	var parts: Array[Dictionary] = []
	var masked: int = 0
	var shapes: Dictionary = {}
	var crosses: Dictionary = {}
	var name_re: RegEx = RegEx.create_from_string(NAME_PATTERN)
	var bodies: Dictionary = {}
	var eye_cache: Dictionary = {}
	for slot: String in SLOTS:
		var dir_path: String = source_dir.path_join(SLOT_FOLDERS[slot])
		DirAccess.make_dir_recursive_absolute(out_abs.path_join(slot))
		var tally: Dictionary = {}
		var emitted: Array[Array] = []
		if not DirAccess.dir_exists_absolute(dir_path):
			errors.append("missing folder %s" % SLOT_FOLDERS[slot])
			counts[slot] = tally
			continue
		var files: PackedStringArray = DirAccess.get_files_at(dir_path)
		files.sort()
		for f: String in files:
			var stem: String = f.get_basename()
			if f.get_extension().to_lower() != "png" or f.contains("(1)") or stem.ends_with("_c"):
				continue
			var m: RegExMatch = name_re.search(stem)
			if m == null:
				errors.append("bad name %s/%s" % [slot, f])
				continue
			var base: Image = _load_rgba(dir_path.path_join(f))
			if base == null:
				errors.append("bad base %s/%s" % [slot, f])
				continue
			var mask: Image = null
			var mask_path: String = dir_path.path_join(stem + "_c.png")
			if FileAccess.file_exists(mask_path):
				mask = _load_rgba(mask_path)
				if mask == null:
					errors.append("bad mask %s/%s" % [slot, stem + "_c.png"])
			var pack: String = m.get_string(1)
			var gender: String = m.get_string(2)
			if slot == CharacterParts.BODY_SLOT and mask != null:
				bodies[stem] = [base, mask]
			if _emit(slot, stem, pack, gender, base, mask, out_abs, parts, shapes, crosses, tally, errors):
				masked += 1 if mask != null else 0
				if gender == "M":
					emitted.append([stem, pack, base, mask])
		if slot == "beard":
			for e: Array in emitted:
				var pack: String = String(e[1])
				if not eye_cache.has(pack):
					eye_cache[pack] = _pack_offsets(bodies, pack, errors)
				var offsets: Array[Vector2i] = eye_cache[pack]
				if offsets.is_empty():
					continue
				var k_mask: Image = shift_frames(e[3], offsets) if e[3] != null else null
				if _emit(slot, _k_stem(String(e[0])), pack, "K", shift_frames(e[2], offsets), k_mask, out_abs, parts,
						shapes, crosses, tally, errors):
					masked += 1 if k_mask != null else 0
		counts[slot] = tally
	_add_align(bodies, parts, errors)
	var fold: Dictionary = _fold_index(parts, shapes, crosses)
	var palettes: Dictionary = _write_palettes(source_dir.path_join("Palettes"), out_abs, errors)
	_write_index(out_abs, parts, palettes, errors)
	var items: int = _copy_items(items_dir, items_index, ProjectSettings.globalize_path(items_out), errors)
	return {"ok": errors.is_empty(), "parts": parts.size(), "masked": masked, "counts": counts,
		"folds": fold["folds"], "splits": fold["splits"], "palettes": palettes, "items": items, "errors": errors,
		"seconds": float(Time.get_ticks_msec() - started) / 1000.0}


#Composes, saves and indexes one part sheet from raw CELL images; false when the save failed.
static func _emit(slot: String, stem: String, pack: String, gender: String, base: Image, mask: Image, out_abs: String,
		parts: Array[Dictionary], shapes: Dictionary, crosses: Dictionary, tally: Dictionary, errors: Array[String]) -> bool:
	var regions: Array = []
	var sheet: Image = Image.create_empty(CELL.x * 2, CELL.y, false, Image.FORMAT_RGBA8)
	sheet.blit_rect(base, Rect2i(Vector2i.ZERO, CELL), Vector2i.ZERO)
	if mask != null:
		var clean: Image = _fold_strays(base, _clean_mask(mask))
		regions = _regions(base, clean)
		sheet.blit_rect(clean, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x, 0))
	var rel: String = slot.path_join(stem + ".png")
	if not save_png(sheet, out_abs.path_join(rel), errors):
		return false
	shapes[stem] = frame_bits(base)
	if slot in CROSS_FOLD_SLOTS:
		crosses[stem] = cross_signature(base)
	parts.append({"id": stem, "slot": slot, "pack": pack, "gender": gender, "file": rel, "has_mask": mask != null,
		"regions": regions})
	tally[gender] = int(tally.get(gender, 0)) + 1
	return true


#The id with its first gender token _M_ turned to _K_.
static func _k_stem(stem: String) -> String:
	var at: int = stem.find("_M_")
	return stem if at < 0 else stem.substr(0, at) + "_K_" + stem.substr(at + 3)


#K minus M eye offsets of a pack from its lowest sorted M and K body stems; empty when either is missing.
static func _pack_offsets(bodies: Dictionary, pack: String, errors: Array[String]) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	var pair: Array[String] = []
	for g: String in ["M", "K"]:
		var stems: Array = _body_stems(bodies, pack, g)
		if stems.is_empty():
			return none
		pair.append(String(stems[0]))
	var mc: Array = _eye_centers(bodies[pair[0]][0], bodies[pair[0]][1])
	var kc: Array = _eye_centers(bodies[pair[1]][0], bodies[pair[1]][1])
	var eyed: bool = false
	for f: int in range(mc.size()):
		eyed = eyed or (mc[f] != null and kc[f] != null)
	if not eyed:
		errors.append("no eyes %s" % pack)
	return _offsets_from(mc, kc)


#Sorted body stems of one pack and gender.
static func _body_stems(bodies: Dictionary, pack: String, gender: String) -> Array:
	var prefix: String = "%s_%s_SV_body_" % [pack, gender]
	var stems: Array = bodies.keys().filter(func(k: String) -> bool: return k.begins_with(prefix))
	stems.sort()
	return stems


#Writes "align" on each K body of a pack with no M body: {pack R: [[x, y] per frame]}, its align_offsets against the
#lowest K body of every pack R holding both an M and a K body.
static func _add_align(bodies: Dictionary, parts: Array[Dictionary], errors: Array[String]) -> void:
	var name_re: RegEx = RegEx.create_from_string(NAME_PATTERN)
	var packs: Array[String] = []
	for stem: String in bodies:
		var pack: String = name_re.search(stem).get_string(1)
		if not pack in packs:
			packs.append(pack)
	packs.sort()
	var refs: Dictionary = {}
	var targets: Array[String] = []
	for pack: String in packs:
		var ks: Array = _body_stems(bodies, pack, "K")
		if ks.is_empty():
			continue
		if _body_stems(bodies, pack, "M").is_empty():
			for k: String in ks:
				targets.append(k)
		else:
			var ref: Array = bodies[ks[0]]
			refs[pack] = _anchors(ref[0], ref[1])
	var by_id: Dictionary = {}
	for p: Dictionary in parts:
		by_id[String(p["id"])] = p
	for stem: String in targets:
		if not by_id.has(stem):
			continue
		var kc: Array = _anchors(bodies[stem][0], bodies[stem][1])
		if kc.all(func(c: Variant) -> bool: return c == null):
			errors.append("no eyes %s" % stem)
			continue
		var align: Dictionary = {}
		for r: String in refs:
			var pairs: Array = []
			for o: Vector2i in _offsets_from(refs[r], kc):
				pairs.append([o.x, o.y])
			align[r] = pairs
		(by_id[stem] as Dictionary)["align"] = align


#Per frame (band * 9 + column) K minus M eye-center offsets; an eyeless frame takes its band's most common offset,
#then the most common over all eyed frames, then zero.
static func eye_offsets(m_base: Image, m_mask: Image, k_base: Image, k_mask: Image) -> Array[Vector2i]:
	return _offsets_from(_eye_centers(m_base, m_mask), _eye_centers(k_base, k_mask))


#Per frame offsets of a body against a reference body: x from the skull centers, y from the eye centers.
static func align_offsets(ref_base: Image, ref_mask: Image, base: Image, mask: Image) -> Array[Vector2i]:
	return _offsets_from(_anchors(ref_base, ref_mask), _anchors(base, mask))


#Per frame Vector2(skull center x, eye center y), null when the frame has no eyes or no solid pixel.
static func _anchors(base: Image, mask: Image) -> Array:
	var eyes: Array = _eye_centers(base, mask)
	var skulls: Array = _skull_centers(base)
	var out: Array = []
	for f: int in range(eyes.size()):
		var ok: bool = eyes[f] != null and skulls[f] != null
		out.append(Vector2(float(skulls[f]), (eyes[f] as Vector2).y) if ok else null)
	return out


#Per frame the midpoint x of the leftmost and rightmost solid pixels over rows top + 2 .. top + 7, top being the
#frame's first solid row; null for an empty frame.
static func _skull_centers(base: Image) -> Array:
	var data: PackedByteArray = base.get_data()
	var cols: int = GRID.x
	var out: Array = []
	for f: int in range(GRID.x * GRID.y):
		var origin: Vector2i = Vector2i(f % cols, floori(float(f) / cols)) * FRAME
		var top: int = -1
		var lo: int = FRAME.x
		var hi: int = -1
		for y: int in range(FRAME.y):
			if top >= 0 and y > top + 7:
				break
			for x: int in range(FRAME.x):
				if data[((origin.y + y) * CELL.x + origin.x + x) * 4 + 3] < SOLID_ALPHA:
					continue
				if top < 0:
					top = y
				if y >= top + 2:
					lo = mini(lo, x)
					hi = maxi(hi, x)
		out.append((lo + hi) * 0.5 if hi >= 0 else null)
	return out


#Per frame the bbox center of solid base pixels under a visible eyes-key mask pixel, else null.
static func _eye_centers(base: Image, mask: Image) -> Array:
	var bdata: PackedByteArray = base.get_data()
	var mdata: PackedByteArray = mask.get_data()
	var cols: int = GRID.x
	var out: Array = []
	for f: int in range(GRID.x * GRID.y):
		var origin: Vector2i = Vector2i(f % cols, floori(float(f) / cols)) * FRAME
		var lo: Vector2i = FRAME
		var hi: Vector2i = Vector2i(-1, -1)
		for y: int in range(FRAME.y):
			for x: int in range(FRAME.x):
				var i: int = ((origin.y + y) * CELL.x + origin.x + x) * 4
				if mdata[i] == 44 and mdata[i + 1] == 128 and mdata[i + 2] == 203 and mdata[i + 3] > 0 \
						and bdata[i + 3] >= SOLID_ALPHA:
					lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
					hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
		out.append(Vector2(lo + hi) * 0.5 if hi.x >= 0 else null)
	return out


static func _offsets_from(mc: Array, kc: Array) -> Array[Vector2i]:
	var cols: int = GRID.x
	var raw: Array = []
	var eyed: Array[Vector2i] = []
	for f: int in range(mc.size()):
		if mc[f] == null or kc[f] == null:
			raw.append(null)
			continue
		var d: Vector2 = (kc[f] as Vector2) - (mc[f] as Vector2)
		var o: Vector2i = Vector2i(roundi(d.x), roundi(d.y))
		raw.append(o)
		eyed.append(o)
	var fallback: Vector2i = _most_common(eyed)
	var out: Array[Vector2i] = []
	for f: int in range(raw.size()):
		if raw[f] != null:
			out.append(raw[f])
			continue
		var band: Array[Vector2i] = []
		var start: int = f - f % cols
		for j: int in range(start, start + cols):
			if raw[j] != null:
				band.append(raw[j])
		out.append(_most_common(band) if not band.is_empty() else fallback)
	return out


#Most frequent offset, ties to the smallest by (y, x); zero when empty.
static func _most_common(list: Array[Vector2i]) -> Vector2i:
	var tally: Dictionary = {}
	for o: Vector2i in list:
		tally[o] = int(tally.get(o, 0)) + 1
	var best: Vector2i = Vector2i.ZERO
	var best_n: int = 0
	for o: Vector2i in tally:
		var n: int = int(tally[o])
		if n > best_n or (n == best_n and (o.y < best.y or (o.y == best.y and o.x < best.x))):
			best = o
			best_n = n
	return best


#A transparent CELL copy with each frame moved by its offset, clipped to its own frame cell.
static func shift_frames(img: Image, offsets: Array[Vector2i]) -> Image:
	var out: Image = Image.create_empty(CELL.x, CELL.y, false, Image.FORMAT_RGBA8)
	var cols: int = GRID.x
	for f: int in range(offsets.size()):
		var o: Vector2i = offsets[f]
		var size: Vector2i = FRAME - o.abs()
		if size.x <= 0 or size.y <= 0:
			continue
		var origin: Vector2i = Vector2i(f % cols, floori(float(f) / cols)) * FRAME
		out.blit_rect(img, Rect2i(origin + Vector2i(maxi(0, -o.x), maxi(0, -o.y)), size),
			origin + Vector2i(maxi(0, o.x), maxi(0, o.y)))
	return out


#Rows of a gradient sheet, each 256 wide; drops a row equal to the last kept one and near-white separators.
static func gradient_rows(img: Image) -> Array[PackedColorArray]:
	var src: Image = img.duplicate() as Image
	src.convert(Image.FORMAT_RGBA8)
	var rows: Array[PackedColorArray] = []
	for y: int in src.get_height():
		var row: PackedColorArray = PackedColorArray()
		row.resize(src.get_width())
		var white: bool = true
		for x: int in src.get_width():
			var c: Color = src.get_pixel(x, y)
			row[x] = c
			if c.r8 < NEAR_WHITE or c.g8 < NEAR_WHITE or c.b8 < NEAR_WHITE:
				white = false
		if white or (not rows.is_empty() and rows.back() == row):
			continue
		rows.append(row)
	return rows


#Frame 0 (the FRAME cell at 0,0) of an RGBA8 image as one bit per pixel, set where alpha >= SOLID_ALPHA.
static func frame_bits(img: Image) -> PackedInt64Array:
	var words := PackedInt64Array()
	words.resize((FRAME.x * FRAME.y) >> 6)
	var data: PackedByteArray = img.get_region(Rect2i(Vector2i.ZERO, FRAME)).get_data()
	for i: int in range(FRAME.x * FRAME.y):
		if data[i * 4 + 3] >= SOLID_ALPHA:
			words[i >> 6] = words[i >> 6] | (1 << (i & 63))
	return words


static func bit_count(words: PackedInt64Array) -> int:
	var total: int = 0
	for w: int in words:
		total += _popcount(w)
	return total


static func _popcount(word: int) -> int:
	if _pop16.is_empty():
		_pop16.resize(65536)
		for i: int in range(1, 65536):
			_pop16[i] = _pop16[i >> 1] + (i & 1)
	return _pop16[word & 0xFFFF] + _pop16[(word >> 16) & 0xFFFF] + _pop16[(word >> 32) & 0xFFFF] \
		+ _pop16[(word >> 48) & 0xFFFF]


static func _shared_bits(a: PackedInt64Array, b: PackedInt64Array) -> int:
	var total: int = 0
	for i: int in range(mini(a.size(), b.size())):
		total += _popcount(a[i] & b[i])
	return total


#Frame 0 solid pixels moved so their bounding box starts at (0,0): {"bits", "count", "hist" {rgb >> 5 key: count}}.
static func cross_signature(img: Image) -> Dictionary:
	var data: PackedByteArray = img.get_region(Rect2i(Vector2i.ZERO, FRAME)).get_data()
	var min_x: int = FRAME.x
	var min_y: int = FRAME.y
	for y: int in FRAME.y:
		for x: int in FRAME.x:
			if data[(y * FRAME.x + x) * 4 + 3] >= SOLID_ALPHA:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
	var words := PackedInt64Array()
	words.resize((FRAME.x * FRAME.y) >> 6)
	var hist: Dictionary = {}
	var count: int = 0
	for y: int in FRAME.y:
		for x: int in FRAME.x:
			var i: int = (y * FRAME.x + x) * 4
			if data[i + 3] < SOLID_ALPHA:
				continue
			var k: int = (y - min_y) * FRAME.x + x - min_x
			words[k >> 6] = words[k >> 6] | (1 << (k & 63))
			var key: int = ((data[i] >> 5) << 6) | ((data[i + 1] >> 5) << 3) | (data[i + 2] >> 5)
			hist[key] = int(hist.get(key, 0)) + 1
			count += 1
	return {"bits": words, "count": count, "hist": hist}


#True when two cross signatures fold: counts within 40% of the larger, aligned IoU and color overlap at the bars.
static func cross_fold(a: Dictionary, b: Dictionary) -> bool:
	var ca: int = int(a["count"])
	var cb: int = int(b["count"])
	var big: int = maxi(ca, cb)
	if big == 0 or absi(ca - cb) * 10 > big * 4:
		return false
	var both: int = _shared_bits(a["bits"], b["bits"])
	if float(both) / float(ca + cb - both) < CROSS_IOU:
		return false
	var ha: Dictionary = a["hist"]
	var hb: Dictionary = b["hist"]
	var shared: int = 0
	for key: int in ha:
		shared += mini(int(ha[key]), int(hb.get(key, 0)))
	return float(shared) / float(big) >= CROSS_COLOR


#Solid in both over solid in either; 0 when neither has a pixel.
static func shape_iou(a: PackedInt64Array, b: PackedInt64Array) -> float:
	var both: int = _shared_bits(a, b)
	var either: int = bit_count(a) + bit_count(b) - both
	return float(both) / float(either) if either > 0 else 0.0


#members: [{"id", "gender", "family" (starting family), "bits" (frame_bits)}] of one slot. Families joined by a
#same-gender pair at SHAPE_FOLD or more take the name family of their lowest id. Returns {id: family} for moved ids.
#With cross, members holding "pack" and "cross" (cross_signature) also join any-gender pairs of one pack by cross_fold.
static func fold_families(members: Array[Dictionary], cross: bool = false) -> Dictionary:
	var parent: Dictionary = {}
	var counts := PackedInt32Array()
	var by_gender: Dictionary = {}
	for i: int in range(members.size()):
		var m: Dictionary = members[i]
		parent[String(m["family"])] = String(m["family"])
		counts.append(bit_count(m["bits"]))
		var g: String = String(m["gender"])
		if not by_gender.has(g):
			by_gender[g] = PackedInt32Array()
		var list: PackedInt32Array = by_gender[g]
		list.append(i)
		by_gender[g] = list
	for g: String in by_gender:
		var list: PackedInt32Array = by_gender[g]
		for x: int in range(list.size()):
			var i: int = list[x]
			for y: int in range(x + 1, list.size()):
				var j: int = list[y]
				var fa: String = _root(parent, String(members[i]["family"]))
				var fb: String = _root(parent, String(members[j]["family"]))
				var big: int = maxi(counts[i], counts[j])
				if fa == fb or big == 0 or absi(counts[i] - counts[j]) * 10 > big:
					continue
				var both: int = _shared_bits(members[i]["bits"], members[j]["bits"])
				if float(both) / float(counts[i] + counts[j] - both) >= SHAPE_FOLD:
					parent[fa] = fb
	if cross:
		for i: int in range(members.size()):
			if not members[i].has("cross"):
				continue
			for j: int in range(i + 1, members.size()):
				if not members[j].has("cross") or String(members[i]["pack"]) != String(members[j]["pack"]):
					continue
				var fa: String = _root(parent, String(members[i]["family"]))
				var fb: String = _root(parent, String(members[j]["family"]))
				if fa != fb and cross_fold(members[i]["cross"], members[j]["cross"]):
					parent[fa] = fb
	var lowest: Dictionary = {}
	for m: Dictionary in members:
		var r: String = _root(parent, String(m["family"]))
		if not lowest.has(r) or String(m["id"]) < String((lowest[r] as Dictionary)["id"]):
			lowest[r] = m
	var out: Dictionary = {}
	for m: Dictionary in members:
		var fam: String = String((lowest[_root(parent, String(m["family"]))] as Dictionary)["family"])
		if fam != String(m["family"]):
			out[String(m["id"])] = fam
	return out


static func _root(parent: Dictionary, fam: String) -> String:
	while String(parent[fam]) != fam:
		parent[fam] = parent[parent[fam]]
		fam = String(parent[fam])
	return fam


#Shape fold from the PartOverrides.tsv families (else name families); slots follow the overrides, body and excluded
#skip. Writes "family" on parts whose final family is not their name family.
#Returns {"folds": {slot: name families folded away}, "splits": override family rows honoured}.
static func _fold_index(parts: Array[Dictionary], shapes: Dictionary, crosses: Dictionary = {}) -> Dictionary:
	var overrides: Dictionary = _overrides()
	var by_slot: Dictionary = {}
	var by_id: Dictionary = {}
	var splits: int = 0
	for p: Dictionary in parts:
		var id: String = String(p["id"])
		by_id[id] = p
		var row: Dictionary = overrides.get(id, {})
		var slot: String = String(row.get("slot", p["slot"]))
		if slot == CharacterParts.BODY_SLOT or slot == CharacterParts.EXCLUDED_SLOT or not shapes.has(id):
			continue
		if not by_slot.has(slot):
			var fresh: Array[Dictionary] = []
			by_slot[slot] = fresh
		if row.has("family"):
			splits += 1
		var members: Array[Dictionary] = by_slot[slot]
		var member: Dictionary = {"id": id, "gender": String(p["gender"]), "pack": String(p["pack"]),
			"family": String(row.get("family", CharacterParts.name_family(id))), "bits": shapes[id]}
		if crosses.has(id):
			member["cross"] = crosses[id]
		members.append(member)
	var folds: Dictionary = {}
	for slot: String in by_slot:
		var members: Array[Dictionary] = by_slot[slot]
		var changed: Dictionary = fold_families(members, slot in CROSS_FOLD_SLOTS)
		var gone: Dictionary = {}
		for m: Dictionary in members:
			var id: String = String(m["id"])
			var fam: String = String(changed.get(id, m["family"]))
			if fam != CharacterParts.name_family(id):
				(by_id[id] as Dictionary)["family"] = fam
			if changed.has(id):
				gone[CharacterParts.name_family(id)] = true
		folds[slot] = gone.size()
	return {"folds": folds, "splits": splits}


#Non-empty slot and family cells of PartOverrides.tsv: {id: {"slot": s, "family": f}}, empty cells absent.
static func _overrides() -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(CharacterParts.OVERRIDES_FILE):
		return out
	var lines: PackedStringArray = FileAccess.get_file_as_string(CharacterParts.OVERRIDES_FILE).split("\n")
	for i: int in range(1, lines.size()):
		var cells: PackedStringArray = lines[i].split("\t")
		var row: Dictionary = {}
		if cells.size() > 1 and not cells[1].strip_edges().is_empty():
			row["slot"] = cells[1].strip_edges()
		if cells.size() > 2 and not cells[2].strip_edges().is_empty():
			row["family"] = cells[2].strip_edges()
		if not row.is_empty():
			out[cells[0].strip_edges()] = row
	return out


static func _load_rgba(path: String) -> Image:
	var img: Image = Image.load_from_file(path)
	if img == null or img.is_empty() or img.get_size() != CELL:
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


#Transparent mask pixels read as white (no recolor).
static func _clean_mask(mask: Image) -> Image:
	var px: PackedInt32Array = mask.get_data().to_int32_array()
	var changed: bool = false
	for i: int in px.size():
		if (px[i] >> 24) & 0xFF == 0:
			px[i] = WHITE_PX
			changed = true
	if not changed:
		return mask
	return Image.create_from_data(CELL.x, CELL.y, false, Image.FORMAT_RGBA8, px.to_byte_array())


#A key whose every visible pixel copies the base color is an unpainted leftover. When the part has real keys it
#folds into the nearest one if that key is shared or within STRAY_FOLD, else it turns white.
static func _fold_strays(base: Image, mask: Image) -> Image:
	var bpx: PackedInt32Array = base.get_data().to_int32_array()
	var mpx: PackedInt32Array = mask.get_data().to_int32_array()
	var copies: Dictionary = {}
	for i: int in mpx.size():
		var rgb: int = mpx[i] & WHITE_RGB
		if rgb == WHITE_RGB or (bpx[i] >> 24) & 0xFF == 0:
			continue
		copies[rgb] = bool(copies.get(rgb, true)) and (bpx[i] & WHITE_RGB) == rgb
	var real: Array[int] = []
	var strays: Array[int] = []
	for rgb: int in copies:
		if copies[rgb] and not KEY_GROUPS.has(_key_text(rgb)):
			strays.append(rgb)
		else:
			real.append(rgb)
	if strays.is_empty() or real.is_empty():
		return mask
	var target: Dictionary = {}
	for rgb: int in strays:
		var near: int = real[0]
		for r: int in real:
			if _dist_sq(r, rgb) < _dist_sq(near, rgb):
				near = r
		var fold: bool = KEY_GROUPS.has(_key_text(near)) or _dist_sq(near, rgb) <= STRAY_FOLD * STRAY_FOLD
		target[rgb] = near if fold else WHITE_RGB
	for i: int in mpx.size():
		var rgb: int = mpx[i] & WHITE_RGB
		if target.has(rgb):
			mpx[i] = (mpx[i] & ~WHITE_RGB) | int(target[rgb])
	return Image.create_from_data(CELL.x, CELL.y, false, Image.FORMAT_RGBA8, mpx.to_byte_array())


static func _key_text(rgb: int) -> String:
	return "%d,%d,%d" % [rgb & 0xFF, (rgb >> 8) & 0xFF, (rgb >> 16) & 0xFF]


static func _dist_sq(a: int, b: int) -> int:
	var total: int = 0
	for shift: int in [0, 8, 16]:
		var d: int = ((a >> shift) & 0xFF) - ((b >> shift) & 0xFF)
		total += d * d
	return total


#Non-white mask keys under visible base pixels, most pixels first.
static func _regions(base: Image, mask: Image) -> Array:
	var bpx: PackedInt32Array = base.get_data().to_int32_array()
	var mpx: PackedInt32Array = mask.get_data().to_int32_array()
	var tally: Dictionary = {}
	for i: int in mpx.size():
		var rgb: int = mpx[i] & WHITE_RGB
		if rgb == WHITE_RGB or (bpx[i] >> 24) & 0xFF == 0:
			continue
		tally[rgb] = int(tally.get(rgb, 0)) + 1
	var keys: Array = tally.keys()
	keys.sort_custom(func(a: int, b: int) -> bool: return tally[a] > tally[b] or (tally[a] == tally[b] and a < b))
	var out: Array = []
	for k: int in keys:
		out.append({"key": [k & 0xFF, (k >> 8) & 0xFF, (k >> 16) & 0xFF], "group": KEY_GROUPS.get(_key_text(k), "common")})
	return out


static func _write_palettes(pal_dir: String, out_abs: String, errors: Array[String]) -> Dictionary:
	var info: Dictionary = {}
	DirAccess.make_dir_recursive_absolute(out_abs.path_join("palettes"))
	for group: String in PALETTE_SOURCES:
		var rows: Array[PackedColorArray] = []
		for f: String in PALETTE_SOURCES[group]:
			var img: Image = Image.load_from_file(pal_dir.path_join(f))
			if img == null or img.is_empty():
				errors.append("bad palette %s" % f)
				continue
			for row: PackedColorArray in gradient_rows(img):
				if rows.is_empty() or rows.back() != row:
					rows.append(row)
		if rows.is_empty():
			continue
		var out: Image = Image.create_empty(256, rows.size(), false, Image.FORMAT_RGBA8)
		for y: int in rows.size():
			for x: int in 256:
				out.set_pixel(x, y, rows[y][mini(x, rows[y].size() - 1)])
		var rel: String = "palettes/%s.png" % group
		if save_png(out,out_abs.path_join(rel), errors):
			info[group] = {"file": rel, "rows": rows.size()}
	return info


#One part per line so the committed index diffs cleanly.
static func _write_index(out_abs: String, parts: Array[Dictionary], palettes: Dictionary,
		errors: Array[String]) -> void:
	var lines: PackedStringArray = PackedStringArray()
	for p: Dictionary in parts:
		lines.append(" " + JSON.stringify(p, "", false))
	var head: String = "{\"version\": 1, \"cell\": [%d, %d], \"frame\": [64, 64], \"grid\": [9, 6],\n" % [CELL.x, CELL.y]
	head += " \"slots\": %s,\n \"palettes\": %s,\n \"overrides_folded\": true,\n \"parts\": [\n" % [
		JSON.stringify(SLOTS), JSON.stringify(palettes, "", false)]
	var text: String = head + ",\n".join(lines) + "\n]}\n"
	var fa: FileAccess = FileAccess.open(out_abs.path_join("parts_index.json"), FileAccess.WRITE)
	if fa == null:
		errors.append("cannot write parts_index.json")
		return
	fa.store_string(text)
	fa.close()


static func _copy_items(items_dir: String, items_index: String, items_out: String, errors: Array[String]) -> int:
	var copied: int = 0
	var root_out: String = items_out.path_join(items_dir.get_file())
	var pending: Array[String] = [""]
	while not pending.is_empty():
		var rel: String = pending.pop_back()
		var src: String = items_dir.path_join(rel)
		DirAccess.make_dir_recursive_absolute(root_out.path_join(rel))
		for d: String in DirAccess.get_directories_at(src):
			pending.append(rel.path_join(d))
		for f: String in DirAccess.get_files_at(src):
			if f.get_extension().to_lower() != "png":
				continue
			var dst: String = root_out.path_join(rel).path_join(f)
			if DirAccess.copy_absolute(src.path_join(f), dst) != OK:
				errors.append("cannot copy %s" % rel.path_join(f))
				continue
			_write_keep(dst, errors)
			copied += 1
	if DirAccess.copy_absolute(items_index, items_out.path_join(items_index.get_file())) != OK:
		errors.append("cannot copy %s" % items_index.get_file())
	return copied


static func save_png(img: Image, path: String, errors: Array[String]) -> bool:
	if img.save_png(path) != OK:
		errors.append("cannot save %s" % path)
		return false
	return _write_keep(path, errors)


static func _write_keep(path: String, errors: Array[String]) -> bool:
	var fa: FileAccess = FileAccess.open(path + ".import", FileAccess.WRITE)
	if fa == null:
		errors.append("cannot write %s.import" % path)
		return false
	fa.store_string(KEEP_IMPORT)
	fa.close()
	return true
