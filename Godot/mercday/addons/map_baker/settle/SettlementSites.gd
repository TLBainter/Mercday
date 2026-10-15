@tool
class_name SettlementSites extends RefCounted

#Ordered site list and neighbour points (C4; MC:515-518, 549, 572).
#96 region and 11 nation labels precede the label points (MC:121-138), so point k has label key "p" + (107 + k).
const KEY_BASE := 107
#ISLE_SITES order of MS:122; the JSON object loads with sorted keys.
const ISLE_ORDER: PackedStringArray = ["Skolot", "Cipex"]
const RING_PX := 48

static func build(ss: Dictionary, elements: Dictionary, labels: Array, rules: Dictionary, nations: Image) \
		-> Array[Dictionary]:
	var nj: Dictionary = _nations()
	var img: Image = nations
	if img != null and img.is_compressed():
		img = img.duplicate() as Image
		img.decompress()
	var styles: Dictionary = rules.get("NATION_STYLE", {})
	var ov: Dictionary = ss.get("site", {})
	var out: Array[Dictionary] = []
	var have: Dictionary = {}
	for e: Variant in elements.get("elements", []):
		if not (e is Dictionary) or (e as Dictionary).get("type", "") != "settlement":
			continue
		var x: int = int(e["x"])
		var z: int = int(e["y"])
		out.append(_site(String(e["id"]), String(e["id"]), String(e["name"]), String(e["kind"]), String(e["style"]),
			_nation_at(img, nj["rgb"], x, z), x, z, "", ov.get(e["name"], {}), false))
		have[String(e["name"])] = true
	for k: int in labels.size():
		var p: Dictionary = labels[k]
		var ty: String = "volcano" if p.get("volcano", false) else String(p.get("type", ""))
		if ty != "city" and ty != "capital":
			continue
		var x: int = int(p["x"])
		var z: int = int(p["y"])
		var nat: int = _nation_at(img, nj["rgb"], x, z)
		if p.get("nation") is String:
			for id: int in nj["ids"]:
				if String(nj["name"][id]).contains(String(p["nation"])):
					nat = id
					break
		var nm: String = String(p.get("name", ""))
		var style: String = String(styles.get(String(nj["name"].get(nat, "")), ""))
		if style.is_empty() or have.has(nm):
			continue
		have[nm] = true
		out.append(_site("set_" + snake(nm), "set_p" + str(KEY_BASE + k), nm, ty, style, nat, x, z, "",
			ov.get(nm, {}), false))
	var isles: Dictionary = ss.get("isle_sites", {})
	for nm: String in ISLE_ORDER:
		var par: Dictionary = {}
		for s: Dictionary in out:
			if s["name"] == nm:
				par = s
				break
		if par.is_empty():
			continue
		var pts: Array = isles.get(nm, [])
		for k: int in pts.size():
			out.append(_site(String(par["id"]) + "_isle" + str(k), String(par["seed_id"]) + "_isle" + str(k), nm, "city",
				par["style"], par["nation"], int(pts[k][0]), int(pts[k][1]), par["id"], (par["site"] as Dictionary).get("sub", {}),
				true))
	return out

static func _site(id: String, seed_id: String, nm: String, kind: String, style: String, nat: int, x: int, z: int,
		parent: String, ov: Variant, sub: bool) -> Dictionary:
	return {"id": id, "seed_id": seed_id, "name": nm, "kind": kind, "style": style, "nation": nat, "x": x, "z": z,
		"parent": parent, "site": ov if ov is Dictionary else {}, "sub": sub}

static func snake(name: String) -> String:
	var re: RegEx = RegEx.create_from_string("[^a-z0-9]+")
	var s: String = re.sub(name.to_lower(), "_", true)
	return s.lstrip("_").rstrip("_")

#MC:549, 572: other sites (flag 1) and plain POI label points (flag 0), minus same-name points and points <= 4 px away.
static func neighbours(sites: Array[Dictionary], labels: Array, i: int, radius: float, last_grow: bool) -> PackedVector2Array:
	var s: Dictionary = sites[i]
	var o: Vector2 = Vector2(float(s["x"]), float(s["z"]))
	var cand: Array = []
	for q: Dictionary in sites:
		cand.append([Vector2(float(q["x"]), float(q["z"])), q["name"], true])
	if not last_grow:
		for p: Dictionary in labels:
			var ty: String = "volcano" if p.get("volcano", false) else String(p.get("type", ""))
			if ty != "water" and ty != "city" and ty != "capital":
				cand.append([Vector2(float(p["x"]), float(p["y"])), String(p.get("name", "")), false])
	var out: PackedVector2Array = PackedVector2Array()
	for c: Array in cand:
		var d: float = o.distance_to(c[0])
		if c[1] != s["name"] and d > 4.0 and d < radius * 3.0:
			out.append(c[0])
	return out

#{"rgb": {0xRRGGBB: id}, "name": {id: name}, "ids": ids in file order} from map-nations.json.
static func _nations() -> Dictionary:
	var out: Dictionary = {"rgb": {}, "name": {}, "ids": []}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(MapNations.JSON_PATH))
	if not (v is Dictionary):
		return out
	for n: Variant in (v as Dictionary).get("nations", []):
		var c: Color = Color(String(n["color"]))
		out["rgb"][(c.r8 << 16) | (c.g8 << 8) | c.b8] = int(n["id"])
		out["name"][int(n["id"])] = String(n["name"])
		(out["ids"] as Array).append(int(n["id"]))
	return out

static func _px(img: Image, rgb: Dictionary, x: int, z: int) -> int:
	if img == null or x < 0 or z < 0 or x >= img.get_width() or z >= img.get_height():
		return 0
	var c: Color = img.get_pixel(x, z)
	return 0 if c.a8 < 128 else int(rgb.get((c.r8 << 16) | (c.g8 << 8) | c.b8, 0))

#MC:133: the nation at the point, else the first nation px on square rings out to RING_PX.
static func _nation_at(img: Image, rgb: Dictionary, x: int, z: int) -> int:
	var n: int = _px(img, rgb, x, z)
	for r: int in range(1, RING_PX + 1):
		if n != 0:
			return n
		for dz: int in range(-r, r + 1):
			var dx: int = -r
			while dx <= r:
				n = _px(img, rgb, x + dx, z + dz)
				if n != 0:
					return n
				dx += 1 if absi(dz) == r else 2 * r
	return n
