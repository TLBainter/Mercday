class_name MapAmbienceTuning extends RefCounted
#Ambience emitter, mix and sting values from TSVs/MapAmbienceTuning.tsv (Key, Value).
#Listener: the camera target moved Mouse Weight of the way to the ground under the cursor. Every Score Sec the emitters
#within Range Views view widths of it score gain times (1 - distance / range) to the Falloff Power, and the Top Files
#loudest distinct files play on pooled positional players, each placed at its nearest emitter.
#Glides: a player moves toward its goal at Glide Span Db over the glide time: Glide Slow Sec on a still camera, Glide Pan
#Sec at Still Pan view widths a second and for Glide Hold Sec after the camera stops, Glide Fast Sec at Fast Pan and over
#and for Jump Fast Sec after a jump of Jump Views view widths or more. Above MapFadeCurve.KNEE_LIN no frame moves a
#player more than Max Step Db. A
#file that leaves the top keeps its player for Linger Sec once silent, so a return resumes it with no restart. A looped
#file listed in MapLoopSeams crosses into a fresh copy of itself over Wrap Fade Sec at its wrap point.
#Underlay: the neutral Land loop at the listener always plays at Neutral Gain. Pace Still to Pace Fast over the pan ramp
#from Still Pan to Fast Pan is the fade pace the weather sound reads.
#Masks: the heard weather level ducks Land and Point of Interest toward Weather Mask Gain and their low-pass toward
#Weather Mask Hz; a sting at full volume ducks every player to Sting Duck Gain; a covering GUI frame keeps Cover Primary
#Gain on the loudest bus and Cover Gain on the rest, every low-pass moving toward Cover Hz at Cutoff Octaves Per Sec. A
#hidden map fades every player over Hide Fade Sec.
#Stings: a map sting plays at Sting Gain Db, fading in over Sting Fade In Sec and out over Sting Fade Out Sec; the first
#waits Sting First Min Sec to Sting First Max Sec, each next Sting Next Min Sec to Sting Next Max Sec, and each holds
#Sting Hold Min Sec to Sting Hold Max Sec. Sting Step Sec, Sting Played Scale and Sting End Gap Sec pace its checks.
#City: MapCityVolume reads City Quiet Zoom, City Curve Power, City Centre Views, City Mouse Views, City Centre Weight,
#City Floor, City Near Power, City Full Buildings and City Size Floor; MapZoomVolume reads Zoom Floor. Raw Window Sec
#eases the pan speed.
#Classing: Freeze C, Snow Band C, Near Ring Px, Far Ring Px, Coast Cells, Mountain Level, Volcano Px, Inside Walls, Coast
#Ring Min and Settle Margin Px (MapAmbienceClassifier). A player under Audible Lin counts as silent.
#Balance (MapAmbienceEmitters.balance_gain): coast and sea emitters fall off at Water Falloff Power; Candidate Files
#bounds the files kept while scoring; Share Power, Share Floor Db, Duck Db, Dominance Min, Dominance Full, Water Bed Db,
#Water Own Share and Water Own Span set each class gain from its view share; the heard total stays under Ceiling Db.
#Files picked in the last score rank Keep Db higher for the next pick. A Point of Interest place reaches Poi Reach Sides
#times the longest side of its area, no less than Poi Reach Min Px and no more than Range Views.
#Night: the ambience night share ramps over Night Ramp Min and completes Night Lead Min before sunset and sunrise, the
#middles of the MapConst dusk and dawn ramps.
#Trim: MapZoomVolume sets every bus under the Ambience bus Ambience Trim Db below its zoom gain.
#Pause: while the campaign clock is paused each voice fades toward Pause Gain, or Pause Creature Gain on a Creature
#row, and back to 1 on resume, closing most of the dB gap in Pause Fade Sec of real time (MapAmbiencePause).

const TSV_PATH: String = "res://TSVs/MapAmbienceTuning.tsv"
const DEFAULTS: Dictionary = {
	"Still Pan": 0.05, "Fast Pan": 1.0, "Neutral Gain": 0.9, "Weather Mask Gain": 0.25, "Weather Mask Hz": 1800.0,
	"Cover Primary Gain": 0.35, "Cover Gain": 0.15, "Cover Hz": 2500.0, "Sting Duck Gain": 0.8, "Pace Still": 0.5,
	"Pace Fast": 2.5, "Linger Sec": 8.0, "Hide Fade Sec": 2.5, "Cutoff Octaves Per Sec": 1.5, "Sting Gain Db": -9.0,
	"Sting Fade In Sec": 10.0, "Sting Fade Out Sec": 15.0, "Sting First Min Sec": 120.0, "Sting First Max Sec": 240.0,
	"Sting Next Min Sec": 120.0, "Sting Next Max Sec": 300.0, "Sting Hold Min Sec": 10.0, "Sting Hold Max Sec": 15.0,
	"Sting Step Sec": 0.5, "Sting Played Scale": 0.25, "Sting End Gap Sec": 1.0, "Raw Window Sec": 0.25,
	"Zoom Floor": 0.5, "City Quiet Zoom": 0.5, "City Curve Power": 2.0, "City Centre Views": 0.35,
	"City Mouse Views": 0.15, "City Centre Weight": 0.5, "City Floor": 0.15, "City Near Power": 2.0,
	"City Full Buildings": 150.0, "City Size Floor": 0.5, "Freeze C": 0.0, "Snow Band C": 1.0, "Near Ring Px": 10.0,
	"Far Ring Px": 32.0, "Coast Cells": 6.0, "Mountain Level": 12.0, "Audible Lin": 0.005, "Volcano Px": 40.0,
	"Inside Walls": 0.5, "Coast Ring Min": 3.0, "Settle Margin Px": 12.0, "Jump Views": 0.5, "Mouse Weight": 0.07,
	"Top Files": 7.0, "Range Views": 1.0, "Falloff Power": 1.0, "Glide Slow Sec": 4.0, "Glide Pan Sec": 0.4,
	"Glide Hold Sec": 2.0,
	"Glide Fast Sec": 0.4, "Glide Span Db": 30.0, "Max Step Db": 1.5, "Score Sec": 0.125, "Wrap Fade Sec": 4.0,
	"Jump Fast Sec": 0.9, "Water Falloff Power": 3.0, "Candidate Files": 14.0, "Share Power": 0.5,
	"Share Floor Db": -18.0, "Duck Db": 6.0, "Dominance Min": 0.25, "Dominance Full": 0.6, "Water Bed Db": -6.0,
	"Water Own Share": 0.5, "Water Own Span": 0.2, "Ceiling Db": 6.0, "Keep Db": 3.0, "Night Ramp Min": 90.0,
	"Night Lead Min": 0.0, "Ambience Trim Db": -6.0, "Pause Gain": 0.5, "Pause Creature Gain": 0.25,
	"Pause Fade Sec": 0.8, "Poi Reach Sides": 3.0, "Poi Reach Min Px": 192.0,
}
const CLAMPS: Dictionary = {
	"Still Pan": Vector2(0.0, 1.0), "Fast Pan": Vector2(0.1, 10.0), "Neutral Gain": Vector2(0.0, 1.0),
	"Weather Mask Gain": Vector2(0.0, 1.0), "Weather Mask Hz": Vector2(200.0, 20000.0),
	"Cover Primary Gain": Vector2(0.0, 1.0), "Cover Gain": Vector2(0.0, 1.0), "Cover Hz": Vector2(200.0, 20000.0),
	"Sting Duck Gain": Vector2(0.0, 1.0), "Pace Still": Vector2(0.1, 5.0), "Pace Fast": Vector2(0.1, 10.0),
	"Linger Sec": Vector2(0.0, 60.0), "Hide Fade Sec": Vector2(0.1, 10.0), "Cutoff Octaves Per Sec": Vector2(0.1, 20.0),
	"Sting Gain Db": Vector2(-60.0, 12.0), "Sting Fade In Sec": Vector2(0.1, 60.0),
	"Sting Fade Out Sec": Vector2(0.1, 60.0), "Sting First Min Sec": Vector2(1.0, 3600.0),
	"Sting First Max Sec": Vector2(1.0, 3600.0), "Sting Next Min Sec": Vector2(1.0, 3600.0),
	"Sting Next Max Sec": Vector2(1.0, 3600.0), "Sting Hold Min Sec": Vector2(0.0, 120.0),
	"Sting Hold Max Sec": Vector2(0.0, 120.0), "Sting Step Sec": Vector2(0.25, 0.5),
	"Sting Played Scale": Vector2(0.0, 1.0), "Sting End Gap Sec": Vector2(0.0, 10.0),
	"Raw Window Sec": Vector2(0.05, 2.0), "Zoom Floor": Vector2(0.0, 1.0), "City Quiet Zoom": Vector2(0.0, 0.95),
	"City Curve Power": Vector2(0.25, 8.0), "City Centre Views": Vector2(0.01, 4.0), "City Mouse Views": Vector2(0.01, 4.0),
	"City Centre Weight": Vector2(0.0, 1.0), "City Floor": Vector2(0.0, 1.0), "City Near Power": Vector2(0.25, 8.0),
	"City Full Buildings": Vector2(1.0, 10000.0), "City Size Floor": Vector2(0.0, 1.0),
	"Freeze C": Vector2(-50.0, 50.0), "Snow Band C": Vector2(0.0, 20.0), "Near Ring Px": Vector2(1.0, 64.0),
	"Far Ring Px": Vector2(1.0, 256.0), "Coast Cells": Vector2(0.0, 254.0), "Mountain Level": Vector2(1.0, 63.0),
	"Audible Lin": Vector2(0.0, 0.1), "Volcano Px": Vector2(0.0, 512.0), "Inside Walls": Vector2(0.01, 1.0),
	"Coast Ring Min": Vector2(1.0, 8.0), "Settle Margin Px": Vector2(0.0, 128.0), "Jump Views": Vector2(0.05, 5.0),
	"Mouse Weight": Vector2(0.0, 1.0), "Top Files": Vector2(1.0, 12.0), "Range Views": Vector2(0.1, 4.0),
	"Falloff Power": Vector2(0.25, 4.0), "Glide Slow Sec": Vector2(0.1, 20.0),
	"Glide Pan Sec": Vector2(0.05, 20.0), "Glide Hold Sec": Vector2(0.0, 10.0), "Glide Fast Sec": Vector2(0.05, 10.0),
	"Glide Span Db": Vector2(6.0, 80.0), "Max Step Db": Vector2(0.1, 12.0), "Score Sec": Vector2(0.05, 0.5),
	"Wrap Fade Sec": Vector2(0.25, 10.0), "Jump Fast Sec": Vector2(0.0, 5.0),
	"Water Falloff Power": Vector2(0.25, 8.0), "Candidate Files": Vector2(1.0, 32.0), "Share Power": Vector2(0.0, 2.0),
	"Share Floor Db": Vector2(-60.0, 0.0), "Duck Db": Vector2(0.0, 30.0), "Dominance Min": Vector2(0.0, 0.99),
	"Dominance Full": Vector2(0.01, 1.0), "Water Bed Db": Vector2(-60.0, 0.0), "Water Own Share": Vector2(0.0, 1.0),
	"Water Own Span": Vector2(0.01, 1.0), "Ceiling Db": Vector2(-30.0, 12.0), "Keep Db": Vector2(0.0, 12.0),
	"Night Ramp Min": Vector2(1.0, 360.0), "Night Lead Min": Vector2(0.0, 240.0),
	"Ambience Trim Db": Vector2(-40.0, 12.0), "Pause Gain": Vector2(0.01, 1.0),
	"Pause Creature Gain": Vector2(0.01, 1.0), "Pause Fade Sec": Vector2(0.05, 10.0),
	"Poi Reach Sides": Vector2(0.5, 64.0), "Poi Reach Min Px": Vector2(0.0, 8192.0),
}

static var _shared: MapAmbienceTuning = null

var params: Dictionary = DEFAULTS.duplicate()
var errors: PackedStringArray = PackedStringArray()
var still_pan: float = 0.05
var fast_pan: float = 1.0
var neutral_gain: float = 0.9
var weather_mask_gain: float = 0.25
var weather_mask_hz: float = 1800.0
var cover_primary_gain: float = 0.35
var cover_gain: float = 0.15
var cover_hz: float = 2500.0
var sting_duck_gain: float = 0.8
var pace_still: float = 0.5
var pace_fast: float = 2.5
var linger_sec: float = 8.0
var hide_fade_sec: float = 2.5
var cutoff_octaves_per_sec: float = 1.5
var sting_gain_db: float = -9.0
var sting_fade_in_sec: float = 10.0
var sting_fade_out_sec: float = 15.0
var sting_first_min_sec: float = 120.0
var sting_first_max_sec: float = 240.0
var sting_next_min_sec: float = 120.0
var sting_next_max_sec: float = 300.0
var sting_hold_min_sec: float = 10.0
var sting_hold_max_sec: float = 15.0
var sting_step_sec: float = 0.5
var sting_played_scale: float = 0.25
var sting_end_gap_sec: float = 1.0
var raw_window_sec: float = 0.25
var zoom_floor: float = 0.5
var city_quiet_zoom: float = 0.5
var city_curve_power: float = 2.0
var city_centre_views: float = 0.35
var city_mouse_views: float = 0.15
var city_centre_weight: float = 0.5
var city_floor: float = 0.15
var city_near_power: float = 2.0
var city_full_buildings: float = 150.0
var city_size_floor: float = 0.5
var freeze_c: float = 0.0
var snow_band_c: float = 1.0
var near_ring_px: float = 10.0
var far_ring_px: float = 32.0
var coast_cells: int = 6
var mountain_level: int = 12
var audible_lin: float = 0.005
var volcano_px: float = 40.0
var inside_walls: float = 0.5
var coast_ring_min: int = 3
var settle_margin_px: float = 12.0
var jump_views: float = 0.5
var mouse_weight: float = 0.07
var top_files: int = 7
var range_views: float = 1.0
var falloff_power: float = 1.0
var glide_slow_sec: float = 4.0
var glide_pan_sec: float = 0.4
var glide_hold_sec: float = 2.0
var glide_fast_sec: float = 0.4
var glide_span_db: float = 30.0
var max_step_db: float = 1.5
var score_sec: float = 0.125
var wrap_fade_sec: float = 4.0
var jump_fast_sec: float = 0.9
var water_falloff_power: float = 3.0
var candidate_files: int = 14
var share_power: float = 0.5
var share_floor_db: float = -18.0
var duck_db: float = 6.0
var dominance_min: float = 0.25
var dominance_full: float = 0.6
var water_bed_db: float = -6.0
var water_own_share: float = 0.5
var water_own_span: float = 0.2
var ceiling_db: float = 6.0
var keep_db: float = 3.0
var night_ramp_min: float = 90.0
var night_lead_min: float = 0.0
var ambience_trim_db: float = -6.0
var pause_gain: float = 0.5
var pause_creature_gain: float = 0.25
var pause_fade_sec: float = 0.8
var poi_reach_sides: float = 3.0
var poi_reach_min_px: float = 192.0


static func shared() -> MapAmbienceTuning:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(TSV_PATH))
	return _shared


static func from_rows(rows: Array[Dictionary]) -> MapAmbienceTuning:
	var t: MapAmbienceTuning = MapAmbienceTuning.new()
	for d: Dictionary in rows:
		var key: String = str(d.get("Key", "")).strip_edges()
		if key.is_empty():
			continue
		if not DEFAULTS.has(key):
			t.errors.append("MapAmbienceTuning: unknown key " + key)
			continue
		var raw: String = str(d.get("Value", "")).strip_edges()
		if not raw.is_valid_float():
			t.errors.append("MapAmbienceTuning: %s needs a number" % key)
			continue
		var lim: Vector2 = CLAMPS[key]
		t.params[key] = clampf(raw.to_float(), lim.x, lim.y)
	t._apply()
	return t


func _apply() -> void:
	still_pan = params["Still Pan"]
	fast_pan = maxf(float(params["Fast Pan"]), still_pan + 0.01)
	neutral_gain = params["Neutral Gain"]
	weather_mask_gain = params["Weather Mask Gain"]
	weather_mask_hz = params["Weather Mask Hz"]
	cover_primary_gain = params["Cover Primary Gain"]
	cover_gain = params["Cover Gain"]
	cover_hz = params["Cover Hz"]
	sting_duck_gain = params["Sting Duck Gain"]
	pace_still = params["Pace Still"]
	pace_fast = params["Pace Fast"]
	linger_sec = params["Linger Sec"]
	hide_fade_sec = params["Hide Fade Sec"]
	cutoff_octaves_per_sec = params["Cutoff Octaves Per Sec"]
	sting_gain_db = params["Sting Gain Db"]
	sting_fade_in_sec = params["Sting Fade In Sec"]
	sting_fade_out_sec = params["Sting Fade Out Sec"]
	sting_first_min_sec = params["Sting First Min Sec"]
	sting_first_max_sec = maxf(float(params["Sting First Max Sec"]), sting_first_min_sec)
	sting_next_min_sec = params["Sting Next Min Sec"]
	sting_next_max_sec = maxf(float(params["Sting Next Max Sec"]), sting_next_min_sec)
	sting_hold_min_sec = params["Sting Hold Min Sec"]
	sting_hold_max_sec = maxf(float(params["Sting Hold Max Sec"]), sting_hold_min_sec)
	sting_step_sec = params["Sting Step Sec"]
	sting_played_scale = params["Sting Played Scale"]
	sting_end_gap_sec = params["Sting End Gap Sec"]
	raw_window_sec = params["Raw Window Sec"]
	zoom_floor = params["Zoom Floor"]
	city_quiet_zoom = params["City Quiet Zoom"]
	city_curve_power = params["City Curve Power"]
	city_centre_views = params["City Centre Views"]
	city_mouse_views = params["City Mouse Views"]
	city_centre_weight = params["City Centre Weight"]
	city_floor = params["City Floor"]
	city_near_power = params["City Near Power"]
	city_full_buildings = params["City Full Buildings"]
	city_size_floor = params["City Size Floor"]
	freeze_c = params["Freeze C"]
	snow_band_c = params["Snow Band C"]
	near_ring_px = params["Near Ring Px"]
	far_ring_px = params["Far Ring Px"]
	coast_cells = roundi(float(params["Coast Cells"]))
	mountain_level = roundi(float(params["Mountain Level"]))
	audible_lin = params["Audible Lin"]
	volcano_px = params["Volcano Px"]
	inside_walls = params["Inside Walls"]
	coast_ring_min = roundi(float(params["Coast Ring Min"]))
	settle_margin_px = params["Settle Margin Px"]
	jump_views = params["Jump Views"]
	mouse_weight = params["Mouse Weight"]
	top_files = roundi(float(params["Top Files"]))
	range_views = params["Range Views"]
	falloff_power = params["Falloff Power"]
	glide_slow_sec = params["Glide Slow Sec"]
	glide_pan_sec = minf(float(params["Glide Pan Sec"]), glide_slow_sec)
	glide_fast_sec = minf(float(params["Glide Fast Sec"]), glide_pan_sec)
	glide_hold_sec = params["Glide Hold Sec"]
	glide_span_db = params["Glide Span Db"]
	max_step_db = params["Max Step Db"]
	score_sec = params["Score Sec"]
	wrap_fade_sec = params["Wrap Fade Sec"]
	jump_fast_sec = params["Jump Fast Sec"]
	water_falloff_power = params["Water Falloff Power"]
	candidate_files = roundi(float(params["Candidate Files"]))
	share_power = params["Share Power"]
	share_floor_db = params["Share Floor Db"]
	duck_db = params["Duck Db"]
	dominance_min = params["Dominance Min"]
	dominance_full = maxf(float(params["Dominance Full"]), dominance_min + 0.01)
	water_bed_db = params["Water Bed Db"]
	water_own_share = params["Water Own Share"]
	water_own_span = params["Water Own Span"]
	ceiling_db = params["Ceiling Db"]
	keep_db = params["Keep Db"]
	night_ramp_min = params["Night Ramp Min"]
	night_lead_min = params["Night Lead Min"]
	ambience_trim_db = params["Ambience Trim Db"]
	pause_gain = params["Pause Gain"]
	pause_creature_gain = params["Pause Creature Gain"]
	pause_fade_sec = params["Pause Fade Sec"]
	poi_reach_sides = params["Poi Reach Sides"]
	poi_reach_min_px = params["Poi Reach Min Px"]


#Ambience night share at minute of day: 1 from sunset less Night Lead Min to sunrise less Night Lead Min less Night Ramp
#Min, 0 by day, with smoothstep ramps of Night Ramp Min before each.
func night_at(minute_of_day: float) -> float:
	var m: float = fposmod(minute_of_day, 1440.0)
	var half: float = MapConst.NIGHT_RAMP_MIN * 0.5
	var full: float = MapConst.NIGHT_START_MIN - half - night_lead_min
	var clear: float = MapConst.NIGHT_END_MIN + half - night_lead_min
	var ramp: float = night_ramp_min
	var fall: float = fposmod(m - (clear - ramp), 1440.0)
	if fall < ramp:
		return 1.0 - smoothstep(0.0, 1.0, fall / ramp)
	var rise: float = fposmod(m - (full - ramp), 1440.0)
	if rise < ramp:
		return smoothstep(0.0, 1.0, rise / ramp)
	return 1.0 if fposmod(m - full, 1440.0) < fposmod(clear - ramp - full, 1440.0) else 0.0
