class_name CharacterBodyTests

#The body parts: Steeljoint and the extra body packs, wings, and the eye white mask, roll and bake.
#Run with the character-body-tests harness flag.

const EYE_WHITE_SEEDS: int = 30
#Eye white row 5 is black; frame 0 of a body shows 4 to 10 eye white pixels.
const EYE_WHITE_ROW: int = 5
const EYE_WHITE_MIN: int = 4
const EYE_WHITE_MAX: int = 10
const WINGS_SEEDS: int = 40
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
#Extra body packs by pack token (the kid packs keyed K), their extra parts by slot, and the profiles that must weight
#indexed families.
const EXTRA_BODY_PACKS: Array[String] = ["GOB", "ORC", "ALN", "FAI", "WLF", "DRG", "AMP", "FEL", "ELE"]
const KID_BODY_PACKS: Array[String] = ["GOB", "FAI"]
const KID_PROFILE_BODIES: Dictionary = {"Moet": "GOB_K_SV_body_p01", "Fairy": "FAI_K_SV_body_p01"}
const KID_PROFILE_SEEDS: int = 20
const EXTRA_PARTS: Dictionary = {"ORC_U_SV_FacialMark1_p01": "facial_mark", "FAI_K_SV_Wings1_p01": "wings"}
const EXTRA_PROFILES: Dictionary = {"Moet": "ancestry", "Fairy": "ancestry", "Hibridia": "ancestry", "Dwarf": "ancestry",
	"Scalefolk": "bloodline", "Amphibifolk": "bloodline", "Megafolk": "bloodline"}
const GOB_SKIN_ROW: int = 96


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	CharacterParts.reset()
	_case_steeljoint_body(res)
	_case_new_bodies(res)
	_case_wings(res)
	_case_eye_white_mask(res)
	_case_eye_white_roll(res)
	_case_eye_white_bake(res)
	return TestFixtures.summarize(res, "CHARACTER BODY")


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
	for g: String in CharacterFixtures.BODY_GENDERS:
		fits.append(CharacterFixtures.has_part(CharacterParts.parts("body", g), STEEL_BODY))
	TestFixtures.check(res, "the Steeljoint body fits F and M bodies and never K", fits == [true, true, false], "%s" % [fits])
	if part.is_empty():
		return
	var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "M", "parts": {"body": STEEL_BODY},
		"colors": {"skin": {"group": "skin", "row": STEEL_SKIN_ROW}}})
	var baked: Image = CharacterFixtures.rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var raw: Image = CharacterFixtures.bake_space(CharacterParts.load_pair(STEEL_BODY)[0])
	var diff: int = 0
	var raw_light: int = 0
	for y: int in range(CharacterFixtures.FRAME_SIZE.y):
		for x: int in range(CharacterFixtures.FRAME_SIZE.x):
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
	for pack: String in EXTRA_BODY_PACKS:
		var kid: bool = pack in KID_BODY_PACKS
		var gender: String = "K" if kid else "U"
		var id: String = "%s_%s_SV_body_p01" % [pack, gender]
		var part: Dictionary = CharacterParts.part(id)
		var fits: Array[bool] = []
		for g: String in CharacterFixtures.BODY_GENDERS:
			fits.append(CharacterFixtures.has_part(CharacterParts.parts("body", g), id))
		var want: Array[bool] = [true, true, false]
		if kid:
			want = [false, false, true]
		if String(part.get("gender", "")) != gender or String(part.get("pack", "")) != pack or fits != want:
			bad.append("%s %s %s %s" % [id, part.get("gender"), part.get("pack"), fits])
	for id: String in EXTRA_PARTS:
		if String(CharacterParts.part(id).get("slot", "")) != String(EXTRA_PARTS[id]):
			bad.append("%s slot %s" % [id, CharacterParts.part(id).get("slot")])
	TestFixtures.check(res, "the extra bodies fit F and M only as U, GOB and FAI fit K only as K, the parts sit in their slots",
		bad.is_empty(), TestFixtures.detail(bad, EXTRA_BODY_PACKS.size() + EXTRA_PARTS.size(), "parts"))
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
	for id: String in _body_ids():
		families[CharacterParts.family(id)] = true
	var loose: Array[String] = []
	AppearanceProfiles.reset()
	for profile_name: String in EXTRA_PROFILES:
		var kind: String = String(EXTRA_PROFILES[profile_name])
		var profile: AppearanceProfile = AppearanceProfiles.load_profile(kind, profile_name)
		if profile == null or profile.kind != kind or profile.profile_name != profile_name or not profile.sets_body():
			loose.append("%s did not load as a %s with bodies" % [profile_name, kind])
			continue
		for fam: Variant in profile.body_weights:
			if not families.has(String(fam)):
				loose.append("%s %s" % [profile_name, fam])
	TestFixtures.check(res, "the extra-pack profiles load and weight only body families present in the index",
		loose.is_empty(), TestFixtures.detail(loose, EXTRA_PROFILES.size(), "profiles"))
	_gob_bake(res)


#Frame 0 of the goblin body baked with its skin row: at least STEEL_MIN_DIFF pixels change and every eyes key pixel stays raw.
static func _gob_bake(res: Dictionary) -> void:
	if not CharacterFixtures.require_parts(res, "the goblin bake test parts are indexed", [CharacterFixtures.GOB_BODY]):
		return
	var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "K",
		"parts": {"body": CharacterFixtures.GOB_BODY}, "colors": {"skin": {"group": "skin", "row": GOB_SKIN_ROW}}})
	var baked: Image = CharacterFixtures.rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var raw: Image = CharacterFixtures.bake_space(CharacterParts.load_pair(CharacterFixtures.GOB_BODY)[0])
	var eyes: Array[Vector2i] = _eye_cells(CharacterFixtures.GOB_BODY)
	var diff: int = 0
	var kept: int = 0
	for y: int in range(CharacterFixtures.FRAME_SIZE.y):
		for x: int in range(CharacterFixtures.FRAME_SIZE.x):
			var same: bool = baked.get_pixel(x, y) == raw.get_pixel(x, y)
			if not same:
				diff += 1
			elif (Vector2i(x, y) - CharacterFixtures.HEADROOM_SHIFT) in eyes:
				kept += 1
	TestFixtures.check(res, "a goblin skin row bake of the GOB body recolors the skin and keeps every eyes key pixel",
		diff >= STEEL_MIN_DIFF and not eyes.is_empty() and kept == eyes.size() and GOB_SKIN_ROW < CharacterParts.palette_rows("skin"),
		"%d differing, %d of %d eye pixels kept, %d skin rows" % [diff, kept, eyes.size(), CharacterParts.palette_rows("skin")])


#Frame 0 baked with eye white row 0: every lens pixel (eye white key) is white and no raw lens color survives.
static func _steel_lens_bake(res: Dictionary) -> void:
	var group: String = CharacterParts.EYE_WHITE_GROUP
	var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0, "gender": "M", "parts": {"body": STEEL_BODY},
		"colors": {"skin": {"group": "skin", "row": STEEL_SKIN_ROW}, group: {"group": group, "row": 0}}})
	var baked: Image = CharacterFixtures.rgba8(CharacterBaker.bake_frame(app, 0, 0))
	var mask: Image = CharacterFixtures.bake_space(CharacterParts.load_pair(STEEL_BODY)[1])
	var white: Vector4i = CharacterFixtures.rgba(CharacterParts.EYE_WHITE_COLORS[0])
	var lens: int = 0
	var whited: int = 0
	var raw: int = 0
	for y: int in range(CharacterFixtures.FRAME_SIZE.y):
		for x: int in range(CharacterFixtures.FRAME_SIZE.x):
			var c: Color = baked.get_pixel(x, y)
			if c.a8 > 0 and CharacterFixtures.rgba(c) == CharacterFixtures.rgba(STEEL_LENS):
				raw += 1
			var m: Color = mask.get_pixel(x, y)
			if m.a8 == 255 and [m.r8, m.g8, m.b8] == CharacterParts.EYE_WHITE_KEY:
				lens += 1
				if CharacterFixtures.rgba(c) == white:
					whited += 1
	TestFixtures.check(res, "an eye white row 0 bake of the Steeljoint body turns every lens pixel white, no raw lens left",
		lens >= EYE_WHITE_MIN and whited == lens and raw == 0, "%d lens, %d white, %d raw" % [lens, whited, raw])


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
	for entry: Variant in CharacterFixtures.index_parts():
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
	for y: int in range(CharacterFixtures.PART_FRAME.y):
		for x: int in range(CharacterFixtures.PART_FRAME.x):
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
		for y: int in range(CharacterFixtures.PART_FRAME.y):
			for x: int in range(CharacterFixtures.PART_FRAME.x):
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
	var want: Vector4i = CharacterFixtures.rgba(CharacterParts.EYE_WHITE_COLORS[EYE_WHITE_ROW])
	var ids: Array[String] = _body_ids().filter(_has_eye_white)
	for id: String in ids:
		var gender: String = String(CharacterParts.part(id).get("gender", "M"))
		var app: CharacterAppearance = CharacterAppearance.from_dict({"seed": 0,
			"gender": "M" if gender == "U" else gender, "parts": {"body": id},
			"colors": {CharacterParts.EYE_WHITE_GROUP: {"group": CharacterParts.EYE_WHITE_GROUP, "row": EYE_WHITE_ROW}}})
		var frame: Image = CharacterFixtures.rgba8(CharacterBaker.bake_frame(app, 0, 0))
		var eyes: Array[Vector2i] = _eye_cells(id)
		var white: int = 0
		var dyed: int = 0
		for y: int in range(CharacterFixtures.FRAME_SIZE.y):
			for x: int in range(CharacterFixtures.FRAME_SIZE.x):
				if not _near_eye(Vector2i(x, y) - CharacterFixtures.HEADROOM_SHIFT, eyes):
					continue
				var px: Vector4i = CharacterFixtures.rgba(frame.get_pixel(x, y))
				if px == Vector4i(255, 255, 255, 255):
					white += 1
				elif px == want:
					dyed += 1
		if white > 0 or dyed < EYE_WHITE_MIN:
			bad.append("%s %d white %d dyed" % [id, white, dyed])
	TestFixtures.check(res, "a body baked with eye white row 5 has black eye whites and no pure white beside the eyes",
		not ids.is_empty() and bad.is_empty(), TestFixtures.detail(bad, ids.size(), "bodies"))
