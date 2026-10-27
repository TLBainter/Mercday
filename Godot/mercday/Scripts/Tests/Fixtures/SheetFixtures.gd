class_name SheetFixtures extends RefCounted

#Frozen byte copies of the fourteen sheets the contract builder reads; the builder suites copy and read these.
#A later stage that needs a new row or column replaces the sheet file and its MD5 entry in the same change.

const DIR: String = "res://Scripts/Tests/Fixtures/Sheets"
const MD5: Dictionary = {
	"Areas.tsv": "167044ff4946f8c4842ede742ce438d2",
	"Buildings.tsv": "d8507f927db8068b621d5dc8b537624a",
	"Checks.tsv": "007b7101eb3b33dce9e65a4e085c4062",
	"Circumstances.tsv": "19920f09d878736b11f577aa46ba3a9d",
	"Contracts.tsv": "378e7071cf71ac0f4eec38f2ca01dff6",
	"Descriptions.tsv": "cd6ec35378cad1abe0affbe99f4da1c7",
	"Events.tsv": "d2726b7bbe1393da76699c2aa7a08597",
	"Knowledges and Tools.tsv": "6395caf0573b79691e10112cb01f8909",
	"Locations.tsv": "19ff04cc2d32c38359bdad2b4535ed6c",
	"NPCs.tsv": "396b635869c4bf5e605016172769f6a9",
	"Organizations.tsv": "03af15fda1fe65c7692cd8c9ed45cc56",
	"Stats.tsv": "868e03bf29c57654236ad670974fae94",
	"Traditions.tsv": "1dd2725cba91f7c1a37a9fe66ac6b87e",
	"Types.tsv": "27c2da24b67ea5ceffb3a6424e8e3065",
}


#The fixture copy of one live sheet path, matched by file name.
static func path(live_path: String) -> String:
	return DIR.path_join(live_path.get_file())


#One line per missing or changed fixture sheet, in file name order; empty when every sheet is intact.
static func integrity() -> Array[String]:
	var out: Array[String] = []
	var names: Array = MD5.keys()
	names.sort()
	for file_name: String in names:
		var file_path: String = DIR.path_join(file_name)
		if not FileAccess.file_exists(file_path):
			out.append("%s: missing" % file_name)
			continue
		var got: String = FileAccess.get_md5(file_path)
		var want: String = String(MD5[file_name])
		if got != want:
			out.append("%s: md5 %s, expected %s" % [file_name, got, want])
	return out


#The fourteen fixture sheets hold the bytes MD5 names.
static func fixture_check(res: Dictionary, key: String) -> void:
	var problems: Array[String] = integrity()
	TestFixtures.check(res, key, problems.is_empty(), TestFixtures.detail(problems, MD5.size(), "fixture sheets off", 3))


#Points the ContractBuilderData path vars at the fixture sheets for read-only cases; callers end with reset_paths().
static func point_at_fixtures() -> void:
	point_at(func(live: String) -> String: return path(live))


#Points each ContractBuilderData path var at mapper(its res:// constant).
static func point_at(mapper: Callable) -> void:
	ContractBuilderData.contracts_path = mapper.call(ContractBuilderData.CONTRACTS_PATH)
	ContractBuilderData.types_path = mapper.call(ContractBuilderData.TYPES_PATH)
	ContractBuilderData.organizations_path = mapper.call(ContractBuilderData.ORGANIZATIONS_PATH)
	ContractBuilderData.locations_path = mapper.call(ContractBuilderData.LOCATIONS_PATH)
	ContractBuilderData.descriptions_path = mapper.call(ContractBuilderData.DESCRIPTIONS_PATH)
	ContractBuilderData.areas_path = mapper.call(ContractBuilderData.AREAS_PATH)
	ContractBuilderData.buildings_path = mapper.call(ContractBuilderData.BUILDINGS_PATH)
	ContractBuilderData.npcs_path = mapper.call(ContractBuilderData.NPCS_PATH)
	ContractBuilderData.traditions_path = mapper.call(ContractBuilderData.TRADITIONS_PATH)
	ContractBuilderData.checks_path = mapper.call(ContractBuilderData.CHECKS_PATH)
	ContractBuilderData.stats_path = mapper.call(ContractBuilderData.STATS_PATH)
	ContractBuilderData.circumstances_path = mapper.call(ContractBuilderData.CIRCUMSTANCES_PATH)
	ContractBuilderData.knowledges_path = mapper.call(ContractBuilderData.KNOWLEDGES_PATH)
	ContractBuilderData.events_path = mapper.call(ContractBuilderData.EVENTS_PATH)


#The fourteen sheets the builder reads, as their res:// constants.
static func sheet_paths() -> Array[String]:
	var out: Array[String] = [ContractBuilderData.CONTRACTS_PATH, ContractBuilderData.TYPES_PATH,
		ContractBuilderData.ORGANIZATIONS_PATH, ContractBuilderData.LOCATIONS_PATH, ContractBuilderData.DESCRIPTIONS_PATH,
		ContractBuilderData.AREAS_PATH, ContractBuilderData.BUILDINGS_PATH, ContractBuilderData.NPCS_PATH,
		ContractBuilderData.TRADITIONS_PATH, ContractBuilderData.CHECKS_PATH, ContractBuilderData.STATS_PATH,
		ContractBuilderData.CIRCUMSTANCES_PATH, ContractBuilderData.KNOWLEDGES_PATH, ContractBuilderData.EVENTS_PATH]
	return out


#The MD5 of each live sheet, keyed by its res:// path.
static func sheet_sums() -> Dictionary:
	var out: Dictionary = {}
	for live: String in sheet_paths():
		out[live] = FileAccess.get_md5(live)
	return out


#Copies the fourteen fixture sheets to dir and points the path vars at the copies; returns why it could not, else "".
static func copy_to_scratch(dir: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	for live: String in sheet_paths():
		var source: String = path(live)
		var copy: String = dir + "/" + live.get_file()
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(source)
		if bytes.is_empty() or not store_bytes(copy, bytes):
			return "cannot copy %s to %s" % [source, dir]
		if FileAccess.get_md5(copy) != String(MD5.get(live.get_file(), "")):
			return "the copy of %s differs from the fixture" % source
	point_at(func(live: String) -> String: return dir + "/" + live.get_file())
	return ""


static func store_bytes(file_path: String, bytes: PackedByteArray) -> bool:
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		push_error("SheetFixtures: cannot write %s" % file_path)
		return false
	var stored: bool = bytes.is_empty() or file.store_buffer(bytes)
	file.close()
	return stored


#No live sheet differs from its MD5 in sums.
static func tsv_guard(res: Dictionary, sums: Dictionary) -> void:
	var changed: Array[String] = []
	for live: String in sheet_paths():
		var sum: String = FileAccess.get_md5(live)
		if sum == "" or sum != String(sums.get(live, "")):
			changed.append(live.get_file())
	TestFixtures.check(res, "tsv_guard", changed.is_empty(), TestFixtures.detail(changed, sheet_paths().size(),
		"sheets changed"))
