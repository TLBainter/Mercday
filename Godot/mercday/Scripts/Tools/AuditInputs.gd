class_name AuditInputs
#Inputs shared by RailAudit and RouteAudit: the --out folder, the terrace table, the merged level and the cell lookup.


static func out_dir(default_dir: String) -> String:
	var dir: String = default_dir
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			dir = a.substr(6)
	return dir if dir.ends_with("/") else dir + "/"


static func terraces() -> PackedByteArray:
	var ter: PackedByteArray = PackedByteArray()
	ter.resize(256)
	for code: int in 256:
		ter[code] = clampi(RouteGrid.terrace_of(code), 0, 255)
	return ter


static func final_level(block: PackedByteArray, settle: PackedByteArray, route: PackedByteArray) -> PackedByteArray:
	return MapData.merge_levels(MapData.merge_levels(block, settle), route)


static func cell(x: float, z: float) -> int:
	var cx: int = int(MapRng.jround(x)) >> 1
	var cz: int = int(MapRng.jround(z)) >> 1
	return -1 if cx < 0 or cz < 0 or cx >= MapConst.BLOCKS_X or cz >= MapConst.BLOCKS_Y else cz * MapConst.BLOCKS_X + cx
