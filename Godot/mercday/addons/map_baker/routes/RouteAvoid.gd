@tool
class_name RouteAvoid extends RefCounted

#MC avoid mask: the avoid region plus the 4-connected rock blob touching it, dilated (MC:637-640).

const AVOID_REACH_CELLS: int = 180
const AVOID_PAD_CELLS: int = 6


#1 = avoid. land holds class * 4 + tone per cell (255 none); rock_class < 0 floods nothing.
static func build(region: PackedByteArray, land: PackedByteArray, avoid_byte: int, rock_class: int, rw: int,
		rh: int) -> PackedByteArray:
	var n: int = rw * rh
	var out: PackedByteArray = PackedByteArray()
	out.resize(n)
	if avoid_byte <= 0 or region.size() < n:
		return out
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(n)
	var q: PackedInt32Array = PackedInt32Array()
	var sx: float = 0.0
	var sz: float = 0.0
	for j: int in n:
		if region[j] == avoid_byte:
			seen[j] = 1
			q.append(j)
			sx += float(j % rw)
			sz += floorf(float(j) / float(rw))
	if q.is_empty():
		return out
	var cx: float = sx / float(q.size())
	var cz: float = sz / float(q.size())
	var r2: float = float(AVOID_REACH_CELLS * AVOID_REACH_CELLS)
	var has_land: bool = land.size() >= n and rock_class >= 0
	var h: int = 0
	while h < q.size() and has_land:
		var j: int = q[h]
		h += 1
		var x: int = j % rw
		for nb: int in [j - 1, j + 1, j - rw, j + rw]:
			if nb < 0 or nb >= n or seen[nb] != 0 or land[nb] == 255 or (land[nb] >> 2) != rock_class:
				continue
			var nx: int = nb % rw
			var nz: int = floori(float(nb) / float(rw))
			if absi(nx - x) > 1 or (float(nx) - cx) ** 2 + (float(nz) - cz) ** 2 > r2:
				continue
			seen[nb] = 1
			q.append(nb)
	var p: int = AVOID_PAD_CELLS
	for j: int in q:
		var x: int = j % rw
		var z: int = floori(float(j) / float(rw))
		for zz: int in range(maxi(0, z - p), mini(rh - 1, z + p) + 1):
			var row: int = zz * rw
			for xx: int in range(maxi(0, x - p), mini(rw - 1, x + p) + 1):
				out[row + xx] = 1
	return out
