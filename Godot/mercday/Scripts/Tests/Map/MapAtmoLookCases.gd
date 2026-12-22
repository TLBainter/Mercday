class_name MapAtmoLookCases extends RefCounted
#Atmosphere looks: the Mist look columns of the rules table, one distinct look per ground hugging row, the colour
#family and body of the hard to read rows, the Mist look with its opacity and fill reaching the ground mist slots,
#the tier gates of rising curls and sparkle, the lifted mist floor, and fog kinds hushing the zone rain under and round
#a patch.
#Run from --map-atmo-sim-tests.

const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality
const SH: String = "res://Scripts/Map/Shaders/"
const MIST_ROWS: PackedStringArray = ["Meadow Fog", "Valley Fog", "Haar", "Coastal Mist", "Sea Smoke", "Mist After Rain",
	"Hill Fog", "Ice Fog", "Winter Smog", "Summer Smog", "Dust Haze", "Ash", "Vog"]
#Least RGB distance between the tints of two ground hugging rows, and between Vog, Haar, Hill Fog and Summer Smog.
const TINT_APART: float = 0.04
const NAMED_APART: float = 0.15


static func run(res: Dictionary) -> void:
	_case_table(res)
	_case_slots(res)
	_case_hush(res)


static func _case_table(res: Dictionary) -> void:
	var t: MapAtmosphereRules = MapAtmosphereRules.shared()
	var not_mist: Array = []
	var looks: Dictionary = {}
	for n: String in MIST_ROWS:
		var i: int = t.find(n)
		if i < 0 or t.rules[i]["draw"] != "mist":
			not_mist.append(n)
			continue
		looks[n] = t.rules[i]["look"]
	TestFixtures.check(res, "every ground hugging atmosphere draws as ground mist", not_mist.is_empty(), str(not_mist))
	var close: Array = []
	var same: Array = []
	var names: Array = looks.keys()
	for a: int in names.size():
		for b: int in range(a + 1, names.size()):
			var la: Dictionary = looks[names[a]]
			var lb: Dictionary = looks[names[b]]
			if (la["tint"] as Vector3).distance_to(lb["tint"]) < TINT_APART:
				close.append("%s/%s" % [names[a], names[b]])
			if _shape(la) == _shape(lb):
				same.append("%s/%s" % [names[a], names[b]])
	TestFixtures.check(res, "no two ground hugging rows share a tint or a look shape", close.is_empty() and same.is_empty()
		and names.size() == MIST_ROWS.size(), "close %s same %s" % [str(close), str(same)])
	var trio: Array = []
	for pair: Array in [["Vog", "Haar"], ["Vog", "Hill Fog"], ["Haar", "Hill Fog"], ["Vog", "Summer Smog"]]:
		if looks.has(pair[0]) and looks.has(pair[1]):
			trio.append(snappedf((looks[pair[0]]["tint"] as Vector3).distance_to(looks[pair[1]]["tint"]), 0.001))
	TestFixtures.check(res, "Vog, Haar and Hill Fog tints stand well apart, and Vog from Summer Smog", trio.size() == 4
		and trio.all(func(d: float) -> bool: return d >= NAMED_APART), str(trio))
	var hill: Dictionary = looks.get("Hill Fog", {})
	var valley: Dictionary = looks.get("Valley Fog", {})
	TestFixtures.check(res, "hill fog is the tallest thick layer and caps high ground; valley fog pools low with a flat top",
		not hill.is_empty() and float(hill["hug"]) < 0.0 and float(hill["density"]) >= 2.0
		and looks.values().all(func(l: Dictionary) -> bool: return float(l["height"]) <= float(hill["height"]))
		and not valley.is_empty() and float(valley["hug"]) > 0.0 and float(valley["crisp"]) >= 0.8, str(hill))
	_case_identity(res, looks)
	var blank: Dictionary = MapAtmosphereRules.blank_look()
	TestFixtures.check(res, "blank Mist cells take the defaults and a blank glow takes the tint",
		blank["tint"] == MapWeatherKinds._vec3(MapAtmosphereRules.LOOK_TINT) and blank["glow"] == blank["tint"]
		and float(blank["density"]) == 1.0 and float(blank["height"]) == 18.0 and float(blank["hug"]) == 0.0
		and is_equal_approx(float(blank["opacity"]), MapGroundMist.AREA_VEIL.x) and float(blank["fill"]) == 0.0, str(blank))
	var bad: MapAtmosphereRules = MapAtmoSimTests._rules({"Mist Tint": "grey", "Mist Height": "tall"})
	var said: String = " ".join(bad.errors)
	TestFixtures.check(res, "a bad Mist Tint and a bad Mist Height are reported", bad.count() == 0
		and said.contains("Mist Tint") and said.contains("Mist Height"), said)
	var big: MapAtmosphereRules = MapAtmoSimTests._rules({"Mist Density": "9", "Mist Hug": "-4", "Mist Opacity": "2",
		"Mist Fill": "-1"})
	var bl: Dictionary = big.rules[0]["look"] if big.count() == 1 else {}
	TestFixtures.check(res, "Mist numbers clamp to their ranges", not bl.is_empty() and float(bl["density"]) == 3.0
		and float(bl["hug"]) == -1.0 and float(bl["opacity"]) == 1.0 and float(bl["fill"]) == 0.0, str(bl))


#Each hard to read row keeps its own colour family and body: a blue white haar wall, a solid hill bank with a sharp top,
#thin rising sea smoke, sparkling cyan ice fog, a yellow brown summer smog and a dark grey brown winter smog.
static func _case_identity(res: Dictionary, looks: Dictionary) -> void:
	var bad: Array = []
	var t: Dictionary = {}
	for n: String in ["Haar", "Hill Fog", "Sea Smoke", "Ice Fog", "Summer Smog", "Winter Smog", "Mist After Rain"]:
		if not looks.has(n):
			bad.append(n)
			continue
		t[n] = looks[n]["tint"]
	if bad.is_empty():
		var haar: Dictionary = looks["Haar"]
		var hill: Dictionary = looks["Hill Fog"]
		var smoke: Dictionary = looks["Sea Smoke"]
		var ice: Dictionary = looks["Ice Fog"]
		var rules: Array = [
			["Haar blue white wall", t["Haar"].z > t["Haar"].x + 0.1 and float(haar["fill"]) >= 0.5
				and float(haar["edge"]) <= 0.25 and float(haar["crisp"]) >= 0.6],
			["Hill Fog solid bank", float(hill["fill"]) >= 0.7 and float(hill["crisp"]) >= 0.8
				and float(hill["opacity"]) >= 0.9 and t["Hill Fog"].x >= 0.8],
			["Sea Smoke wisps", float(smoke["rise"]) >= 1.0 and float(smoke["fill"]) == 0.0
				and float(smoke["height"]) <= 20.0],
			["Ice Fog cyan sparkle", float(ice["sparkle"]) >= 1.0 and t["Ice Fog"].y > t["Ice Fog"].x
				and t["Ice Fog"].z > t["Ice Fog"].x],
			["Summer Smog yellow brown", t["Summer Smog"].x > t["Summer Smog"].y
				and t["Summer Smog"].y > t["Summer Smog"].z + 0.1],
			["Winter Smog dark", (t["Winter Smog"] as Vector3).dot(Vector3(0.3, 0.59, 0.11)) < 0.35
				and t["Winter Smog"].x >= t["Winter Smog"].z],
			["smogs apart", (t["Summer Smog"] as Vector3).distance_to(t["Winter Smog"]) >= NAMED_APART],
			["mist after rain pale", (t["Mist After Rain"] as Vector3).dot(Vector3(0.3, 0.59, 0.11)) > 0.85]]
		for r: Array in rules:
			if not r[1]:
				bad.append(r[0])
	TestFixtures.check(res, "each hard to read row keeps its own colour family and body", bad.is_empty(), str(bad))


static func _shape(l: Dictionary) -> Array:
	return [l["density"], l["height"], l["flow"], l["scale"], l["streak"], l["rise"], l["sparkle"], l["crisp"], l["hug"],
		l["opacity"], l["fill"]]


static func _case_slots(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapAtmoSimTests._sim(16, 12, [MapAtmoSimTests.CALM_ROW], 46.0, 44.0, "hills", 0, 0,
		MapAtmosphereRules.shared())
	var t: MapAtmosphereRules = sim.atmo.table
	var snaps: Array[Dictionary] = []
	for n: String in ["Vog", "Haar", "Hill Fog"]:
		var p: Dictionary = sim.atmo.spawn_at(t.find(n), Vector2(400.0 + 200.0 * snaps.size(), 400.0), 200.0, true, 1000)
		snaps.append(sim.atmo.snapshot(p))
	TestFixtures.check(res, "a patch snapshot carries its rule's Mist look",
		snaps[0].get("look", {}) == t.rules[t.find("Vog")]["look"])
	var mist: MapGroundMist = MapGroundMist.new()
	mist.set_patches(snaps)
	var fixed: int = MapMistAreaTable.shared().areas.size()
	var tints: PackedVector4Array = mist.param(&"area_tint")
	var forms: PackedVector4Array = mist.param(&"area_form")
	var styles: PackedVector4Array = mist.param(&"area_style")
	var bodies: PackedVector4Array = mist.param(&"area_body")
	var veils: PackedVector4Array = mist.param(&"area_veil")
	var bad: Array = []
	for k: int in snaps.size():
		var l: Dictionary = snaps[k]["look"]
		var tv: Vector3 = l["tint"]
		var j: int = fixed + k
		var want: Vector4 = Vector4(float(l["height"]), float(l["streak"]), float(l["density"]), float(l["hug"]))
		var got: Vector4 = Vector4(forms[j].x, styles[j].y, bodies[j].x, bodies[j].y)
		var veil: Vector2 = Vector2(float(l["opacity"]), float(l["fill"]))
		if (not Vector3(tints[j].x, tints[j].y, tints[j].z).is_equal_approx(tv) or not got.is_equal_approx(want)
				or not Vector2(veils[j].x, veils[j].y).is_equal_approx(veil)):
			bad.append(k)
	var areas_kept: bool = fixed == 0 or (styles[0] == MapGroundMist.AREA_STYLE and bodies[0] == MapGroundMist.AREA_BODY
		and veils[0] == MapGroundMist.AREA_VEIL)
	TestFixtures.check(res, "each patch slot takes its row's tint, height, streak, density, hug, opacity and fill",
		bad.is_empty() and areas_kept and int(mist.param(&"area_count")) == fixed + snaps.size(), str(bad))
	var gates: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		mist.set_tier(q)
		gates.append([float(mist.param(&"rise_on")), float(mist.param(&"sparkle_on"))])
	TestFixtures.check(res, "rising curls draw from the average tier up, sparkle from low up",
		gates == [[0.0, 0.0], [0.0, 1.0], [1.0, 1.0], [1.0, 1.0], [1.0, 1.0]], str(gates))
	mist.free()
	var src: String = FileAccess.get_file_as_string(SH + "map_ground_mist.gdshader")
	TestFixtures.check(res, "the mist layer stands on the lifted ground and reads each slot's style, body and veil",
		src.contains("g = g0 + ground_lift(img)") and src.contains("area_style[i]") and src.contains("area_body[i]")
		and src.contains("area_veil[i]") and src.contains("min(a, clamp(veil.x, 0.0, 1.0))")
		and src.contains("style.z * rise_on") and src.contains("style.w * sparkle_on"))


static func _case_hush(res: Dictionary) -> void:
	var t: MapAtmosphereRules = MapAtmosphereRules.shared()
	var hill: Dictionary = t.rules[t.find("Hill Fog")]
	TestFixtures.check(res, "hill fog clears in rain; fog hushes the rain, smog and mist keep it",
		(hill["clears"] as PackedStringArray).has("rain") and MapWeatherField.hushes(&"fog")
		and MapWeatherField.hushes(hill["kind"]) and not MapWeatherField.hushes(&"smog")
		and not MapWeatherField.hushes(&"mist"))
	var sim: MapWeatherSim = MapAtmoSimTests._sim(16, 12, [MapAtmoSimTests.CALM_ROW], 46.0, 44.0, "hills")
	var wet: int = sim.climate.table.kind_ids.find(&"heavy_rain")
	for z: int in sim.zones.size():
		sim.zones[z] = wet
	var at: Vector2 = sim.climate.centre_of(sim.climate.cell_at(Vector2(500.0, 400.0)))
	var now: int = CampaignClock.now()
	var zone_rain: float = float(MapWeatherField.point_look(sim, at, now, {}, {"s": 0.0, "kind": &""})["look"]["rain"])
	var rains: Array = []
	for k: StringName in [&"fog", &"smog"]:
		for s: float in [0.9, 0.15]:
			var look: Dictionary = MapWeatherField.point_look(sim, at, now, {}, {"s": s, "kind": k})["look"]
			rains.append(snappedf(float(look["rain"]), 0.01))
	TestFixtures.check(res, "a fog patch drops the zone rain inside and at its rim, a smog patch keeps it",
		zone_rain > 0.5 and rains[0] < zone_rain * 0.2 and rains[1] < zone_rain * 0.5 and rains[2] >= zone_rain
		and rains[3] >= zone_rain, "zone %.2f fog/smog %s" % [zone_rain, str(rains)])
