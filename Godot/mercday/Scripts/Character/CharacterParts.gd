@tool
class_name CharacterParts extends RefCounted

#Read side of the parts library CharacterPartsBuilder writes: the index, parts by slot and body gender,
#base/mask image pairs and palette gradient rows, all cached.

const ROOT: String = "res://Art/Character/Parts"
const INDEX_FILE: String = "parts_index.json"
const CELL: Vector2i = CharacterPartsBuilder.CELL
const PAIR_CAP: int = 64
const DEFAULT_GROUP: String = "common"
#Color tables for an element's common regions by size rank (equip1 = largest); all share the common palette.
const EQUIP_GROUPS: Array[String] = ["equip1", "equip2", "equip3", "equip4", "equip5"]
#U parts fit adult bodies only; kid sheets use their own proportions.
const UNISEX_FITS: Array[String] = ["F", "M"]
#Ids are PACK_GENDER_SV_name; a family is the id with the gender token replaced by this, scoped to a slot.
const FAMILY_TOKEN: String = "X"
const CLOAK_BACK: String = "Cloak1"
const CLOAK_FRONT: String = "Cloak2"
const CLOAK_FRONT_SLOT: String = "cloak2"
#Custom colors appended after a palette's base rows: {"skin": ["#rrggbb", ...], ...}
const CUSTOM_COLORS_FILE: String = "res://Resources/Appearance/custom_colors.json"
const OVERRIDES_FILE: String = "res://Resources/Appearance/PartOverrides.tsv"
#Override slot for parts never rolled or shown (the idle frame is empty).
const EXCLUDED_SLOT: String = "excluded"
const BODY_SLOT: String = "body"
#Slots never rolled or stored: their parts bake with every body of their pack and gender at the slot's depth.
const ATTACH_SLOTS: Array[String] = ["attach_back", "attach_front", "attach_face", "attach_ears"]
const EYES_GROUP: String = "eyes"
#Mask key colours of the eyes and skin regions.
const EYES_KEY: Array = [44, 128, 203]
const SKIN_KEY: Array = [249, 193, 157]
#Eye whites: pure white body pixels near the eyes key, masked in memory with a key no part file uses.
const EYE_WHITE_GROUP: String = "eye_white"
const EYE_WHITE_KEY: Array = [250, 250, 240]
const EYE_WHITE_RADIUS: int = 2
#White, ivory, pale grey, pale yellow, bloodshot pink, black, blood red, gold, pale green, pale violet.
const EYE_WHITE_COLORS: PackedColorArray = [Color8(255, 255, 255), Color8(255, 250, 235), Color8(225, 225, 232),
	Color8(250, 240, 190), Color8(255, 215, 215), Color8(20, 20, 25), Color8(160, 30, 30), Color8(235, 190, 60),
	Color8(210, 245, 215), Color8(225, 210, 245)]
const ALIGN_FALLBACK_PACK: String = CharacterPartsBuilder.REF_PACK

static var _index: Dictionary = {}
static var _by_id: Dictionary = {}
static var _by_slot: Dictionary = {}
static var _pairs: Dictionary = {}
static var _pair_order: Array[String] = []
static var _palettes: Dictionary = {}
static var _rows: Dictionary = {}
static var _row_colors: Dictionary = {}
static var _families: Dictionary = {}
static var _family_lookup: Dictionary = {}
static var _custom: Dictionary = {}
static var _custom_loaded: bool = false
static var _attachments: Dictionary = {}
static var _align_pack: Dictionary = {}
static var _align_part: Dictionary = {}
static var _pack_bodies: Dictionary = {}


static func index() -> Dictionary:
	if not _index.is_empty():
		return _index
	var path: String = ROOT.path_join(INDEX_FILE)
	if not FileAccess.file_exists(path):
		push_warning("CharacterParts: missing %s" % path)
		return _index
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_warning("CharacterParts: %s does not parse" % path)
		return _index
	_index = parsed as Dictionary
	for p: Dictionary in _index.get("parts", []):
		for r: Dictionary in p.get("regions", []):
			var key: Array = r.get("key", [0, 0, 0]) as Array
			r["key"] = [int(key[0]), int(key[1]), int(key[2])]
		if String(p.get("slot", "")) == BODY_SLOT:
			_add_eye_white_region(p)
		_by_id[String(p.get("id", ""))] = p
	_apply_overrides()
	for g: String in (_index.get("palettes", {}) as Dictionary).keys():
		var pal: Dictionary = _index["palettes"][g]
		pal["rows"] = int(pal.get("rows", 0))
	return _index


#PartOverrides.tsv rows (id, slot, family, hood) move a part to another slot or family; an empty cell keeps the built value.
#A hood cell of TRUE or FALSE overrides CharacterBaker.is_hood for that hat.
#Slot EXCLUDED_SLOT takes the part out of every real slot.
#Family cells apply at build time once the index says overrides_folded.
static func _apply_overrides() -> void:
	var slots: Array = _index.get("slots", []) as Array
	var folded: bool = bool(_index.get("overrides_folded", false))
	for row: Dictionary in read_overrides():
		var id: String = row["id"]
		var slot: String = row["slot"]
		var fam: String = row["family"]
		var hood: String = String(row["hood"]).to_upper()
		if not _by_id.has(id):
			push_warning("CharacterParts: override %s names no part" % id)
			continue
		if not slot.is_empty() and slot != EXCLUDED_SLOT and not (slot in slots):
			push_warning("CharacterParts: override %s names unknown slot %s" % [id, slot])
			continue
		var p: Dictionary = _by_id[id]
		if not slot.is_empty():
			p["slot"] = slot
		if not fam.is_empty() and not folded:
			p["family"] = fam
		if hood == "TRUE" or hood == "FALSE":
			p["hood"] = hood == "TRUE"
		elif not hood.is_empty():
			push_warning("CharacterParts: override %s hood cell %s is not TRUE or FALSE" % [id, hood])


#PartOverrides.tsv rows in file order past the header, blank lines skipped: {"id", "slot", "family", "hood"}, cells
#stripped, a missing cell "".
static func read_overrides() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(OVERRIDES_FILE):
		return out
	var lines: PackedStringArray = FileAccess.get_file_as_string(OVERRIDES_FILE).split("\n")
	for i: int in range(1, lines.size()):
		if lines[i].strip_edges().is_empty():
			continue
		var cells: PackedStringArray = lines[i].split("\t")
		out.append({"id": cells[0].strip_edges(), "slot": cells[1].strip_edges() if cells.size() > 1 else "",
			"family": cells[2].strip_edges() if cells.size() > 2 else "",
			"hood": cells[3].strip_edges() if cells.size() > 3 else ""})
	return out


#1 or 0 when PartOverrides.tsv sets the hat's hood cell to TRUE or FALSE, -1 when the automatic rule decides.
static func hood_override(id: String) -> int:
	var p: Dictionary = part(id)
	if not p.has("hood"):
		return -1
	return 1 if bool(p["hood"]) else 0


#value 1 or 0 sets the override, -1 clears it; callers reset CharacterBaker after.
static func set_hood_for_tests(id: String, value: int) -> void:
	var p: Dictionary = part(id)
	if p.is_empty():
		return
	if value == -1:
		p.erase("hood")
	else:
		p["hood"] = value == 1


#Ids of every ATTACH_SLOTS part of the body's pack whose gender fits the body, sorted; empty for an unknown body.
static func attachments(body_id: String) -> Array[String]:
	if _attachments.has(body_id):
		return _attachments[body_id]
	var found: Array[String] = []
	var body: Dictionary = part(body_id)
	if not body.is_empty():
		var gender: String = String(body.get("gender", ""))
		for p: Dictionary in index().get("parts", []):
			if String(p.get("slot", "")) in ATTACH_SLOTS and String(p.get("pack", "")) == String(body.get("pack", "")) \
					and fits(String(p.get("gender", "")), gender):
				found.append(String(p.get("id", "")))
		found.sort()
	_attachments[body_id] = found
	return found


#An empty entry removes the id from the index; else entry (an index part dict) is inserted or replaced under id.
#Callers reset CharacterBaker after.
static func set_attachment_for_tests(id: String, entry: Dictionary) -> void:
	var parts_list: Array = index().get("parts", [])
	for i: int in range(parts_list.size() - 1, -1, -1):
		if String((parts_list[i] as Dictionary).get("id", "")) == id:
			parts_list.remove_at(i)
	_by_id.erase(id)
	if not entry.is_empty():
		entry["id"] = id
		parts_list.append(entry)
		_by_id[id] = entry
	_by_slot.clear()
	_pairs.erase(id)
	_pair_order.erase(id)
	_families.clear()
	_family_lookup.clear()
	_attachments.clear()
	_align_pack.clear()
	_align_part.clear()
	_pack_bodies.clear()


#Per frame offsets that move a part of pack onto the body (its "align" entry, else the fallback pack's); empty if none.
static func align(body_id: String, pack: String) -> Array[Vector2i]:
	var cache_key: String = body_id + "|" + pack
	if _align_pack.has(cache_key):
		return _align_pack[cache_key]
	var out: Array[Vector2i] = []
	var table: Dictionary = part(body_id).get("align", {})
	var pairs: Array = table.get(pack, table.get(ALIGN_FALLBACK_PACK, []))
	for xy: Array in pairs:
		out.append(Vector2i(int(xy[0]), int(xy[1])))
	_align_pack[cache_key] = out
	return out


#The lowest sorted body id of the pack of exactly gender, else the lowest one whose gender fits it; "" if none.
static func pack_body(pack: String, gender: String) -> String:
	var cache_key: String = pack + "|" + gender
	if _pack_bodies.has(cache_key):
		return _pack_bodies[cache_key]
	var exact: Array[String] = []
	var fitting: Array[String] = []
	for p: Dictionary in index().get("parts", []):
		if String(p.get("slot", "")) != BODY_SLOT or String(p.get("pack", "")) != pack:
			continue
		var body_gender: String = String(p.get("gender", ""))
		if body_gender == gender:
			exact.append(String(p.get("id", "")))
		elif fits(gender, body_gender):
			fitting.append(String(p.get("id", "")))
	exact.sort()
	fitting.sort()
	var found: String = exact[0] if not exact.is_empty() else (fitting[0] if not fitting.is_empty() else "")
	_pack_bodies[cache_key] = found
	return found


#The body's align for the part's pack, else the part pack's own body aligned to the body's pack, negated.
static func align_between(part_id: String, body_id: String) -> Array[Vector2i]:
	var cache_key: String = part_id + "|" + body_id
	if _align_part.has(cache_key):
		return _align_part[cache_key]
	var out: Array[Vector2i] = []
	var p: Dictionary = part(part_id)
	var part_pack: String = String(p.get("pack", ""))
	var body_pack: String = String(part(body_id).get("pack", ""))
	if part_pack != body_pack:
		out = align(body_id, part_pack)
		if out.is_empty():
			var own: String = pack_body(part_pack, String(p.get("gender", "")))
			var negated: Array[Vector2i] = []
			if not own.is_empty() and own != body_id:
				for xy: Vector2i in align(own, body_pack):
					negated.append(-xy)
			out = negated
	_align_part[cache_key] = out
	return out


static func _add_eye_white_region(p: Dictionary) -> void:
	var regions: Array = p.get("regions", [])
	for r: Dictionary in regions:
		if r.get("key") == EYE_WHITE_KEY:
			return
	regions.append({"key": EYE_WHITE_KEY.duplicate(), "group": EYE_WHITE_GROUP})
	p["regions"] = regions


#rank is 0-based; ranks past the equipment tables use the common table.
static func equip_group(rank: int) -> String:
	return EQUIP_GROUPS[rank] if rank >= 0 and rank < EQUIP_GROUPS.size() else DEFAULT_GROUP


static func palette_group(group: String) -> String:
	return DEFAULT_GROUP if group in EQUIP_GROUPS else group


static func fits(part_gender: String, body_gender: String) -> bool:
	return part_gender == body_gender or (part_gender == "U" and body_gender in UNISEX_FITS)


static func parts(slot: String, gender: String) -> Array[Dictionary]:
	var cache_key: String = slot + "|" + gender
	if _by_slot.has(cache_key):
		return _by_slot[cache_key]
	var found: Array[Dictionary] = []
	for p: Dictionary in index().get("parts", []):
		if String(p.get("slot", "")) == slot and fits(String(p.get("gender", "")), gender):
			found.append(p)
	_by_slot[cache_key] = found
	return found


static func part(id: String) -> Dictionary:
	index()
	return _by_id.get(id, {})


static func family(id: String) -> String:
	index()
	var fam: String = String((_by_id.get(id, {}) as Dictionary).get("family", ""))
	if not fam.is_empty():
		return fam
	return name_family(id)


#The family from the id alone, before any index or override family.
static func name_family(id: String) -> String:
	var tokens: PackedStringArray = id.split("_")
	if tokens.size() < 3:
		return id
	tokens[1] = FAMILY_TOKEN
	return "_".join(tokens)


#The slot folder the part was built from, before any override.
static func built_slot(id: String) -> String:
	return String(part(id).get("file", "")).get_slice("/", 0)


static func is_excluded(id: String) -> bool:
	return String(part(id).get("slot", "")) == EXCLUDED_SLOT


#One entry per family of the slot in index order: {"family", "slot", "pack", "genders", "ids"}.
static func families(slot: String) -> Array[Dictionary]:
	if _families.has(slot):
		return _families[slot]
	var found: Array[Dictionary] = []
	var lookup: Dictionary = {}
	for p: Dictionary in index().get("parts", []):
		if String(p.get("slot", "")) != slot:
			continue
		var id: String = String(p.get("id", ""))
		var fam: String = family(id)
		if not lookup.has(fam):
			var genders: Array[String] = []
			var ids: Array[String] = []
			var entry: Dictionary = {"family": fam, "slot": slot, "pack": String(p.get("pack", "")),
				"genders": genders, "ids": ids}
			lookup[fam] = entry
			found.append(entry)
		(lookup[fam]["genders"] as Array[String]).append(String(p.get("gender", "")))
		(lookup[fam]["ids"] as Array[String]).append(id)
	_families[slot] = found
	_family_lookup[slot] = lookup
	return found


#The members of the slot's family of exactly the body gender in index order, else those that fit it.
static func family_members(slot: String, fam: String, gender: String) -> Array[String]:
	families(slot)
	var exact: Array[String] = []
	var fitting: Array[String] = []
	var entry: Dictionary = (_family_lookup[slot] as Dictionary).get(fam, {})
	if entry.is_empty():
		return exact
	var genders: Array[String] = entry["genders"]
	var ids: Array[String] = entry["ids"]
	for i: int in range(ids.size()):
		if genders[i] == gender:
			exact.append(ids[i])
		elif fits(genders[i], gender):
			fitting.append(ids[i])
	return exact if not exact.is_empty() else fitting


#The first member of the slot's family that fits the body gender, an exact gender before U; "" if none.
static func family_member(slot: String, fam: String, gender: String) -> String:
	var members: Array[String] = family_members(slot, fam, gender)
	return members[0] if not members.is_empty() else ""


#The cloak2 id or family drawn over a cloak1 id or family; "" when the pack has no front half.
static func cloak_partner(id_or_family: String) -> String:
	if not id_or_family.contains(CLOAK_BACK):
		return ""
	var partner: String = id_or_family.replace(CLOAK_BACK, CLOAK_FRONT)
	if String(part(partner).get("slot", "")) == CLOAK_FRONT_SLOT:
		return partner
	families(CLOAK_FRONT_SLOT)
	return partner if (_family_lookup[CLOAK_FRONT_SLOT] as Dictionary).has(partner) else ""


#[base 576x384, mask 576x384 or null], both RGBA8.
static func load_pair(id: String) -> Array[Image]:
	if _pairs.has(id):
		return _pairs[id]
	var pair: Array[Image] = []
	var p: Dictionary = part(id)
	if p.is_empty():
		return pair
	var sheet: Image = load_png(ROOT.path_join(String(p["file"])))
	if sheet == null:
		return pair
	pair.append(sheet.get_region(Rect2i(Vector2i.ZERO, CELL)))
	pair.append(sheet.get_region(Rect2i(Vector2i(CELL.x, 0), CELL)) if bool(p.get("has_mask", false)) else null)
	if String(p.get("slot", "")) == BODY_SLOT:
		pair[1] = eye_white_mask(pair[0], pair[1], p)
	_pairs[id] = pair
	_pair_order.append(id)
	if _pair_order.size() > PAIR_CAP:
		_pairs.erase(_pair_order.pop_front())
	return pair


#mask (or a new transparent one) with EYE_WHITE_KEY on every opaque pure white unmasked base pixel within
#EYE_WHITE_RADIUS of an eyes-key mask pixel. Both images are RGBA8 and the same size.
static func eye_white_mask(base: Image, mask: Image, p: Dictionary) -> Image:
	var eyes: PackedInt32Array = []
	for r: Dictionary in p.get("regions", []):
		if String(r.get("group", "")) == EYES_GROUP:
			var key: Array = r["key"]
			eyes.append((int(key[0]) << 16) | (int(key[1]) << 8) | int(key[2]))
	if eyes.is_empty():
		return mask
	var w: int = base.get_width()
	var h: int = base.get_height()
	var bpx: PackedByteArray = base.get_data()
	var mpx := PackedByteArray()
	if mask != null:
		mpx = mask.get_data()
	else:
		mpx.resize(w * h * 4)
	var eye_px := PackedInt32Array()
	for y: int in range(h):
		for x: int in range(w):
			var i: int = (y * w + x) * 4
			if mpx[i + 3] >= 128 and eyes.has((mpx[i] << 16) | (mpx[i + 1] << 8) | mpx[i + 2]):
				eye_px.append_array([x, y])
	if eye_px.is_empty():
		return mask
	for e: int in range(0, eye_px.size(), 2):
		var ex: int = eye_px[e]
		var ey: int = eye_px[e + 1]
		for y: int in range(maxi(ey - EYE_WHITE_RADIUS, 0), mini(ey + EYE_WHITE_RADIUS + 1, h)):
			for x: int in range(maxi(ex - EYE_WHITE_RADIUS, 0), mini(ex + EYE_WHITE_RADIUS + 1, w)):
				var i: int = (y * w + x) * 4
				if bpx[i] != 255 or bpx[i + 1] != 255 or bpx[i + 2] != 255 or bpx[i + 3] != 255:
					continue
				if mpx[i + 3] >= 128 and (mpx[i] != 255 or mpx[i + 1] != 255 or mpx[i + 2] != 255):
					continue
				mpx[i] = EYE_WHITE_KEY[0]
				mpx[i + 1] = EYE_WHITE_KEY[1]
				mpx[i + 2] = EYE_WHITE_KEY[2]
				mpx[i + 3] = 255
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, mpx)


#Rows in the group's palette PNG; eye whites have their built-in flat colors.
static func base_rows(group: String) -> int:
	if group == EYE_WHITE_GROUP:
		return EYE_WHITE_COLORS.size()
	var pal: Dictionary = index().get("palettes", {}).get(group, {})
	return int(pal.get("rows", 0))


static func custom_colors(group: String) -> PackedColorArray:
	if not _custom_loaded:
		_custom_loaded = true
		_custom = {}
		if FileAccess.file_exists(CUSTOM_COLORS_FILE):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CUSTOM_COLORS_FILE))
			if parsed is Dictionary:
				for g: Variant in parsed:
					var colors := PackedColorArray()
					for text: Variant in (parsed[g] as Array if parsed[g] is Array else []):
						colors.append(Color.html(String(text)))
					_custom[String(g)] = colors
			else:
				push_warning("CharacterParts: %s does not parse" % CUSTOM_COLORS_FILE)
	return _custom.get(group, PackedColorArray())


#Saves the group's custom colors (empty erases the group) and drops the cached rows.
static func set_custom_colors(group: String, colors: PackedColorArray) -> Error:
	custom_colors(group)
	var data: Dictionary = {}
	for g: String in _custom:
		data[g] = _custom[g]
	if colors.is_empty():
		data.erase(group)
	else:
		data[group] = colors
	var out: Dictionary = {}
	var groups: Array = data.keys()
	groups.sort()
	for g: Variant in groups:
		var texts: Array[String] = []
		for c: Color in data[g] as PackedColorArray:
			texts.append("#" + c.to_html(false))
		out[String(g)] = texts
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(CUSTOM_COLORS_FILE.get_base_dir()))
	if dir_err != OK:
		return dir_err
	var file: FileAccess = FileAccess.open(CUSTOM_COLORS_FILE, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(out, "\t") + "\n")
	file.close()
	_custom_loaded = false
	_custom = {}
	_rows.clear()
	_row_colors.clear()
	return OK


static func palette_rows(group: String) -> int:
	return base_rows(group) + custom_colors(group).size()


#One 256x1 gradient; row is clamped into the group's range. Rows past the PNG are custom colors ramped like row 0.
#Eye white rows, built-in and custom, are flat.
static func palette_row(group: String, row: int) -> Image:
	var count: int = palette_rows(group)
	var base: int = base_rows(group)
	if count <= 0 or base <= 0:
		return null
	row = clampi(row, 0, count - 1)
	var cache_key: String = "%s|%d" % [group, row]
	if _rows.has(cache_key):
		return _rows[cache_key]
	if group == EYE_WHITE_GROUP:
		var flat: Image = Image.create_empty(PaletteRamp.WIDTH, 1, false, Image.FORMAT_RGBA8)
		flat.fill(EYE_WHITE_COLORS[row] if row < base else custom_colors(group)[row - base])
		_rows[cache_key] = flat
		return flat
	if row >= base:
		var template: Image = palette_row(group, 0)
		if template == null:
			return null
		var ramp: Image = PaletteRamp.generate(template, custom_colors(group)[row - base])
		_rows[cache_key] = ramp
		return ramp
	if not _palettes.has(group):
		var file: String = String(index()["palettes"][group].get("file", ""))
		var img: Image = load_png(ROOT.path_join(file))
		if img == null:
			return null
		_palettes[group] = img
	var line: Image = (_palettes[group] as Image).get_region(Rect2i(0, row, PaletteRamp.WIDTH, 1))
	_rows[cache_key] = line
	return line


#The row's gradient color at x 128; black when the row cannot load.
static func row_color(group: String, row: int) -> Color:
	if not _row_colors.has(group):
		var colors := PackedColorArray()
		for r: int in range(palette_rows(group)):
			var line: Image = palette_row(group, r)
			colors.append(line.get_pixel(PaletteRamp.MID_X, 0) if line != null else Color.BLACK)
		_row_colors[group] = colors
	var cached: PackedColorArray = _row_colors[group]
	if cached.is_empty():
		return Color.BLACK
	return cached[clampi(row, 0, cached.size() - 1)]


#An RGBA8 copy of img; img itself is never changed.
static func rgba8(img: Image) -> Image:
	var out: Image = img.duplicate() as Image
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	return out


#Raw PNG bytes to an RGBA8 Image; the library files use the keep importer, so load() never sees them.
static func load_png(path: String) -> Image:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var img: Image = Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


static func reset() -> void:
	_index = {}
	_by_id.clear()
	_by_slot.clear()
	_pairs.clear()
	_pair_order.clear()
	_palettes.clear()
	_rows.clear()
	_row_colors.clear()
	_families.clear()
	_family_lookup.clear()
	_custom = {}
	_custom_loaded = false
	_attachments.clear()
	_align_pack.clear()
	_align_part.clear()
	_pack_bodies.clear()
