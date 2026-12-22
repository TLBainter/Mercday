class_name MenuCameraPath
extends Resource

#The drift of the title backdrop: each leg is a polyline in map image px the camera follows at speed px per second.
#At a leg end the view dips to dark for dip_s seconds and the next leg starts; the last leg loops to the first.

@export var legs: Array[PackedVector2Array] = []
@export var speed: float = 18.0
@export var dip_s: float = 0.85
@export var zoom: float = 2.0


#The point dist px along a leg, clamped to its ends; ZERO for a leg that does not exist.
func point(leg: int, dist: float) -> Vector2:
	if leg < 0 or leg >= legs.size() or legs[leg].is_empty():
		return Vector2.ZERO
	var line: PackedVector2Array = legs[leg]
	var left: float = maxf(dist, 0.0)
	for i: int in range(1, line.size()):
		var span: float = line[i - 1].distance_to(line[i])
		if left <= span and span > 0.0:
			return line[i - 1].lerp(line[i], left / span)
		left -= span
	return line[line.size() - 1]


func length(leg: int) -> float:
	if leg < 0 or leg >= legs.size():
		return 0.0
	var line: PackedVector2Array = legs[leg]
	var total: float = 0.0
	for i: int in range(1, line.size()):
		total += line[i - 1].distance_to(line[i])
	return total
