class_name GuildHomeConsumerCases

#Home readers: distances, local contracts, the free permit and the home key follow the hall state.


static func run(res: Dictionary) -> void:
	GuildHallState.clear()
	var permits: Dictionary = LegalManager.permits.duplicate(true)
	var home_loc: int = LegalManager.home_location
	_case_anchor(res)
	_case_moved(res)
	GuildHallState.clear()
	LegalManager.permits = permits
	LegalManager.home_location = home_loc


static func _local_row() -> ContractData:
	var row: ContractData = ContractData.new()
	row.local = true
	return row


static func _ops_of(places: Array[Dictionary], name: String) -> bool:
	for place: Dictionary in places:
		if str(place["name"]) == name:
			return bool(place["ops"])
	return false


static func _case_anchor(res: Dictionary) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var local: Dictionary = GenLocation.pick(_local_row(), [], 0.0, 0.0, rng)
	TestFixtures.check(res, "an unplaced hall keeps the anchor distances",
		GenLocation.base_km("Kathaya") == 0 and GenLocation.base_km("Kahfald") == 0 and GenLocation.base_km("Suorr") > 0,
		"suorr %d" % GenLocation.base_km("Suorr"))
	TestFixtures.check(res, "an unplaced hall picks the anchor for a local contract",
		str(local["place"]) == "Kahfald" and str(local["country"]) == "Kahfald" and int(local["km"]) == 0, "%s" % [local])
	TestFixtures.check(res, "an unplaced hall keeps the anchor permit and home key",
		LegalManager.home_location == LegalManager.loc_id_of("Kathaya") and GameState.guild_home_key == &"kahfald",
		"loc %d key %s" % [LegalManager.home_location, GameState.guild_home_key])
	var none: Callable = func(_p: String) -> bool: return false
	var places: Array[Dictionary] = GenLocation.places(none, none)
	TestFixtures.check(res, "the anchor nation holds operations without a permit",
		_ops_of(places, "Kathaya") and not _ops_of(places, "Suorr"), "")
	TestFixtures.check(res, "the anchor name resolves to home", LocationPoint.resolve("Kahfald", rng).kind == &"home", "")
	var was: bool = Onboarding.enabled()
	Onboarding.set_enabled(false)
	GuildHallSetup.begin(null)
	var placed: Dictionary = GenLocation.pick(_local_row(), [], 0.0, 0.0, rng)
	var home_name: String = GuildHallState.place_name()
	TestFixtures.check(res, "the default game hall takes its own place name and local place, with the Kathaya permit",
		GuildHallState.is_placed() and home_name == "Hafna" and GenLocation.base_km("Kathaya") == 0
		and GenLocation.base_km(home_name) == 0 and GenLocation.base_km("Suorr") > 0 and str(placed["place"]) == home_name
		and int(placed["km"]) == 0 and LegalManager.home_location == LegalManager.home_location_id()
		and LegalManager.home_location == LegalManager.loc_id_of("Kathaya")
		and GameState.guild_home_key == StringName(home_name.to_lower()),
		"%s suorr %d loc %d %s" % [home_name, GenLocation.base_km("Suorr"), LegalManager.home_location, placed])
	Onboarding.set_enabled(was)
	GuildHallState.clear()


static func _case_moved(res: Dictionary) -> void:
	var site: Dictionary = GuildStateCases.test_site()
	if site.is_empty():
		TestFixtures.check(res, "the Suorr test site resolves", false, "no cidmolha settlement")
		return
	var kathaya_before: int = GenLocation.base_km("Kathaya")
	GuildHallState.place(site)
	var home_name: String = GuildHallState.place_name()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	TestFixtures.check(res, "a hall in Suorr measures distances from the new site",
		GenLocation.base_km("Suorr") == 0 and GenLocation.base_km("Kathaya") > 0 and kathaya_before == 0,
		"kathaya %d" % GenLocation.base_km("Kathaya"))
	var local: Dictionary = GenLocation.pick(_local_row(), [], 0.0, 0.0, rng)
	TestFixtures.check(res, "a hall in Suorr picks its own place for a local contract",
		str(local["place"]) == home_name and int(local["km"]) == 0 and home_name != "Kahfald", "%s" % [local])
	var suorr: int = LegalManager.loc_id_of("Suorr")
	TestFixtures.check(res, "the free operating permit moves with the hall",
		LegalManager.home_location == LegalManager.home_location_id() and LegalManager.home_location == suorr
		and LegalManager.ops_held_at("Suorr") and not LegalManager.has_permit(LegalManager.loc_id_of("Kathaya"),
		LegalManager.PERMIT_OPS), "loc %d suorr %d" % [LegalManager.home_location, suorr])
	var none: Callable = func(_p: String) -> bool: return false
	var places: Array[Dictionary] = GenLocation.places(none, none)
	TestFixtures.check(res, "the hall nation holds operations without a permit",
		_ops_of(places, "Suorr") and not _ops_of(places, "Kathaya"), "")
	var kahfald: ResolvedLocation = LocationPoint.resolve("Kahfald", rng)
	TestFixtures.check(res, "the anchor name resolves to its settlement once the hall stands elsewhere",
		kahfald != null and kahfald.kind == &"settlement" and LocationPoint.resolve(home_name, rng).kind == &"home", "")
	TestFixtures.check(res, "the home key names the hall place",
		GameState.guild_home_key == StringName(home_name.to_lower()), String(GameState.guild_home_key))
	GuildHallState.clear()
	TestFixtures.check(res, "clearing the hall returns the permit and distances to the anchor",
		LegalManager.home_location == LegalManager.loc_id_of("Kathaya") and GenLocation.base_km("Kathaya") == 0
		and LegalManager.ops_held_at("Kathaya"), "loc %d" % LegalManager.home_location)
