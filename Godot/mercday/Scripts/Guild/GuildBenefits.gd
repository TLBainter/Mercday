class_name GuildBenefits
extends RefCounted

#What each guild hall part level is worth. The values are kept and shown in the build tree; the systems named at
#each function still have to read them before they change play.

const CLIENT_OPINION: Array[int] = [0, 5, 10, 20]
const ROOM_SPEED: Array[float] = [0.0, 1.0, 1.25, 1.5, 2.0]
const CARAVAN_DISCOUNT_PER_KM: Array[int] = [0, 0, 2, 5, 7]
const CARAVAN_KM_PER_DAY: Array[int] = [0, 0, 5, 15, 25]
const TRAIN_DISCOUNT_PER_KM: Array[int] = [0, 0, 2, 5, 10]
const AIRSHIP_DISCOUNT_PER_KM: Array[int] = [0, 0, 5, 7, 10, 10]
const TELEPORT_DISCOUNT_PCT: Array[int] = [0, 0, 10, 20, 35]
const STORAGE_SLOTS: Array[int] = [0, 20, 40, 80, 150]
#Room -> the stat or reward it trains.
const TRAINING_ROOMS: Dictionary = {&"stage": "wile", &"gym": "vigor", &"obstacle": "dexterity",
	&"library": "cognition", &"sparring": "xp"}
const HAPPINESS_ROOMS: Array[StringName] = [&"statue", &"sauna", &"rec"]


#Main Hall bonus to client opinion. IssuerOpinion should add this when a client rates the guild.
static func client_opinion_bonus() -> int:
	return _at(CLIENT_OPINION, GuildBuild.level(GuildBuild.PART_MAIN))


#Training speed of a stat room. Needs the idle training system that raises the stat while mercs sit at the guild.
static func training_speed(room: StringName) -> float:
	if not TRAINING_ROOMS.has(room):
		return 0.0
	return ROOM_SPEED[clampi(GuildBuild.level(room), 0, ROOM_SPEED.size() - 1)]


#Stables discount in notes per km. Travel pricing in RouteMeasure should subtract this from caravan legs.
static func caravan_discount_per_km() -> int:
	return _at(CARAVAN_DISCOUNT_PER_KM, GuildBuild.level(GuildBuild.PART_STABLES))


#Stables bonus to caravan km per day. The travel time estimate should add this to the caravan daily distance.
static func caravan_km_per_day_bonus() -> int:
	return _at(CARAVAN_KM_PER_DAY, GuildBuild.level(GuildBuild.PART_STABLES))


#Train Station discount in notes per km. Travel pricing should subtract this from train legs.
static func train_discount_per_km() -> int:
	return _at(TRAIN_DISCOUNT_PER_KM, GuildBuild.level(GuildBuild.PART_STATION))


#Sky-docks discount in notes per km. Travel pricing should subtract this from airship legs.
static func airship_discount_per_km() -> int:
	return _at(AIRSHIP_DISCOUNT_PER_KM, GuildBuild.level(GuildBuild.PART_SKYDOCKS))


#Teleportation Tower discount in percent. Teleport pricing should take this off the fare once teleport travel exists.
static func teleport_discount_pct() -> int:
	return _at(TELEPORT_DISCOUNT_PCT, GuildBuild.level(GuildBuild.PART_TELEPORT))


#Barracks item slots. The guild inventory should cap stored weapons, armor and items at this.
static func storage_slots() -> int:
	return _at(STORAGE_SLOTS, GuildBuild.level(GuildBuild.PART_BARRACKS))


#Summed levels of the leisure rooms. Merc happiness (VacationDesire) should lift resident mercs by this.
static func happiness_levels() -> int:
	var total: int = 0
	for room: StringName in HAPPINESS_ROOMS:
		total += GuildBuild.level(room)
	return total


static func _at(table: Array[int], lv: int) -> int:
	return table[clampi(lv, 0, table.size() - 1)]
