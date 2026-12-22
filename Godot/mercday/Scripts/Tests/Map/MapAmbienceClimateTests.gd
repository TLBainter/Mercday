class_name MapAmbienceClimateTests extends RefCounted
#Map ambience against the climate: a coast category region far from the sea, snow at and under freezing held within Snow
#Band C, the snow state across a season change and the Vaernebo snow plain emitters by day and night in every season.
#Runs inside MapAmbienceTests.

const LANDING: String = "leonovs_landing"
#Snow plain under terrace Mountain Level in Leonov's Landing, east of Kale Vidneku.
const LANDING_AT: Vector2 = Vector2(1400, 740)
#[season, day of year]
const SEASONS: Array = [["spring", 45], ["summer", 135], ["autumn", 225], ["winter", 285]]
const DAY_HOUR: int = 13
const NIGHT_HOUR: int = 1
const COLD_LAT: float = 89.0
const WARM_LAT: float = 22.0
const SWING_LAT: float = 50.0


static func run(res: Dictionary, table: MapAmbienceTable) -> void:
	_case_freeze(res)
	_case_context_sweep(res, table)
	if not MapData.has_bake():
		TestFixtures.skip(res, "ambience against the baked climate", "no map bake")
		return
	_case_coast_region(res)
	_case_season_cache(res)
	_case_vaernebo(res, table)


static func minute_at(day: int, hour: int) -> int:
	return day * TrynnCalendar.MINUTES_PER_DAY + hour * TrynnCalendar.MINUTES_PER_HOUR


static func _grid_climate(lat: float) -> MapClimate:
	return MapClimate.from_grids(1, 1, MapRegionWeather.load_default(), lat, lat)


static func _case_freeze(res: Dictionary) -> void:
	var cold: MapClimate = _grid_climate(COLD_LAT)
	var warm: MapClimate = _grid_climate(WARM_LAT)
	cold.set_time(minute_at(285, NIGHT_HOUR))
	warm.set_time(minute_at(135, DAY_HOUR))
	var c: MapAmbienceClassifier = MapAmbienceClassifier.new()
	var p: Vector2 = Vector2(10, 10)
	c.set_climate(cold)
	var frozen: bool = c.freezing(p)
	c.set_climate(warm)
	var thawed: bool = not c.freezing(p)
	var bare: MapAmbienceClassifier = MapAmbienceClassifier.new()
	TestFixtures.check(res, "a freezing climate cell reads freezing, a warm one does not, and none without a climate",
		frozen and thawed and not bare.freezing(p),
		"cold %.1f warm %.1f" % [cold.temperature(0), warm.temperature(0)])
	var band: float = MapAmbienceTuning.shared().snow_band_c
	var held: bool = MapAmbienceClassifier.snow_state(true, band * 0.9)
	held = held and not MapAmbienceClassifier.snow_state(false, -band * 0.9)
	var turned: bool = MapAmbienceClassifier.snow_state(false, -band * 1.1)
	turned = turned and not MapAmbienceClassifier.snow_state(true, band * 1.1)
	TestFixtures.check(res, "snow holds its state within the band around freezing and turns past it", held and turned,
		"held %s turned %s" % [held, turned])
	if not MapData.has_bake():
		return
	var plain: Vector2 = _point_of_class("prairie")
	c = MapAmbienceClassifier.load_default(cold)
	var snowy: String = c.land_class(plain)
	c.set_climate(warm)
	var grassy: String = c.land_class(plain)
	TestFixtures.check(res, "prairie ground is snow under freezing and prairie when warm",
		plain.x >= 0.0 and snowy == "snow" and grassy == "prairie", "%s %s %s" % [plain, snowy, grassy])


#Every pick of every class and nation, by day and night, on warm and cold cells, suits the context: cold cells never play
#a Warm row, no row marked for the other half of the day plays, and a class with no row for a context is left blank.
static func _case_context_sweep(res: Dictionary, table: MapAmbienceTable) -> void:
	var nations: Dictionary = {0: true}
	for row: Dictionary in table.rows:
		nations[int(row["nation"])] = true
	var warm_on_cold: Array[String] = []
	var wrong_half: Array[String] = []
	var empty: Array[String] = []
	var picks: int = 0
	for cls: String in table.classes():
		for nation: int in nations:
			for cold: bool in [false, true]:
				for night: bool in [false, true]:
					var rows: Array[Dictionary] = table.pick(cls, nation, PackedStringArray(), night, &"", cold)
					picks += 1
					var tag: String = "%s/%d/%s/%s" % [cls, nation, "cold" if cold else "warm", "night" if night else "day"]
					for row: Dictionary in rows:
						if cold and int(row["climate"]) == 0:
							warm_on_cold.append(tag)
						if int(row["night"]) == int(not night):
							wrong_half.append(tag)
					if rows.is_empty() and not MapAmbienceTable.rows_suit(table.rows, night, cold):
						empty.append(tag)
	TestFixtures.check(res, "cold cells never pick a warm-night or day-life loop", warm_on_cold.is_empty(),
		TestFixtures.detail(warm_on_cold, picks, "picks"))
	TestFixtures.check(res, "no day-only loop plays at night and no night-only loop by day", wrong_half.is_empty(),
		TestFixtures.detail(wrong_half, picks, "picks"))
	TestFixtures.check(res, "every context has a loop somewhere in the table", empty.is_empty(),
		TestFixtures.detail(empty, picks, "picks"))


#First point on a coarse scan whose land class is cls; (-1, -1) for none.
static func _point_of_class(cls: String) -> Vector2:
	var c: MapAmbienceClassifier = MapAmbienceClassifier.load_default()
	for y: int in range(64, MapConst.IMG_H, 128):
		for x: int in range(64, MapConst.IMG_W, 128):
			var p: Vector2 = Vector2(x, y)
			if MapData.level_at_img(p) > MapConst.LEVEL_WATER and c.land_class(p) == cls:
				return p
	return Vector2(-1, -1)


static func _case_coast_region(res: Dictionary) -> void:
	var c: MapAmbienceClassifier = MapAmbienceClassifier.load_default()
	var at: Vector2 = Vector2(-1, -1)
	for y: int in range(-32, 33, 16):
		for x: int in range(-32, 33, 16):
			var p: Vector2 = LANDING_AT + Vector2(x, y)
			if at.x < 0.0 and Array(c.classify(p)["places"]).has(LANDING) \
					and (MapData.level_at_img(p) & 63) < MapAmbienceTuning.shared().mountain_level:
				at = p
	var warm: String = c.classify(at)["class"]
	c.set_climate(_grid_climate(COLD_LAT))
	c.climate().set_time(minute_at(285, NIGHT_HOUR))
	var cold: String = c.classify(at)["class"]
	TestFixtures.check(res, "a coast category region far from the sea plays land, and snow when freezing",
		at.x >= 0.0 and warm != "coast" and MapAudioBuses.category_of(warm) == MapAudioBuses.LAND and cold == "snow",
		"%s warm %s cold %s" % [at, warm, cold])


#Open ground near the landing (a class snow can cover, off painted snow) follows the season through the snow state.
static func _case_season_cache(res: Dictionary) -> void:
	var c: MapAmbienceClassifier = MapAmbienceClassifier.load_default()
	var at: Vector2 = Vector2(-1, -1)
	for y: int in range(-160, 161, 16):
		for x: int in range(-320, 321, 16):
			var p: Vector2 = LANDING_AT + Vector2(x, y)
			if at.x < 0.0 and c.turns_snow(String(c.classify(p)["class"])):
				at = p
	var climate: MapClimate = _grid_climate(SWING_LAT)
	c.set_climate(climate)
	climate.set_time(minute_at(285, NIGHT_HOUR))
	var winter: String = c.classify(at)["class"]
	climate.set_time(minute_at(135, DAY_HOUR))
	var summer: String = c.classify(at)["class"]
	climate.set_time(minute_at(285, NIGHT_HOUR))
	var again: String = c.classify(at)["class"]
	climate.set_time(minute_at(135, DAY_HOUR))
	var painted: String = c.classify(LANDING_AT)["class"]
	TestFixtures.check(res, "the snow state follows the climate across a season change",
		at.x >= 0.0 and winter == "snow" and summer != "snow" and again == "snow",
		"%s %s %s %s" % [at, winter, summer, again])
	TestFixtures.check(res, "ground painted snow stays snow in summer", painted == "snow", painted)


#The Vaernebo snow plain on the baked climate: in every season sample the emitters holding it play a Land file, a snow
#file when frozen, and no sea or coast file while snowy, and winter freezes by day and night.
static func _case_vaernebo(res: Dictionary, table: MapAmbienceTable) -> void:
	var climate: MapClimate = MapClimate.from_baked()
	var c: MapAmbienceClassifier = MapAmbienceClassifier.load_default(climate)
	var e: MapAmbienceEmitters = MapAmbienceEmitterTests.shared()
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var bad: Array[String] = []
	var seen: Array[String] = []
	var winter_ok: bool = true
	for season: Array in SEASONS:
		for hour: int in [DAY_HOUR, NIGHT_HOUR]:
			climate.set_time(minute_at(int(season[1]), hour))
			var night: bool = climate.night
			var temp: float = climate.temperature(climate.cell_at(LANDING_AT))
			var snowy: bool = c.snowy(LANDING_AT)
			var land: PackedStringArray = PackedStringArray()
			var water: PackedStringArray = PackedStringArray()
			for f: int in e.files_at(LANDING_AT, (2 if snowy else 0) + (1 if night else 0)):
				if e.file_bus[f] == MapAudioBuses.LAND:
					land.append(e.file_class[f])
				elif e.file_bus[f] == MapAudioBuses.WATER:
					water.append(e.file_class[f])
			var tag: String = "%s %s %.1fC land %s water %s" % [season[0], "night" if night else "day", temp, land, water]
			seen.append(tag)
			var frozen: bool = temp < t.freeze_c - t.snow_band_c
			if land.is_empty() or (frozen and not land.has("snow")) or (snowy and (water.has("sea") or water.has("coast"))):
				bad.append(tag)
			if season[0] == "winter" and temp > t.freeze_c:
				winter_ok = false
	TestFixtures.check(res, "the Vaernebo snow plain plays Land, snow when frozen and no seaside while snowy",
		table != null and bad.is_empty() and winter_ok, TestFixtures.detail(bad, seen.size(), "samples"))
