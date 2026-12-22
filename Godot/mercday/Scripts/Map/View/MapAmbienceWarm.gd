class_name MapAmbienceWarm extends RefCounted
#Loop streams of the map ambience: every file is requested on a loader thread once and held, loaded, for the life of
#the map. A file already in the resource cache is taken from it at once.

#Paths whose threaded load runs, paths that failed, and loaded streams by path.
var _requested: Dictionary = {}
var _failed: Dictionary = {}
var _streams: Dictionary = {}


#Requests every path that exists on a loader thread.
func request(paths: PackedStringArray) -> void:
	for path: String in paths:
		if ResourceLoader.exists(path):
			stream_of(path)


#Collects the loads that finished since the last call.
func poll() -> void:
	for path: String in _requested.keys():
		stream_of(path)


#The stream at path once loaded; null while a threaded load runs, and null with path failed when it fails.
func stream_of(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path]
	if _requested.has(path):
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return null
		_requested.erase(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_streams[path] = ResourceLoader.load_threaded_get(path) as AudioStream
			return _streams[path]
		_failed[path] = true
		return null
	if ResourceLoader.has_cached(path):
		_streams[path] = load(path) as AudioStream
		return _streams[path]
	if _failed.has(path):
		return null
	if ResourceLoader.load_threaded_request(path) != OK:
		_failed[path] = true
		return null
	_requested[path] = true
	return null


func failed(path: String) -> bool:
	return _failed.has(path)


#Paths whose threaded load still runs.
func pending() -> int:
	return _requested.size()


func loaded() -> int:
	return _streams.size()
