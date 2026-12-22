class_name ContractTerrain

#Picks the Areas.tsv row an event fights on: the Cavern or Interior map rule, else the contract
#Terrain Odds, else a weighted draw over the Area rows naming the location's Environment.

const INTERIOR_PREFIX := "Interior:"
const CAVERN := "Cavern"
const DUNGEON := "Dungeon"
const URBAN := "Urban"
#Water fights on its nations' land and Open Water on the Shore row until ship battles exist.
const WATER := "Water"
const MAX_PARENT_HOPS := 8
#Location Types that are also Knowledge names (area_knowledges).
const CITY_LAYERS: Array[String] = ["Undercity", "Uppercity"]

#The text of the last field_for pick, for the contract log.
static var last_draw: String = ""


#The first of terrain_environments(), or "".
static func terrain_environment(loc: LocationData) -> String:
	var envs: Array[String] = terrain_environments(loc)
	return envs[0] if not envs.is_empty() else ""


#The location's own Environment unless blank, Urban or Water; else the distinct ones of its nations; else up the parents.
static func terrain_environments(loc: LocationData) -> Array[String]:
	var out: Array[String] = []
	if loc == null:
		return out
	var own: String = loc.environment.strip_edges()
	if _routes(own):
		out.append(own)
		return out
	for nation_name: String in loc.nations:
		if nation_name == loc.location_name:
			continue
		var env: String = _walk(DataManager.locations.get(nation_name, null) as LocationData)
		if env != "" and not out.has(env):
			out.append(env)
	if out.is_empty():
		var env: String = _walk(loc.parent)
		if env != "":
			out.append(env)
	return out


#Knowledges every check at loc gains: the Country up the parent chain (else the listed nations), the geography (Urban
#when the nearest set Environment is Urban, else terrain_environment), and Undercity or Uppercity when any location in
#the chain has that Location Type. Only names in the Knowledges catalogue are kept.
static func area_knowledges(loc: LocationData) -> Array[String]:
	var found: Array[String] = []
	if loc == null:
		return found
	var nation: String = ""
	var nearest_env: String = ""
	var node: LocationData = loc
	for _hop: int in range(MAX_PARENT_HOPS + 1):
		if node == null:
			break
		if nation == "" and node.location_type == ContractDataValidator.NATION_TYPE:
			nation = node.location_name
		if nearest_env == "":
			nearest_env = node.environment.strip_edges()
		if CITY_LAYERS.has(node.location_type):
			found.append(node.location_type)
		node = node.parent
	var names: Array[String] = []
	if nation != "":
		names.append(nation)
	else:
		names.append_array(loc.nations)
	names.append(URBAN if nearest_env == URBAN else terrain_environment(loc))
	names.append_array(found)
	var out: Array[String] = []
	for knowledge: String in names:
		if knowledge != "" and not out.has(knowledge) and DataManager.knowledges.has(knowledge):
			out.append(knowledge)
	return out


static func _routes(env: String) -> bool:
	return env != "" and env != URBAN and env != WATER


static func _walk(start: LocationData) -> String:
	var node: LocationData = start
	for _hop: int in range(MAX_PARENT_HOPS):
		if node == null:
			break
		var env: String = node.environment.strip_edges()
		if _routes(env):
			return env
		node = node.parent
	return ""


#Exterior, Cavern and Dungeon Area rows naming those Environments with a weight above 0, in sheet order; with more than one
#Environment each is scaled to a total of 100 before the sum.
static func candidates(loc: LocationData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var envs: Array[String] = terrain_environments(loc)
	if envs.is_empty():
		return out
	var drawn: Array[Dictionary] = []
	for area: Dictionary in DataManager.areas_pool:
		if drawable(area):
			drawn.append(area)
	var sums: Array[int] = []
	sums.resize(drawn.size())
	sums.fill(0)
	for env_name: String in envs:
		var env: String = env_name.to_lower()
		var total: int = 0
		for area: Dictionary in drawn:
			total += maxi(0, int((area.get("environments", {}) as Dictionary).get(env, 0)))
		if total <= 0:
			continue
		for i: int in range(drawn.size()):
			var weight: int = maxi(0, int((drawn[i].get("environments", {}) as Dictionary).get(env, 0)))
			sums[i] += weight if envs.size() == 1 else roundi(weight * 100.0 / total)
	for i: int in range(drawn.size()):
		if sums[i] > 0:
			out.append({"area": drawn[i], "weight": sums[i]})
	return out


#Drawable Area rows whose Environments column gives the tag a weight above 0, in sheet order.
static func tagged(tag: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var key: String = tag.strip_edges().to_lower()
	if key == "":
		return out
	for area: Dictionary in DataManager.areas_pool:
		var weight: int = maxi(0, int((area.get("environments", {}) as Dictionary).get(key, 0)))
		if weight > 0 and drawable(area):
			out.append({"area": area, "weight": weight})
	return out


#One weighted pick over [{"area", "weight"}]; the last row when the roll runs past the sum.
static func _pick(list: Array[Dictionary]) -> Dictionary:
	var total: int = 0
	for entry: Dictionary in list:
		total += int(entry["weight"])
	var roll: int = randi_range(1, total)
	for entry: Dictionary in list:
		roll -= int(entry["weight"])
		if roll <= 0:
			return entry["area"] as Dictionary
	return list[list.size() - 1]["area"] as Dictionary


static func has_terrain(loc: LocationData) -> bool:
	return not candidates(loc).is_empty()


#Only Exterior, Cavern and Dungeon rows take part in location draws; Terrain Odds may also force City and Interior rows.
static func drawable(area: Dictionary) -> bool:
	var area_type: String = String(area.get("type", ""))
	return area_type == "Exterior" or area_type == CAVERN or area_type == DUNGEON


#The rows a Terrain Odds entry may force.
static func odds_allowed(area: Dictionary) -> bool:
	var area_type: String = String(area.get("type", ""))
	return drawable(area) or area_type == "City" or area_type == "Interior"


static func describe(loc: LocationData) -> String:
	var list: Array[Dictionary] = candidates(loc)
	if list.is_empty():
		return "none"
	return "%s: %s" % [env_text(loc), weights_text(list)]


static func env_text(loc: LocationData) -> String:
	return "/".join(PackedStringArray(terrain_environments(loc)))


static func weights_text(list: Array[Dictionary]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for entry: Dictionary in list:
		parts.append("%s %d" % [String((entry["area"] as Dictionary).get("name", "")), int(entry["weight"])])
	return ", ".join(parts)


#Terrain Odds cell -> [{"area": String, "percent": int}]; a bad or missing number gives percent -1.
static func parse_odds(cell: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: String in TsvReader.split_field(cell):
		var parts: PackedStringArray = entry.split(" ", false)
		if parts.is_empty():
			continue
		var name: String = entry.strip_edges()
		var percent: int = -1
		if parts.size() > 1 and parts[parts.size() - 1].is_valid_int():
			percent = int(parts[parts.size() - 1])
			parts.remove_at(parts.size() - 1)
			name = " ".join(parts)
		out.append({"area": name, "percent": percent})
	return out


#One roll 1..100 over the Terrain Odds ranges in cell order; a roll on no drawable range goes to the location draw.
#An entry naming an Environments tag instead of an Area row draws among the tagged rows by their tag weight.
static func draw(loc: LocationData, contract: ContractData) -> Dictionary:
	if contract != null:
		var ranges: Array[Dictionary] = []
		var edge: int = 0
		for entry: Dictionary in contract.terrain_odds:
			var percent: int = int(entry.get("percent", -1))
			if percent < 1 or edge >= 100:
				continue
			var lo: int = edge + 1
			edge = mini(edge + mini(percent, 100), 100)
			var name: String = String(entry.get("area", ""))
			var forced: Dictionary = DataManager.get_area_by_name(name)
			if not forced.is_empty():
				if odds_allowed(forced):
					ranges.append({"lo": lo, "hi": edge, "areas": [{"area": forced, "weight": 1}], "percent": percent})
				continue
			var tags: Array[Dictionary] = tagged(name)
			if not tags.is_empty():
				ranges.append({"lo": lo, "hi": edge, "areas": tags, "percent": percent, "tag": name})
		if not ranges.is_empty():
			var odds_roll: int = randi_range(1, 100)
			for span: Dictionary in ranges:
				if odds_roll >= int(span["lo"]) and odds_roll <= int(span["hi"]):
					var pool: Array[Dictionary] = []
					pool.assign(span["areas"])
					var area: Dictionary = (pool[0]["area"] as Dictionary) if pool.size() == 1 else _pick(pool)
					var label: String = "%s %d" % [String(area.get("name", "")), int(span["percent"])]
					if span.has("tag"):
						label += " via %s: %s" % [String(span["tag"]), weights_text(pool)]
					return {"area": area, "how": "%s odds (%s)" % [contract.contract_type, label]}
	var list: Array[Dictionary] = candidates(loc)
	if list.is_empty():
		return {}
	return {"area": _pick(list), "how": "%s (%s)" % [env_text(loc), weights_text(list)]}


static func field_for(event: EventData, location: LocationData, size_a: int, size_b: int,
		contract: ContractData = null, min_cell_blocks: int = 0, max_footprint_b: int = 1,
		max_size_b: int = 0) -> BattlefieldArea:
	var ctx := GenerationContext.new()
	ctx.team_size_a = size_a
	ctx.team_size_b = size_b
	ctx.min_cell_blocks = min_cell_blocks
	ctx.max_footprint_b = max_footprint_b
	ctx.max_size_b = max_size_b
	if contract != null:
		ctx.difficulty = contract.difficulty
	var rule: String = event.map_rule if event != null else ""
	var area: Dictionary = {}
	if rule == DUNGEON or rule == CAVERN:
		area = DataManager.get_random_area(rule)
		last_draw = "%s via map rule" % rule
		return MapFactory.generate_random(null, ctx, rule, area)
	if rule.begins_with(INTERIOR_PREFIX):
		var name: String = rule.substr(INTERIOR_PREFIX.length()).strip_edges()
		area = DataManager.get_area_by_name(name)
		if area.is_empty():
			push_error("ContractTerrain: unknown interior area '%s'" % name)
			area = DataManager.get_random_area("Interior")
		last_draw = "%s via map rule" % String(area.get("name", name))
	else:
		var picked: Dictionary = draw(location, contract)
		if picked.is_empty():
			push_error("ContractTerrain: no terrain for location '%s'"
				% (location.location_name if location != null else ""))
			area = DataManager.get_random_area("Exterior")
			last_draw = "%s via fallback" % String(area.get("name", ""))
		else:
			area = picked["area"] as Dictionary
			last_draw = "%s via %s" % [String(area.get("name", "")), String(picked["how"])]
	return MapFactory.generate_random(null, ctx, str(area.get("type", "Exterior")), area)
