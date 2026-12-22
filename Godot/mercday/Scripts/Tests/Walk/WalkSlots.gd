extends RefCounted

#The save slots of the walk suites, kept under a scratch save root: a donor walk saves one slot at each chapter label,
#a leg loads one and checks that it opens where the donor stood at that label.

const WalkCases := preload("res://Scripts/Tests/Walk/WalkCases.gd")
const FLOW_CASES: GDScript = preload("res://Scripts/Tests/OnboardingFlowCases.gd")
const SAFE_MS: int = 20000
#The slot saved after the onboarding finished.
const DONE: StringName = &"done"

#Label to slot, for the donor saves and for the relay saves of the legs.
var _slots: Dictionary = {}
var _relays: Dictionary = {}
#Chapter label to {row, nation, site_id, guild_name} as the donor walk held them.
var _kept: Dictionary = {}
#"<label>" or "<label> relay" to the reason its save does not hold the section of that point, empty when it does.
var _saved: Dictionary = {}
var longest_save_ms: int = 0


func open() -> void:
	SaveKit.scratch_root()


func close() -> void:
	SaveKit.clear_scratch()


func slot(label: StringName) -> String:
	return String(_slots.get(label, ""))


func relay(label: StringName) -> String:
	return String(_relays.get(label, ""))


#on_label hooks that save a slot the first time each of chapters is reached; each sets "save <label>" in ran.
func donor_hooks(ran: Dictionary, chapters: Array[StringName]) -> Dictionary:
	var out: Dictionary = {}
	for label: StringName in chapters:
		out[label] = {1: func(driver: WalkDriver) -> void:
			await save(driver, label)
			ran["save %s" % label] = true}
	return out


#A manual save at the first safe frame, kept under label, and whether the slot holds the onboarding section of the
#chapter (of a finished onboarding for DONE) for check_saves. Returns the slot, empty when none was written.
func save(driver: WalkDriver, label: StringName, relayed: bool = false) -> String:
	var safe: bool = await driver.wait_until(SaveGame.safe, SAFE_MS)
	var started: int = Time.get_ticks_msec()
	var written: String = SaveGame.save_manual("") if safe else ""
	longest_save_ms = maxi(longest_save_ms, Time.get_ticks_msec() - started)
	if relayed:
		_relays[label] = written
	else:
		_slots[label] = written
	var flow: OnboardingFlow = driver.flow if is_instance_valid(driver.flow) else null
	if not relayed and flow != null:
		_kept[label] = {"nation": flow.nation, "site_id": flow.site_id, "guild_name": GuildIdentity.guild_name}
	var section: Dictionary = FLOW_CASES._section(SaveGame.read_slot(written)) if written != "" else {}
	var runner: Dictionary = section.get("runner", {}) as Dictionary
	var held: bool = bool(section.get("active", false)) and String(runner.get("label", "")) == String(label)
	if label == DONE:
		held = section.has("active") and not bool(section["active"]) and runner.is_empty()
	var why: String = "" if written != "" and held else ("NO_SLOT %s" % label if written == "" else
		"active %s runner label '%s'" % [section.get("active", "<none>"), runner.get("label", "")])
	_saved["%s%s" % [label, " relay" if relayed else ""]] = why
	return written


#One check per label that its save holds the onboarding section of that point; a save never taken fails NO_SLOT.
func check_saves(res: Dictionary, tag: String, saved: Array[StringName], relayed: bool = false) -> void:
	for label: StringName in saved:
		var key: String = "%s%s" % [label, " relay" if relayed else ""]
		var why: String = String(_saved.get(key, "NO_SLOT %s" % label))
		TestFixtures.check(res, "%s: the save at %s holds the onboarding section of that point" % [tag, key], why == "",
			why)


#Keeps the first row the donor showed after each chapter label and prints each label with its ms since the attach.
func note(driver: WalkDriver) -> void:
	for i: int in driver.labels.size():
		var label: StringName = driver.labels[i]
		if not String(label).begins_with("ch_") or driver.labels.find(label) != i:
			continue
		var at: int = driver.label_at[i]
		var row: StringName = driver.shown[at] if at < driver.shown.size() else &""
		var kept: Dictionary = _kept.get(label, {}) as Dictionary
		kept["row"] = row
		_kept[label] = kept
		print("WALK LABEL %s at %d ms row %s" % [label, driver.label_ms[i], row])


#For a slot boot: the first row shown, the chapter, nation, site id and guild name match what the donor held at label,
#and the HUD runs the load of slot; sets "opened" in ran when done.
func open_checks(res: Dictionary, driver: WalkDriver, label: StringName, loaded: String, tag: String,
		ran: Dictionary) -> void:
	await driver.wait_until(func() -> bool: return not driver.shown.is_empty(), WalkCases.FIRST_LINE_MS)
	var kept: Dictionary = _kept.get(label, {}) as Dictionary
	var flow: OnboardingFlow = driver.flow if is_instance_valid(driver.flow) else null
	var first_label: StringName = driver.labels[0] if not driver.labels.is_empty() else &""
	var first_row: StringName = driver.shown[0] if not driver.shown.is_empty() else &""
	TestFixtures.check(res, "%s: the load opens on chapter %s at row %s" % [tag, label, kept.get("row", &"")],
		flow != null and first_label == label and flow.chapter == label and not kept.is_empty()
		and first_row == kept["row"], "first label %s chapter %s first row %s" % [first_label,
			flow.chapter if flow != null else &"", first_row])
	var now: Dictionary = {"nation": flow.nation if flow != null else -2, "site_id": flow.site_id if flow != null else "",
		"guild_name": GuildIdentity.guild_name}
	var want: Dictionary = {"nation": kept.get("nation", -3), "site_id": kept.get("site_id", ""),
		"guild_name": kept.get("guild_name", "")}
	TestFixtures.check(res, "%s: nation, site and guild name are those the donor held at %s" % [tag, label],
		now == want, "now %s donor %s" % [now, want])
	var session: Dictionary = flow.hud.session if flow != null and flow.hud != null else {}
	TestFixtures.check(res, "%s: the HUD runs the load of slot %s" % [tag, loaded],
		String(session.get("mode", "")) == "load" and String(session.get("slot", "")) == loaded and loaded != "",
		str(session))
	ran["opened"] = true


#Waits until the flow node of driver is freed after the finish and checks it was.
func wait_freed(res: Dictionary, driver: WalkDriver, tag: String) -> void:
	var gone: bool = await driver.wait_until(func() -> bool: return not is_instance_valid(driver.flow),
		WalkDriver.EFFECT_MS)
	TestFixtures.check(res, "%s: the flow is freed after the finish" % tag, gone, "")
