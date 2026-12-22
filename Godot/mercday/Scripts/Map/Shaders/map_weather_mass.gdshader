shader_type spatial;
//Weather systems seen from afar: a flat cloud mass over each system and an upright curtain under it that turns to face
//the camera about the vertical axis. Both thin out around the camera target, where the over camera weather takes over.
//The instance basis turns and stretches the mass to the system ellipse; its alpha follows the square root of the eye
//profile out to SKIRT radii. The curtain density follows the profile out to the radius and, inside the weather field
//box, mixes rain, snow and dust bodies by the field rain, snow and dust amounts.
//The curtain draws in square cells of CURTAIN_BLOCK world units: each cell shades once at its centre, its edges wander
//with height and its body breaks into patches, and its alpha and shade are cut to flat levels with a 4 x 4 ordered
//dither on the cells.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_weather_common.gdshaderinc"

//Camera target image px; masses clear within MASS_CLEAR and curtains within CURTAIN_CLEAR system radii of it.
uniform vec2 focus = vec2(-100000.0);
uniform float mass_h = 150.0;
uniform float flash_lit = 0.0;
//Lightning inside one distant mass: spot centre image px (xy), spot radius px (z), light (w).
uniform vec4 bolt = vec4(0.0);
uniform vec3 bolt_color = vec3(0.86, 0.9, 1.0);
//COLOR.a holds the shader time a fade began: t fades in over fade_s, -(t + 1) fades out.
uniform float fade_s = 6.0;
uniform float time_roll = 86400.0;
uniform vec3 rain_tint = vec3(0.62, 0.67, 0.76);
uniform vec3 snow_tint = vec3(0.93, 0.95, 1.0);
uniform vec3 dust_tint = vec3(0.8, 0.7, 0.5);

const vec2 MASS_CLEAR = vec2(0.9, 2.0);
const vec2 CURTAIN_CLEAR = vec2(1.2, 2.4);
const float MASS_SPREAD = 2.6;
const float CURTAIN_SPREAD = 1.7;
//Eye profile as MapWeatherSim: flat out to EYE radii, cloud skirt out to SKIRT radii.
const float EYE = 0.12;
const float SKIRT = 1.25;
//Mass noise cells per radius px clamped to a range, height spread, edge width, and the noise slide per drift unit.
const float MASS_CELLS_PER_PX = 0.016;
const vec2 MASS_CELLS = vec2(2.6, 6.0);
const float MASS_LIFT = 40.0;
const float MASS_SOFT = 0.65;
const float MASS_EVOLVE = 0.003;
//Curtain cell edge in world units, alpha and shade levels, and the alpha the alpha levels span.
const float CURTAIN_BLOCK = 2.0;
const float CURTAIN_ALPHA_STEPS = 4.0;
const float CURTAIN_SHADE_STEPS = 3.0;
const float CURTAIN_ALPHA_TOP = 0.75;

varying flat vec4 v_c;
varying flat vec2 v_k;
varying vec3 v_tint;
varying vec2 v_centre;
varying float v_fade;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float r = INSTANCE_CUSTOM.x;
	v_c = INSTANCE_CUSTOM;
	v_tint = COLOR.rgb;
	float t0 = COLOR.a >= 0.0 ? COLOR.a : -COLOR.a - 1.0;
	float since = TIME - t0;
	since += since < -0.5 * time_roll ? time_roll : 0.0;
	float k = clamp(since / max(fade_s, 0.001), 0.0, 1.0);
	v_fade = smoothstep(0.0, 1.0, COLOR.a >= 0.0 ? k : 1.0 - k);
	v_centre = origin.xz + MAP_PAD;
	v_k = vec2(1.0);
	if (INSTANCE_CUSTOM.w < 0.5) {
		vec3 h = weather_hash3(INSTANCE_CUSTOM.z);
		vec2 v = VERTEX.xy * r * MASS_SPREAD;
		vec2 stretch = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
		v_k = stretch * clamp(r * MASS_CELLS_PER_PX, MASS_CELLS.x, MASS_CELLS.y);
		VERTEX = vec3(v.x, mass_h + (h.z - 0.5) * MASS_LIFT, v.y);
	} else {
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		vec2 to_cam = cam.xz - origin.xz;
		vec2 side = length(to_cam) > 0.001 ? normalize(vec2(-to_cam.y, to_cam.x)) : vec2(1.0, 0.0);
		vec2 off = side * VERTEX.x * r * CURTAIN_SPREAD;
		v_k = vec2(r * CURTAIN_SPREAD, mass_h);
		VERTEX = vec3(off.x, (VERTEX.y + 0.5) * mass_h, off.y);
	}
	vec3 wv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_img = wv.xz + MAP_PAD;
	VERTEX += to_model(planet_place(wv) - wv, MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz);
}

//Eye profile at d radii: 1 inside EYE, (1 - u^2)^2 over u = (d - EYE) / (1 - EYE), 0 from 1 out.
float eye_profile(float d) {
	float u = clamp((d - EYE) / (1.0 - EYE), 0.0, 1.0);
	float k = 1.0 - u * u;
	return k * k;
}

float near_clear(vec2 band) {
	return smoothstep(band.x, band.y, length(v_centre - focus) / max(v_c.x, 1.0));
}

//Bolt light strength at this fragment: full at the spot centre, a faint glow out to twice its radius.
float bolt_k() {
	if (!(bolt.w > 0.0)) {
		return 0.0;
	}
	float d = length(v_img - bolt.xy) / max(bolt.z, 1.0);
	return bolt.w * (1.0 - smoothstep(0.0, 1.0, d) * 0.75 - smoothstep(1.0, 2.0, d) * 0.25);
}

//v (0..1) cut to steps flat levels; the middle half of each step between two levels takes the dither threshold d.
float curtain_steps(float v, float steps, float d) {
	float f = max(v, 0.0) * steps;
	return (floor(f) + step(d, clamp((fract(f) - 0.25) * 2.0, 0.0, 1.0))) / steps;
}

//Curtain density 0..1 at cell centre uv: a body whose left and right edges wander apart with height around a swaying
//centreline, eased in under the cloud base, broken into patches by two noise octaves that move by style. n out is
//the patch noise for shading.
float curtain_density(vec2 uv, float seed, int style, out float n) {
	vec2 q = uv * 2.0 - 1.0;
	float mid = 0.12 * sin(uv.y * 3.1 + seed * 17.0 + TIME * 0.2);
	float side = q.x < mid ? 0.0 : 1.0;
	float half_w = 0.6 + 0.12 * sin(uv.y * 5.3 + seed * 11.0 + side * 2.1)
		+ 0.08 * sin(uv.y * 13.1 + seed * 29.0 + side * 4.7 + TIME * 0.35);
	float body = 1.0 - smoothstep(half_w * 0.35, half_w, abs(q.x - mid));
	float top = smoothstep(0.0, style == 3 ? 0.5 : 0.3, uv.y);
	float shape = body * top * mix(1.0, 0.75, smoothstep(0.7, 1.0, uv.y));
	if (shape <= 0.0) {
		n = 0.0;
		return 0.0;
	}
	vec2 p = uv * v_k + seed * 97.0;
	vec2 flow = vec2(0.0, -TIME * 0.9);
	vec2 k = vec2(1.0 / 30.0, 1.0 / 70.0);
	if (style == 2) {
		flow = vec2(TIME * 0.05, -TIME * 0.2);
		k = vec2(1.0 / 26.0);
	} else if (style == 3) {
		flow = vec2(-TIME * 0.4, 0.0);
		k = vec2(1.0 / 45.0, 1.0 / 35.0);
	}
	vec2 s = p * k + flow;
	n = 0.65 * weather_noise(s) + 0.35 * weather_noise(s * vec2(2.3, 2.0) + vec2(5.1, 1.7) + flow * 0.6);
	return clamp(shape * (0.4 + 1.2 * n) - 0.15, 0.0, 1.0);
}

//Curtain density of style, or inside the weather field box the rain, snow and dust bodies weighted by the field amounts
//there; tint takes the same weights, the style's own part keeping the instance tint.
float curtain_mix(vec2 uv, float seed, int style, out float n, inout vec3 tint) {
	vec2 box = (v_img - map_weather_box.xy) / max(map_weather_box.z, 1.0);
	if (!wf_on() || any(lessThan(box, vec2(0.0))) || any(greaterThan(box, vec2(1.0)))) {
		return curtain_density(uv, seed, style, n);
	}
	vec3 amt = max(wf_layer(v_img, 0.0).rgb, vec3(0.0));
	float sum = amt.r + amt.g + amt.b;
	if (sum < 0.01) {
		return curtain_density(uv, seed, style, n);
	}
	vec3 w = amt / sum;
	int rain = style == 4 ? 4 : 1;
	vec3 tints[3] = vec3[3](style == rain ? v_tint : rain_tint, style == 2 ? v_tint : snow_tint,
		style == 3 ? v_tint : dust_tint);
	int styles[3] = int[3](rain, 2, 3);
	float dens = 0.0;
	float nn = 0.0;
	vec3 col = vec3(0.0);
	for (int k = 0; k < 3; k++) {
		if (w[k] <= 0.02) {
			continue;
		}
		float nk;
		dens += w[k] * curtain_density(uv, seed, styles[k], nk);
		nn += w[k] * nk;
		col += w[k] * tints[k];
	}
	n = nn;
	tint = col;
	return dens;
}

void fragment() {
	float i = v_c.y;
	float seed = v_c.z;
	int style = int(v_c.w + 0.5);
	vec2 q = UV * 2.0 - 1.0;
	float a = 0.0;
	vec3 col = v_tint;
	if (style == 0) {
		float n;
		vec2 evo = map_weather_drift * MASS_EVOLVE + seed * 5.0;
		float shape = weather_cloud(q, v_k, seed, evo, mix(-0.12, 0.12, i), MASS_SOFT, n);
		a = shape * mix(0.55, 0.95, i) * sqrt(eye_profile(length(q) * MASS_SPREAD * 0.5 / SKIRT));
		col = day_night_at(v_tint * mix(0.72, 1.0, n) * mix(1.0, 0.7, shape * i), v_img);
		col = flash_light(col, map_flash.rgb, flash_k_at(v_img) * flash_lit * shape * 0.5);
		col = flash_light(col, bolt_color, bolt_k() * shape);
		a *= near_clear(MASS_CLEAR) * (1.0 - edge_fade(v_img)) * v_fade;
	} else {
		vec2 cell = floor(UV * v_k / CURTAIN_BLOCK);
		vec2 uv = min((cell + 0.5) * CURTAIN_BLOCK / max(v_k, vec2(1.0)), vec2(1.0));
		float n;
		vec3 tint = v_tint;
		float dens = curtain_mix(uv, seed, style, n, tint) * eye_profile(length(v_img - v_centre) / max(v_c.x, 1.0));
		a = dens * mix(0.25, 0.75, i) * near_clear(CURTAIN_CLEAR) * (1.0 - edge_fade(v_img)) * v_fade;
		if (a <= 0.003) {
			discard;
		}
		ivec2 bq = ivec2(mod(cell, 4.0));
		float dither = (BAYER4[bq.y * 4 + bq.x] + 0.5) / 16.0;
		a *= scene_fade(SCREEN_UV, -VERTEX.z, INV_PROJECTION_MATRIX);
		a = curtain_steps(a / CURTAIN_ALPHA_TOP, CURTAIN_ALPHA_STEPS, dither) * CURTAIN_ALPHA_TOP;
		if (a <= 0.003) {
			discard;
		}
		float shade = curtain_steps(clamp(n * 1.4 - 0.2, 0.0, 1.0), CURTAIN_SHADE_STEPS, fract(dither + 0.5));
		col = day_night_at(tint * mix(0.82, 1.0, shade), v_img);
		col = flash_light(col, map_flash.rgb, flash_k_at(v_img) * flash_lit * 0.3 * dens);
		col = flash_light(col, bolt_color, bolt_k() * 0.6 * dens);
	}
	ALBEDO = srgb_to_linear(clamp(col, vec3(0.0), vec3(1.0)));
	ALPHA = clamp(a, 0.0, 1.0);
}
