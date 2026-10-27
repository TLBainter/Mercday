class_name CharacterTests

#The character parts library: the parts index, lookups, palettes, slot odds, families, shape folds and overrides.
#Run with the character-tests harness flag.

const GENDERS: Array[String] = ["F", "M", "K", "U"]
const KEEP_LINE: String = "importer=\"keep\""
const FOLD_SEEDS: int = 80
const CLOAK_SEEDS: int = 40
#A profile name no TSV row uses.
const FAMILY_ANCESTRY: String = "Test Family Ancestry"


static func run(_host: Node) -> bool:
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
	return TestFixtures.summarize(res, "CHARACTER")


static func _index_slots() -> Array[String]:
	var out: Array[String] = []
	for slot: Variant in CharacterParts.index().get("slots", []) as Array:
		out.append(String(slot))
	return out


static func _case_index(res: Dictionary) -> void:
	var index: Dictionary = CharacterParts.index()
	var parts: Array = CharacterFixtures.index_parts()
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
	for group: String in CharacterFixtures.GROUPS:
		var entry: Dictionary = palettes.get(group, {}) as Dictionary
		if not FileAccess.file_exists("%s/%s" % [CharacterParts.ROOT, String(entry.get("file", ""))]):
			absent.append(group)
	TestFixtures.check(res, "the index lists a palette file for all four groups", absent.is_empty(),
		TestFixtures.detail(absent, CharacterFixtures.GROUPS.size(), "groups"))


static func _case_lookup(res: Dictionary) -> void:
	var misfit: Array[String] = []
	var empty: Array[String] = []
	for slot: String in _index_slots():
		for gender: String in CharacterFixtures.BODY_GENDERS:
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
	for entry: Variant in CharacterFixtures.index_parts():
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
		if pair.size() != 2 or pair[0] == null or pair[0].get_size() != CharacterFixtures.PART_CELL:
			bad.append("%s base" % id)
		elif bool(part.get("has_mask", false)) != (pair[1] != null):
			bad.append("%s mask presence" % id)
		elif pair[1] != null and pair[1].get_size() != CharacterFixtures.PART_CELL:
			bad.append("%s mask size" % id)
	TestFixtures.check(res, "part(id) finds a part and load_pair gives a 576x384 base and a mask only when masked",
		bad.is_empty() and not masked.is_empty(), "%s masked %s plain %s" % [bad, masked.get("id"), plain.get("id")])


static func _case_palettes(res: Dictionary) -> void:
	var bad: Array[String] = []
	for group: String in CharacterFixtures.GROUPS:
		var count: int = CharacterParts.palette_rows(group)
		var row: Image = CharacterParts.palette_row(group, 0) if count > 0 else null
		if count <= 0 or row == null or row.get_size() != Vector2i(256, 1):
			bad.append("%s rows %d" % [group, count])
	TestFixtures.check(res, "skin, hair, eyes and common each hold gradient rows 256 wide", bad.is_empty(),
		TestFixtures.detail(bad, CharacterFixtures.GROUPS.size(), "groups"))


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


#The ears family the TRI p02 ears sit in, whichever family the shape fold put them in.
static func ears_family() -> String:
	return CharacterParts.family("TRI_F_SV_Ears_p02")


static func _case_families(res: Dictionary) -> void:
	var members: Array[String] = []
	for g: String in CharacterFixtures.BODY_GENDERS:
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
	var img: Image = Image.create_empty(CharacterFixtures.PART_FRAME.x, CharacterFixtures.PART_FRAME.y, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, top, CharacterFixtures.PART_FRAME.x, bottom - top), Color.WHITE)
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
	var img: Image = Image.create_empty(CharacterFixtures.PART_FRAME.x, CharacterFixtures.PART_FRAME.y, false, Image.FORMAT_RGBA8)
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
	var rows: Array[PackedStringArray] = _override_table(res)
	var slots: Array[String] = _index_slots()
	_override_rows(res, rows, slots)
	_family_strays(res, slots)
	_mask_override(res)


#The PartOverrides.tsv rows below the header, split on tabs.
static func _override_table(res: Dictionary) -> Array[PackedStringArray]:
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
	return rows


static func _override_rows(res: Dictionary, rows: Array[PackedStringArray], slots: Array[String]) -> void:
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


static func _family_strays(res: Dictionary, slots: Array[String]) -> void:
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


static func _mask_override(res: Dictionary) -> void:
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
		for g: String in CharacterFixtures.BODY_GENDERS:
			for p: Dictionary in CharacterParts.parts(slot, g):
				if String(p.get("id", "")) == id:
					return true
	return false


static func _family_ears_bad(pool: ResolvedPool) -> String:
	var bad: Array[String] = []
	for seed_i: int in range(1, CharacterFixtures.FAMILY_SEEDS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, false, pool)
		var id: String = app.part_id("ears")
		if id.is_empty() or String(CharacterParts.part(id).get("gender", "")) != app.gender:
			bad.append("%d %s '%s'" % [seed_i, app.gender, id])
	return "" if bad.is_empty() else TestFixtures.detail(bad, CharacterFixtures.FAMILY_SEEDS, "seeds")
