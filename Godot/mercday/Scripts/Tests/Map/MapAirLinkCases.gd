class_name MapAirLinkCases extends RefCounted
#Vehicle layer children, methods and sources: a party and its hovering airship are drawn as two separate models.

const PARTY: Vector2 = Vector2(400.0, 300.0)
const DOCK: Vector2 = Vector2(430.0, 290.0)
const SOURCES: PackedStringArray = ["res://Scripts/Map/View/MapVehicleLayer.gd",
	"res://Scripts/Map/View/MapPartyLinks.gd"]
const LINK_WORDS: PackedStringArray = ["AIR_LINK", "AirLinks", "link_ribbon", "link_start", "link_place", "_push_links",
	"_link_node", "func links(", "air_links"]
const LINK_METHODS: PackedStringArray = ["links", "link_ribbon", "link_start", "link_place", "_push_links"]


static func run_all(res: Dictionary, host: Node) -> void:
	_source_scan(res)
	if not MapTestFixtures.has_baked("vehicle_kits/hashes"):
		TestFixtures.skip(res, "airship layer cases", "needs the vehicle kit bake")
		return
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	_no_link_node(res, layer)
	MapTestFixtures.drop(layer)


static func _source_scan(res: Dictionary) -> void:
	var found: PackedStringArray = PackedStringArray()
	var empty: int = 0
	for path: String in SOURCES:
		var src: String = FileAccess.get_file_as_string(path)
		empty += 1 if src == "" else 0
		for w: String in LINK_WORDS:
			if src.contains(w):
				found.append("%s in %s" % [w, path.get_file()])
	TestFixtures.check(res, "the vehicle layer and party link sources hold only party and vehicle symbols",
		empty == 0 and found.is_empty(), "empty %d found %s" % [empty, ", ".join(found)])


static func _no_link_node(res: Dictionary, layer: MapVehicleLayer) -> void:
	var poses: Array[Dictionary] = [
		{"entry_id": 7, "kind": &"foot", "img": PARTY, "heading": 0.0, "moving": false, "state": 3, "hidden": false,
			"id": 14, "shared": 0},
		{"entry_id": 7, "kind": &"airship", "img": DOCK, "heading": 0.0, "moving": false, "hidden": false, "alt_y": 250.0,
			"air_state": AirshipTimeline.State.HOVER, "id": 15, "shared": 0, "livery": "merc"}]
	layer.push(poses)
	var methods: PackedStringArray = PackedStringArray()
	for m: String in LINK_METHODS:
		if layer.has_method(m):
			methods.append(m)
	var lines: int = 0
	for n: Node in layer.find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).mesh is ImmediateMesh:
			lines += 1
	TestFixtures.check(res, "a hovering airship and its drawn party add only vehicle models to the layer",
		layer.get_node_or_null(^"AirLinks") == null and lines == 0 and methods.is_empty(),
		"line meshes %d methods %s" % [lines, ", ".join(methods)])
