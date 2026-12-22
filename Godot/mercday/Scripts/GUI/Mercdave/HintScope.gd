class_name HintScope

#Static scope rules of the MercDave overlay. The scope is the top frame of GuiFrameStack, or an
#open opens_scope panel that frame owns, or the HUD when neither is open. A target belongs to the
#first GuiModal, top frame or scope panel found walking up from it, itself included.

const HUD_KEY: StringName = &"hud"
const MIN_SIDE: float = 4.0
const PROBE: Vector2 = Vector2(24, 18)
const MAX_CONTROLS: int = 300
const MIN_CONTROL: float = 6.0
const CONTENT_SHARE: float = 0.25

static var _defined: Dictionary[String, bool] = {}


#The scan of the topmost scope: {root, key, present, visible, controls}. present holds the ids of
#visible targets in scope, visible the on screen subset; controls maps an id to the control that
#carries its marker (the first on screen instance in tree order). HUD targets count only under hud.
static func collect(hud: Node) -> Dictionary:
	var targets: Array[HelpTarget] = []
	var panels: Array[Control] = []
	for node: Node in hud.get_tree().get_nodes_in_group(HelpTarget.GROUP):
		var link: HelpTarget = node as HelpTarget
		if link == null or link.control() == null:
			continue
		targets.append(link)
		if link.opens_scope:
			panels.append(link.control())
	var top: Control = GuiFrameStack.top()
	var root: Control = top
	for panel: Control in panels:
		if panel.is_visible_in_tree() and owner_of(panel.get_parent(), top, panels) == top \
				and (top != null or hud.is_ancestor_of(panel)):
			root = panel
			break
	var present: Array[StringName] = []
	var shown: Array[StringName] = []
	var controls: Dictionary = {}
	for link: HelpTarget in targets:
		if link.hint == null:
			continue
		var id: StringName = link.hint_id()
		if shown.has(id):
			continue
		var box: Control = link.control()
		if not box.is_visible_in_tree() or owner_of(box, top, panels) != root:
			continue
		if root == null and not hud.is_ancestor_of(box):
			continue
		if not present.has(id):
			present.append(id)
		if on_screen(box):
			shown.append(id)
			controls[id] = box
		elif not controls.has(id):
			controls[id] = box
	return {"root": root, "key": key_of(root), "present": present, "visible": shown, "controls": controls}


static func owner_of(node: Node, top: Control, panels: Array[Control]) -> Control:
	var walk: Node = node
	while walk != null:
		if walk is Control and (walk is GuiModal or walk == top or panels.has(walk as Control)):
			return walk as Control
		walk = walk.get_parent()
	return null


#The panel of the window or modal that holds target, else the rect of its MenuGrid, else Rect2() (bottom bar controls).
static func window_rect(target: Control) -> Rect2:
	if target == null or not target.is_inside_tree():
		return Rect2()
	var holder: Control = owner_of(target, GuiFrameStack.top(), [] as Array[Control])
	if holder != null:
		return CardPlacement.box_of(holder)
	var walk: Node = target
	while walk != null:
		if walk is MenuGrid:
			return (walk as Control).get_global_rect()
		walk = walk.get_parent()
	return Rect2()


#&"hud", else the scene of the frame (a SubWindow's open content) or of the scope panel.
static func key_of(root: Control) -> StringName:
	if root == null:
		return HUD_KEY
	var window: SubWindow = root as SubWindow
	if window != null and window.current() != null and window.current().scene_file_path != "":
		return StringName(window.current().scene_file_path)
	if root.scene_file_path != "":
		return StringName(root.scene_file_path)
	var source: Script = root.get_script() as Script
	return StringName(source.resource_path if source != null else String(root.name))


#True when the probe point near the top left of box lies in the viewport and inside every clipping
#ancestor up to the first top level one.
static func on_screen(box: Control) -> bool:
	var rect: Rect2 = box.get_global_rect()
	if rect.size.x < MIN_SIDE or rect.size.y < MIN_SIDE:
		return false
	var probe: Vector2 = rect.position + Vector2(minf(rect.size.x * 0.5, PROBE.x), minf(rect.size.y * 0.5, PROBE.y))
	if not box.get_viewport_rect().has_point(probe):
		return false
	var walk: Node = null if box.top_level else box.get_parent()
	while walk is Control:
		var clip: Control = walk
		if clip.clip_contents and not clip.get_global_rect().has_point(probe):
			return false
		if clip.top_level:
			break
		walk = clip.get_parent()
	return true


#Rects of the visible buttons and line edits under root, which the card avoids covering.
static func control_rects(root: Node, skip: Node) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var queue: Array[Node] = [root]
	while not queue.is_empty() and out.size() < MAX_CONTROLS:
		var node: Node = queue.pop_back()
		if node == skip or (node is CanvasItem and not (node as CanvasItem).visible):
			continue
		if node is BaseButton or node is LineEdit:
			var rect: Rect2 = (node as Control).get_global_rect()
			if rect.size.x >= MIN_CONTROL and rect.size.y >= MIN_CONTROL:
				out.append(rect)
		for child: Node in node.get_children():
			queue.append(child)
	return out


#Rects of what an event card keeps off under root, breadth first so the top rows stay inside MAX_CONTROLS: buttons and
#line edits, labels with text, textures and ranges. A rect over CONTENT_SHARE of the viewport is a backdrop and is left
#out; a rect is cut to its clip_contents ancestors and dropped when nothing of it shows; nothing under skip or inside
#a nested viewport is read.
static func content_rects(root: Node, skip: Array[Node]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if root == null or not root.is_inside_tree():
		return out
	var view: Rect2 = root.get_viewport().get_visible_rect()
	var most: float = view.get_area() * CONTENT_SHARE
	var queue: Array[Node] = [root]
	var clips: Array[Rect2] = [view]
	var at: int = 0
	while at < queue.size() and out.size() < MAX_CONTROLS:
		var node: Node = queue[at]
		var clip: Rect2 = clips[at]
		at += 1
		if skip.has(node) or (node is CanvasItem and not (node as CanvasItem).visible) or (node is Viewport and node != root):
			continue
		var box: Control = node as Control
		if box != null and box.top_level:
			clip = view
		if _is_content(node):
			var rect: Rect2 = _inked(box)
			var shown: Rect2 = rect.intersection(clip)
			if rect.size.x >= MIN_CONTROL and rect.size.y >= MIN_CONTROL and rect.get_area() <= most \
					and shown.size.x >= MIN_CONTROL and shown.size.y >= MIN_CONTROL:
				out.append(shown)
		if box != null and box.clip_contents:
			clip = clip.intersection(box.get_global_rect())
		for child: Node in node.get_children(node is ScrollContainer):
			queue.append(child)
			clips.append(clip)
	return out


#The global rect of box; a label that does not wrap keeps only the width its text takes, placed by its alignment.
static func _inked(box: Control) -> Rect2:
	var rect: Rect2 = box.get_global_rect()
	var label: Label = box as Label
	if label == null or label.autowrap_mode != TextServer.AUTOWRAP_OFF or box.size.x <= 0.0:
		return rect
	var settings: LabelSettings = label.label_settings
	var font: Font = settings.font if settings != null and settings.font != null else label.get_theme_font(&"font")
	var font_size: int = settings.font_size if settings != null else label.get_theme_font_size(&"font_size")
	var text: String = label.text.to_upper() if label.uppercase else label.text
	var inner: float = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var style: StyleBox = label.get_theme_stylebox(&"normal")
	if style != null:
		inner += style.get_minimum_size().x
	var wide: float = minf(rect.size.x, inner * rect.size.x / box.size.x)
	var spare: float = rect.size.x - wide
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		rect.position.x += spare * 0.5
	elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		rect.position.x += spare
	rect.size.x = wide
	return rect


static func _is_content(node: Node) -> bool:
	if node is BaseButton or node is LineEdit or node is Range:
		return true
	if node is Label:
		return (node as Label).text != ""
	if node is RichTextLabel:
		return (node as RichTextLabel).get_parsed_text() != ""
	if node is TextureRect:
		return (node as TextureRect).texture != null
	if not (node is Control):
		return false
	var source: Script = node.get_script() as Script
	return _defines(source, &"_can_drop_data") or (node.get_child_count() == 0 and _defines(source, &"_draw"))


#True when source or a script it extends defines method: a drop target (a team slot) is content with its frame, a leaf
#control that defines _draw paints content (stars, badges).
static func _defines(source: Script, method: StringName) -> bool:
	if source == null:
		return false
	if source.resource_path == "":
		return _lists(source, method)
	var key: String = "%s %s" % [source.resource_path, method]
	if not _defined.has(key):
		_defined[key] = _lists(source, method)
	return _defined[key]


static func _lists(source: Script, method: StringName) -> bool:
	return source.get_script_method_list().any(func(entry: Dictionary) -> bool: return entry["name"] == method)
