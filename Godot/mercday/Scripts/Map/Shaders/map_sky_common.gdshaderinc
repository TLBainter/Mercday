//Day and night globals, sRGB decode and the sky gradient shared by the sky shader and map_common.
#ifndef MAP_SKY_COMMON
#define MAP_SKY_COMMON

global uniform vec3 map_daylight;
global uniform float map_night;
//Eye world xz minus the bend centre (xy) and eye height over MAP_CURVE_REF_Y (z); w unused; MapCamera._pose.
global uniform vec4 map_sky_dip;
//Weather grade: rgb multiply, a desaturation 0..1.
global uniform vec4 map_weather_grade;
//Night weather grade in the same form; weather_grade mixes the two by map_night.
global uniform vec4 map_weather_grade_night;
//Lightning: rgb colour, a intensity.
global uniform vec4 map_flash;
//Lightning strike: xy image px, z light radius px, w share of the flash the sky shows.
global uniform vec4 map_strike;
//Nation day and night grade fields over the image: rgb multiply, a 1 - desaturation (MapNationLookTable.grade_field).
global uniform sampler2D map_nation_grade : filter_linear, repeat_disable;
global uniform sampler2D map_nation_grade_night : filter_linear, repeat_disable;
//MapConst IMG_W, IMG_H.
const vec2 MAP_IMG_SIZE = vec2(5696.0, 2960.0);

#include "res://Scripts/Map/Shaders/map_weather_field.gdshaderinc"

const vec3 SKY_ZENITH = vec3(0.36, 0.58, 0.90);
const vec3 SKY_HORIZON = vec3(0.80, 0.86, 0.94);
const vec3 SKY_NIGHT_ZENITH = vec3(0.03, 0.04, 0.09);
const vec3 SKY_NIGHT_HORIZON = vec3(0.08, 0.10, 0.18);

//Palette, rim and shading math runs on sRGB values like the reference; the result is decoded once for ALBEDO. Inputs
//clamp to 0..1 first: pow of a negative base is NaN, and mix carries a NaN through even when the other branch wins.
vec3 srgb_to_linear(vec3 c) {
	c = clamp(c, vec3(0.0), vec3(1.0));
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(hi, lo, lessThanEqual(c, vec3(0.04045)));
}

//Flash light: the surface lights by the flash colour in proportion to itself, so detail holds, a saturated falloff of
//the flash colour fills the dark, and the core colour adds on top; the sum scales down by its largest channel so a
//strong flash keeps its hue instead of clipping to white.
const float FLASH_MUTE = 0.3;
const float FLASH_LIFT = 1.6;
const float FLASH_FALL = 0.5;
const float FLASH_CORE = 0.3;
const float FLASH_SAT = 1.5;

vec3 flash_falloff(vec3 core) {
	return clamp(vec3(1.0) - (vec3(1.0) - core) * FLASH_SAT, 0.0, 1.0);
}

vec3 flash_light(vec3 c, vec3 core, float k) {
	if (!(k > 0.0)) {
		return c;
	}
	k = min(k, 1.5);
	vec3 o = c * (1.0 - FLASH_MUTE * min(k, 1.0) + core * k * FLASH_LIFT) + flash_falloff(core) * k * FLASH_FALL
		+ core * k * k * FLASH_CORE;
	return o / max(1.0, max(o.r, max(o.g, o.b)));
}

//Flash light at image px img: the strike's intensity falling to 0 at its light radius.
float flash_k_at(vec2 img) {
	return map_flash.a * (1.0 - smoothstep(0.0, 1.0, length(img - map_strike.xy) / max(map_strike.z, 1.0)));
}

vec3 flash_at(vec3 c, vec2 img) {
	return flash_light(c, map_flash.rgb, flash_k_at(img));
}

vec3 grade_with(vec3 c, vec4 gr) {
	c = max(c, vec3(0.0));
	vec3 g = mix(c, vec3(dot(c, vec3(0.299, 0.587, 0.114))), clamp(gr.a, 0.0, 1.0)) * max(gr.rgb, vec3(0.0));
	if (any(isnan(g)) || any(isinf(g))) {
		g = vec3(0.0);
	}
	return g;
}

//Frame weather grade; no flash.
vec3 weather_grade(vec3 c) {
	return grade_with(c, mix(map_weather_grade, map_weather_grade_night, clamp(map_night, 0.0, 1.0)));
}

//Nation grade lookup warp: up to GRADE_WARP_PX image px over swirls about GRADE_WARP_CELL px across, drifting slowly.
const float GRADE_WARP_PX = 56.0;
const float GRADE_WARP_CELL = 140.0;
const float GRADE_WARP_RATE = 0.05;

//Slow drifting offset of the nation grade lookup at image px img, so a graded edge wavers and frays like mist.
vec2 grade_warp(vec2 img) {
	vec2 p = img / GRADE_WARP_CELL;
	float t = TIME * GRADE_WARP_RATE;
	return vec2(sin(p.y + 1.7 * sin(p.x * 0.63 + t) - t), sin(p.x + 1.7 * sin(p.y * 0.71 - t * 1.3) + t * 0.8))
		* GRADE_WARP_PX;
}

//Nation grade at image px img, the day and night fields mixed by map_night: rgb multiply, a desaturation.
vec4 nation_grade_at(vec2 img) {
	vec2 uv = (img + grade_warp(img)) / MAP_IMG_SIZE;
	float n = clamp(map_night, 0.0, 1.0);
	vec4 day = n < 1.0 ? textureLod(map_nation_grade, uv, 0.0) : vec4(1.0);
	vec4 night = n > 0.0 ? textureLod(map_nation_grade_night, uv, 0.0) : vec4(1.0);
	vec4 g = mix(day, night, n);
	return vec4(g.rgb, 1.0 - g.a);
}

//Weather field grade at image px img combined with the nation grade there; the frame grade without a field.
vec3 weather_grade_at(vec3 c, vec2 img) {
	if (!wf_on()) {
		return weather_grade(c);
	}
	vec4 w = wf_layer(img, 1.0);
	vec4 n = nation_grade_at(img);
	return grade_with(c, vec4(w.rgb * n.rgb, 1.0 - (1.0 - w.a) * (1.0 - n.a)));
}

vec3 sky_flash(vec3 c) {
	return flash_light(c, map_flash.rgb, map_flash.a * map_strike.w);
}

vec3 sky_zenith_srgb() {
	return sky_flash(weather_grade(mix(SKY_ZENITH * map_daylight, SKY_NIGHT_ZENITH, map_night)));
}

vec3 sky_horizon_srgb() {
	return sky_flash(weather_grade(mix(SKY_HORIZON * map_daylight, SKY_NIGHT_HORIZON, map_night)));
}

//elevation is the view direction y; below the horizon the sky holds the horizon colour the faded ground meets.
vec3 sky_color_srgb(float elevation) {
	vec3 horizon = sky_horizon_srgb();
	if (elevation < 0.0) {
		return horizon;
	}
	return mix(horizon, sky_zenith_srgb(), pow(clamp(elevation, 0.0, 1.0), 0.55));
}

#endif
