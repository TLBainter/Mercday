class_name MapAudioBuses extends RefCounted
#Map sound category buses. Vehicle, Point of Interest, Land, Water, Weather and Voice send to Ambience; Background and
#Sting send to Music. Each ambience class belongs to one category; the Vehicle, Point of Interest, Land, Water and
#Weather buses hold a low-pass filter as effect 0. The filter stays enabled while its bus plays and is bypassed once the
#cutoff sits at OPEN_HZ on a silent bus.

const VEHICLE: StringName = &"Vehicle"
const POI: StringName = &"Point of Interest"
const LAND: StringName = &"Land"
const WATER: StringName = &"Water"
const WEATHER: StringName = &"Weather"
const VOICE: StringName = &"Voice"
const BACKGROUND: StringName = &"Background"
const STING: StringName = &"Sting"
const AMBIENCE_CATEGORIES: Array[StringName] = [VEHICLE, POI, LAND, WATER, WEATHER, VOICE]
const MUSIC_CATEGORIES: Array[StringName] = [BACKGROUND, STING]
const FILTERED: Array[StringName] = [VEHICLE, POI, LAND, WATER, WEATHER]
const OPEN_HZ: float = 20000.0
const CLASS_CATEGORY: Dictionary = {
	"sea": WATER, "coast": WATER, "river": WATER, "river_forest": WATER, "river_mountain": WATER,
	"river_mouth": WATER, "lake": WATER, "lakeside": WATER,
	"forest": LAND, "snow": LAND, "mountain": LAND, "prairie": LAND, "marsh": LAND, "cave": LAND, "desert": LAND,
	"default": LAND,
	"city": POI, "temple": POI, "station": POI,
}


#Category bus of an ambience class; Land for a class the map does not name.
static func category_of(cls: String) -> StringName:
	return CLASS_CATEGORY.get(cls, LAND)


#Ambience category named by a sheet cell, any case; &"" for a blank cell and &"?" for an unknown name.
static func category_named(text: String) -> StringName:
	var key: String = text.strip_edges().to_lower()
	if key.is_empty():
		return &""
	for c: StringName in AMBIENCE_CATEGORIES:
		if String(c).to_lower() == key:
			return c
	return &"?"


#Low-pass cutoff of a filtered bus; OPEN_HZ when the bus or its filter is missing or bypassed.
static func cutoff(bus: StringName) -> float:
	var f: AudioEffectLowPassFilter = _filter(bus)
	if f == null or not AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index(bus), 0):
		return OPEN_HZ
	return f.cutoff_hz


#Whether the low-pass of bus is enabled; false for a bus without one.
static func filter_on(bus: StringName) -> bool:
	return _filter(bus) != null and AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index(bus), 0)


#Sets the bus low-pass cutoff. At or over OPEN_HZ the filter is bypassed unless playing holds it enabled, so a bus
#that plays never switches its filter in or out.
static func set_cutoff(bus: StringName, hz: float, playing: bool = false) -> void:
	var f: AudioEffectLowPassFilter = _filter(bus)
	if f == null:
		return
	var open: bool = hz >= OPEN_HZ - 1.0
	f.cutoff_hz = OPEN_HZ if open else maxf(hz, 20.0)
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(bus), 0, playing or not open)


static func _filter(bus: StringName) -> AudioEffectLowPassFilter:
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0 or AudioServer.get_bus_effect_count(index) < 1:
		return null
	return AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter


#Cutoff a step of dt seconds moves from toward to, at most octaves_per_sec octaves a second.
static func step_cutoff(from: float, to: float, dt: float, octaves_per_sec: float) -> float:
	var a: float = log(maxf(from, 20.0)) / log(2.0)
	var b: float = log(maxf(to, 20.0)) / log(2.0)
	return pow(2.0, move_toward(a, b, octaves_per_sec * dt))
