class_name GuildConstruction
extends RefCounted

#Moves guild hall jobs to completion on the campaign clock: a job whose end minute has passed stands its part at the
#new level, runs the part's completion call and posts a Construction Complete notification.

#Game minutes for a first build or a new bedroom, and for any other upgrade, when the sheet has no row.
const BUILD_MIN: int = 2880
const UPGRADE_MIN: int = 1440
const NOTIFY_KIND: String = "Guild"

#Callables run after each completion with (key: StringName, level: int).
static var completed_hooks: Array[Callable] = []

static var _clock: ClockRunner = null
static var _on_ticked: Callable = Callable()


#Follows the clock so every tick completes the jobs that came due; a second attach moves to the new clock.
static func attach(clock: ClockRunner) -> void:
	detach()
	if clock == null:
		return
	_clock = clock
	_on_ticked = func(_from_minute: int, to_minute: int) -> void: tick(to_minute)
	_clock.ticked.connect(_on_ticked)


static func detach() -> void:
	if _clock != null and is_instance_valid(_clock) and _clock.ticked.is_connected(_on_ticked):
		_clock.ticked.disconnect(_on_ticked)
	_clock = null
	_on_ticked = Callable()


#Completes every job with end_min <= now, earliest first; returns [{key, level}] in completion order.
static func tick(now: int = CampaignClock.now(), notify: bool = true) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	var jobs: Dictionary = GuildBuild.jobs()
	for key: StringName in jobs:
		var end_min: int = int((jobs[key] as Dictionary)["end_min"])
		if end_min <= now:
			due.append({"key": key, "end_min": end_min})
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["end_min"]) < int(b["end_min"]))
	var out: Array[Dictionary] = []
	for entry: Dictionary in due:
		var key: StringName = entry["key"]
		var to: int = GuildBuild.finish_job(key)
		if to < 0:
			continue
		on_completed(key, to)
		if notify:
			post_notification(key, to)
		out.append({"key": key, "level": to})
	return out


#The completion call of each part: the Train Station lays the rail branch, the Stables lay the hall path.
static func on_completed(key: StringName, to: int) -> void:
	if key == GuildBuild.PART_STATION and to >= 1:
		GuildHallSetup.on_station_completed(to)
	elif key == GuildBuild.PART_STABLES and to >= 1:
		GuildHallSetup.on_stables_completed(to)
	for hook: Callable in completed_hooks.duplicate():
		if hook.is_valid():
			hook.call(key, to)


static func post_notification(key: StringName, to: int) -> NotificationData:
	return NotificationCenter.push(NotificationData.TYPE_GUILD_BUILT, trigger_id(key, to),
		{"name": completion_text(key, to), "key": String(key), "to": to},
		NotificationData.Urgency.INFORMATIONAL, NOTIFY_KIND)


#One trigger id per part and level.
static func trigger_id(key: StringName, to: int) -> int:
	return GuildBuild.parts().keys().find(key) * 100 + to


#"Barracks - Level 1", "Bedroom 3 built", "Renovation: Gilded".
static func completion_text(key: StringName, to: int) -> String:
	if key == GuildBuild.KEY_BEDS:
		return "Bedroom %d built" % to
	if key == GuildBuild.KEY_RENOVATE:
		return "Renovation: %s" % GuildBuild.STAGES[clampi(to, 0, GuildBuild.STAGES.size() - 1)]
	var p: GuildPartData = GuildBuild.part(key)
	return "%s - Level %d" % [p.part_name if p != null else String(key), to]
