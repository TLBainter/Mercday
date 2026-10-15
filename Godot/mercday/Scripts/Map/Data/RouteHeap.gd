@tool
class_name RouteHeap extends RefCounted
#Packed binary min-heap of (key, value) pairs for RouteGraph.

var keys: PackedFloat64Array = PackedFloat64Array()
var vals: PackedInt32Array = PackedInt32Array()
var count: int = 0


func push(key: float, val: int) -> void:
	if count == keys.size():
		var cap: int = maxi(16, count * 2)
		keys.resize(cap)
		vals.resize(cap)
	var i: int = count
	count += 1
	while i > 0:
		var parent: int = (i - 1) >> 1
		if keys[parent] <= key:
			break
		keys[i] = keys[parent]
		vals[i] = vals[parent]
		i = parent
	keys[i] = key
	vals[i] = val


#Returns the value with the smallest key, or -1 when empty.
func pop() -> int:
	if count == 0:
		return -1
	var top: int = vals[0]
	count -= 1
	if count == 0:
		return top
	var key: float = keys[count]
	var val: int = vals[count]
	var i: int = 0
	while true:
		var c: int = 2 * i + 1
		if c >= count:
			break
		if c + 1 < count and keys[c + 1] < keys[c]:
			c += 1
		if keys[c] >= key:
			break
		keys[i] = keys[c]
		vals[i] = vals[c]
		i = c
	keys[i] = key
	vals[i] = val
	return top


func peek_key() -> float:
	return keys[0] if count > 0 else INF


func is_empty() -> bool:
	return count == 0


func clear() -> void:
	count = 0
