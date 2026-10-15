class_name AppearancePoolTests

#Appearance pools: the profile resource, the layer and hybrid rules, the weighted roll, tradition gear and the
#Appearance Pools editor. Run with the appearance-pool-tests harness flag.

const SAVE_PATH: String = "user://appearance_pool_test.tres"
const EDITOR_SCENE: String = "res://Scenes/Tools/AppearancePools.tscn"
const HAIR: String = "hair_front"
const FILL_SLOT: String = "hat"
const CLOTHING: String = "clothing1"
const COMMON: String = "common"
const EARS: String = "ears"
const BEAST_EARS: String = "beast_ears"
const EARS_UNIT: String = "ears|beast_ears"
const CLOAK: String = "cloak1"
const CLOAK_PARTNER: String = "cloak2"
const GROUP_UNIT: String = "glasses|mask"
const ACCESSORY: String = "accessory"
const HEADBAND: String = "headband"
const OVERRIDE_ROLLS: int = 60
const NONE_SEEDS: int = 100
const NONE_LOW: float = 0.3
const NONE_HIGH: float = 0.7
const STRICT_SEEDS: int = 100
const THUMB_STEP: int = 4
const COLOR_ROW: int = 1
const PICK_ROLLS: int = 200
const ODDS_ROLLS: int = 100
const EMPTY_SEEDS: int = 20
const COLOR_SEEDS: int = 20
const KID_SEEDS: int = 20
const AGE_ROLLS: int = 50
const GEN_MERCS: int = 10
const GEAR_MERCS: int = 20
const ADULT_GENDERS: Array[String] = ["F", "M"]
const ALL_BODIES: Array[String] = ["F", "M", "K"]
const UNKNOWN_WEAPON: String = "No Such Weapon"
const WANT_LISTS: Array[int] = [11, 41, 10]
#One more tick than fits at WeightSlider.DEFAULT in ShareBalance.TOTAL, so the last tick forces a rebalance.
const BALANCE_TICKS: int = 11
const SLIDER_MID: float = 0.5
const BALANCE_GROUP: String = "skin"
const BALANCE_CATEGORY: String = "weapon"
#Profile names no TSV row uses, so a saved profile can never shadow them.
const ANC: String = "Test Ancestry"
const BLOOD: String = "Test Bloodline"
const REC: String = "Test Recessive"
const TRAD: String = "Test Tradition"


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	AppearanceProfiles.reset()
	_case_round_trip(res)
	_case_empty(res)
	_case_override(res)
	_case_hybrid(res)
	_case_tradition(res)
	_case_kid(res)
	_case_null_pool(res)
	_case_weights(res)
	_case_color(res)
	_case_equip_colors(res)
	_case_equip_tradition(res)
	_case_beard_female(res)
	_case_body_age(res)
	_case_odds(res)
	_case_generator(res)
	_case_gear(res)
	_case_strict(res)
	_case_slider(res)
	_case_thumbnail(res)
	await _case_editor(res, host)
	await _case_preview(res, host)
	_case_fold_counts(res)
	_case_fold_tick(res)
	_case_custom_swatch(res)
	_case_equip_custom(res, host)
	_case_eye_white_page(res)
	_case_highlight(res)
	AppearanceProfiles.reset()
	return TestFixtures.summarize(res, "APPEARANCE POOL")


static func _profile(kind: String, profile_name: String, part_weights: Dictionary = {},
		gear_weights: Dictionary = {}) -> AppearanceProfile:
	var p := AppearanceProfile.new()
	p.kind = kind
	p.profile_name = profile_name
	p.part_weights = part_weights
	p.gear_weights = gear_weights
	AppearanceProfiles.set_override(kind, profile_name, p)
	return p


static func _pool_is_empty(pool: ResolvedPool) -> bool:
	return pool.bodies.is_empty() and pool.slot_odds.is_empty() and pool.parts.is_empty() \
		and pool.colors.is_empty() and pool.gear.is_empty()


#[heavy ids, light ids]: the first two parts of a slot for each adult body, so either body has one of each.
static func _adult_pairs(slot: String) -> Array:
	var heavy: Array[String] = []
	var light: Array[String] = []
	for g: String in ADULT_GENDERS:
		var options: Array[Dictionary] = CharacterParts.parts(slot, g)
		if options.size() < 2:
			return [[] as Array[String], [] as Array[String]]
		heavy.append(String(options[0]["id"]))
		light.append(String(options[1]["id"]))
	return [heavy, light]


static func _pair_weights(heavy: Array[String], light: Array[String], heavy_w: float, light_w: float) -> Dictionary:
	var out: Dictionary = {}
	for id: String in heavy:
		out[id] = heavy_w
	for id: String in light:
		out[id] = light_w
	return out


static func _case_round_trip(res: Dictionary) -> void:
	var p := AppearanceProfile.new()
	p.kind = "bloodline"
	p.profile_name = BLOOD
	p.body_weights = {"body_a": 2.0}
	p.slot_odds = {HAIR: 0.25}
	p.part_weights = {HAIR: {"hair_a": 1.5, "hair_b": 3.0}}
	p.color_weights = {"skin": {2: 1.0, 5: 0.5}}
	p.gear_weights = {"weapon": {"Dagger": 1.0}, "armor": {"Leather": 2.0}}
	var err: Error = ResourceSaver.save(p, SAVE_PATH)
	var loaded: AppearanceProfile = null
	if err == OK:
		loaded = ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as AppearanceProfile
	var same: bool = loaded != null and loaded.kind == p.kind and loaded.profile_name == p.profile_name \
		and loaded.body_weights == p.body_weights and loaded.slot_odds == p.slot_odds \
		and loaded.part_weights == p.part_weights and loaded.color_weights == p.color_weights \
		and loaded.gear_weights == p.gear_weights
	TestFixtures.check(res, "a profile keeps its kind, name and five dicts through ResourceSaver", same,
		"err %d, loaded %s" % [err, loaded != null])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


static func _case_empty(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	var pool: ResolvedPool = AppearanceRules.resolve_names(ANC, BLOOD, TRAD, REC, BLOOD)
	TestFixtures.check(res, "names with no profiles resolve to an empty adult pool",
		_pool_is_empty(pool) and not pool.force_kid, "force_kid %s, parts %s" % [pool.force_kid, pool.parts])


static func _case_override(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	_profile("ancestry", ANC, {HAIR: {"hair_a": 1.0}, FILL_SLOT: {"hat_a": 1.0}})
	_profile("bloodline", BLOOD, {HAIR: {"hair_b": 2.0}})
	var pool: ResolvedPool = AppearanceRules.resolve_names(ANC, BLOOD, "")
	TestFixtures.check(res, "a bloodline that sets hair_front replaces the ancestry pool; the unset hat keeps it",
		pool.parts.get(HAIR) == {"hair_b": 2.0} and pool.parts.get(FILL_SLOT) == {"hat_a": 1.0}, str(pool.parts))
	AppearanceProfiles.reset()
	_case_override_unit(res)


#A bloodline None on accessory replaces the ancestry's headband too: the group accessory|headband is one roll unit.
static func _case_override_unit(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	var headband: String = ""
	for g: String in ALL_BODIES:
		var options: Array[Dictionary] = CharacterParts.parts(HEADBAND, g)
		if not options.is_empty():
			headband = String(options[0]["id"])
			break
	_profile("ancestry", ANC, {HEADBAND: {headband: 1.0}})
	_profile("bloodline", BLOOD, {ACCESSORY: {CharacterOdds.NONE_ID: 1.0}})
	var pool: ResolvedPool = AppearanceRules.resolve_names(ANC, BLOOD, "")
	TestFixtures.check(res, "a bloodline None on accessory drops the ancestry headband from the accessory|headband unit",
		not headband.is_empty() and not pool.parts.has(HEADBAND)
		and pool.parts.get(ACCESSORY) == {CharacterOdds.NONE_ID: 1.0}, "%s %s" % [headband, pool.parts])
	var filled: Array[String] = []
	for seed_i: int in range(1, OVERRIDE_ROLLS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, true, pool)
		if not app.part_id(ACCESSORY).is_empty() or not app.part_id(HEADBAND).is_empty():
			filled.append(str(seed_i))
	TestFixtures.check(res, "that pool never rolls an accessory or a headband", filled.is_empty(),
		TestFixtures.detail(filled, OVERRIDE_ROLLS, "seeds"))
	_profile("bloodline", BLOOD, {HAIR: {"hair_b": 1.0}})
	pool = AppearanceRules.resolve_names(ANC, BLOOD, "")
	TestFixtures.check(res, "a bloodline that sets nothing in accessory|headband keeps the ancestry headband",
		not headband.is_empty() and (pool.parts.get(HEADBAND, {}) as Dictionary).size() == 1, str(pool.parts))
	AppearanceProfiles.reset()


static func _case_hybrid(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	_profile("ancestry", ANC, {HAIR: {"x": 1.0, "y": 1.0}})
	_profile("ancestry", REC, {HAIR: {"y": 1.0, "z": 2.0}, FILL_SLOT: {"h": 1.0}})
	var pool: ResolvedPool = AppearanceRules.resolve_names(ANC, "", "", REC)
	TestFixtures.check(res, "a hybrid mixes 2 x primary + 1 x recessive per key, a missing key counting 0",
		pool.parts.get(HAIR) == {"x": 2.0, "y": 3.0, "z": 2.0} and pool.parts.get(FILL_SLOT) == {"h": 1.0},
		str(pool.parts))
	AppearanceProfiles.reset()


static func _case_tradition(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	_profile("ancestry", ANC, {CLOTHING: {"a_cloth": 1.0}, HAIR: {"a_hair": 1.0}})
	_profile("tradition", TRAD, {CLOTHING: {"t_cloth": 1.0}, HAIR: {"t_hair": 1.0}}, {"weapon": {"Dagger": 1.0}})
	var pool: ResolvedPool = AppearanceRules.resolve_names(ANC, "", TRAD)
	TestFixtures.check(res, "a tradition overrides clothing1 and gear and its hair_front entry is ignored",
		pool.parts.get(CLOTHING) == {"t_cloth": 1.0} and pool.parts.get(HAIR) == {"a_hair": 1.0}
		and pool.gear.get("weapon") == {"Dagger": 1.0}, "%s, gear %s" % [pool.parts, pool.gear])
	AppearanceProfiles.reset()


static func _case_kid(res: Dictionary) -> void:
	var wrong: Array[String] = []
	for size: int in range(4):
		var pool: ResolvedPool = AppearanceRules.resolve_names(ANC, "", "", "", "", size)
		if pool.force_kid != (size <= 1):
			wrong.append("size %d" % size)
	TestFixtures.check(res, "Size 0 and 1 force the kid body; Size 2 and 3 do not", wrong.is_empty(),
		TestFixtures.detail(wrong, 4, "sizes"))
	var kid: ResolvedPool = AppearanceRules.resolve_names(ANC, "", "", "", "", 0)
	var bad: Array[String] = []
	for seed_i: int in range(1, KID_SEEDS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, true, kid)
		var body: String = String(CharacterParts.part(app.part_id("body")).get("gender", ""))
		if app.gender != CharacterOdds.KID_BODY or body != CharacterOdds.KID_BODY:
			bad.append("seed %d %s/%s" % [seed_i, app.gender, body])
	TestFixtures.check(res, "a forced kid rolls gender K with a K body", bad.is_empty(),
		TestFixtures.detail(bad, KID_SEEDS, "seeds"))


static func _case_null_pool(res: Dictionary) -> void:
	CharacterTests._case_log(res)
	var empty := ResolvedPool.new()
	var bad: Array[String] = []
	for seed_i: int in range(1, EMPTY_SEEDS + 1):
		for adult: bool in [false, true]:
			var with_pool: Dictionary = CharacterAppearance.roll(seed_i, adult, empty).to_dict()
			if with_pool != CharacterAppearance.roll(seed_i, adult).to_dict():
				bad.append("seed %d adult %s" % [seed_i, adult])
	TestFixtures.check(res, "an all-empty pool rolls exactly as no pool", bad.is_empty(),
		TestFixtures.detail(bad, EMPTY_SEEDS * 2, "rolls"))


static func _case_weights(res: Dictionary) -> void:
	var pairs: Array = _adult_pairs(HAIR)
	var heavy: Array[String] = pairs[0]
	var light: Array[String] = pairs[1]
	if heavy.is_empty():
		TestFixtures.check(res, "each adult body has two hair_front parts for the weight cases", false, HAIR)
		return
	var pool := ResolvedPool.new()
	pool.parts = {HAIR: _pair_weights(heavy, light, 1.0, 0.0)}
	var fills: int = 0
	var bad: Array[String] = []
	for seed_i: int in range(1, PICK_ROLLS + 1):
		var got: String = CharacterAppearance.roll(seed_i, true, pool).part_id(HAIR)
		if got.is_empty():
			continue
		fills += 1
		if not (got in heavy):
			bad.append("seed %d %s" % [seed_i, got])
	TestFixtures.check(res, "a weight-0 part is never picked and the weighted one always is",
		fills > 0 and bad.is_empty(), "%d fills, %s" % [fills, TestFixtures.detail(bad, fills, "fills")])
	pool.parts = {HAIR: _pair_weights(heavy, light, 3.0, 1.0)}
	var first: int = 0
	var second: int = 0
	for seed_i: int in range(1, PICK_ROLLS + 1):
		var got: String = CharacterAppearance.roll(seed_i, true, pool).part_id(HAIR)
		if got in heavy:
			first += 1
		elif got in light:
			second += 1
	TestFixtures.check(res, "weights 3 and 1 both appear and the heavier one more often",
		second > 0 and first > second, "%d heavy, %d light" % [first, second])


static func _case_color(res: Dictionary) -> void:
	if CharacterParts.palette_rows(COMMON) <= COLOR_ROW:
		TestFixtures.check(res, "the common palette has a row %d" % COLOR_ROW, false,
			"%d rows" % CharacterParts.palette_rows(COMMON))
		return
	var pool := ResolvedPool.new()
	pool.colors = {COMMON: {COLOR_ROW: 1.0}}
	var regions: int = 0
	var bad: Array[String] = []
	for seed_i: int in range(1, COLOR_SEEDS + 1):
		for el: AppearanceElement in CharacterAppearance.roll(seed_i, true, pool).elements:
			for key: Variant in el.colors:
				var entry: Dictionary = el.colors[key]
				if String(entry.get("group", "")) != COMMON:
					continue
				regions += 1
				if int(entry.get("row", -1)) != COLOR_ROW:
					bad.append("seed %d %s row %d" % [seed_i, el.part_id, int(entry.get("row", -1))])
	TestFixtures.check(res, "a common color pool of one row colors every common region with it",
		regions > 0 and bad.is_empty(), "%d regions, %s" % [regions, TestFixtures.detail(bad, regions, "regions")])


static func _case_odds(res: Dictionary) -> void:
	var pool := ResolvedPool.new()
	pool.slot_odds = {FILL_SLOT: 0.0}
	var filled: Array[String] = []
	for seed_i: int in range(1, ODDS_ROLLS + 1):
		if not CharacterAppearance.roll(seed_i, true, pool).part_id(FILL_SLOT).is_empty():
			filled.append(str(seed_i))
	TestFixtures.check(res, "fill odds 0 never fill the hat slot", filled.is_empty(),
		TestFixtures.detail(filled, ODDS_ROLLS, "seeds"))
	pool.slot_odds = {FILL_SLOT: 1.0}
	var empty: Array[String] = []
	var counted: int = 0
	for seed_i: int in range(1, ODDS_ROLLS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, true, pool)
		if CharacterParts.parts(FILL_SLOT, app.gender).is_empty():
			continue
		counted += 1
		if app.part_id(FILL_SLOT).is_empty():
			empty.append(str(seed_i))
	TestFixtures.check(res, "fill odds 1 always fill the hat slot", counted > 0 and empty.is_empty(),
		TestFixtures.detail(empty, counted, "seeds"))


#Every ancestry gets a hair_front pool of one part per body gender, always filled; saved bloodlines are blanked.
static func _case_generator(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	TestFixtures.reset_campaign()
	var allowed: Dictionary = {}
	for g: String in ALL_BODIES:
		var options: Array[Dictionary] = CharacterParts.parts(HAIR, g)
		if not options.is_empty():
			allowed[String(options[options.size() - 1]["id"])] = 1.0
	for ancestry_name: Variant in DataManager.ancestries:
		var p: AppearanceProfile = _profile("ancestry", String(ancestry_name), {HAIR: allowed.duplicate()})
		p.slot_odds = {HAIR: 1.0}
	for bloodline_name: Variant in DataManager.bloodlines:
		_profile("bloodline", String(bloodline_name))
	var bad: Array[String] = []
	for i: int in range(GEN_MERCS):
		var merc: MercenaryData = MercGenerator.generate(i)
		var app: CharacterAppearance = merc.appearance if merc != null else null
		if app == null:
			bad.append("merc %d has no appearance" % i)
			continue
		var got: String = app.part_id(HAIR)
		var can_fill: bool = not CharacterParts.parts(HAIR, app.gender).is_empty()
		var in_pool: bool = allowed.keys().any(
			func(id: Variant) -> bool: return CharacterParts.family(String(id)) == CharacterParts.family(got))
		if (got.is_empty() and can_fill) or (not got.is_empty() and not in_pool):
			bad.append("merc %d %s %s '%s'" % [i, merc.ancestry.ancestry_name if merc.ancestry != null else "?",
				app.gender, got])
	TestFixtures.check(res, "generated mercs take hair_front only from their ancestry profile pool families",
		not allowed.is_empty() and bad.is_empty(),
		"%s, %s" % [allowed.keys(), TestFixtures.detail(bad, GEN_MERCS, "mercs")])
	TestFixtures.reset_campaign()
	AppearanceProfiles.reset()


static func _held_weapons(merc: MercenaryData) -> Array[String]:
	var out: Array[String] = []
	if merc == null:
		return out
	for w: WeaponData in [merc.equipped_weapon, merc.offhand_weapon]:
		if w != null:
			out.append(w.item_name)
	for entry: Dictionary in merc.inventory:
		if entry.get("type") == "weapon" and entry.get("data") is WeaponData:
			out.append((entry["data"] as WeaponData).item_name)
	return out


static func _case_gear(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	TestFixtures.reset_campaign()
	var trads: Array = DataManager.traditions.keys()
	var melee: Array = StartingGear._starting_melee_pool()
	if trads.is_empty() or melee.is_empty():
		TestFixtures.check(res, "traditions and starting melee weapons are loaded", false,
			"%d traditions, %d melee" % [trads.size(), melee.size()])
		return
	var trad: String = String(trads[0])
	var weapon: String = (melee[0] as WeaponData).item_name
	var held_trad: String = MercGenerator.forced_tradition
	MercGenerator.forced_tradition = trad
	_profile("tradition", trad, {}, {"weapon": {weapon: 1.0}})
	var missing: Array[String] = []
	var able: int = 0
	for i: int in range(GEAR_MERCS):
		var merc: MercenaryData = MercGenerator.generate(i)
		if merc == null or int(merc.stats.get("weight_limit", 0)) - 1 < (melee[0] as WeaponData).weight:
			continue
		able += 1
		var held: WeaponData = merc.equipped_weapon
		if held == null or held.item_name != weapon:
			missing.append("merc %d %s" % [i, _held_weapons(merc)])
	TestFixtures.check(res, "a tradition weighting one melee weapon puts it in the hand of every merc able to carry it",
		able > 0 and missing.is_empty(), "%s, %d able: %s" % [weapon, able, TestFixtures.detail(missing, able, "mercs")])
	_case_gear_budget(res, trad)
	_profile("tradition", trad, {}, {"weapon": {UNKNOWN_WEAPON: 1.0}})
	var unarmed: Array[String] = []
	var seen: Dictionary = {}
	for i: int in range(GEAR_MERCS):
		var held: Array[String] = _held_weapons(MercGenerator.generate(i))
		if held.is_empty():
			unarmed.append("merc %d" % i)
		for item: String in held:
			seen[item] = true
	TestFixtures.check(res, "an unknown weapon name falls back to the unfiltered pool",
		unarmed.is_empty() and seen.size() > 1, "%d names seen, %s" % [seen.size(),
		TestFixtures.detail(unarmed, GEAR_MERCS, "mercs")])
	MercGenerator.forced_tradition = held_trad
	TestFixtures.reset_campaign()
	AppearanceProfiles.reset()


#A merc with room for the lightest armor and melee weapon only still wears armor when its tradition weights heavier armor.
static func _case_gear_budget(res: Dictionary, trad: String) -> void:
	var merc: MercenaryData = MercGenerator.generate(0)
	var armor: Array = StartingGear._starting_armor_pool(merc) if merc != null else []
	var light: int = StartingGear._lightest_weight(armor)
	var heavy: ArmorData = null
	for a: ArmorData in armor:
		if heavy == null or a.weight > heavy.weight:
			heavy = a
	if heavy == null or heavy.weight <= light:
		TestFixtures.check(res, "the starting armor pool holds two armor weights", false, "%d suits" % armor.size())
		return
	_profile("tradition", trad, {}, {"armor": {heavy.item_name: 1.0}})
	StartingGear.clear_gear(merc, [] as Array[String])
	merc.inventory = []
	merc.stats["weight_limit"] = 1 + light + StartingGear._lightest_weight(StartingGear._starting_melee_pool())
	StartingGear.step_gear(merc)
	var worn: ArmorData = merc.equipped_armor
	TestFixtures.check(res, "armor weights too heavy for the budget fall back to a lighter suit, never to no armor",
		worn != null and worn.weight <= light, "weighted %s %d, worn %s, limit %d" % [heavy.item_name, heavy.weight,
		worn.item_name if worn != null else "none", int(merc.stats["weight_limit"])])


static func _case_editor(res: Dictionary, host: Node) -> void:
	AppearanceProfiles.reset()
	var scene: PackedScene = load(EDITOR_SCENE) as PackedScene
	var pools: AppearancePools = scene.instantiate() as AppearancePools if scene != null else null
	TestFixtures.check(res, "AppearancePools.tscn roots an AppearancePools control", pools != null, EDITOR_SCENE)
	if pools == null:
		return
	pools.hosted = true
	host.add_child(pools)
	await TestFixtures.frames(host, 1)
	var counts: Array[int] = [pools.names("ancestry").size(), pools.names("bloodline").size(),
		pools.names("tradition").size()]
	TestFixtures.check(res, "the editor lists 11 ancestries, 41 bloodlines and 10 traditions", counts == WANT_LISTS,
		str(counts))
	TestFixtures.check(res, "the gear tab is hidden for an ancestry profile",
		pools.kind == "ancestry" and pools.is_page_hidden("Gear"), "kind %s" % pools.kind)
	pools.show_page(CLOTHING)
	var page: PoolPartPage = pools.page(CLOTHING) as PoolPartPage
	var want: int = CharacterParts.families(CLOTHING).filter(
		func(entry: Dictionary) -> bool: return "F" in (entry["genders"] as Array[String])).size()
	var shown: int = -1
	if page != null:
		page.set_gender_filter("F")
		shown = page.visible_cells().size()
	TestFixtures.check(res, "the clothing1 tab with the F filter shows one cell per family with an F member", want > 0 and shown == want,
		"%d cells, %d parts" % [shown, want])
	var was_dirty: bool = pools.dirty
	if shown > 0:
		page.visible_cells()[0].set_ticked(true)
	TestFixtures.check(res, "ticking a cell writes the slot pool and marks the profile dirty",
		not was_dirty and pools.dirty and pools.profile != null and pools.profile.sets_slot(CLOTHING),
		"dirty %s to %s" % [was_dirty, pools.dirty])
	_case_tabs(res, pools)
	_case_families(res, pools)
	_case_none(res, pools)
	_case_cloak(res, pools)
	_case_sort(res, pools)
	_case_none_control(res, pools)
	_case_layout(res, pools)
	_case_balance(res, pools)
	_case_beard_tab(res, pools)
	_case_body_age_tab(res, pools)
	_case_equip_sections(res, pools)
	_case_bloodline_column(res, pools)
	host.remove_child(pools)
	pools.free()
	AppearanceProfiles.reset()


static func _case_tabs(res: Dictionary, pools: AppearancePools) -> void:
	var first: PoolPage = pools.page(AppearancePools.TAB_UNITS[0])
	var tabs: TabContainer = first.get_parent() as TabContainer if first != null else null
	var got: Array[String] = []
	var want: Array[String] = []
	for i: int in range(AppearancePools.TAB_UNITS.size()):
		var unit: String = AppearancePools.TAB_UNITS[i]
		want.append(String(AppearancePools.TAB_TITLES.get(unit, unit.capitalize())))
		if tabs != null:
			got.append(tabs.get_tab_title(i))
	TestFixtures.check(res, "the part tabs run in TAB_UNITS order with the folded titles", got == want, str(got))
	var group: PoolPartPage = pools.page(GROUP_UNIT) as PoolPartPage
	TestFixtures.check(res, "page(\"glasses|mask\") is one page over both slots",
		group != null and group.slots == CharacterOdds.unit_slots(GROUP_UNIT), GROUP_UNIT)


#Clears the pools of slots and shows the page of the first one with every cell visible.
static func _clear_page(pools: AppearancePools, slots: Array[String]) -> PoolPartPage:
	for s: String in slots:
		pools.profile.part_weights.erase(s)
	pools.show_page(slots[0])
	var page: PoolPartPage = pools.page(slots[0]) as PoolPartPage
	if page != null:
		page.bind(pools.profile)
		page.set_gender_filter(PoolPartPage.ALL)
	return page


static func _adult_cell(page: PoolPartPage, slot: String) -> PartCell:
	for cell: PartCell in page.visible_cells():
		if cell.slot != slot:
			continue
		var genders: PackedStringArray = cell.gender.split(PoolPartPage.GENDER_JOIN)
		if genders.has("U") or (genders.has("F") and genders.has("M")):
			return cell
	return null


static func _case_families(res: Dictionary, pools: AppearancePools) -> void:
	var page: PoolPartPage = _unit_page(pools, EARS_UNIT)
	var fams: Array[Dictionary] = CharacterParts.families(EARS)
	var beast_fams: Array[Dictionary] = CharacterParts.families(BEAST_EARS)
	var shown: int = page.visible_cells().size() if page != null else -1
	TestFixtures.check(res, "the ears page has one cell per ears and beast_ears family",
		shown == fams.size() + beast_fams.size() and shown > 0,
		"%d cells, %d + %d families" % [shown, fams.size(), beast_fams.size()])
	if page == null or shown <= 0:
		return
	var by_slot: Dictionary = {}
	var nones: int = 0
	for c: PartCell in page.visible_cells():
		by_slot[c.slot] = int(by_slot.get(c.slot, 0)) + 1
		if c.is_none():
			nones += 1
	var none: PartCell = page.none_cell()
	TestFixtures.check(res, "the ears page lists both slots' families and one None cell under ears",
		int(by_slot.get(EARS, 0)) == fams.size() and int(by_slot.get(BEAST_EARS, 0)) == beast_fams.size()
		and none != null and none.slot == EARS and nones == 0, "%s, none %s" % [by_slot, none != null])
	var cell: PartCell = _adult_cell(page, EARS)
	if cell == null:
		cell = page.visible_cells()[0]
	cell.set_ticked(true)
	var weights: Dictionary = pools.profile.part_weights.get(EARS, {}) as Dictionary
	TestFixtures.check(res, "ticking an ears cell writes its family key",
		weights.has(cell.part_id) and CharacterParts.family(cell.part_id) == cell.part_id, str(weights))
	cell.set_ticked(false)
	var kid_family: String = ""
	for entry: Dictionary in fams:
		if "K" in (entry["genders"] as Array[String]):
			kid_family = String(entry["family"])
			break
	page.set_gender_filter("K")
	var found: bool = page.visible_cells().any(func(c: PartCell) -> bool: return c.part_id == kid_family)
	TestFixtures.check(res, "the K gender filter shows a family with a K member", not kid_family.is_empty() and found,
		kid_family)


static func _ears_share(weights: Dictionary) -> float:
	var pool := ResolvedPool.new()
	pool.parts = {EARS: weights.duplicate()}
	var filled: int = 0
	for seed_i: int in range(1, NONE_SEEDS + 1):
		if not CharacterAppearance.roll(seed_i, true, pool).part_id(EARS).is_empty():
			filled += 1
	return float(filled) / NONE_SEEDS


static func _case_none(res: Dictionary, pools: AppearancePools) -> void:
	var page: PoolPartPage = _unit_page(pools, EARS_UNIT)
	var none: PartCell = page.none_cell() if page != null else null
	var cell: PartCell = _adult_cell(page, EARS) if page != null else null
	if none == null or cell == null:
		TestFixtures.check(res, "the ears page has a None cell and an adult family", false, "none %s" % [none != null])
		return
	var locked: bool = none.is_disabled()
	cell.set_ticked(true)
	TestFixtures.check(res, "the None cell is enabled before and after a part is ticked",
		not locked and not none.is_disabled(), "before %s, after %s" % [locked, none.is_disabled()])
	var all_share: float = _ears_share(pools.profile.part_weights.get(EARS, {}) as Dictionary)
	TestFixtures.check(res, "a ticked ears family with no None fills ears every time", is_equal_approx(all_share, 1.0),
		"%d%%" % roundi(all_share * 100.0))
	none.set_ticked(true)
	var weights: Dictionary = pools.profile.part_weights.get(EARS, {}) as Dictionary
	var half_share: float = _ears_share(weights)
	TestFixtures.check(res, "None beside one part at the same weight fills ears 30% to 70% of the time",
		float(weights.get(CharacterOdds.NONE_ID, 0.0)) == float(weights.get(cell.part_id, -1.0))
		and half_share >= NONE_LOW and half_share <= NONE_HIGH,
		"%d%%, %s" % [roundi(half_share * 100.0), weights])
	cell.set_ticked(false)
	var left: Array = (pools.profile.part_weights.get(EARS, {}) as Dictionary).keys()
	TestFixtures.check(res, "unticking the last part keeps None ticked",
		none.is_ticked() and left == [CharacterOdds.NONE_ID], str(left))
	none.set_ticked(false)


static func _case_cloak(res: Dictionary, pools: AppearancePools) -> void:
	var page: PoolPartPage = _clear_page(pools, [CLOAK, CLOAK_PARTNER] as Array[String])
	var cell: PartCell = null
	if page != null:
		for c: PartCell in page.visible_cells():
			if not CharacterParts.cloak_partner(c.part_id).is_empty():
				cell = c
				break
	if cell == null:
		TestFixtures.check(res, "the cloak page has a family with a cloak2 partner", false, CLOAK)
		return
	var partner: String = CharacterParts.cloak_partner(cell.part_id)
	cell.set_ticked(true)
	var back: Dictionary = pools.profile.part_weights.get(CLOAK, {}) as Dictionary
	var front: Dictionary = pools.profile.part_weights.get(CLOAK_PARTNER, {}) as Dictionary
	var both: bool = back.has(cell.part_id) and front.get(partner) == back.get(cell.part_id)
	cell.set_ticked(false)
	TestFixtures.check(res, "ticking a cloak cell writes cloak1 and its cloak2 partner; unticking erases both",
		both and not pools.profile.part_weights.has(CLOAK) and not pools.profile.part_weights.has(CLOAK_PARTNER),
		"%s / %s" % [back, front])


static func _case_slider(res: Dictionary) -> void:
	var ws := WeightSlider.new()
	var start: int = ws.value()
	ws.set_value_silent(0)
	var low: int = ws.value()
	ws.set_value_silent(500)
	var high: int = ws.value()
	var bar: HSlider = _bar(ws)
	var exp_on: bool = bar != null and bar.exp_edit
	var mid: int = -1
	if bar != null:
		bar.ratio = SLIDER_MID
		mid = ws.value()
	TestFixtures.check(res, "a weight slider starts at 10 and clamps 0 to 1 and 500 to 100",
		start == WeightSlider.DEFAULT and low == WeightSlider.MIN and high == WeightSlider.MAX,
		"%d, %d, %d" % [start, low, high])
	TestFixtures.check(res, "the weight slider is exponential: half its travel gives 10 within 1",
		exp_on and absi(mid - WeightSlider.DEFAULT) <= 1, "exp_edit %s, mid %d" % [exp_on, mid])
	ws.free()


static func _bar(ws: WeightSlider) -> HSlider:
	for child: Node in ws.get_children():
		if child is HSlider:
			return child as HSlider
	return null


static func _slider_of(node: Node) -> WeightSlider:
	for child: Node in node.get_children():
		if child is WeightSlider:
			return child as WeightSlider
	return null


#Moves the slider as a drag would, emitting changed.
static func _drag(ws: WeightSlider, v: int) -> void:
	var bar: HSlider = _bar(ws) if ws != null else null
	if bar != null:
		bar.value = v


static func _child_of(node: Node, type_name: String) -> Node:
	for child: Node in node.get_children():
		if child.is_class(type_name):
			return child
	return null


static func _case_layout(res: Dictionary, pools: AppearancePools) -> void:
	var page: PoolPartPage = _clear_page(pools, [CLOTHING] as Array[String])
	var bar: Node = page.get_child(0) if page != null and page.get_child_count() > 0 else null
	var scroll: ScrollContainer = _child_of(page, "ScrollContainer") as ScrollContainer if page != null else null
	var grid: Node = _child_of(scroll, "HFlowContainer") if scroll != null else null
	TestFixtures.check(res, "the part page wraps: filter bar and grid are HFlowContainers, the scroll is vertical only",
		bar is HFlowContainer and grid != null and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO,
		"bar %s, grid %s" % [bar.get_class() if bar != null else "none", grid != null])
	var wrong: Array[String] = []
	var cells: int = 0
	if grid != null:
		for child: Node in grid.get_children():
			if child is PartCell:
				cells += 1
				if (child as PartCell).custom_minimum_size.x != PartCell.CELL_WIDTH:
					wrong.append((child as PartCell).part_id)
	TestFixtures.check(res, "every part cell is PartCell.CELL_WIDTH wide", cells > 0 and wrong.is_empty(),
		"%d cells, %s" % [cells, TestFixtures.detail(wrong, cells, "cells")])
	var colors := PoolColorPage.new()
	colors.bind(AppearanceProfile.new())
	colors.ensure_built()
	var color_scroll: ScrollContainer = _child_of(colors, "ScrollContainer") as ScrollContainer
	TestFixtures.check(res, "the color page scroll has horizontal scrolling disabled",
		color_scroll != null and color_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		str(color_scroll != null))
	colors.free()


static func _check_balance(res: Dictionary, what: String, ticked: Array[int], pushed: Array[int]) -> void:
	var total: int = 0
	for v: int in ticked:
		total += v
	var low: int = ticked.min() if not ticked.is_empty() else 0
	var last: int = ticked[-1] if not ticked.is_empty() else 0
	TestFixtures.check(res, "%s: %d ticks at 10 rebalance to 100, the last keeps 10, none under 1" % [what,
		BALANCE_TICKS], ticked.size() == BALANCE_TICKS and total == ShareBalance.TOTAL and last == WeightSlider.DEFAULT
		and low >= ShareBalance.FLOOR, str(ticked))
	var top: int = ShareBalance.TOTAL - ShareBalance.FLOOR * (pushed.size() - 1)
	var others: bool = pushed.slice(1).all(func(v: int) -> bool: return v == ShareBalance.FLOOR)
	TestFixtures.check(res, "%s: the first slider dragged to 100 keeps 100 less 1 per other; the others fall to 1" % what,
		pushed.size() == BALANCE_TICKS and pushed[0] == top and others, str(pushed))


static func _case_balance(res: Dictionary, pools: AppearancePools) -> void:
	var page: PoolPartPage = _clear_page(pools, [CLOTHING] as Array[String])
	var cells: Array[PartCell] = []
	if page != null:
		cells.assign(page.visible_cells().slice(0, BALANCE_TICKS))
	for cell: PartCell in cells:
		cell.set_ticked(true)
	var ticked: Array[int] = _part_weights(pools, cells)
	if not cells.is_empty():
		_drag(_slider_of(cells[0]), WeightSlider.MAX)
	var pushed: Array[int] = _part_weights(pools, cells)
	var shown: Array[int] = []
	for cell: PartCell in cells:
		shown.append(roundi(cell.weight()))
	_check_balance(res, "part cells", ticked, pushed)
	TestFixtures.check(res, "part cells show the rebalanced weights they store", shown == pushed, str(shown))
	_case_balance_color(res, pools)
	_case_balance_gear(res, pools)


static func _part_weights(pools: AppearancePools, cells: Array[PartCell]) -> Array[int]:
	var out: Array[int] = []
	var stored: Dictionary = pools.profile.part_weights.get(CLOTHING, {}) as Dictionary
	for cell: PartCell in cells:
		out.append(roundi(float(stored.get(cell.part_id, 0.0))))
	return out


#The slider's HSlider emits value_changed only inside the tree, so the page is parented while it is dragged.
static func _case_balance_color(res: Dictionary, parent: Node) -> void:
	var page := PoolColorPage.new()
	parent.add_child(page)
	page.bind(AppearanceProfile.new())
	page.ensure_built()
	var folds: Array[PackedInt32Array] = page.folds(BALANCE_GROUP)
	var count: int = mini(BALANCE_TICKS, folds.size())
	for i: int in range(count):
		page.set_fold_ticked(BALANCE_GROUP, i, true)
	var ticked: Array[int] = _fold_weights(page, folds, count)
	var sliders: Array = page._sliders.get(BALANCE_GROUP, []) as Array
	if not sliders.is_empty():
		_drag(sliders[0] as WeightSlider, WeightSlider.MAX)
	_check_balance(res, "%s color folds" % BALANCE_GROUP, ticked, _fold_weights(page, folds, count))
	parent.remove_child(page)
	page.free()


static func _fold_weights(page: PoolColorPage, folds: Array[PackedInt32Array], count: int) -> Array[int]:
	var out: Array[int] = []
	var stored: Dictionary = page.profile.color_weights.get(BALANCE_GROUP, {}) as Dictionary
	for i: int in range(count):
		out.append(roundi(float(stored.get(folds[i][0], 0.0))))
	return out


static func _case_balance_gear(res: Dictionary, parent: Node) -> void:
	var page := PoolGearPage.new()
	parent.add_child(page)
	page.bind(AppearanceProfile.new())
	page.ensure_built()
	var items: Array[String] = []
	items.assign(AppearancePoolsData.item_names(BALANCE_CATEGORY).slice(0, BALANCE_TICKS))
	for item: String in items:
		page.toggle(BALANCE_CATEGORY, item)
	var ticked: Array[int] = _gear_weights(page, items)
	var sliders: Dictionary = page._sliders.get(BALANCE_CATEGORY, {}) as Dictionary
	if not items.is_empty():
		_drag(sliders.get(items[0]) as WeightSlider, WeightSlider.MAX)
	_check_balance(res, "%s gear" % BALANCE_CATEGORY, ticked, _gear_weights(page, items))
	parent.remove_child(page)
	page.free()


static func _gear_weights(page: PoolGearPage, items: Array[String]) -> Array[int]:
	var out: Array[int] = []
	var stored: Dictionary = page.profile.gear_weights.get(BALANCE_CATEGORY, {}) as Dictionary
	for item: String in items:
		out.append(roundi(float(stored.get(item, 0.0))))
	return out


static func _case_preview(res: Dictionary, host: Node) -> void:
	var preview := PoolPreview.new()
	preview.setup(AppearancePoolsData.load_lists())
	host.add_child(preview)
	await TestFixtures.frames(host, 1)
	var width: float = preview.get_combined_minimum_size().x
	TestFixtures.check(res, "the preview column needs at most %d px" % int(AppearancePools.RIGHT_WIDTH),
		width <= AppearancePools.RIGHT_WIDTH, "%d px" % int(width))
	var strict_on: bool = preview.pool().strict
	preview.set_strict(false)
	TestFixtures.check(res, "Selected only starts pressed and sets the pool's strict flag",
		strict_on and not preview.pool().strict, "start %s" % strict_on)
	_case_bloodline_pickers(res, preview)
	host.remove_child(preview)
	preview.free()


static func _children_of(lists: Dictionary, ancestry: String) -> Array[String]:
	var parents: Dictionary = lists.get("parents", {}) as Dictionary
	var out: Array[String] = []
	for item: String in lists.get("bloodline", []) as Array:
		if String(parents.get(item, "")) == ancestry:
			out.append(item)
	return out


static func _case_bloodline_pickers(res: Dictionary, preview: PoolPreview) -> void:
	var lists: Dictionary = AppearancePoolsData.load_lists()
	var ancestries: Array[String] = []
	ancestries.assign(lists.get("ancestry", []) as Array)
	var with_kids: String = ""
	var without_kids: String = ""
	for a: String in ancestries:
		if with_kids.is_empty() and not _children_of(lists, a).is_empty():
			with_kids = a
		elif without_kids.is_empty() and _children_of(lists, a).is_empty():
			without_kids = a
	var kids: Array[String] = _children_of(lists, with_kids)
	if kids.is_empty():
		TestFixtures.check(res, "an ancestry has bloodlines to filter the bloodline picker", false, str(ancestries))
		return
	var all: Array[String] = [PoolPreview.NONE]
	all.append_array(lists.get("bloodline", []) as Array)
	var want: Array[String] = [PoolPreview.NONE]
	want.append_array(kids)
	preview.choose("ancestry", with_kids)
	var filtered: Array[String] = preview.items("bloodline")
	preview.choose("ancestry", PoolPreview.NONE)
	var unfiltered: Array[String] = preview.items("bloodline")
	TestFixtures.check(res, "the bloodline picker holds None plus the picked ancestry's bloodlines, all with None picked",
		filtered == want and unfiltered == all, "%s: %d items; none: %d of %d" % [with_kids, filtered.size(),
		unfiltered.size(), all.size()])
	preview.choose("ancestry", with_kids)
	preview.choose("bloodline", kids[0])
	preview.choose("ancestry", with_kids)
	var kept: bool = preview.picked("bloodline") == kids[0]
	var other: String = ""
	for a: String in ancestries:
		if a != with_kids:
			other = a
			break
	preview.choose("ancestry", other)
	TestFixtures.check(res, "changing the ancestry keeps a bloodline that still belongs and resets one that does not",
		kept and preview.picked("bloodline").is_empty(), "kept %s, then '%s'" % [kept, preview.picked("bloodline")])
	preview.fix("bloodline", kids[0], with_kids)
	TestFixtures.check(res, "fixing a bloodline selects its parent ancestry and locks both pickers",
		preview.is_locked("ancestry") and preview.is_locked("bloodline") and preview.picked("ancestry") == with_kids
		and preview.picked("bloodline") == kids[0], "%s / %s" % [preview.picked("ancestry"), preview.picked("bloodline")])
	var traditions: Array = lists.get("tradition", []) as Array
	preview.fix("tradition", String(traditions[0]) if not traditions.is_empty() else "")
	var unlocked: bool = not preview.is_locked("ancestry") and not preview.is_locked("bloodline")
	preview.fix("ancestry", with_kids)
	TestFixtures.check(res, "fixing a tradition unlocks the ancestry picker; fixing an ancestry locks it alone",
		unlocked and preview.is_locked("ancestry") and not preview.is_locked("bloodline")
		and preview.items("bloodline") == want, "unlocked %s, %s" % [unlocked, preview.items("bloodline")])
	preview.fix("tradition", "")


static func _case_thumbnail(res: Dictionary) -> void:
	for slot: String in [EARS, CharacterParts.BODY_SLOT]:
		var options: Array[Dictionary] = CharacterParts.parts(slot, "F")
		if options.is_empty():
			TestFixtures.check(res, "a %s part exists to thumbnail" % slot, false, slot)
			continue
		var id: String = String(options[0]["id"])
		var pair: Array[Image] = CharacterParts.load_pair(id)
		var tex: Texture2D = PartCell.thumbnail(id)
		var thumb: Image = tex.get_image() if tex != null else null
		var same: bool = thumb != null and not pair.is_empty() and pair[0] != null
		var opaque: int = 0
		if same:
			for y: int in range(0, PartCell.THUMB, THUMB_STEP):
				for x: int in range(0, PartCell.THUMB, THUMB_STEP):
					var src: Color = pair[0].get_pixel(x, y)
					if src.a > 0.0:
						opaque += 1
					same = same and thumb.get_pixel(x, y).is_equal_approx(src)
		TestFixtures.check(res, "the %s thumbnail holds the frame 0 pixels of its part file" % slot,
			same and opaque > 0, "%s, %d opaque samples" % [id, opaque])
		var sized: bool = thumb != null and thumb.get_size() == Vector2i(PartCell.THUMB, PartCell.THUMB)
		TestFixtures.check(res, "the %s thumbnail is one 64x64 frame" % slot, sized,
			str(thumb.get_size()) if thumb != null else "no image")


static func _case_bloodline_column(res: Dictionary, pools: AppearancePools) -> void:
	var lists: Dictionary = pools.lists
	var parents: Dictionary = lists.get("parents", {}) as Dictionary
	var ancestries: Array[String] = pools.names("ancestry")
	var want_rows: Array[String] = []
	var want_kids: Dictionary = {}
	for a: String in ancestries:
		var kids: Array[String] = _children_of(lists, a)
		if not kids.is_empty():
			want_rows.append(a)
			want_kids[a] = kids
	var rest: Array[String] = []
	for b: String in pools.names("bloodline"):
		if not ancestries.has(String(parents.get(b, ""))):
			rest.append(b)
	if not rest.is_empty():
		want_rows.append(AppearancePools.OTHER_ROW)
		want_kids[AppearancePools.OTHER_ROW] = rest
	var bloodlines: Array[String] = pools.names("bloodline")
	pools.select_profile("bloodline", bloodlines[0])
	var tree: Tree = pools.names_tree()
	var rows: Array[String] = []
	var kids_ok: bool = true
	var selectable: bool = false
	for top: TreeItem in tree.get_root().get_children():
		rows.append(top.get_text(0))
		selectable = selectable or top.is_selectable(0)
		var texts: Array[String] = []
		for child: TreeItem in top.get_children():
			texts.append(child.get_text(0))
		kids_ok = kids_ok and texts == (want_kids.get(top.get_text(0), []) as Array)
	TestFixtures.check(res, "the bloodline kind shows a Tree with one unselectable row per ancestry that has bloodlines, children in order",
		tree.visible and not pools.names_list().visible and rows == want_rows and kids_ok and not selectable,
		"%s; list visible %s" % [rows, pools.names_list().visible])
	var target: String = bloodlines[bloodlines.size() - 1]
	for top: TreeItem in tree.get_root().get_children():
		for child: TreeItem in top.get_children():
			if child.get_text(0) == target:
				child.select(0)
				tree.item_selected.emit()
	TestFixtures.check(res, "selecting a bloodline child requests that profile",
		pools.kind == "bloodline" and pools.profile_name == target, "%s %s" % [pools.kind, pools.profile_name])
	pools.select_profile("ancestry", ancestries[0])
	TestFixtures.check(res, "the ancestry kind shows the ItemList again and hides the Tree",
		pools.names_list().visible and not tree.visible, "list %s, tree %s" % [pools.names_list().visible, tree.visible])


static func _hats(strict: bool) -> int:
	var pool := ResolvedPool.new()
	pool.strict = strict
	var fams: Array[Dictionary] = CharacterParts.families(HAIR)
	if not fams.is_empty():
		pool.parts = {HAIR: {String(fams[0]["family"]): 1.0}}
	var hats: int = 0
	for seed_i: int in range(1, STRICT_SEEDS + 1):
		if not CharacterAppearance.roll(seed_i, true, pool).part_id(FILL_SLOT).is_empty():
			hats += 1
	return hats


static func _case_strict(res: Dictionary) -> void:
	var strict_hats: int = _hats(true)
	var open_hats: int = _hats(false)
	TestFixtures.check(res, "a strict pool that sets only hair rolls no hat; the same pool unstrict does",
		strict_hats == 0 and open_hats > 0, "%d strict, %d open" % [strict_hats, open_hats])


#Distinct counts the designer approved on 2026-10-10 (threshold 12); custom rows excluded.
const FOLD_COUNTS: Dictionary = {"skin": 25, "hair": 24, "eyes": 12, "common": 69, "equip1": 69}
const CUSTOM_GROUP: String = "hair"
const CUSTOM_TEST_COLOR: Color = Color(0.2, 0.6, 0.3)


static func _case_fold_counts(res: Dictionary) -> void:
	var got: Dictionary = {}
	for group: String in FOLD_COUNTS:
		var palette: String = CharacterParts.palette_group(group)
		var base: int = CharacterParts.base_rows(palette)
		var count: int = 0
		for fold: PackedInt32Array in PaletteFolds.groups(palette):
			if fold[0] < base:
				count += 1
		got[group] = count
	TestFixtures.check(res, "palette folds give skin 25, hair 24, eyes 12, common 69 colors and equip1 reads the common folds",
		got == FOLD_COUNTS, str(got))


static func _case_fold_tick(res: Dictionary) -> void:
	var page := PoolColorPage.new()
	page.bind(AppearanceProfile.new())
	page.ensure_built()
	var folds: Array[PackedInt32Array] = page.folds("skin")
	var pick: int = -1
	for i: int in range(folds.size()):
		if folds[i].size() > 1:
			pick = i
			break
	var written: Array = []
	var cleared: bool = false
	if pick >= 0:
		page.set_fold_ticked("skin", pick, true)
		written = (page.profile.color_weights.get("skin", {}) as Dictionary).keys()
		written.sort()
		page.set_fold_ticked("skin", pick, false)
		cleared = not page.profile.color_weights.has("skin")
	var want: Array = Array(folds[pick]) if pick >= 0 else []
	TestFixtures.check(res, "ticking a skin fold writes every row of it and unticking erases them",
		pick >= 0 and written == want and cleared, "fold %d rows %s wrote %s, cleared %s" % [pick, want, written, cleared])
	page.free()


static func _case_custom_swatch(res: Dictionary) -> void:
	var path: String = CharacterParts.CUSTOM_COLORS_FILE
	var existed: bool = FileAccess.file_exists(path)
	var original: String = FileAccess.get_file_as_string(path) if existed else ""
	var page := PoolColorPage.new()
	page.bind(AppearanceProfile.new())
	page.ensure_built()
	var before: int = page.folds(CUSTOM_GROUP).size()
	var added_err: Error = page.add_custom(CUSTOM_GROUP, CUSTOM_TEST_COLOR)
	var after: int = page.folds(CUSTOM_GROUP).size()
	var custom_row: int = CharacterParts.palette_rows(CUSTOM_GROUP) - 1
	page.profile.color_weights[CUSTOM_GROUP] = {custom_row: 1.0}
	var removed_err: Error = page.remove_custom(CUSTOM_GROUP, CharacterParts.custom_colors(CUSTOM_GROUP).size() - 1)
	var restored: int = page.folds(CUSTOM_GROUP).size()
	var erased: bool = not page.profile.color_weights.has(CUSTOM_GROUP)
	page.free()
	_restore_custom(path, existed, original)
	TestFixtures.check(res, "adding a custom hair color adds one swatch and removing it drops the swatch and its weight",
		added_err == OK and removed_err == OK and after == before + 1 and restored == before and erased,
		"swatches %d to %d to %d, weight erased %s, errors %d/%d" % [before, after, restored, erased, added_err,
		removed_err])


static func _case_eye_white_page(res: Dictionary) -> void:
	var group: String = CharacterParts.EYE_WHITE_GROUP
	var page := PoolColorPage.new()
	page.bind(AppearanceProfile.new())
	page.ensure_built()
	var title: String = page.section_title(group)
	var base: int = CharacterParts.base_rows(group)
	var built_in: int = page.folds(group).filter(func(f: PackedInt32Array) -> bool: return f[0] < base).size()
	TestFixtures.check(res, "the color page has an Eye Whites section with 10 built-in swatches",
		title.begins_with("Eye Whites (") and built_in == 10 and PoolColorPage.GROUPS.find(group) == 3, "%s, %d" % [title, built_in])
	page.set_fold_ticked(group, 0, true)
	var written: Dictionary = (page.profile.color_weights.get(group, {}) as Dictionary).duplicate()
	page.set_fold_ticked(group, 0, false)
	TestFixtures.check(res, "ticking an eye white swatch writes color_weights[\"eye_white\"] and unticking erases it",
		written.keys() == [0] and not page.profile.color_weights.has(group), str(written))
	page.free()


static func _case_highlight(res: Dictionary) -> void:
	var cell := PartCell.new()
	cell.setup("test_family", EARS, "F", "", "test", null)
	var start: bool = PoolPage.is_highlighted(cell)
	cell.set_state(true, PartCell.DEFAULT_WEIGHT)
	var on: bool = PoolPage.is_highlighted(cell)
	cell.set_state(false, PartCell.DEFAULT_WEIGHT)
	TestFixtures.check(res, "a part cell highlights while ticked", not start and on and not PoolPage.is_highlighted(cell),
		"start %s, ticked %s" % [start, on])
	cell.free()
	var colors := PoolColorPage.new()
	colors.bind(AppearanceProfile.new())
	colors.ensure_built()
	var checks: Array = colors._checks.get(BALANCE_GROUP, []) as Array
	var fold: Control = (checks[0] as CheckBox).get_parent() as Control if not checks.is_empty() else null
	var fold_on: bool = false
	var fold_off: bool = true
	if fold != null:
		colors.set_fold_ticked(BALANCE_GROUP, 0, true)
		fold_on = PoolPage.is_highlighted(fold)
		colors.set_fold_ticked(BALANCE_GROUP, 0, false)
		fold_off = PoolPage.is_highlighted(fold)
	TestFixtures.check(res, "a color fold cell highlights while its box is ticked", fold != null and fold_on and not fold_off,
		"ticked %s, unticked %s" % [fold_on, fold_off])
	colors.free()
	var gear := PoolGearPage.new()
	gear.bind(AppearanceProfile.new())
	gear.ensure_built()
	var items: Array = AppearancePoolsData.item_names(BALANCE_CATEGORY)
	var item: String = String(items[0]) if not items.is_empty() else ""
	var list: ItemList = gear._lists.get(BALANCE_CATEGORY) as ItemList
	var line_on: bool = false
	var bg_on: bool = false
	var bg_off: bool = false
	if not item.is_empty() and list != null:
		gear.toggle(BALANCE_CATEGORY, item)
		var side: VBoxContainer = gear._sides[BALANCE_CATEGORY] as VBoxContainer
		for child: Node in side.get_children():
			if not child.is_queued_for_deletion():
				line_on = PoolPage.is_highlighted(child as Control)
		bg_on = list.get_item_custom_bg_color(0) == PoolPage.HIGHLIGHT
		gear.toggle(BALANCE_CATEGORY, item)
		bg_off = list.get_item_custom_bg_color(0).a == 0.0
	TestFixtures.check(res, "a ticked gear item highlights its list entry and side line",
		line_on and bg_on and bg_off, "%s: line %s, entry %s, cleared %s" % [item, line_on, bg_on, bg_off])
	gear.free()


#Shows the page of a tab unit with its slot pools cleared and every cell visible.
static func _unit_page(pools: AppearancePools, unit: String) -> PoolPartPage:
	pools.show_page(unit)
	var page: PoolPartPage = pools.page(unit) as PoolPartPage
	if page == null:
		return null
	for s: String in page.slots:
		pools.profile.part_weights.erase(s)
	page.bind(pools.profile)
	page.set_gender_filter(PoolPartPage.ALL)
	return page


static func _case_sort(res: Dictionary, pools: AppearancePools) -> void:
	var page: PoolPartPage = _unit_page(pools, CLOTHING)
	var cells: Array[PartCell] = []
	if page != null:
		cells.assign(page._cells)
	if cells.size() < 5:
		TestFixtures.check(res, "the clothing1 page has five part cells to sort", false, "%d cells" % cells.size())
		return
	var has_button: bool = false
	for child: Node in page.get_child(0).get_children():
		if child is Button and (child as Button).text == PoolPartPage.SORT_TEXT:
			has_button = true
	TestFixtures.check(res, "the filter bar holds a Sort by selected button", has_button, page.unit)
	cells[4].set_ticked(true)
	cells[2].set_ticked(true)
	page.sort_by_selected()
	var want: Array[PartCell] = []
	if page.none_cell() != null:
		want.append(page.none_cell())
	want.append_array([cells[2], cells[4]])
	for i: int in range(cells.size()):
		if i != 2 and i != 4:
			want.append(cells[i])
	var got: Array[PartCell] = page.cell_order()
	TestFixtures.check(res, "sort by selected puts None first, then the ticked cells, then the rest, in build order",
		got == want, "first %s" % [got.slice(0, 3).map(func(c: PartCell) -> String: return c.part_id)])
	cells[2].set_ticked(false)
	cells[4].set_ticked(false)
	page.sort_by_selected()


#[unit, F-only family, F/M/K family] of the first part tab that has both, or [] when none does.
static func _coverage_unit() -> Array[String]:
	for unit: String in AppearancePools.TAB_UNITS:
		if unit == PoolPartPage.BODY_SLOT:
			continue
		var only_f: String = ""
		var all_three: String = ""
		var unit_slots: Array[String] = [unit]
		if CharacterOdds.is_group(unit):
			unit_slots = CharacterOdds.unit_slots(unit)
		for s: String in unit_slots:
			for entry: Dictionary in CharacterParts.families(s):
				var genders: Array[String] = entry["genders"]
				if genders.size() == 1 and genders[0] == "F" and only_f.is_empty():
					only_f = String(entry["family"])
				if genders.has("F") and genders.has("M") and genders.has("K") and all_three.is_empty():
					all_three = String(entry["family"])
		if not only_f.is_empty() and not all_three.is_empty():
			return [unit, only_f, all_three]
	return []


static func _cell_of(page: PoolPartPage, fam: String) -> PartCell:
	for cell: PartCell in page._cells:
		if cell.part_id == fam:
			return cell
	return null


static func _case_none_control(res: Dictionary, pools: AppearancePools) -> void:
	var page: PoolPartPage = _unit_page(pools, EARS_UNIT)
	var none: PartCell = page.none_cell() if page != null else null
	var cell: PartCell = _adult_cell(page, EARS) if page != null else null
	if none == null or cell == null or page._odds_check == null:
		TestFixtures.check(res, "the ears page has a None cell, an adult family and odds controls", false, EARS)
		return
	TestFixtures.check(res, "the None cell is enabled with nothing ticked and the coverage text is empty",
		not none.is_disabled() and page.coverage_text().is_empty() and not page._odds_check.disabled,
		"disabled %s, text '%s'" % [none.is_disabled(), page.coverage_text()])
	none.set_ticked(true)
	TestFixtures.check(res, "ticking None alone disables the odds controls",
		page._odds_check.disabled and not page._odds.editable, str(pools.profile.part_weights.get(EARS)))
	cell.set_ticked(true)
	cell.set_ticked(false)
	TestFixtures.check(res, "unticking a part never unticks None", none.is_ticked(),
		str(pools.profile.part_weights.get(EARS)))
	none.set_ticked(false)
	var picked: Array[String] = _coverage_unit()
	if picked.is_empty():
		TestFixtures.check(res, "a part tab has an F-only family and an F/M/K family", false, "none found")
		return
	page = _unit_page(pools, picked[0])
	var only_f: PartCell = _cell_of(page, picked[1])
	var all_three: PartCell = _cell_of(page, picked[2])
	if only_f == null or all_three == null:
		TestFixtures.check(res, "the %s page has cells for %s and %s" % picked, false, "missing cell")
		return
	only_f.set_ticked(true)
	var missing: String = page.coverage_text()
	only_f.set_ticked(false)
	all_three.set_ticked(true)
	var covered: String = page.coverage_text()
	all_three.set_ticked(false)
	TestFixtures.check(res, "coverage names M and K for an F-only family and all covered for an F/M/K family",
		missing == "No ticked part fits M, K bodies; they roll empty" and covered == PoolPartPage.COVERED_TEXT,
		"%s: '%s' / '%s'" % [picked[0], missing, covered])


const BEARD_UNIT: String = "beard"
const ALLOW_FEMALE: String = "Allow Female"
const ALLOW_KID: String = "Allow Kid"
const EQUIP_ROW: int = 2
const EQUIP_TEST_COLOR: Color = Color(0.7, 0.3, 0.2)
const PICK_TEST_COLOR: Color = Color(0.1, 0.4, 0.8)
const CANCEL_TEST_COLOR: Color = Color(0.9, 0.9, 0.1)


#The rows of an element's common regions in region order.
static func _common_rows(el: AppearanceElement) -> Array[int]:
	var out: Array[int] = []
	for key: Variant in el.colors:
		var entry: Dictionary = el.colors[key]
		if String(entry.get("group", "")) == COMMON:
			out.append(int(entry.get("row", -1)))
	return out


static func _case_equip_colors(res: Dictionary) -> void:
	if CharacterParts.palette_rows(COMMON) <= COLOR_ROW:
		return
	for rank: int in [0, 1]:
		var table: String = CharacterParts.equip_group(rank)
		var other: int = 1 - rank
		var pool := ResolvedPool.new()
		pool.colors = {table: {COLOR_ROW: 1.0}}
		var forced: int = 0
		var free: int = 0
		var bad: Array[String] = []
		for seed_i: int in range(1, COLOR_SEEDS + 1):
			for el: AppearanceElement in CharacterAppearance.roll(seed_i, true, pool).elements:
				var rows: Array[int] = _common_rows(el)
				if rows.size() > rank:
					forced += 1
					if rows[rank] != COLOR_ROW:
						bad.append("seed %d %s row %d" % [seed_i, el.part_id, rows[rank]])
				if rows.size() > other and rows[other] != COLOR_ROW:
					free += 1
		TestFixtures.check(res, "%s colors common region %d of every element with its row; the other region is not forced"
			% [table, rank + 1], forced > 0 and free > 0 and bad.is_empty(),
			"%d forced, %d free, %s" % [forced, free, TestFixtures.detail(bad, forced, "regions")])


static func _case_equip_tradition(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	var p: AppearanceProfile = _profile("tradition", TRAD)
	p.color_weights = {"equip3": {EQUIP_ROW: 1.0}, "skin": {EQUIP_ROW: 1.0}}
	var pool: ResolvedPool = AppearanceRules.resolve_names(ANC, "", TRAD)
	TestFixtures.check(res, "a tradition's Equipment 3 weights resolve into pool.colors[\"equip3\"]; its skin is ignored",
		pool.colors.get("equip3") == {EQUIP_ROW: 1.0} and not pool.colors.has("skin"), str(pool.colors))
	AppearanceProfiles.reset()


static func _case_beard_female(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	var p := AppearanceProfile.new()
	p.kind = "ancestry"
	p.profile_name = ANC
	p.beard_female = true
	p.beard_kid = true
	var pools := AppearancePools.new()
	var copied: bool = pools._copy(p).beard_female
	var kid_copied: bool = pools._copy(p).beard_kid
	pools.free()
	var err: Error = ResourceSaver.save(p, SAVE_PATH)
	var loaded: AppearanceProfile = null
	if err == OK:
		loaded = ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as AppearanceProfile
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	TestFixtures.check(res, "beard_female survives the editor copy and ResourceSaver",
		copied and loaded != null and loaded.beard_female, "copy %s, err %d, loaded %s" % [copied, err, loaded != null])
	TestFixtures.check(res, "beard_kid survives the editor copy and ResourceSaver",
		kid_copied and loaded != null and loaded.beard_kid, "copy %s, err %d, loaded %s" % [kid_copied, err, loaded != null])
	_profile("ancestry", ANC, {HAIR: {"hair_a": 1.0}})
	var blood: AppearanceProfile = _profile("bloodline", BLOOD)
	blood.beard_female = true
	blood.beard_kid = true
	var stacked: ResolvedPool = AppearanceRules.resolve_names(ANC, BLOOD, "")
	var plain: ResolvedPool = AppearanceRules.resolve_names(ANC, "", "")
	var rec: AppearanceProfile = _profile("ancestry", REC)
	rec.beard_female = true
	rec.beard_kid = true
	var mixed: ResolvedPool = AppearanceRules.resolve_names(ANC, "", "", REC)
	TestFixtures.check(res, "a bloodline or recessive ancestry that allows female beards allows them in the pool",
		stacked.beard_female and mixed.beard_female and not plain.beard_female,
		"bloodline %s, recessive %s, neither %s" % [stacked.beard_female, mixed.beard_female, plain.beard_female])
	TestFixtures.check(res, "a bloodline or recessive ancestry that allows kid beards allows them in the pool",
		stacked.beard_kid and mixed.beard_kid and not plain.beard_kid,
		"bloodline %s, recessive %s, neither %s" % [stacked.beard_kid, mixed.beard_kid, plain.beard_kid])
	AppearanceProfiles.reset()


#body_age survives copy and save; a set bloodline beats the ancestry, the primary beats the recessive, the
#tradition never sets it, and Size 0-1 still forces the kid body over "adult".
static func _case_body_age(res: Dictionary) -> void:
	AppearanceProfiles.reset()
	var p := AppearanceProfile.new()
	p.kind = "ancestry"
	p.profile_name = ANC
	p.body_age = AppearanceProfile.AGE_KID
	var pools := AppearancePools.new()
	var copied: String = pools._copy(p).body_age
	pools.free()
	var err: Error = ResourceSaver.save(p, SAVE_PATH)
	var loaded: AppearanceProfile = null
	if err == OK:
		loaded = ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as AppearanceProfile
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	TestFixtures.check(res, "body_age survives the editor copy and ResourceSaver",
		copied == AppearanceProfile.AGE_KID and loaded != null and loaded.body_age == AppearanceProfile.AGE_KID,
		"copy '%s', err %d, loaded %s" % [copied, err, loaded != null])
	var anc: AppearanceProfile = _profile("ancestry", ANC)
	var blood: AppearanceProfile = _profile("bloodline", BLOOD)
	var rec: AppearanceProfile = _profile("ancestry", REC)
	var trad: AppearanceProfile = _profile("tradition", TRAD)
	trad.body_age = AppearanceProfile.AGE_ADULT
	anc.body_age = AppearanceProfile.AGE_KID
	var got: Array[String] = [AppearanceRules.resolve_names(ANC, BLOOD, "").body_age]
	blood.body_age = AppearanceProfile.AGE_ADULT
	got.append(AppearanceRules.resolve_names(ANC, BLOOD, "").body_age)
	anc.body_age = AppearanceProfile.AGE_ANY
	rec.body_age = AppearanceProfile.AGE_KID
	got.append(AppearanceRules.resolve_names(ANC, "", "", REC).body_age)
	anc.body_age = AppearanceProfile.AGE_ADULT
	got.append(AppearanceRules.resolve_names(ANC, "", "", REC).body_age)
	anc.body_age = AppearanceProfile.AGE_KID
	got.append(AppearanceRules.resolve_names(ANC, "", TRAD).body_age)
	anc.body_age = AppearanceProfile.AGE_ANY
	got.append(AppearanceRules.resolve_names(ANC, "", TRAD).body_age)
	var want: Array[String] = [AppearanceProfile.AGE_KID, AppearanceProfile.AGE_ADULT, AppearanceProfile.AGE_KID,
		AppearanceProfile.AGE_ADULT, AppearanceProfile.AGE_KID, AppearanceProfile.AGE_ANY]
	TestFixtures.check(res, "body_age: bloodline over ancestry, primary over recessive, tradition ignored",
		got == want, "%s" % [got])
	anc.body_age = AppearanceProfile.AGE_ADULT
	var small: ResolvedPool = AppearanceRules.resolve_names(ANC, "", "", "", "", 0)
	var bad: Array[String] = []
	for seed_i: int in range(1, AGE_ROLLS + 1):
		var app: CharacterAppearance = CharacterAppearance.roll(seed_i, true, small)
		if app.gender != CharacterOdds.KID_BODY:
			bad.append("seed %d %s" % [seed_i, app.gender])
	TestFixtures.check(res, "Size 0 with an adult ancestry still forces the kid body",
		small.force_kid and small.body_age == AppearanceProfile.AGE_ADULT and bad.is_empty(),
		"force_kid %s; %s" % [small.force_kid, TestFixtures.detail(bad, AGE_ROLLS, "seeds")])
	AppearanceProfiles.reset()


static func _case_body_age_tab(res: Dictionary, pools: AppearancePools) -> void:
	pools.profile.body_age = AppearanceProfile.AGE_ANY
	var page: PoolPartPage = _unit_page(pools, PoolPartPage.BODY_SLOT)
	var age: OptionButton = page._age if page != null else null
	if age == null:
		TestFixtures.check(res, "the body tab has an Age option button", false, PoolPartPage.BODY_SLOT)
		return
	var items: Array[String] = []
	for i: int in range(age.item_count):
		items.append(age.get_item_text(i))
	var hits: Array[int] = [0]
	var count: Callable = func() -> void: hits[0] += 1
	page.edited.connect(count)
	age.select(1)
	age.item_selected.emit(1)
	page.edited.disconnect(count)
	var wrote: String = pools.profile.body_age
	pools.profile.body_age = AppearanceProfile.AGE_ADULT
	page.bind(pools.profile)
	var bound: int = age.selected
	pools.profile.body_age = AppearanceProfile.AGE_ANY
	page.bind(pools.profile)
	TestFixtures.check(res, "the body tab's Age picks Any, Kid only, Adult only, writes body_age and binds it back",
		items == PoolPartPage.AGE_ITEMS and wrote == AppearanceProfile.AGE_KID and hits[0] == 1 and bound == 2,
		"items %s, wrote '%s', edited %d, bound %d" % [items, wrote, hits[0], bound])


static func _checkbox(page: Node, text: String) -> CheckBox:
	if page == null:
		return null
	for node: Node in page.find_children("*", "CheckBox", true, false):
		if (node as CheckBox).text == text:
			return node as CheckBox
	return null


static func _case_beard_tab(res: Dictionary, pools: AppearancePools) -> void:
	pools.profile.beard_female = false
	pools.profile.beard_kid = false
	var page: PoolPartPage = _unit_page(pools, BEARD_UNIT)
	var box: CheckBox = _checkbox(page, ALLOW_FEMALE)
	if box == null:
		TestFixtures.check(res, "the beard tab has an Allow Female box", false, BEARD_UNIT)
		return
	var hits: Array[int] = [0]
	var count: Callable = func() -> void: hits[0] += 1
	page.edited.connect(count)
	box.button_pressed = true
	var on: bool = pools.profile.beard_female
	box.button_pressed = false
	var off: bool = not pools.profile.beard_female
	page.edited.disconnect(count)
	TestFixtures.check(res, "the beard tab's Allow Female box writes beard_female and emits edited",
		on and off and hits[0] == 2 and box.tooltip_text == PoolPartPage.BEARD_FEMALE_TIP,
		"on %s, off %s, edited %d" % [on, off, hits[0]])
	var kid_box: CheckBox = _checkbox(page, ALLOW_KID)
	hits[0] = 0
	page.edited.connect(count)
	var kid_on: bool = false
	var kid_off: bool = false
	if kid_box != null:
		kid_box.button_pressed = true
		kid_on = pools.profile.beard_kid
		kid_box.button_pressed = false
		kid_off = not pools.profile.beard_kid
	page.edited.disconnect(count)
	TestFixtures.check(res, "the beard tab's Allow Kid box writes beard_kid and emits edited",
		kid_box != null and kid_on and kid_off and hits[0] == 2 and kid_box.tooltip_text == PoolPartPage.BEARD_KID_TIP,
		"box %s, on %s, off %s, edited %d" % [kid_box != null, kid_on, kid_off, hits[0]])
	var cell: PartCell = null
	for c: PartCell in page._cells:
		if "M" in c.gender.split(PoolPartPage.GENDER_JOIN):
			cell = c
			break
	var text: String = ""
	if cell != null:
		cell.set_ticked(true)
		text = page.coverage_text()
		cell.set_ticked(false)
	TestFixtures.check(res, "a ticked M beard family covers the beard page, which checks M bodies only",
		text == "Ticked parts cover M bodies", "'%s'" % text)
	var hat: PoolPartPage = _unit_page(pools, FILL_SLOT)
	TestFixtures.check(res, "the hat tab has no Allow Female or Allow Kid box",
		hat != null and _checkbox(hat, ALLOW_FEMALE) == null and _checkbox(hat, ALLOW_KID) == null, FILL_SLOT)


static func _shown_groups(colors: PoolColorPage) -> Array[String]:
	var out: Array[String] = []
	for g: String in PoolColorPage.GROUPS:
		if colors.section_visible(g):
			out.append(g)
	return out


static func _case_equip_sections(res: Dictionary, pools: AppearancePools) -> void:
	var trads: Array[String] = pools.names("tradition")
	var ancs: Array[String] = pools.names("ancestry")
	if trads.is_empty() or ancs.is_empty():
		TestFixtures.check(res, "the editor lists a tradition and an ancestry", false, "%d/%d" % [trads.size(), ancs.size()])
		return
	pools.select_profile("tradition", trads[0])
	pools.show_page(AppearancePools.COLORS_PAGE)
	var colors: PoolColorPage = pools.page(AppearancePools.COLORS_PAGE) as PoolColorPage
	if colors == null:
		TestFixtures.check(res, "the editor has a Colors page", false, AppearancePools.COLORS_PAGE)
		return
	var titles_ok: bool = true
	for i: int in range(CharacterParts.EQUIP_GROUPS.size()):
		if not colors.section_title(CharacterParts.EQUIP_GROUPS[i]).begins_with("Equipment %d (" % (i + 1)):
			titles_ok = false
	var trad_shown: Array[String] = _shown_groups(colors)
	TestFixtures.check(res, "a tradition shows the Colors tab with Equipment 1-5 and hides Skin",
		not pools.is_page_hidden(AppearancePools.COLORS_PAGE) and trad_shown == CharacterParts.EQUIP_GROUPS and titles_ok,
		"%s, titles %s" % [trad_shown, titles_ok])
	var base: int = CharacterParts.base_rows(COMMON)
	var built_in: int = colors.folds("equip1").filter(func(f: PackedInt32Array) -> bool: return f[0] < base).size()
	TestFixtures.check(res, "the Equipment 1 section shows the common palette's %d folds" % int(FOLD_COUNTS[COMMON]),
		built_in == int(FOLD_COUNTS[COMMON]), str(built_in))
	pools.select_profile("ancestry", ancs[0])
	var anc_shown: Array[String] = _shown_groups(colors)
	TestFixtures.check(res, "an ancestry shows the shared color groups and hides Equipment 1-5",
		anc_shown == PoolColorPage.SHARED_GROUPS, str(anc_shown))


static func _restore_custom(path: String, existed: bool, original: String) -> void:
	if existed:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_string(original)
			file.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	CharacterParts.reset()
	CharacterBaker.reset()


static func _last_custom_is(color: Color) -> bool:
	var customs: PackedColorArray = CharacterParts.custom_colors(COMMON)
	return not customs.is_empty() and customs[customs.size() - 1].to_html(false) == color.to_html(false)


#ColorPicker builds its own internal popups; only windows outside it count
static func _own_windows(page: Node) -> PackedStringArray:
	var names := PackedStringArray()
	for node: Node in page.find_children("*", "Window", true, false):
		var inside: bool = false
		var up: Node = node.get_parent()
		while up != null and up != page:
			if up is ColorPicker:
				inside = true
				break
			up = up.get_parent()
		if not inside:
			names.append(String(node.get_path()))
	return names


static func _case_equip_custom(res: Dictionary, host: Node) -> void:
	var path: String = CharacterParts.CUSTOM_COLORS_FILE
	var existed: bool = FileAccess.file_exists(path)
	var original: String = FileAccess.get_file_as_string(path) if existed else ""
	var page := PoolColorPage.new()
	host.add_child(page)
	page.bind(AppearanceProfile.new())
	page.ensure_built()
	TestFixtures.check(res, "the color page holds no ColorPickerButton and no Window",
		page.find_children("*", "ColorPickerButton", true, false).is_empty()
		and _own_windows(page).is_empty(), ", ".join(_own_windows(page)))
	var before: int = CharacterParts.custom_colors(COMMON).size()
	var equip4_before: int = page.folds("equip4").size()
	var err: Error = page.add_custom("equip2", EQUIP_TEST_COLOR)
	var appended: bool = CharacterParts.custom_colors(COMMON).size() == before + 1 and _last_custom_is(EQUIP_TEST_COLOR)
	var equip4_after: int = page.folds("equip4").size()
	TestFixtures.check(res, "a custom color added through Equipment 2 joins the common palette and shows on Equipment 4",
		err == OK and appended and equip4_after == equip4_before + 1,
		"err %d, appended %s, equip4 %d to %d" % [err, appended, equip4_before, equip4_after])
	page.open_picker("equip1")
	var opened: bool = page.picker_open()
	page.set_picker_color(PICK_TEST_COLOR)
	var held: bool = page.picker_color().is_equal_approx(PICK_TEST_COLOR)
	page.confirm_picker()
	var added: bool = not page.picker_open() and CharacterParts.custom_colors(COMMON).size() == before + 2 \
		and _last_custom_is(PICK_TEST_COLOR)
	TestFixtures.check(res, "open_picker shows the Equipment 1 picker; Add appends its color to common and closes it",
		opened and held and added, "opened %s, held %s, added %s" % [opened, held, added])
	page.open_picker("equip1")
	var reopened: bool = page.picker_open()
	page.set_picker_color(CANCEL_TEST_COLOR)
	page.cancel_picker()
	TestFixtures.check(res, "Cancel closes the picker without adding a color",
		reopened and not page.picker_open() and CharacterParts.custom_colors(COMMON).size() == before + 2,
		"reopened %s, %d customs" % [reopened, CharacterParts.custom_colors(COMMON).size()])
	host.remove_child(page)
	page.free()
	_restore_custom(path, existed, original)
