class_name GuildResidents
extends RefCounted

#Who is at the guild hall and where: roster mercs not on a contract, away or on vacation. Every ROTATE_SEC each
#resident takes a built, usable room by a hash of their id and the time bucket, within the room capacity; resting
#mercs take a bedroom, else the Tavern, else the Main Hall. A resident no room can hold stands on the plaza.
#Activities, energy, mood and times are display values with no effect on stats or energy.

const ROTATE_SEC: int = 120
const KIND_BED: StringName = &"bed"
const BED_PREFIX: String = "bed:"
const KEY_PLAZA: String = "plaza"
const PART_TAVERN: StringName = &"tavern"
const PART_SPARRING: StringName = &"sparring"
const PART_REC: StringName = &"rec"
#Residents a room holds by level, from level 1; bed is one bedroom by bedroom quality.
const CAPACITY: Dictionary = {&"main": [12, 14, 16, 20], &"tavern": [8, 12, 16, 24], &"stage": [2, 3, 4, 5],
	&"library": [3, 4, 5, 6], &"gym": [3, 4, 5, 6], &"obstacle": [2, 3, 4, 5], &"sparring": [2, 2, 4, 4],
	&"rec": [4, 5, 6, 8], &"sauna": [4, 6, 8], &"barracks": [6, 8, 10, 12], &"stables": [4, 6, 8, 10],
	&"station": [10, 12, 14, 16], &"teleport": [2, 3, 4, 6], &"skydocks": [8, 10, 12, 14], &"bed": [1, 1, 1, 2]}
#Room kind -> [activity, trained stat]; an empty stat is a room that trains nothing.
const ACTIVITY: Dictionary = {&"main": ["Reading the job board", ""], &"tavern": ["Having a drink", ""],
	&"stage": ["Rehearsing a set", "Wile"], &"library": ["Studying", "Cognition"], &"gym": ["Lifting weights", "Vigor"],
	&"obstacle": ["Running the course", "Dexterity"], &"sparring": ["Sparring", "XP"], &"rec": ["Unwinding", ""],
	&"sauna": ["Sweating it out", ""], &"barracks": ["Sorting gear", ""], &"stables": ["Grooming the horses", ""],
	&"station": ["Waiting on the platform", ""], &"teleport": ["Studying the circle", ""],
	&"skydocks": ["Watching the airships", ""], &"bed": ["Resting", ""]}
const ACTIVITY_IDLE: String = "Hanging around"
#Rec Room activity by the furniture each level adds.
const REC_ACTIVITIES: Array[String] = ["Lounging", "Playing table tennis", "Shooting pool", "Playing the piano"]
const SPARRING_WITH: String = "Sparring with %s"
const SPARRING_ALONE: String = "Waiting for a partner"
const RESTING_LEFT: String = "Resting - %dh to full"
const STATUS_RESTING: String = "Resting"
const STATUS_TRAINING: String = "Training"
const STATUS_CHATTING: String = "Chatting"
const STATUS_PREPARING: String = "Preparing"
const STATUS_COLORS: Dictionary = {STATUS_RESTING: Color("#9cc6ef"), STATUS_TRAINING: Color("#6cc36a"),
	STATUS_CHATTING: Color("#f2b33d"), STATUS_PREPARING: Color("#f28c28")}
const SOCIAL_ROOMS: Array[StringName] = [&"tavern", &"rec", &"sauna", &"main"]
const MOODS: Array[String] = ["Cheerful", "Content", "Restless", "Weary"]
const MOOD_COLORS: Array[Color] = [Color("#8fe08a"), Color("#6cc36a"), Color("#f2b33d"), Color("#f28c28")]
const MOOD_SEC: int = 600
#Activity speed by room level, from level 1.
const SPEED: Array[float] = [1.0, 1.25, 1.5, 2.0]
#Payroll statuses that keep a merc at the hall.
const AT_HALL: Array[int] = [GuiTypes.MercStatus.AVAILABLE, GuiTypes.MercStatus.RESTING,
	GuiTypes.MercStatus.PREPARING]
const MASK32: int = 0xFFFFFFFF


#Seconds the rotation reads: the system clock.
static func now_sec() -> int:
	return int(Time.get_unix_time_from_system())


static func bucket(now: int) -> int:
	return floori(float(now) / float(ROTATE_SEC))


#Seconds until the next rotation.
static func seconds_to_rotate(now: int) -> int:
	return ROTATE_SEC - posmod(now, ROTATE_SEC)


#One resident row: {id, name, tradition, color, resting}.
static func entry(id: int, name: String, tradition: String, resting: bool) -> Dictionary:
	return {"id": id, "name": name, "tradition": tradition, "color": GuiTypes.tradition_color(tradition),
		"resting": resting}


#Resident rows of the roster: alive mercs whose status keeps them at the hall, resting ones flagged.
static func gather() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for merc: MercenaryData in GameState.mercs:
		if merc == null or merc.is_dead:
			continue
		var status: int = int(GameState.merc_status(merc)["status"])
		if not AT_HALL.has(status):
			continue
		var trad: String = merc.tradition.tradition_name if merc.tradition != null else ""
		out.append(entry(merc.merc_uid, merc.merc_name, trad, status == GuiTypes.MercStatus.RESTING))
	return out


#Kind of a room key: the part id, bed for a bedroom key.
static func kind_of(key: String) -> StringName:
	return KIND_BED if key.begins_with(BED_PREFIX) else StringName(key)


#Level a room key stands at, as the hall draws it: a base part one above its build level, a built bedroom at its
#quality and never below 1.
static func level_of(key: String) -> int:
	if key.begins_with(BED_PREFIX):
		return maxi(1, GuildBuild.bed_quality()) if key.substr(BED_PREFIX.length()).to_int() <= GuildBuild.beds() else 0
	if key == KEY_PLAZA:
		return 1
	var id: StringName = StringName(key)
	return GuildBuild.level(id) + (1 if GuildBuild.BASE_PARTS.has(id) else 0)


#Residents the room key holds at its level; 0 for a part that is not built or holds nobody. The plaza holds anyone.
static func capacity(key: String) -> int:
	if key == KEY_PLAZA:
		return 1 << 30
	var caps: Array = CAPACITY.get(kind_of(key), []) as Array
	var lv: int = level_of(key)
	if caps.is_empty() or lv < 1:
		return 0
	return int(caps[mini(caps.size(), lv) - 1])


static func speed_of(key: String) -> float:
	return SPEED[clampi(level_of(key), 1, SPEED.size()) - 1]


#Part rooms residents may use, in sheet order: built, not under construction and holding at least one.
static func rooms() -> Array[StringName]:
	var out: Array[StringName] = []
	for key: Variant in GuildBuild.parts():
		var id: StringName = key as StringName
		if id in GuildBuild.UNCOUNTED or GuildBuild.is_busy(id):
			continue
		if capacity(String(id)) > 0:
			out.append(id)
	return out


#Bedroom keys residents may use: every built bedroom, none while the bedroom quality is being raised.
static func bed_keys() -> Array[String]:
	var out: Array[String] = []
	if GuildBuild.is_busy(GuildBuild.KEY_BED_QUALITY):
		return out
	for i: int in GuildBuild.beds():
		out.append(BED_PREFIX + str(i + 1))
	return out


#Room key -> resident ids for the time bucket of now; rooms are filled in id order and never past capacity.
static func assign(residents: Array[Dictionary], now: int) -> Dictionary:
	var out: Dictionary = {}
	var b: int = bucket(now)
	var parts: Array[StringName] = rooms()
	var beds: Array[String] = bed_keys()
	var ordered: Array[Dictionary] = residents.duplicate()
	ordered.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return int(a["id"]) < int(c["id"]))
	var usable: Dictionary = {}
	for key: String in beds:
		usable[key] = true
	for id: StringName in parts:
		usable[String(id)] = true
	var opts: Array[String] = []
	for id: StringName in parts:
		if id != PART_SPARRING or ordered.size() > 1:
			opts.append(String(id))
	for r: Dictionary in ordered:
		var id: int = int(r["id"])
		var key: String = ""
		if bool(r["resting"]):
			var rest_opts: Array[String] = beds.duplicate()
			rest_opts.append(String(PART_TAVERN))
			rest_opts.append(String(GuildBuild.PART_MAIN))
			key = _first_free(rest_opts, 0, out, usable)
		elif not opts.is_empty():
			key = _first_free(opts, floori(hash01(id * 97 + b) * opts.size()), out, usable)
		if key == "":
			key = KEY_PLAZA
		if not out.has(key):
			out[key] = []
		(out[key] as Array).append(id)
	return out


#The first usable key of keys from start, wrapping, with a free place; "" when every one is full or not usable.
static func _first_free(keys: Array[String], start: int, taken: Dictionary, usable: Dictionary) -> String:
	var n: int = keys.size()
	for i: int in n:
		var key: String = keys[(start + i) % n]
		if usable.has(key) and (taken.get(key, []) as Array).size() < capacity(key):
			return key
	return ""


#Room key of resident id in an assign() result; "" when the id is not there.
static func room_of(id: int, assignment: Dictionary) -> String:
	for key: Variant in assignment:
		if (assignment[key] as Array).has(id):
			return str(key)
	return ""


#Status shown for a resident in the room key: bedrooms and resting mercs rest, stat rooms train, social rooms chat.
static func status_of(key: String, resting: bool) -> String:
	var kind: StringName = kind_of(key)
	if resting or kind == KIND_BED:
		return STATUS_RESTING
	if str((ACTIVITY.get(kind, ["", ""]) as Array)[1]) != "":
		return STATUS_TRAINING
	if kind in SOCIAL_ROOMS:
		return STATUS_CHATTING
	return STATUS_PREPARING


#One row per resident of room key: the entry plus activity, stat, progress (-1 without a stat), speed, energy,
#mood, mood_color, status, status_color and remain_min.
static func occupants(key: String, residents: Array[Dictionary], assignment: Dictionary, now: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Array = assignment.get(key, []) as Array
	var by_id: Dictionary = {}
	for r: Dictionary in residents:
		by_id[int(r["id"])] = r
	var kind: StringName = kind_of(key)
	var lv: int = level_of(key)
	var sp: float = speed_of(key)
	var act: Array = ACTIVITY.get(kind, [ACTIVITY_IDLE, ""]) as Array
	var stat: String = str(act[1])
	var t: float = float(now)
	for v: Variant in ids:
		var id: int = int(v)
		if not by_id.has(id):
			continue
		var row: Dictionary = (by_id[id] as Dictionary).duplicate()
		var rest: bool = kind == KIND_BED or bool(row["resting"])
		var energy: int = roundi(30.0 + fposmod(t / 20.0 * sp + id * 7.0, 60.0)) if rest \
			else roundi(55.0 + hash01(id * 5 + 1) * 40.0)
		var text: String = str(act[0])
		if kind == PART_SPARRING:
			text = SPARRING_ALONE
			for other: Variant in ids:
				if int(other) != id and by_id.has(int(other)):
					text = SPARRING_WITH % str((by_id[int(other)] as Dictionary)["name"]).get_slice(" ", 0)
					break
		elif kind == PART_REC:
			text = REC_ACTIVITIES[mini(clampi(lv, 1, REC_ACTIVITIES.size()) - 1, floori(hash01(id + 9) * lv))]
		var to_full: int = maxi(1, roundi((100 - energy) / (8.0 * sp)))
		if kind == KIND_BED:
			text = RESTING_LEFT % to_full
		var status: String = status_of(key, rest)
		var mood: int = floori(hash01(id * 13 + floori(t / MOOD_SEC)) * MOODS.size())
		var span: int = 30 + floori(hash01(id * 31 + bucket(now)) * 210.0)
		var remain: int = maxi(1, roundi((100 - energy) / (8.0 * sp) * 60.0)) if rest \
			else maxi(1, roundi(span * float(seconds_to_rotate(now)) / ROTATE_SEC))
		row["activity"] = text
		row["stat"] = stat
		row["progress"] = fposmod(t / 90.0 * sp + hash01(id * 3) * 100.0, 100.0) / 100.0 if stat != "" else -1.0
		row["speed"] = sp
		row["energy"] = energy
		row["mood"] = MOODS[mood]
		row["mood_color"] = MOOD_COLORS[mood]
		row["status"] = status
		row["status_color"] = STATUS_COLORS[status]
		row["remain_min"] = remain
		out.append(row)
	return out


#Stable hash of n in [0, 1).
static func hash01(n: int) -> float:
	var h: int = _mul32(n & MASK32, 2654435761)
	h ^= h >> 15
	h = _mul32(h, 2246822519)
	h ^= h >> 13
	return float(h & MASK32) / 4294967296.0


#a times b modulo 2^32 for a and b below 2^32, without 64 bit overflow.
static func _mul32(a: int, b: int) -> int:
	var lo: int = a * (b & 0xFFFF)
	var hi: int = (a * (b >> 16)) & 0xFFFF
	return (lo + (hi << 16)) & MASK32
