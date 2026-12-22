extends RefCounted
class_name MapWeatherGifShot

#Frame series of every weather the map shows, all in one windowed launch: a MapShot series per storm kind, the rain
#over snow storm, a sweep from a wide storm's eye out past its edge, and one per MapAtmospheres.tsv rule, each placed
#where MapStormShowcase.place puts it. Each series goes to <out>/<name>/ as MapShot writes it (quality and weather ULTRA), and
#<out>/index.txt holds one "<name><TAB><title>" line per series for a GIF assembler. Needs a window.
#Run through the harness: godot --path . -- --map-weather-gifs=<out dir>

const FRAMES: int = 24
const GAP_MS: int = 125
const QUALITY: int = 4
const STORM_ZOOM: float = 1.0
const PATCH_ZOOM: float = 1.5
const FALLOFF_KIND: StringName = &"heavy_rain"
const FALLOFF_R: float = 1200.0
const FALLOFF_HOLD_S: float = 1.0


#MapShot spec head for image px at: map and weather tier both at QUALITY, so the heat shimmer and the full pollen
#counts show whatever the saved weather setting is.
static func point_spec(at: Vector2) -> String:
	return "@%d,%d:quality=%d:wtier=%d" % [roundi(at.x), roundi(at.y), QUALITY, QUALITY]


static func run(host: Node, out: String) -> bool:
	if out == "":
		print("MAPGIF FAIL no out dir; pass --map-weather-gifs=<dir>")
		return false
	var s: MapWeatherSim = MapWeather.sim()
	if s == null:
		print("MAPGIF FAIL no baked map")
		return false
	CampaignClock.minutes = TrynnCalendar.START_MINUTE
	MapWeather.catch_up(CampaignClock.now())
	var kept_step: int = s.step
	var kept_systems: Array[Dictionary] = s.systems.duplicate(true)
	var kept_atmo: Dictionary = s.atmo.to_dict()
	var picks: Array[Dictionary] = MapStormShowcase.place(s, MapStormShowcase.centre()).duplicate(true)
	s.systems.assign(kept_systems)
	s.atmo.from_dict(kept_atmo)
	s.step = kept_step
	var shots: Array[PackedStringArray] = []
	for e: Dictionary in picks:
		var at: Vector2 = Vector2(e["at"]) - Vector2(MapConst.PAD_L, MapConst.PAD_T)
		var point: String = point_spec(at)
		if bool(e["storm"]):
			var title: String = ("Blend: " if e["name"] == MapStormShowcase.BLEND_NAME else "Storm: ") + String(e["name"])
			shots.append(PackedStringArray([_slug(title), title, "%s:zoom=%.2f:frames=%d:gap=%d:system=%s@%d,%d,%d,%.2f"
				% [point, STORM_ZOOM, FRAMES, GAP_MS, e["kind"], roundi(at.x), roundi(at.y), roundi(float(e["r"])), float(e["i"])]]))
		else:
			var title_a: String = "Atmosphere: %s (%s)" % [e["name"], String(e["kind"]).capitalize()]
			shots.append(PackedStringArray([_slug(title_a), title_a, "%s:zoom=%.2f:frames=%d:gap=%d:atmo=%s@%d,%d,%d"
				% [point, PATCH_ZOOM, FRAMES, GAP_MS, String(e["name"]).replace(" ", "_"), roundi(at.x), roundi(at.y),
				roundi(float(e["r"]))]]))
		if e["kind"] == FALLOFF_KIND and e["name"] != MapStormShowcase.BLEND_NAME:
			var dir: String = "west" if Vector2(e["at"]).x > MapStormShowcase.centre().x else "east"
			var title_f: String = "Falloff: %s eye to edge" % String(e["name"])
			shots.append(PackedStringArray([_slug(title_f), title_f, "%s:zoom=%.2f:sweep=%s:hold=%.1f:system=%s@%d,%d,%d,%.2f"
				% [point, STORM_ZOOM, dir, FALLOFF_HOLD_S, e["kind"], roundi(at.x), roundi(at.y), roundi(FALLOFF_R), float(e["i"])]]))
	var index: PackedStringArray = PackedStringArray()
	var ok: bool = true
	for shot: PackedStringArray in shots:
		print("MAPGIF %s %s" % [shot[0], shot[2]])
		if not bool(await MapShot.run(host, shot[2], out.path_join(shot[0]))):
			ok = false
			continue
		index.append("%s\t%s" % [shot[0], shot[1]])
	var f: FileAccess = FileAccess.open(out.path_join("index.txt"), FileAccess.WRITE)
	if f == null:
		print("MAPGIF FAIL cannot write index.txt under " + out)
		return false
	f.store_string("\n".join(index) + "\n")
	f.close()
	print("MAPGIF %d of %d series" % [index.size(), shots.size()])
	return ok


static func _slug(title: String) -> String:
	var out: String = ""
	for ch: String in title.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_suffix("_")
