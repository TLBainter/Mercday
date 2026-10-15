class_name TimelineLayout extends RefCounted

#The drawn shape of a timeline's steps for the step tree: one record per step in drawn order (TimelineGrammar.tree_order).

const DEPTH_CAP: int = 4
const INDENT: float = 20.0


static func build(steps: Array) -> Array[Dictionary]:
	var up: Array[int] = TimelineGrammar.parents(steps)
	var drawn: Array[int] = TimelineGrammar.tree_order(steps)
	var spine: Array[int] = []
	for i: int in drawn:
		if up[i] < 0:
			spine.append(i)
	var out: Array[Dictionary] = []
	for i: int in drawn:
		var step: TimelineGrammar.Step = steps[i]
		var raw: int = 0
		var at: int = up[i]
		while at >= 0 and raw <= steps.size():
			raw += 1
			at = up[at]
		var record: Dictionary = {"index": i, "depth": mini(raw, DEPTH_CAP), "raw_depth": raw, "parent": up[i],
			"outcome": step.if_outcome if up[i] >= 0 else "", "orphan": step.if_id != "" and up[i] < 0,
			"final": i == steps.size() - 1, "badge": i + 1, "ok_children": _slot(steps, up, i, "success"),
			"fail_children": _slot(steps, up, i, "failure"), "last_in_slot": false, "rejoin": false}
		if up[i] < 0:
			record["last_in_slot"] = spine.back() == i
		else:
			var slot: Array[int] = _slot(steps, up, up[i], step.if_outcome)
			record["last_in_slot"] = slot.back() == i
		out.append(record)
	for i: int in drawn:
		var below: Array[int] = TimelineGrammar.descendants(steps, i)
		if below.is_empty() or up[i] >= 0:
			continue
		var last: int = -1
		for k: int in range(out.size()):
			if below.has(int(out[k]["index"])):
				last = k
		out[last]["rejoin"] = true
	return out


static func order(steps: Array) -> Array[int]:
	var out: Array[int] = []
	for record: Dictionary in build(steps):
		out.append(int(record["index"]))
	return out


static func record_of(records: Array[Dictionary], index: int) -> Dictionary:
	for record: Dictionary in records:
		if int(record["index"]) == index:
			return record
	return {}


static func _slot(steps: Array, up: Array[int], index: int, outcome: String) -> Array[int]:
	var out: Array[int] = []
	for i: int in range(steps.size()):
		if up[i] == index and (steps[i] as TimelineGrammar.Step).if_outcome == outcome:
			out.append(i)
	return out
