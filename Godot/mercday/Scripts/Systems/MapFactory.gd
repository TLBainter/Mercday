class_name MapFactory extends RefCounted

#Rolls a battlefield for an area and runs the generator that builds it.


#An empty area_data rolls one of area_type; a caller that already picked an area passes it in.
static func generate_random(config: BuildingConfig = null, context: GenerationContext = null, area_type: String = "Exterior", area_data: Dictionary = {}) -> BattlefieldArea:
	var f := BattlefieldArea.new()
	f.width  = randi_range(BattlefieldArea.MIN_DIM, BattlefieldArea.MAX_DIM)
	f.length = randi_range(BattlefieldArea.MIN_DIM, BattlefieldArea.MAX_DIM)
	f.height = randi_range(BattlefieldArea.MIN_DIM, BattlefieldArea.MAX_DIM)
	f.cover_amount = randi() % 5
	if area_data.is_empty():
		area_data = DataManager.get_random_area(area_type)
	f.area_name = area_data.get("name", "Unknown")
	var weights: Array = area_data.get("weights", [])
	var total_w: int = 0
	for w: int in weights:
		total_w += w
	var ctx: GenerationContext = context if context != null else GenerationContext.new()
	if _area_is(area_type, area_data, "City"):
		CityGenerator.generate(f, area_data, ctx)
		return f
	if _area_is(area_type, area_data, "Cavern"):
		var min_sz: int = int(area_data.get("min_size", 30))
		var max_sz: int = maxi(int(area_data.get("max_size", 45)), min_sz)
		f.is_cavern = true
		f.width = randi_range(min_sz, max_sz)
		f.length = randi_range(min_sz, max_sz)
		f.height = 20
		f.unevenness = 0
		CavernGenerator.generate(f, area_data, ctx)
		return _finish(f)
	if _area_is(area_type, area_data, "Dungeon"):
		f.unevenness = 6
		f.is_interior_map = true
		f.is_dungeon = true
		DungeonGenerator.generate(f, area_data, ctx)
		return _finish(f)
	if total_w == 0:
		f.unevenness = 6
		f.is_interior_map = true
		InteriorGenerator.generate_interior(f, area_data, ctx)
		return _finish(f)
	var roll: int = randi() % total_w
	var cum: int = 0
	f.unevenness = 0
	for i: int in range(weights.size()):
		cum += (weights[i] as int)
		if roll < cum:
			f.unevenness = i
			break
	_pick_spawn_centers(f, ctx)
	for _attempt: int in range(4):
		ExteriorGenerator.generate_cover(f, config)
		if ConnectivityVerifier.spawns_connected(f) and ExteriorGenerator.approach_zone_ok(f):
			break
	return _finish(f)


static func _area_is(area_type: String, area_data: Dictionary, kind: String) -> bool:
	return area_type == kind or str(area_data.get("type", "")) == kind


#Builds the stair and drop links of a generated map and hands the map back.
static func _finish(f: BattlefieldArea) -> BattlefieldArea:
	NavLinkBuilder.build_stair_links(f)
	NavLinkBuilder.build_drop_links(f)
	return f


static func _pick_spawn_centers(f: BattlefieldArea, ctx: GenerationContext) -> void:
	var max_team: int = maxi(ctx.team_size_a, ctx.team_size_b)
	f.spawn_radius = maxf(3.0, float(max_team))
	f.spawn_radius = maxf(f.spawn_radius, sqrt(float(f.width * f.length)) / 12.0)
	var side_a: int = randi() % 4
	var side_b: int = side_a ^ 1
	f.spawn_center_a = f.pick_side_center(side_a)
	f.spawn_center_b = f.pick_side_center(side_b)
	f.spawn_zone_a = f.build_spawn_zone(f.spawn_center_a)
	f.spawn_zone_b = f.build_spawn_zone(f.spawn_center_b)


#Appends a generation line to the log and prints the same text.
static func log_gen(f: BattlefieldArea, text: String) -> void:
	f.generation_log.append(text)
	print(text)


static func log_total(f: BattlefieldArea, total_ms: int) -> void:
	log_gen(f, "[GEN] TOTAL: %dms  -  %s" % [total_ms, BattlefieldRender.to_header_string(f)])
