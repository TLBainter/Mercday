@tool
class_name RouteHash extends RefCounted

#MC smoothstep value noise vq over MapRng.hh, shared by the cost grid, the paint and the scatter.


static func vq(x: float, z: float) -> float:
	var xi: int = floori(x)
	var zi: int = floori(z)
	var fx: float = _smooth(x - float(xi))
	var fz: float = _smooth(z - float(zi))
	return ((MapRng.hh(xi, zi) * (1.0 - fx) + MapRng.hh(xi + 1, zi) * fx) * (1.0 - fz)
		+ (MapRng.hh(xi, zi + 1) * (1.0 - fx) + MapRng.hh(xi + 1, zi + 1) * fx) * fz)


static func _smooth(f: float) -> float:
	return f * f * (3.0 - 2.0 * f)
