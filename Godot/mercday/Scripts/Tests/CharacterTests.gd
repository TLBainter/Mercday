class_name CharacterTests

#The random character builder: the parts library, the appearance resource and its roll, the gradient recolor,
#the baked sheet, the character scene and portrait, the gear icon recolor and the NPC preview atlas.
#Run with the character-tests harness flag.

const CHARACTER_SCENE: String = "res://Scenes/characterScene.tscn"
const PORTRAIT_SCENE: String = "res://Scenes/GUI/Shared/MercPortrait.tscn"
const PREVIEW_DIR: String = "user://character_tests"
const GENDERS: Array[String] = ["F", "M", "K", "U"]
const BODY_GENDERS: Array[String] = ["F", "M", "K"]
const GROUPS: Array[String] = ["skin", "hair", "eyes", "common"]
const KEEP_LINE: String = "importer=\"keep\""
#Raw part sheets and frames (part space); bake output (bake space) sits HEADROOM rows lower in a taller frame.
const PART_CELL: Vector2i = Vector2i(576, 384)
const PART_FRAME: Vector2i = Vector2i(64, 64)
const SHEET_SIZE: Vector2i = CharacterBaker.SHEET_SIZE
const FRAME_SIZE: Vector2i = CharacterBaker.FRAME_SIZE
const HEADROOM_SHIFT: Vector2i = Vector2i(0, CharacterBaker.HEADROOM)
const ROLLS: int = 200
const BAKES: int = 5
const GEAR_ROLLS: int = 5
const PREVIEW_COUNT: int = 12
const PORTRAIT_SEED: int = 4321
const VIEW_SEED: int = 8765
const SAVE_SEED: int = 7
const SAVE_PATH: String = "user://appearance_test.tres"
const LOG_JSON: String = "res://_logs/npc_preview.json"
const LOG_SEEDS: int = 3
const FAMILY_SEEDS: int = 50
const BEARD_SEEDS: int = 300
const FOLD_SEEDS: int = 80
const CLOAK_SEEDS: int = 40
#A profile name no TSV row uses.
const FAMILY_ANCESTRY: String = "Test Family Ancestry"
#Recolor probe: a base color, its 0.299/0.587/0.114 luminance in 0..255, and a mask key.
const PROBE_RGBA: Vector4i = Vector4i(220, 200, 180, 180)
const PROBE_LUM: int = 204
const PROBE_KEY: Vector3i = Vector3i(10, 20, 30)
const LUM_SLACK: int = 2
#Sheet frames after set_motion(0, 2), set_motion(7, 1) and idle().
const WANT_FRAMES: Array[int] = [2, 13, 0]
const EYE_WHITE_SEEDS: int = 30
#Eye white row 5 is black; frame 0 of a body shows 4 to 10 eye white pixels.
const EYE_WHITE_ROW: int = 5
const EYE_WHITE_MIN: int = 4
const EYE_WHITE_MAX: int = 10
const WINGS_SEEDS: int = 40
const HUE_SEEDS: int = 30
const HUE_AVOID: Array[String] = ["skin", "hair"]
const COMMON_GROUP: String = "common"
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
const STEEL_BODY: String = "SJ_U_SV_body_p01"
const STEEL_FAMILY: String = "SJ_X_SV_body_p01"
const STEEL_SKIN_ROW: int = 95
const STEEL_RAW_LIGHT: Color = Color8(0xf6, 0xe3, 0x9a)
const STEEL_MIN_DIFF: int = 100
#Bodies drawn without eye whites; every body gets the eye white region at index load, so they are named here.
const NO_EYE_WHITE_BODIES: Array[String] = ["GOB_K_SV_body_p01", "ORC_U_SV_body_p01", "ALN_U_SV_body_p01",
	"FAI_K_SV_body_p01", "WLF_U_SV_body_p01", "DRG_U_SV_body_p01", "AMP_U_SV_body_p01"]
#Bodies whose eye white key is painted in the mask (the Steeljoint lens): at least EYE_WHITE_MIN, no upper bound,
#all within AUTHORED_WHITE_RADIUS of an eyes pixel.
const AUTHORED_WHITE_BODIES: Array[String] = [STEEL_BODY]
const AUTHORED_WHITE_RADIUS: int = 2
const STEEL_LENS: Color = Color8(0x1c, 0x1f, 0x24)
#Phase 2 bodies by pack token (the kid packs keyed K), their extra parts by slot, and the profiles that must weight
#indexed families.
const NEW_BODY_PACKS: Array[String] = ["GOB", "ORC", "ALN", "FAI", "WLF", "DRG", "AMP", "FEL", "ELE"]
const KID_BODY_PACKS: Array[String] = ["GOB", "FAI"]
const KID_PROFILE_BODIES: Dictionary = {"Moet": "GOB_K_SV_body_p01", "Fairy": "FAI_K_SV_body_p01"}
const KID_PROFILE_SEEDS: int = 20
const NEW_PARTS: Dictionary = {"ORC_U_SV_FacialMark1_p01": "facial_mark", "FAI_K_SV_Wings1_p01": "wings"}
const NEW_PROFILES: Dictionary = {"Moet": "ancestry", "Fairy": "ancestry", "Hibridia": "ancestry", "Dwarf": "ancestry",
	"Scalefolk": "bloodline", "Amphibifolk": "bloodline", "Megafolk": "bloodline"}
const GOB_BODY: String = "GOB_K_SV_body_p01"
const GOB_SKIN_ROW: int = 96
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


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	CharacterParts.reset()
	_case_index(res)
	_case_lookup(res)
	_case_palettes(res)
	_case_odds(res)
	_case_families(res)
	_case_fold_roll(res)
	_case_cloak_pair(res)
	_case_overrides(res)
	_case_shape_fold(res)
	_case_cross_fold(res)
	_case_no_fit(res)
	_case_custom_colors(res)
	_case_palette_ramp(res)
	_case_roll(res)
	_case_beard_female(res)
	_case_beard_kid(res)
	_case_kid_beards(res)
	_case_body_age(res)
	_case_units(res)
	_case_ears_split(res)
	_case_elements(res)
	_case_clothing_hue(res)
	_case_log(res)
	_case_save(res)
	_case_generator(res)
	_case_recolor(res)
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
	_case_steeljoint_body(res)
	_case_new_bodies(res)
	_case_wings(res)
	_case_eye_white_mask(res)
	_case_eye_white_roll(res)
	_case_eye_white_bake(res)
	_case_eye_white_palette(res)
	await _case_sprite(res, host)
	await _case_portrait(res, host)
	_case_gear(res)
	_case_preview(res)
	return TestFixtures.summarize(res, "CHARACTER")


static func _index_parts() -> Array:
	return CharacterParts.index().get("parts", []) as Array


static func _index_slots() -> Array[String]:
	var out: Array[String] = []
	for slot: Variant in CharacterParts.index().get("slots", []) as Array:
		out.append(String(slot))
	return out


static func _opaque(img: Image) -> int:
	return GuiIconTests.count_pixels(img, GuiIconTests.is_opaque)


static func _rgba(c: Color) -> Vector4i:
	return Vector4i(c.r8, c.g8, c.b8, c.a8)


static func _rgba8(img: Image) -> Image:
	var out: Image = img.duplicate() as Image
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	return out


#Frame 0 of a part space sheet as it lands in bake space: HEADROOM transparent rows above the 64x64 frame.
static func _bake_space(img: Image) -> Image:
	var out: Image = Image.create_empty(FRAME_SIZE.x, FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	out.blit_rect(_rgba8(img), Rect2i(Vector2i.ZERO, PART_FRAME), HEADROOM_SHIFT)
	return out


static func _case_index(res: Dictionary) -> void:
	var index: Dictionary = CharacterParts.index()
	var parts: Array = _index_parts()
	TestFixtures.check(res, "the parts index loads at version 1 with parts listed",
		int(index.get("version", 0)) == 1 and not parts.is_empty(),
		"version %s, %d parts" % [index.get("version"), parts.size()])
	var slots: Array[String] = _index_slots()
	var missing: Array[String] = []
	var twins: Array[String] = []
	var slotless: Array[String] = []
	var genderless: Array[String] = []
	for entry: Variant in parts:
		var part: Dictionary = entry as Dictionary
		var id: String = String(part.get("id", ""))
		var path: String = "%s/%s" % [CharacterParts.ROOT, String(part.get("file", ""))]
		if not FileAccess.file_exists(path):
			missing.append(id)
		elif not FileAccess.file_exists(path + ".import"):
			twins.append(id)
		var slot: String = String(part.get("slot", ""))
		if not slots.has(slot) and slot != CharacterParts.EXCLUDED_SLOT:
			slotless.append("%s %s" % [id, part.get("slot")])
		if not GENDERS.has(String(part.get("gender", ""))):
			genderless.append("%s %s" % [id, part.get("gender")])
	TestFixtures.check(res, "every listed part file exists", missing.is_empty(),
		TestFixtures.detail(missing, parts.size(), "parts"))
	TestFixtures.check(res, "every part file has an import twin", twins.is_empty(),
		TestFixtures.detail(twins, parts.size(), "parts"))
	TestFixtures.check(res, "every part names a listed slot", slotless.is_empty(),
		TestFixtures.detail(slotless, parts.size(), "parts"))
	TestFixtures.check(res, "every part is F, M, K or U", genderless.is_empty(),
		TestFixtures.detail(genderless, parts.size(), "parts"))
	var twin_text: String = ""
	if not parts.is_empty():
		var first_file: String = String((parts[0] as Dictionary).get("file", ""))
		twin_text = FileAccess.get_file_as_string("%s/%s.import" % [CharacterParts.ROOT, first_file])
	TestFixtures.check(res, "an import twin keeps the PNG as a plain file", twin_text.contains(KEEP_LINE),
		twin_text.strip_edges().replace("\n", " "))
	var palettes: Dictionary = index.get("palettes", {}) as Dictionary
	var absent: Array[String] = []
	for group: String in GROUPS:
		var entry: Dictionary = palettes.get(group, {}) as Dictionary
		if not FileAccess.file_exists("%s/%s" % [CharacterParts.ROOT, String(entry.get("file", ""))]):
			absent.append(group)
	TestFixtures.check(res, "the index lists a palette file for all four groups", absent.is_empty(),
		TestFixtures.detail(absent, GROUPS.size(), "groups"))


static func _case_lookup(res: Dictionary) -> void:
	var misfit: Array[String] = []
	var empty: Array[String] = []
	for slot: String in _index_slots():
		for gender: String in BODY_GENDERS:
			var options: Array[Dictionary] = CharacterParts.parts(slot, gender)
			if slot == "body" and options.is_empty():
				empty.append(gender)
			for part: Dictionary in options:
				if String(part.get("slot", "")) != slot or not [gender, "U"].has(String(part.get("gender", ""))):
					misfit.append("%s %s %s" % [slot, gender, part.get("id")])
	TestFixtures.check(res, "parts(slot, gender) returns only that slot in that gender or U", misfit.is_empty(),
		TestFixtures.detail(misfit, misfit.size(), "parts"))
	TestFixtures.check(res, "every body gender has at least one body part", empty.is_empty(), "missing %s" % [empty])
	var masked: Dictionary = {}
	var plain: Dictionary = {}
	for entry: Variant in _index_parts():
		var part: Dictionary = entry as Dictionary
		if bool(part.get("has_mask", false)):
			if masked.is_empty():
				masked = part
		elif plain.is_empty():
			plain = part
	var bad: Array[String] = []
	for part: Dictionary in [masked, plain]:
		if part.is_empty():
			continue
		var id: String = String(part["id"])
		if CharacterParts.part(id).get("id") != id:
			bad.append("%s lookup" % id)
		var pair: Array[Image] = CharacterParts.load_pair(id)
		if pair.size() != 2 or pair[0] == null or pair[0].get_size() != PART_CELL:
			bad.append("%s base" % id)
		elif bool(part.get("has_mask", false)) != (pair[1] != null):
			bad.append("%s mask presence" % id)
		elif pair[1] != null and pair[1].get_size() != PART_CELL:
			bad.append("%s mask size" % id)
	TestFixtures.check(res, "part(id) finds a part and load_pair gives a 576x384 base and a mask only when masked",
		bad.is_empty() and not masked.is_empty(), "%s masked %s plain %s" % [bad, masked.get("id"), plain.get("id")])


static func _case_palettes(res: Dictionary) -> void:
	var bad: Array[String] = []
	for group: String in GROUPS:
		var count: int = CharacterParts.palette_rows(group)
		var row: Image = CharacterParts.palette_row(group, 0) if count > 0 else null
		if count <= 0 or row == null or row.get_size() != Vector2i(256, 1):
			bad.append("%s rows %d" % [group, count])
	TestFixtures.check(res, "skin, hair, eyes and common each hold gradient rows 256 wide", bad.is_empty(),
		TestFixtures.detail(bad, GROUPS.size(), "groups"))


static func _sorted(list: Array) -> Array[String]:
	var out: Array[String] = []
	for item: Variant in list:
		out.append(String(item))
	out.sort()
	return out


static func _case_odds(res: Dictionary) -> void:
	var slots: Array[String] = _index_slots()
	var rolled: Array[String] = _sorted(slots.filter(func(slot: String) -> bool:
		return slot != "body" and not (slot in CharacterOdds.PARTNER_SLOTS + CharacterParts.ATTACH_SLOTS)))
	var covered: Array[String] = []
	for unit: String in CharacterOdds.UNITS:
		covered.append_array(CharacterOdds.unit_slots(unit))
	var keyed: bool = _sorted(CharacterOdds.UNIT_ODDS.keys()) == _sorted(CharacterOdds.UNITS)
	TestFixtures.check(res, "UNITS cover every slot except body, partners and attachments once",
		not rolled.is_empty() and _sorted(covered) == rolled and keyed, "units %s slots %s" % [_sorted(covered), rolled])
	var layers: Array[String] = _sorted(CharacterBaker.LAYER_ORDER)
	TestFixtures.check(res, "LAYER_ORDER draws every slot once", layers == _sorted(slots) and layers.size() == slots.size(),
		"%d layers %d slots" % [layers.size(), slots.size()])
	var ears: int = CharacterBaker.LAYER_ORDER.find("ears")
	var back: int = CharacterBaker.LAYER_ORDER.find("hair_back")
	var front: int = CharacterBaker.LAYER_ORDER.find("hair_front")
	TestFixtures.check(res, "ears draw above hair_back and below hair_front", back >= 0 and ears > back and ears < front,
		"ears %d hair_back %d hair_front %d" % [ears, back, front])
	TestFixtures.check(res, "equipment tables map by rank and share the common palette",
		CharacterParts.equip_group(0) == "equip1" and CharacterParts.equip_group(4) == "equip5"
		and CharacterParts.equip_group(5) == CharacterParts.DEFAULT_GROUP
		and CharacterParts.palette_group("equip3") == CharacterParts.DEFAULT_GROUP
		and CharacterParts.palette_group("skin") == "skin", "%s" % [CharacterParts.EQUIP_GROUPS])


#No pool: the hair link fills both or neither, groups fill one slot, a partnered cloak1 always wears its cloak2.
static func _case_units(res: Dictionary) -> void:
	var half_hair: Array[String] = []
	var both: Array[String] = []
	var cloaks: Array[String] = []
	var cloaked: int = 0
	for seed_i: int in range(1, ROLLS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i)
		if app.part_id("hair_front").is_empty() != app.part_id("hair_back").is_empty():
			half_hair.append(str(seed_i))
		for pair: Array in [["glasses", "mask"], ["accessory", "headband"], ["ears", "beast_ears"]]:
			if not app.part_id(String(pair[0])).is_empty() and not app.part_id(String(pair[1])).is_empty():
				both.append("%d %s" % [seed_i, pair[0]])
		var back: String = app.part_id("cloak1")
		var front: String = app.part_id("cloak2")
		if back.is_empty():
			if not front.is_empty():
				cloaks.append("%d %s without cloak1" % [seed_i, front])
			continue
		var want: String = CharacterParts.cloak_partner(back)
		if String(CharacterParts.part(want).get("slot", "")) != CharacterParts.CLOAK_FRONT_SLOT:
			var fam: String = CharacterParts.cloak_partner(CharacterParts.family(back))
			want = CharacterParts.family_member("cloak2", fam, app.gender) if not fam.is_empty() else ""
		cloaked += 1
		if front != want:
			cloaks.append("%d %s wants '%s' has '%s'" % [seed_i, back, want, front])
	TestFixtures.check(res, "the hair link never fills just one of hair_front and hair_back", half_hair.is_empty(),
		TestFixtures.detail(half_hair, ROLLS, "seeds"))
	TestFixtures.check(res, "glasses|mask, accessory|headband and ears|beast_ears never fill both slots", both.is_empty(),
		TestFixtures.detail(both, ROLLS, "seeds"))
	TestFixtures.check(res, "a partnered cloak1 wears its cloak2 and no cloak2 comes alone",
		cloaked > 0 and cloaks.is_empty(), "%d cloaked, %s" % [cloaked, TestFixtures.detail(cloaks, ROLLS, "seeds")])


#No pool: open ears|beast_ears rolls favor ears by OPEN_SLOT_WEIGHTS; both slots roll when both have parts.
static func _case_ears_split(res: Dictionary) -> void:
	var ears: int = 0
	var beast: int = 0
	for seed_i: int in range(1, ROLLS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i)
		if not app.part_id("ears").is_empty():
			ears += 1
		if not app.part_id("beast_ears").is_empty():
			beast += 1
	var slots: Array = _index_parts().map(func(p: Variant) -> String: return String((p as Dictionary).get("slot", "")))
	var indexed: bool = slots.has("ears") and slots.has("beast_ears")
	TestFixtures.check(res, "open ears|beast_ears rolls pick ears more often than beast_ears",
		ears > beast and (not indexed or beast > 0), "ears %d beast_ears %d of %d" % [ears, beast, ROLLS])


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
	var hair: Image = Image.create_empty(FRAME_SIZE.x, FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	hair.fill(Color.RED)
	var first: Image = CharacterBaker.clip_under_hat(hair, Rect2i(Vector2i.ZERO, FRAME_SIZE), tops)
	var second: Image = CharacterBaker.clip_under_hat(hair, Rect2i(Vector2i(64, FRAME_SIZE.y), FRAME_SIZE), tops)
	var third: Image = CharacterBaker.clip_under_hat(hair, Rect2i(Vector2i(128, 0), FRAME_SIZE), tops)
	var bad: Array[String] = []
	for y: int in range(FRAME_SIZE.y):
		if (first.get_pixel(10, y).a8 == 0) != (y < 20):
			bad.append("frame 0 x 10 y %d" % y)
		if (second.get_pixel(6, y).a8 == 0) != (y < 80 - FRAME_SIZE.y):
			bad.append("frame 1 x 70 y %d" % (y + FRAME_SIZE.y))
		if third.get_pixel(10, y).a8 != 255:
			bad.append("frame 2 x 138 y %d" % y)
	TestFixtures.check(res, "a clipped layer is empty above the hat top in a hat cell and whole in a hatless one",
		bad.is_empty(), TestFixtures.detail(bad, FRAME_SIZE.y * 3, "pixels"))


static func _case_hat_edge(res: Dictionary) -> void:
	var hat: Image = Image.create_empty(SHEET_SIZE.x, SHEET_SIZE.y, false, Image.FORMAT_RGBA8)
	for x: int in range(20, 41):
		hat.set_pixel(x, 10, Color.WHITE)
	var tops: PackedInt32Array = CharacterBaker.tops_of(hat)
	var bad: Array[String] = []
	for x: int in range(SHEET_SIZE.x):
		var want: int = 10 if x < FRAME_SIZE.x else -1
		if tops[x] != want:
			bad.append("band 0 x %d top %d" % [x, tops[x]])
		if tops[SHEET_SIZE.x + x] != -1:
			bad.append("band 1 x %d top %d" % [x, tops[SHEET_SIZE.x + x]])
	TestFixtures.check(res, "tops_of carries the hat top to every column of a hat cell and leaves hatless cells at -1",
		bad.is_empty(), TestFixtures.detail(bad, SHEET_SIZE.x * 2, "columns"))
	var layer: Image = Image.create_empty(FRAME_SIZE.x * 2, FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	for p: Vector2i in [Vector2i(5, 5), Vector2i(5, 15), Vector2i(70, 5)]:
		layer.set_pixelv(p, Color.RED)
	var clipped: Image = CharacterBaker.clip_under_hat(layer, Rect2i(0, 0, FRAME_SIZE.x * 2, FRAME_SIZE.y), tops)
	TestFixtures.check(res, "clip_under_hat cuts beside the hat above its line and keeps pixels below it or in a hatless cell",
		clipped.get_pixel(5, 5).a8 == 0 and clipped.get_pixel(5, 15).a8 == 255 and clipped.get_pixel(70, 5).a8 == 255,
		"%d %d %d" % [clipped.get_pixel(5, 5).a8, clipped.get_pixel(5, 15).a8, clipped.get_pixel(70, 5).a8])
	var parts: Dictionary = EDGE_PARTS.duplicate()
	parts["hat"] = EDGE_HAT
	var missing: Array[String] = []
	for slot: Variant in parts:
		if CharacterParts.part(String(parts[slot])).is_empty():
			missing.append(String(parts[slot]))
	TestFixtures.check(res, "the hat edge bake parts are indexed", missing.is_empty(), ", ".join(missing))
	if not missing.is_empty():
		return
	var with_hair: Image = _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict(
		{"seed": 1, "gender": "F", "parts": parts}), 0, 0))
	var bare_parts: Dictionary = {"body": parts["body"], "hat": EDGE_HAT}
	var bare: Image = _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict(
		{"seed": 1, "gender": "F", "parts": bare_parts}), 0, 0))
	var real_tops: PackedInt32Array = CharacterBaker.hat_tops(EDGE_HAT)
	var above: Array[String] = []
	for x: int in range(FRAME_SIZE.x):
		if real_tops[x] == -1:
			above.append("x %d has no hat top" % x)
			continue
		for y: int in range(mini(real_tops[x], FRAME_SIZE.y)):
			if with_hair.get_pixel(x, y) != bare.get_pixel(x, y):
				above.append("x %d y %d" % [x, y])
	TestFixtures.check(res, "a real bake shows no hair pixel above the hat line in any column of frame 0",
		above.is_empty(), TestFixtures.detail(above, FRAME_SIZE.x, "pixels"))


#Beast ears recolor through the hair rows, so a cap must clip them above its line like hair.
static func _case_hat_beast_ears(res: Dictionary) -> void:
	TestFixtures.check(res, "beast_ears is a hat clipped slot", "beast_ears" in CharacterBaker.HAT_CLIPPED,
		", ".join(CharacterBaker.HAT_CLIPPED))
	var parts: Dictionary = {"body": "MZ_M_SV_body_p01", "beast_ears": "MZ_M_SV_BeastEars_p01",
		"hat": "MZ_M_SV_AccB_p09"}
	for slot: Variant in parts:
		if CharacterParts.part(String(parts[slot])).is_empty():
			return
	var eared: Image = _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict(
		{"seed": 1, "gender": "M", "parts": parts}), 0, 0))
	var bare: Image = _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict(
		{"seed": 1, "gender": "M", "parts": {"body": parts["body"], "hat": parts["hat"]}}), 0, 0))
	var tops: PackedInt32Array = CharacterBaker.hat_tops(String(parts["hat"]))
	var above: Array[String] = []
	for x: int in range(FRAME_SIZE.x):
		for y: int in range(mini(maxi(tops[x], 0), FRAME_SIZE.y)):
			if eared.get_pixel(x, y) != bare.get_pixel(x, y):
				above.append("x %d y %d" % [x, y])
	TestFixtures.check(res, "a cap bake shows no beast ear pixel above the hat line in frame 0", above.is_empty(),
		TestFixtures.detail(above, FRAME_SIZE.x, "pixels"))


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
	var missing: Array[String] = []
	for id: String in (HOOD_PARTS.values() + [CAP_HAT]):
		if CharacterParts.part(id).is_empty():
			missing.append(id)
	TestFixtures.check(res, "the hood bake parts are indexed", missing.is_empty(), ", ".join(missing))
	if missing.is_empty():
		var hood_diff: int = _hairless_diff(HOOD_PARTS)
		var cap_parts: Dictionary = HOOD_PARTS.duplicate()
		cap_parts["hat"] = CAP_HAT
		var cap_diff: int = _hairless_diff(cap_parts)
		TestFixtures.check(res, "a hood bake drops hair_back and equals its hairless twin; a cap bake still shows hair",
			hood_diff == 0 and cap_diff > 0, "hood %d, cap %d differing pixels" % [hood_diff, cap_diff])
	var hood_id: String = String(HOOD_PARTS["hat"])
	CharacterParts.set_hood_for_tests(CAP_HAT, 1)
	CharacterParts.set_hood_for_tests(hood_id, 0)
	CharacterBaker.reset()
	var forced: bool = CharacterBaker.is_hood(CAP_HAT) and not CharacterBaker.is_hood(hood_id)
	CharacterParts.set_hood_for_tests(CAP_HAT, -1)
	CharacterParts.set_hood_for_tests(hood_id, -1)
	CharacterBaker.reset()
	TestFixtures.check(res, "a hood override of TRUE or FALSE beats the automatic rule and clears back to it",
		forced and CharacterParts.hood_override(CAP_HAT) == -1 and not CharacterBaker.is_hood(CAP_HAT), "forced %s" % forced)
	var hoods: int = 0
	var hats: Array[Dictionary] = []
	for p: Variant in _index_parts():
		if String((p as Dictionary).get("slot", "")) == CharacterBaker.HAT_SLOT:
			hats.append(p as Dictionary)
	for p: Dictionary in hats:
		if CharacterBaker.is_hood(String(p.get("id", ""))):
			hoods += 1
	TestFixtures.check(res, "the automatic rule splits the indexed hats into hoods and others",
		hoods > 0 and hoods < hats.size(), "%d hoods, %d not" % [hoods, hats.size() - hoods])


#A fake attach_face entry pointing at an MZ beast ears sheet bakes with the M body and not the K body, unstored.
static func _case_attachments(res: Dictionary) -> void:
	var missing: Array[String] = []
	for id: String in [ATTACH_BODY, ATTACH_KID_BODY, ATTACH_SOURCE]:
		if CharacterParts.part(id).is_empty():
			missing.append(id)
	TestFixtures.check(res, "the attachment test parts are indexed", missing.is_empty(), ", ".join(missing))
	if not missing.is_empty():
		return
	TestFixtures.check(res, "attachments() is empty for a body without attachments and for an unknown body",
		CharacterParts.attachments(ATTACH_BODY).is_empty() and CharacterParts.attachments("nope").is_empty(),
		"%s" % [CharacterParts.attachments(ATTACH_BODY)])
	var data: Dictionary = {"seed": 1, "gender": "M", "parts": {"body": ATTACH_BODY}}
	var plain: Image = _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict(data), 0, 0))
	var app: CharacterAppearance = CharacterAppearance.from_dict(data)
	var tex_before: ImageTexture = CharacterBaker.texture(app)
	var entry: Dictionary = CharacterParts.part(ATTACH_SOURCE).duplicate(true)
	entry["slot"] = CharacterParts.ATTACH_SLOTS[2]
	CharacterParts.set_attachment_for_tests(ATTACH_FAKE, entry)
	CharacterBaker.reset()
	var attached: Image = _rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var diff: int = 0
	for y: int in range(FRAME_SIZE.y):
		for x: int in range(FRAME_SIZE.x):
			if plain.get_pixel(x, y) != attached.get_pixel(x, y):
				diff += 1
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
	var missing: Array[String] = []
	for id: String in [ATTACH_BODY, ATTACH_SOURCE, CAP_HAT, hood_id]:
		if CharacterParts.part(id).is_empty():
			missing.append(id)
	TestFixtures.check(res, "the attach_ears test parts are indexed", missing.is_empty(), ", ".join(missing))
	if not missing.is_empty():
		return
	CharacterParts.set_hood_for_tests(hood_id, 1)
	CharacterParts.set_hood_for_tests(CAP_HAT, 0)
	CharacterBaker.reset()
	var plain: Array[Image] = [_ears_frame(""), _ears_frame(hood_id), _ears_frame(CAP_HAT)]
	var entry: Dictionary = CharacterParts.part(ATTACH_SOURCE).duplicate(true)
	entry["slot"] = "attach_ears"
	CharacterParts.set_attachment_for_tests(ATTACH_EARS_FAKE, entry)
	CharacterBaker.reset()
	var bare: Array[Vector2i] = _diff_cells(plain[0], _ears_frame(""))
	var hooded: Array[Vector2i] = _diff_cells(plain[1], _ears_frame(hood_id))
	var capped: Array[Vector2i] = _diff_cells(plain[2], _ears_frame(CAP_HAT))
	var tops: PackedInt32Array = CharacterBaker.hat_tops(CAP_HAT)
	var above: int = capped.filter(func(c: Vector2i) -> bool: return c.y < maxi(tops[c.x], 0)).size()
	CharacterParts.set_attachment_for_tests(ATTACH_EARS_FAKE, {})
	CharacterParts.set_hood_for_tests(hood_id, -1)
	CharacterParts.set_hood_for_tests(CAP_HAT, -1)
	CharacterBaker.reset()
	TestFixtures.check(res, "an attach_ears attachment is hidden under a hood", hooded.is_empty(),
		"%d differing pixels under %s" % [hooded.size(), hood_id])
	TestFixtures.check(res, "an attach_ears attachment is clipped under a cap", above == 0,
		"%d of %d added pixels above the %s line" % [above, capped.size(), CAP_HAT])
	TestFixtures.check(res, "an attach_ears attachment draws bareheaded", bare.size() >= ATTACH_MIN_DIFF,
		"%d differing pixels" % bare.size())
	_gob_ears(res, hood_id)


#The goblin ear is a K ears-slot part: it draws over MZ back hair and hides under a hood that covers the ear box.
static func _gob_ears(res: Dictionary, hood_id: String) -> void:
	var slot: String = String(CharacterParts.part(GOB_EARS).get("slot", ""))
	var listed: Array[String] = CharacterParts.attachments(GOB_BODY)
	TestFixtures.check(res, "the goblin ears are an ears part and the GOB body has no attachments",
		slot == "ears" and listed.is_empty(), "slot %s attachments %s" % [slot, listed])
	TestFixtures.check(res, "the goblin ears roll for K bodies and not for M bodies",
		_has_part(CharacterParts.parts("ears", "K"), GOB_EARS) and not _has_part(CharacterParts.parts("ears", "M"), GOB_EARS),
		"K %s M %s" % [_has_part(CharacterParts.parts("ears", "K"), GOB_EARS),
			_has_part(CharacterParts.parts("ears", "M"), GOB_EARS)])
	var back: String = _lowest_kid("MZ", "hair_back")
	if back.is_empty():
		TestFixtures.check(res, "an MZ K hair_back is indexed", false, "none")
		return
	var eared: Dictionary = {"body": GOB_BODY, "ears": GOB_EARS}
	var haired: Dictionary = eared.duplicate()
	haired["hair_back"] = back
	var cells: Array[Vector2i] = _diff_cells(_kid_frame(eared), _kid_frame(haired))
	var ear: Image = _bake_space(CharacterParts.load_pair(GOB_EARS)[0])
	var on_ear: int = cells.filter(func(c: Vector2i) -> bool:
		return GOB_EAR_BOX.has_point(c) and ear.get_pixelv(c).a8 >= CharacterPartsBuilder.SOLID_ALPHA).size()
	TestFixtures.check(res, "MZ back hair shows on the GOB body and the ear draws over it",
		cells.size() >= HAIR_MIN_PIXELS and on_ear == 0, "%s: %d differing, %d on ear pixels" % [back, cells.size(), on_ear])
	var earless_parts: Dictionary = {"body": GOB_BODY, "hair_back": back, "hat": hood_id}
	var hooded_parts: Dictionary = earless_parts.duplicate()
	hooded_parts["ears"] = GOB_EARS
	CharacterParts.set_hood_for_tests(hood_id, 1)
	CharacterBaker.reset()
	var hooded: Image = _kid_frame(hooded_parts)
	var earless: Image = _kid_frame(earless_parts)
	var covered: int = _diff_cells(_kid_frame({"body": GOB_BODY}), earless).filter(func(c: Vector2i) -> bool:
		return GOB_EAR_BOX.has_point(c)).size()
	CharacterParts.set_hood_for_tests(hood_id, -1)
	CharacterBaker.reset()
	var shown: int = _diff_cells(earless, hooded).filter(func(c: Vector2i) -> bool: return GOB_EAR_BOX.has_point(c)).size()
	if covered == 0:
		print("GOB ear hood check dropped: %s leaves the ear box uncovered" % hood_id)
		return
	TestFixtures.check(res, "a hood hides the goblin ear: the ear box matches the earless hood bake", shown == 0,
		"%d of %d box pixels differ, hood covers %d" % [shown, GOB_EAR_BOX.get_area(), covered])


static func _has_part(list: Array[Dictionary], id: String) -> bool:
	return list.any(func(p: Dictionary) -> bool: return String(p.get("id", "")) == id)


#Frame 0 of the attachment body, with the hat when hat is not empty.
static func _ears_frame(hat: String) -> Image:
	var parts: Dictionary = {"body": ATTACH_BODY}
	if not hat.is_empty():
		parts["hat"] = hat
	return _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict({"seed": 1, "gender": "M", "parts": parts}), 0, 0))


#The Megafolk body lists its three attachments in id order; its frame 0 bake fills pixels past the bare body and
#shows ivory tusk pixels; the appearance stores no attachment slot.
static func _ele_attachments(res: Dictionary) -> void:
	var listed: Array[String] = CharacterParts.attachments(ELE_BODY)
	print("ELE attachments %s" % [listed])
	TestFixtures.check(res, "attachments() lists the ELE trunk, far tusk and near tusk in id order",
		listed == ELE_ATTACHMENTS, "%s" % [listed])
	var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "M", "parts": {"body": ELE_BODY},
		"colors": {"skin": {"group": "skin", "row": ELE_SKIN_ROW}}})
	var baked: Image = _rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var raw: Image = _bake_space(CharacterParts.load_pair(ELE_BODY)[0])
	var filled: int = 0
	var ivory: int = 0
	for y: int in range(FRAME_SIZE.y):
		for x: int in range(FRAME_SIZE.x):
			var c: Color = baked.get_pixel(x, y)
			if c.a8 > 0 and raw.get_pixel(x, y).a8 == 0:
				filled += 1
			if c.a8 > 0 and _rgba(c) == _rgba(ELE_IVORY):
				ivory += 1
	var keys: Array = app.to_dict()["parts"].keys()
	var stored: bool = CharacterParts.ATTACH_SLOTS.any(func(slot: String) -> bool: return keys.has(slot))
	TestFixtures.check(res, "a skin row 102 bake of the ELE body fills 80+ pixels past the body with ivory tusks, unstored",
		filled >= ELE_MIN_FILLED and ivory > 0 and not stored, "%d filled, %d ivory, keys %s" % [filled, ivory, keys])


#Foreign-pack parts on FAI_K and GOB_K move by the body's align offsets; own-pack parts stay; hats clip shifted.
static func _case_kid_align(res: Dictionary) -> void:
	var fai: Array[Vector2i] = CharacterParts.align(FAI_BODY, "MZ")
	var gob: Array[Vector2i] = CharacterParts.align(GOB_BODY, "MZ")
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
		var cells: Array[Vector2i] = _diff_cells(_kid_frame({"body": body}), _kid_frame({"body": body, "hair_front": hair}))
		boxes.append(_cell_box(cells))
		counts.append(cells.size())
	TestFixtures.check(res, "a foreign hair part shifts by the frame 0 offset",
		boxes[0].position - boxes[1].position == fai[0] and mini(counts[0], counts[1]) >= HAIR_MIN_PIXELS,
		"%s FAI %s MZ %s pixels %s offset %s" % [hair, boxes[0], boxes[1], counts, fai[0]])
	var own: Array[Vector2i] = _diff_cells(_kid_frame({"body": FAI_BODY}), _kid_frame({"body": FAI_BODY, "wings": FAI_WINGS}))
	var raw: Image = _bake_space(CharacterParts.load_pair(FAI_WINGS)[0])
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
	var missing: Array[String] = []
	for id: String in [GOB_EARS, ELE_EARS, MZ_KID_EARS, MZ_KID_BODY, TRI_KID_BODY, ATTACH_BODY, CAP_HAT]:
		if CharacterParts.part(id).is_empty():
			missing.append(id)
	TestFixtures.check(res, "the ears align test parts are indexed", missing.is_empty(), ", ".join(missing))
	if not missing.is_empty():
		return
	var on_mz: Array[Vector2i] = CharacterParts.align_between(GOB_EARS, MZ_KID_BODY)
	var on_tri: Array[Vector2i] = CharacterParts.align_between(GOB_EARS, TRI_KID_BODY)
	var gob_mz: Array[Vector2i] = CharacterParts.align(GOB_BODY, "MZ")
	var gob_tri: Array[Vector2i] = CharacterParts.align(GOB_BODY, "TRI")
	print("EARS_ALIGN GOB ears frame 0 on MZ_K %s on TRI_K %s" % [on_mz.slice(0, 1), on_tri.slice(0, 1)])
	TestFixtures.check(res, "goblin ears on MZ_K and TRI_K take the negated GOB_K align against MZ and TRI",
		not on_mz.is_empty() and not on_tri.is_empty() and not gob_mz.is_empty() and not gob_tri.is_empty()
			and on_mz[0] == -gob_mz[0] and on_tri[0] == -gob_tri[0], "MZ %s TRI %s" % [on_mz.slice(0, 1), on_tri.slice(0, 1)])
	TestFixtures.check(res, "align_between is empty for own-pack and alignless parts and the body align otherwise",
		CharacterParts.align_between(GOB_EARS, GOB_BODY).is_empty()
			and CharacterParts.align_between(MZ_KID_EARS, GOB_BODY) == gob_mz
			and CharacterParts.align_between(ELE_EARS, ATTACH_BODY).is_empty(),
		"GOB %s MZ ears %d ELE %s" % [CharacterParts.align_between(GOB_EARS, GOB_BODY).size(),
			CharacterParts.align_between(MZ_KID_EARS, GOB_BODY).size(), CharacterParts.align_between(ELE_EARS, ATTACH_BODY)])
	var raw: Rect2i = _raw_hat_box(GOB_EARS)
	var on_body: Array[Vector2i] = _diff_cells(_kid_frame({"body": MZ_KID_BODY}),
		_kid_frame({"body": MZ_KID_BODY, "ears": GOB_EARS}))
	var want: Vector2i = raw.position + HEADROOM_SHIFT + (on_mz[0] if not on_mz.is_empty() else Vector2i.ZERO)
	TestFixtures.check(res, "goblin ears on MZ_K frame 0 land at the raw ear box in bake space plus the negated align",
		on_body.size() >= EARS_MIN_PIXELS and _cell_box(on_body).position == want,
		"%d pixels box %s want %s" % [on_body.size(), _cell_box(on_body), want])
	var own: Array[Vector2i] = _diff_cells(_kid_frame({"body": GOB_BODY}), _kid_frame({"body": GOB_BODY, "ears": GOB_EARS}))
	TestFixtures.check(res, "goblin ears on GOB_K frame 0 sit at the raw ear box in bake space",
		own.size() >= EARS_MIN_PIXELS and _cell_box(own).position == raw.position + HEADROOM_SHIFT,
		"%d pixels box %s raw %s" % [own.size(), _cell_box(own), raw])
	TestFixtures.check(res, "ears is a hat clipped and hood hidden slot",
		"ears" in CharacterBaker.HAT_CLIPPED and "ears" in CharacterBaker.HOOD_HIDDEN,
		"%s | %s" % [CharacterBaker.HAT_CLIPPED, CharacterBaker.HOOD_HIDDEN])
	var hood_id: String = String(HOOD_PARTS["hat"])
	CharacterParts.set_hood_for_tests(hood_id, 1)
	CharacterParts.set_hood_for_tests(CAP_HAT, 0)
	CharacterBaker.reset()
	var hidden: Array[Vector2i] = _diff_cells(_kid_frame({"body": GOB_BODY, "hat": hood_id}),
		_kid_frame({"body": GOB_BODY, "ears": GOB_EARS, "hat": hood_id}))
	var capped: Array[Vector2i] = _diff_cells(_kid_frame({"body": GOB_BODY, "hat": CAP_HAT}),
		_kid_frame({"body": GOB_BODY, "ears": GOB_EARS, "hat": CAP_HAT}))
	var tops: PackedInt32Array = CharacterBaker._tops_on(CAP_HAT, GOB_BODY)
	var above: int = capped.filter(func(c: Vector2i) -> bool: return c.y < maxi(tops[c.x], 0)).size()
	CharacterParts.set_hood_for_tests(hood_id, -1)
	CharacterParts.set_hood_for_tests(CAP_HAT, -1)
	TestFixtures.check(res, "a hood hides the goblin ears on GOB_K", hidden.is_empty(), "%d differing pixels" % hidden.size())
	TestFixtures.check(res, "a cap clips the goblin ears on GOB_K at its top line", above == 0 and not capped.is_empty(),
		"%d of %d ear pixels above the %s line" % [above, capped.size(), CAP_HAT])
	CharacterBaker.reset()
	CharacterParts.reset()


#Baked frames are 64x72; a kid hat on FAI_K lands HEADROOM rows down plus its align offset and keeps every pixel.
static func _case_hat_headroom(res: Dictionary) -> void:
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
		var added: Array[Vector2i] = _diff_cells(_kid_frame({"body": FAI_BODY}), _kid_frame({"body": FAI_BODY, "hat": hat}))
		var top: int = _cell_box(added).position.y if not added.is_empty() else -1
		var want: int = CharacterBaker.HEADROOM + raw[1] + CharacterParts.align(FAI_BODY, pack)[0].y
		if hat == HEADROOM_HATS[0]:
			tri_top = top
		print("HAT_HEADROOM %s on FAI_K frame 0: added %d raw solid %d top row %d want %d" % [hat, added.size(), raw[0], top, want])
		TestFixtures.check(res, "%s on FAI_K frame 0 keeps every pixel and tops out at HEADROOM + raw top + align y" % hat,
			raw[0] > 0 and added.size() == raw[0] and top == want,
			"added %d raw solid %d top %d want %d" % [added.size(), raw[0], top, want])
	var tri: String = HEADROOM_HATS[0]
	var ref: Array[Vector2i] = _diff_cells(_kid_frame({"body": MZ_KID_BODY}), _kid_frame({"body": MZ_KID_BODY, "hat": tri}))
	var raw_box: Rect2i = _raw_hat_box(tri)
	TestFixtures.check(res, "%s on MZ_K frame 0 is its raw frame 0 moved down by HEADROOM" % tri,
		raw_box.has_area() and _cell_box(ref) == Rect2i(raw_box.position + HEADROOM_SHIFT, raw_box.size),
		"bake %s raw %s" % [_cell_box(ref), raw_box])
	var hair: String = _lowest_kid("MZ", "hair_front")
	var above: int = _above_hat(FAI_BODY, tri, hair, CharacterBaker._tops_on(tri, FAI_BODY)) if not hair.is_empty() else -1
	TestFixtures.check(res, "hair stays clipped under %s placed on FAI_K" % tri, above == 0,
		"%s: %d pixels above the hat line" % [hair, above])
	TestFixtures.check(res, "the %s tip on FAI_K frame 0 uses the headroom rows" % tri,
		tri_top >= 0 and tri_top < CharacterBaker.HEADROOM, "top row %d, headroom %d" % [tri_top, CharacterBaker.HEADROOM])
	CharacterBaker.reset()


#[solid pixel count, top solid row] of frame 0 of the raw part sheet; top is -1 when it has none.
static func _raw_hat_frame(part_id: String) -> Array[int]:
	var raw: Image = _rgba8(CharacterParts.load_pair(part_id)[0])
	var count: int = 0
	var top: int = -1
	for y: int in range(PART_FRAME.y):
		for x: int in range(PART_FRAME.x):
			if raw.get_pixel(x, y).a8 >= CharacterPartsBuilder.SOLID_ALPHA:
				count += 1
				if top < 0:
					top = y
	return [count, top]


#Bounding box of the non-transparent pixels in frame 0 of the raw part sheet.
static func _raw_hat_box(part_id: String) -> Rect2i:
	var raw: Image = _rgba8(CharacterParts.load_pair(part_id)[0])
	var cells: Array[Vector2i] = []
	for y: int in range(PART_FRAME.y):
		for x: int in range(PART_FRAME.x):
			if raw.get_pixel(x, y).a8 > 0:
				cells.append(Vector2i(x, y))
	return _cell_box(cells)


#The lowest sorted K id of the pack in the slot, "" when none.
static func _lowest_kid(pack: String, slot: String) -> String:
	var ids: Array[String] = []
	for p: Variant in _index_parts():
		var d: Dictionary = p
		if String(d.get("pack", "")) == pack and String(d.get("gender", "")) == "K" and String(d.get("slot", "")) == slot:
			ids.append(String(d.get("id", "")))
	ids.sort()
	return ids[0] if not ids.is_empty() else ""


static func _kid_frame(parts: Dictionary) -> Image:
	return _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict({"seed": 0, "gender": "K", "parts": parts}), 0, 0))


static func _diff_cells(a: Image, b: Image) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(FRAME_SIZE.y):
		for x: int in range(FRAME_SIZE.x):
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
	var cells: Array[Vector2i] = _diff_cells(_kid_frame({"body": body, "hat": hat}),
		_kid_frame({"body": body, "hat": hat, "hair_front": hair}))
	return cells.filter(func(c: Vector2i) -> bool: return c.y < maxi(tops[c.x], 0)).size()


#Regions are read from the built index file, before the load adds the eye white region to every body.
static func _case_steeljoint_body(res: Dictionary) -> void:
	var part: Dictionary = CharacterParts.part(STEEL_BODY)
	var groups: Array[String] = []
	var built: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		CharacterParts.ROOT.path_join(CharacterParts.INDEX_FILE)))
	for p: Variant in (built as Dictionary).get("parts", []) if built is Dictionary else []:
		if String((p as Dictionary).get("id", "")) == STEEL_BODY:
			for r: Dictionary in (p as Dictionary).get("regions", []):
				groups.append(String(r.get("group", "")))
	groups.sort()
	TestFixtures.check(res, "the Steeljoint body is indexed as a U body of pack SJ with skin, eyes and eye white regions",
		String(part.get("gender", "")) == "U" and String(part.get("pack", "")) == "SJ"
			and groups == ["eye_white", "eyes", "skin"],
		"%s %s %s" % [part.get("gender"), part.get("pack"), groups])
	var fits: Array[bool] = []
	for g: String in BODY_GENDERS:
		fits.append(CharacterParts.parts("body", g).any(func(p: Dictionary) -> bool:
			return String(p.get("id", "")) == STEEL_BODY))
	TestFixtures.check(res, "the Steeljoint body fits F and M bodies and never K", fits == [true, true, false], "%s" % [fits])
	if part.is_empty():
		return
	var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "M", "parts": {"body": STEEL_BODY},
		"colors": {"skin": {"group": "skin", "row": STEEL_SKIN_ROW}}})
	var baked: Image = _rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var raw: Image = _bake_space(CharacterParts.load_pair(STEEL_BODY)[0])
	var diff: int = 0
	var raw_light: int = 0
	for y: int in range(FRAME_SIZE.y):
		for x: int in range(FRAME_SIZE.x):
			var c: Color = baked.get_pixel(x, y)
			if c != raw.get_pixel(x, y):
				diff += 1
			if c.a8 > 0 and c.r8 == STEEL_RAW_LIGHT.r8 and c.g8 == STEEL_RAW_LIGHT.g8 and c.b8 == STEEL_RAW_LIGHT.b8:
				raw_light += 1
	TestFixtures.check(res, "a skin row 95 bake of the Steeljoint body recolors the metal and keeps no raw brass light step",
		diff >= STEEL_MIN_DIFF and raw_light == 0 and STEEL_SKIN_ROW < CharacterParts.palette_rows("skin"),
		"%d differing, %d raw light, %d skin rows" % [diff, raw_light, CharacterParts.palette_rows("skin")])
	_steel_lens_bake(res)
	AppearanceProfiles.reset()
	var profile: AppearanceProfile = AppearanceProfiles.load_profile("ancestry", "Steeljoint")
	TestFixtures.check(res, "the Steeljoint ancestry weights the SJ body family",
		profile != null and profile.body_weights.has(STEEL_FAMILY), "%s" % [profile.body_weights if profile != null else null])


static func _case_new_bodies(res: Dictionary) -> void:
	var bad: Array[String] = []
	for pack: String in NEW_BODY_PACKS:
		var kid: bool = pack in KID_BODY_PACKS
		var gender: String = "K" if kid else "U"
		var id: String = "%s_%s_SV_body_p01" % [pack, gender]
		var part: Dictionary = CharacterParts.part(id)
		var fits: Array[bool] = []
		for g: String in BODY_GENDERS:
			fits.append(CharacterParts.parts("body", g).any(func(p: Dictionary) -> bool:
				return String(p.get("id", "")) == id))
		var want: Array[bool] = [true, true, false]
		if kid:
			want = [false, false, true]
		if String(part.get("gender", "")) != gender or String(part.get("pack", "")) != pack or fits != want:
			bad.append("%s %s %s %s" % [id, part.get("gender"), part.get("pack"), fits])
	for id: String in NEW_PARTS:
		if String(CharacterParts.part(id).get("slot", "")) != String(NEW_PARTS[id]):
			bad.append("%s slot %s" % [id, CharacterParts.part(id).get("slot")])
	TestFixtures.check(res, "the new bodies fit F and M only as U, GOB and FAI fit K only as K, the parts sit in their slots",
		bad.is_empty(), TestFixtures.detail(bad, NEW_BODY_PACKS.size() + NEW_PARTS.size(), "parts"))
	var off: Array[String] = []
	for profile_name: String in KID_PROFILE_BODIES:
		var pool: ResolvedPool = AppearanceRules.resolve_names(profile_name, "", "", "", "", 0)
		for seed_i: int in range(1, KID_PROFILE_SEEDS + 1):
			var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, pool)
			if app.gender != "K" or app.part_id("body") != String(KID_PROFILE_BODIES[profile_name]):
				off.append("%s seed %d %s %s" % [profile_name, seed_i, app.gender, app.part_id("body")])
	TestFixtures.check(res, "a Size 0 Moet rolls the GOB K body and a Size 0 Fairy the FAI K body on every seed",
		off.is_empty(), TestFixtures.detail(off, KID_PROFILE_SEEDS * KID_PROFILE_BODIES.size(), "rolls"))
	var families: Dictionary = {}
	for entry: Variant in _index_parts():
		if String((entry as Dictionary).get("slot", "")) == CharacterParts.BODY_SLOT:
			families[CharacterParts.family(String((entry as Dictionary).get("id", "")))] = true
	var loose: Array[String] = []
	AppearanceProfiles.reset()
	for profile_name: String in NEW_PROFILES:
		var kind: String = String(NEW_PROFILES[profile_name])
		var profile: AppearanceProfile = AppearanceProfiles.load_profile(kind, profile_name)
		if profile == null or profile.kind != kind or profile.profile_name != profile_name or not profile.sets_body():
			loose.append("%s did not load as a %s with bodies" % [profile_name, kind])
			continue
		for fam: Variant in profile.body_weights:
			if not families.has(String(fam)):
				loose.append("%s %s" % [profile_name, fam])
	TestFixtures.check(res, "the new profiles load and weight only body families present in the index",
		loose.is_empty(), TestFixtures.detail(loose, NEW_PROFILES.size(), "profiles"))
	_gob_bake(res)


#Frame 0 of the goblin body baked with its skin row: at least STEEL_MIN_DIFF pixels change and every eyes key pixel stays raw.
static func _gob_bake(res: Dictionary) -> void:
	var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "K", "parts": {"body": GOB_BODY},
		"colors": {"skin": {"group": "skin", "row": GOB_SKIN_ROW}}})
	var baked: Image = _rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var raw: Image = _bake_space(CharacterParts.load_pair(GOB_BODY)[0])
	var eyes: Array[Vector2i] = _eye_cells(GOB_BODY)
	var diff: int = 0
	var kept: int = 0
	for y: int in range(FRAME_SIZE.y):
		for x: int in range(FRAME_SIZE.x):
			var same: bool = baked.get_pixel(x, y) == raw.get_pixel(x, y)
			if not same:
				diff += 1
			elif (Vector2i(x, y) - HEADROOM_SHIFT) in eyes:
				kept += 1
	TestFixtures.check(res, "a goblin skin row bake of the GOB body recolors the skin and keeps every eyes key pixel",
		diff >= STEEL_MIN_DIFF and not eyes.is_empty() and kept == eyes.size() and GOB_SKIN_ROW < CharacterParts.palette_rows("skin"),
		"%d differing, %d of %d eye pixels kept, %d skin rows" % [diff, kept, eyes.size(), CharacterParts.palette_rows("skin")])


#Frame 0 baked with eye white row 0: every lens pixel (eye white key) is white and no raw lens color survives.
static func _steel_lens_bake(res: Dictionary) -> void:
	var group: String = CharacterParts.EYE_WHITE_GROUP
	var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "M", "parts": {"body": STEEL_BODY},
		"colors": {"skin": {"group": "skin", "row": STEEL_SKIN_ROW}, group: {"group": group, "row": 0}}})
	var baked: Image = _rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var mask: Image = _bake_space(CharacterParts.load_pair(STEEL_BODY)[1])
	var white: Vector4i = _rgba(CharacterParts.EYE_WHITE_COLORS[0])
	var lens: int = 0
	var whited: int = 0
	var raw: int = 0
	for y: int in range(FRAME_SIZE.y):
		for x: int in range(FRAME_SIZE.x):
			var c: Color = baked.get_pixel(x, y)
			if c.a8 > 0 and _rgba(c) == _rgba(STEEL_LENS):
				raw += 1
			var m: Color = mask.get_pixel(x, y)
			if m.a8 == 255 and [m.r8, m.g8, m.b8] == CharacterParts.EYE_WHITE_KEY:
				lens += 1
				if _rgba(c) == white:
					whited += 1
	TestFixtures.check(res, "an eye white row 0 bake of the Steeljoint body turns every lens pixel white, no raw lens left",
		lens >= EYE_WHITE_MIN and whited == lens and raw == 0, "%d lens, %d white, %d raw" % [lens, whited, raw])


#Frame 0 pixels where the bake of parts differs from the same bake without hair_back.
static func _hairless_diff(parts: Dictionary) -> int:
	var bare: Dictionary = parts.duplicate()
	bare.erase("hair_back")
	var full: Image = _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict(
		{"seed": 1, "gender": "M", "parts": parts}), 0, 0))
	var twin: Image = _rgba8(CharacterBaker.bake_frame(CharacterAppearance.from_dict(
		{"seed": 1, "gender": "M", "parts": bare}), 0, 0))
	var diff: int = 0
	for y: int in range(FRAME_SIZE.y):
		for x: int in range(FRAME_SIZE.x):
			if full.get_pixel(x, y) != twin.get_pixel(x, y):
				diff += 1
	return diff


static func _case_wings(res: Dictionary) -> void:
	var has_wings: bool = not CharacterParts.families("wings").is_empty()
	for blocked: bool in [true, false]:
		var pool := ResolvedPool.new()
		pool.slot_odds = {"wings": 1.0}
		pool.no_wings = blocked
		var winged: int = 0
		for seed_i: int in range(1, WINGS_SEEDS + 1):
			if CharacterAppearance.roll(seed_i, false, pool).element("wings") != null:
				winged += 1
		if blocked:
			TestFixtures.check(res, "no_wings keeps the wings slot empty at fill odds 1.0", winged == 0,
				"%d of %d seeds winged" % [winged, WINGS_SEEDS])
		elif has_wings:
			TestFixtures.check(res, "without no_wings fill odds 1.0 rolls wings", winged > 0,
				"%d of %d seeds winged" % [winged, WINGS_SEEDS])
	var grounded := MercenaryData.new()
	grounded.stats = {"fly": 0.0}
	var flier := MercenaryData.new()
	flier.stats = {"fly": 1.0}
	var a: bool = AppearanceRules.resolve(grounded).no_wings
	var b: bool = AppearanceRules.resolve(flier).no_wings
	var c: bool = AppearanceRules.resolve(null).no_wings
	TestFixtures.check(res, "resolve sets no_wings for fly 0, clears it for fly 1 and a null merc keeps it false",
		a and not b and not c, "%s %s %s" % [a, b, c])


static func _body_ids() -> Array[String]:
	var out: Array[String] = []
	for entry: Variant in _index_parts():
		if String((entry as Dictionary).get("slot", "")) == CharacterParts.BODY_SLOT:
			out.append(String((entry as Dictionary).get("id", "")))
	return out


#Frame 0 cells of the body's mask holding the eyes key.
static func _eye_cells(id: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var mask: Image = CharacterParts.load_pair(id)[1]
	var eyes: Array = []
	for r: Dictionary in CharacterParts.part(id).get("regions", []):
		if String(r.get("group", "")) == CharacterParts.EYES_GROUP:
			eyes.append(r["key"])
	for y: int in range(PART_FRAME.y):
		for x: int in range(PART_FRAME.x):
			var c: Color = mask.get_pixel(x, y)
			if c.a8 >= 128 and [c.r8, c.g8, c.b8] in eyes:
				out.append(Vector2i(x, y))
	return out


static func _near_eye(cell: Vector2i, eyes: Array[Vector2i], radius: int = CharacterParts.EYE_WHITE_RADIUS) -> bool:
	for e: Vector2i in eyes:
		if maxi(absi(e.x - cell.x), absi(e.y - cell.y)) <= radius:
			return true
	return false


static func _has_eye_white(id: String) -> bool:
	return not (id in NO_EYE_WHITE_BODIES)


#Bodies in NO_EYE_WHITE_BODIES are listed, skipped from the 4 to 10 check and must mark no eye white pixel.
#Bodies in AUTHORED_WHITE_BODIES need EYE_WHITE_MIN or more, none past AUTHORED_WHITE_RADIUS.
static func _case_eye_white_mask(res: Dictionary) -> void:
	var bad: Array[String] = []
	var ids: Array[String] = _body_ids()
	var none: Array[String] = ids.filter(func(id: String) -> bool: return not _has_eye_white(id))
	var key: Array = CharacterParts.EYE_WHITE_KEY
	for id: String in ids:
		var mask: Image = CharacterParts.load_pair(id)[1]
		if mask == null:
			bad.append("%s no mask" % id)
			continue
		var skip: bool = not _has_eye_white(id)
		var authored: bool = id in AUTHORED_WHITE_BODIES
		var radius: int = AUTHORED_WHITE_RADIUS if authored else CharacterParts.EYE_WHITE_RADIUS
		var eyes: Array[Vector2i] = _eye_cells(id)
		var count: int = 0
		var far: int = 0
		for y: int in range(PART_FRAME.y):
			for x: int in range(PART_FRAME.x):
				var c: Color = mask.get_pixel(x, y)
				if c.a8 == 255 and [c.r8, c.g8, c.b8] == key:
					count += 1
					if not _near_eye(Vector2i(x, y), eyes, radius):
						far += 1
		if skip:
			if count > 0:
				bad.append("%s %d whites on a body without eye whites" % [id, count])
		elif count < EYE_WHITE_MIN or (count > EYE_WHITE_MAX and not authored) or far > 0:
			bad.append("%s %d whites %d far" % [id, count, far])
	var regioned: bool = ids.filter(_has_eye_white).all(func(id: String) -> bool:
		return (CharacterParts.part(id).get("regions", []) as Array).any(func(r: Dictionary) -> bool:
			return r.get("key") == key and String(r.get("group", "")) == CharacterParts.EYE_WHITE_GROUP))
	TestFixtures.check(res, "every body mask marks 4 to 10 eye white pixels in frame 0, all within 2 px of the eyes",
		not ids.is_empty() and bad.is_empty() and regioned, "regions %s, %s, no eye white: %s" % [regioned,
		TestFixtures.detail(bad, ids.size(), "bodies"), ", ".join(none)])


static func _case_eye_white_roll(res: Dictionary) -> void:
	var group: String = CharacterParts.EYE_WHITE_GROUP
	var pool := ResolvedPool.new()
	pool.colors = {group: {EYE_WHITE_ROW: 1.0}}
	var plain: Array[String] = []
	var set_rows: Array[String] = []
	for seed_i: int in range(1, EYE_WHITE_SEEDS + 1):
		var row: int = int(CharacterAppearance.roll(seed_i).shared_colors.get(group, -1))
		if row != 0:
			plain.append("%d row %d" % [seed_i, row])
		row = int(CharacterAppearance.roll(seed_i, false, pool).shared_colors.get(group, -1))
		if row != EYE_WHITE_ROW:
			set_rows.append("%d row %d" % [seed_i, row])
	TestFixtures.check(res, "with no pool every roll keeps eye white row 0", plain.is_empty(),
		TestFixtures.detail(plain, EYE_WHITE_SEEDS, "seeds"))
	TestFixtures.check(res, "a pool setting only eye white row 5 rolls row 5 every time", set_rows.is_empty(),
		TestFixtures.detail(set_rows, EYE_WHITE_SEEDS, "seeds"))


static func _case_eye_white_bake(res: Dictionary) -> void:
	var bad: Array[String] = []
	var want: Vector4i = _rgba(CharacterParts.EYE_WHITE_COLORS[EYE_WHITE_ROW])
	var ids: Array[String] = _body_ids().filter(_has_eye_white)
	for id: String in ids:
		var gender: String = String(CharacterParts.part(id).get("gender", "M"))
		var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0,
			"gender": "M" if gender == "U" else gender, "parts": {"body": id},
			"colors": {CharacterParts.EYE_WHITE_GROUP: {"group": CharacterParts.EYE_WHITE_GROUP, "row": EYE_WHITE_ROW}}})
		var frame: Image = _rgba8(CharacterBaker.bake_frame(app, 0, 0))
		var eyes: Array[Vector2i] = _eye_cells(id)
		var white: int = 0
		var dyed: int = 0
		for y: int in range(FRAME_SIZE.y):
			for x: int in range(FRAME_SIZE.x):
				if not _near_eye(Vector2i(x, y) - HEADROOM_SHIFT, eyes):
					continue
				var px: Vector4i = _rgba(frame.get_pixel(x, y))
				if px == Vector4i(255, 255, 255, 255):
					white += 1
				elif px == want:
					dyed += 1
		if white > 0 or dyed < EYE_WHITE_MIN:
			bad.append("%s %d white %d dyed" % [id, white, dyed])
	TestFixtures.check(res, "a body baked with eye white row 5 has black eye whites and no pure white beside the eyes",
		not ids.is_empty() and bad.is_empty(), TestFixtures.detail(bad, ids.size(), "bodies"))


static func _flat(line: Image, color: Color) -> bool:
	return line != null and line.get_size() == Vector2i(256, 1) and _rgba(line.get_pixel(0, 0)) == _rgba(color) \
		and _rgba(line.get_pixel(255, 0)) == _rgba(color)


#Restores the custom colors file exactly as found.
static func _case_eye_white_palette(res: Dictionary) -> void:
	var group: String = CharacterParts.EYE_WHITE_GROUP
	var built_in: int = CharacterParts.EYE_WHITE_COLORS.size()
	var found: PackedColorArray = CharacterParts.custom_colors(group)
	var rows: int = CharacterParts.palette_rows(group)
	var flat_ok: bool = true
	for row: int in range(built_in):
		flat_ok = flat_ok and _flat(CharacterParts.palette_row(group, row), CharacterParts.EYE_WHITE_COLORS[row])
	TestFixtures.check(res, "eye whites hold 10 flat built-in rows",
		built_in == 10 and CharacterParts.base_rows(group) == built_in and rows == built_in + found.size() and flat_ok,
		"base %d rows %d custom %d flat %s" % [CharacterParts.base_rows(group), rows, found.size(), flat_ok])
	var path: String = CharacterParts.CUSTOM_COLORS_FILE
	var had: bool = FileAccess.file_exists(path)
	var text: String = FileAccess.get_file_as_string(path) if had else ""
	var color := Color8(40, 200, 120)
	var grown: PackedColorArray = found.duplicate()
	grown.append(color)
	var err: Error = CharacterParts.set_custom_colors(group, grown)
	var added: int = CharacterParts.palette_rows(group)
	var custom_ok: bool = _flat(CharacterParts.palette_row(group, rows), color)
	CharacterParts.set_custom_colors(group, found)
	var restored: int = CharacterParts.palette_rows(group)
	if had:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	CharacterParts.reset()
	TestFixtures.check(res, "an eye white custom color adds one flat row and removing it restores the count",
		err == OK and added == rows + 1 and custom_ok and restored == rows,
		"err %d rows %d added %d restored %d flat %s" % [err, rows, added, restored, custom_ok])


static func _near(a: Color, b: Color) -> bool:
	return absi(a.r8 - b.r8) <= 2 and absi(a.g8 - b.g8) <= 2 and absi(a.b8 - b.b8) <= 2


static func _case_palette_ramp(res: Dictionary) -> void:
	var color := Color8(200, 80, 40)
	var bad: Array[String] = []
	for rising: bool in [true, false]:
		var template: Image = Image.create_empty(256, 1, false, Image.FORMAT_RGBA8)
		for x: int in range(256):
			var v: float = (x if rising else 255 - x) / 255.0
			template.set_pixel(x, 0, Color.from_hsv(0.6, 0.4 + 0.4 * v, v))
		var ramp: Image = PaletteRamp.generate(template, color)
		if ramp == null or ramp.get_size() != Vector2i(256, 1):
			bad.append("rising %s size" % rising)
			continue
		if not _near(PaletteRamp.mid_color(ramp), color):
			bad.append("rising %s mid %s" % [rising, PaletteRamp.mid_color(ramp)])
		if (ramp.get_pixel(0, 0).v < ramp.get_pixel(255, 0).v) != rising:
			bad.append("rising %s direction" % rising)
	TestFixtures.check(res, "PaletteRamp.generate gives a 256x1 ramp through the color that follows the template",
		bad.is_empty(), "%s" % [bad])
	var skin: Image = CharacterParts.palette_row("skin", 0)
	var dark: Image = PaletteRamp.generate(skin, Color("#410441"))
	var light: Image = PaletteRamp.generate(skin, Color("#f9d0ca"))
	var lift: float = dark.get_pixel(0, 0).v - dark.get_pixel(128, 0).v
	TestFixtures.check(res, "a dark skin ramp lifts its light end at least 0.15 above its middle and a light one keeps its color",
		skin != null and lift >= 0.15 and light.get_pixel(128, 0) == Color("#f9d0ca"),
		"lift %.3f light mid %s" % [lift, light.get_pixel(128, 0).to_html(false)])


#Restores the custom colors file exactly as found.
static func _case_custom_colors(res: Dictionary) -> void:
	var path: String = CharacterParts.CUSTOM_COLORS_FILE
	var had: bool = FileAccess.file_exists(path)
	var text: String = FileAccess.get_file_as_string(path) if had else ""
	var group: String = "eyes"
	var found: PackedColorArray = CharacterParts.custom_colors(group)
	var rows: int = CharacterParts.palette_rows(group)
	var color := Color8(30, 160, 90)
	var grown: PackedColorArray = found.duplicate()
	grown.append(color)
	var err: Error = CharacterParts.set_custom_colors(group, grown)
	var added: int = CharacterParts.palette_rows(group)
	var ramp: Image = CharacterParts.palette_row(group, rows)
	var ramp_ok: bool = ramp != null and ramp.get_size() == Vector2i(256, 1) and _near(PaletteRamp.mid_color(ramp), color)
	CharacterParts.set_custom_colors(group, found)
	var restored: int = CharacterParts.palette_rows(group)
	if had:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	CharacterParts.reset()
	TestFixtures.check(res, "a custom color adds a ramped palette row and removing it restores the count",
		err == OK and added == rows + 1 and ramp_ok and restored == rows and CharacterParts.palette_rows(group) == rows,
		"err %d rows %d added %d restored %d ramp %s" % [err, rows, added, restored, ramp_ok])


#The ears family the TRI p02 ears sit in, whichever family the shape fold put them in.
static func ears_family() -> String:
	return CharacterParts.family("TRI_F_SV_Ears_p02")


static func _case_families(res: Dictionary) -> void:
	var members: Array[String] = []
	for g: String in BODY_GENDERS:
		var id: String = CharacterParts.family_member("ears", ears_family(), g)
		if String(CharacterParts.part(id).get("gender", "")) != g:
			members.append("%s '%s'" % [g, id])
	TestFixtures.check(res, "family() swaps the gender token and family_member resolves each body gender",
		CharacterParts.family("MZ_F_SV_Ears_p02") == "MZ_X_SV_Ears_p02" and members.is_empty(), "%s" % [members])
	var pool := ResolvedPool.new()
	pool.strict = true
	pool.parts = {"ears": {ears_family(): 1.0}}
	var direct: String = _family_ears_bad(pool)
	TestFixtures.check(res, "a strict family pool gives every roll the ears member of its body gender",
		direct.is_empty(), direct)
	AppearanceProfiles.reset()
	var p := AppearanceProfile.new()
	p.kind = "ancestry"
	p.profile_name = FAMILY_ANCESTRY
	p.part_weights = {"ears": {"TRI_F_SV_Ears_p02": 1.0}}
	AppearanceProfiles.set_override("ancestry", FAMILY_ANCESTRY, p)
	var resolved: ResolvedPool = AppearanceRules.resolve_names(FAMILY_ANCESTRY, "", "")
	resolved.strict = true
	var raw: String = _family_ears_bad(resolved)
	TestFixtures.check(res, "a raw part id key resolves to its family and rolls the same way",
		resolved.parts.get("ears") == {ears_family(): 1.0} and raw.is_empty(), "%s %s" % [resolved.parts, raw])
	AppearanceProfiles.reset()


#A strict pool on one folded hat family rolls several of its F members, never a part outside it.
static func _case_fold_roll(res: Dictionary) -> void:
	var fam: String = ""
	for entry: Dictionary in CharacterParts.families("hat"):
		if CharacterParts.family_members("hat", String(entry["family"]), "F").size() >= 2:
			fam = String(entry["family"])
			break
	if fam.is_empty():
		TestFixtures.check(res, "a folded hat family rolls several of its F members", true,
			"skipped: no hat family has 2 F members")
		return
	var members: Array[String] = CharacterParts.family_members("hat", fam, "F")
	var pool := ResolvedPool.new()
	pool.strict = true
	pool.parts = {"hat": {fam: 1.0}}
	pool.slot_odds = {"hat": 1.0}
	var seen: Dictionary = {}
	var bad: Array[String] = []
	var f_rolls: int = 0
	for seed_i: int in range(1, FOLD_SEEDS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, true, pool)
		if app.gender != "F":
			continue
		f_rolls += 1
		var id: String = app.part_id("hat")
		seen[id] = true
		if not (id in members):
			bad.append("%d '%s'" % [seed_i, id])
	TestFixtures.check(res, "a folded hat family rolls several of its F members",
		seen.size() >= 2 and bad.is_empty(), "%s: %d F rolls, %d ids, %s"
		% [fam, f_rolls, seen.size(), TestFixtures.detail(bad, f_rolls, "rolls")])


#A cloak1 family pick draws cloak2 from the picked member's own pack id, on F and M bodies.
static func _case_cloak_pair(res: Dictionary) -> void:
	var cloak_family: String = ""
	for entry: Dictionary in CharacterParts.families("cloak1"):
		var fam: String = String(entry["family"])
		var f_count: int = CharacterParts.family_members("cloak1", fam, "F").size()
		var m_count: int = CharacterParts.family_members("cloak1", fam, "M").size()
		if f_count >= 2 and m_count >= 2:
			cloak_family = fam
			break
	var title: String = "a folded cloak1 family pairs each member with its own cloak2 over several members"
	if cloak_family.is_empty():
		TestFixtures.check(res, title, true, "no folded cloak1 family")
		return
	var pool := ResolvedPool.new()
	pool.strict = true
	pool.parts = {"cloak1": {cloak_family: 1.0}}
	pool.slot_odds = {"cloak1": 1.0}
	var seen: Dictionary = {}
	var genders: Dictionary = {}
	var bad: Array[String] = []
	for seed_i: int in range(1, CLOAK_SEEDS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, true, pool)
		var back: String = app.part_id("cloak1")
		var front: String = app.part_id("cloak2")
		genders[app.gender] = true
		if not back.is_empty():
			seen[back] = true
		var own: String = back.replace("Cloak1", "Cloak2")
		if String(CharacterParts.part(own).get("slot", "")) != "cloak2":
			continue
		if front != own:
			bad.append("%d %s '%s' '%s'" % [seed_i, app.gender, back, front])
	TestFixtures.check(res, title,
		bad.is_empty() and seen.size() >= 2 and genders.has("F") and genders.has("M"),
		"%d cloak1 ids, genders %s, %s" % [seen.size(), genders.keys(), TestFixtures.detail(bad, CLOAK_SEEDS, "seeds")])


static func _band(top: int, bottom: int) -> PackedInt64Array:
	var img: Image = Image.create_empty(PART_FRAME.x, PART_FRAME.y, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, top, PART_FRAME.x, bottom - top), Color.WHITE)
	return CharacterPartsBuilder.frame_bits(img)


static func _fold_member(id: String, gender: String, bits: PackedInt64Array, family: String = "") -> Dictionary:
	return {"id": id, "gender": gender, "family": family if not family.is_empty() else CharacterParts.name_family(id),
		"bits": bits}


static func _case_shape_fold(res: Dictionary) -> void:
	var wide: PackedInt64Array = _band(0, 40)
	var close: PackedInt64Array = _band(0, 38)
	var upper: PackedInt64Array = _band(0, 30)
	var lower: PackedInt64Array = _band(10, 40)
	var close_iou: float = CharacterPartsBuilder.shape_iou(wide, close)
	var half_iou: float = CharacterPartsBuilder.shape_iou(upper, lower)
	var folded: Array[Dictionary] = [_fold_member("T_F_SV_Beta_p01", "F", wide),
		_fold_member("T_F_SV_Alpha_p01", "F", close)]
	var kept: Array[Dictionary] = [_fold_member("T_F_SV_Gamma_p01", "F", upper),
		_fold_member("T_F_SV_Delta_p01", "F", lower)]
	var split: Array[Dictionary] = [_fold_member("T_F_SV_Beta_p01", "F", wide),
		_fold_member("T_M_SV_Alpha_p01", "M", close)]
	var over_folded: Array[Dictionary] = [_fold_member("T_F_SV_Beta_p01", "F", wide, "T_F_SV_Beta_p01"),
		_fold_member("T_F_SV_Alpha_p01", "F", close, "T_F_SV_Alpha_p01")]
	var over_kept: Array[Dictionary] = [_fold_member("T_F_SV_Gamma_p01", "F", upper, "T_F_SV_Gamma_p01"),
		_fold_member("T_F_SV_Delta_p01", "F", lower)]
	var fold_out: Dictionary = CharacterPartsBuilder.fold_families(folded)
	var kept_out: Dictionary = CharacterPartsBuilder.fold_families(kept)
	var split_out: Dictionary = CharacterPartsBuilder.fold_families(split)
	var over_fold_out: Dictionary = CharacterPartsBuilder.fold_families(over_folded)
	var over_kept_out: Dictionary = CharacterPartsBuilder.fold_families(over_kept)
	TestFixtures.check(res, "shape IoU 0.95 folds into the lowest id's name family",
		is_equal_approx(close_iou, 0.95) and fold_out == {"T_F_SV_Beta_p01": "T_X_SV_Alpha_p01"},
		"iou %.3f %s" % [close_iou, fold_out])
	TestFixtures.check(res, "shape IoU 0.5 does not fold", is_equal_approx(half_iou, 0.5) and kept_out.is_empty(),
		"iou %.3f %s" % [half_iou, kept_out])
	TestFixtures.check(res, "matching shapes of different genders do not fold", split_out.is_empty(), "%s" % [split_out])
	TestFixtures.check(res, "two override families at IoU 0.95 fold into the lowest id's override family",
		over_fold_out == {"T_F_SV_Beta_p01": "T_F_SV_Alpha_p01"}, "%s" % [over_fold_out])
	TestFixtures.check(res, "an override family at IoU 0.5 stays apart", over_kept_out.is_empty(), "%s" % [over_kept_out])


#A 6x5 (30 pixel) mark at origin; the last moved pixels sit 20 to the right of the origin instead.
static func _mark(origin: Vector2i, color: Color, moved: int = 0) -> Dictionary:
	var img: Image = Image.create_empty(PART_FRAME.x, PART_FRAME.y, false, Image.FORMAT_RGBA8)
	for i: int in range(30):
		var at: Vector2i = Vector2i(i % 6, floori(i / 6.0))
		if i >= 30 - moved:
			var j: int = i - (30 - moved)
			at = Vector2i(20 + j % 6, floori(j / 6.0))
		img.set_pixelv(origin + at, color)
	return CharacterPartsBuilder.cross_signature(img)


static func _case_cross_fold(res: Dictionary) -> void:
	var red: Dictionary = _mark(Vector2i(10, 10), Color.RED)
	var shifted: Dictionary = _mark(Vector2i(15, 20), Color.RED)
	var blue: Dictionary = _mark(Vector2i(15, 20), Color.BLUE)
	var moved: Dictionary = _mark(Vector2i(15, 20), Color.RED, 8)
	TestFixtures.check(res, "the same red mark at two offsets cross folds",
		int(red["count"]) == 30 and CharacterPartsBuilder.cross_fold(red, shifted), "count %d" % int(red["count"]))
	TestFixtures.check(res, "the same mark in blue does not cross fold", not CharacterPartsBuilder.cross_fold(red, blue), "")
	TestFixtures.check(res, "a mark with 8 of 30 pixels moved does not cross fold",
		not CharacterPartsBuilder.cross_fold(red, moved), "")
	var members: Array[Dictionary] = [_fold_member("T_F_SV_Beta_p05", "F", _band(0, 10)),
		_fold_member("T_M_SV_Alpha_p06", "M", _band(30, 40))]
	members[0]["pack"] = "T"
	members[0]["cross"] = red
	members[1]["pack"] = "T"
	members[1]["cross"] = shifted
	var plain: Dictionary = CharacterPartsBuilder.fold_families(members)
	var crossed: Dictionary = CharacterPartsBuilder.fold_families(members, true)
	TestFixtures.check(res, "cross fold joins an F and an M mark of one pack only when the slot allows it",
		plain.is_empty() and crossed == {"T_M_SV_Alpha_p06": "T_X_SV_Beta_p05"}, "%s %s" % [plain, crossed])


#True when id's family listing holds id and at least one other id of its gender (a shape fold joined it).
static func _joined_by_fold(id: String) -> bool:
	var part: Dictionary = CharacterParts.part(id)
	var gender: String = String(part.get("gender", ""))
	var slot: String = String(part.get("slot", ""))
	var cross: bool = slot in CharacterPartsBuilder.CROSS_FOLD_SLOTS
	for entry: Dictionary in CharacterParts.families(slot):
		var ids: Array[String] = entry["ids"]
		if String(entry["family"]) != CharacterParts.family(id) or not (id in ids):
			continue
		for other: String in ids:
			var other_part: Dictionary = CharacterParts.part(other)
			if other == id:
				continue
			if String(other_part.get("gender", "")) == gender:
				return true
			if cross and String(other_part.get("pack", "")) == String(part.get("pack", "")):
				return true
	return false


static func _case_overrides(res: Dictionary) -> void:
	var path: String = CharacterParts.OVERRIDES_FILE
	var rows: Array[PackedStringArray] = []
	if FileAccess.file_exists(path):
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i: int in range(1, lines.size()):
			if not lines[i].strip_edges().is_empty():
				rows.append(lines[i].split("\t"))
	TestFixtures.check(res, "PartOverrides.tsv exists and has rows of id, slot, family and an optional hood",
		not rows.is_empty() and rows.all(func(r: PackedStringArray) -> bool: return r.size() == 3 or r.size() == 4),
		"%d rows" % rows.size())
	var slots: Array[String] = []
	for s: Variant in CharacterParts.index().get("slots", []) as Array:
		slots.append(String(s))
	var bad: Array[String] = []
	var excluded: int = 0
	for r: PackedStringArray in rows:
		var id: String = r[0].strip_edges()
		var slot: String = r[1].strip_edges()
		var fam: String = r[2].strip_edges()
		if slot == CharacterParts.EXCLUDED_SLOT:
			excluded += 1
			if not CharacterParts.is_excluded(id) or _shown_anywhere(id, slots):
				bad.append("%s excluded" % id)
			continue
		if not slot.is_empty():
			var listed: bool = false
			for entry: Dictionary in CharacterParts.families(slot):
				if id in (entry["ids"] as Array[String]):
					listed = true
			if String(CharacterParts.part(id).get("slot", "")) != slot or not listed:
				bad.append("%s slot" % id)
		var joined: bool = not fam.is_empty() and _joined_by_fold(id)
		if not fam.is_empty() and CharacterParts.family(id) != fam and not joined:
			bad.append("%s family" % id)
		if fam == id and not CharacterParts.is_excluded(id):
			var own: bool = joined
			for entry: Dictionary in CharacterParts.families(String(CharacterParts.part(id).get("slot", ""))):
				if String(entry["family"]) == id and entry["ids"] == [id]:
					own = true
			if not own:
				bad.append("%s own family" % id)
	TestFixtures.check(res, "every override row sets the part's slot, family listing and family", bad.is_empty(), "%s" % [bad])
	TestFixtures.check(res, "PartOverrides.tsv excludes at least 40 parts", excluded >= 40, "%d excluded" % excluded)
	var strays: Array[String] = []
	for slot: String in slots:
		for entry: Dictionary in CharacterParts.families(slot):
			var ids: Array[String] = entry["ids"]
			if (entry["genders"] as Array[String]).size() != ids.size():
				strays.append("%s %s sizes" % [slot, entry["family"]])
			for id: String in ids:
				if String(CharacterParts.part(id).get("slot", "")) != slot:
					strays.append("%s %s %s" % [slot, entry["family"], id])
	TestFixtures.check(res, "every family lists one slot and its members exist", strays.is_empty(), "%s" % [strays])
	var id9: String = "MZ_M_SV_AccA_p09"
	TestFixtures.check(res, "MZ_M_SV_AccA_p09 sits in mask as its own family, built from headband",
		String(CharacterParts.part(id9).get("slot", "")) == "mask" and CharacterParts.family(id9) == id9
		and CharacterParts.family_member("mask", id9, "M") == id9 and CharacterParts.built_slot(id9) == "headband",
		"%s %s %s" % [CharacterParts.part(id9).get("slot", ""), CharacterParts.family(id9), CharacterParts.built_slot(id9)])
	TestFixtures.check(res, "no accessory family holds MZ_M_SV_AccA_p09",
		CharacterParts.families("accessory").all(func(e: Dictionary) -> bool: return not (id9 in (e["ids"] as Array[String]))),
		id9)


static func _shown_anywhere(id: String, slots: Array[String]) -> bool:
	for slot: String in slots:
		for entry: Dictionary in CharacterParts.families(slot):
			if id in (entry["ids"] as Array[String]):
				return true
		for g: String in BODY_GENDERS:
			for p: Dictionary in CharacterParts.parts(slot, g):
				if String(p.get("id", "")) == id:
					return true
	return false


#A pool whose only hair_back family is F-only leaves M and K bodies without hair_back; the body still rolls.
static func _case_no_fit(res: Dictionary) -> void:
	var fam: String = ""
	for entry: Dictionary in CharacterParts.families("hair_back"):
		if entry["genders"] == ["F"]:
			fam = String(entry["family"])
			break
	TestFixtures.check(res, "hair_back has an F-only family", not fam.is_empty(), fam)
	if fam.is_empty():
		return
	var member: String = CharacterParts.family_member("hair_back", fam, "F")
	for strict: bool in [true, false]:
		var bad: Array[String] = []
		var seen: Dictionary = {}
		for kid: bool in [false, true]:
			var pool := ResolvedPool.new()
			pool.strict = strict
			pool.force_kid = kid
			pool.parts = {"hair_back": {fam: 1.0}}
			for seed_i: int in range(1, FAMILY_SEEDS + 1):
				var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, pool)
				seen[app.gender] = true
				var want: String = member if app.gender == "F" else ""
				if app.element("body") == null or app.part_id("hair_back") != want:
					bad.append("%d %s '%s'" % [seed_i, app.gender, app.part_id("hair_back")])
		TestFixtures.check(res, "%s pool: an F-only hair_back family rolls only on F bodies, others get none"
			% ("strict" if strict else "open"),
			bad.is_empty() and BODY_GENDERS.all(func(g: String) -> bool: return seen.has(g)),
			"%s %s" % [seen.keys(), TestFixtures.detail(bad, FAMILY_SEEDS * 2, "rolls")])


static func _family_ears_bad(pool: ResolvedPool) -> String:
	var bad: Array[String] = []
	for seed_i: int in range(1, FAMILY_SEEDS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, pool)
		var id: String = app.part_id("ears")
		if id.is_empty() or String(CharacterParts.part(id).get("gender", "")) != app.gender:
			bad.append("%d %s '%s'" % [seed_i, app.gender, id])
	return "" if bad.is_empty() else TestFixtures.detail(bad, FAMILY_SEEDS, "seeds")


#A part outside its slot or not fitting the body; an allowed beard fits by CharacterAppearance.beard_gender.
static func _misfit(app: CharacterAppearance, el: AppearanceElement, pool: ResolvedPool) -> bool:
	var part: Dictionary = CharacterParts.part(el.part_id)
	if part.is_empty() or String(part.get("slot", "")) != el.slot:
		return true
	var fit: String = app.gender
	if el.slot == "beard" and CharacterAppearance.beard_allowed(_body_gender(app), pool):
		fit = CharacterAppearance.beard_gender(_body_gender(app))
	return not [fit, "U"].has(String(part.get("gender", "")))


#The gender token of the rolled body part (U for the unisex body), falling back to the rolled gender.
static func _body_gender(app: CharacterAppearance) -> String:
	return String(CharacterParts.part(app.part_id("body")).get("gender", app.gender))


static func _row_ok(group: String, row: int) -> bool:
	return (GROUPS.has(group) or group == CharacterParts.EYE_WHITE_GROUP) and row >= 0 and row < CharacterParts.palette_rows(group)


static func _case_roll(res: Dictionary) -> void:
	var first: CharacterAppearance = CharacterAppearance.roll(1)
	var again: CharacterAppearance = CharacterAppearance.roll(1)
	TestFixtures.check(res, "roll(seed) is deterministic", first.to_dict() == again.to_dict(),
		"%d elements %d shared" % [first.elements.size(), first.shared_colors.size()])
	var other: CharacterAppearance = CharacterAppearance.roll(2)
	var looks: Array[Dictionary] = [first.to_dict(), other.to_dict()]
	TestFixtures.check(res, "two seeds roll different looks",
		looks[0]["parts"] != looks[1]["parts"] or looks[0]["colors"] != looks[1]["colors"],
		"seed 1 %s seed 2 %s" % [(looks[0]["parts"] as Dictionary).values(), (looks[1]["parts"] as Dictionary).values()])
	TestFixtures.check(res, "from_dict(to_dict) gives the same look",
		CharacterAppearance.from_dict(first.to_dict()).to_dict() == first.to_dict(), "seed 1")
	var bodiless: Array[String] = []
	var misfit: Array[String] = []
	var beards: Array[String] = []
	var bad_colors: Array[String] = []
	var genders: Dictionary = {}
	var bearded: int = 0
	for seed_i: int in range(1, ROLLS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i)
		genders[app.gender] = int(genders.get(app.gender, 0)) + 1
		if app.element("body") == null:
			bodiless.append(str(seed_i))
		for el: AppearanceElement in app.elements:
			if _misfit(app, el, null):
				misfit.append("%d %s %s on %s" % [seed_i, el.slot, el.part_id, app.gender])
			for color_key: Variant in el.colors:
				var entry: Dictionary = el.row_for(String(color_key), app.shared_colors)
				if not _row_ok(String(entry.get("group", "")), int(entry.get("row", -1))):
					bad_colors.append("%d %s %s %s" % [seed_i, el.part_id, color_key, entry])
		if app.element("beard") != null:
			bearded += 1
			if not CharacterAppearance.beard_allowed(_body_gender(app), null):
				beards.append("%d %s %s" % [seed_i, app.gender, app.part_id("body")])
		for group: Variant in app.shared_colors:
			if not _row_ok(String(group), int(app.shared_colors[group])):
				bad_colors.append("%d shared %s %d" % [seed_i, group, int(app.shared_colors[group])])
	TestFixtures.check(res, "every roll has a body part", bodiless.is_empty(),
		TestFixtures.detail(bodiless, ROLLS, "seeds"))
	TestFixtures.check(res, "rolled parts sit in their slot and fit the body gender", misfit.is_empty(),
		TestFixtures.detail(misfit, ROLLS, "seeds"))
	TestFixtures.check(res, "no F, U or K body wears a beard and some M bodies do", beards.is_empty() and bearded > 0,
		"%d bearded; %s" % [bearded, TestFixtures.detail(beards, ROLLS, "seeds")])
	TestFixtures.check(res, "every rolled color names a group and a row inside its palette", bad_colors.is_empty(),
		TestFixtures.detail(bad_colors, ROLLS, "seeds"))
	TestFixtures.check(res, "F, M and K bodies all come up over %d rolls" % ROLLS,
		BODY_GENDERS.all(func(g: String) -> bool: return int(genders.get(g, 0)) > 0), "%s" % [genders])


#A pool allowing female beards gives some F and U bodies an M beard part, never a K; without it only M bodies do.
static func _case_beard_female(res: Dictionary) -> void:
	var fam: String = _m_beard_family()
	TestFixtures.check(res, "beard has a family with an M member", not fam.is_empty(), fam)
	if fam.is_empty():
		return
	for allow: bool in [true, false]:
		var pool := ResolvedPool.new()
		pool.beard_female = allow
		pool.parts = {"beard": {fam: 1.0}}
		var f_beards: int = 0
		var u_beards: int = 0
		var bad: Array[String] = []
		for seed_i: int in range(1, BEARD_SEEDS + 1):
			var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, pool)
			var el: AppearanceElement = app.element("beard")
			if el == null:
				continue
			var gender: String = String(CharacterParts.part(el.part_id).get("gender", ""))
			var body: String = _body_gender(app)
			if body == "F" and gender == "M":
				f_beards += 1
			if body == "U" and gender == "M":
				u_beards += 1
			if body == CharacterOdds.KID_BODY or (body != "M" and not allow) or _misfit(app, el, pool):
				bad.append("%d %s %s %s" % [seed_i, app.gender, app.part_id("body"), el.part_id])
		if allow:
			TestFixtures.check(res, "beard_female: some F and U bodies wear an M beard part and no K does",
				f_beards > 0 and u_beards > 0 and bad.is_empty(),
				"%d F %d U beards; %s" % [f_beards, u_beards, TestFixtures.detail(bad, BEARD_SEEDS, "seeds")])
		else:
			TestFixtures.check(res, "without beard_female only M body parts wear a beard", bad.is_empty(),
				TestFixtures.detail(bad, BEARD_SEEDS, "seeds"))


#A pool allowing kid beards gives some K bodies a fitting beard part, never an F or U; without it no K body does.
static func _case_beard_kid(res: Dictionary) -> void:
	var fam: String = _m_beard_family()
	if fam.is_empty():
		return
	var kid_gender: String = CharacterAppearance.beard_gender(CharacterOdds.KID_BODY)
	for allow: bool in [true, false]:
		var pool := ResolvedPool.new()
		pool.beard_kid = allow
		pool.parts = {"beard": {fam: 1.0}}
		var k_beards: int = 0
		var bad: Array[String] = []
		var not_k: Array[String] = []
		for seed_i: int in range(1, BEARD_SEEDS + 1):
			var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, pool)
			var el: AppearanceElement = app.element("beard")
			if el == null:
				continue
			var gender: String = String(CharacterParts.part(el.part_id).get("gender", ""))
			var body: String = _body_gender(app)
			if body == CharacterOdds.KID_BODY and gender == kid_gender:
				k_beards += 1
			if body == CharacterOdds.KID_BODY and gender != "K":
				not_k.append("%d %s" % [seed_i, el.part_id])
			if body in ["F", "U"] or (body == CharacterOdds.KID_BODY and not allow) or _misfit(app, el, pool):
				bad.append("%d %s %s %s" % [seed_i, app.gender, app.part_id("body"), el.part_id])
		if allow:
			TestFixtures.check(res, "beard_kid: some K bodies wear a fitting beard part and no F or U does",
				k_beards > 0 and bad.is_empty(), "%d K beards; %s" % [k_beards, TestFixtures.detail(bad, BEARD_SEEDS, "seeds")])
			if not CharacterParts.parts("beard", "K").is_empty():
				TestFixtures.check(res, "beard_kid: every beard on a K body is a K twin", not_k.is_empty(),
					TestFixtures.detail(not_k, BEARD_SEEDS, "seeds"))
		else:
			TestFixtures.check(res, "without beard_kid no K body wears a beard", bad.is_empty(),
				TestFixtures.detail(bad, BEARD_SEEDS, "seeds"))



#K beard twins: eye offsets with band and global fallback, clipped frame shift, the indexed twins, real MZ offsets.
static func _case_kid_beards(res: Dictionary) -> void:
	var imgs: Array[Image] = []
	for i: int in range(4):
		imgs.append(Image.create_empty(PART_CELL.x, PART_CELL.y, false, Image.FORMAT_RGBA8))
	var eye: Color = Color8(44, 128, 203)
	for y: int in range(10, 12):
		for x: int in range(10, 14):
			for at: Vector2i in [Vector2i(x, y), Vector2i(x + PART_FRAME.x, y)]:
				imgs[0].set_pixelv(at, Color.WHITE)
				imgs[1].set_pixelv(at, eye)
			imgs[2].set_pixel(x + 1, y + 6, Color.WHITE)
			imgs[3].set_pixel(x + 1, y + 6, eye)
	var offs: Array[Vector2i] = CharacterPartsBuilder.eye_offsets(imgs[0], imgs[1], imgs[2], imgs[3])
	var want: Vector2i = Vector2i(1, 6)
	TestFixtures.check(res, "eye_offsets: eyed frame, band fallback and global fallback",
		offs.size() == 54 and offs[0] == want and offs[1] == want and offs[9] == want,
		"%d offsets; first ten %s" % [offs.size(), offs.slice(0, 10)])
	var src: Image = Image.create_empty(PART_CELL.x, PART_CELL.y, false, Image.FORMAT_RGBA8)
	for at: Vector2i in [Vector2i(62, 5), Vector2i(3, 3), Vector2i(70, 70)]:
		src.set_pixelv(at, Color.WHITE)
	var shift: Array[Vector2i] = []
	shift.resize(54)
	shift.fill(Vector2i(3, 2))
	var moved: Image = CharacterPartsBuilder.shift_frames(src, shift)
	var solid: Callable = func(at: Vector2i) -> bool: return moved.get_pixelv(at).a8 >= CharacterPartsBuilder.SOLID_ALPHA
	TestFixtures.check(res, "shift_frames moves each frame and clips at its own cell",
		solid.call(Vector2i(6, 5)) and solid.call(Vector2i(73, 72)) and not solid.call(Vector2i(65, 7))
			and not solid.call(Vector2i(62, 5)), "%s" % [moved.get_used_rect()])
	var k_packs: Dictionary = {}
	for p: Dictionary in CharacterParts.parts("body", "K"):
		if String(p["gender"]) == "K":
			k_packs[String(p["pack"])] = true
	var bad: Array[String] = []
	var twins: Dictionary = {}
	var first_mz: String = ""
	for p: Variant in _index_parts():
		var d: Dictionary = p
		if String(d.get("slot", "")) != "beard" or String(d.get("gender", "")) != "M" or not k_packs.has(String(d["pack"])):
			continue
		var id: String = String(d["id"])
		var k_id: String = id.replace("_M_", "_K_")
		var k: Dictionary = CharacterParts.part(k_id)
		if k.is_empty() or String(k.get("slot", "")) != "beard" or String(k.get("gender", "")) != "K" \
				or CharacterParts.family(k_id) != CharacterParts.family(id) \
				or bool(k.get("has_mask", false)) != bool(d.get("has_mask", false)) \
				or not FileAccess.file_exists(CharacterParts.ROOT.path_join(String(k.get("file", "")))):
			bad.append(id)
			continue
		twins[String(d["pack"])] = int(twins.get(String(d["pack"]), 0)) + 1
		if first_mz.is_empty() and String(d["pack"]) == "MZ":
			first_mz = id
	TestFixtures.check(res, "every M beard of a pack with a K body has an indexed K twin of the same family",
		bad.is_empty() and twins.has("MZ") and twins.has("TRI"), "%s; %s" % [twins, TestFixtures.detail(bad, 25, "beards")])
	var m_body: Array[Image] = CharacterParts.load_pair("MZ_M_SV_body_p01")
	var k_body: Array[Image] = CharacterParts.load_pair("MZ_K_SV_body_p01")
	if first_mz.is_empty() or m_body.size() < 2 or k_body.size() < 2 or m_body[1] == null or k_body[1] == null:
		TestFixtures.check(res, "MZ K twin frame 0 sits at the M frame 0 moved by the eye offset", false, "missing parts")
		return
	var real: Array[Vector2i] = CharacterPartsBuilder.eye_offsets(m_body[0], m_body[1], k_body[0], k_body[1])
	var frame0: Rect2i = Rect2i(Vector2i.ZERO, PART_FRAME)
	var m_box: Rect2i = CharacterParts.load_pair(first_mz)[0].get_region(frame0).get_used_rect()
	var k_box: Rect2i = CharacterParts.load_pair(first_mz.replace("_M_", "_K_"))[0].get_region(frame0).get_used_rect()
	TestFixtures.check(res, "MZ K twin frame 0 sits at the M frame 0 moved by the eye offset",
		m_box.size.x > 0 and k_box == Rect2i(m_box.position + real[0], m_box.size),
		"%s offset %s M %s K %s" % [first_mz, real[0], m_box, k_box])


static func _m_beard_family() -> String:
	for entry: Dictionary in CharacterParts.families("beard"):
		if "M" in (entry["genders"] as Array[String]):
			return String(entry["family"])
	return ""


#body_age "kid" always rolls the K body, "adult" never does unless force_kid wins; "" keeps the no-pool draws.
static func _case_body_age(res: Dictionary) -> void:
	var cases: Array[Array] = [
		[AppearanceProfile.AGE_KID, false, true, true, "body_age kid: every roll is K with a K body part"],
		[AppearanceProfile.AGE_ADULT, false, false, false, "body_age adult: no roll is K"],
		[AppearanceProfile.AGE_ADULT, true, false, true, "body_age adult with force_kid: every roll is K"],
	]
	for c: Array in cases:
		var pool := ResolvedPool.new()
		pool.body_age = String(c[0])
		pool.force_kid = bool(c[1])
		var want_kid: bool = bool(c[3])
		var bad: Array[String] = []
		for seed_i: int in range(1, ROLLS + 1):
			var app: CharacterAppearance = CharacterAppearance.roll(seed_i, bool(c[2]), pool)
			var body: String = String(CharacterParts.part(app.part_id("body")).get("gender", ""))
			var is_kid: bool = app.gender == CharacterOdds.KID_BODY
			if is_kid != want_kid or (want_kid and body != CharacterOdds.KID_BODY):
				bad.append("%d %s %s" % [seed_i, app.gender, app.part_id("body")])
		TestFixtures.check(res, String(c[4]), bad.is_empty(), TestFixtures.detail(bad, ROLLS, "seeds"))
	var drift: Array[String] = []
	var any_pool := ResolvedPool.new()
	any_pool.body_age = AppearanceProfile.AGE_ANY
	for seed_i: int in range(1, 21):
		if CharacterAppearance.roll(seed_i, true, any_pool).to_dict() \
				!= CharacterAppearance.roll(seed_i, true, ResolvedPool.new()).to_dict():
			drift.append(str(seed_i))
	TestFixtures.check(res, "body_age Any keeps the fresh-pool draws", drift.is_empty(), ", ".join(drift))


static func _case_elements(res: Dictionary) -> void:
	var uncovered: Array[String] = []
	var unshared: Array[String] = []
	var parents: Array[String] = []
	var disorder: Array[String] = []
	for seed_i: int in range(1, ROLLS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i)
		for group: String in CharacterOdds.SHARED_GROUPS:
			if not _row_ok(group, int(app.shared_colors.get(group, -1))):
				parents.append("%d %s %s" % [seed_i, group, app.shared_colors.get(group)])
		var layers: Array[int] = []
		for el: AppearanceElement in app.elements:
			layers.append(CharacterBaker.LAYER_ORDER.find(el.slot))
			for region: Variant in CharacterParts.part(el.part_id).get("regions", []):
				var key_text: String = CharacterAppearance.region_key((region as Dictionary).get("key", []))
				if not el.colors.has(key_text):
					uncovered.append("%d %s %s" % [seed_i, el.part_id, key_text])
					continue
				var entry: Dictionary = el.colors[key_text]
				var shared: bool = String(entry.get("group", "")) in CharacterOdds.SHARED_GROUPS
				var row: int = int(entry.get("row", -1))
				if (shared and row != -1) or (not shared and not _row_ok(String(entry.get("group", "")), row)):
					unshared.append("%d %s %s %s" % [seed_i, el.part_id, key_text, entry])
		var sorted_layers: Array[int] = layers.duplicate()
		sorted_layers.sort()
		if layers != sorted_layers or layers.has(-1):
			disorder.append("%d %s" % [seed_i, app.slots()])
	TestFixtures.check(res, "every element names a color for every mask region of its part", uncovered.is_empty(),
		TestFixtures.detail(uncovered, ROLLS, "seeds"))
	TestFixtures.check(res, "shared regions store row -1 and other regions a palette row", unshared.is_empty(),
		TestFixtures.detail(unshared, ROLLS, "seeds"))
	TestFixtures.check(res, "the parent holds a valid skin, hair and eyes row", parents.is_empty(),
		TestFixtures.detail(parents, ROLLS, "seeds"))
	TestFixtures.check(res, "elements sit in LAYER_ORDER", disorder.is_empty(), TestFixtures.detail(disorder, ROLLS, "seeds"))


#Seeds 1..LOG_SEEDS against the committed preview listing, compared through JSON so number types match.
static func _near_avoid(c: Color, avoid: PackedColorArray) -> bool:
	for a: Color in avoid:
		if CharacterAppearance.rows_near(c, a):
			return true
	return false


static func _case_clothing_hue(res: Dictionary) -> void:
	var common_rows: int = CharacterParts.palette_rows(COMMON_GROUP)
	var bad: Array[String] = []
	var checked: int = 0
	var skipped: int = 0
	for seed_i: int in range(1, ROLLS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, ResolvedPool.new())
		var avoid := PackedColorArray()
		for g: String in HUE_AVOID:
			if app.shared_colors.has(g):
				avoid.append(CharacterParts.row_color(g, int(app.shared_colors[g])))
		var any_far: bool = false
		for r: int in range(common_rows):
			if not _near_avoid(CharacterParts.row_color(COMMON_GROUP, r), avoid):
				any_far = true
				break
		if not any_far:
			skipped += 1
			continue
		for el: AppearanceElement in app.elements:
			for key: Variant in el.colors:
				var entry: Dictionary = el.colors[key]
				if String(entry.get("group", "")) != COMMON_GROUP:
					continue
				checked += 1
				var row: int = int(entry.get("row", -1))
				if _near_avoid(CharacterParts.row_color(COMMON_GROUP, row), avoid):
					bad.append("%d %s %s row %d" % [seed_i, el.part_id, key, row])
	TestFixtures.check(res, "random clothing rows keep clear of the merc's skin and hair row colors",
		bad.is_empty() and checked > 0, "%d regions, %d seeds skipped; %s" % [checked, skipped,
		TestFixtures.detail(bad, ROLLS, "seeds")])
	var skin_rows: int = CharacterParts.palette_rows("skin")
	var skin_row: int = 0
	var near_row: int = 0
	var best: int = 1 << 30
	for s: int in range(skin_rows):
		var sc: Color = CharacterParts.row_color("skin", s)
		for r: int in range(common_rows):
			var cc: Color = CharacterParts.row_color(COMMON_GROUP, r)
			var d: int = absi(sc.r8 - cc.r8) + absi(sc.g8 - cc.g8) + absi(sc.b8 - cc.b8)
			if d < best:
				best = d
				skin_row = s
				near_row = r
	var pool := ResolvedPool.new()
	pool.colors = {"skin": {skin_row: 1.0}, CharacterParts.EQUIP_GROUPS[0]: {near_row: 1.0}}
	var off: Array[String] = []
	var firsts: int = 0
	for seed_i: int in range(1, HUE_SEEDS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, pool)
		for el: AppearanceElement in app.elements:
			for region: Dictionary in CharacterParts.part(el.part_id).get("regions", []):
				if String(region.get("group", "")) != COMMON_GROUP:
					continue
				firsts += 1
				var key: String = CharacterAppearance.region_key(region.get("key", []))
				var row: int = int((el.colors.get(key, {}) as Dictionary).get("row", -1))
				if row != near_row:
					off.append("%d %s row %d" % [seed_i, el.part_id, row])
				break
	TestFixtures.check(res, "a pool's equip1 row wins even when it is the common row nearest the skin row",
		off.is_empty() and firsts > 0,
		"skin %d common %d distance %d, %d regions; %s" % [skin_row, near_row, best, firsts,
		TestFixtures.detail(off, HUE_SEEDS, "seeds")])


static func _case_log(res: Dictionary) -> void:
	if not FileAccess.file_exists(LOG_JSON):
		TestFixtures.check(res, "the preview listing is absent so the log comparison is skipped", true, LOG_JSON)
		return
	var listing: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOG_JSON))
	var bad: Array[String] = []
	for seed_i: int in range(1, LOG_SEEDS + 1):
		var want: Variant = (listing as Dictionary).get(str(seed_i)) if listing is Dictionary else null
		var got: Variant = JSON.parse_string(JSON.stringify(CharacterAppearance.roll(seed_i).to_dict()))
		if want == null or got != want:
			bad.append(str(seed_i))
	TestFixtures.check(res, "seeds 1..%d roll the looks listed in npc_preview.json" % LOG_SEEDS, bad.is_empty(),
		TestFixtures.detail(bad, LOG_SEEDS, "seeds"))


static func _case_save(res: Dictionary) -> void:
	var app: CharacterAppearance = CharacterAppearance.roll(SAVE_SEED)
	var err: Error = ResourceSaver.save(app, SAVE_PATH)
	var text: String = FileAccess.get_file_as_string(SAVE_PATH)
	var loaded: CharacterAppearance = null
	if err == OK:
		loaded = ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as CharacterAppearance
	var typed: bool = loaded != null and not loaded.elements.is_empty() \
		and loaded.elements.all(func(el: Variant) -> bool: return el is AppearanceElement)
	TestFixtures.check(res, "ResourceSaver round trip keeps the look with elements as embedded sub-resources",
		loaded != null and typed and loaded.to_dict() == app.to_dict() and text.count("[sub_resource") == app.elements.size()
		and text.count("[ext_resource") == 2,
		"err %d, %d elements, %d sub-resources" % [err, app.elements.size(), text.count("[sub_resource")])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var edited: CharacterAppearance = CharacterAppearance.roll(1)
	var first_key: String = edited.cache_key()
	edited.shared_colors["skin"] = (int(edited.shared_colors.get("skin", 0)) + 1) % CharacterParts.palette_rows("skin")
	var fresh: bool = CharacterBaker.texture(edited) != CharacterBaker.texture(CharacterAppearance.roll(1))
	TestFixtures.check(res, "an edited appearance changes its cache key and bakes a fresh texture",
		edited.cache_key() != first_key and fresh,
		"%s to %s" % [first_key, edited.cache_key()])


static func _case_generator(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var merc: MercenaryData = MercGenerator.generate(0)
	var app: CharacterAppearance = merc.appearance if merc != null else null
	TestFixtures.check(res, "a generated merc carries a rolled appearance with elements and its seed",
		app != null and not app.elements.is_empty() and app.rng_seed == merc.appearance_seed and merc.appearance_seed != 0,
		"seed %d, %d elements" % [merc.appearance_seed if merc != null else -1, app.elements.size() if app != null else -1])
	var pool: ResolvedPool = AppearanceRules.resolve(merc)
	TestFixtures.check(res, "the generated appearance is the roll of its seed over its resolved pool",
		app != null and app.to_dict() == CharacterAppearance.roll(merc.appearance_seed, true, pool).to_dict()
		and (app.gender == CharacterOdds.KID_BODY) == pool.force_kid,
		"gender %s, force_kid %s" % [app.gender if app != null else "none", pool.force_kid])
	var templates: Array = DataManager.npc_templates.values()
	var npc: MercenaryData = NPCGenerator.generate(templates[0] as NPCTemplate) if not templates.is_empty() else null
	var npc_app: CharacterAppearance = npc.appearance if npc != null else null
	var npc_pool: ResolvedPool = AppearanceRules.resolve(npc)
	TestFixtures.check(res, "a generated NPC carries the roll of its appearance seed over its resolved pool",
		npc_app != null and not npc_app.elements.is_empty() and npc_app.rng_seed == npc.appearance_seed
		and npc_app.to_dict() == CharacterAppearance.roll(npc.appearance_seed, true, npc_pool).to_dict(),
		"%d templates, seed %d" % [templates.size(), npc.appearance_seed if npc != null else -1])
	TestFixtures.reset_campaign()


#A 256x1 gray ramp, rising from black when rising, else falling from white.
static func _ramp(rising: bool) -> Image:
	var img: Image = Image.create_empty(256, 1, false, Image.FORMAT_RGBA8)
	for x: int in range(256):
		var v: int = x if rising else 255 - x
		img.set_pixel(x, 0, Color8(v, v, v, 255))
	return img


#Pixels: 0 masked probe, 1 white mask, 2 transparent base under a key, 3 transparent mask.
static func _recolor_probe(rising: bool) -> Array[Vector4i]:
	var base: Image = Image.create_empty(4, 1, false, Image.FORMAT_RGBA8)
	var mask: Image = Image.create_empty(4, 1, false, Image.FORMAT_RGBA8)
	var probe := Color8(PROBE_RGBA.x, PROBE_RGBA.y, PROBE_RGBA.z, PROBE_RGBA.w)
	var opaque := Color8(PROBE_RGBA.x, PROBE_RGBA.y, PROBE_RGBA.z, 255)
	var key := Color8(PROBE_KEY.x, PROBE_KEY.y, PROBE_KEY.z, 255)
	base.set_pixel(0, 0, probe)
	base.set_pixel(1, 0, opaque)
	base.set_pixel(2, 0, Color(0, 0, 0, 0))
	base.set_pixel(3, 0, opaque)
	mask.set_pixel(0, 0, key)
	mask.set_pixel(1, 0, Color.WHITE)
	mask.set_pixel(2, 0, key)
	mask.set_pixel(3, 0, Color(0, 0, 0, 0))
	var rows: Dictionary = {CharacterAppearance.region_key([PROBE_KEY.x, PROBE_KEY.y, PROBE_KEY.z]): _ramp(rising)}
	var out: Image = CharacterBaker.recolor(base, mask, Rect2i(0, 0, 4, 1), rows)
	var got: Array[Vector4i] = []
	if out == null or out.get_size() != Vector2i(4, 1):
		return got
	for x: int in range(4):
		got.append(_rgba(out.get_pixel(x, 0)))
	return got


static func _near_lum(px: Vector4i) -> bool:
	return absi(px.x - PROBE_LUM) <= LUM_SLACK and absi(px.y - PROBE_LUM) <= LUM_SLACK \
		and absi(px.z - PROBE_LUM) <= LUM_SLACK


static func _case_recolor(res: Dictionary) -> void:
	var rising: Array[Vector4i] = _recolor_probe(true)
	var opaque := Vector4i(PROBE_RGBA.x, PROBE_RGBA.y, PROBE_RGBA.z, 255)
	TestFixtures.check(res, "recolor leaves white-masked, transparent and unmasked pixels alone",
		rising.size() == 4 and rising[1] == opaque and rising[2].w == 0 and rising[3] == opaque, "%s" % [rising])
	TestFixtures.check(res, "recolor maps a masked pixel by luminance and keeps its alpha",
		rising.size() == 4 and _near_lum(rising[0]) and rising[0].w == PROBE_RGBA.w,
		"%s want gray %d alpha %d" % [rising[0] if rising.size() == 4 else Vector4i(), PROBE_LUM, PROBE_RGBA.w])
	var falling: Array[Vector4i] = _recolor_probe(false)
	TestFixtures.check(res, "a row lighter at x 0 is read from the light end so light stays light",
		falling.size() == 4 and _near_lum(falling[0]) and falling[0].w == PROBE_RGBA.w,
		"%s want gray %d" % [falling[0] if falling.size() == 4 else Vector4i(), PROBE_LUM])


static func _case_bake(res: Dictionary) -> void:
	var bad: Array[String] = []
	for seed_i: int in range(1, BAKES + 1):
		var idle: Image = CharacterBaker.bake_frame(CharacterAppearance.roll(seed_i), 0, 0)
		if idle == null or idle.get_size() != FRAME_SIZE or _opaque(idle) == 0:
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
		and _rgba8(sheet.get_region(Rect2i(Vector2i.ZERO, FRAME_SIZE))).get_data() == _rgba8(frame).get_data()
	TestFixtures.check(res, "the idle frame matches the top-left cell of the sheet", same, "seed 1")
	var tex: ImageTexture = CharacterBaker.texture(app)
	TestFixtures.check(res, "texture(app) returns one cached texture per seed",
		tex != null and CharacterBaker.texture(app) == tex and CharacterBaker.texture(CharacterAppearance.roll(1)) == tex,
		"%s" % [tex])


static func _find_sprite(root: Node) -> CharacterSprite:
	if root is CharacterSprite:
		return root as CharacterSprite
	for child: Node in root.get_children():
		var found: CharacterSprite = _find_sprite(child)
		if found != null:
			return found
	return null


static func _case_sprite(res: Dictionary, host: Node) -> void:
	TestFixtures.check(res, "motion 0 frame 2 is frame index 2 and motion 7 frame 1 is 1 * 9 + 4",
		CharacterSprite.frame_index(0, 2) == 2 and CharacterSprite.frame_index(7, 1) == 13,
		"%d %d" % [CharacterSprite.frame_index(0, 2), CharacterSprite.frame_index(7, 1)])
	var scene: PackedScene = load(CHARACTER_SCENE) as PackedScene
	var sprite: CharacterSprite = scene.instantiate() as CharacterSprite if scene != null else null
	TestFixtures.check(res, "characterScene.tscn roots a CharacterSprite", sprite != null, CHARACTER_SCENE)
	if sprite == null:
		return
	host.add_child(sprite)
	await TestFixtures.frames(host, 1)
	var sheet: Sprite2D = sprite.get_node_or_null("Sheet") as Sprite2D
	var frames: Array[int] = []
	if sheet != null:
		sprite.set_motion(0, 2)
		frames.append(sheet.frame)
		sprite.set_motion(7, 1)
		frames.append(sheet.frame)
		sprite.idle()
		frames.append(sheet.frame)
	TestFixtures.check(res, "the Sheet sprite is a 9x6 grid that set_motion and idle drive",
		sheet != null and sheet.hframes == 9 and sheet.vframes == 6 and frames == WANT_FRAMES,
		"frames %s" % [frames])
	var app: CharacterAppearance = CharacterAppearance.roll(3)
	sprite.set_appearance(app)
	TestFixtures.check(res, "set_appearance shows the baked texture",
		sheet != null and sheet.texture != null and sheet.texture == CharacterBaker.texture(app), "seed 3")
	var prop: CharacterAppearance = CharacterAppearance.roll(4)
	sprite.appearance = prop
	TestFixtures.check(res, "setting the appearance property shows its baked texture",
		sheet != null and sprite.appearance == prop and sheet.texture == CharacterBaker.texture(prop), "seed 4")
	sprite.appearance = null
	TestFixtures.check(res, "clearing the appearance property clears the texture",
		sheet != null and sheet.texture == null, "%s" % [sheet.texture if sheet != null else null])
	var fresh_x: float = sprite.scale.x
	sprite.face_right = false
	TestFixtures.check(res, "a fresh sprite faces right by a root flip and face_right off unflips it",
		fresh_x == -1.0 and sprite.scale.x == 1.0 and sheet != null and not sheet.flip_h,
		"fresh %f off %f" % [fresh_x, sprite.scale.x])
	sprite.queue_free()
	await TestFixtures.frames(host, 1)


static func _case_portrait(res: Dictionary, host: Node) -> void:
	var scene: PackedScene = load(PORTRAIT_SCENE) as PackedScene
	var face: MercPortrait = scene.instantiate() as MercPortrait if scene != null else null
	if face == null:
		TestFixtures.check(res, "the merc portrait scene loads", false, PORTRAIT_SCENE)
		return
	host.add_child(face)
	await TestFixtures.frames(host, 1)
	var view := MercView.new()
	view.uid = 91
	view.name = "Builder Probe"
	view.appearance_seed = PORTRAIT_SEED
	face.set_merc(view)
	var sprite: CharacterSprite = _find_sprite(face)
	var app: CharacterAppearance = sprite.appearance if sprite != null else null
	var sheet: Sprite2D = sprite.get_node_or_null("Sheet") as Sprite2D if sprite != null else null
	TestFixtures.check(res, "the portrait shows the baked texture of the merc appearance seed",
		app != null and app.rng_seed == PORTRAIT_SEED and sheet != null and sheet.texture == CharacterBaker.texture(app, true),
		"sprite %s seed %d" % [sprite != null, app.rng_seed if app != null else -1])
	var held := MercView.new()
	held.uid = 92
	held.name = "Resource Probe"
	held.appearance_seed = PORTRAIT_SEED
	held.appearance = CharacterAppearance.roll(VIEW_SEED, true)
	face.set_merc(held)
	TestFixtures.check(res, "the portrait shows the view's own appearance resource over its seed",
		sprite != null and sprite.appearance == held.appearance and sheet != null
		and sheet.texture == CharacterBaker.texture(held.appearance, true),
		"seed %d" % [sprite.appearance.rng_seed if sprite != null and sprite.appearance != null else -1])
	TestFixtures.check(res, "the portrait's character faces right",
		sprite != null and sprite.scale.x == -1.0, "scale.x %f" % [sprite.scale.x if sprite != null else 0.0])
	face.queue_free()
	await TestFixtures.frames(host, 1)


static func _case_gear(res: Dictionary) -> void:
	var atlases: Array[Dictionary] = GearIconBaker.atlases()
	TestFixtures.check(res, "the gear atlas index lists atlases", not atlases.is_empty(), "%d atlases" % atlases.size())
	var bad: Array[String] = []
	var off_palette: Array[String] = []
	var common_rows: int = CharacterParts.palette_rows(GearIconBaker.PALETTE_GROUP)
	for i: int in range(GEAR_ROLLS):
		var rng := RandomNumberGenerator.new()
		rng.seed = i + 1
		var icon: Dictionary = GearIconBaker.random_icon(rng)
		var colors: Dictionary = icon.get("colors", {})
		if colors.is_empty():
			off_palette.append("%d no colors" % (i + 1))
		for key_name: Variant in colors:
			var pick: Dictionary = colors[key_name] if colors[key_name] is Dictionary else {}
			var row: int = int(pick.get("row", -1))
			if not GearIconBaker.MASK_KEYS.has(key_name) or String(pick.get("group", "")) != GearIconBaker.PALETTE_GROUP \
					or row < 0 or row >= common_rows:
				off_palette.append("%d %s %s" % [i + 1, key_name, pick])
		var img: Image = icon.get("image") as Image
		if img == null:
			bad.append("%d no image" % (i + 1))
			continue
		var rect: Rect2i = icon.get("rect", Rect2i())
		var plain: Image = GearIconBaker.icon(String(icon.get("atlas", "")), rect, {})
		if plain == null or plain.get_size() != img.get_size() or img.get_size() != rect.size:
			bad.append("%d size %s" % [i + 1, img.get_size()])
			continue
		var base: Image = _rgba8(plain)
		var changed: int = GuiIconTests.count_pixels(_rgba8(img),
			func(x: int, y: int, px: Color) -> bool: return _rgba(px) != _rgba(base.get_pixel(x, y)))
		if changed == 0:
			bad.append("%d %s unchanged" % [i + 1, icon.get("atlas")])
	TestFixtures.check(res, "random_icon recolors masked pixels of a rect-sized icon", bad.is_empty(),
		TestFixtures.detail(bad, GEAR_ROLLS, "icons"))
	TestFixtures.check(res, "random_icon colors are common palette rows in range for mask keys",
		off_palette.is_empty() and common_rows > 0,
		"%d rows; %s" % [common_rows, TestFixtures.detail(off_palette, GEAR_ROLLS, "icons")])


static func _case_preview(res: Dictionary) -> void:
	var made: Dictionary = NpcPreview.write(PREVIEW_COUNT, PREVIEW_DIR)
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(String(made.get("path", ""))))
	var cell: Vector2i = CharacterBaker.FRAME_SIZE * NpcPreview.SCALE
	var rows: int = ceili(PREVIEW_COUNT / float(NpcPreview.COLUMNS))
	var want := Vector2i(NpcPreview.COLUMNS * cell.x + (NpcPreview.COLUMNS + 1) * NpcPreview.GAP,
		rows * cell.y + (rows + 1) * NpcPreview.GAP)
	TestFixtures.check(res, "the NPC preview writes a 10 column atlas of 2x cells",
		bool(made.get("ok", false)) and img != null and img.get_size() == want,
		"%s want %s %s" % [img.get_size() if img != null else Vector2i(-1, -1), want, made.get("errors")])
	var listing: Variant = JSON.parse_string(FileAccess.get_file_as_string(String(made.get("json", ""))))
	TestFixtures.check(res, "the preview json lists every seed",
		listing is Dictionary and (listing as Dictionary).size() == PREVIEW_COUNT and (listing as Dictionary).has("1"),
		"%d entries" % ((listing as Dictionary).size() if listing is Dictionary else -1))
