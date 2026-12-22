@tool
class_name EventScriptCheck extends RefCounted

#Findings on an event script: {level: &"error" or &"warn", node: int, text: String}: label clashes, then
#per node findings in node order, then unreached nodes. rows maps a row id to its {kind, text} cells; an empty rows
#reads the shipped sheet through EventBook.

const TARGETS_PATH: String = "res://Resources/Mercdave/Events/targets.tres"
const ROW_FX: Array[StringName] = [&"pick", &"paint", &"nation"]
const SPOKEN: Array[String] = ["say", "ask"]
const RESULT_FIELDS: Array[StringName] = [&"good", &"mid", &"low", &"ok", &"fail", &"scold", &"resume"]


static func check(script: EventScript, rows: Dictionary = {}, targets: EventTargetSet = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if script == null:
		return out
	if targets == null:
		targets = load(TARGETS_PATH) as EventTargetSet
	var held: Dictionary = {}
	for i: int in range(script.nodes.size()):
		var node: EventNode = script.nodes[i]
		if node == null or node.label == &"":
			continue
		if held.has(node.label):
			_add(out, &"error", i, "label %s is also on node %d" % [node.label, int(held[node.label])])
		else:
			held[node.label] = i
	for i: int in range(script.nodes.size()):
		var node: EventNode = script.nodes[i]
		if node == null:
			continue
		for jump: StringName in jumps(node, false):
			if not held.has(jump):
				_add(out, &"error", i, "no node holds the label %s" % jump)
		var row: Dictionary = _row(rows, node.id) if node.id != &"" else {}
		if node.id != &"" and row.is_empty():
			_add(out, &"error", i, "row %s is not in the sheet" % node.id)
			continue
		var kind: String = String(row.get("kind", ""))
		if ROW_FX.has(node.fx) and kind != String(node.fx):
			_add(out, &"error", i, "fx %s sits on a %s row" % [node.fx, kind if kind != "" else "missing"])
		if node.id == &"":
			continue
		if kind == "click":
			var target: StringName = EventBook.parse_line(String(row.get("text", ""))).click
			if targets == null or targets.row(target) == null:
				_add(out, &"error", i, "click target %s has no targets row" % target)
		if SPOKEN.has(kind) and long_text(String(row.get("text", ""))):
			_add(out, &"warn", i, "row %s is longer than %d characters" % [node.id, EventBook.LINE_LIMIT])
	var reached: Array[bool] = reach(script)
	for i: int in range(reached.size()):
		if not reached[i]:
			_add(out, &"warn", i, "no link reaches this node")
	return out


static func has_error(findings: Array[Dictionary]) -> bool:
	for finding: Dictionary in findings:
		if finding["level"] == &"error":
			return true
	return false


#The labels a node can jump to: go, to and the branch labels, plus the fx results, scold and resume when all is true.
static func jumps(node: EventNode, all: bool = true) -> Array[StringName]:
	var out: Array[StringName] = []
	var named: Array[StringName] = [node.go, node.to]
	for value: Variant in node.branches.values():
		named.append(StringName(str(value)))
	if all:
		for field: StringName in RESULT_FIELDS:
			named.append(node.get(field))
	for jump: StringName in named:
		if jump != &"" and not out.has(jump):
			out.append(jump)
	return out


#Per node, whether the first node reaches it by falling through, by a skipped only or once rule or by a jump.
static func reach(script: EventScript) -> Array[bool]:
	var reached: Array[bool] = []
	reached.resize(script.nodes.size())
	reached.fill(false)
	var pending: Array[int] = [0]
	while not pending.is_empty():
		var i: int = pending.pop_back()
		if i < 0 or i >= reached.size() or reached[i]:
			continue
		reached[i] = true
		var node: EventNode = script.nodes[i]
		if node == null:
			pending.append(i + 1)
			continue
		if (node.go == &"" and node.to == &"") or node.only != &"" or node.once:
			pending.append(i + 1)
		for jump: StringName in jumps(node):
			pending.append(script.index_of(jump))
		if node.scold != &"":
			pending.append(script.index_of(StringName(String(node.scold) + "2")))
	return reached


static func long_text(text: String) -> bool:
	return EventBook.parse_line(text).plain().length() > EventBook.LINE_LIMIT


static func _row(rows: Dictionary, id: StringName) -> Dictionary:
	if rows.is_empty():
		EventBook.ensure_loaded()
		return EventBook.row(id)
	return rows.get(String(id), {}) as Dictionary


static func _add(out: Array[Dictionary], level: StringName, node: int, text: String) -> void:
	out.append({"level": level, "node": node, "text": text})
