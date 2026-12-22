@tool
class_name MapLayer extends Node3D
#Keeps the chunk meshes of one baked layer resident, loading on threads. The editor keeps every chunk resident as
#internal unsaved children; the game streams by view rect plus the view distance margin, except the structures layer,
#which keeps the whole map. Streamed chunks dither in after they load and out before they free (map_fade).
#One drain a frame adds finished chunks of every streaming layer, in-view chunks first, while add_budget_ms lasts.
#Chunks share material (map global samplers).

#Layers the runtime terrain patch changes: terrain meshes are swapped, foliage and ground instances filtered.
const PATCHED_LAYERS: Array[StringName] = [MapTerrainPatch.TERRAIN_LAYER, MapTerrainPatch.FOLIAGE_LAYER,
	MapTerrainPatch.GROUND_LAYER]

#Main thread ms a frame for streamed adds; INF adds every finished chunk in one frame.
static var add_budget_ms: float = MapConst.CHUNK_ADD_BUDGET_MS
static var _streamers: Array[MapLayer] = []
static var _drain_frame: int = -1
static var _drain_start: int = 0
static var _drain_adds: int = 0

@export var index_path: String = ""
@export var material: Material = null

#Chunks loaded past the view rect; chunks one further stay until they leave that ring. MapView sets it.
var load_margin: int = MapConst.VIEW_DIST_CHUNKS[MapConst.VIEW_DIST_DEFAULT]
var _index: MapChunkIndex = null
var _index_stamp: int = 0
var _gate: MapRenderGate = null
var _resident: Dictionary = {}
var _pending: Dictionary = {}
var _queued: Dictionary = {}  #headless streamed chunks, loaded inline by _process under the add budget
var _failed: Dictionary = {}
var _keep_rect: Rect2i = Rect2i()
var _view_rect: Rect2i = Rect2i()
var _view_margin: int = -1  #load_margin of the last applied view rect
var _first: bool = true
#True: the first view rect loads its in-view chunks blocking. False: they take the threaded path and land without a fade.
var block_first: bool = true
#In-view chunks of a threaded first view not yet added; they skip the fade.
var _snap: Dictionary = {}
var _snap_wanted: int = 0
#Resident chunk node -> map_fade while it dithers in.
var _fade_in: Dictionary = {}
#Chunk coord -> node dithering out; _fade_out holds its map_fade. A view that wants the chunk again takes it back.
var _leaving: Dictionary = {}
var _fade_out: Dictionary = {}
var _fade_token: StringName = &""
var _fade_held: bool = false


#A script reload resets _resident but keeps the old internal chunk children; those go so chunks never double.
func _enter_tree() -> void:
	_free_chunk_children(_resident.values() + _leaving.values())
	if _resident.is_empty():
		_first = true
	if Engine.is_editor_hint() and _index != null:
		if _resident.size() < _index.coords.size() or _stamp() != _index_stamp:
			load_all.call_deferred()


func _ready() -> void:
	set_process(false)
	_fade_token = StringName("stream_fade_%d" % get_instance_id())
	_load_index(ResourceLoader.CACHE_MODE_REUSE)
	if Engine.is_editor_hint():
		load_all.call_deferred()
		return
	if _index != null and PATCHED_LAYERS.has(_index.layer):
		MapTerrainPatch.changed_hooks.append(_on_patch)
		if _is_terrain():
			MapTerrainPatch.busy_hooks.append(_watch)
			MapTerrainPatch.bind()


func set_gate(g: MapRenderGate) -> void:
	_gate = g


#The structures layer (walls, towers, palisades) loads every chunk at any view distance and never fades.
func is_whole_map() -> bool:
	return _index != null and _index.layer == MapConst.STRUCT_LAYER


#Requests every chunk not resident, pending or failed; _process adds them as they finish.
func load_all() -> void:
	if _index == null or _stamp() != _index_stamp:
		_load_index(ResourceLoader.CACHE_MODE_REUSE)
	if _index == null:
		return
	_keep_rect = Rect2i(0, 0, MapConst.CHUNKS_X, MapConst.CHUNKS_Y)
	for i: int in _index.coords.size():
		_request(i, Vector2i(_index.coords[i]), _sync())
	_watch()


#Loads index entry i at c now, queues it for _process when headless, else loads it on a thread; skips a chunk that is
#resident, pending, queued or failed. A chunk still dithering out goes back to resident and dithers in from where it is.
func _request(i: int, c: Vector2i, now: bool) -> void:
	if _leaving.has(c):
		var node: Node3D = _leaving[c]
		_leaving.erase(c)
		_resident[c] = node
		_fade_in[node] = _fade_out[node]
		_fade_out.erase(node)
		return
	if _resident.has(c) or _pending.has(c) or _queued.has(c) or _failed.has(c):
		return
	var patched: ArrayMesh = MapTerrainPatch.mesh_for(c) if _is_terrain() else null
	if patched != null:
		var snapped: bool = _snap.erase(c)
		_add(c, patched, not (now or snapped))
		return
	var path: String = _index.paths[i]
	if now:
		_add(c, load(path), false)
	elif _sync():
		_queued[c] = path
	elif ResourceLoader.load_threaded_request(path, "") == OK:
		_pending[c] = path
	else:
		_fail(c, path)


func _free_chunk_children(keep: Array) -> void:
	for child: Node in get_children(true):
		if child.name.begins_with("chunk_") and not keep.has(child):
			remove_child(child)
			child.queue_free()


#Drops every chunk and rereads the index from disk; Bake Map calls it after a bake.
func reload() -> void:
	for c: Vector2i in _pending.keys():
		ResourceLoader.load_threaded_get(_pending[c])
	_free_chunk_children([])
	_resident.clear()
	_pending.clear()
	_queued.clear()
	_failed.clear()
	_snap.clear()
	_clear_fades()
	_first = true
	_watch()
	_load_index(ResourceLoader.CACHE_MODE_REPLACE)
	if Engine.is_editor_hint():
		load_all()


func _load_index(mode: ResourceLoader.CacheMode) -> void:
	_index = null
	if index_path.is_empty() or not ResourceLoader.exists(index_path):
		return
	_index = ResourceLoader.load(index_path, "", mode) as MapChunkIndex
	_index_stamp = _stamp()


#Editor only: the index file time, so a tab that missed a bake reloads; 0 in the game and for a missing file.
func _stamp() -> int:
	if not Engine.is_editor_hint() or not FileAccess.file_exists(index_path):
		return 0
	return FileAccess.get_modified_time(index_path)


#Threaded MultiMesh loads corrupt RIDs in the headless dummy renderer (crash at exit), so headless loads inline.
static func _sync() -> bool:
	return DisplayServer.get_name() == "headless"


func resident_count() -> int:
	return _resident.size()


#Chunks dithering out; they still draw until their fade reaches 0.
func leaving_count() -> int:
	return _leaving.size()


#map_fade of chunk c: 1 when resident and settled, the dither value while it fades in or out, 0 when absent.
func fade_of(c: Vector2i) -> float:
	if _resident.has(c):
		return float(_fade_in.get(_resident[c], 1.0))
	if _leaving.has(c):
		return float(_fade_out[_leaving[c]])
	return 0.0


func is_fading() -> bool:
	return not _fade_in.is_empty() or not _leaving.is_empty()


#r is the camera ground rect in image px. The first call loads the visible chunks blocking; a rect over the same
#chunks as the last call at the same load_margin changes nothing.
func set_view_rect(r: Rect2) -> void:
	if _index == null or Engine.is_editor_hint():
		return
	var view: Rect2i = MapSpace.chunk_span(r)
	if not view.has_area() and not is_whole_map():
		_view_rect = Rect2i()
		_keep_rect = Rect2i()
		_free_outside()
		return
	if view == _view_rect and load_margin == _view_margin and not _first:
		return
	_view_rect = view
	_view_margin = load_margin
	var all: Rect2i = Rect2i(0, 0, MapConst.CHUNKS_X, MapConst.CHUNKS_Y)
	var load_rect: Rect2i = all if is_whole_map() else view.grow(load_margin)
	_keep_rect = all if is_whole_map() else view.grow(load_margin + 1)
	_free_outside()
	var snap: bool = _first and not block_first
	for i: int in _index.coords.size():
		var c: Vector2i = Vector2i(_index.coords[i])
		if load_rect.has_point(c):
			var in_view: bool = view.has_point(c)
			if snap and in_view:
				_snap[c] = true
			_request(i, c, _first and block_first and in_view)
			if _snap.has(c) and not (_pending.has(c) or _queued.has(c)):
				_snap.erase(c)
	if snap:
		_snap_wanted = _snap.size()
	_first = false
	_watch()


#The editor adds every finished chunk of this layer; in the game the first streaming layer to run drains them all,
#then each layer steps its own fades.
func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		_drain(false)
		_watch()
		return
	if _is_terrain():
		MapTerrainPatch.poll()
	_drain_all()
	step_fade(delta)


#One drain a frame over every streaming layer: in-view chunks of all layers first, then the margin chunks.
static func _drain_all() -> void:
	var f: int = Engine.get_process_frames()
	if f == _drain_frame:
		return
	_drain_frame = f
	_drain_start = Time.get_ticks_usec()
	_drain_adds = 0
	var layers: Array[MapLayer] = []
	for v: Variant in _streamers:
		if is_instance_valid(v):
			layers.append(v as MapLayer)
	_streamers = layers.duplicate()
	var room: bool = true
	for layer: MapLayer in layers:
		room = room and layer._drain(true)
	for layer: MapLayer in layers:
		room = room and layer._drain(false)
	for layer: MapLayer in layers:
		layer._watch()


#Adds the finished chunks inside (in_view) or outside the view rect while the frame budget lasts; chunks that left
#the keep rect are dropped. False once the budget runs out.
func _drain(in_view: bool) -> bool:
	for c: Vector2i in _queued.keys():
		if _view_rect.has_point(c) != in_view:
			continue
		var keep: bool = _keep_rect.has_point(c)
		if keep and not _room():
			return false
		var path: String = _queued[c]
		_queued.erase(c)
		var fade: bool = not _snap.erase(c)
		if keep:
			_add(c, load(path), fade)
			_drain_adds += 1
	for c: Vector2i in _pending.keys():
		if _view_rect.has_point(c) != in_view:
			continue
		var path: String = _pending[c]
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var keep: bool = _keep_rect.has_point(c)
		if status == ResourceLoader.THREAD_LOAD_LOADED and keep and not _room():
			return false
		_pending.erase(c)
		var fade: bool = not _snap.erase(c)
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			if status == ResourceLoader.THREAD_LOAD_FAILED:
				ResourceLoader.load_threaded_get(path)
			_fail(c, path)
			continue
		var res: Resource = ResourceLoader.load_threaded_get(path)
		if keep:
			_add(c, res, fade)
			_drain_adds += 1
	return true


#Moves every fading chunk delta / STREAM_FADE_S toward its end; a chunk that reaches 0 on the way out is freed.
func step_fade(delta: float) -> void:
	var d: float = delta / MapConst.STREAM_FADE_S
	for node: Node3D in _fade_in.keys():
		var v: float = minf(1.0, float(_fade_in[node]) + d)
		_set_fade(node, v)
		if v >= 1.0:
			_fade_in.erase(node)
		else:
			_fade_in[node] = v
	for c: Vector2i in _leaving.keys():
		var node: Node3D = _leaving[c]
		var v: float = float(_fade_out[node]) - d
		if v <= 0.0:
			_leaving.erase(c)
			_fade_out.erase(node)
			node.queue_free()
		else:
			_fade_out[node] = v
			_set_fade(node, v)
	_watch()


#The first add of a frame always fits; later ones fit while the frame's add time is under add_budget_ms.
static func _room() -> bool:
	if Engine.is_editor_hint() or _drain_adds == 0:
		return true
	return float(Time.get_ticks_usec() - _drain_start) < add_budget_ms * 1000.0


#Processes while chunks wait or fade and joins the shared drain only while chunks wait; holds the gate token only
#while chunks fade.
func _watch() -> void:
	var waiting: bool = streaming()
	set_process(waiting or is_fading() or (_is_terrain() and MapTerrainPatch.busy()))
	if waiting and not _streamers.has(self):
		_streamers.append(self)
	elif not waiting:
		_streamers.erase(self)
	_fade_held = MapRenderGate.hold(_gate, _fade_token, _fade_held, is_fading())


func streaming() -> bool:
	return not (_pending.is_empty() and _queued.is_empty())


#Chunks inside the view rect still loading or waiting for an add.
func waiting_in_view() -> int:
	var n: int = 0
	for c: Vector2i in _queued.keys():
		n += 1 if _view_rect.has_point(c) else 0
	for c: Vector2i in _pending.keys():
		n += 1 if _view_rect.has_point(c) else 0
	return n


#In-view chunks of a threaded first view (block_first off) not yet added; 0 once the first view is whole.
func first_view_left() -> int:
	return _snap.size()


#Share of the threaded first view's in-view chunks that are resident, 0 to 1.
func first_view_progress() -> float:
	return 1.0 if _snap_wanted == 0 else 1.0 - float(_snap.size()) / float(_snap_wanted)


#Adds the in-view chunks of a threaded first view that are still waiting, blocking, with no fade.
func finish_first_view() -> void:
	for c: Vector2i in _snap.keys():
		var path: String = ""
		var res: Resource = null
		if _queued.has(c):
			path = _queued[c]
			_queued.erase(c)
			res = load(path)
		elif _pending.has(c):
			path = _pending[c]
			_pending.erase(c)
			res = ResourceLoader.load_threaded_get(path)
		else:
			continue
		if res == null:
			_fail(c, path)
		else:
			_add(c, res, false)
	_snap.clear()
	_watch()


#Drains in-flight loads so the loader releases their tasks when the layer leaves the tree.
func _exit_tree() -> void:
	MapTerrainPatch.changed_hooks.erase(_on_patch)
	MapTerrainPatch.busy_hooks.erase(_watch)
	for c: Vector2i in _pending.keys():
		ResourceLoader.load_threaded_get(_pending[c])
	_pending.clear()
	_queued.clear()
	_snap.clear()
	_clear_fades()
	_watch()


#Leaving chunks free now and fading ones show in full.
func _clear_fades() -> void:
	for node: Variant in _fade_in.keys():
		if is_instance_valid(node):
			_set_fade(node as Node3D, 1.0)
	for node: Variant in _leaving.values():
		if is_instance_valid(node):
			(node as Node).queue_free()
	_fade_in.clear()
	_leaving.clear()
	_fade_out.clear()
	_fade_held = MapRenderGate.hold(_gate, _fade_token, _fade_held, false)


#A failed chunk warns once and is never requested again for the life of the layer.
func _fail(c: Vector2i, path: String) -> void:
	_failed[c] = true
	push_warning("MapLayer: failed to load " + path)


#A Mesh chunk is one MeshInstance3D; a MapInstanceChunk is a Node3D with one MultiMeshInstance3D per part.
#fade starts a streamed chunk at map_fade 0; the editor and the structures layer never fade.
func _add(c: Vector2i, res: Resource, fade: bool = false) -> void:
	if res == null:
		return
	var node: Node3D = null
	if res is Mesh:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _patched_props(res as Mesh, c)
		_setup(mi)
		node = mi
	elif res is MapInstanceChunk:
		node = _chunk_node(res as MapInstanceChunk, c)
	else:
		_fail(c, res.resource_path)
		return
	node.name = "chunk_%02d_%02d" % [c.x, c.y]
	if Engine.is_editor_hint():
		add_child(node, false, Node.INTERNAL_MODE_BACK)
	else:
		add_child(node)
	_resident[c] = node
	if fade and not Engine.is_editor_hint() and not is_whole_map():
		_fade_in[node] = 0.0
		_set_fade(node, 0.0)
	if _gate != null:
		_gate.mark_dirty()


#A merged prop mesh under the runtime terrain patch drops the props it hides.
func _patched_props(mesh: Mesh, c: Vector2i) -> Mesh:
	var layer: StringName = _index.layer if _index != null else &""
	if mesh is ArrayMesh and not Engine.is_editor_hint() and MapTerrainPatch.filters(layer, c):
		return MapTerrainPatch.filter_mesh(layer, mesh as ArrayMesh, c)
	return mesh


#Parts under the runtime terrain patch drop the instances it hides.
func _chunk_node(chunk: MapInstanceChunk, c: Vector2i) -> Node3D:
	var root: Node3D = Node3D.new()
	var layer: StringName = _index.layer if _index != null else &""
	var filtered: bool = not Engine.is_editor_hint() and MapTerrainPatch.filters(layer, c)
	for i: int in chunk.parts.size():
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = chunk.models[i].replace("/", "_")
		mmi.multimesh = MapTerrainPatch.filter_multimesh(layer, chunk.parts[i]) if filtered else chunk.parts[i]
		_setup(mmi)
		root.add_child(mmi)
	return root


#The cull box is the baked AABB grown down by the far drop, up by CULL_RISE and sideways by the larger lean of
#its top or bottom about CURVE_REF_Y.
func _setup(gi: GeometryInstance3D) -> void:
	gi.material_override = material
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var a: AABB = gi.get_aabb()
	var lean: float = maxf(maxf(a.end.y + MapConst.CULL_RISE - MapConst.CURVE_REF_Y, MapConst.CURVE_REF_Y - a.position.y), 0.0)
	var drop: float = MapConst.CURVE_CULL_MARGIN
	gi.custom_aabb = AABB(a.position - Vector3(lean, drop, lean),
		a.size + Vector3(2.0 * lean, drop + MapConst.CULL_RISE, 2.0 * lean))


#Writes map_fade on the chunk's MeshInstance3D or on each MultiMeshInstance3D under its root.
static func _set_fade(node: Node3D, v: float) -> void:
	var gi: GeometryInstance3D = node as GeometryInstance3D
	if gi != null:
		gi.set_instance_shader_parameter(&"map_fade", v)
		return
	for child: Node in node.get_children():
		var part: GeometryInstance3D = child as GeometryInstance3D
		if part != null:
			part.set_instance_shader_parameter(&"map_fade", v)


#Chunks outside the keep rect dither out first when streamed; the editor and the structures layer free at once.
func _free_outside() -> void:
	for c: Vector2i in _resident.keys():
		if _keep_rect.has_point(c):
			continue
		var node: Node3D = _resident[c]
		_resident.erase(c)
		if Engine.is_editor_hint() or is_whole_map():
			_fade_in.erase(node)
			node.queue_free()
			continue
		_fade_out[node] = float(_fade_in.get(node, 1.0))
		_fade_in.erase(node)
		_leaving[c] = node


func _is_terrain() -> bool:
	return _index != null and _index.layer == MapTerrainPatch.TERRAIN_LAYER


#Rebuilds the resident chunks the terrain patch changed from the patch mesh or the baked chunk, in place.
func _on_patch(chunks: Array[Vector2i]) -> void:
	if _index == null:
		return
	for c: Vector2i in chunks:
		if not _resident.has(c):
			continue
		var old: Node3D = _resident[c]
		_resident.erase(c)
		_fade_in.erase(old)
		remove_child(old)
		old.queue_free()
		var res: Resource = MapTerrainPatch.mesh_for(c) if _is_terrain() else null
		if res == null:
			var i: int = _index.find(c)
			res = load(_index.paths[i]) if i >= 0 else null
		_add(c, res, false)
