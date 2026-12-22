class_name GuildBuildText
extends RefCounted

#Names, icons and wording the guild build screens share: part icons, category names, durations and the level and
#cost lines of a part.

#The renovate button icon; every screen reads this one constant.
const RENOVATE_ICON: String = "g_renovate"
const BEDROOM_ICON: String = "g_bedroom"
const LOCK_ICON: String = "lock"
const BED_NAME: String = "Bedrooms"
const FULLY_UPGRADED: String = "Fully Upgraded"
const SECTION_NAMES: Dictionary = {&"hall": "Hall", &"travel": "Travel", &"training": "Training",
	&"leisure": "Leisure", &"bedroom": "Hall", &"renovate": "Guild Hall"}


static func icon_id(id: StringName) -> String:
	if id == GuildBuild.KEY_RENOVATE:
		return RENOVATE_ICON
	if id == GuildBuild.KEY_BEDS or id == GuildBuild.KEY_BED_QUALITY:
		return BEDROOM_ICON
	return "g_%s" % id


static func part_label(id: StringName) -> String:
	if id == GuildBuild.KEY_BEDS:
		return BED_NAME
	var p: GuildPartData = GuildBuild.part(id)
	return p.part_name if p != null else String(id)


static func category_name(id: StringName) -> String:
	var p: GuildPartData = GuildBuild.part(id)
	return str(SECTION_NAMES.get(p.section, "Guild")) if p != null else "Guild"


#"2 Days", "1 Day, 4 Hours, 26 Minutes"; zero parts are left out.
static func duration(minutes: int) -> String:
	if minutes <= 0:
		return "Instant"
	var bits: Array[String] = []
	var units: Array = [["Day", 1440], ["Hour", 60], ["Minute", 1]]
	var left: int = minutes
	for unit: Array in units:
		var n: int = left / int(unit[1])
		left -= n * int(unit[1])
		if n > 0:
			bits.append("%d %s%s" % [n, unit[0], "" if n == 1 else "s"])
	return ", ".join(bits)


#"Level 0 / 4", "Level 2 / 3" or "3 / 12 Bedrooms".
static func level_line(id: StringName) -> String:
	var lv: int = GuildBuild.level(id)
	var mx: int = GuildBuild.max_level(id)
	if id == GuildBuild.KEY_BEDS:
		return "%d / %d Bedrooms" % [lv, mx]
	return "Level %d / %d" % [lv, mx]


static func level_text(id: StringName, level: int) -> String:
	var p: GuildPartData = GuildBuild.part(id)
	return p.level_text(level) if p != null else ""


#"Building", "Upgrading" or "Renovating" for the job of key.
static func job_verb(key: StringName) -> String:
	if key == GuildBuild.KEY_RENOVATE:
		return "Renovating"
	var to: int = int(GuildBuild.job(key).get("to", 1))
	var first: bool = to == 1 and not GuildBuild.BASE_PARTS.has(key)
	return "Building" if first or key == GuildBuild.KEY_BEDS else "Upgrading"


#"Building: 1 Day, 4 Hours, 26 Minutes left" for a running job.
static func job_line(key: StringName) -> String:
	return "%s: %s left" % [job_verb(key), duration(GuildBuild.minutes_left(key))]


static func _stage_after(id: StringName) -> String:
	var to: int = GuildBuild.level(id) + 1
	return GuildBuild.STAGES[clampi(to, 0, GuildBuild.STAGES.size() - 1)]


#The title of the confirm dialog for the next level of id.
static func confirm_title(id: StringName) -> String:
	var to: int = GuildBuild.level(id) + 1
	if id == GuildBuild.KEY_RENOVATE:
		return "Renovate to %s?" % _stage_after(id)
	if id == GuildBuild.KEY_BEDS:
		return "Build Bedroom %d?" % to
	if id == GuildBuild.KEY_BED_QUALITY:
		return "Upgrade Bedrooms to Level %d?" % to
	if not GuildBuild.is_built(id):
		return "Build %s?" % part_label(id)
	return "Upgrade %s to Level %d?" % [part_label(id), to]


static func confirm_body(id: StringName) -> String:
	if id == GuildBuild.KEY_RENOVATE:
		return "The whole compound is rebuilt in the %s style." % _stage_after(id)
	return level_text(id, GuildBuild.level(id) + 1)


static func confirm_verb(id: StringName) -> String:
	if id == GuildBuild.KEY_RENOVATE:
		return "Renovate"
	return "Build" if not GuildBuild.is_built(id) or id == GuildBuild.KEY_BEDS else "Upgrade"


#The wording of a build time: "2 Days to build", "1 Day to upgrade".
static func time_line(id: StringName, minutes: int) -> String:
	var verb: String = "build" if not GuildBuild.is_built(id) or id == GuildBuild.KEY_BEDS else "upgrade"
	if id == GuildBuild.KEY_RENOVATE:
		verb = "renovate"
	return "%s to %s" % [duration(minutes), verb]
