class_name SaveIndex
extends RefCounted

#The save list the menu screens read. With no source the rows come from the slot folders on disk. A source returns
#the meta rows as one array that stays in place, so copy and delete change what the next list() reads and never
#touch the disk.

const KIND_MANUAL: String = "Manual save"
const SHOT_FILE: String = "shot"

static var source: Callable


#One row per slot folder on disk in list() order; a folder with no manifest that reads gives a damaged row.
static func read_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot: String in SaveLayout.slots_on_disk():
		out.append(_read_row(slot))
	out.sort_custom(_before)
	return out


#The auto row first, then the manual rows newest first; equal times go by slot id.
static func list() -> Array[Dictionary]:
	if not source.is_valid():
		return read_slots()
	var out: Array[Dictionary] = []
	out.assign(source.call())
	out.sort_custom(_before)
	return out


static func has_any() -> bool:
	return not _rows().is_empty()


#The row with the newest created_unix, or {} when there are no readable rows; equal times go by the list() order.
static func latest() -> Dictionary:
	var newest: Dictionary = {}
	for row: Dictionary in list():
		if _is_damaged(row) or _is_other_version(row):
			continue
		if newest.is_empty() or _time(row) > _time(newest):
			newest = row
	return newest


#Copies a slot into the first unused manual slot and returns that id; "" when the slot is not listed or none is free.
static func copy(slot: String) -> String:
	if source.is_valid():
		return _copy_row(slot)
	return _copy_folder(slot)


#Removes a slot; false for the auto row and for a slot that is not listed.
static func delete(slot: String) -> bool:
	if source.is_valid():
		return _delete_row(slot)
	return _delete_folder(slot)


#{unix, kind} of the newest row, or {} when there are no rows.
static func last_save() -> Dictionary:
	var row: Dictionary = latest()
	if row.is_empty():
		return {}
	return {"unix": _time(row), "kind": str(row.get("kind", ""))}


#The stored thumbnail data of a slot on disk, or {} when it has none or the rows come from a source.
static func read_shot(slot: String) -> Dictionary:
	if source.is_valid():
		return {}
	var gen: int = _shot_gen(_manifest(slot))
	if gen < 0:
		return {}
	return SaveCodec.read(SaveLayout.part_path(slot, StringName(SHOT_FILE), gen))


static func _rows() -> Array:
	if source.is_valid():
		return source.call()
	return read_slots()


static func _read_row(slot: String) -> Dictionary:
	var gens: PackedInt32Array = SaveLayout.manifests(slot)
	if not gens.is_empty():
		var stored: int = SaveCodec.stored_version(SaveLayout.manifest_path(slot, gens[0]))
		if stored > SaveCodec.VERSION:
			return {"slot": slot, "auto": slot == SaveLayout.AUTO, "bytes": _folder_bytes(slot), "version": stored,
				"shot": false, "damaged": false}
	var manifest: Dictionary = _manifest(slot)
	if manifest.is_empty():
		return {"slot": slot, "auto": slot == SaveLayout.AUTO, "bytes": _folder_bytes(slot), "damaged": true}
	var raw: Variant = manifest.get("meta", {})
	var row: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
	var shot: int = _shot_gen(manifest)
	row["slot"] = slot
	row["auto"] = slot == SaveLayout.AUTO
	row["bytes"] = _listed_bytes(manifest)
	row["version"] = int(manifest.get("version", SaveCodec.VERSION))
	row["shot"] = shot >= 0 and FileAccess.file_exists(SaveLayout.part_path(slot, StringName(SHOT_FILE), shot))
	row["damaged"] = false
	return row


#The newest manifest of a slot that reads, or {}.
static func _manifest(slot: String) -> Dictionary:
	for gen: int in SaveLayout.manifests(slot):
		var manifest: Dictionary = SaveCodec.read(SaveLayout.manifest_path(slot, gen))
		if not manifest.is_empty():
			return manifest
	return {}


static func _files_of(manifest: Dictionary) -> Dictionary:
	var raw: Variant = manifest.get("files", {})
	return (raw as Dictionary) if raw is Dictionary else {}


static func _shot_gen(manifest: Dictionary) -> int:
	var files: Dictionary = _files_of(manifest)
	var entry: Variant = files.get(SHOT_FILE, files.get(StringName(SHOT_FILE)))
	return int((entry as Dictionary).get("gen", -1)) if entry is Dictionary else -1


static func _listed_bytes(manifest: Dictionary) -> int:
	var files: Dictionary = _files_of(manifest)
	var total: int = 0
	for file: Variant in files:
		if files[file] is Dictionary:
			total += int((files[file] as Dictionary).get("bytes", 0))
	return total


static func _folder_bytes(slot: String) -> int:
	var total: int = 0
	var dir: String = SaveLayout.slot_dir(slot)
	for name: String in DirAccess.get_files_at(dir):
		var file: FileAccess = FileAccess.open(dir.path_join(name), FileAccess.READ)
		if file != null:
			total += file.get_length()
	return total


static func _copy_folder(slot: String) -> String:
	var id: String = SaveLayout.free_slot()
	if id == "" or not SaveLayout.slots_on_disk().has(slot):
		return ""
	var src: String = SaveLayout.slot_dir(slot)
	var dst: String = SaveLayout.slot_dir(id)
	if DirAccess.make_dir_recursive_absolute(dst) != OK:
		return ""
	for name: String in DirAccess.get_files_at(src):
		if DirAccess.copy_absolute(src.path_join(name), dst.path_join(name)) != OK:
			_remove_folder(id)
			return ""
	_restamp(id)
	return id


#Marks the newest manifest of a copied slot as a manual save written now.
static func _restamp(slot: String) -> void:
	for gen: int in SaveLayout.manifests(slot):
		var path: String = SaveLayout.manifest_path(slot, gen)
		var manifest: Dictionary = SaveCodec.read(path)
		if manifest.is_empty():
			continue
		var raw: Variant = manifest.get("meta", {})
		var meta: Dictionary = (raw as Dictionary) if raw is Dictionary else {}
		meta["kind"] = KIND_MANUAL
		meta["created_unix"] = int(Time.get_unix_time_from_system())
		manifest["meta"] = meta
		SaveCodec.write(path, manifest)
		return


static func _delete_folder(slot: String) -> bool:
	if slot == SaveLayout.AUTO or not SaveLayout.slots_on_disk().has(slot):
		return false
	return _remove_folder(slot)


static func _remove_folder(slot: String) -> bool:
	var dir: String = SaveLayout.slot_dir(slot)
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	return DirAccess.remove_absolute(dir) == OK


static func _copy_row(slot: String) -> String:
	var rows: Array = _rows()
	var at: int = _index_of(rows, slot)
	if at < 0 or _filled(rows) >= SaveLayout.MANUAL_MAX:
		return ""
	var id: String = _free_slot(rows)
	var row: Dictionary = (rows[at] as Dictionary).duplicate(true)
	row["slot"] = id
	row["auto"] = false
	row["kind"] = KIND_MANUAL
	row["created_unix"] = int(Time.get_unix_time_from_system())
	rows.append(row)
	return id


static func _delete_row(slot: String) -> bool:
	var rows: Array = _rows()
	var at: int = _index_of(rows, slot)
	if at < 0 or _is_auto(rows[at]):
		return false
	rows.remove_at(at)
	return true


static func _is_auto(row: Dictionary) -> bool:
	return bool(row.get("auto", false))


static func _is_damaged(row: Dictionary) -> bool:
	return bool(row.get("damaged", false))


static func _is_other_version(row: Dictionary) -> bool:
	return int(row.get("version", SaveCodec.VERSION)) > SaveCodec.VERSION


static func _time(row: Dictionary) -> int:
	return int(row.get("created_unix", 0))


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if _is_auto(a) != _is_auto(b):
		return _is_auto(a)
	if _time(a) != _time(b):
		return _time(a) > _time(b)
	return str(a.get("slot", "")) < str(b.get("slot", ""))


static func _index_of(rows: Array, slot: String) -> int:
	for i: int in rows.size():
		if str((rows[i] as Dictionary).get("slot", "")) == slot:
			return i
	return -1


static func _filled(rows: Array) -> int:
	var count: int = 0
	for row: Dictionary in rows:
		if not _is_auto(row):
			count += 1
	return count


static func _free_slot(rows: Array) -> String:
	for id: String in SaveLayout.manual_slots():
		if _index_of(rows, id) < 0:
			return id
	return ""
