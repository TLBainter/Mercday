class_name LocationSheetTests

#Locations.tsv rows, location terrain, Terrain Odds draws and the battlefield a location gives.
#Run: godot --headless --path . -- --locationsheet-tests

#A Terrain Odds name no Areas.tsv row has.
const NO_AREA := "TEST No Area"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	ContractResourceBuilder.build_all()
	_case_area_lookup(res)
	_case_terrain_rule(res)
	_case_location_rows(res)
	_case_terrain_odds(res)
	_case_field_for(res)
	_case_one_roll(res)
	return TestFixtures.summarize(res, "LOCATIONSHEET")


static func _case_area_lookup(res: Dictionary) -> void:
	var tavern: Dictionary = DataManager.get_area_by_name("Tavern")
	TestFixtures.check(res, "area_lookup_tavern", String(tavern.get("type", "")) == "Interior", "area %s" % str(tavern.get("type", "")))
	TestFixtures.check(res, "area_lookup_missing", DataManager.get_area_by_name("Nowhere").is_empty(), "empty for an unknown area")
	var cathistii: LocationData = ContractFixtures.location("Cathistii")
	var aerdis: LocationData = ContractFixtures.location("Aerdis")
	var raw_a: String = String(cathistii.get_meta("temperature_raw", "x")) if cathistii != null else "missing"
	var raw_b: String = String(aerdis.get_meta("temperature_raw", "x")) if aerdis != null else "missing"
	TestFixtures.check(res, "location_temperature_raw", raw_a == "" and raw_b == "Above 25",
		"Cathistii '%s' Aerdis '%s'" % [raw_a, raw_b])


static func _case_terrain_rule(res: Dictionary) -> void:
	var envs: Dictionary = {
		"Cathistii": "Desert", "Austyg": "Snowy", "Umbra": "Cavern", "Gledd Sea": "Open Water",
		"Yrspholahs": "Chaos Ruin", "Kuzeylkovan": "Mountain",
	}
	var bad_env: Array[String] = []
	for loc_name: String in envs:
		var loc: LocationData = ContractFixtures.location(loc_name)
		var got: String = ContractTerrain.terrain_environment(loc)
		if got != String(envs[loc_name]):
			bad_env.append("%s '%s' != '%s'" % [loc_name, got, String(envs[loc_name])])
	var orphan := LocationData.new()
	orphan.location_name = "TEST Nowhere"
	if ContractTerrain.terrain_environment(orphan) != "":
		bad_env.append("orphan '%s' != ''" % ContractTerrain.terrain_environment(orphan))
	TestFixtures.check(res, "terrain_environment", bad_env.is_empty(),
		"7 environments as expected" if bad_env.is_empty() else ", ".join(bad_env))
	var expected: Dictionary = {
		"Aerdis": "Desert Plain 100, Cavern 5",
		"Umbra": "Cavern 100",
		"Rossade": "Arctic Mountain 100, Cavern 20",
		"Miliim": "Desert Plain 100",
		"Cyfrolaef": "Marsh 100",
		"Gledd Sea": "Shore 100",
		"Open Water": "Shore 100",
		"Yrspholahs": "Desert Plain 100",
		"Chwahwr": "Marsh 100",
		"Leonov's Rest": "Hills 100",
		"Bair Taiga": "Snowy Forest 100",
		"Tengoshi Forest": "Rain Forest 100",
		"Shadetrail": "Forest 100",
		"Lecaille's Ridge": "Arctic Mountain 100",
		"Spectral": "",
	}
	var bad: Array[String] = []
	for loc_name: String in expected:
		var loc: LocationData = ContractFixtures.location(loc_name)
		var got: String = ContractTerrain.weights_text(ContractTerrain.candidates(loc))
		if got != String(expected[loc_name]):
			bad.append("%s '%s' != '%s'" % [loc_name, got, String(expected[loc_name])])
	TestFixtures.check(res, "terrain_candidates", bad.is_empty(),
		"all %d locations map as expected" % expected.size() if bad.is_empty() else ", ".join(bad))
	var aerdis: LocationData = ContractFixtures.location("Aerdis")
	var sea: LocationData = ContractFixtures.location("Gledd Sea")
	var desc_a: String = ContractTerrain.describe(aerdis)
	var desc_b: String = ContractTerrain.describe(sea)
	TestFixtures.check(res, "terrain_describe",
		desc_a == "Desert: Desert Plain 100, Cavern 5" and desc_b == "Open Water: Shore 100",
		"Aerdis '%s' Gledd Sea '%s'" % [desc_a, desc_b])
	var cavern_envs: Dictionary = DataManager.get_area_by_name("Cavern").get("environments", {}) as Dictionary
	var tavern_envs: Dictionary = DataManager.get_area_by_name("Tavern").get("environments", {}) as Dictionary
	TestFixtures.check(res, "terrain_environments_parse",
		int(cavern_envs.get("cavern", 0)) == 100 and int(cavern_envs.get("mountain", 0)) == 20
			and tavern_envs.is_empty(),
		"cavern %s tavern %s" % [str(cavern_envs), str(tavern_envs)])


#Parent Area lists, nations, spanning terrain, the hosting rule and the Locations.tsv sanity rules.
static func _case_location_rows(res: Dictionary) -> void:
	var river: LocationData = ContractFixtures.location("Abbscurite Vein")
	var river_ok: bool = river != null and river.nations == ["Copari", "Suorr", "Kathaya"] \
		and river.parent != null and river.parent.location_name == "Copari"
	TestFixtures.check(res, "location_multi_nation_load", river_ok,
		"nations %s parent %s" % [str(river.nations) if river != null else "missing",
		river.parent.location_name if river != null and river.parent != null else "none"])
	var sea: LocationData = ContractFixtures.location("Gledd Sea")
	var open: LocationData = ContractFixtures.location(GenConstants.OPEN_WATER)
	var open_ok: bool = open != null and open.nations.is_empty() and open.parent == null \
		and open.environment == "Open Water" and open.hosts_contracts() and sea != null and sea.nations.is_empty() \
		and sea.parent == open and sea.environment == "Open Water"
	TestFixtures.check(res, "location_open_water_load", open_ok,
		"Open Water nations %s; Gledd Sea nations %s parent %s" % [str(open.nations) if open != null else "missing",
		str(sea.nations) if sea != null else "missing",
		sea.parent.location_name if sea != null and sea.parent != null else "none"])
	var held: Array[String] = []
	for loc_name: String in ["Buern", "Beldapor", "Kahfald Dungeons"]:
		var loc: LocationData = ContractFixtures.location(loc_name)
		held.append("%s=%s" % [loc_name, "/".join(PackedStringArray(loc.nations)) if loc != null else "missing"])
	TestFixtures.check(res, "location_nations_single", ", ".join(PackedStringArray(held))
		== "Buern=Buern, Beldapor=Buern, Kahfald Dungeons=Kathaya", ", ".join(PackedStringArray(held)))
	var envs: Dictionary = {"Gledd Sea": "Open Water", "Marric Sea": "Open Water", "Petalshore": "Desert",
		"Bair Taiga": "Snowy Forest", "Cathistii": "Desert", "Rossade": "Mountain", "Kuzeylkovan": "Mountain/Plain",
		"Abbscurite Vein": "Plain/Volcanic/Desert", "Yrspholahs": "Chaos Ruin", "Effarswyd": "Valley"}
	var bad_env: Array[String] = []
	for loc_name: String in envs:
		var got: String = ContractTerrain.env_text(ContractFixtures.location(loc_name))
		if got != String(envs[loc_name]):
			bad_env.append("%s '%s' != '%s'" % [loc_name, got, String(envs[loc_name])])
	var lone := LocationData.new()
	lone.location_name = "TEST Lake"
	lone.environment = ContractTerrain.WATER
	lone.parent = ContractFixtures.location("Aerdis")
	if ContractTerrain.env_text(lone) != "Desert":
		bad_env.append("parent walk '%s' != 'Desert'" % ContractTerrain.env_text(lone))
	TestFixtures.check(res, "terrain_environments_spanning", bad_env.is_empty(),
		"%d locations resolve as expected" % (envs.size() + 1) if bad_env.is_empty() else ", ".join(bad_env))
	var span: String = ContractTerrain.weights_text(ContractTerrain.candidates(ContractFixtures.location("Kuzeylkovan")))
	TestFixtures.check(res, "terrain_candidates_spanning", span == "Desert Plain 100, Arctic Mountain 83, Cavern 17", span)
	var hosts: Array[String] = []
	for loc_name: String in ["Aerdis", "Beldapor", "Gledd Sea", "Open Water", "Bair Taiga", "Mlinzjia", "Umbra", "Spectral",
			"Kahfald Dungeons", "Austyg Catacombs"]:
		var loc: LocationData = ContractFixtures.location(loc_name)
		if loc != null and loc.hosts_contracts():
			hosts.append(loc_name)
	var static_ok: bool = LocationData.type_hosts("Area", "Water") and LocationData.type_hosts("Settlement", "Cavern") \
		and not LocationData.type_hosts("Area", "Cavern") and not LocationData.type_hosts("Area", "Dungeon") \
		and not LocationData.type_hosts("Domain", "Sky") and not LocationData.type_hosts("", "Plain")
	TestFixtures.check(res, "location_hosting_rule", static_ok
		and ", ".join(PackedStringArray(hosts)) == "Aerdis, Beldapor, Gledd Sea, Open Water, Bair Taiga, Mlinzjia",
		"hosts %s; static %s" % [", ".join(PackedStringArray(hosts)), str(static_ok)])
	_check_locations_sheet(res)


const SPECIAL_ENVIRONMENTS: Array[String] = ["Open Water", "Hill", "Cliff", "Wasteland", "Valley", "Chaos Ruin",
	"Waterlogged Chaos Ruin", "Haunted Forest", "Snowy Forest", "Rain Forest"]
const BASE_ENVIRONMENTS: Array[String] = ["Desert", "Forest", "Marsh", "Mountain", "Plain", "Snowy", "Volcanic",
	"Water", "Urban", "Sky", "Cavern", "Dungeon"]
const LOCATION_TYPES: Array[String] = ["Country", "Domain", "Settlement", "Area"]
#Parent Area roots that are not Locations.tsv rows.
const LOCATION_ROOTS: Array[String] = ["Elzveir", "Intradomain"]


static func _check_locations_sheet(res: Dictionary) -> void:
	var rows: Array[PackedStringArray] = TsvReader.load_tsv("res://TSVs/Locations.tsv")
	var names: Dictionary = {}
	var dups: Array[String] = []
	for i: int in range(1, rows.size()):
		var loc_name: String = TsvReader.row_get(rows[i], 1)
		if loc_name == "":
			continue
		if names.has(loc_name):
			dups.append(loc_name)
		names[loc_name] = true
	var bad: Array[String] = []
	for i: int in range(1, rows.size()):
		var row: PackedStringArray = rows[i]
		var loc_name: String = TsvReader.row_get(row, 1)
		if loc_name == "":
			continue
		if not LOCATION_TYPES.has(TsvReader.row_get(row, 23)):
			bad.append("%s type '%s'" % [loc_name, TsvReader.row_get(row, 23)])
		var env: String = TsvReader.row_get(row, 24)
		if not BASE_ENVIRONMENTS.has(env) and not SPECIAL_ENVIRONMENTS.has(env):
			bad.append("%s environment '%s'" % [loc_name, env])
		var parents: Array[String] = TsvReader.split_field(TsvReader.row_get(row, 21))
		parents.append_array(TsvReader.split_field(TsvReader.row_get(row, 22)))
		for parent_name: String in parents:
			if not names.has(parent_name) and not LOCATION_ROOTS.has(parent_name):
				bad.append("%s parent '%s'" % [loc_name, parent_name])
	TestFixtures.check(res, "locations_sheet_rows", bad.is_empty() and dups.is_empty() and names.size() >= 250,
		"%d names; %s; duplicates %s" % [names.size(), ", ".join(PackedStringArray(bad.slice(0, 6))) if not bad.is_empty()
		else "types, environments and parents known", ", ".join(PackedStringArray(dups)) if not dups.is_empty() else "none"])
	_check_open_water_rows(res, rows)
	_check_special_environments(res, names)


#Every Open Water child names Open Water alone as its parent, has no Sub-Parent and loads with no nations.
static func _check_open_water_rows(res: Dictionary, rows: Array[PackedStringArray]) -> void:
	var children: Array[String] = []
	var bad: Array[String] = []
	for i: int in range(1, rows.size()):
		var row: PackedStringArray = rows[i]
		var parents: Array[String] = TsvReader.split_field(TsvReader.row_get(row, 21))
		if not parents.has(GenConstants.OPEN_WATER):
			continue
		var loc_name: String = TsvReader.row_get(row, 1)
		children.append(loc_name)
		var loc: LocationData = ContractFixtures.location(loc_name)
		if parents.size() != 1 or TsvReader.row_get(row, 22) != "" or TsvReader.row_get(row, 24) != "Open Water" \
				or loc == null or not loc.nations.is_empty() or GenLocation.country_of(loc_name) != GenConstants.OPEN_WATER:
			bad.append(loc_name)
	TestFixtures.check(res, "locations_open_water_children", bad.is_empty() and children.size() >= 8
		and children.has("Gledd Sea") and children.has("Rossian Channel") and not children.has("Petalshore"),
		"%d children; bad %s" % [children.size(), ", ".join(PackedStringArray(bad)) if not bad.is_empty() else "none"])


#Each special Environment is used, routes to its own drawable Area row and maps to a base family.
static func _check_special_environments(res: Dictionary, names: Dictionary) -> void:
	var bad: Array[String] = []
	for env: String in SPECIAL_ENVIRONMENTS:
		var routed: bool = false
		for area: Dictionary in DataManager.areas_pool:
			if ContractTerrain.drawable(area) \
					and int((area.get("environments", {}) as Dictionary).get(env.to_lower(), 0)) > 0:
				routed = true
		var used: bool = false
		for loc_name: String in names:
			var loc: LocationData = ContractFixtures.location(loc_name)
			if loc != null and loc.environment == env and loc.hosts_contracts() and ContractTerrain.has_terrain(loc):
				used = true
				break
		if not routed or not used:
			bad.append("%s routed %s used %s" % [env, str(routed), str(used)])
	var base: Array[String] = []
	for env: String in ["Hill", "Valley", "Cliff", "Wasteland", "Chaos Ruin", "Waterlogged Chaos Ruin",
			"Haunted Forest", "Snowy Forest", "Rain Forest", "Open Water", "Desert", " Urban "]:
		base.append(LocationData.base_environment(env))
	var base_ok: bool = base == ["Plain", "Plain", "Mountain", "Desert", "Desert", "Marsh", "Forest", "Forest", "Forest",
		"Water", "Desert", "Urban"]
	var avala_present: bool = names.has("Avala's Rest")
	TestFixtures.check(res, "locations_special_environments", bad.is_empty() and base_ok and avala_present,
		"%s; base %s; Avala's Rest %s" % [", ".join(PackedStringArray(bad)) if not bad.is_empty() else "all routed and used",
		str(base), str(avala_present)])


static func _terrain_odds(entries: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Array in entries:
		out.append({"area": String(entry[0]), "percent": int(entry[1])})
	return out


static func _case_terrain_odds(res: Dictionary) -> void:
	var parsed: Array[Dictionary] = ContractTerrain.parse_odds("Cavern 15, Desert Plain 5")
	var parse_ok: bool = parsed.size() == 2 \
		and String(parsed[0]["area"]) == "Cavern" and int(parsed[0]["percent"]) == 15 \
		and String(parsed[1]["area"]) == "Desert Plain" and int(parsed[1]["percent"]) == 5 \
		and ContractTerrain.parse_odds("").is_empty()
	var bare: Array[Dictionary] = ContractTerrain.parse_odds("Cavern")
	var junk: Array[Dictionary] = ContractTerrain.parse_odds("Cavern x")
	parse_ok = parse_ok and bare.size() == 1 and String(bare[0]["area"]) == "Cavern" \
		and int(bare[0]["percent"]) == -1 and junk.size() == 1 \
		and String(junk[0]["area"]) == "Cavern x" and int(junk[0]["percent"]) == -1
	TestFixtures.check(res, "odds_parse", parse_ok, "parsed %s bare %s junk %s" % [str(parsed), str(bare), str(junk)])
	var military: ContractData = ContractLibrary.contract_type("Military")
	var built_ok: bool = military != null and military.terrain_odds.size() == 1 \
		and String(military.terrain_odds[0]["area"]) == "Cavern" \
		and int(military.terrain_odds[0]["percent"]) == 15
	TestFixtures.check(res, "odds_built", built_ok,
		"odds %s" % ("null" if military == null else str(military.terrain_odds)))
	var probe := ContractData.new()
	probe.contract_type = "TEST Odds"
	probe.terrain_odds = _terrain_odds([["Nowhere", 10], ["Cavern", 0], ["Tavern", 50]])
	var warnings: Array[String] = ContractDataValidator.validate_contract(probe, {"_row": 99})
	var odds_warnings: int = TestFixtures.count_lines(warnings, "column Terrain Odds")
	TestFixtures.check(res, "odds_validator", odds_warnings == 2 and warnings.size() == 2,
		"%d Terrain Odds warning(s) of %d" % [odds_warnings, warnings.size()])
	var rossade: LocationData = ContractFixtures.location("Rossade")
	var forced := ContractData.new()
	forced.contract_type = "TEST Forced"
	forced.terrain_odds = _terrain_odds([["Cavern", 100]])
	var open_odds := ContractData.new()
	open_odds.contract_type = "TEST Open"
	open_odds.terrain_odds = _terrain_odds([["Desert Plain", 100]])
	var cavern_hits: int = 0
	var plain_hits: int = 0
	for _i: int in range(50):
		if String((ContractTerrain.draw(rossade, forced)["area"] as Dictionary).get("name", "")) == "Cavern":
			cavern_hits += 1
		if String((ContractTerrain.draw(rossade, open_odds)["area"] as Dictionary).get("name", "")) == "Desert Plain":
			plain_hits += 1
	var skirmish: EventData = ContractLibrary.event("Assist with the Skirmish")
	var field: BattlefieldArea = ContractTerrain.field_for(skirmish, rossade, 3, 3, forced)
	TestFixtures.check(res, "odds_force", cavern_hits == 50 and plain_hits == 50 and field.is_cavern,
		"cavern %d/50 plain %d/50 field %s" % [cavern_hits, plain_hits, field.area_name])
	var no_odds := ContractData.new()
	no_odds.contract_type = "TEST None"
	var off_pool: String = ""
	for _i: int in range(50):
		var drawn: String = String((ContractTerrain.draw(rossade, no_odds)["area"] as Dictionary).get("name", ""))
		if drawn != "Arctic Mountain" and drawn != "Cavern":
			off_pool = drawn
			break
	TestFixtures.check(res, "odds_none", off_pool == "",
		"50 draws in pool" if off_pool == "" else "drew %s" % off_pool)
	var caverns: int = 0
	for _i: int in range(300):
		if String((ContractTerrain.draw(rossade, null)["area"] as Dictionary).get("name", "")) == "Cavern":
			caverns += 1
	var share: float = float(caverns) / 3.0
	TestFixtures.check(res, "draw_statistics", share >= 5.0 and share <= 35.0,
		"cavern share %.1f%% of 300 draws" % share)


static func _split_probe(entries: Array) -> ContractData:
	var probe := ContractData.new()
	probe.contract_type = "TEST Split"
	probe.terrain_odds = _terrain_odds(entries)
	return probe


#400 draws of probe at loc: forced hits per area name, "_pool" location draws in the pool, "_off" the rest.
static func _split_counts(loc: LocationData, probe: ContractData) -> Dictionary:
	var counts: Dictionary = {"_pool": 0, "_off": 0, "_hows": []}
	for _i: int in range(400):
		var drawn: Dictionary = ContractTerrain.draw(loc, probe)
		var name: String = String((drawn["area"] as Dictionary).get("name", ""))
		var how: String = String(drawn["how"])
		if how.find(" odds (") >= 0:
			counts[name] = int(counts.get(name, 0)) + 1
			(counts["_hows"] as Array).append(how)
		elif name == "Arctic Mountain" or name == "Cavern":
			counts["_pool"] = int(counts["_pool"]) + 1
		else:
			counts["_off"] = int(counts["_off"]) + 1
	return counts


#Area names of 20 draws at loc after seed(4242).
static func _seeded_names(loc: LocationData, probe: ContractData) -> Array[String]:
	var out: Array[String] = []
	seed(4242)
	for _i: int in range(20):
		out.append(String((ContractTerrain.draw(loc, probe)["area"] as Dictionary).get("name", "")))
	return out


static func _odds_warnings_of(entries: Array) -> Array[String]:
	var out: Array[String] = []
	for text: String in ContractDataValidator.validate_contract(_split_probe(entries), {"_row": 99}):
		if text.find("column Terrain Odds") >= 0:
			out.append(text)
	return out


static func _case_one_roll(res: Dictionary) -> void:
	var rossade: LocationData = ContractFixtures.location("Rossade")
	var full: Dictionary = _split_counts(rossade, _split_probe([["Cavern", 15], ["Dungeon", 85]]))
	var full_cavern: int = int(full.get("Cavern", 0))
	var full_dungeon: int = int(full.get("Dungeon", 0))
	var full_hows_ok: bool = true
	for how: String in full["_hows"]:
		if how.find("(Dungeon") >= 0 and how != "TEST Split odds (Dungeon 85)":
			full_hows_ok = false
	TestFixtures.check(res, "one_roll_full", full_cavern + full_dungeon == 400 and full_cavern >= 24
		and full_cavern <= 96 and full_hows_ok, "cavern %d dungeon %d hows ok %s" % [full_cavern, full_dungeon,
		str(full_hows_ok)])
	var clipped: Dictionary = _split_counts(rossade, _split_probe([["Cavern", 15], ["Dungeon", 100]]))
	var clipped_cavern: int = int(clipped.get("Cavern", 0))
	var clipped_forced: int = clipped_cavern + int(clipped.get("Dungeon", 0))
	TestFixtures.check(res, "one_roll_clipped", clipped_forced == 400 and clipped_cavern >= 24 and clipped_cavern <= 96,
		"forced %d cavern %d" % [clipped_forced, clipped_cavern])
	var rest: Dictionary = _split_counts(rossade, _split_probe([["Dungeon", 30]]))
	var rest_dungeon: int = int(rest.get("Dungeon", 0))
	TestFixtures.check(res, "one_roll_remainder", rest_dungeon >= 74 and rest_dungeon <= 166
		and rest_dungeon + int(rest["_pool"]) == 400, "dungeon %d pool %d off %d" % [rest_dungeon, int(rest["_pool"]),
		int(rest["_off"])])
	var invalid: Dictionary = _split_counts(rossade, _split_probe([[NO_AREA, 50], ["Dungeon", 50]]))
	var invalid_dungeon: int = int(invalid.get("Dungeon", 0))
	TestFixtures.check(res, "one_roll_invalid_range", int(invalid.get(NO_AREA, 0)) == 0 and invalid_dungeon >= 150
		and invalid_dungeon <= 250 and invalid_dungeon + int(invalid["_pool"]) == 400,
		"invalid %d dungeon %d pool %d off %d" % [int(invalid.get(NO_AREA, 0)), invalid_dungeon, int(invalid["_pool"]),
		int(invalid["_off"])])
	var past: Dictionary = _split_counts(rossade, _split_probe([["Dungeon", 100], ["Cavern", 50]]))
	TestFixtures.check(res, "one_roll_past_full", int(past.get("Dungeon", 0)) == 400 and int(past.get("Cavern", 0)) == 0,
		"dungeon %d cavern %d" % [int(past.get("Dungeon", 0)), int(past.get("Cavern", 0))])
	#A percent below 1 takes no range; the builder cannot store 0.
	var zero: Dictionary = _split_counts(rossade, _split_probe([["Cavern", 0], ["Dungeon", 100]]))
	TestFixtures.check(res, "one_roll_zero_share", int(zero.get("Dungeon", 0)) == 400,
		"dungeon %d of 400" % int(zero.get("Dungeon", 0)))
	var plain: Array[String] = _seeded_names(rossade, null)
	var no_roll_ok: bool = true
	var no_roll_why: String = "all equal"
	for entries: Array in [[[NO_AREA, 50]], [["Cavern", 0]], [["Cavern", -1]]]:
		var names: Array[String] = _seeded_names(rossade, _split_probe(entries))
		if not TestFixtures.same_text(names, plain):
			no_roll_ok = false
			no_roll_why = "%s drew %s, null drew %s" % [str(entries), str(names), str(plain)]
	TestFixtures.check(res, "one_roll_no_valid_no_roll", no_roll_ok, no_roll_why)
	var split: ContractData = _split_probe([["Cavern", 15], ["Dungeon", 85]])
	var single_ok: int = 0
	for s: int in range(4243, 4263):
		seed(s)
		ContractTerrain.draw(rossade, split)
		var a: int = randi()
		seed(s)
		randi_range(1, 100)
		if randi() == a:
			single_ok += 1
	TestFixtures.check(res, "one_roll_single_call", single_ok == 20, "%d of 20 seeds made one call" % single_ok)
	var past_warnings: Array[String] = _odds_warnings_of([["Dungeon", 100], ["Cavern", 50]])
	TestFixtures.check(res, "odds_validator_past_full", past_warnings.size() == 1
		and past_warnings[0].find("Cavern never draws") >= 0, str(past_warnings))
	var dup_warnings: Array[String] = _odds_warnings_of([["Cavern", 10], ["Cavern", 20]])
	TestFixtures.check(res, "odds_validator_duplicate", dup_warnings.size() == 1
		and dup_warnings[0].find("duplicate area Cavern") >= 0, str(dup_warnings))
	_case_odds_tag(res, rossade)
	randomize()


#An Environments tag in Terrain Odds draws among the tagged rows by tag weight (Desert: Desert Plain 100, Cavern 5);
#an Area Name wins over a tag of the same name, and a name that is neither a row nor a tag still warns.
static func _case_odds_tag(res: Dictionary, loc: LocationData) -> void:
	seed(4242)
	var counts: Dictionary = _split_counts(loc, _split_probe([["Desert", 50], ["Forest", 50]]))
	var desert: Dictionary = {}
	var forest: Dictionary = {}
	var bad_hows: Array[String] = []
	for how: String in counts["_hows"]:
		var tag_at: int = how.find(" 50 via Desert: ")
		if tag_at >= 0:
			var name: String = how.substr("TEST Split odds (".length(), tag_at - "TEST Split odds (".length())
			desert[name] = int(desert.get(name, 0)) + 1
			if how != "TEST Split odds (%s 50 via Desert: Desert Plain 100, Cavern 5)" % name:
				bad_hows.append(how)
		elif how.ends_with(" 50)") and how.find(" via ") < 0:
			var row: String = how.trim_prefix("TEST Split odds (").trim_suffix(" 50)")
			forest[row] = int(forest.get(row, 0)) + 1
		else:
			bad_hows.append(how)
	var desert_hits: int = 0
	for hits: int in desert.values():
		desert_hits += hits
	var forest_hits: int = 0
	for hits: int in forest.values():
		forest_hits += hits
	var plain_hits: int = int(desert.get("Desert Plain", 0))
	var cavern_hits: int = int(desert.get("Cavern", 0))
	TestFixtures.check(res, "odds_tag_draw", desert_hits >= 160 and desert_hits <= 240
		and desert_hits + forest_hits == 400, "desert-tagged %d forest %d of 400" % [desert_hits, forest_hits])
	TestFixtures.check(res, "odds_tag_weighted", plain_hits * 2 > desert_hits and cavern_hits >= 1 and cavern_hits <= 30
		and plain_hits + cavern_hits == desert_hits, "desert draws %s" % str(desert))
	var forest_rows_ok: bool = not forest.is_empty()
	for row: String in forest:
		if row != "Forest" and row != "Haunted Forest":
			forest_rows_ok = false
	TestFixtures.check(res, "odds_tag_row_wins", forest_rows_ok, "forest draws %s" % str(forest))
	TestFixtures.check(res, "odds_tag_how", bad_hows.is_empty(), "%d bad: %s" % [bad_hows.size(),
		str(bad_hows.slice(0, 3))])
	var tag_warnings: Array[String] = _odds_warnings_of([["Desert", 50], ["Forest", 50]])
	var sky_warnings: Array[String] = _odds_warnings_of([["Sky", 10]])
	TestFixtures.check(res, "odds_tag_validator", tag_warnings.is_empty() and sky_warnings.size() == 1
		and sky_warnings[0].find("unknown area Sky") >= 0, "tag %s sky %s" % [str(tag_warnings), str(sky_warnings)])


static func _case_field_for(res: Dictionary) -> void:
	var aerdis: LocationData = ContractFixtures.location("Aerdis")
	var austyg: LocationData = ContractFixtures.location("Austyg")
	var cathistii: LocationData = ContractFixtures.location("Cathistii")
	var brawl: EventData = ContractLibrary.event("Tavern Brawl")
	var skirmish: EventData = ContractLibrary.event("Assist with the Skirmish")
	var umbra: LocationData = ContractFixtures.location("Umbra")
	var plain_odds := ContractData.new()
	plain_odds.contract_type = "TEST Plain"
	plain_odds.terrain_odds = _terrain_odds([["Desert Plain", 100]])
	var cavern_odds := ContractData.new()
	cavern_odds.contract_type = "TEST Cavern"
	cavern_odds.terrain_odds = _terrain_odds([["Cavern", 100]])
	var interior: BattlefieldArea = ContractTerrain.field_for(brawl, aerdis, 3, 3)
	TestFixtures.check(res, "field_for_interior", interior.is_interior_map and interior.area_name == "Tavern",
		"interior %s area %s" % [str(interior.is_interior_map), interior.area_name])
	var forced_plain: BattlefieldArea = ContractTerrain.field_for(skirmish, aerdis, 3, 3, plain_odds)
	TestFixtures.check(res, "field_for_forced_plain",
		not forced_plain.is_interior_map and not forced_plain.is_cavern
			and forced_plain.area_name == "Desert Plain",
		"interior %s cavern %s area %s" % [str(forced_plain.is_interior_map),
			str(forced_plain.is_cavern), forced_plain.area_name])
	var forced_cavern: BattlefieldArea = ContractTerrain.field_for(skirmish, austyg, 3, 3, cavern_odds)
	TestFixtures.check(res, "field_for_forced_cavern", forced_cavern.is_cavern,
		"cavern %s area %s" % [str(forced_cavern.is_cavern), forced_cavern.area_name])
	var cavern_place: BattlefieldArea = ContractTerrain.field_for(skirmish, umbra, 3, 3)
	TestFixtures.check(res, "field_for_cavern_location", cavern_place.is_cavern,
		"cavern %s area %s" % [str(cavern_place.is_cavern), cavern_place.area_name])
	var parent: BattlefieldArea = ContractTerrain.field_for(skirmish, cathistii, 3, 3, plain_odds)
	TestFixtures.check(res, "field_for_parent_environment", parent.area_name == "Desert Plain",
		"area %s" % parent.area_name)
