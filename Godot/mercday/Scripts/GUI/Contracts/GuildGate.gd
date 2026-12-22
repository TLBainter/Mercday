class_name GuildGate extends RefCounted

#What the guild hall's construction closes on the contract screens. A game with no placed hall closes nothing.

const TITLE: String = "Guild Hall Under Construction"
const FLEET_TEXT: String = "Airships docked: %d of %d"
const HOVER_TEXT: String = "Airship hovering at %s"
const HOVER_UNNAMED: String = "a dock"
const LINE_JOIN: String = "\n"


static func reason(feature: StringName) -> String:
	if not GuildHallState.is_placed():
		return ""
	return GuildBuild.blocked(feature)


static func contracts_reason() -> String:
	return reason(GuildBuild.FEATURE_CONTRACTS)


#Mode key -> reason for every travel mode the hall currently closes; every mode but foot while onboarding holds
#travel to foot, placed hall or not.
static func mode_bars() -> Dictionary:
	var out: Dictionary = {}
	if Onboarding.flag(&"foot_only", false):
		for feature: StringName in GuildBuild.TRAVEL_PARTS:
			var lock: String = GuildBuild.blocked(feature)
			out[String(feature)] = lock if lock != "" else GuildBuild.unbuilt_text(feature)
		return out
	for feature: StringName in GuildBuild.TRAVEL_PARTS:
		var why: String = reason(feature)
		if why != "":
			out[String(feature)] = why
	return out


#The dock count line, or "" when the hall has no airships.
static func fleet_text() -> String:
	if not GuildHallState.is_placed() or GuildBuild.fleet() <= 0:
		return ""
	return FLEET_TEXT % [GuildBuild.docked(), GuildBuild.fleet()]


#One line per airship hovering at a dock, naming the dock; empty without a placed hall.
static func hover_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	if not GuildHallState.is_placed():
		return out
	for rec: Dictionary in GuildBuild.fleet_records():
		if int(rec["state"]) == AirshipTimeline.State.HOVER:
			out.append(HOVER_TEXT % dock_name(rec["dock"]))
	return out


#The dock count line followed by one hover line per hovering airship, or "" when the hall has no airships.
static func fleet_line() -> String:
	var fleet: String = fleet_text()
	if fleet == "":
		return ""
	var parts: PackedStringArray = [fleet]
	parts.append_array(hover_lines())
	return LINE_JOIN.join(parts)


#Name of the city or capital whose footprint holds the image px p, HOVER_UNNAMED when none is known.
static func dock_name(p: Vector2) -> String:
	var ms: MapSettlements = MapSettlements.load_default()
	var i: int = ms.town_at(p) if ms != null else -1
	var name: String = ms.name_of(i) if i >= 0 else ""
	return name if name != "" else HOVER_UNNAMED
