@tool
class_name MapDocks extends RefCounted

#Settlements an airship sets down at: the rows of settlements.json whose kind is one of KINDS and that own a
#settle_hit texel. Positions are image px; a point lies in a dock when the half-resolution settle_hit owner
#texel under it names a dock row.

const KINDS: PackedStringArray = ["city", "capital"]
const HIT_KEY: StringName = &"settle_hit"


static func is_dock_row(rec: Dictionary) -> bool:
	return KINDS.has(String(rec.get("kind", "")))


#Settlement indices of every dock, ascending. hit is the settle_hit image, read from the bake when null; with none
#baked every row of a dock kind counts.
static func docks(ms: MapSettlements = null, hit: Image = null) -> PackedInt32Array:
	var src: MapSettlements = ms if ms != null else MapSettlements.load_default()
	var img: Image = hit if hit != null else MapData.baked_image(HIT_KEY)
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in src.count():
		if is_dock_row(src.record(i)) and (img == null or owns(i, src.record(i), img)):
			out.append(i)
	return out


#True when settlement i (row rec) owns a settle_hit texel of hit inside its rect (image px [x0, z0, x1, z1]), or the
#texel under its point when the row has no rect.
static func owns(i: int, rec: Dictionary, hit: Image) -> bool:
	var r: Array = rec.get("rect", [])
	if r.size() < 4:
		return owner_at(Vector2(float(rec.get("x", 0)), float(rec.get("z", 0))), hit) == i
	var w: int = hit.get_width()
	var h: int = hit.get_height()
	for cz: int in range(maxi(0, int(r[1]) >> 1), mini(h - 1, int(r[3]) >> 1) + 1):
		for cx: int in range(maxi(0, int(r[0]) >> 1), mini(w - 1, int(r[2]) >> 1) + 1):
			if MapSettlements.index_from_pick(hit.get_pixel(cx, cz).r8) == i:
				return true
	return false


#Settlement index named by the settle_hit owner texel of hit under the image px p, -1 when none or off the image.
static func owner_at(p: Vector2, hit: Image) -> int:
	var cx: int = int(MapRng.jround(p.x)) >> 1
	var cz: int = int(MapRng.jround(p.y)) >> 1
	if cx < 0 or cz < 0 or cx >= hit.get_width() or cz >= hit.get_height():
		return -1
	return MapSettlements.index_from_pick(hit.get_pixel(cx, cz).r8)


static func is_dock(i: int, ms: MapSettlements = null) -> bool:
	var src: MapSettlements = ms if ms != null else MapSettlements.load_default()
	return is_dock_row(src.record(i))


#Image px of settlement i.
static func pos_of(i: int, ms: MapSettlements = null) -> Vector2:
	var src: MapSettlements = ms if ms != null else MapSettlements.load_default()
	var rec: Dictionary = src.record(i)
	return Vector2(float(rec.get("x", 0)), float(rec.get("z", 0)))


#Dock nearest the image px p whose nation is not in avoid, ties to the lower index; -1 when none. hit as in docks.
static func nearest_dock(p: Vector2, avoid: Array[int] = MapNoFly.NATIONS, ms: MapSettlements = null,
		hit: Image = null) -> int:
	var src: MapSettlements = ms if ms != null else MapSettlements.load_default()
	var best: int = -1
	var best_d: float = INF
	for i: int in docks(src, hit):
		if avoid.has(src.nation_of(i)):
			continue
		var d: float = pos_of(i, src).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


#Dock whose footprint holds the image px p (the settle_hit owner texel under it), -1 when it lies in none. hit is the
#settle_hit image, read from the bake when null.
static func dock_of(p: Vector2, hit: Image = null, ms: MapSettlements = null) -> int:
	var img: Image = hit if hit != null else MapData.baked_image(HIT_KEY)
	if img == null:
		return -1
	var i: int = owner_at(p, img)
	return i if i >= 0 and is_dock(i, ms) else -1
