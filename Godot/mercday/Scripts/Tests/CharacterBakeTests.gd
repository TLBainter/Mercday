class_name CharacterBakeTests

#The baked sheet: bake and texture cache, hat clipping, hoods, attachments, kid align and hat headroom.
#Run with the character-bake-tests harness flag.

const SHEET_SIZE: Vector2i = CharacterBaker.SHEET_SIZE
const BAKES: int = 5
const EDGE_HAT: String = "HC9_F_SV_AccB_p80055"
const EDGE_PARTS: Dictionary = {"body": "HC9_U_SV_body_p01", "hair_back": "HC9_F_SV_RearHair1_p80047",
	"hair_front": "HC9_F_SV_FrontHair_p80047"}
#Hood, full helm, head scarf; cap, witch hat, beret.
const HOODS: Array[String] = ["TRI_M_SV_AccB_p25", "FAN_M_SV_AccB_p16", "TRI_F_SV_AccB_p04"]
const NOT_HOODS: Array[String] = ["MZ_M_SV_AccB_p09", "FAN_F_SV_AccB_p37", "BAS_M_SV_AccB_p51"]
const HOOD_PARTS: Dictionary = {"body": "TRI_M_SV_body_p01", "hair_back": "TRI_M_SV_RearHair1_p01",
	"hat": "TRI_M_SV_AccB_p25"}
const CAP_HAT: String = "MZ_M_SV_AccB_p09"
const ATTACH_BODY: String = "MZ_M_SV_body_p01"
const ATTACH_KID_BODY: String = "MZ_K_SV_body_p01"
const ATTACH_SOURCE: String = "MZ_M_SV_BeastEars_p01"
const ATTACH_FAKE: String = "MZ_M_SV_TestTusk_p01"
const ATTACH_MIN_DIFF: int = 50
const ATTACH_EARS_FAKE: String = "MZ_M_SV_TestEars_p01"
const ELE_BODY: String = "ELE_U_SV_body_p01"
const ELE_ATTACHMENTS: Array[String] = ["ELE_U_SV_Trunk1_p01", "ELE_U_SV_TuskFar1_p01", "ELE_U_SV_TuskNear1_p01"]
const ELE_EARS: String = "ELE_U_SV_Ears1_p01"
const MZ_KID_EARS: String = "MZ_K_SV_Ears_p02"
const EARS_MIN_PIXELS: int = 30
const ELE_SKIN_ROW: int = 102
const ELE_MIN_FILLED: int = 80
const ELE_IVORY: Color = Color8(240, 232, 210)
const FAI_BODY: String = "FAI_K_SV_body_p01"
const MZ_KID_BODY: String = "MZ_K_SV_body_p01"
const TRI_KID_BODY: String = "TRI_K_SV_body_p01"
const ALIGN_FRAMES: int = 54
const ALIGN_Y: Vector2i = Vector2i(-8, -4)
const ALIGN_X_FAI: int = -2
const ALIGN_X_GOB: int = 0
const HAIR_MIN_PIXELS: int = 20
const FAI_WINGS: String = "FAI_K_SV_Wings1_p01"
const GOB_EARS: String = "GOB_K_SV_Ears1_p01"
const GOB_EAR_BOX: Rect2i = Rect2i(38, 22 + CharacterBaker.HEADROOM, 11, 9)
#Kid hats the headroom case bakes, TRI first and MZ second.
const HEADROOM_HATS: Array[String] = ["TRI_K_SV_AccB_p02", "MZ_K_SV_AccB_p09"]


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	CharacterParts.reset()
	_case_bake(res)
	_case_hat_clip(res)
	_case_hat_edge(res)
	_case_hat_beast_ears(res)
	_case_hood(res)
	_case_attachments(res)
	_case_attach_ears(res)
	_case_kid_align(res)
	_case_ears_align(res)
	_case_hat_headroom(res)
	return TestFixtures.summarize(res, "CHARACTER BAKE")


static func _opaque(img: Image) -> int:
	return TestFixtures.count_pixels(img, TestFixtures.is_opaque)


#Fixture hat: a column at x 10 from y 20 in band 0 and at x 70 from y 80 in band 1, over an opaque hair layer.
static func _case_hat_clip(res: Dictionary) -> void:
	var hat: Image = Image.create_empty(SHEET_SIZE.x, SHEET_SIZE.y, false, Image.FORMAT_RGBA8)
	for y: int in range(20, 40):
		hat.set_pixel(10, y, Color.WHITE)
	for y: int in range(80, 90):
		hat.set_pixel(70, y, Color.WHITE)
	hat.set_pixel(30, 5, Color(1, 1, 1, 0.25))
	var tops: PackedInt32Array = CharacterBaker.tops_of(hat)
	TestFixtures.check(res, "tops_of finds the topmost solid hat pixel per column and band",
		tops.size() == SHEET_SIZE.x * 6 and tops[10] == 20 and tops[SHEET_SIZE.x + 70] == 80 and tops[11] == 20
		and tops[30] == 20 and tops[SHEET_SIZE.x + 10] == -1 and tops[130] == -1, "%d tops" % tops.size())
	var hair: Image = Image.create_empty(CharacterFixtures.FRAME_SIZE.x, CharacterFixtures.FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	hair.fill(Color.RED)
	var first: Image = CharacterBaker.clip_under_hat(hair, Rect2i(Vector2i.ZERO, CharacterFixtures.FRAME_SIZE), tops)
	var second: Image = CharacterBaker.clip_under_hat(hair,
		Rect2i(Vector2i(64, CharacterFixtures.FRAME_SIZE.y), CharacterFixtures.FRAME_SIZE), tops)
	var third: Image = CharacterBaker.clip_under_hat(hair, Rect2i(Vector2i(128, 0), CharacterFixtures.FRAME_SIZE), tops)
	var bad: Array[String] = []
	for y: int in range(CharacterFixtures.FRAME_SIZE.y):
		if (first.get_pixel(10, y).a8 == 0) != (y < 20):
			bad.append("frame 0 x 10 y %d" % y)
		if (second.get_pixel(6, y).a8 == 0) != (y < 80 - CharacterFixtures.FRAME_SIZE.y):
			bad.append("frame 1 x 70 y %d" % (y + CharacterFixtures.FRAME_SIZE.y))
		if third.get_pixel(10, y).a8 != 255:
			bad.append("frame 2 x 138 y %d" % y)
	TestFixtures.check(res, "a clipped layer is empty above the hat top in a hat cell and whole in a hatless one",
		bad.is_empty(), TestFixtures.detail(bad, CharacterFixtures.FRAME_SIZE.y * 3, "pixels"))


static func _case_hat_edge(res: Dictionary) -> void:
	var hat: Image = Image.create_empty(SHEET_SIZE.x, SHEET_SIZE.y, false, Image.FORMAT_RGBA8)
	for x: int in range(20, 41):
		hat.set_pixel(x, 10, Color.WHITE)
	var tops: PackedInt32Array = CharacterBaker.tops_of(hat)
	var bad: Array[String] = []
	for x: int in range(SHEET_SIZE.x):
		var want: int = 10 if x < CharacterFixtures.FRAME_SIZE.x else -1
		if tops[x] != want:
			bad.append("band 0 x %d top %d" % [x, tops[x]])
		if tops[SHEET_SIZE.x + x] != -1:
			bad.append("band 1 x %d top %d" % [x, tops[SHEET_SIZE.x + x]])
	TestFixtures.check(res, "tops_of carries the hat top to every column of a hat cell and leaves hatless cells at -1",
		bad.is_empty(), TestFixtures.detail(bad, SHEET_SIZE.x * 2, "columns"))
	var layer: Image = Image.create_empty(CharacterFixtures.FRAME_SIZE.x * 2, CharacterFixtures.FRAME_SIZE.y, false,
		Image.FORMAT_RGBA8)
	for p: Vector2i in [Vector2i(5, 5), Vector2i(5, 15), Vector2i(70, 5)]:
		layer.set_pixelv(p, Color.RED)
	var clipped: Image = CharacterBaker.clip_under_hat(layer,
		Rect2i(0, 0, CharacterFixtures.FRAME_SIZE.x * 2, CharacterFixtures.FRAME_SIZE.y), tops)
	TestFixtures.check(res, "clip_under_hat cuts beside the hat above its line and keeps pixels below it or in a hatless cell",
		clipped.get_pixel(5, 5).a8 == 0 and clipped.get_pixel(5, 15).a8 == 255 and clipped.get_pixel(70, 5).a8 == 255,
		"%d %d %d" % [clipped.get_pixel(5, 5).a8, clipped.get_pixel(5, 15).a8, clipped.get_pixel(70, 5).a8])
	var parts: Dictionary = EDGE_PARTS.duplicate()
	parts["hat"] = EDGE_HAT
	if not CharacterFixtures.require_parts(res, "the hat edge bake parts are indexed", parts.values(), true):
		return
	var with_hair: Image = _frame("F", parts, 1)
	var bare: Image = _frame("F", {"body": parts["body"], "hat": EDGE_HAT}, 1)
	var real_tops: PackedInt32Array = CharacterBaker.hat_tops(EDGE_HAT)
	var above: Array[String] = []
	for x: int in range(CharacterFixtures.FRAME_SIZE.x):
		if real_tops[x] == -1:
			above.append("x %d has no hat top" % x)
			continue
		for y: int in range(mini(real_tops[x], CharacterFixtures.FRAME_SIZE.y)):
			if with_hair.get_pixel(x, y) != bare.get_pixel(x, y):
				above.append("x %d y %d" % [x, y])
	TestFixtures.check(res, "a real bake shows no hair pixel above the hat line in any column of frame 0",
		above.is_empty(), TestFixtures.detail(above, CharacterFixtures.FRAME_SIZE.x, "pixels"))


#Beast ears recolor through the hair rows, so a cap must clip them above its line like hair.
static func _case_hat_beast_ears(res: Dictionary) -> void:
	TestFixtures.check(res, "beast_ears is a hat clipped slot", "beast_ears" in CharacterBaker.HAT_CLIPPED,
		", ".join(CharacterBaker.HAT_CLIPPED))
	var parts: Dictionary = {"body": "MZ_M_SV_body_p01", "beast_ears": "MZ_M_SV_BeastEars_p01",
		"hat": "MZ_M_SV_AccB_p09"}
	if not CharacterFixtures.require_parts(res, "the beast ears bake parts are indexed", parts.values()):
		return
	var eared: Image = _frame("M", parts, 1)
	var bare: Image = _frame("M", {"body": parts["body"], "hat": parts["hat"]}, 1)
	var tops: PackedInt32Array = CharacterBaker.hat_tops(String(parts["hat"]))
	var above: Array[String] = []
	for x: int in range(CharacterFixtures.FRAME_SIZE.x):
		for y: int in range(mini(maxi(tops[x], 0), CharacterFixtures.FRAME_SIZE.y)):
			if eared.get_pixel(x, y) != bare.get_pixel(x, y):
				above.append("x %d y %d" % [x, y])
	TestFixtures.check(res, "a cap bake shows no beast ear pixel above the hat line in frame 0", above.is_empty(),
		TestFixtures.detail(above, CharacterFixtures.FRAME_SIZE.x, "pixels"))


static func _case_hood(res: Dictionary) -> void:
	CharacterBaker.reset()
	var wrong: Array[String] = []
	var skipped: Array[String] = []
	for id: String in HOODS + NOT_HOODS:
		if CharacterParts.part(id).is_empty():
			skipped.append(id)
		elif CharacterBaker.is_hood(id) != (id in HOODS):
			wrong.append(id)
	TestFixtures.check(res, "is_hood reads hoods, helms and scarves as hoods and caps, brims and berets as not",
		wrong.is_empty(), "wrong %s, not indexed %s" % [wrong, skipped])
	if CharacterFixtures.require_parts(res, "the hood bake parts are indexed", HOOD_PARTS.values() + [CAP_HAT], true):
		var hood_diff: int = _hairless_diff(HOOD_PARTS)
		var cap_parts: Dictionary = HOOD_PARTS.duplicate()
		cap_parts["hat"] = CAP_HAT
		var cap_diff: int = _hairless_diff(cap_parts)
		TestFixtures.check(res, "a hood bake drops hair_back and equals its hairless twin; a cap bake still shows hair",
			hood_diff == 0 and cap_diff > 0, "hood %d, cap %d differing pixels" % [hood_diff, cap_diff])
	var hood_id: String = String(HOOD_PARTS["hat"])
	var forced: bool = _with_hoods({CAP_HAT: 1, hood_id: 0}, func() -> bool:
		return CharacterBaker.is_hood(CAP_HAT) and not CharacterBaker.is_hood(hood_id))
	TestFixtures.check(res, "a hood override of TRUE or FALSE beats the automatic rule and clears back to it",
		forced and CharacterParts.hood_override(CAP_HAT) == -1 and not CharacterBaker.is_hood(CAP_HAT), "forced %s" % forced)
	var hoods: int = 0
	var hats: Array[Dictionary] = []
	for p: Variant in CharacterFixtures.index_parts():
		if String((p as Dictionary).get("slot", "")) == CharacterBaker.HAT_SLOT:
			hats.append(p as Dictionary)
	for p: Dictionary in hats:
		if CharacterBaker.is_hood(String(p.get("id", ""))):
			hoods += 1
	TestFixtures.check(res, "the automatic rule splits the indexed hats into hoods and others",
		hoods > 0 and hoods < hats.size(), "%d hoods, %d not" % [hoods, hats.size() - hoods])


#A fake attach_face entry pointing at an MZ beast ears sheet bakes with the M body and not the K body, unstored.
static func _case_attachments(res: Dictionary) -> void:
	if not CharacterFixtures.require_parts(res, "the attachment test parts are indexed",
			[ATTACH_BODY, ATTACH_KID_BODY, ATTACH_SOURCE], true):
		return
	TestFixtures.check(res, "attachments() is empty for a body without attachments and for an unknown body",
		CharacterParts.attachments(ATTACH_BODY).is_empty() and CharacterParts.attachments("nope").is_empty(),
		"%s" % [CharacterParts.attachments(ATTACH_BODY)])
	var data: Dictionary = {"seed": 1, "gender": "M", "parts": {"body": ATTACH_BODY}}
	var plain: Image = _frame("M", {"body": ATTACH_BODY}, 1)
	var app: CharacterAppearance = CharacterAppearance.from_dict(data)
	var tex_before: ImageTexture = CharacterBaker.texture(app)
	var entry: Dictionary = CharacterParts.part(ATTACH_SOURCE).duplicate(true)
	entry["slot"] = CharacterParts.ATTACH_SLOTS[2]
	CharacterParts.set_attachment_for_tests(ATTACH_FAKE, entry)
	CharacterBaker.reset()
	var attached: Image = CharacterFixtures.rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var diff: int = _diff_cells(plain, attached).size()
	TestFixtures.check(res, "a fake attachment changes the M body bake", diff >= ATTACH_MIN_DIFF,
		"%d differing pixels" % diff)
	var m_list: Array[String] = CharacterParts.attachments(ATTACH_BODY)
	var k_list: Array[String] = CharacterParts.attachments(ATTACH_KID_BODY)
	TestFixtures.check(res, "attachments() lists the fake id for the M body and not for the K body",
		m_list == [ATTACH_FAKE] and k_list.is_empty(), "M %s K %s" % [m_list, k_list])
	var keys: Array = app.to_dict()["parts"].keys()
	var stored: bool = false
	for slot: String in CharacterParts.ATTACH_SLOTS:
		stored = stored or keys.has(slot) or not app.part_id(slot).is_empty()
	TestFixtures.check(res, "the appearance stores no attachment slot", not stored and app.slots() == ["body"],
		"%s" % [keys])
	var tex_after: ImageTexture = CharacterBaker.texture(app)
	TestFixtures.check(res, "the baker reset drops the cached texture so the attachment shows",
		tex_after != tex_before and tex_after != null, "%s %s" % [tex_before, tex_after])
	CharacterParts.set_attachment_for_tests(ATTACH_FAKE, {})
	CharacterBaker.reset()
	TestFixtures.check(res, "removing the fake entry empties attachments() again",
		CharacterParts.attachments(ATTACH_BODY).is_empty() and CharacterParts.part(ATTACH_FAKE).is_empty(),
		"%s" % [CharacterParts.attachments(ATTACH_BODY)])
	_ele_attachments(res)


#A fake attach_ears entry from the MZ beast ears: hidden under a hood, clipped under a cap, drawn bareheaded.
static func _case_attach_ears(res: Dictionary) -> void:
	var hood_id: String = String(HOOD_PARTS["hat"])
	if not CharacterFixtures.require_parts(res, "the attach_ears test parts are indexed",
			[ATTACH_BODY, ATTACH_SOURCE, CAP_HAT, hood_id], true):
		return
	var added: Array = _with_hoods({hood_id: 1, CAP_HAT: 0}, func() -> Array:
		var plain: Array[Image] = [_ears_frame(""), _ears_frame(hood_id), _ears_frame(CAP_HAT)]
		var entry: Dictionary = CharacterParts.part(ATTACH_SOURCE).duplicate(true)
		entry["slot"] = "attach_ears"
		CharacterParts.set_attachment_for_tests(ATTACH_EARS_FAKE, entry)
		CharacterBaker.reset()
		var cells: Array = [_diff_cells(plain[0], _ears_frame("")), _diff_cells(plain[1], _ears_frame(hood_id)),
			_diff_cells(plain[2], _ears_frame(CAP_HAT)), CharacterBaker.hat_tops(CAP_HAT)]
		CharacterParts.set_attachment_for_tests(ATTACH_EARS_FAKE, {})
		return cells)
	var bare: Array[Vector2i] = added[0]
	var hooded: Array[Vector2i] = added[1]
	var capped: Array[Vector2i] = added[2]
	var tops: PackedInt32Array = added[3]
	var above: int = capped.filter(func(c: Vector2i) -> bool: return c.y < maxi(tops[c.x], 0)).size()
	TestFixtures.check(res, "an attach_ears attachment is hidden under a hood", hooded.is_empty(),
		"%d differing pixels under %s" % [hooded.size(), hood_id])
	TestFixtures.check(res, "an attach_ears attachment is clipped under a cap", above == 0,
		"%d of %d added pixels above the %s line" % [above, capped.size(), CAP_HAT])
	TestFixtures.check(res, "an attach_ears attachment draws bareheaded", bare.size() >= ATTACH_MIN_DIFF,
		"%d differing pixels" % bare.size())
	_gob_ears(res, hood_id)


#The goblin ear is a K ears-slot part: it draws over MZ back hair and hides under a hood that covers the ear box.
static func _gob_ears(res: Dictionary, hood_id: String) -> void:
	if not CharacterFixtures.require_parts(res, "the goblin ears test parts are indexed", [GOB_EARS]):
		return
	var slot: String = String(CharacterParts.part(GOB_EARS).get("slot", ""))
	var listed: Array[String] = CharacterParts.attachments(CharacterFixtures.GOB_BODY)
	TestFixtures.check(res, "the goblin ears are an ears part and the GOB body has no attachments",
		slot == "ears" and listed.is_empty(), "slot %s attachments %s" % [slot, listed])
	TestFixtures.check(res, "the goblin ears roll for K bodies and not for M bodies",
		CharacterFixtures.has_part(CharacterParts.parts("ears", "K"), GOB_EARS)
			and not CharacterFixtures.has_part(CharacterParts.parts("ears", "M"), GOB_EARS),
		"K %s M %s" % [CharacterFixtures.has_part(CharacterParts.parts("ears", "K"), GOB_EARS),
			CharacterFixtures.has_part(CharacterParts.parts("ears", "M"), GOB_EARS)])
	var back: String = _lowest_kid("MZ", "hair_back")
	if back.is_empty():
		TestFixtures.check(res, "an MZ K hair_back is indexed", false, "none")
		return
	var eared: Dictionary = {"body": CharacterFixtures.GOB_BODY, "ears": GOB_EARS}
	var haired: Dictionary = eared.duplicate()
	haired["hair_back"] = back
	var cells: Array[Vector2i] = _diff_cells(_frame("K", eared), _frame("K", haired))
	var ear: Image = CharacterFixtures.bake_space(CharacterParts.load_pair(GOB_EARS)[0])
	var on_ear: int = cells.filter(func(c: Vector2i) -> bool:
		return GOB_EAR_BOX.has_point(c) and ear.get_pixelv(c).a8 >= CharacterPartsBuilder.SOLID_ALPHA).size()
	TestFixtures.check(res, "MZ back hair shows on the GOB body and the ear draws over it",
		cells.size() >= HAIR_MIN_PIXELS and on_ear == 0, "%s: %d differing, %d on ear pixels" % [back, cells.size(), on_ear])
	var earless_parts: Dictionary = {"body": CharacterFixtures.GOB_BODY, "hair_back": back, "hat": hood_id}
	var hooded_parts: Dictionary = earless_parts.duplicate()
	hooded_parts["ears"] = GOB_EARS
	var frames: Array = _with_hoods({hood_id: 1}, func() -> Array:
		return [_frame("K", hooded_parts), _frame("K", earless_parts), _frame("K", {"body": CharacterFixtures.GOB_BODY})])
	var hooded: Image = frames[0]
	var earless: Image = frames[1]
	var covered: int = _diff_cells(frames[2], earless).filter(func(c: Vector2i) -> bool:
		return GOB_EAR_BOX.has_point(c)).size()
	var shown: int = _diff_cells(earless, hooded).filter(func(c: Vector2i) -> bool: return GOB_EAR_BOX.has_point(c)).size()
	if covered == 0:
		print("GOB ear hood check dropped: %s leaves the ear box uncovered" % hood_id)
		return
	TestFixtures.check(res, "a hood hides the goblin ear: the ear box matches the earless hood bake", shown == 0,
		"%d of %d box pixels differ, hood covers %d" % [shown, GOB_EAR_BOX.get_area(), covered])


#Frame 0 of the attachment body, with the hat when hat is not empty.
static func _ears_frame(hat: String) -> Image:
	var parts: Dictionary = {"body": ATTACH_BODY}
	if not hat.is_empty():
		parts["hat"] = hat
	return _frame("M", parts, 1)


#Frame 0 of the appearance with these parts and colors, in RGBA8.
static func _frame(gender: String, parts: Dictionary, seed_i: int = 0, colors: Dictionary = {}) -> Image:
	return CharacterFixtures.rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict(
		{"seed": seed_i, "gender": gender, "parts": parts, "colors": colors}), 0, 0))


#Sets each {part id: 0 or 1} hood override for work, then clears them back to the automatic rule.
static func _with_hoods(overrides: Dictionary, work: Callable) -> Variant:
	for id: String in overrides:
		CharacterParts.set_hood_for_tests(id, int(overrides[id]))
	CharacterBaker.reset()
	var out: Variant = work.call()
	for id: String in overrides:
		CharacterParts.set_hood_for_tests(id, -1)
	CharacterBaker.reset()
	return out


#The Megafolk body lists its three attachments in id order; its frame 0 bake fills pixels past the bare body and
#shows ivory tusk pixels; the appearance stores no attachment slot.
static func _ele_attachments(res: Dictionary) -> void:
	if not CharacterFixtures.require_parts(res, "the ELE attachment test parts are indexed", [ELE_BODY]):
		return
	var listed: Array[String] = CharacterParts.attachments(ELE_BODY)
	TestFixtures.check(res, "attachments() lists the ELE trunk, far tusk and near tusk in id order",
		listed == ELE_ATTACHMENTS, "%s" % [listed])
	var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "M", "parts": {"body": ELE_BODY},
		"colors": {"skin": {"group": "skin", "row": ELE_SKIN_ROW}}})
	var baked: Image = CharacterFixtures.rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var raw: Image = CharacterFixtures.bake_space(CharacterParts.load_pair(ELE_BODY)[0])
	var filled: int = 0
	var ivory: int = 0
	for y: int in range(CharacterFixtures.FRAME_SIZE.y):
		for x: int in range(CharacterFixtures.FRAME_SIZE.x):
			var c: Color = baked.get_pixel(x, y)
			if c.a8 > 0 and raw.get_pixel(x, y).a8 == 0:
				filled += 1
			if c.a8 > 0 and CharacterFixtures.rgba(c) == CharacterFixtures.rgba(ELE_IVORY):
				ivory += 1
	var keys: Array = app.to_dict()["parts"].keys()
	var stored: bool = CharacterParts.ATTACH_SLOTS.any(func(slot: String) -> bool: return keys.has(slot))
	TestFixtures.check(res, "a skin row 102 bake of the ELE body fills 80+ pixels past the body with ivory tusks, unstored",
		filled >= ELE_MIN_FILLED and ivory > 0 and not stored, "%d filled, %d ivory, keys %s" % [filled, ivory, keys])


#Foreign-pack parts on FAI_K and GOB_K move by the body's align offsets; own-pack parts stay; hats clip shifted.
static func _case_kid_align(res: Dictionary) -> void:
	var fai: Array[Vector2i] = CharacterParts.align(FAI_BODY, "MZ")
	var gob: Array[Vector2i] = CharacterParts.align(CharacterFixtures.GOB_BODY, "MZ")
	TestFixtures.check(res, "FAI_K and GOB_K carry align data and MZ_K and TRI_K do not",
		fai.size() == ALIGN_FRAMES and gob.size() == ALIGN_FRAMES and CharacterParts.align(FAI_BODY, "TRI").size() == ALIGN_FRAMES
			and CharacterParts.align(FAI_BODY, "BAS") == fai and CharacterParts.align(MZ_KID_BODY, "MZ").is_empty()
			and CharacterParts.align(TRI_KID_BODY, "MZ").is_empty() and CharacterParts.align("nope", "MZ").is_empty(),
		"FAI %d GOB %d FAI TRI %d" % [fai.size(), gob.size(), CharacterParts.align(FAI_BODY, "TRI").size()])
	var hair: String = _lowest_kid("MZ", "hair_front")
	var hat: String = _lowest_kid("MZ", "hat")
	if fai.size() != ALIGN_FRAMES or hair.is_empty() or hat.is_empty():
		TestFixtures.check(res, "the kid align test parts are indexed", false, "hair '%s' hat '%s'" % [hair, hat])
		CharacterBaker.reset()
		return
	var mz: Array[Image] = CharacterParts.load_pair(MZ_KID_BODY)
	var fp: Array[Image] = CharacterParts.load_pair(FAI_BODY)
	var measured: Array[Vector2i] = CharacterPartsBuilder.align_offsets(mz[0], mz[1], fp[0], fp[1])
	TestFixtures.check(res, "align matches the measured skull x and eye y offsets",
		measured == fai and fai[0].y >= ALIGN_Y.x and fai[0].y <= ALIGN_Y.y, "frame 0 %s measured %s" % [fai[0], measured[0]])
	TestFixtures.check(res, "frame 0 align x is -2 on FAI_K and 0 on GOB_K against MZ",
		fai[0].x == ALIGN_X_FAI and gob[0].x == ALIGN_X_GOB, "FAI %s GOB %s" % [fai[0], gob[0]])
	var boxes: Array[Rect2i] = []
	var counts: Array[int] = []
	for body: String in [FAI_BODY, MZ_KID_BODY]:
		var cells: Array[Vector2i] = _diff_cells(_frame("K", {"body": body}), _frame("K", {"body": body, "hair_front": hair}))
		boxes.append(_cell_box(cells))
		counts.append(cells.size())
	TestFixtures.check(res, "a foreign hair part shifts by the frame 0 offset",
		boxes[0].position - boxes[1].position == fai[0] and mini(counts[0], counts[1]) >= HAIR_MIN_PIXELS,
		"%s FAI %s MZ %s pixels %s offset %s" % [hair, boxes[0], boxes[1], counts, fai[0]])
	var own: Array[Vector2i] = _diff_cells(_frame("K", {"body": FAI_BODY}), _frame("K", {"body": FAI_BODY, "wings": FAI_WINGS}))
	var raw: Image = CharacterFixtures.bake_space(CharacterParts.load_pair(FAI_WINGS)[0])
	var stray: Array[Vector2i] = own.filter(func(c: Vector2i) -> bool:
		return raw.get_pixelv(c).a8 < CharacterPartsBuilder.SOLID_ALPHA)
	TestFixtures.check(res, "an own-pack part is not shifted", own.size() >= HAIR_MIN_PIXELS and stray.is_empty(),
		"%s: %d differing, %d off the raw sheet" % [FAI_WINGS, own.size(), stray.size()])
	var fai_above: int = _above_hat(FAI_BODY, hat, hair, CharacterBaker._tops_on(hat, FAI_BODY))
	var mz_above: int = _above_hat(MZ_KID_BODY, hat, hair, CharacterBaker.hat_tops(hat))
	TestFixtures.check(res, "hair is clipped under the shifted hat", fai_above == 0 and mz_above == 0,
		"%s over %s: FAI %d MZ_K %d pixels above the hat line" % [hat, hair, fai_above, mz_above])
	CharacterBaker.reset()


#Goblin ears on a kid body without GOB align move by the negated GOB_K align against that body's pack.
static func _case_ears_align(res: Dictionary) -> void:
	if not CharacterFixtures.require_parts(res, "the ears align test parts are indexed",
			[GOB_EARS, ELE_EARS, MZ_KID_EARS, MZ_KID_BODY, TRI_KID_BODY, ATTACH_BODY, CAP_HAT], true):
		return
	var on_mz: Array[Vector2i] = CharacterParts.align_between(GOB_EARS, MZ_KID_BODY)
	var on_tri: Array[Vector2i] = CharacterParts.align_between(GOB_EARS, TRI_KID_BODY)
	var gob_mz: Array[Vector2i] = CharacterParts.align(CharacterFixtures.GOB_BODY, "MZ")
	var gob_tri: Array[Vector2i] = CharacterParts.align(CharacterFixtures.GOB_BODY, "TRI")
	TestFixtures.check(res, "goblin ears on MZ_K and TRI_K take the negated GOB_K align against MZ and TRI",
		not on_mz.is_empty() and not on_tri.is_empty() and not gob_mz.is_empty() and not gob_tri.is_empty()
			and on_mz[0] == -gob_mz[0] and on_tri[0] == -gob_tri[0], "MZ %s TRI %s" % [on_mz.slice(0, 1), on_tri.slice(0, 1)])
	TestFixtures.check(res, "align_between is empty for own-pack and alignless parts and the body align otherwise",
		CharacterParts.align_between(GOB_EARS, CharacterFixtures.GOB_BODY).is_empty()
			and CharacterParts.align_between(MZ_KID_EARS, CharacterFixtures.GOB_BODY) == gob_mz
			and CharacterParts.align_between(ELE_EARS, ATTACH_BODY).is_empty(),
		"GOB %s MZ ears %d ELE %s" % [CharacterParts.align_between(GOB_EARS, CharacterFixtures.GOB_BODY).size(),
			CharacterParts.align_between(MZ_KID_EARS, CharacterFixtures.GOB_BODY).size(),
			CharacterParts.align_between(ELE_EARS, ATTACH_BODY)])
	var raw: Rect2i = _raw_hat_box(GOB_EARS)
	var on_body: Array[Vector2i] = _diff_cells(_frame("K", {"body": MZ_KID_BODY}),
		_frame("K", {"body": MZ_KID_BODY, "ears": GOB_EARS}))
	var want: Vector2i = raw.position + CharacterFixtures.HEADROOM_SHIFT + (on_mz[0] if not on_mz.is_empty() else Vector2i.ZERO)
	TestFixtures.check(res, "goblin ears on MZ_K frame 0 land at the raw ear box in bake space plus the negated align",
		on_body.size() >= EARS_MIN_PIXELS and _cell_box(on_body).position == want,
		"%d pixels box %s want %s" % [on_body.size(), _cell_box(on_body), want])
	var own: Array[Vector2i] = _diff_cells(_frame("K", {"body": CharacterFixtures.GOB_BODY}),
		_frame("K", {"body": CharacterFixtures.GOB_BODY, "ears": GOB_EARS}))
	TestFixtures.check(res, "goblin ears on GOB_K frame 0 sit at the raw ear box in bake space",
		own.size() >= EARS_MIN_PIXELS and _cell_box(own).position == raw.position + CharacterFixtures.HEADROOM_SHIFT,
		"%d pixels box %s raw %s" % [own.size(), _cell_box(own), raw])
	TestFixtures.check(res, "ears is a hat clipped and hood hidden slot",
		"ears" in CharacterBaker.HAT_CLIPPED and "ears" in CharacterBaker.HOOD_HIDDEN,
		"%s | %s" % [CharacterBaker.HAT_CLIPPED, CharacterBaker.HOOD_HIDDEN])
	var hood_id: String = String(HOOD_PARTS["hat"])
	var covered: Array = _with_hoods({hood_id: 1, CAP_HAT: 0}, func() -> Array:
		return [_diff_cells(_frame("K", {"body": CharacterFixtures.GOB_BODY, "hat": hood_id}),
			_frame("K", {"body": CharacterFixtures.GOB_BODY, "ears": GOB_EARS, "hat": hood_id})),
			_diff_cells(_frame("K", {"body": CharacterFixtures.GOB_BODY, "hat": CAP_HAT}),
				_frame("K", {"body": CharacterFixtures.GOB_BODY, "ears": GOB_EARS, "hat": CAP_HAT})),
			CharacterBaker._tops_on(CAP_HAT, CharacterFixtures.GOB_BODY)])
	var hidden: Array[Vector2i] = covered[0]
	var capped: Array[Vector2i] = covered[1]
	var tops: PackedInt32Array = covered[2]
	var above: int = capped.filter(func(c: Vector2i) -> bool: return c.y < maxi(tops[c.x], 0)).size()
	TestFixtures.check(res, "a hood hides the goblin ears on GOB_K", hidden.is_empty(), "%d differing pixels" % hidden.size())
	TestFixtures.check(res, "a cap clips the goblin ears on GOB_K at its top line", above == 0 and not capped.is_empty(),
		"%d of %d ear pixels above the %s line" % [above, capped.size(), CAP_HAT])
	CharacterBaker.reset()
	CharacterParts.reset()


#Baked frames are 64x72; a kid hat on FAI_K lands HEADROOM rows down plus its align offset and keeps every pixel.
static func _case_hat_headroom(res: Dictionary) -> void:
	if not CharacterFixtures.require_parts(res, "the hat headroom test parts are indexed", HEADROOM_HATS):
		return
	var plain: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "K", "parts": {"body": FAI_BODY}})
	var frame: Image = CharacterBaker.bake_frame(plain, 0, 0)
	var sheet: Image = CharacterBaker.bake_sheet(plain)
	TestFixtures.check(res, "a baked frame is 64x72, a sheet 576x432 and the sprite grid 9x6",
		frame.get_size() == Vector2i(64, 72) and sheet.get_size() == Vector2i(576, 432)
			and CharacterSprite.HFRAMES == 9 and CharacterSprite.VFRAMES == 6,
		"frame %s sheet %s grid %dx%d" % [frame.get_size(), sheet.get_size(), CharacterSprite.HFRAMES, CharacterSprite.VFRAMES])
	var tri_top: int = -1
	for hat: String in HEADROOM_HATS:
		var pack: String = String(CharacterParts.part(hat).get("pack", ""))
		var raw: Array[int] = _raw_hat_frame(hat)
		var added: Array[Vector2i] = _diff_cells(_frame("K", {"body": FAI_BODY}), _frame("K", {"body": FAI_BODY, "hat": hat}))
		var top: int = _cell_box(added).position.y if not added.is_empty() else -1
		var want: int = CharacterBaker.HEADROOM + raw[1] + CharacterParts.align(FAI_BODY, pack)[0].y
		if hat == HEADROOM_HATS[0]:
			tri_top = top
		TestFixtures.check(res, "%s on FAI_K frame 0 keeps every pixel and tops out at HEADROOM + raw top + align y" % hat,
			raw[0] > 0 and added.size() == raw[0] and top == want,
			"added %d raw solid %d top %d want %d" % [added.size(), raw[0], top, want])
	var tri: String = HEADROOM_HATS[0]
	var ref: Array[Vector2i] = _diff_cells(_frame("K", {"body": MZ_KID_BODY}), _frame("K", {"body": MZ_KID_BODY, "hat": tri}))
	var raw_box: Rect2i = _raw_hat_box(tri)
	TestFixtures.check(res, "%s on MZ_K frame 0 is its raw frame 0 moved down by HEADROOM" % tri,
		raw_box.has_area() and _cell_box(ref) == Rect2i(raw_box.position + CharacterFixtures.HEADROOM_SHIFT, raw_box.size),
		"bake %s raw %s" % [_cell_box(ref), raw_box])
	var hair: String = _lowest_kid("MZ", "hair_front")
	var above: int = _above_hat(FAI_BODY, tri, hair, CharacterBaker._tops_on(tri, FAI_BODY)) if not hair.is_empty() else -1
	TestFixtures.check(res, "hair stays clipped under %s placed on FAI_K" % tri, above == 0,
		"%s: %d pixels above the hat line" % [hair, above])
	TestFixtures.check(res, "the %s tip on FAI_K frame 0 uses the headroom rows" % tri,
		tri_top >= 0 and tri_top < CharacterBaker.HEADROOM, "top row %d, headroom %d" % [tri_top, CharacterBaker.HEADROOM])
	CharacterBaker.reset()


#Frame 0 cells of the raw part sheet with alpha at least min_alpha, row by row from the top.
static func _raw_cells(part_id: String, min_alpha: int) -> Array[Vector2i]:
	var raw: Image = CharacterFixtures.rgba8(CharacterParts.load_pair(part_id)[0])
	var cells: Array[Vector2i] = []
	for y: int in range(CharacterFixtures.PART_FRAME.y):
		for x: int in range(CharacterFixtures.PART_FRAME.x):
			if raw.get_pixel(x, y).a8 >= min_alpha:
				cells.append(Vector2i(x, y))
	return cells


#[solid pixel count, top solid row] of frame 0 of the raw part sheet; top is -1 when it has none.
static func _raw_hat_frame(part_id: String) -> Array[int]:
	var solid: Array[Vector2i] = _raw_cells(part_id, CharacterPartsBuilder.SOLID_ALPHA)
	return [solid.size(), solid[0].y if not solid.is_empty() else -1]


#Bounding box of the non-transparent pixels in frame 0 of the raw part sheet.
static func _raw_hat_box(part_id: String) -> Rect2i:
	return _cell_box(_raw_cells(part_id, 1))


#The lowest sorted K id of the pack in the slot, "" when none.
static func _lowest_kid(pack: String, slot: String) -> String:
	var ids: Array[String] = []
	for p: Variant in CharacterFixtures.index_parts():
		var d: Dictionary = p
		if String(d.get("pack", "")) == pack and String(d.get("gender", "")) == "K" and String(d.get("slot", "")) == slot:
			ids.append(String(d.get("id", "")))
	ids.sort()
	return ids[0] if not ids.is_empty() else ""


static func _diff_cells(a: Image, b: Image) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(CharacterFixtures.FRAME_SIZE.y):
		for x: int in range(CharacterFixtures.FRAME_SIZE.x):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				out.append(Vector2i(x, y))
	return out


static func _cell_box(cells: Array[Vector2i]) -> Rect2i:
	if cells.is_empty():
		return Rect2i()
	var lo: Vector2i = cells[0]
	var hi: Vector2i = cells[0]
	for c: Vector2i in cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)


#Frame 0 pixels the hair adds to a body plus hat bake above the hat top of their column.
static func _above_hat(body: String, hat: String, hair: String, tops: PackedInt32Array) -> int:
	var cells: Array[Vector2i] = _diff_cells(_frame("K", {"body": body, "hat": hat}),
		_frame("K", {"body": body, "hat": hat, "hair_front": hair}))
	return cells.filter(func(c: Vector2i) -> bool: return c.y < maxi(tops[c.x], 0)).size()


#Frame 0 pixels where the bake of parts differs from the same bake without hair_back.
static func _hairless_diff(parts: Dictionary) -> int:
	var bare: Dictionary = parts.duplicate()
	bare.erase("hair_back")
	return _diff_cells(_frame("M", parts, 1), _frame("M", bare, 1)).size()


static func _case_bake(res: Dictionary) -> void:
	var bad: Array[String] = []
	for seed_i: int in range(1, BAKES + 1):
		var idle: Image = CharacterBaker.bake_frame(CharacterAppearance.roll(seed_i), 0, 0)
		if idle == null or idle.get_size() != CharacterFixtures.FRAME_SIZE or _opaque(idle) == 0:
			bad.append("%d %s" % [seed_i, idle.get_size() if idle != null else Vector2i(-1, -1)])
	TestFixtures.check(res, "bake_frame gives a 64x72 idle frame with opaque pixels", bad.is_empty(),
		TestFixtures.detail(bad, BAKES, "seeds"))
	var app: CharacterAppearance = CharacterAppearance.roll(1)
	var sheet: Image = CharacterBaker.bake_sheet(app)
	TestFixtures.check(res, "bake_sheet gives a 576x432 RGBA8 sheet",
		sheet != null and sheet.get_size() == SHEET_SIZE and sheet.get_format() == Image.FORMAT_RGBA8,
		"%s" % [sheet.get_size() if sheet != null else Vector2i(-1, -1)])
	var frame: Image = CharacterBaker.bake_frame(app, 0, 0)
	var same: bool = sheet != null and frame != null \
		and CharacterFixtures.rgba8(sheet.get_region(Rect2i(Vector2i.ZERO, CharacterFixtures.FRAME_SIZE))).get_data() \
			== CharacterFixtures.rgba8(frame).get_data()
	TestFixtures.check(res, "the idle frame matches the top-left cell of the sheet", same, "seed 1")
	var tex: ImageTexture = CharacterBaker.texture(app)
	TestFixtures.check(res, "texture(app) returns one cached texture per seed",
		tex != null and CharacterBaker.texture(app) == tex and CharacterBaker.texture(CharacterAppearance.roll(1)) == tex,
		"%s" % [tex])
