class_name TimelineOps extends RefCounted

#The contract builder's edits of a parsed timeline step list (TimelineGrammar.parse): insert, remove, reorder and drop.
#Each edits the list in place; TimelineEditor settles and stores the result.

enum Drop { MOVED, REFUSED, SAME, IGNORED }


#Before the last step, so the last step stays last and keeps its fail; the new step's index.
static func add(steps: Array, step: TimelineGrammar.Step) -> int:
	var at: int = TimelineGrammar.last_index(steps)
	steps.insert(at, step)
	return at


#After index's subtree, as its child or as the next step on its level; the new step's index.
static func insert_after(steps: Array, index: int, step: TimelineGrammar.Step) -> int:
	var at: int = TimelineTree.subtree_end(steps, index) + 1
	steps.insert(at, step)
	return at


#Removes the step at index; the steps that waited on it run always. True when any step waited on it.
static func remove(steps: Array, index: int) -> bool:
	var gone: TimelineGrammar.Step = steps[index]
	steps.remove_at(index)
	var reset: bool = false
	for step: TimelineGrammar.Step in steps:
		if step.if_id == gone.id:
			step.if_id = ""
			step.if_outcome = ""
			reset = true
	return reset


#Removes the step at index; its children take its place, waiting on what it waited on.
static func promote(steps: Array, index: int) -> void:
	var gone: TimelineGrammar.Step = steps[index]
	var spine: bool = TimelineTree.parents(steps)[index] < 0
	for child: int in TimelineTree.children_of(steps, index):
		var step: TimelineGrammar.Step = steps[child]
		step.if_id = "" if spine else gone.if_id
		step.if_outcome = "" if spine else gone.if_outcome
	steps.remove_at(index)


#Removes the step at index with its whole subtree; false and unchanged when fewer than MIN_STEPS would be left.
static func remove_branch(steps: Array, index: int) -> bool:
	var block: Array[int] = [index]
	block.append_array(TimelineTree.descendants(steps, index))
	if steps.size() - block.size() < TimelineGrammar.MIN_STEPS:
		return false
	block.sort()
	block.reverse()
	for i: int in block:
		steps.remove_at(i)
	return true


#Reorders the steps to the drawn tree order.
static func tidy(steps: Array) -> void:
	var ordered: Array = []
	for i: int in TimelineTree.tree_order(steps):
		ordered.append(steps[i])
	steps.clear()
	steps.append_array(ordered)


#where: "success" or "failure" re-parents the subtree at from under index; "before" or "after" makes it index's
#sibling. A drop into its own subtree or one that changes the last step is REFUSED and leaves steps unchanged.
static func drop(steps: Array, from: int, index: int, where: String) -> Drop:
	var step: TimelineGrammar.Step = steps[from]
	var target: TimelineGrammar.Step = steps[index]
	var block: Array[int] = [from]
	block.append_array(TimelineTree.descendants(steps, from))
	if block.has(index) or (where == "failure" and target.fail):
		return Drop.REFUSED
	var before: int = index
	if where != "before":
		before = TimelineTree.subtree_end(steps, index) + 1
	var wanted_id: String = target.id
	var wanted_outcome: String = where
	if where == "before" or where == "after":
		wanted_id = target.if_id
		wanted_outcome = target.if_outcome
	elif where != "success" and where != "failure":
		return Drop.IGNORED
	var held: Array = steps.duplicate()
	var old_id: String = step.if_id
	var old_outcome: String = step.if_outcome
	step.if_id = wanted_id
	step.if_outcome = wanted_outcome
	var at: int = TimelineTree.move_block(steps, from, before)
	if at < 0 or steps.back() != held.back():
		steps.clear()
		steps.append_array(held)
		step.if_id = old_id
		step.if_outcome = old_outcome
		return Drop.REFUSED
	if steps == held and old_id == wanted_id and old_outcome == wanted_outcome:
		return Drop.SAME
	return Drop.MOVED
