class_name Rng

#Generation draws go through here so a caller can run a whole generation on its own RNG; an empty stack draws the global.

static var _stack: Array[RandomNumberGenerator] = []


#Null is pushed too, so every pop pairs with its push.
static func push(rng: RandomNumberGenerator) -> void:
	_stack.append(rng)


static func pop() -> void:
	if not _stack.is_empty():
		_stack.pop_back()


#The nearest pushed rng; a null entry inherits the one beneath it instead of hiding it.
static func current() -> RandomNumberGenerator:
	for i: int in range(_stack.size() - 1, -1, -1):
		if _stack[i] != null:
			return _stack[i]
	return null


static func rand_float() -> float:
	var rng: RandomNumberGenerator = current()
	if rng == null:
		return randf()
	return rng.randf()


static func rand_int() -> int:
	var rng: RandomNumberGenerator = current()
	if rng == null:
		return randi()
	return rng.randi()


static func rand_range_f(lo: float, hi: float) -> float:
	var rng: RandomNumberGenerator = current()
	if rng == null:
		return randf_range(lo, hi)
	return rng.randf_range(lo, hi)


static func rand_range_i(lo: int, hi: int) -> int:
	var rng: RandomNumberGenerator = current()
	if rng == null:
		return randi_range(lo, hi)
	return rng.randi_range(lo, hi)


static func shuffle(arr: Array) -> void:
	var rng: RandomNumberGenerator = current()
	if rng == null:
		arr.shuffle()
		return
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var held: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = held


static func pick(arr: Array) -> Variant:
	if arr.is_empty():
		return null
	var rng: RandomNumberGenerator = current()
	if rng == null:
		return arr.pick_random()
	return arr[rng.randi_range(0, arr.size() - 1)]
