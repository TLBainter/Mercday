class_name MapZoomVolume extends RefCounted
#One map-wide volume by camera zoom, set on the map sound buses (BUSES) so every lane, layer and sting under them takes
#it once: Zoom Floor (MapAmbienceTuning) fully zoomed out (MapCityVolume.zoom_t 0) to 1 fully zoomed in, on a
#smoothstep curve between. A bus under the Ambience bus (MapAudioBuses.AMBIENCE_CATEGORIES) sits Ambience Trim Db
#below that gain at every zoom.

const BUSES: Array[StringName] = [
	MapAudioBuses.VEHICLE,
	MapAudioBuses.POI,
	MapAudioBuses.LAND,
	MapAudioBuses.WATER,
	MapAudioBuses.WEATHER,
	MapAudioBuses.VOICE,
	MapAudioBuses.STING,
]

#The g of the last apply; GameSettings re-applies it when a player volume of one of BUSES changes.
static var last_gain: float = 1.0


#Linear gain at zoom_t 0..1.
static func gain(zoom_t: float) -> float:
	return lerpf(MapAmbienceTuning.shared().zoom_floor, 1.0, smoothstep(0.0, 1.0, clampf(zoom_t, 0.0, 1.0)))


#Sets every map sound bus to linear gain g times its player volume (GameSettings.bus_gain) plus its trim_db; a missing
#bus is skipped.
static func apply(g: float) -> void:
	last_gain = g
	var db: float = linear_to_db(maxf(g, 0.0001))
	for bus: StringName in BUSES:
		var index: int = AudioServer.get_bus_index(bus)
		if index >= 0:
			var leaf_db: float = linear_to_db(maxf(GameSettings.bus_gain(bus), 0.0001))
			AudioServer.set_bus_volume_db(index, db + leaf_db + trim_db(bus))


#Fixed dB offset of bus under its zoom gain: Ambience Trim Db under the Ambience bus, else 0.
static func trim_db(bus: StringName) -> float:
	return MapAmbienceTuning.shared().ambience_trim_db if MapAudioBuses.AMBIENCE_CATEGORIES.has(bus) else 0.0


#Linear gain on bus; 1 for a missing bus.
static func applied(bus: StringName) -> float:
	var index: int = AudioServer.get_bus_index(bus)
	return db_to_linear(AudioServer.get_bus_volume_db(index)) if index >= 0 else 1.0
