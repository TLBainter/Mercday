class_name TimelineTree extends RefCounted

#The drawn tree of parsed timeline steps (TimelineGrammar.parse) for the contract builder: parents, subtrees and moves.


#Each step's drawn parent index, -1 on the spine: no if, an if naming no other step, or a step on an if cycle.
static func parents(steps: Array) -> Array[int]:
	var out: Array[int] = []
	for i: int in range(steps.size()):
		var wanted: String = (steps[i] as TimelineGrammar.Step).if_id
		var found: int = -1
		if wanted != "":
			for j: int in range(steps.size()):
				if j != i and (steps[j] as TimelineGrammar.Step).id == wanted:
					found = j
					break
		out.append(found)
	var on_cycle: Array[int] = []
	for i: int in range(steps.size()):
		var seen: Array[int] = []
		var at: int = out[i]
		while at >= 0 and not seen.has(at):
			if at == i:
				on_cycle.append(i)
				break
			seen.append(at)
			at = out[at]
	for i: int in on_cycle:
		out[i] = -1
	return out


static func children_of(steps: Array, index: int) -> Array[int]:
	var up: Array[int] = parents(steps)
	var out: Array[int] = []
	for i: int in range(steps.size()):
		if i != index and up[i] == index:
			out.append(i)
	return out


#Every step below index in the drawn tree, ascending.
static func descendants(steps: Array, index: int) -> Array[int]:
	var up: Array[int] = parents(steps)
	var out: Array[int] = []
	var queue: Array[int] = [index]
	while not queue.is_empty():
		var at: int = queue.pop_front()
		for i: int in range(steps.size()):
			if up[i] == at and i != index and not out.has(i):
				out.append(i)
				queue.append(i)
	out.sort()
	return out


#The last list index of index's subtree; a new child of index goes in at subtree_end + 1.
static func subtree_end(steps: Array, index: int) -> int:
	var below: Array[int] = descendants(steps, index)
	return index if below.is_empty() else maxi(index, below.back())


#The steps under the same parent and outcome as index, list order, index included; the spine holds the orphans too.
static func siblings(steps: Array, index: int) -> Array[int]:
	var up: Array[int] = parents(steps)
	var outcome: String = (steps[index] as TimelineGrammar.Step).if_outcome
	var out: Array[int] = []
	for i: int in range(steps.size()):
		if up[i] == up[index] and (up[i] < 0 or (steps[i] as TimelineGrammar.Step).if_outcome == outcome):
			out.append(i)
	return out


#Moves index and its subtree past the neighbouring sibling subtree; false and unchanged when there is none or the
#last step would change.
static func move_subtree(steps: Array, index: int, up: bool) -> bool:
	var near: Array[int] = siblings(steps, index)
	var at: int = near.find(index)
	var other: int = at - 1 if up else at + 1
	if other < 0 or other >= near.size():
		return false
	var moving: Array[int] = [index]
	moving.append_array(descendants(steps, index))
	var before: Variant = steps[near[other]]
	if not up:
		var after: int = subtree_end(steps, near[other]) + 1
		while after < steps.size() and moving.has(after):
			after += 1
		before = steps[after] if after < steps.size() else null
	var moved: Array = _reinsert(steps, moving, before)
	if moved.back() != steps.back():
		return false
	steps.clear()
	steps.append_array(moved)
	return true


#Moves index and its subtree, in list order, to sit before the step now at before (steps.size() = the end); the new
#index of steps[index]; index itself when before is the block head (already in place); -1 and unchanged when before
#lies elsewhere inside the moving block.
static func move_block(steps: Array, index: int, before: int) -> int:
	if before == index:
		return index
	var moving: Array[int] = [index]
	moving.append_array(descendants(steps, index))
	if moving.has(before):
		return -1
	var moved_step: Variant = steps[index]
	var target: Variant = steps[before] if before >= 0 and before < steps.size() else null
	var out: Array = _reinsert(steps, moving, target)
	steps.clear()
	steps.append_array(out)
	return steps.find(moved_step)


#steps with the moving indices, in list order, taken out and put back in front of target (null: at the end).
static func _reinsert(steps: Array, moving: Array[int], target: Variant) -> Array:
	var block: Array = []
	var rest: Array = []
	for i: int in range(steps.size()):
		if moving.has(i):
			block.append(steps[i])
		else:
			rest.append(steps[i])
	var insert_at: int = rest.find(target) if target != null else rest.size()
	var out: Array = rest.slice(0, insert_at)
	out.append_array(block)
	out.append_array(rest.slice(insert_at))
	return out


#The drawn order: spine steps in list order, each followed by its success subtrees, then its failure subtrees.
static func tree_order(steps: Array) -> Array[int]:
	var up: Array[int] = parents(steps)
	var out: Array[int] = []
	for i: int in range(steps.size()):
		if up[i] < 0:
			_walk(steps, up, i, out)
	return out


static func _walk(steps: Array, up: Array[int], index: int, out: Array[int]) -> void:
	if out.has(index):
		return
	out.append(index)
	for outcome: String in TimelineGrammar.OUTCOMES:
		for i: int in range(steps.size()):
			if up[i] == index and (steps[i] as TimelineGrammar.Step).if_outcome == outcome:
				_walk(steps, up, i, out)
