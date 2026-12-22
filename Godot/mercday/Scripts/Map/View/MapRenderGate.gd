@tool
class_name MapRenderGate extends Node
#Owns the map SubViewport update mode: once when dirty, always while a token is held and unlocked, else disabled.
#Follower viewports drawn into the map take the same mode on every write, so they draw exactly when the map does.

signal frame_rendered

@export var viewport_path: NodePath = NodePath("../Container/Viewport")

var _viewport: SubViewport = null
var _tokens: Dictionary = {}
var _dirty: bool = true
var _locked: bool = false
var _once_pending: bool = false
var _once_drawn: int = 0
var _once_frame: int = 0
var _undrawn: bool = false
var _expected: int = SubViewport.UPDATE_DISABLED
var _apply_queued: bool = false
var _followers: Array[SubViewport] = []


func _enter_tree() -> void:
	if _viewport != null:
		reapply.call_deferred()


func _ready() -> void:
	set_process(false)
	_viewport = get_node_or_null(viewport_path) as SubViewport
	if _viewport == null:
		push_warning("MapRenderGate: no SubViewport at " + String(viewport_path))
		return
	var container: Control = _viewport.get_parent() as Control
	if container != null:
		container.visibility_changed.connect(_on_container_visibility)
	reapply.call_deferred()


#The container resets the child update mode on enter-tree and visibility change; this puts ours back.
func _process(_delta: float) -> void:
	if _viewport == null:
		return
	var drawn: int = Engine.get_frames_drawn()
	if _once_pending and drawn > _once_drawn:
		_once_pending = false
		_undrawn = false
		frame_rendered.emit()
	elif _once_pending and Engine.get_process_frames() > _once_frame + 2:
		#No window can draw (headless or minimized): frames_drawn stalls, so finish now and keep ONCE armed.
		_once_pending = false
		_undrawn = true
		frame_rendered.emit()
	elif _undrawn and drawn > _once_drawn:
		_undrawn = false
	elif _expected == SubViewport.UPDATE_ALWAYS:
		frame_rendered.emit()
	_apply()


#Idle gates do not process, so a mark queues one deferred apply per frame however many marks arrive.
func mark_dirty() -> void:
	_dirty = true
	if _apply_queued:
		return
	_apply_queued = true
	_apply_marked.call_deferred()


func _apply_marked() -> void:
	_apply_queued = false
	_apply()


func is_dirty() -> bool:
	return _dirty


func acquire(token: StringName) -> void:
	if _tokens.has(token):
		return
	_tokens[token] = true
	_apply()


func release(token: StringName) -> void:
	if not _tokens.has(token):
		return
	_tokens.erase(token)
	if _tokens.is_empty():
		_dirty = true
	_apply()


func follow(vp: SubViewport) -> void:
	if _followers.has(vp):
		return
	_followers.append(vp)
	mark_dirty()


func unfollow(vp: SubViewport) -> void:
	_followers.erase(vp)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func is_held(token: StringName) -> bool:
	return _tokens.has(token)


#Acquires or releases token on gate when want differs from holding; returns want. A null gate only takes the flag.
static func hold(gate: MapRenderGate, token: StringName, holding: bool, want: bool) -> bool:
	if want != holding and gate != null:
		if want:
			gate.acquire(token)
		else:
			gate.release(token)
	return want


func set_locked(v: bool) -> void:
	if _locked == v:
		return
	_locked = v
	if not v:
		_dirty = true
	_apply()


func is_locked() -> bool:
	return _locked


func is_once_pending() -> bool:
	return _once_pending


func reapply() -> void:
	_dirty = true
	_apply()


func _on_container_visibility() -> void:
	reapply.call_deferred()


func _desired() -> int:
	return desired(_locked, not _tokens.is_empty(), _dirty, Engine.is_editor_hint())


#The editor ignores the lock and tokens; the lock ignores tokens. One frame per dirty mark bounds GPU work there.
static func desired(locked: bool, held: bool, dirty: bool, editor: bool) -> int:
	if editor or locked:
		return SubViewport.UPDATE_ONCE if dirty else SubViewport.UPDATE_DISABLED
	if held:
		return SubViewport.UPDATE_ALWAYS
	if dirty:
		return SubViewport.UPDATE_ONCE
	return SubViewport.UPDATE_DISABLED


#The scene stores the update mode as DISABLED; it is put back for the save and reapplied after.
func _notification(what: int) -> void:
	if _viewport == null:
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		reapply.call_deferred()


#Processing runs only while a token is held or a once frame is pending; idle costs no callback.
func _apply() -> void:
	if _viewport == null or not is_inside_tree():
		return
	_apply_mode()
	set_process(_once_pending or _expected == SubViewport.UPDATE_ALWAYS)


func _apply_mode() -> void:
	var want: int = _desired()
	if want == SubViewport.UPDATE_ONCE:
		_dirty = false
		#A mark while a ONCE is armed keeps the first arm's frame counts, so marks every frame still finish it.
		if not _once_pending:
			_once_drawn = Engine.get_frames_drawn()
			_once_frame = Engine.get_process_frames()
		_once_pending = true
		_undrawn = false
		_write_mode(SubViewport.UPDATE_ONCE)
		#UPDATE_ONCE falls back to UPDATE_DISABLED after its frame draws.
		_expected = SubViewport.UPDATE_DISABLED
		return
	_expected = want
	if (_once_pending or _undrawn) and want == SubViewport.UPDATE_DISABLED:
		#An armed ONCE has not drawn yet; it stands, under the lock too.
		return
	_undrawn = false
	_write_mode(want)


#UPDATE_ONCE is written every time, since the property keeps reading ONCE after its frame draws.
func _write_mode(mode: int) -> void:
	_write_one(_viewport, mode)
	for vp: SubViewport in _followers:
		_write_one(vp, mode)


static func _write_one(vp: SubViewport, mode: int) -> void:
	if mode == SubViewport.UPDATE_ONCE or vp.render_target_update_mode != mode:
		vp.render_target_update_mode = mode as SubViewport.UpdateMode
