extends RefCounted
class_name MapShot

#Renders the view around one placed kit: the map band at MINIMAL and ULTRA quality (or :quality=N), the whole window,
#and a top and side close-up of the kit model with the map prop material. Needs a window (not headless).
#Run through the harness: godot --path . -- --map-shot=f_cactus --map-shot-out=<dir>
#A label of the form @x,z (map px) shoots the map band around that point and skips the kit close-ups; any point in the
#play area is accepted and the camera centres on it clamped to MapConst.PLAY_RECT.
#Suffixes, any order, once each:
#:night shoots at night
#:min=N sets the campaign minute
#:lift=N lifts nation N only, no hover dim
#:rise (with :lift and :frames) shoots the first band image flat and starts the lift as the series begins
#:zoom=Z (@x,z) shoots at zoom Z
#:probe=x,y,z;... (y or g for the ground) prints the screen px of each probe
#:warm=M (needs :min >= M) steps the vehicle sim from min - M so runtime yields show
#:quality=N (0..4) shoots the band at that GameSettings.MapQuality only
#:water=N (0..4, not with :quality) shoots the band once at water tier N, files named q<N>, then restores the setting
#:light=N (0..4) sets the light quality for the shot, then restores it
#:particles=N (0..4) sets the particle tier for the shot, then restores it
#:wtier=N (0..4) sets the weather tier for the shot, then restores it
#:curve=A (0..1) sets the render curvature for the shot, 0 flat, then restores it
#:weather=KIND (a MapWeatherKinds id) shows that weather look on the shot view; a series under a flashing kind strikes once
#:system=KIND@x,y,r,i[;KIND@x,y,r,i...] (KIND a MapWeatherKinds id, x,y map px as in @x,z, r radius px, i 0..1) clears the
#simulated systems and patches and places these for the shot, each with its place's charge, then restores them; the
#sampled look under the camera shows at once
#:atmo=RULE@x,y,r[;RULE@x,y,r...] (RULE a MapAtmospheres.tsv Name, spaces as _, x,y map px, r radius px) clears the
#simulated systems and patches and places these patches at their Peak for the shot, then restores them
#:strike=x,y,r (map px as in @x,z, r light radius px) strikes lightning there and shoots at the flash peak
#:season=spring|summer|autumn|winter sets the campaign minute to the 15th of that season's middle month, at noon
#:hour=H (0..23) sets the hour of the :season day, or of the start day; neither goes with :min or :night
#:wtime=S (0..100000) resets the water clock and steps it S seconds at calm wind before the first band image
#:frames=N (@x,z, 2..240) after each band image saves N - 1 more as <label>_q<q>_f<iii>.png
#:gap=MS (@x,z, 0 or 16..2000) ms between the extra frames, FRAME_GAP_S when not given; 0 saves every drawn frame
#:wheel=N (@x,z, -12..12, not 0) N notches WHEEL_GAP_S apart, in if positive; every frame to SETTLE_S at rest or full
#:at=X,Y (with :wheel, 0..1 of the band, default WHEEL_AT) is where the wheel notches point
#:sweep=DIR (@x,z, north south east west) moves the target to the PLAY_RECT edge over SWEEP_S, saving every drawn frame
#:drag=X,Y (@x,z, image px) holds a drag from the band centre that pulls image px X,Y toward it over SWEEP_S, then rests
#SETTLE_S before the release, saving every drawn frame
#:hold=S (with :sweep or :drag, 0.5..HOLD_MAX_S) rests S seconds after the motion, saving one frame per HOLD_GAP_S past
#the :frames cap, so the eased weather and nation look show where the motion ends
#:ambdebug[=S] (0..AMB_DEBUG_MAX_S) shows the ambience debug overlay on the view and waits S seconds (AMB_DEBUG_S when
#not given) before the window shot
#:guild=empty|default|full|fullN (@x,z or @guild) places the guild hall on the default site with nothing,
#the default or every part at
#its top level (fullN at renovation stage N) and draws it with its map label; @guild centres on the hall reserve
#:residents=N (with :guild, 1..RESIDENTS_MAX) has N stand-in residents, one per tradition in turn, walk the hall
#<label>_q<q>_frames.txt logs "<index> <ticks_msec> <frames drawn>" per series image; :wheel, :sweep, :drag add z= and t=

const BAND: Vector2i = Vector2i(1280, 644)
const KIT_SIZE: Vector2i = Vector2i(512, 512)
const GATE_TIMEOUT: int = 60
const STREAM_TIMEOUT: int = 600
const LIFT_TIMEOUT: int = 120
const MAX_PROBES: int = 24
const WARM_MAX: int = 1440
const KIT_FRAMES: int = 4
const FRAMES_MAX: int = 240
const FRAME_GAP_S: float = 0.5
const GAP_MIN_MS: int = 16
const GAP_MAX_MS: int = 2000
const WHEEL_MAX: int = 12
const WHEEL_GAP_S: float = 0.15
const WHEEL_AT: Vector2 = Vector2(0.30, 0.65)
const SETTLE_S: float = 0.5
const HOLD_GAP_S: float = 0.5
const HOLD_MAX_S: float = 30.0
const SWEEP_S: float = 3.0
const SWEEPS: PackedStringArray = ["north", "south", "east", "west"]
const NO_DRAG: Vector2 = Vector2(-1.0, -1.0)
const GUILD_LOADOUTS: PackedStringArray = ["empty", "default", "full", "full1", "full2", "full3"]
const RESIDENTS_MAX: int = 60
const FRAME_MARGIN: float = 1.15
const SET_FILES: Array[String] = ["place_foliage.res", "place_settlement.res", "place_fort.res", "place_bridge.res",
	"place_trail.res"]
const PROP_MATERIAL: String = "res://Resources/Map/Materials/map_prop.tres"
#GameSettings.MapQuality MINIMAL and ULTRA, as ints.
const QUALITIES: Array[int] = [0, 4]
#Tier suffix to the GameSettings setter it drives.
const TIERS: Dictionary = {"water": &"set_map_water_quality", "light": &"set_map_light_quality",
	"particles": &"set_map_particles", "wtier": &"set_map_weather"}
const TIER_VARS: Dictionary = {"water": &"map_water_quality", "light": &"map_light_quality", "particles": &"map_particles",
	"wtier": &"map_weather"}
const WTIME_MAX: float = 100000.0
const SEASON_MONTH: Dictionary = {"spring": 1, "summer": 4, "autumn": 6, "winter": 9}
const SEASON_DAY: int = 15
const SEASON_HOUR: int = 12
const SYSTEM_R_MAX: float = 2000.0
const AMB_DEBUG_S: float = 8.0
const AMB_DEBUG_MAX_S: float = 60.0

var _label: String = "f_cactus"
var _out: String = "user://mapshot"
var _rendered: bool = false
var _spec: Dictionary = parse("")


static func run(host: Node, label: String, out: String) -> bool:
	var spec: Dictionary = parse(label)
	if String(spec["error"]) != "":
		print("MAPSHOT FAIL " + String(spec["error"]))
		return false
	var s: MapShot = MapShot.new()
	s._spec = spec
	s._label = spec["label"] if String(spec["label"]) != "" else s._label
	s._out = out if out != "" else s._out
	return await s._shoot(host)


#zoom 0.0 is none given; ground[i] puts probe i on the camera ground (its y is then 0). error is "" when valid.
static func parse(label: String) -> Dictionary:
	var parts: PackedStringArray = label.split(":")
	var at_point: bool = parts[0].begins_with("@")
	var d: Dictionary = {"label": parts[0], "night": false, "rise": false, "min": -1, "warm": 0, "lift": 0, "zoom": 0.0,
		"probes": [], "ground": [], "quality": -1, "frames": 1, "gap": -1, "wheel": 0, "at": WHEEL_AT, "sweep": "", "drag": NO_DRAG,
		"water": -1, "light": -1, "particles": -1, "wtier": -1, "weather": "", "wtime": -1.0, "systems": [],
		"atmos": [], "season": "", "hour": -1, "strike": Vector3.ZERO, "hold": 0.0, "ambdebug": -1.0, "guild": "", "residents": 0,
		"curve": -1.0, "error": ""}
	for raw: String in parts.slice(1):
		var key: String = raw.get_slice("=", 0)
		var val: String = raw.substr(key.length() + 1)
		if label.count(":" + key) > 1:
			d["error"] = "suffix :%s given twice in '%s'" % [key, label]
		elif raw == "night":
			d["night"] = true
		elif raw == "rise":
			d["rise"] = true
		elif raw == "ambdebug":
			d["ambdebug"] = AMB_DEBUG_S
		elif key == "ambdebug" and val.is_valid_float() and _within(val.to_float(), 0.0, AMB_DEBUG_MAX_S):
			d["ambdebug"] = val.to_float()
		elif key == "min" and val.is_valid_int():
			d["min"] = val.to_int()
		elif key == "warm" and val.is_valid_int() and val.to_int() <= WARM_MAX \
				and val.to_int() >= MapVehicleConst.STEP_CHECK_MIN and val.to_int() % MapVehicleConst.STEP_CHECK_MIN == 0:
			d["warm"] = val.to_int()
		elif key == "lift" and val.is_valid_int() and val.to_int() >= 1 and val.to_int() <= MapNations.COUNT:
			d["lift"] = val.to_int()
		elif key == "zoom" and val.is_valid_float() and at_point:
			d["zoom"] = clampf(snappedf(val.to_float(), MapConst.ZOOM_STEP), MapConst.ZOOM_MIN, GuildZoom.CAP_ZOOM)
		elif key == "quality" and val.is_valid_int() and val.to_int() >= QUALITIES[0] and val.to_int() <= QUALITIES[1]:
			d["quality"] = val.to_int()
		elif TIERS.has(key) and val.is_valid_int() and val.to_int() >= QUALITIES[0] and val.to_int() <= QUALITIES[1]:
			d[key] = val.to_int()
		elif key == "weather" and MapAtmosphere.kinds().has(StringName(val)):
			d["weather"] = val
		elif key == "system" and _parse_systems(d["systems"], val):
			pass
		elif key == "atmo" and _parse_atmos(d["atmos"], val):
			pass
		elif key == "strike" and _parse_strike(d, val):
			pass
		elif key == "season" and SEASON_MONTH.has(val):
			d["season"] = val
		elif key == "hour" and val.is_valid_int() and val.to_int() >= 0 and val.to_int() <= 23:
			d["hour"] = val.to_int()
		elif key == "curve" and val.is_valid_float() and _within(val.to_float(), 0.0, 1.0):
			d["curve"] = val.to_float()
		elif key == "wtime" and val.is_valid_float() and val.to_float() >= 0.0 and val.to_float() <= WTIME_MAX:
			d["wtime"] = val.to_float()
		elif key == "guild" and at_point and GUILD_LOADOUTS.has(val):
			d["guild"] = val
		elif key == "residents" and at_point and val.is_valid_int() and val.to_int() >= 1 and val.to_int() <= RESIDENTS_MAX:
			d["residents"] = val.to_int()
		elif key == "frames" and at_point and val.is_valid_int() and val.to_int() >= 2 and val.to_int() <= FRAMES_MAX:
			d["frames"] = val.to_int()
		elif key == "gap" and at_point and val.is_valid_int() and (val.to_int() == 0
				or (val.to_int() >= GAP_MIN_MS and val.to_int() <= GAP_MAX_MS)):
			d["gap"] = val.to_int()
		elif key == "wheel" and at_point and val.is_valid_int() and val.to_int() != 0 and absi(val.to_int()) <= WHEEL_MAX:
			d["wheel"] = val.to_int()
		elif key == "at" and at_point and _parse_at(d, val):
			pass
		elif key == "sweep" and at_point and SWEEPS.has(val):
			d["sweep"] = val
		elif key == "drag" and at_point and _parse_drag(d, val):
			pass
		elif key == "hold" and at_point and val.is_valid_float() and _within(val.to_float(), HOLD_GAP_S, HOLD_MAX_S):
			d["hold"] = val.to_float()
		elif key != "probe" or not _parse_probes(d["probes"], d["ground"], val):
			d["error"] = ("bad suffix :%s in '%s' (lift 1..%d, warm %d..%d step %d with :min, 1..%d probes x,y,z,"
				+ " quality water light particles wtier 0..4, weather a weather kind, system=KIND@x,y,r,i, atmo=RULE@x,y,r,"
				+ " season %s, hour 0..23,"
				+ " wtime 0..%d, curve 0..1, ambdebug 0..60 seconds; at @x,z only: guild default or full, frames 2..%d,"
				+ " gap 0 or %d..%d,"
				+ " wheel -%d..%d not 0, at=X,Y in 0..1, sweep %s, drag=X,Y in image px, hold %.1f..%.1f)") % [raw, label,
				MapNations.COUNT, MapVehicleConst.STEP_CHECK_MIN, WARM_MAX, MapVehicleConst.STEP_CHECK_MIN, MAX_PROBES,
				" ".join(SEASON_MONTH.keys()), int(WTIME_MAX),
				FRAMES_MAX, GAP_MIN_MS, GAP_MAX_MS, WHEEL_MAX, WHEEL_MAX, " ".join(SWEEPS), HOLD_GAP_S, HOLD_MAX_S]
	var motions: int = int(int(d["wheel"]) != 0) + int(String(d["sweep"]) != "") + int(Vector2(d["drag"]) != NO_DRAG)
	var motion: bool = motions > 0
	var dated: bool = String(d["season"]) != "" or int(d["hour"]) >= 0
	if d["error"] != "":
		pass
	elif dated and (int(d["min"]) >= 0 or bool(d["night"])):
		d["error"] = "suffixes :season and :hour in '%s' do not go with :min or :night" % label
	elif int(d["warm"]) > maxi(0, int(d["min"])):
		d["error"] = "bad suffix :warm=%d in '%s' (needs :min=N with N >= warm)" % [d["warm"], label]
	elif int(d["water"]) >= 0 and int(d["quality"]) >= 0:
		d["error"] = "suffixes :water and :quality in '%s' cannot both be given" % label
	elif label.contains(":at=") and int(d["wheel"]) == 0:
		d["error"] = "bad suffix :at in '%s' (needs :wheel=N)" % label
	elif motions > 1:
		d["error"] = "suffixes :wheel, :sweep and :drag in '%s' cannot be combined" % label
	elif float(d["hold"]) > 0.0 and String(d["sweep"]) == "" and Vector2(d["drag"]) == NO_DRAG:
		d["error"] = "bad suffix :hold in '%s' (needs :sweep or :drag)" % label
	elif bool(d["rise"]) and (int(d["lift"]) == 0 or int(d["frames"]) == 1 or motion):
		d["error"] = "bad suffix :rise in '%s' (needs :lift=N and :frames, no :wheel, :sweep or :drag)" % label
	elif motion and int(d["gap"]) >= 0:
		d["error"] = "bad suffix :gap in '%s' (:wheel, :sweep and :drag save every drawn frame)" % label
	elif motion and int(d["frames"]) == 1:
		d["frames"] = FRAMES_MAX
	if dated and d["error"] == "":
		d["min"] = season_minute(String(d["season"]), int(d["hour"]))
	return d


static func _within(v: float, lo: float, hi: float) -> bool:
	return v >= lo and v <= hi


#Night level the shot shows: full for :night, the hour's own level for :min, :season or :hour, else day.
static func night_of(spec: Dictionary) -> float:
	if bool(spec["night"]):
		return 1.0
	if int(spec["min"]) >= 0:
		return MapDayNight.night_at(TrynnCalendar.minute_of_day(int(spec["min"])))
	return 0.0


#Campaign minute of the season's day at hour; an empty season keeps the start day, a negative hour gives SEASON_HOUR.
static func season_minute(season: String, hour: int) -> int:
	var h: int = SEASON_HOUR if hour < 0 else hour
	if season == "":
		var day: int = TrynnCalendar.day_index(TrynnCalendar.START_MINUTE)
		return day * TrynnCalendar.MINUTES_PER_DAY + h * TrynnCalendar.MINUTES_PER_HOUR
	return TrynnCalendar.month_start_minute(TrynnCalendar.START_YEAR, int(SEASON_MONTH[season])) \
			+ (SEASON_DAY - 1) * TrynnCalendar.MINUTES_PER_DAY + h * TrynnCalendar.MINUTES_PER_HOUR


#KIND@x,y,r,i entries split by ";" into {kind, at, r, i}; false on any bad entry.
static func _parse_systems(out: Array, val: String) -> bool:
	for part: String in val.split(";", false):
		var kind: String = part.get_slice("@", 0)
		var nums: PackedStringArray = part.substr(kind.length() + 1).split(",")
		if not part.contains("@") or not MapAtmosphere.kinds().has(StringName(kind)) or nums.size() != 4:
			return false
		for n: String in nums:
			if not n.is_valid_float():
				return false
		var r: float = nums[2].to_float()
		var i: float = nums[3].to_float()
		if r <= 0.0 or r > SYSTEM_R_MAX or i < 0.0 or i > 1.0:
			return false
		out.append({"kind": StringName(kind), "at": Vector2(nums[0].to_float(), nums[1].to_float()), "r": r, "i": i})
	return not out.is_empty()


#RULE@x,y,r entries split by ";" into {rule, at, r}; false on any bad entry.
static func _parse_atmos(out: Array, val: String) -> bool:
	for part: String in val.split(";", false):
		var rule: String = part.get_slice("@", 0)
		var nums: PackedStringArray = part.substr(rule.length() + 1).split(",")
		var ri: int = MapAtmosphereRules.shared().find(rule.replace("_", " "))
		if not part.contains("@") or ri < 0 or nums.size() != 3 or Array(nums).any(func(n: String) -> bool:
				return not n.is_valid_float()):
			return false
		var r: float = nums[2].to_float()
		if r <= 0.0 or r > SYSTEM_R_MAX:
			return false
		out.append({"rule": ri, "at": Vector2(nums[0].to_float(), nums[1].to_float()), "r": r})
	return not out.is_empty()


static func _parse_strike(d: Dictionary, val: String) -> bool:
	var c: PackedStringArray = val.split(",")
	if c.size() != 3 or Array(c).any(func(n: String) -> bool: return not n.is_valid_float()):
		return false
	var r: float = c[2].to_float()
	if r <= 0.0 or r > SYSTEM_R_MAX:
		return false
	d["strike"] = Vector3(c[0].to_float(), c[1].to_float(), r)
	return true


static func _parse_at(d: Dictionary, val: String) -> bool:
	var c: PackedStringArray = val.split(",")
	if c.size() != 2 or not c[0].is_valid_float() or not c[1].is_valid_float():
		return false
	var at: Vector2 = Vector2(c[0].to_float(), c[1].to_float())
	if at.x < 0.0 or at.y < 0.0 or at.x > 1.0 or at.y > 1.0:
		return false
	d["at"] = at
	return true


static func _parse_drag(d: Dictionary, val: String) -> bool:
	var c: PackedStringArray = val.split(",")
	if c.size() != 2 or not c[0].is_valid_float() or not c[1].is_valid_float():
		return false
	var to: Vector2 = Vector2(c[0].to_float(), c[1].to_float())
	if not Rect2(Vector2.ZERO, Vector2(MapConst.IMG_W, MapConst.IMG_H)).has_point(to):
		return false
	d["drag"] = to
	return true


#Image px where a :sweep from image px from ends: the PLAY_RECT edge straight along dir.
static func sweep_end(from: Vector2, dir: String) -> Vector2:
	var r: Rect2i = MapConst.PLAY_RECT
	match dir:
		"north":
			return Vector2(from.x, r.position.y)
		"south":
			return Vector2(from.x, r.end.y - 1)
		"east":
			return Vector2(r.end.x - 1, from.y)
	return Vector2(r.position.x, from.y)


static func delay_list(d: PackedInt32Array) -> String:
	var out: PackedStringArray = PackedStringArray()
	for i: int in d.size():
		if d[i] != 0:
			out.append("%d:%d" % [i, d[i]])
	return "none" if out.is_empty() else ";".join(out)


static func _parse_probes(probes: Array, ground: Array, val: String) -> bool:
	for p: String in val.split(";", false):
		var c: PackedStringArray = p.split(",")
		var g: bool = c.size() == 3 and c[1] == "g"
		if c.size() != 3 or not c[0].is_valid_float() or not c[2].is_valid_float() or not (g or c[1].is_valid_float()):
			return false
		probes.append(Vector3(c[0].to_float(), 0.0 if g else c[1].to_float(), c[2].to_float()))
		ground.append(g)
	return ground.size() >= 1 and ground.size() <= MAX_PROBES


func _shoot(host: Node) -> bool:
	var clock_was: int = CampaignClock.minutes
	CampaignClock.minutes = _spec["min"] if _spec["min"] >= 0 else TrynnCalendar.START_MINUTE + (960 if _spec["night"] else 0)
	var err: String = await _shoot_all(host)
	CampaignClock.minutes = clock_was
	if err != "":
		print("MAPSHOT FAIL " + err)
		return false
	return true


func _shoot_all(host: Node) -> String:
	var tree: SceneTree = host.get_tree() if host != null else null
	if tree == null:
		return "host is not in the scene tree"
	if DisplayServer.get_name() == "headless":
		return "needs a window; run without --headless"
	if DirAccess.make_dir_recursive_absolute(_out) != OK and not DirAccess.dir_exists_absolute(_out):
		return "cannot create out dir " + _out
	var settings: Node = _settings(host)
	if settings == null:
		return "no GameSettings autoload"
	if _label.begins_with("@"):
		return await _shoot_point(host, settings)
	var sets: Array[MapPlacementSet] = []
	for file: String in SET_FILES:
		var path: String = MapData.BAKED_DIR + file
		if ResourceLoader.exists(path):
			var loaded: MapPlacementSet = ResourceLoader.load(path) as MapPlacementSet
			if loaded != null:
				sets.append(loaded)
	if sets.is_empty():
		return "no placement set under " + MapData.BAKED_DIR + "; run Bake Map"
	var ps: MapPlacementSet = null
	var at: int = -1
	for candidate: MapPlacementSet in sets:
		for i: int in candidate.count():
			if candidate.model_of(i) == _label:
				ps = candidate
				at = i
				break
		if ps != null:
			break
	if ps == null:
		return "no placement with model label " + _label + _similar(sets)
	var p: Vector3 = ps.pos(at)
	#Placement x and z are already image px (MapPlacementSet), so no world_to_img is needed.
	var px: Vector2 = Vector2(p.x, p.z)
	print("MAPSHOT %s index %d img px %.1f,%.1f" % [_label, at, px.x, px.y])
	if not MapData.has_bake():
		return "no baked terrain at " + MapData.TERRAIN_INDEX
	var err: String = await _shoot_map(host, settings, px, MapConst.ZOOM_MAX)
	if err != "":
		return err
	return await _shoot_kit(host)


func _shoot_point(host: Node, settings: Node) -> String:
	var guild: String = String(_spec["guild"])
	if guild != "":
		_place_guild(guild)
		if _label == "@guild":
			var c: Vector2 = Vector2(GuildHallState.origin() + GuildSites.RESERVE_CENTRE)
			_label = "@%.1f,%.1f" % [c.x - MapConst.PAD_L, c.y - MapConst.PAD_T]
	var parts: PackedStringArray = _label.substr(1).split(",")
	if parts.size() != 2 or not parts[0].is_valid_float() or not parts[1].is_valid_float():
		return "bad point '%s'; expected @x,z in map px" % _label
	var map_px: Vector2 = Vector2(parts[0].to_float(), parts[1].to_float())
	if map_px.x < 0.0 or map_px.y < 0.0 or map_px.x >= MapConst.PLAY_W or map_px.y >= MapConst.PLAY_H:
		return "point %s is outside the play area %dx%d" % [_label, MapConst.PLAY_W, MapConst.PLAY_H]
	if not MapData.has_bake():
		return "no baked terrain at " + MapData.TERRAIN_INDEX
	_label = ("guild_%s" % guild) if guild != "" else "at_%d_%d" % [roundi(map_px.x), roundi(map_px.y)]
	var pad: Vector2 = Vector2(MapConst.PAD_L, MapConst.PAD_T)
	var zoom: float = _spec["zoom"] if _spec["zoom"] > 0.0 else MapConst.ZOOM_DEFAULT
	var at: Vector2 = MapCamera.clamp_img(map_px + pad) - pad
	print("MAPSHOT %s map px %.1f,%.1f centred at %.1f,%.1f" % [_label, map_px.x, map_px.y, at.x, at.y])
	var err: String = await _shoot_map(host, settings, map_px + pad, zoom)
	if guild != "":
		GuildHallState.clear()
		GuildBuild.reset()
	return err


#n stand-in resident rows, one per tradition in turn, every fourth one resting.
static func residents(n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var trads: Array = GuiTypes.TRADITION_COLORS.keys()
	for i: int in n:
		out.append(GuildResidents.entry(i + 1, "Resident %d" % (i + 1), str(trads[i % trads.size()]), i % 4 == 3))
	return out


#Places the guild hall on the default site with the loadout named by which.
static func _place_guild(which: String) -> void:
	GuildHallState.clear()
	GuildBuild.reset()
	var loadout: Dictionary = GuildHallSetup.LOADOUT_DEFAULT
	if which == "empty":
		loadout = GuildHallSetup.LOADOUT_ONBOARDING
	elif which.begins_with("full"):
		loadout = {}
		for id: Variant in GuildBuild.parts():
			if not (id in GuildBuild.UNCOUNTED):
				loadout[id] = GuildBuild.max_level(id as StringName)
		loadout[GuildBuild.KEY_BEDS] = GuildBuild.MAX_BEDS
		loadout[GuildBuild.KEY_BED_QUALITY] = 1
		if which.length() > 4:
			loadout[GuildBuild.KEY_RENOVATE] = which.substr(4).to_int()
	GuildHallSetup.found(GuildHallSetup.default_site(), loadout)


func _similar(sets: Array[MapPlacementSet]) -> String:
	var stem: String = _label.get_slice("#", 0).get_slice("@", 0)
	var found: PackedStringArray = PackedStringArray()
	for candidate: MapPlacementSet in sets:
		for id: String in candidate.models:
			if id.begins_with(stem) and not found.has(id):
				found.append(id)
				if found.size() >= 10:
					return "; similar ids: " + ", ".join(found)
	return "" if found.is_empty() else "; similar ids: " + ", ".join(found)


func _settings(host: Node) -> Node:
	return host.get_node_or_null("/root/GameSettings")


func _shoot_map(host: Node, settings: Node, px: Vector2, zoom: float) -> String:
	var tree: SceneTree = host.get_tree()
	var view: MapView = MapViewFactory.make_view(host)
	if view == null:
		return "MapView.tscn did not instance"
	view.position = Vector2.ZERO
	view.size = Vector2(BAND)
	if float(_spec["ambdebug"]) >= 0.0:
		MapAmbienceDebug.attach(view)
	await tree.process_frame
	if String(_spec["guild"]) != "":
		GuildRailLayer.attach(view)
		GuildBridgeLayer.attach_routes(view)
		GuildHallMarker.attach(view)
		GuildHall.attach(view)
		var walkers: GuildWalkers = GuildWalkers.attach(view)
		if walkers != null and int(_spec["residents"]) > 0:
			walkers.source = residents.bind(int(_spec["residents"]))
		view.tree_exiting.connect(MapLabels.attach(view).queue_free)
		GuildHallLabel.attach(view, view)
	if _spec["warm"] > 0:
		var warm_err: String = await _warm(tree, view, _spec["min"])
		if warm_err != "":
			view.queue_free()
			return warm_err
	MapUniforms.set_night(night_of(_spec))
	var cam: MapCamera = view.camera()
	var gate: MapRenderGate = view.gate()
	var lift: MapLift = (view.highlight().get_node_or_null(view.highlight().lift_path) as MapLift) if _spec["lift"] > 0 else null
	if cam == null or gate == null or (_spec["lift"] > 0 and lift == null):
		return "MapView has no camera, gate or lift"
	gate.frame_rendered.connect(_on_rendered)
	var qualities: Array[int] = QUALITIES.duplicate()
	var water: int = int(_spec["water"])
	if int(_spec["quality"]) >= 0:
		qualities = [int(_spec["quality"])]
	elif water >= 0:
		qualities = [water]
	var restore: Dictionary = _set_tiers(settings)
	if float(_spec["curve"]) >= 0.0:
		_set_curve(cam, float(_spec["curve"]) > 0.0, float(_spec["curve"]))
	var atm: MapAtmosphere = view.get_node_or_null("Atmosphere") as MapAtmosphere
	if String(_spec["weather"]) != "" and atm != null:
		atm.set_kind(StringName(_spec["weather"]))
	var weather: MapWeather = view.get_node_or_null("Weather") as MapWeather
	var sim: MapWeatherSim = null
	var kept_systems: Array[Dictionary] = []
	var kept_atmo: Dictionary = {}
	if weather != null and not ((_spec["systems"] as Array).is_empty() and (_spec["atmos"] as Array).is_empty()):
		sim = MapWeather.sim()
		if sim != null:
			MapWeather.catch_up(CampaignClock.now())
			kept_systems = sim.systems.duplicate(true)
			kept_atmo = sim.atmo.to_dict()
			sim.systems.clear()
			sim.atmo.reset()
			var pad: Vector2 = Vector2(MapConst.PAD_L, MapConst.PAD_T)
			for e: Dictionary in _spec["systems"]:
				var sys: Dictionary = sim.add_system(e["kind"], e["at"] + pad, e["r"], e["i"])
				sys["charge"] = sim.charge_target(sys, sim.climate.cell_at(e["at"] + pad))
			for e: Dictionary in _spec["atmos"]:
				sim.atmo.spawn_at(int(e["rule"]), e["at"] + pad, e["r"], true)
	var dragging: bool = Vector2(_spec["drag"]) != NO_DRAG
	var track: MapCamera = cam if int(_spec["wheel"]) != 0 or String(_spec["sweep"]) != "" or dragging else null
	var stepped: bool = false
	for q: int in qualities:
		_pose(cam, px, zoom)
		if water < 0:
			settings.call("set_map_quality", q, false)
		view.apply_quality(int(settings.get("map_quality")))
		var rise: bool = lift != null and bool(_spec["rise"])
		if lift != null and not rise:
			lift.set_lift(MapGroupState.Kind.NATION, _spec["lift"])
		var waited: int = 0
		while lift != null and waited < LIFT_TIMEOUT and lift.is_easing():
			await tree.process_frame
			waited += 1
		cam.settle()
		var close: GuildZoom = cam.get_parent().get_node_or_null(GuildZoom.NODE_NAME) as GuildZoom
		if close != null:
			close.settle()
		if weather != null:
			weather.snap()
		var look: MapNationLook = view.get_node_or_null("NationLook") as MapNationLook
		if look != null:
			look.snap()
		if not await _await_gate(tree, view):
			print("MAPSHOT note: quality %d stream or gate timeout after %d and %d frames; saving anyway"
				% [q, STREAM_TIMEOUT, GATE_TIMEOUT])
		if lift != null and not rise and (lift.is_easing() or lift.lifted() != Vector2i(MapGroupState.Kind.NATION, _spec["lift"])):
			print("MAPSHOT note: quality %d lift %d moved by a hover or still easing; saving anyway" % [q, _spec["lift"]])
		if not (_spec["probes"] as Array).is_empty():
			_print_probes(cam, px, q)
		var sk: Vector3 = _spec["strike"]
		if sk.z > 0.0 and atm != null and atm.lightning != null:
			atm.lightning.strike_at(Vector2(sk.x + MapConst.PAD_L, sk.y + MapConst.PAD_T), sk.z)
			atm.lightning.seek(MapLightning.ATTACK_S)
		if float(_spec["wtime"]) >= 0.0 and not stepped:
			stepped = true
			_step_water(view.water_clock(), float(_spec["wtime"]))
		await tree.process_frame
		var shots: Array[Image] = [view._vp.get_texture().get_image()]
		var lines: Array[String] = []
		if int(_spec["frames"]) > 1:
			lines.append(_line(0, track))
			if int(_spec["wheel"]) != 0:
				view.set_scripted_input(true)
				await _wheel_series(tree, view, shots, lines)
				view.set_scripted_input(false)
			elif String(_spec["sweep"]) != "":
				view.set_scripted_input(true)
				await _sweep_series(view, px, shots, lines)
				view.set_scripted_input(false)
				await _hold(view, shots, lines)
			elif dragging:
				view.set_scripted_input(true)
				await _drag_series(view, px, shots, lines)
				view.set_scripted_input(false)
				await _hold(view, shots, lines)
			else:
				if rise:
					lift.set_lift(MapGroupState.Kind.NATION, _spec["lift"])
				if atm != null and atm.lightning != null and float(atm.profile().get("flash_rate", 0.0)) > 0.0:
					atm.lightning.strike()
				await _gap_series(tree, view, shots, lines)
		var err: String = _save_series(shots, lines, q)
		if err != "":
			_restore_tiers(settings, restore)
			_restore_curve(cam)
			if sim != null:
				sim.systems.assign(kept_systems)
				sim.atmo.from_dict(kept_atmo)
			return err
	hide_hud_menu(tree)
	if float(_spec["ambdebug"]) > 0.0:
		await tree.create_timer(float(_spec["ambdebug"])).timeout
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var err_w: String = _save(tree.root.get_viewport().get_texture().get_image(), _label + "_window.png")
	_restore_tiers(settings, restore)
	_restore_curve(cam)
	if sim != null:
		sim.systems.assign(kept_systems)
		sim.atmo.from_dict(kept_atmo)
	if err_w != "":
		return err_w
	view.queue_free()
	await tree.process_frame
	return ""


#Applies each given tier suffix without saving and returns the values it replaced.
func _set_tiers(settings: Node) -> Dictionary:
	var before: Dictionary = {}
	for key: String in TIERS:
		if int(_spec[key]) >= 0:
			before[key] = int(settings.get(TIER_VARS[key]))
			settings.call(TIERS[key], int(_spec[key]), false)
	return before


static func _restore_tiers(settings: Node, before: Dictionary) -> void:
	for key: String in before:
		settings.call(TIERS[key], int(before[key]), false)


#Resets the water clock and steps it seconds along the current heading at calm wind, so the offsets do not depend on
#the live strength.
static func _set_curve(cam: MapCamera, on: bool, a: float) -> void:
	MapCurve.set_amount(on, a)
	cam.curve_changed()


#Puts back the curvature of the camera's MapWorld when a :curve suffix changed it.
func _restore_curve(cam: MapCamera) -> void:
	var world: MapWorld = cam.get_parent() as MapWorld
	if float(_spec["curve"]) >= 0.0 and world != null:
		_set_curve(cam, world.curvature_on, world.curvature)


static func _step_water(clock: MapWaterClock, seconds: float) -> void:
	if clock == null:
		print("MAPSHOT note: no water clock; :wtime ignored")
		return
	clock.reset()
	clock.step(seconds, clock.wind.direction() if clock.wind != null else Vector2.RIGHT, 0.0)


static func _pose(cam: MapCamera, px: Vector2, zoom: float) -> void:
	cam.set_target(px)
	var steps: int = roundi((zoom - cam.zoom_target()) / MapConst.ZOOM_STEP)
	for i: int in absi(steps):
		cam.zoom_step(signi(steps))
	cam.settle()


#Series images stay in memory until the series ends so the png writes do not stretch the frame gaps.
func _grab(view: MapView, shots: Array[Image], lines: Array[String], track: MapCamera) -> void:
	shots.append(view._vp.get_texture().get_image())
	lines.append(_line(shots.size() - 1, track))


func _line(i: int, track: MapCamera) -> String:
	var s: String = "%d %d %d" % [i, Time.get_ticks_msec(), Engine.get_frames_drawn()]
	if track != null:
		s += " z=%.4f t=%.2f,%.2f" % [track.zoom(), track.target().x, track.target().y]
	return s


#:frames with :gap, or FRAME_GAP_S apart when no gap is given.
func _gap_series(tree: SceneTree, view: MapView, shots: Array[Image], lines: Array[String]) -> void:
	var gap_ms: int = int(_spec["gap"])
	while shots.size() < int(_spec["frames"]):
		if gap_ms != 0:
			await tree.create_timer(FRAME_GAP_S if gap_ms < 0 else float(gap_ms) / 1000.0).timeout
		await RenderingServer.frame_post_draw
		_grab(view, shots, lines, null)


#One mouse motion to :at, then the notches WHEEL_GAP_S apart through MapView._gui_input, falling back to
#Input.parse_input_event when the view does not zoom; every drawn frame is kept until the camera rests SETTLE_S.
func _wheel_series(tree: SceneTree, view: MapView, shots: Array[Image], lines: Array[String]) -> void:
	var cam: MapCamera = view.camera()
	var spot: Vector2 = Vector2(_spec["at"]) * (view.size - Vector2.ONE)
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.position = _window_px(view, spot)
	mm.global_position = mm.position
	mm.device = MapView.SCRIPT_DEVICE
	Input.parse_input_event(mm)
	await tree.process_frame
	await tree.process_frame
	var motion_path: String = "parse_input_event"
	if not view._mouse_in:
		motion_path = "mouse enter notification and _gui_input"
		view.notification(Control.NOTIFICATION_MOUSE_ENTER)
		var local: InputEventMouseMotion = InputEventMouseMotion.new()
		local.position = spot
		local.global_position = spot
		local.device = MapView.SCRIPT_DEVICE
		view._gui_input(local)
	var notches: int = absi(int(_spec["wheel"]))
	var button: MouseButton = MOUSE_BUTTON_WHEEL_UP if int(_spec["wheel"]) > 0 else MOUSE_BUTTON_WHEEL_DOWN
	var paths: PackedStringArray = PackedStringArray()
	var t0: int = Time.get_ticks_msec()
	var sent: int = 0
	var rest_from: int = -1
	while shots.size() < int(_spec["frames"]):
		if sent < notches and Time.get_ticks_msec() - t0 >= roundi(float(sent) * WHEEL_GAP_S * 1000.0):
			var p: String = _notch(view, button, spot)
			if not paths.has(p):
				paths.append(p)
			sent += 1
		await RenderingServer.frame_post_draw
		_grab(view, shots, lines, cam)
		var now: int = Time.get_ticks_msec()
		if sent < notches or not cam.is_settled() or cam.is_moving():
			rest_from = -1
		elif rest_from < 0:
			rest_from = now
		elif now - rest_from >= roundi(SETTLE_S * 1000.0):
			break
	print("MAPSHOT wheel %d notches at band px %.0f,%.0f via %s; motion via %s, mouse_in %s; %d frames"
		% [int(_spec["wheel"]), spot.x, spot.y, ", ".join(paths), motion_path, view._mouse_in, shots.size() - 1])


#Press and release of one notch; returns the path that zoomed the camera.
func _notch(view: MapView, button: MouseButton, spot: Vector2) -> String:
	var cam: MapCamera = view.camera()
	var before: float = cam.zoom_target()
	for pressed: bool in [true, false]:
		view._gui_input(_wheel_event(button, pressed, spot))
	if cam.zoom_target() != before or cam.is_aiming():
		return "_gui_input"
	for pressed: bool in [true, false]:
		Input.parse_input_event(_wheel_event(button, pressed, _window_px(view, spot)))
	return "parse_input_event"


static func _wheel_event(button: MouseButton, pressed: bool, at: Vector2) -> InputEventMouseButton:
	var mb: InputEventMouseButton = InputEventMouseButton.new()
	mb.button_index = button
	mb.factor = 1.0
	mb.device = MapView.SCRIPT_DEVICE
	mb.pressed = pressed
	mb.position = at
	mb.global_position = at
	return mb


#Window px of band px spot, through the canvas and the window stretch.
static func _window_px(view: MapView, spot: Vector2) -> Vector2:
	return view.get_viewport().get_final_transform() * (view.get_global_transform_with_canvas() * spot)


#The target moves at a constant rate from the shot point to sweep_end over SWEEP_S, set once per drawn frame.
func _sweep_series(view: MapView, px: Vector2, shots: Array[Image], lines: Array[String]) -> void:
	var cam: MapCamera = view.camera()
	var from: Vector2 = MapCamera.clamp_img(px)
	var to: Vector2 = sweep_end(from, String(_spec["sweep"]))
	var t0: int = Time.get_ticks_usec()
	while shots.size() < int(_spec["frames"]):
		var f: float = minf(1.0, float(Time.get_ticks_usec() - t0) / (SWEEP_S * 1000000.0))
		cam.set_target(from.lerp(to, f))
		await RenderingServer.frame_post_draw
		_grab(view, shots, lines, cam)
		if f >= 1.0:
			break
	print("MAPSHOT sweep %s from %.1f,%.1f to %.1f,%.1f; %d frames" % [_spec["sweep"], from.x, from.y, to.x, to.y,
		shots.size() - 1])


#Presses the drag button at the band centre through MapView._gui_input and moves the cursor at a constant rate toward
#the screen point of the :drag target mirrored through the shot point, one motion per drawn frame.
func _drag_series(view: MapView, px: Vector2, shots: Array[Image], lines: Array[String]) -> void:
	var cam: MapCamera = view.camera()
	var from: Vector2 = MapCamera.clamp_img(px)
	var mirror: Vector2 = from * 2.0 - MapCamera.clamp_img(Vector2(_spec["drag"]))
	var sp: Variant = MapCurve.screen_point(cam, MapSpace.img_to_world(mirror, cam.ground_y(mirror)))
	var a: Vector2 = view.size * 0.5
	var b: Vector2 = a if sp == null else (sp as Vector2) / Vector2(view._vp.size) * view.size
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MapCameraInput.DRAG_BUTTON
	press.device = MapView.SCRIPT_DEVICE
	press.pressed = true
	press.position = a
	view._gui_input(press)
	var prev: Vector2 = a
	var t0: int = Time.get_ticks_usec()
	var rest_from: int = -1
	while shots.size() < int(_spec["frames"]):
		var f: float = minf(1.0, float(Time.get_ticks_usec() - t0) / (SWEEP_S * 1000000.0))
		var mm: InputEventMouseMotion = InputEventMouseMotion.new()
		mm.device = MapView.SCRIPT_DEVICE
		mm.position = a.lerp(b, f)
		mm.relative = mm.position - prev
		prev = mm.position
		if mm.relative != Vector2.ZERO:
			view._gui_input(mm)
		await RenderingServer.frame_post_draw
		_grab(view, shots, lines, cam)
		if f < 1.0:
			continue
		var now: int = Time.get_ticks_msec()
		if rest_from < 0:
			rest_from = now
		elif now - rest_from >= roundi(SETTLE_S * 1000.0):
			break
	press.pressed = false
	press.position = prev
	view._gui_input(press)
	print("MAPSHOT drag from %.1f,%.1f band px %.0f,%.0f to %.0f,%.0f; %d frames" % [from.x, from.y, a.x, a.y, b.x, b.y,
		shots.size() - 1])


#Rests :hold seconds with the camera left where the motion ended, saving the first drawn frame of every HOLD_GAP_S.
func _hold(view: MapView, shots: Array[Image], lines: Array[String]) -> void:
	var hold_ms: int = roundi(float(_spec["hold"]) * 1000.0)
	if hold_ms <= 0:
		return
	var gap_ms: int = roundi(HOLD_GAP_S * 1000.0)
	var t0: int = Time.get_ticks_msec()
	var next: int = gap_ms
	var start: int = shots.size()
	while true:
		await RenderingServer.frame_post_draw
		var t: int = Time.get_ticks_msec() - t0
		if t < next:
			continue
		_grab(view, shots, lines, view.camera())
		next += gap_ms
		if t >= hold_ms:
			break
	print("MAPSHOT hold %.1f s; %d frames" % [float(_spec["hold"]), shots.size() - start])


#Writes the band image, the series frames and the frames file of quality q.
func _save_series(shots: Array[Image], lines: Array[String], q: int) -> String:
	var stem: String = "%s_q%d" % [_label, q]
	for i: int in shots.size():
		var err: String = _save(shots[i], stem + (".png" if i == 0 else "_f%03d.png" % i))
		if err != "":
			return err
	if lines.is_empty():
		return ""
	var path: String = _out.path_join(stem + ("_frames_night.txt" if _spec["night"] else "_frames.txt"))
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "cannot write " + path
	f.store_string("\n".join(PackedStringArray(lines)) + "\n")
	f.close()
	return ""


#The first refresh at min - warm clears every delay, then STEP_CHECK_MIN refreshes step the yields up to min.
func _warm(tree: SceneTree, view: MapView, to: int) -> String:
	var rig: MapVehicleRig = view.get_node_or_null("VehicleRig") as MapVehicleRig
	if rig == null:
		return "MapView has no VehicleRig"
	for m: int in range(to - int(_spec["warm"]), to + 1, MapVehicleConst.STEP_CHECK_MIN):
		CampaignClock.minutes = m
		rig.sim().refresh(m, true)
	CampaignClock.minutes = to
	rig.sim().refresh(to, true)
	await tree.process_frame
	print("MAPSHOT warm %d from %d to %d delays %s" % [_spec["warm"], to - int(_spec["warm"]), to, delay_list(rig.sim().delays())])
	return ""


#The harness boot skips GameHUD._wire, so the menu grid would show as blank tiles; hide it and any open popup.
static func hide_hud_menu(tree: SceneTree) -> void:
	for node: Node in tree.root.find_children("*", "", true, false):
		if node is MainMenuToggle:
			(node as MainMenuToggle).set_menu_visible(false)
		elif node is GameHUD and (node as GameHUD).popup() != null and (node as GameHUD).popup().is_open():
			(node as GameHUD).popup().close()


func _on_rendered() -> void:
	_rendered = true


#Screen px are the SubViewport px of the saved <label>_q<q> image; px is the shot point in image px.
func _print_probes(cam: MapCamera, px: Vector2, q: int) -> void:
	var probes: Array = _spec["probes"]
	for i: int in probes.size():
		var p: Vector3 = probes[i]
		var img: Vector2 = Vector2(p.x, p.z) + Vector2(MapConst.PAD_L, MapConst.PAD_T)
		var at: Variant = MapCurve.screen_point(cam, MapSpace.img_to_world(img, cam.ground_y(img) if _spec["ground"][i] else p.y))
		var s: Vector2 = at if at != null else Vector2(-1.0, -1.0)
		var xyz: String = "%s,%s,%s" % [String.num(p.x, 3), "g" if _spec["ground"][i] else String.num(p.y, 3), String.num(p.z, 3)]
		print("MAPSHOT probe %d %s -> %.1f,%.1f q%d" % [i, xyz, s.x, s.y, q])
	var c: Vector2 = cam.unproject_position(MapCurve.bend(MapSpace.img_to_world(px, cam.ground_y(px))))
	print("MAPSHOT centre -> %.1f,%.1f q%d" % [c.x, c.y, q])


#Waits for chunk streaming to finish, then marks the gate dirty and arms it and waits for frame_rendered or the
#timeout; false on either timeout.
func _await_gate(tree: SceneTree, view: MapView) -> bool:
	for i: int in STREAM_TIMEOUT:
		if not view.streaming():
			break
		await tree.process_frame
	if view.streaming():
		return false
	for i: int in STREAM_TIMEOUT:
		if not view.layers().any(func(l: MapLayer) -> bool: return l.is_fading()):
			break
		await tree.process_frame
	_rendered = false
	var gate: MapRenderGate = view.gate()
	gate.reapply()
	for i: int in GATE_TIMEOUT:
		await tree.process_frame
		if _rendered:
			return true
	return false


func _shoot_kit(host: Node) -> String:
	var tree: SceneTree = host.get_tree()
	var id: String = _label.get_slice("#", 0)
	var v: int = int(_label.get_slice("#", 1)) if _label.contains("#") else -1
	var m: PixelModel = KitProbe.build(id, v)
	if m == null:
		return "PixelKitBuilder.build gave no model for %s variant %d" % [id, v]
	var atlas: PixelAtlas = PixelAtlas.load_default()
	if atlas == null:
		return "PixelAtlas.load_default failed"
	var mesh: ArrayMesh = KitProbe.mesh(m, 1.0, atlas)
	if mesh == null:
		return "PixelMeshBuilder.build gave no mesh"
	var mat: Material = load(PROP_MATERIAL) as Material if ResourceLoader.exists(PROP_MATERIAL) else null
	if mat == null:
		return "missing " + PROP_MATERIAL
	MapWorldBind.bind_globals()
	MapUniforms.bind_texture(&"map_prop_atlas", atlas.texture)
	MapUniforms.bind_texture(&"map_prop_light", atlas.light)
	MapUniforms.bind_texture(&"map_group_state", MapGroupState.texture())
	MapUniforms.set_night(night_of(_spec))
	var vp: SubViewport = SubViewport.new()
	vp.size = KIT_SIZE
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var model: MeshInstance3D = MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = mat
	vp.add_child(model)
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	host.add_child(vp)
	cam.current = true
	for shot: Array in [["top", MapConst.CAM_PITCH_DEG], ["side", 15.0]]:
		_frame(cam, mesh.get_aabb(), float(shot[1]))
		for i: int in KIT_FRAMES:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		var err: String = _save(vp.get_texture().get_image(), "%s_kit_%s.png" % [_label, shot[0]])
		if err != "":
			return err
	vp.queue_free()
	return ""


#Pitches the camera down by pitch_deg and sizes the orthographic view to the box corners in camera space.
func _frame(cam: Camera3D, box: AABB, pitch_deg: float) -> void:
	var basis: Basis = Basis.from_euler(Vector3(-deg_to_rad(pitch_deg), 0.0, 0.0))
	var c: Vector3 = box.get_center()
	var dist: float = box.get_longest_axis_size() * 2.0 + 10.0
	cam.transform = Transform3D(basis, c + basis.z * dist)
	var half: float = 0.0
	for i: int in 8:
		var q: Vector3 = (box.get_endpoint(i) - c) * basis
		half = maxf(half, maxf(absf(q.x), absf(q.y)))
	cam.size = maxf(0.01, half * 2.0 * FRAME_MARGIN)
	cam.near = 0.05
	cam.far = dist * 2.0 + box.get_longest_axis_size()


func _save(img: Image, file: String) -> String:
	if img == null or img.is_empty():
		return "empty image for " + file
	var path: String = _out.path_join(file.trim_suffix(".png") + "_night.png" if _spec["night"] else file)
	if img.save_png(path) != OK:
		return "cannot write " + path
	var shown: String = ProjectSettings.globalize_path(path) if path.begins_with("user://") else path
	print("SHOT %s %dx%d" % [shown, img.get_width(), img.get_height()])
	return ""
