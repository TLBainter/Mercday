class_name TreeEdgeDef
extends Resource

#One connector of an upgrade tree as plain data. from and to name a block or a category box. The route is
#&"elbow" (one line of right angles), &"spine" (a shared upright line beside the source, one arm per target) or
#&"bus" (a shared bar above or below the targets, one drop per target); edges of one source, route, exit side and
#offset form one spine or bus. The colour role is &"source" (the colour leaving the source), &"done" (the done
#colour once the target box is complete, the lit colour before) or &"lit".

@export var from: String = ""
@export var to: String = ""
@export var route: StringName = &"elbow"
#&"top", &"bottom", &"left" or &"right".
@export var exit: StringName = &"bottom"
#Slides the exit point along its face: right on a top or bottom face, down on a side face.
@export var exit_offset: float = 0.0
@export var enter: StringName = &"top"
#Elbow: the distance past the exit face where the line first turns; a bus: the gap between the bar and the targets.
#Below 0 the router picks the midpoint.
@export var bend: float = -1.0
#Elbow into a side face: the distance of the upright lane from that face. Below 0 the router picks the midpoint.
@export var lane: float = -1.0
@export var color: StringName = &"source"
#False keeps the line solid while the tree is closed.
@export var dims: bool = true


static func make(src: String, dst: String, how: StringName = &"elbow", leave: StringName = &"bottom",
		arrive: StringName = &"top") -> TreeEdgeDef:
	var e: TreeEdgeDef = TreeEdgeDef.new()
	e.from = src
	e.to = dst
	e.route = how
	e.exit = leave
	e.enter = arrive
	return e
