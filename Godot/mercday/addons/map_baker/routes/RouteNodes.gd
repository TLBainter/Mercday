@tool
class_name RouteNodes extends RefCounted

#Trade route name resolution, "@x,z" parsing and the MC ring snap that places a node on the cost grid.

const SNAP_RADIUS_CELLS: int = 60
const SOUTH_BIAS: float = 0.5
const MANUAL_SNAP_PX: int = 24
const BLOCKED: float = 1.0e30
const KINDS: Dictionary = {"capital": "town", "city": "town", "temple": "temple", "station": "station",
	"landmark": "landmark"}


#Vector2i(-1, -1) when s is not "@x,z" with two non-negative integers.
static func parse_at(s: String) -> Vector2i:
	if not s.begins_with("@"):
		return Vector2i(-1, -1)
	var parts: PackedStringArray = s.substr(1).split(",")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i(-1, -1)
	var p: Vector2i = Vector2i(parts[0].to_int(), parts[1].to_int())
	return p if p.x >= 0 and p.y >= 0 else Vector2i(-1, -1)


#Decoded label text to {"key", "x", "z"} (image px); the first record of a text wins.
static func label_index(labels: Resource) -> Dictionary:
	var out: Dictionary = {}
	var ls: MapLabelSet = labels as MapLabelSet
	if ls == null:
		return out
	for i: int in mini(ls.texts.size(), mini(ls.keys.size(), ls.pos.size())):
		var text: String = ls.texts[i].replace("\\'", "'")
		if not out.has(text):
			out[text] = {"key": ls.keys[i], "x": roundi(ls.pos[i].x), "z": roundi(ls.pos[i].z)}
	return out


#Settlements name to row; the row with the lowest index wins a duplicate name.
static func row_index(rows: Array) -> Dictionary:
	var out: Dictionary = {}
	for r: Variant in rows:
		if not (r is Dictionary):
			continue
		var row: Dictionary = r
		var key: String = String(row.get("name", ""))
		if not out.has(key) or int(row.get("index", 0)) < int((out[key] as Dictionary).get("index", 0)):
			out[key] = row
	return out


#Node record for a TJ name, or {} when no source knows it. Order: "@x,z" literal, settlements row, label text.
static func resolve(name: String, rows: Dictionary, labels: Dictionary) -> Dictionary:
	if name.begins_with("@"):
		var p: Vector2i = parse_at(name)
		return {} if p.x < 0 else _node(name, name, "point", 0, p.x, p.y)
	if rows.has(name):
		var row: Dictionary = rows[name]
		var kind: String = String(KINDS.get(String(row.get("kind", "")), "landmark"))
		return _node(name, String(row.get("id", name)), kind, int(row.get("owner", 0)),
			int(row.get("label_x", row.get("x", 0))), int(row.get("label_z", row.get("z", 0))))
	if labels.has(name):
		var lab: Dictionary = labels[name]
		return _node(name, String(lab["key"]), "poi", 0, int(lab["x"]), int(lab["z"]))
	return {}


#Street cells (occ 2) of one owner inside rect [x0, z0, x1, z1] (image px), ascending j.
static func town_cells(occ: PackedByteArray, owner: PackedByteArray, owner_id: int, rect: Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var w: int = MapConst.BLOCKS_X
	var h: int = MapConst.BLOCKS_Y
	if rect.size() < 4 or occ.size() != w * h or owner.size() != w * h:
		return out
	var x0: int = clampi(int(rect[0]) >> 1, 0, w - 1)
	var z0: int = clampi(int(rect[1]) >> 1, 0, h - 1)
	var x1: int = clampi(int(rect[2]) >> 1, 0, w - 1)
	var z1: int = clampi(int(rect[3]) >> 1, 0, h - 1)
	for cz: int in range(z0, z1 + 1):
		for cx: int in range(x0, x1 + 1):
			var j: int = cz * w + cx
			if occ[j] == SettlementGrid.OCC_STREET and owner[j] == owner_id:
				out.append(j)
	return out


#Cell for image px (x, z): the nearest prefer cell within the radius, else the first ring with a passable cell.
static func snap(cost: PackedFloat32Array, x: int, z: int, prefer: PackedInt32Array) -> int:
	var w: int = MapConst.BLOCKS_X
	var h: int = MapConst.BLOCKS_Y
	if cost.size() != w * h:
		return -1
	var cx: int = x >> 1
	var cz: int = z >> 1
	var best: int = -1
	var best_d: int = 1 << 40
	for j: int in prefer:
		var dx: int = j % w - cx
		var dz: int = floori(float(j) / float(w)) - cz
		if maxi(absi(dx), absi(dz)) > SNAP_RADIUS_CELLS:
			continue
		var d: int = dx * dx + dz * dz
		if d < best_d or (d == best_d and j < best):
			best_d = d
			best = j
	if best >= 0:
		return best
	for r: int in SNAP_RADIUS_CELLS + 1:
		var hit: int = -1
		var hit_d: float = 1.0e9
		for dz: int in range(-r, r + 1):
			var zz: int = cz + dz
			if zz < 0 or zz >= h:
				continue
			for dx: int in range(-r, r + 1, 1 if absi(dz) == r else 2 * r):
				var xx: int = cx + dx
				if xx < 0 or xx >= w or cost[zz * w + xx] >= BLOCKED:
					continue
				var score: float = float(dx * dx + dz * dz) + (SOUTH_BIAS if dz < 0 else 0.0)
				if score < hit_d:
					hit_d = score
					hit = zz * w + xx
		if hit >= 0:
			return hit
	return -1


static func _node(name: String, key: String, kind: String, owner: int, x: int, z: int) -> Dictionary:
	return {"name": name, "key": key, "kind": kind, "owner": owner, "x": x, "z": z, "no_auto": false}
