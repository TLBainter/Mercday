@tool
class_name BakeVehicleKits extends MapBakeStep

#Writes one mesh per PixelKitVehicles id under Baked/vehicle_kits/ with its own hashes.json; Baked/kits/ is never touched.
#A kit file is rewritten only when the MD5 of its surface arrays differs from hashes.json or the file is missing.

const STAGE := 9
const HELPER_REV := 1
const HASHES_FILE := "hashes.json"


func _init() -> void:
	inputs = PackedStringArray(["kits/hashes.json"])
	outputs = PackedStringArray(["vehicle_kits/*"])


func run(ctx: MapBakeContext) -> bool:
	var dir: String = ctx.path_of("vehicle_kits/*").trim_suffix("/*") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var old_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + HASHES_FILE)) \
		if FileAccess.file_exists(dir + HASHES_FILE) else null
	var old: Dictionary = old_v if old_v is Dictionary else {}
	var hashes: Dictionary = {}
	var written: int = 0
	var atlas: PixelAtlas = PixelAtlas.new()
	atlas.json_path = PixelKitVehicles.ATLAS_JSON
	atlas.reload()
	for id: String in PixelKitVehicles.ids():
		var mesh: ArrayMesh = PixelKitVehicles.build(id, atlas)
		if mesh.get_surface_count() == 0 or mesh.surface_get_array_len(0) == 0:
			return ctx.fail("BakeVehicleKits: %s empty" % id)
		var got: int = _keep(dir, id, mesh, old, hashes)
		if got < 0:
			return ctx.fail("BakeVehicleKits: cannot save %s%s.res" % [dir, id.replace("#", "_")])
		written += got
	var text: String = JSON.stringify(hashes, "\t", true)
	if not FileAccess.file_exists(dir + HASHES_FILE) or FileAccess.get_file_as_string(dir + HASHES_FILE) != text:
		var file: FileAccess = FileAccess.open(dir + HASHES_FILE, FileAccess.WRITE)
		if file == null:
			return ctx.fail("BakeVehicleKits: cannot write %s" % HASHES_FILE)
		file.store_string(text)
		var err: Error = file.get_error()
		file.close()
		if err != OK:
			return ctx.fail("BakeVehicleKits: write failed %s" % HASHES_FILE)
	ctx.log("vehicle kits %d meshes %d" % [hashes.size(), written])
	return true


#Records the digest of mesh under id; returns 1 when the file was written, 0 when kept, -1 on a save error.
static func _keep(dir: String, id: String, mesh: ArrayMesh, old: Dictionary, hashes: Dictionary) -> int:
	var h: HashingContext = HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	for s: int in mesh.get_surface_count():
		h.update(var_to_bytes(mesh.surface_get_arrays(s)))
	var digest: String = h.finish().hex_encode()
	hashes[id] = digest
	var path: String = dir + id.replace("#", "_") + ".res"
	if String(old.get(id, "")) == digest and FileAccess.file_exists(path):
		return 0
	return 1 if ResourceSaver.save(mesh, path) == OK else -1
