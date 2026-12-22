class_name SaveLayout

#Where save files live: one folder per slot, one file per part and generation, manifests written last.

const AUTO := "auto"
const MANUAL_BASE: int = 5
const MANUAL_STEP: int = 5
const MANUAL_MAX: int = 25

static var root: String = "user://saves"


#Manual slots offered for a number of filled manual saves.
static func manual_count(filled: int) -> int:
	return mini(MANUAL_MAX, MANUAL_BASE + MANUAL_STEP * maxi(filled, 0))


static func slot_dir(slot: String) -> String:
	return root.path_join(slot)


static func part_path(slot: String, file: StringName, gen: int) -> String:
	return slot_dir(slot).path_join("%s.%d.sav" % [file, gen])


static func manifest_path(slot: String, gen: int) -> String:
	return part_path(slot, &"manifest", gen)


#Generations of the manifests on disk, newest first.
static func manifests(slot: String) -> PackedInt32Array:
	var gens: Array[int] = []
	for name: String in DirAccess.get_files_at(slot_dir(slot)):
		var parts: PackedStringArray = name.split(".")
		if parts.size() == 3 and parts[0] == "manifest" and parts[2] == "sav" and parts[1].is_valid_int():
			gens.append(int(parts[1]))
	gens.sort()
	gens.reverse()
	return PackedInt32Array(gens)


static func manual_slots() -> PackedStringArray:
	var out := PackedStringArray()
	for i: int in range(1, MANUAL_MAX + 1):
		out.append("slot%02d" % i)
	return out


static func slots_on_disk() -> PackedStringArray:
	var out := PackedStringArray()
	if DirAccess.dir_exists_absolute(slot_dir(AUTO)):
		out.append(AUTO)
	for slot: String in manual_slots():
		if DirAccess.dir_exists_absolute(slot_dir(slot)):
			out.append(slot)
	return out


static func free_slot() -> String:
	for slot: String in manual_slots():
		if not DirAccess.dir_exists_absolute(slot_dir(slot)):
			return slot
	return ""


#Keeps the newest two manifests that read and every part file either of them names; deletes the other .sav files.
#A slot with no manifest that reads is left as it is.
static func sweep(slot: String) -> void:
	var keep: Dictionary = {}
	var kept: int = 0
	for gen: int in manifests(slot):
		if kept == 2:
			break
		var manifest: Dictionary = SaveCodec.read(manifest_path(slot, gen))
		if manifest.is_empty():
			continue
		kept += 1
		keep[manifest_path(slot, gen).get_file()] = true
		var files: Dictionary = manifest.get("files", {})
		for file: Variant in files:
			var entry: Dictionary = files[file]
			keep[part_path(slot, StringName(str(file)), int(entry.get("gen", -1))).get_file()] = true
	if kept == 0:
		return
	for name: String in DirAccess.get_files_at(slot_dir(slot)):
		if name.ends_with(".sav") and not keep.has(name):
			DirAccess.remove_absolute(slot_dir(slot).path_join(name))
