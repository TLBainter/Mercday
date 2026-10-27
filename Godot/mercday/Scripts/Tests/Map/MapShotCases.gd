class_name MapShotCases extends RefCounted
#MapShot.parse label suffixes and a headless warm NOTE; run inside --map-daynight-tests.

const WARM_AT: int = 188125
const WARM_MIN: int = 240


static func run(res: Dictionary) -> void:
	var plain: Dictionary = MapShot.parse("f_cactus")
	var ok1: bool = (plain["label"] == "f_cactus" and plain["error"] == "" and not plain["night"] and plain["min"] == -1
		and plain["lift"] == 0 and plain["zoom"] == 0.0 and (plain["probes"] as Array).is_empty())
	TestFixtures.check(res, "plain label has no suffix and no error", ok1, str(plain))
	var full: Dictionary = MapShot.parse("@10,20:night:zoom=2:lift=4:probe=1,g,2;3,4.5,5")
	var probes: Array = full["probes"]
	var ground: Array = full["ground"]
	var ok2: bool = (full["error"] == "" and full["label"] == "@10,20" and full["night"] and full["zoom"] == 2.0
		and full["lift"] == 4 and probes.size() == 2 and ground.size() == 2 and ground[0] == true and ground[1] == false
		and probes[0] == Vector3(1.0, 0.0, 2.0) and probes[1] == Vector3(3.0, 4.5, 5.0))
	TestFixtures.check(res, "night zoom lift and two probes", ok2, str(full))
	var snap: float = MapShot.parse("@10,20:zoom=1.3")["zoom"]
	var capped: float = MapShot.parse("@10,20:zoom=2.4")["zoom"]
	TestFixtures.check(res, "zoom 1.3 snaps to 1.25 and 2.4 clamps to 2.0", snap == 1.25 and capped == 2.0,
		"1.3 -> %.3f 2.4 -> %.3f" % [snap, capped])
	var bad: PackedStringArray = PackedStringArray()
	for label: String in ["@10,20:lift=12", "@10,20:lift=0", "@10,20:probe=1,2"]:
		if String(MapShot.parse(label)["error"]) == "":
			bad.append(label)
	TestFixtures.check(res, "lift 12, lift 0 and a two-part probe give an error", bad.is_empty(),
		"no error for " + ", ".join(bad))
	var a: Dictionary = MapShot.parse("@10,20:lift=4:night")
	var b: Dictionary = MapShot.parse("@10,20:night:lift=4")
	var ok5: bool = a["error"] == "" and a["night"] and a["lift"] == 4 and str(a) == str(b)
	TestFixtures.check(res, "suffix order does not matter", ok5, "%s vs %s" % [str(a), str(b)])
	var w: Dictionary = MapShot.parse("@10,20:warm=120:min=200")
	var wbad: PackedStringArray = PackedStringArray()
	for label: String in ["@10,20:warm=120", "@10,20:min=200:warm=7", "@10,20:min=200:warm=1445", "@10,20:min=100:warm=120",
			"@10,20:min=-5:warm=5"]:
		if String(MapShot.parse(label)["error"]) == "":
			wbad.append(label)
	var ok6: bool = w["error"] == "" and w["warm"] == 120 and w["min"] == 200 and wbad.is_empty()
	TestFixtures.check(res, "warm 120 with min 200 parses; warm alone, 7, 1445 or min below warm give an error", ok6,
		"%s; no error for %s" % [str(w), ", ".join(wbad)])
	_warm_note(res)


#A warm on a bare sim; passes whatever the delays are and prints them as a NOTE.
static func _warm_note(res: Dictionary) -> void:
	var what: String = "a %d minute warm to %d keeps one delay per vehicle" % [WARM_MIN, WARM_AT]
	var missing: PackedStringArray = PackedStringArray()
	for path: String in [MapData.BAKED_DIR + MapVehicleTimetable.FILE_NAME, MapVehicleZones.BAKED_PATH]:
		if not FileAccess.file_exists(path):
			missing.append(path.get_file())
	if not missing.is_empty():
		TestFixtures.check(res, what, false, "needs a Bake Map run: no %s under Baked/" % ", ".join(missing))
		return
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim.setup(MapVehicleTimetable.load_default(), MapVehicleZones.load_default(), MapMercVehicles.new())
	for m: int in range(WARM_AT - WARM_MIN, WARM_AT + 1, MapVehicleConst.STEP_CHECK_MIN):
		sim.refresh(m, true)
	var d: PackedInt32Array = sim.delays()
	var n: int = sim.poses().size()
	sim.free()
	print("NOTE shot warm %d delays %s" % [WARM_AT, MapShot.delay_list(d)])
	TestFixtures.check(res, what, n > 0 and d.size() == n, "%d delays, %d poses" % [d.size(), n])
