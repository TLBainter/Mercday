class_name PixelKitAuditTests extends RefCounted

#Building kit audit after the PixelKitOpenings fit pass: doors over windows, coplanar faces, decor on door planes, determinism.
#Run: godot --headless --path . -- --pixel-audit-tests. Nothing is written.

const R: float = 0.4
const CAP: int = 20


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var ids: PackedStringArray = PixelKitBuilder.building_ids()
	PixelKitBuildingHelpers.fixed_r = -1.0
	var k1: Array[String] = []
	var k2: Array[String] = []
	var k3: Array[String] = []
	var k4: Array[String] = []
	var doors: int = 0
	for id: String in ids:
		var m: PixelModel = _build(id)
		if m == null:
			k4.append("%s null" % id)
			continue
		var has_door: bool = m.parts.any(func(p: PixelPart) -> bool: return PixelKitOpenings.is_door(p))
		doors += 1 if has_door else 0
		var left: float = PixelKitOpenings.uncovered_windows(m.parts)
		if left > PixelKitOpenings.EPS:
			k1.append("%s %.2f" % [id, left])
		var pairs: int = PixelKitOpenings.coplanar_faces(m.parts)
		if pairs > 0:
			k2.append("%s %d" % [id, pairs])
		var decor: int = PixelKitOpenings.decor_conflicts(m.parts)
		if decor > 0:
			k3.append("%s %d" % [id, decor])
		var again: PixelModel = _build(id)
		if again == null or _dump(m) != _dump(again):
			k4.append(id)
	var total: int = ids.size()
	TestFixtures.check(res, "K1 no door rect covers window texels", total > 0 and k1.is_empty(),
		"%s; %d kits with doors" % [TestFixtures.detail(k1, total, "kits", CAP), doors])
	TestFixtures.check(res, "K2 no coplanar overlapping box faces of different parts", total > 0 and k2.is_empty(),
		TestFixtures.detail(k2, total, "kits", CAP))
	TestFixtures.check(res, "K3 no decor card coplanar with a door", total > 0 and k3.is_empty(),
		TestFixtures.detail(k3, total, "kits", CAP))
	TestFixtures.check(res, "K4 a kit built twice gives identical parts", total > 0 and k4.is_empty(),
		TestFixtures.detail(k4, total, "kits", CAP))
	return TestFixtures.summarize(res, "PIXEL KIT AUDIT")


static func _build(id: String) -> PixelModel:
	var style: StringName = StringName(id.get_slice("@", 1)) if id.contains("@") else &"buern"
	return PixelKitBuilder.build(StringName(id), style, R, 0)


static func _dump(m: PixelModel) -> String:
	var rows: Array = []
	for p: PixelPart in m.parts:
		rows.append([p.to_dict(), p.extra])
	return JSON.stringify(rows, "", true)
