shader_type spatial;
//Blown dust: the first SHEET_IDS instances lay a grid of flat haze sheets over the camera box at two heights over the
//ground, and each sheet pixel reads the dust field there, so a sand storm of any size shows as a thick tan wall of
//billows and fast wind streaks that scroll with the wind and fades the ground under it. The other instances draw thin
//streaks stretched along the low, fast, wind driven path. Both take the dust kind tint.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_weather_precip.gdshaderinc"

uniform vec3 dust_tint = vec3(0.69, 0.54, 0.35);
//0..1 dust amount of the shown look.
uniform float amount = 1.0;
//Peak alpha of one haze sheet over the thickest dust, and the extra alpha of its wind streaks. A sheet pixel is at its
//peak from wet_full of the frame peak dust up.
uniform float sheet_alpha = 0.88;
uniform float streak_alpha = 0.3;
uniform float wet_full = 0.45;
//World units of each sheet layer over the ground at the box centre.
uniform vec2 sheet_y = vec2(6.0, 24.0);
//Image px of a billow and of a streak (along the wind, across it).
uniform vec2 billow_px = vec2(110.0, 55.0);
uniform vec2 streak_px = vec2(40.0, 5.0);
//Image px per second the billows and the streaks run along the wind on top of the wind scroll.
uniform vec2 run_px = vec2(35.0, 110.0);
//Sheets per box edge; the grid runs over SHEET_LAYERS layers.
const int SHEET_GRID = 10;
const int SHEET_LAYERS = 2;
const int SHEET_IDS = SHEET_GRID * SHEET_GRID * SHEET_LAYERS;
varying float v_sheet;

void vertex() {
	vec2 img;
	vec2 wrap;
	float fall;
	float near;
	float keep;
	if (INSTANCE_ID < SHEET_IDS) {
		int cell = INSTANCE_ID % (SHEET_GRID * SHEET_GRID);
		int layer = INSTANCE_ID / (SHEET_GRID * SHEET_GRID);
		vec2 grid = vec2(float(cell % SHEET_GRID), float(cell / SHEET_GRID));
		img = box_origin + (grid + 0.5 + VERTEX.xy) * box_size / float(SHEET_GRID);
		vec2 xz = img - MAP_PAD;
		VERTEX = planet_place(vec3(xz.x, base_y + (layer == 0 ? sheet_y.x : sheet_y.y) + ground_lift(img), xz.y));
		v_sheet = float(layer + 1);
		v_img = img;
		v_wrap = (img - box_origin) / box_size;
		v_fall = 0.5;
		v_near = 1.0;
		v_keep = 1.0;
	} else {
		v_sheet = 0.0;
		VERTEX = precip_vertex(VERTEX, INSTANCE_CUSTOM, TIME, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE,
			true, INSTANCE_ID, img, wrap, fall, near, keep);
		v_img = img;
		v_wrap = wrap;
		v_fall = fall;
		v_near = near;
		v_keep = keep;
	}
}

float dust_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float dust_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(dust_hash(i), dust_hash(i + vec2(1.0, 0.0)), u.x),
		mix(dust_hash(i + vec2(0.0, 1.0)), dust_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

//Haze alpha and streak share of a sheet pixel at image px img on layer (1 or 2).
vec2 dust_sheet(vec2 img, float layer) {
	vec2 w = map_precip_offset.zw;
	vec2 dir = dot(w, w) > 1e-8 ? normalize(w) : vec2(1.0, 0.0);
	vec2 across = vec2(-dir.y, dir.x);
	vec2 scroll = precip_offset_now() * drift;
	float run = dot(scroll, dir);
	vec2 seed = vec2(layer * 37.0, layer * 11.0);
	vec2 b = vec2((dot(img, dir) - run * 0.6 - TIME * run_px.x) / billow_px.x, dot(img, across) / billow_px.y) + seed;
	float billow = 0.6 * dust_noise(b) + 0.4 * dust_noise(b * 2.3 + 5.1);
	vec2 s = vec2((dot(img, dir) - run - TIME * run_px.y) / streak_px.x, dot(img, across) / streak_px.y) + seed;
	float streak = smoothstep(0.55, 0.85, dust_noise(s));
	return vec2(mix(0.45, 1.0, billow), streak);
}

void fragment() {
	float a;
	vec3 tint = dust_tint;
	if (v_sheet > 0.5) {
		float eye_h = max(CAMERA_POSITION_WORLD.y - base_y, 1.0);
		float near = 1.0 - smoothstep(eye_h * PRECIP_FAR_FADE.x, eye_h * PRECIP_FAR_FADE.y, -VERTEX.z);
		float wet = wf_on() ? smoothstep(0.0, wet_full, precip_wet(v_img)) : 0.0;
		vec2 sh = dust_sheet(v_img, v_sheet);
		a = wet * (sheet_alpha * sh.x + streak_alpha * sh.y) * mix(0.6, 1.0, amount) * near;
		tint *= mix(0.7, 0.95, sh.x) * (1.0 + 0.35 * sh.y);
	} else {
		float across = smoothstep(1.0, 0.0, abs(UV.x * 2.0 - 1.0));
		float along = smoothstep(0.0, 0.5, UV.y) * smoothstep(1.0, 0.5, UV.y);
		a = across * along * mix(0.35, 0.7, amount) * v_keep * v_near;
		tint *= 1.15;
	}
	a *= precip_wrap_fade(v_wrap) * precip_fall_fade(v_fall) * (1.0 - edge_fade(v_img));
	ALBEDO = srgb_to_linear(min(day_night(tint), vec3(1.0)));
	ALPHA = clamp(a, 0.0, 1.0);
}
