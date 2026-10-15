@tool
class_name RouteHash extends RefCounted

#MC integer hash hh and smoothstep value noise vq, shared by the cost grid, the paint and the scatter.


static func hh(x: int, z: int) -> float:
	return MapRng.hh(x, z)


static func vq(x: float, z: float) -> float:
	var xi: int = floori(x)
	var zi: int = floori(z)
	var fx: float = _smooth(x - float(xi))
	var fz: float = _smooth(z - float(zi))
	return ((hh(xi, zi) * (1.0 - fx) + hh(xi + 1, zi) * fx) * (1.0 - fz)
		+ (hh(xi, zi + 1) * (1.0 - fx) + hh(xi + 1, zi + 1) * fx) * fz)


static func _smooth(f: float) -> float:
	return f * f * (3.0 - 2.0 * f)
