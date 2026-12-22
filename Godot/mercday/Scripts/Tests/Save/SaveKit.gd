class_name SaveKit

#Shared helpers of the save suites.

const SCRATCH := "user://save_tests"

static var _home: String = ""


static func round_trip(data: Dictionary) -> Dictionary:
	return SaveCodec.unpack(SaveCodec.pack(data))


#Paths where a and b differ, first difference first; floats must be bit equal and types must match.
static func diff(a: Variant, b: Variant, path := "") -> PackedStringArray:
	var out := PackedStringArray()
	var at: String = path if path != "" else "/"
	if typeof(a) != typeof(b):
		out.append("%s: %s vs %s" % [at, type_string(typeof(a)), type_string(typeof(b))])
	elif a is Dictionary:
		for key: Variant in a:
			if not (b as Dictionary).has(key):
				out.append("%s/%s: missing on the right" % [path, key])
			else:
				out.append_array(diff(a[key], b[key], "%s/%s" % [path, key]))
		for key: Variant in b:
			if not (a as Dictionary).has(key):
				out.append("%s/%s: missing on the left" % [path, key])
	elif a is Array:
		if (a as Array).size() != (b as Array).size():
			out.append("%s: size %d vs %d" % [at, (a as Array).size(), (b as Array).size()])
		else:
			for i: int in (a as Array).size():
				out.append_array(diff(a[i], b[i], "%s/%d" % [path, i]))
	elif a is float:
		if var_to_bytes(a) != var_to_bytes(b):
			out.append("%s: %s vs %s" % [at, a, b])
	elif a != b:
		out.append("%s: %s vs %s" % [at, a, b])
	return out


#Points SaveLayout.root at a fresh folder under SCRATCH and returns it.
static func scratch_root() -> String:
	if _home == "":
		_home = SaveLayout.root
	var root: String = SCRATCH.path_join(str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(root)
	SaveLayout.root = root
	return root


#Removes every scratch folder and points SaveLayout.root back at the folder it held before scratch_root.
static func clear_scratch() -> void:
	_remove_tree(SCRATCH)
	if _home != "":
		SaveLayout.root = _home


static func _remove_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
