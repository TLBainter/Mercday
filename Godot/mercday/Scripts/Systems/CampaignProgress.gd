class_name CampaignProgress

#Campaign totals that no single system owns: real play time, the beaten flag and the options chosen at the start.

#Seconds played in earlier sessions of this campaign.
static var played_before_s: float = 0.0
static var beaten: bool = false
#Start nation, difficulty and whether onboarding runs.
static var options: Dictionary = {}

static var _since_msec: int = Time.get_ticks_msec()


#Played time of this campaign: earlier sessions plus the seconds since it was started or loaded in this process.
static func playtime_s() -> int:
	return int(played_before_s + _session_s())


static func reset() -> void:
	played_before_s = 0.0
	beaten = false
	options = {}
	_since_msec = Time.get_ticks_msec()


static func to_dict() -> Dictionary:
	return {"played_before_s": played_before_s + _session_s(), "beaten": beaten, "options": options.duplicate(true)}


#Keys missing from d keep their value, so the options section and the progress section each hand over their half.
static func from_dict(d: Dictionary) -> void:
	if d.has("played_before_s"):
		played_before_s = float(d["played_before_s"])
		_since_msec = Time.get_ticks_msec()
	if d.has("beaten"):
		beaten = bool(d["beaten"])
	if d.has("options"):
		options = (d["options"] as Dictionary).duplicate(true)


static func _session_s() -> float:
	return float(Time.get_ticks_msec() - _since_msec) / 1000.0
