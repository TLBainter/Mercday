@tool
class_name CharacterAppearance extends Resource

#A rolled look: one AppearanceElement per filled slot in CharacterBaker.LAYER_ORDER, plus the shared skin, hair, eye and
#eye white rows (group -> row) that every element region of a shared group takes.

const SEED_MAX: int = 0x7fffffff
#A random clothing row redraws up to ROW_REDRAWS times while its color is within NEAR_ROW (sum of RGB 0..255
#differences) of the merc's skin or hair row.
const NEAR_ROW: int = 36
const ROW_REDRAWS: int = 8
const AVOID_GROUPS: Array[String] = ["skin", "hair"]

@export var rng_seed: int = 0
@export var gender: String = "M"
@export var elements: Array[AppearanceElement] = []
@export var shared_colors: Dictionary = {}


#adult drops the kid body from the gender roll. The draw order is fixed so a seed always gives the same look.
#A pool (AppearanceRules) weights bodies, unit odds, part families and color rows; its empty dicts draw as no pool.
static func roll(roll_seed: int, adult: bool = false, pool: ResolvedPool = null) -> CharacterAppearance:
	var rng := RandomNumberGenerator.new()
	rng.seed = roll_seed
	var app := CharacterAppearance.new()
	app.rng_seed = roll_seed
	var kid: bool = pool != null and (pool.force_kid or pool.body_age == AppearanceProfile.AGE_KID)
	var adult_only: bool = adult or (pool != null and pool.body_age == AppearanceProfile.AGE_ADULT)
	app.gender = CharacterOdds.KID_BODY if kid else _pick_gender(rng, adult_only)
	var picked: Dictionary = {}
	var bodies: Array[Dictionary] = CharacterParts.parts("body", app.gender)
	if not bodies.is_empty():
		picked["body"] = _pick_part(rng, "body", bodies, pool.bodies if pool != null else {}, app.gender)
	var body_gender: String = String(CharacterParts.part(String(picked.get("body", ""))).get("gender", app.gender))
	for unit: String in CharacterOdds.UNITS:
		if unit == "beard" and not beard_allowed(body_gender, pool):
			continue
		if unit == "wings" and pool != null and pool.no_wings:
			continue
		var unit_gender: String = beard_gender(body_gender) if unit == "beard" else app.gender
		var sets: bool = false
		if pool != null:
			for slot: String in CharacterOdds.unit_slots(unit):
				sets = sets or not (pool.parts.get(slot, {}) as Dictionary).is_empty()
		if pool != null and pool.strict and not sets:
			continue
		if sets:
			_roll_set_unit(rng, unit, unit_gender, pool, picked)
		else:
			var odds: float = float(CharacterOdds.UNIT_ODDS[unit])
			if pool != null:
				odds = float(pool.slot_odds.get(unit, odds))
			if rng.randf() < odds:
				_roll_open_unit(rng, unit, unit_gender, picked)
	if picked.has("cloak1"):
		var partner: String = CharacterParts.cloak_partner(String(picked["cloak1"]))
		if String(CharacterParts.part(partner).get("slot", "")) != CharacterParts.CLOAK_FRONT_SLOT:
			var fam: String = CharacterParts.cloak_partner(CharacterParts.family(String(picked["cloak1"])))
			partner = CharacterParts.family_member("cloak2", fam, app.gender) if not fam.is_empty() else ""
		if not partner.is_empty():
			picked["cloak2"] = partner
	for group: String in CharacterOdds.SHARED_GROUPS:
		var count: int = CharacterParts.palette_rows(group)
		if count > 0:
			app.shared_colors[group] = _pick_row(rng, group, count, pool)
	var rolled: Dictionary = {}
	for slot: String in picked:
		rolled[slot] = _element(slot, picked[slot], rng, pool, app.shared_colors)
	app.elements = _in_layer_order(rolled)
	return app


#Beards roll on M body parts; F and U with beard_female and K with beard_kid.
static func beard_allowed(body_gender: String, pool: ResolvedPool) -> bool:
	return body_gender == "M" or (body_gender in ["F", "U"] and pool != null and pool.beard_female) \
		or (body_gender == "K" and pool != null and pool.beard_kid)


#Beard part gender for a body: the K twins (shifted to the kid face) when indexed, else the M beards.
static func beard_gender(body_gender: String) -> String:
	return "K" if body_gender == CharacterOdds.KID_BODY and not CharacterParts.parts("beard", "K").is_empty() else "M"


#A unit whose pool sets parts: a link draws None against fill once, then each slot picks; a group or slot picks once.
static func _roll_set_unit(rng: RandomNumberGenerator, unit: String, want_gender: String, pool: ResolvedPool,
		picked: Dictionary) -> void:
	var unit_slot_list: Array[String] = CharacterOdds.unit_slots(unit)
	var candidates: Dictionary = {}
	var none_w: float = 0.0
	for slot: String in unit_slot_list:
		var weights: Dictionary = pool.parts.get(slot, {})
		candidates.merge(_fitting_weights(slot, weights, want_gender), true)
		if not CharacterOdds.is_link(unit) or slot == unit_slot_list[0]:
			none_w += maxf(float(weights.get(CharacterOdds.NONE_ID, 0.0)), 0.0)
	if CharacterOdds.is_link(unit):
		var fill_w: float = 0.0
		for id: Variant in candidates:
			fill_w += float(candidates[id])
		var draw: String = ResolvedPool.weighted_pick(rng, {CharacterOdds.NONE_ID: none_w,
			"fill": fill_w if fill_w > 0.0 else 1.0})
		if draw == CharacterOdds.NONE_ID:
			return
		for slot: String in unit_slot_list:
			var weights: Dictionary = pool.parts.get(slot, {})
			var options: Array[Dictionary] = CharacterParts.parts(slot, want_gender)
			if options.is_empty() or (weights.is_empty() and pool.strict):
				continue
			var part_pick: String = _pick_part(rng, slot, options, weights, want_gender)
			if not part_pick.is_empty():
				picked[slot] = part_pick
		return
	if candidates.is_empty():
		return
	var table: Dictionary = candidates.duplicate()
	if none_w > 0.0:
		table[CharacterOdds.NONE_ID] = none_w
	var id_pick: String = ResolvedPool.weighted_pick(rng, table)
	if id_pick == CharacterOdds.NONE_ID or (id_pick.is_empty() and none_w > 0.0):
		return
	if id_pick.is_empty():
		var ids: Array = candidates.keys()
		id_pick = String(ids[rng.randi_range(0, ids.size() - 1)])
	id_pick = _any_member(rng, id_pick, want_gender)
	picked[String(CharacterParts.part(id_pick).get("slot", ""))] = id_pick


#A unit that passed its fill roll with no pool parts: uniform per slot for a link, else over the unit's options.
static func _roll_open_unit(rng: RandomNumberGenerator, unit: String, want_gender: String, picked: Dictionary) -> void:
	if CharacterOdds.is_link(unit):
		for slot: String in CharacterOdds.unit_slots(unit):
			var slot_options: Array[Dictionary] = CharacterParts.parts(slot, want_gender)
			if not slot_options.is_empty():
				picked[slot] = String(slot_options[rng.randi_range(0, slot_options.size() - 1)]["id"])
		return
	var options: Array[Dictionary] = _unit_options(unit, want_gender)
	var slot_weights: Dictionary = CharacterOdds.OPEN_SLOT_WEIGHTS.get(unit, {})
	if not slot_weights.is_empty():
		var open_slots: Dictionary = {}
		for slot: String in CharacterOdds.unit_slots(unit):
			if not CharacterParts.parts(slot, want_gender).is_empty():
				open_slots[slot] = float(slot_weights.get(slot, 0.0))
		if open_slots.is_empty():
			return
		options = CharacterParts.parts(ResolvedPool.weighted_pick(rng, open_slots), want_gender)
	if options.is_empty():
		return
	var id: String = String(options[rng.randi_range(0, options.size() - 1)]["id"])
	picked[String(CharacterParts.part(id).get("slot", ""))] = id


static func _unit_options(unit: String, want_gender: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot: String in CharacterOdds.unit_slots(unit):
		out.append_array(CharacterParts.parts(slot, want_gender))
	return out


#Pool keys (families, or raw ids read as their family) resolved to the member fitting the body: {id: weight}.
static func _fitting_weights(slot: String, weights: Dictionary, want_gender: String) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in weights:
		var text: String = String(key)
		if text == CharacterOdds.NONE_ID:
			continue
		var fam: String = CharacterParts.family(text) if not CharacterParts.part(text).is_empty() else text
		var id: String = CharacterParts.family_member(slot, fam, want_gender)
		if not id.is_empty():
			out[id] = weights[key]
	return out


#A random member of the picked id's family for the body gender; draws only when the family has several.
static func _any_member(rng: RandomNumberGenerator, id: String, want_gender: String) -> String:
	var members: Array[String] = CharacterParts.family_members(String(CharacterParts.part(id).get("slot", "")),
		CharacterParts.family(id), want_gender)
	return members[rng.randi_range(0, members.size() - 1)] if members.size() > 1 else id


#Weighted among the pool families that have a member in options. When none fits the body the slot stays empty ("");
#only the body falls back to a uniform draw over options.
static func _pick_part(rng: RandomNumberGenerator, slot: String, options: Array[Dictionary], weights: Dictionary,
		want_gender: String) -> String:
	if not weights.is_empty():
		var id_pick: String = ResolvedPool.weighted_pick(rng, _fitting_weights(slot, weights, want_gender))
		if not id_pick.is_empty():
			return _any_member(rng, id_pick, want_gender)
		if slot != "body":
			return ""
	return String(options[rng.randi_range(0, options.size() - 1)]["id"])


#Weighted among the pool rows inside the palette, from table (an equipment table) first, then the group; uniform
#when the pool has none, except eye whites, which stay row 0 (plain white) unless the pool sets them. A
#uniform draw for an equipment table redraws while near a color in avoid.
static func _pick_row(rng: RandomNumberGenerator, group: String, count: int, pool: ResolvedPool,
		table: String = "", avoid: PackedColorArray = PackedColorArray()) -> int:
	for key: String in [table, group]:
		if key.is_empty() or pool == null or not pool.colors.has(key):
			continue
		var rows: Dictionary = {}
		var weights: Dictionary = pool.colors[key]
		for row: Variant in weights:
			if int(row) >= 0 and int(row) < count:
				rows[int(row)] = weights[row]
		var row_pick: String = ResolvedPool.weighted_pick(rng, rows)
		if not row_pick.is_empty():
			return int(row_pick)
	if group == CharacterParts.EYE_WHITE_GROUP:
		return 0
	var drawn: int = rng.randi_range(0, count - 1)
	if table.is_empty():
		return drawn
	for _i: int in range(ROW_REDRAWS):
		if not _near_any(CharacterParts.row_color(group, drawn), avoid):
			return drawn
		drawn = rng.randi_range(0, count - 1)
	return drawn


static func rows_near(a: Color, b: Color) -> bool:
	return absi(a.r8 - b.r8) + absi(a.g8 - b.g8) + absi(a.b8 - b.b8) <= NEAR_ROW


static func _near_any(c: Color, avoid: PackedColorArray) -> bool:
	for a: Color in avoid:
		if rows_near(c, a):
			return true
	return false


static func _pick_gender(rng: RandomNumberGenerator, adult: bool) -> String:
	var genders: Array = CharacterOdds.BODY_WEIGHTS.keys()
	var weights := PackedFloat32Array()
	for g: String in genders:
		weights.append(0.0 if adult and g == CharacterOdds.KID_BODY else float(CharacterOdds.BODY_WEIGHTS[g]))
	return String(genders[rng.rand_weighted(weights)])


#Every mask region of the part gets an entry; a null rng leaves the unshared rows at -1 for from_dict to fill.
#Common regions come most pixels first, so the Nth common region draws from equipment table N; shared holds the
#rolled shared rows, whose skin and hair colors a random equipment row avoids.
static func _element(slot: String, id: String, rng: RandomNumberGenerator, pool: ResolvedPool = null,
		shared: Dictionary = {}) -> AppearanceElement:
	var el := AppearanceElement.new()
	el.slot = slot
	el.part_id = id
	var avoid := PackedColorArray()
	for g: String in AVOID_GROUPS:
		if shared.has(g):
			avoid.append(CharacterParts.row_color(g, int(shared[g])))
	var rank: int = 0
	for region: Dictionary in CharacterParts.part(id).get("regions", []):
		var group: String = String(region.get("group", CharacterParts.DEFAULT_GROUP))
		var table: String = ""
		if group == CharacterParts.DEFAULT_GROUP:
			table = CharacterParts.equip_group(rank)
			rank += 1
		var row: int = -1
		if rng != null and not (group in CharacterOdds.SHARED_GROUPS):
			var count: int = CharacterParts.palette_rows(group)
			if count > 0:
				row = _pick_row(rng, group, count, pool, table, avoid)
		el.colors[region_key(region.get("key", []))] = {"group": group, "row": row}
	return el


static func _in_layer_order(by_slot: Dictionary) -> Array[AppearanceElement]:
	var out: Array[AppearanceElement] = []
	for slot: String in CharacterBaker.LAYER_ORDER:
		if by_slot.has(slot):
			out.append(by_slot[slot])
	for slot: String in by_slot:
		if not (slot in CharacterBaker.LAYER_ORDER):
			out.append(by_slot[slot])
	return out


func element(slot: String) -> AppearanceElement:
	for el: AppearanceElement in elements:
		if el != null and el.slot == slot:
			return el
	return null


func part_id(slot: String) -> String:
	var el: AppearanceElement = element(slot)
	return el.part_id if el != null else ""


func slots() -> Array[String]:
	var out: Array[String] = []
	for el: AppearanceElement in elements:
		if el != null:
			out.append(el.slot)
	return out


func is_empty() -> bool:
	return slots().is_empty()


#The {"group", "row"} entry coloring one mask region of a part; empty when the region is not rolled.
func region_row(part: String, rgb: Variant) -> Dictionary:
	var key_text: String = String(rgb) if rgb is String else region_key(rgb)
	for el: AppearanceElement in elements:
		if el != null and el.part_id == part:
			return el.row_for(key_text, shared_colors)
	return {}


#Seed plus content hash, so an appearance edited after its roll bakes a fresh texture.
func cache_key() -> String:
	return "%d|%d" % [rng_seed, JSON.stringify(to_dict(), "", true).hash()]


static func region_key(rgb: Variant) -> String:
	if not (rgb is Array) or rgb.size() < 3:
		return ""
	return "%d,%d,%d" % [int(rgb[0]), int(rgb[1]), int(rgb[2])]


#{"seed", "gender", "parts": {slot: id}, "colors": {group: {group, row}, "<part id>|r,g,b": {group, row}}}
func to_dict() -> Dictionary:
	var parts: Dictionary = {}
	var colors: Dictionary = {}
	for group: Variant in shared_colors:
		colors[String(group)] = {"group": String(group), "row": int(shared_colors[group])}
	for el: AppearanceElement in elements:
		if el == null:
			continue
		parts[el.slot] = el.part_id
		for key_text: Variant in el.colors:
			var entry: Dictionary = el.colors[key_text]
			var row: int = int(entry.get("row", -1))
			if row >= 0:
				var group: String = String(entry.get("group", CharacterParts.DEFAULT_GROUP))
				colors["%s|%s" % [el.part_id, key_text]] = {"group": group, "row": row}
	return {"seed": rng_seed, "gender": gender, "parts": parts, "colors": colors}


static func from_dict(data: Dictionary) -> CharacterAppearance:
	var app := CharacterAppearance.new()
	app.rng_seed = int(data.get("seed", 0))
	app.gender = String(data.get("gender", "M"))
	var rolled: Dictionary = data.get("colors", {})
	for group: String in CharacterOdds.SHARED_GROUPS:
		if rolled.has(group):
			app.shared_colors[group] = int((rolled[group] as Dictionary).get("row", 0))
	var by_slot: Dictionary = {}
	var slots_in: Dictionary = data.get("parts", {})
	for slot: Variant in slots_in:
		var el: AppearanceElement = _element(String(slot), String(slots_in[slot]), null)
		var prefix: String = el.part_id + "|"
		for color_key: Variant in rolled:
			if String(color_key).begins_with(prefix):
				var entry: Dictionary = rolled[color_key]
				var group: String = String(entry.get("group", CharacterParts.DEFAULT_GROUP))
				el.colors[String(color_key).substr(prefix.length())] = {"group": group, "row": int(entry.get("row", 0))}
		by_slot[el.slot] = el
	app.elements = _in_layer_order(by_slot)
	return app
