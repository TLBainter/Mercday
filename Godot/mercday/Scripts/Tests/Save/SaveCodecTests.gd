class_name SaveCodecTests

const MARKER := "Wrenfeather Quillsby"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	SaveKit.clear_scratch()
	var dir: String = SaveKit.scratch_root()
	_flip_proof(res, dir, "part", {"name": "Wren", "level": 7, "gear": ["sword", "mail"]})
	_flip_proof(res, dir, "manifest", {"version": 1, "generation": 3, "minute": 4410,
		"files": {"guild": {"gen": 3, "sha": "ab12", "bytes": 120}}, "meta": {"guild_name": "Iron Hand"}})
	_case_pack_size(res)
	_case_round_trip(res, dir)
	_case_refusals(res, dir)
	_case_worker_store(res, dir)
	_case_manifests_and_sweep(res)
	_case_slot_names(res)
	SaveKit.clear_scratch()
	return TestFixtures.summarize(res, "SAVE CODEC")


#Every single flipped byte of a written file must read as {}.
static func _flip_proof(res: Dictionary, dir: String, label: String, data: Dictionary) -> void:
	var path: String = dir.path_join("%s.sav" % label)
	var wrote: bool = SaveCodec.write(path, data) != ""
	TestFixtures.check(res, "%s_reads_back" % label, wrote and SaveCodec.read(path) == data, path)
	var good: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var leaked: Array[String] = []
	for i: int in good.size():
		var bad: PackedByteArray = good.duplicate()
		bad[i] = bad[i] ^ 0x01
		_put_bytes(path, bad)
		if not SaveCodec.read(path).is_empty():
			leaked.append(str(i))
	TestFixtures.check(res, "%s_flipped_byte_refused" % label, leaked.is_empty(),
		TestFixtures.detail(leaked, good.size(), "byte positions read"))


static func _case_pack_size(res: Dictionary) -> void:
	var bad: Array[String] = []
	var samples: Array[Dictionary] = [{}, {"a": 1}, {"name": "Wren"}, {"list": range(10)},
		{"text": "x".repeat(37)}, {"deep": {"a": [1.5, "b", {"c": Vector2(1, 2)}]}, "n": 1 << 40}]
	for data: Dictionary in samples:
		var size: int = SaveCodec.pack(data).size()
		if size % 16 != 0:
			bad.append(str(size))
	TestFixtures.check(res, "pack_size_multiple_of_16", bad.is_empty(), TestFixtures.detail(bad, 6, "sizes"))


static func _case_round_trip(res: Dictionary, dir: String) -> void:
	var data: Dictionary = {"big": 1 << 40, "neg": -(1 << 35), "f": 0.1 + 0.2, "tiny": 1.0e-300, &"key": &"name",
		"v2": Vector2(1.25, -3.5), "v3i": Vector3i(4, 5, 6), "bytes": PackedByteArray([0, 255, 7]),
		"nested": {"list": [1, "two", [3.0, &"four"]], "empty": {}}, "marker": MARKER}
	var path: String = dir.path_join("round.sav")
	var sha: String = SaveCodec.write(path, data)
	var back: Dictionary = SaveCodec.read(path)
	var gaps: PackedStringArray = SaveKit.diff(data, back)
	TestFixtures.check(res, "round_trip_equal", gaps.is_empty(), "; ".join(gaps.slice(0, 3)))
	TestFixtures.check(res, "write_returns_file_sha", sha.length() == 64 and sha == FileAccess.get_sha256(path), sha)
	TestFixtures.check(res, "string_name_key_kept", back.keys().any(func(k: Variant) -> bool: return k is StringName))
	TestFixtures.check(res, "kit_round_trip_equal", SaveKit.diff(data, SaveKit.round_trip(data)).is_empty())
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(path)
	TestFixtures.check(res, "no_plain_marker", raw.get_string_from_ascii().find(MARKER) < 0
		and _find_bytes(raw, MARKER.to_utf8_buffer()) < 0, path)
	TestFixtures.check(res, "pack_not_plain_in_file", _find_bytes(raw, SaveCodec.pack(data).slice(6, 30)) < 0)


static func _case_refusals(res: Dictionary, dir: String) -> void:
	var data: Dictionary = {"name": "Wren", "level": 7}
	var path: String = dir.path_join("refuse.sav")
	SaveCodec.write(path, data)
	var good: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_put_bytes(path, good.slice(0, good.size() - 5))
	TestFixtures.check(res, "truncated_file_refused", SaveCodec.read(path).is_empty())
	_put_bytes(path, PackedByteArray())
	TestFixtures.check(res, "empty_file_refused", SaveCodec.read(path).is_empty())
	TestFixtures.check(res, "missing_file_refused", SaveCodec.read(dir.path_join("none.sav")).is_empty())
	var packed: PackedByteArray = SaveCodec.pack(data)
	var newer: PackedByteArray = packed.duplicate()
	newer.encode_u16(0, SaveCodec.VERSION + 1)
	SaveCodec.store(path, newer)
	TestFixtures.check(res, "newer_version_refused", SaveCodec.read(path).is_empty())
	TestFixtures.check(res, "newer_head_version_read", SaveCodec.stored_version(path) == SaveCodec.VERSION + 1
		and SaveCodec.head_version(newer) == SaveCodec.VERSION + 1 and SaveCodec.unpack(newer).is_empty())
	SaveCodec.write(path, data)
	TestFixtures.check(res, "head_version_of_written_file", SaveCodec.stored_version(path) == SaveCodec.VERSION
		and SaveCodec.head_version(packed) == SaveCodec.VERSION)
	TestFixtures.check(res, "stored_version_missing_file", SaveCodec.stored_version(dir.path_join("none.sav")) == -1)
	SaveCodec.store(path, PackedByteArray([1, 0, 0]))
	TestFixtures.check(res, "stored_version_short_file", SaveCodec.stored_version(path) == -1
		and SaveCodec.head_version(PackedByteArray([1, 0, 0])) == -1)
	var zero: PackedByteArray = packed.duplicate()
	zero.encode_u16(0, 0)
	TestFixtures.check(res, "version_zero_refused", SaveCodec.unpack(zero).is_empty())
	var long: PackedByteArray = packed.duplicate()
	long.encode_u32(2, packed.size())
	TestFixtures.check(res, "body_past_payload_refused", SaveCodec.unpack(long).is_empty())
	TestFixtures.check(res, "short_bytes_refused", SaveCodec.unpack(packed.slice(0, 4)).is_empty())
	var not_dict: PackedByteArray = SaveCodec.pack({})
	var list: PackedByteArray = var_to_bytes([1, 2])
	not_dict.resize(6)
	not_dict.encode_u32(2, list.size())
	not_dict.append_array(list)
	TestFixtures.check(res, "non_dictionary_refused", SaveCodec.unpack(not_dict).is_empty())
	var obj_bytes: PackedByteArray = var_to_bytes_with_objects({"o": RefCounted.new()})
	var with_obj: PackedByteArray = SaveCodec.pack({})
	with_obj.resize(6)
	with_obj.encode_u32(2, obj_bytes.size())
	with_obj.append_array(obj_bytes)
	TestFixtures.check(res, "object_bytes_not_decoded", not (SaveCodec.unpack(with_obj).get("o") is Object))


static func _case_worker_store(res: Dictionary, dir: String) -> void:
	var data: Dictionary = {"worker": true, "n": 41}
	var path: String = dir.path_join("worker.sav")
	var bytes: PackedByteArray = SaveCodec.pack(data)
	var out: Array[String] = [""]
	var task: int = WorkerThreadPool.add_task(func() -> void: out[0] = SaveCodec.store(path, bytes))
	WorkerThreadPool.wait_for_task_completion(task)
	TestFixtures.check(res, "worker_store_reads_back", out[0] != "" and SaveCodec.read(path) == data, out[0])


static func _case_manifests_and_sweep(res: Dictionary) -> void:
	var slot := "slot01"
	DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir(slot))
	SaveCodec.write(SaveLayout.part_path(slot, &"guild", 1), {"g": 1})
	SaveCodec.write(SaveLayout.part_path(slot, &"world", 1), {"w": 1})
	SaveCodec.write(SaveLayout.part_path(slot, &"guild", 2), {"g": 2})
	SaveCodec.write(SaveLayout.part_path(slot, &"guild", 3), {"g": 3})
	for gen: int in [1, 2, 3]:
		var files: Dictionary = {"guild": {"gen": gen, "sha": "", "bytes": 0}, "world": {"gen": 1, "sha": "", "bytes": 0}}
		SaveCodec.write(SaveLayout.manifest_path(slot, gen), {"version": 1, "generation": gen, "files": files})
	_put_bytes(SaveLayout.manifest_path(slot, 10), PackedByteArray([1, 2, 3]))
	TestFixtures.check(res, "manifests_newest_first", SaveLayout.manifests(slot) == PackedInt32Array([10, 3, 2, 1]),
		str(SaveLayout.manifests(slot)))
	SaveLayout.sweep(slot)
	var left: PackedStringArray = DirAccess.get_files_at(SaveLayout.slot_dir(slot))
	left.sort()
	var want := PackedStringArray(["guild.2.sav", "guild.3.sav", "manifest.2.sav", "manifest.3.sav", "world.1.sav"])
	TestFixtures.check(res, "sweep_keeps_newest_two", left == want, ", ".join(left))


static func _case_slot_names(res: Dictionary) -> void:
	var counts: Array[int] = []
	for filled: int in 6:
		counts.append(SaveLayout.manual_count(filled))
	TestFixtures.check(res, "manual_count_rule", counts == [5, 10, 15, 20, 25, 25], str(counts))
	var names: PackedStringArray = SaveLayout.manual_slots()
	TestFixtures.check(res, "manual_slots_names", names.size() == SaveLayout.MANUAL_MAX and names[0] == "slot01"
		and names[24] == "slot25" and names[9] == "slot10", ", ".join(names.slice(0, 3)))
	SaveKit.scratch_root()
	TestFixtures.check(res, "free_slot_first", SaveLayout.free_slot() == "slot01")
	for slot: String in ["slot01", "slot02", "slot03"]:
		DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir(slot))
	DirAccess.remove_absolute(SaveLayout.slot_dir("slot02"))
	TestFixtures.check(res, "free_slot_reuses_deleted", SaveLayout.free_slot() == "slot02", SaveLayout.free_slot())
	DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir(SaveLayout.AUTO))
	DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir("dev"))
	TestFixtures.check(res, "slots_on_disk_auto_first", SaveLayout.slots_on_disk() == PackedStringArray(
		[SaveLayout.AUTO, "slot01", "slot03"]), ", ".join(SaveLayout.slots_on_disk()))
	for slot: String in names:
		DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir(slot))
	TestFixtures.check(res, "free_slot_none_when_full", SaveLayout.free_slot() == "")
	TestFixtures.check(res, "slots_on_disk_capped", SaveLayout.slots_on_disk().size() == 1 + SaveLayout.MANUAL_MAX)


static func _put_bytes(path: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


static func _find_bytes(hay: PackedByteArray, needle: PackedByteArray) -> int:
	for i: int in hay.size() - needle.size() + 1:
		if hay.slice(i, i + needle.size()) == needle:
			return i
	return -1
