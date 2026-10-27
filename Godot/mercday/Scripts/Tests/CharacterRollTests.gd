class_name CharacterRollTests

#The appearance roll: fits, beards, body age, slot units, elements, clothing hue, save and generator.
#Run with the character-roll-tests harness flag.

const ROLLS: int = 200
const SAVE_SEED: int = 7
const SAVE_PATH: String = "user://appearance_test.tres"
const BEARD_SEEDS: int = 300
const HUE_SEEDS: int = 30
const HUE_AVOID: Array[String] = ["skin", "hair"]
const COMMON_GROUP: String = "common"


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	CharacterParts.reset()
	_case_no_fit(res)
	_case_roll(res)
	_case_beard_female(res)
	_case_beard_kid(res)
	_case_kid_beards(res)
	_case_body_age(res)
	_case_units(res)
	_case_ears_split(res)
	_case_elements(res)
	_case_clothing_hue(res)
	_case_save(res)
	_case_generator(res)
	return TestFixtures.summarize(res, "CHARACTER ROLL")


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
	var slots: Array = CharacterFixtures.index_parts().map(func(p: Variant) -> String:
		return String((p as Dictionary).get("slot", "")))
	var indexed: bool = slots.has("ears") and slots.has("beast_ears")
	TestFixtures.check(res, "open ears|beast_ears rolls pick ears more often than beast_ears",
		ears > beast and (not indexed or beast > 0), "ears %d beast_ears %d of %d" % [ears, beast, ROLLS])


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
			for seed_i: int in range(1, CharacterFixtures.FAMILY_SEEDS + 1):
				var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, pool)
				seen[app.gender] = true
				var want: String = member if app.gender == "F" else ""
				if app.element("body") == null or app.part_id("hair_back") != want:
					bad.append("%d %s '%s'" % [seed_i, app.gender, app.part_id("hair_back")])
		TestFixtures.check(res, "%s pool: an F-only hair_back family rolls only on F bodies, others get none"
			% ("strict" if strict else "open"),
			bad.is_empty() and CharacterFixtures.BODY_GENDERS.all(func(g: String) -> bool: return seen.has(g)),
			"%s %s" % [seen.keys(), TestFixtures.detail(bad, CharacterFixtures.FAMILY_SEEDS * 2, "rolls")])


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
	return (CharacterFixtures.GROUPS.has(group) or group == CharacterParts.EYE_WHITE_GROUP) and row >= 0 \
		and row < CharacterParts.palette_rows(group)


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
		CharacterFixtures.BODY_GENDERS.all(func(g: String) -> bool: return int(genders.get(g, 0)) > 0), "%s" % [genders])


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
	_kid_eye_offsets(res)
	_kid_shift_frames(res)
	_kid_twin_offset(res, _kid_twins(res))


static func _kid_eye_offsets(res: Dictionary) -> void:
	var imgs: Array[Image] = []
	for i: int in range(4):
		imgs.append(Image.create_empty(CharacterFixtures.PART_CELL.x, CharacterFixtures.PART_CELL.y, false, Image.FORMAT_RGBA8))
	var eye: Color = Color8(44, 128, 203)
	for y: int in range(10, 12):
		for x: int in range(10, 14):
			for at: Vector2i in [Vector2i(x, y), Vector2i(x + CharacterFixtures.PART_FRAME.x, y)]:
				imgs[0].set_pixelv(at, Color.WHITE)
				imgs[1].set_pixelv(at, eye)
			imgs[2].set_pixel(x + 1, y + 6, Color.WHITE)
			imgs[3].set_pixel(x + 1, y + 6, eye)
	var offs: Array[Vector2i] = CharacterPartsBuilder.eye_offsets(imgs[0], imgs[1], imgs[2], imgs[3])
	var want: Vector2i = Vector2i(1, 6)
	TestFixtures.check(res, "eye_offsets: eyed frame, band fallback and global fallback",
		offs.size() == 54 and offs[0] == want and offs[1] == want and offs[9] == want,
		"%d offsets; first ten %s" % [offs.size(), offs.slice(0, 10)])


static func _kid_shift_frames(res: Dictionary) -> void:
	var src: Image = Image.create_empty(CharacterFixtures.PART_CELL.x, CharacterFixtures.PART_CELL.y, false, Image.FORMAT_RGBA8)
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


#Checks the indexed K beard twins and returns the first MZ M beard that has one.
static func _kid_twins(res: Dictionary) -> String:
	var k_packs: Dictionary = {}
	for p: Dictionary in CharacterParts.parts("body", "K"):
		if String(p["gender"]) == "K":
			k_packs[String(p["pack"])] = true
	var bad: Array[String] = []
	var twins: Dictionary = {}
	var first_mz: String = ""
	for p: Variant in CharacterFixtures.index_parts():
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
	return first_mz


static func _kid_twin_offset(res: Dictionary, first_mz: String) -> void:
	var m_body: Array[Image] = CharacterParts.load_pair("MZ_M_SV_body_p01")
	var k_body: Array[Image] = CharacterParts.load_pair("MZ_K_SV_body_p01")
	if first_mz.is_empty() or m_body.size() < 2 or k_body.size() < 2 or m_body[1] == null or k_body[1] == null:
		TestFixtures.check(res, "MZ K twin frame 0 sits at the M frame 0 moved by the eye offset", false, "missing parts")
		return
	var real: Array[Vector2i] = CharacterPartsBuilder.eye_offsets(m_body[0], m_body[1], k_body[0], k_body[1])
	var frame0: Rect2i = Rect2i(Vector2i.ZERO, CharacterFixtures.PART_FRAME)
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


static func _near_avoid(c: Color, avoid: PackedColorArray) -> bool:
	for a: Color in avoid:
		if CharacterAppearance.rows_near(c, a):
			return true
	return false


static func _case_clothing_hue(res: Dictionary) -> void:
	var common_rows: int = CharacterParts.palette_rows(COMMON_GROUP)
	_hue_clear(res, common_rows)
	_hue_pool(res, common_rows)


static func _hue_clear(res: Dictionary, common_rows: int) -> void:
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


static func _hue_pool(res: Dictionary, common_rows: int) -> void:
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
