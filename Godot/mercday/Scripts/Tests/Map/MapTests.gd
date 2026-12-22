class_name MapTests extends RefCounted

#Umbrella behind --map-tests: runs every map suite and counts one case per suite; a missing suite file fails.
#Run: godot --headless --path . -- --map-tests. Later stages append one row per suite to SUITES.

const SUITES: Array = [
	["--map-budget-tests", "res://Scripts/Tests/Map/MapBudgetTests.gd"],
	["--map-bake-tests", "res://Scripts/Tests/Map/MapBakeTests.gd"],
	["--map-terrain-tests", "res://Scripts/Tests/Map/MapTerrainTests.gd"],
	["--map-camera-tests", "res://Scripts/Tests/Map/MapCameraTests.gd"],
	["--map-highlight-tests", "res://Scripts/Tests/Map/MapHighlightTests.gd"],
	["--map-editor-tests", "res://Scripts/Tests/Map/MapEditorSafetyTests.gd"],
	["--map-world-tests", "res://Scripts/Tests/Map/MapWorldSceneTests.gd"],
	["--map-color-tests", "res://Scripts/Tests/Map/MapColorTests.gd"],
	["--pixel-model-tests", "res://Scripts/Tests/Map/PixelModelTests.gd"],
	["--pixel-ruin-tests", "res://Scripts/Tests/Map/PixelRuinTests.gd"],
	["--pixel-building-tests", "res://Scripts/Tests/Map/PixelBuildingTests.gd"],
	["--pixel-audit-tests", "res://Scripts/Tests/Map/PixelKitAuditTests.gd"],
	["--map-scatter-tests", "res://Scripts/Tests/Map/MapScatterTests.gd"],
	["--map-ground-tests", "res://Scripts/Tests/Map/MapGroundTests.gd"],
	["--map-quality-tests", "res://Scripts/Tests/Map/MapQualityTests.gd"],
	["--map-settlement-tests", "res://Scripts/Tests/Map/MapSettlementTests.gd"],
	["--map-label-tests", "res://Scripts/Tests/Map/MapLabelTests.gd"],
	["--map-route-tests", "res://Scripts/Tests/Map/MapRouteTests.gd"],
	["--map-rail-tests", "res://Scripts/Tests/Map/MapRailTests.gd"],
	["--map-structure-tests", "res://Scripts/Tests/Map/MapStructureTests.gd"],
	["--map-daynight-tests", "res://Scripts/Tests/Map/MapDayNightTests.gd"],
	["--map-vehicle-tests", "res://Scripts/Tests/Map/MapVehicleTests.gd"],
	["--map-curve-tests", "res://Scripts/Tests/Map/MapCurveTests.gd"],
	["--map-settings-tests", "res://Scripts/Tests/Map/MapSettingsTests.gd"],
	["--map-ambience-tests", "res://Scripts/Tests/Map/MapAmbienceTests.gd"],
	["--map-ambience-debug-tests", "res://Scripts/Tests/Map/MapAmbienceDebugTests.gd"],
	["--map-sting-tests", "res://Scripts/Tests/Map/MapStingTests.gd"],
	["--map-atmosphere-tests", "res://Scripts/Tests/Map/MapAtmosphereTests.gd"],
	["--map-glow-tests", "res://Scripts/Tests/Map/MapGlowTests.gd"],
	["--map-sway-tests", "res://Scripts/Tests/Map/MapSwayTests.gd"],
	["--map-weather-tests", "res://Scripts/Tests/Map/MapWeatherTests.gd"],
	["--map-weather-sim-tests", "res://Scripts/Tests/Map/MapWeatherSimTests.gd"],
	["--map-weather-view-tests", "res://Scripts/Tests/Map/MapWeatherViewTests.gd"],
	["--map-nation-look-tests", "res://Scripts/Tests/Map/MapNationLookTests.gd"],
	["--map-cyf-mist-tests", "res://Scripts/Tests/Map/MapCyfrolaefTests.gd"],
	["--time-ease-tests", "res://Scripts/Tests/Map/TimeEaseTests.gd"],
	["--map-atmo-sim-tests", "res://Scripts/Tests/Map/MapAtmoSimTests.gd"],
	["--foot-route-tests", "res://Scripts/Tests/Map/FootRouteTests.gd"],
	["--ground-cache-tests", "res://Scripts/Tests/Map/GroundCacheTests.gd"],
	["--map-walker-tests", "res://Scripts/Tests/Map/MapWalkerTests.gd"],
	["--map-build-tests", "res://Scripts/Tests/Map/MapBuildTests.gd"],
	["--map-camp-light-tests", "res://Scripts/Tests/Map/MapCampLightCases.gd"],
]


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	for entry: Array in SUITES:
		var path: String = str(entry[1])
		var suite: GDScript = (load(path) as GDScript) if ResourceLoader.exists(path) else null
		var ok: bool = false
		if suite != null:
			ok = bool(await suite.call("run", host))
		TestFixtures.check(res, "suite %s" % entry[0], ok, path if suite != null else "missing or unloadable " + path)
	return TestFixtures.summarize(res, "MAP")
