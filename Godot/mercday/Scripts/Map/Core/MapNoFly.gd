@tool
class_name MapNoFly extends RefCounted

#Nations airships keep out of, and the clearance in map px a flight path holds from their borders.

const NATIONS: Array[int] = [1, 3, 4, 10, 11]
const MARGIN_PX := 28.0


static func avoided(home_id: int) -> Array[int]:
	var out: Array[int] = []
	for id: int in NATIONS:
		if id != home_id:
			out.append(id)
	return out
