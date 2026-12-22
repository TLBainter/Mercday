class_name ScreenShake extends Node

#A short jitter of the nodes in targets: shake(level) moves each of them by a fresh random offset every frame for SECONDS,
#then puts it back on the exact position it started from.

const SECONDS: float = 0.45
const PX_PER_LEVEL: float = 1.6
const MAX_LEVEL: int = 10

#Paths from this node to the Control or Node2D nodes that shake; any other node is skipped.
@export var targets: Array[NodePath] = []

#The farthest a target moves from its start while shaking, in pixels.
var reach: float = 0.0

var _left: float = 0.0
var _starts: Dictionary = {}


func _ready() -> void:
	set_process(false)


func _exit_tree() -> void:
	_restore()


#Shakes by level, clamped to 0..MAX_LEVEL; 0 does nothing. A shake that is already running restarts its timer and keeps
#the positions it started from.
func shake(level: int) -> void:
	var strength: int = clampi(level, 0, MAX_LEVEL)
	if strength <= 0:
		return
	reach = float(strength) * PX_PER_LEVEL
	_left = SECONDS
	for path: NodePath in targets:
		var node: Node = get_node_or_null(path)
		if _moves(node) and not _starts.has(path):
			_starts[path] = _position_of(node)
	set_process(true)


#How many targets the running shake moves.
func moving() -> int:
	return _starts.size()


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_restore()
		return
	for path: NodePath in _starts:
		var node: Node = get_node_or_null(path)
		if _moves(node):
			var start: Vector2 = _starts[path]
			_place(node, start + Vector2.from_angle(randf() * TAU) * randf_range(0.0, reach))


func _restore() -> void:
	for path: NodePath in _starts:
		var node: Node = get_node_or_null(path)
		if _moves(node):
			var start: Vector2 = _starts[path]
			_place(node, start)
	_starts.clear()
	_left = 0.0
	set_process(false)


static func _moves(node: Node) -> bool:
	return node is Control or node is Node2D


static func _position_of(node: Node) -> Vector2:
	return (node as Control).position if node is Control else (node as Node2D).position


static func _place(node: Node, at: Vector2) -> void:
	if node is Control:
		(node as Control).position = at
	else:
		(node as Node2D).position = at
