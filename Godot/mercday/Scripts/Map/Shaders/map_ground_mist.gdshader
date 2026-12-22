shader_type spatial;
//Ground mist as one full screen pass. Each pixel rebuilds the world point the depth buffer holds and marches the ray
//through the mist layer above the ground there, so the mist fills valleys and low ground, thins on high ground and
//stands only to its height up walls, trees and rubble, whose tops come out of it. The layer top rolls with a two level
//domain warped flow in world space; contour veins and slow pulses glow in the source's Mist Glow, and the ultra tier adds
//rising wisps. Sources are area ellipses (MapMistAreas rows and atmosphere patches), blended by weight; each sets its
//billow scale, wind streak, rising curls, sparkle, thickness, top crispness and whether it pools low or caps high
//ground, plus the most of the ground it may hide and a fill share that closes the billow gaps into one solid bank;
//rising strands thicken with the source's rise. The layer stands on the lifted ground, so it rises with a lifted nation.
//The lightning flash lights the mist in its own colour.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

#include "res://Scripts/Map/Shaders/map_weather_common.gdshaderinc"

global uniform vec2 map_precip;
//Areas: centre img px and radii; tint rgb and density; glow rgb and shine; height, flow, edge share and lowest tier.
uniform vec4 area_shape[20];
uniform vec4 area_tint[20];
uniform vec4 area_glow[20];
uniform vec4 area_form[20];
//Style: billow scale, wind streak, rise, sparkle; body: density scale, hug (-1 high ground, 1 low ground), crisp top.
uniform vec4 area_style[20];
uniform vec4 area_body[20];
//Veil: most alpha the source reaches, fill share of a solid bank.
uniform vec4 area_veil[20];
uniform int area_count = 0;
uniform int tier = 0;
uniform int steps = 0;
//Tier scale on density and height, the wisp share, and the fade MapGroundMist eases on tier and show changes.
uniform float amount = 1.0;
uniform float thick = 1.0;
uniform float wisps = 0.0;
uniform float fade = 0.0;
//Off at the lowest tier: the mist holds still so an idle map needs no redraw.
uniform bool flowing = true;
//Tier gates: 1 where rising curls and sparkle glints draw.
uniform float rise_on = 0.0;
uniform float sparkle_on = 0.0;
//Extinction per unit at REF_HEIGHT; thinner layers scale it up so Mist Density sets the look, not the layer depth.
uniform float extinction = 0.065;
uniform float near_fade = 260.0;
uniform float near_floor = 0.35;

const float CELL_PX = 95.0;
const float FLOW = 0.045;
const float LOW_DEPTH = 16.0;
const vec2 RING = vec2(70.0, 160.0);
const float MAX_SPAN = 420.0;
const float FAR = 6000.0;
const float REF_HEIGHT = 20.0;
//Share of the ultra tier wisps every source gets; a source's own rise adds the rest.
const float WISP_SHARE = 0.4;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float level_y(vec2 img) {
	if (!has_ground) {
		return MAP_FLAT_Y;
	}
	ivec2 size = textureSize(ground_level, 0);
	ivec2 block = clamp(ivec2(floor(img * 0.5)), ivec2(0), max(size - ivec2(1), ivec2(0)));
	int level = int(texelFetch(ground_level, block, 0).r * 255.0 + 0.5) & 63;
	return level_top_y(max(level, 2));
}

float ground_y(vec2 img) {
	if (!map_show_relief) {
		return MAP_FLAT_Y;
	}
	return (level_y(img) * 2.0 + level_y(img + vec2(14.0, 0.0)) + level_y(img - vec2(14.0, 0.0))
		+ level_y(img + vec2(0.0, 14.0)) + level_y(img - vec2(0.0, 14.0))) / 6.0;
}

//0 on open high ground, 1 in a valley floor well under its ring or on ground low in absolute terms.
float lowness(vec2 img, float g) {
	float ring = 0.0;
	for (int k = 0; k < 6; k++) {
		float ang = float(k) * TAU / 6.0;
		vec2 d = vec2(cos(ang), sin(ang));
		ring += level_y(img + d * RING.x) + level_y(img + d.yx * vec2(-1.0, 1.0) * RING.y);
	}
	ring /= 12.0;
	float local = smoothstep(0.0, LOW_DEPTH, ring - g);
	float deep = smoothstep(MAP_FLAT_Y + 32.0, MAP_FLAT_Y - 6.0, g);
	return clamp(max(local, deep * 0.85), 0.0, 1.0);
}

//Blended look at img: returns the summed weight; tint rgb, glow rgb + shine, form height and flow, style, body, veil.
float look_at(vec2 img, out vec3 tint, out vec4 glow, out vec2 form, out vec4 style, out vec4 body, out vec4 veil) {
	tint = vec3(0.0);
	glow = vec4(0.0);
	form = vec2(0.0);
	style = vec4(0.0);
	body = vec4(0.0);
	veil = vec4(0.0);
	float sum = 0.0;
	for (int i = 0; i < 20; i++) {
		if (i >= area_count) {
			break;
		}
		vec4 f = area_form[i];
		float e = length((img - area_shape[i].xy) / max(area_shape[i].zw, vec2(1.0)));
		float w = area_tint[i].a * (1.0 - smoothstep(1.0 - max(f.z, 0.01), 1.0, e))
			* (tier >= int(f.w + 0.5) ? 1.0 : 0.0);
		tint += area_tint[i].rgb * w;
		glow += area_glow[i] * w;
		form += f.xy * w;
		style += area_style[i] * w;
		body += area_body[i] * w;
		veil += area_veil[i] * w;
		sum += w;
	}
	if (sum > 0.0001) {
		tint /= sum;
		glow /= sum;
		form /= sum;
		style /= sum;
		body /= sum;
		veil /= sum;
	}
	return sum;
}

//Noise space of world img px: billows of CELL_PX times scale, stretched along the wind and carried down it by streak.
vec2 mist_space(vec2 img, vec4 style, float t) {
	vec2 q = img / (CELL_PX * max(style.x, 0.2));
	if (style.y <= 0.001) {
		return q;
	}
	vec2 wd = length(map_wind_dir) > 0.001 ? normalize(map_wind_dir) : vec2(1.0, 0.0);
	vec2 a = vec2(dot(q, wd), dot(q, vec2(-wd.y, wd.x)));
	return vec2(a.x / (1.0 + 3.0 * style.y) - t * style.y * 4.0, a.y);
}

//Two level domain flow: a slow warp turns a faster one, which turns four octave noise; returns 0..1 and the warp.
float roil(vec2 p, float t, out vec2 warp) {
	vec2 w = vec2(weather_fbm(p * 0.55 + vec2(t * 0.11, -t * 0.07)),
		weather_fbm(p * 0.55 + vec2(5.2, 1.3) - vec2(t * 0.05, t * 0.09))) - 0.5;
	vec2 w2 = vec2(weather_fbm(p * 1.2 + w * 3.0 + vec2(t * 0.13, 0.0)),
		weather_fbm(p * 1.2 + w * 3.0 + vec2(8.3, 2.8) - vec2(0.0, t * 0.1))) - 0.5;
	warp = w * 2.6 + w2 * 1.5;
	return weather_fbm4(p + warp + vec2(0.0, -t * 0.05));
}

//Faint beats moving from place to place with slow noise.
float pulse(vec2 p) {
	float now = flowing ? TIME : 0.0;
	float spot = weather_noise(p * 0.35 + vec2(now * 0.015, -now * 0.01));
	float beat = 0.5 + 0.5 * sin(now * 0.9 + spot * 11.0);
	return smoothstep(0.58, 0.9, spot) * beat * beat;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 view_p = vp.xyz / vp.w;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = normalize(mat3(INV_VIEW_MATRIX) * view_p);
	float t_end = length(view_p);
	float tg = -1.0;
	if (d <= 0.0) {
		//Rays that meet no geometry end on the bent ground level at the camera target, base_y.
		tg = dir.y < -0.0001 ? planet_ray_t(eye, dir, base_y) : -1.0;
		t_end = tg > 0.0 ? min(tg, FAR) : FAR;
	}
	vec3 hit = eye + dir * t_end;
	vec3 hu = planet_unplace(hit);
	vec2 img = hu.xz + MAP_PAD;
	vec3 tint;
	vec4 glow;
	vec2 form;
	vec4 style;
	vec4 body;
	vec4 veil;
	float mask = min(look_at(img, tint, glow, form, style, body, veil), 1.0) * (1.0 - edge_fade(img)) * fade;
	if (steps <= 0 || mask <= 0.002 || tg <= 0.0 && d <= 0.0) {
		discard;
	}
	float hit_rise = hu.y - hit.y;
	float g0 = ground_y(img);
	float g = g0 + ground_lift(img);
	float low = 0.8;
	if (abs(body.y) > 0.01) {
		float lw = lowness(img, g0);
		low = body.y > 0.0 ? mix(0.8, lw, body.y) : mix(0.8, 1.0 - lw, -body.y);
	}
	float rain = clamp(map_precip.x, 0.0, 1.0);
	float crisp = clamp(body.z, 0.0, 1.0);
	float rise = max(wisps * WISP_SHARE, style.z * rise_on);
	float h_layer = form.x * thick * mix(0.55, 1.3, low);
	float top_max = h_layer * mix(mix(1.35, 1.05, crisp), 2.2, rise);
	//Height over the ground at ray distance t is he + dir.y * t.
	float he = eye.y + hit_rise - g;
	//Depth under see-through water lies below the ground level; the march ends where the ray meets it.
	if (dir.y < -0.0001) {
		t_end = min(t_end, -he / dir.y);
	}
	float t0 = dir.y < -0.0001 ? (top_max - he) / dir.y : 0.0;
	t0 = max(max(t0, t_end - MAX_SPAN), 0.0);
	if (t0 >= t_end) {
		discard;
	}
	float t = (flowing ? TIME : 0.0) * FLOW * max(form.y, 0.05);
	float ts = dir.y < -0.0001 ? clamp((h_layer * 0.8 - he) / dir.y, t0, t_end) : t_end;
	vec2 img_surf = eye.xz + dir.xz * ts + MAP_PAD;
	vec2 p_surf = mist_space(img_surf, style, t);
	vec2 warp;
	float n_surf = roil(p_surf, t, warp);
	float vein_d = n_surf - 0.5 + low * 0.08;
	float vein = smoothstep(-0.07, 0.0, vein_d) * (1.0 - smoothstep(0.0, 0.09, vein_d));
	float beat = pulse(p_surf);
	float night = clamp(map_night, 0.0, 1.0);
	float shine = glow.a * mix(0.85, 1.25, night);
	vec3 flash = map_flash.rgb * flash_k_at(img_surf);
	vec3 body_base = mix(day_night_at(tint, img_surf), glow.rgb * mix(0.75, 0.9, night),
		clamp(glow.a * 0.5, 0.0, 0.75));
	float sigma_k = extinction * amount * mask * max(body.x, 0.0) * (1.0 + 0.3 * rain) * mix(0.75, 1.15, low)
		* REF_HEIGHT / max(form.x, 1.0);
	int n_steps = clamp(steps, 1, 8);
	float dt = (t_end - t0) / float(n_steps);
	float trans = 1.0;
	vec3 acc = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		if (i >= n_steps) {
			break;
		}
		float ti = t0 + (float(i) + 0.5) * dt;
		float h = he + dir.y * ti;
		vec2 p = mist_space(eye.xz + dir.xz * ti + MAP_PAD, style, t);
		float n = mix(n_surf, weather_noise(p * 2.3 + warp * 0.8 + vec2(h * 0.07, -t * 0.3)), 0.4);
		float top = h_layer * mix(0.4 + 0.9 * n, 0.92 + 0.12 * n, crisp);
		float dens = (1.0 - smoothstep(top * mix(0.3, 0.9, crisp), top, h)) * (0.55 + 0.6 * n);
		float solid = (1.0 - smoothstep(h_layer * mix(0.75, 0.95, crisp), h_layer * (1.0 + 0.12 * n), h)) * (0.8 + 0.4 * n);
		dens = mix(dens, solid, clamp(veil.y, 0.0, 1.0));
		float wisp = 0.0;
		if (rise > 0.0) {
			float strand = weather_noise(p * vec2(3.1, 1.6) + warp + vec2(0.0, -t * 2.5 - h * 0.05));
			wisp = rise * smoothstep(0.6, 0.85, strand) * smoothstep(top * 2.1, top, h) * smoothstep(top * 0.5, top, h);
		}
		float a_s = 1.0 - exp(-(dens + wisp * (0.7 + 2.5 * style.z)) * sigma_k * dt);
		float up = clamp(h / max(top, 0.01), 0.0, 1.0);
		float lit = clamp((vein * 1.2 + beat * 0.6) * up * up + wisp * 1.4, 0.0, 1.0) * shine;
		vec3 c = mix(body_base * mix(0.7, 1.15, n), glow.rgb, clamp(lit, 0.0, 1.0)) + flash * (0.55 + lit);
		acc += trans * a_s * c;
		trans *= 1.0 - a_s;
	}
	float a = 1.0 - trans;
	float near = mix(near_floor, 1.0, smoothstep(0.0, near_fade, t0));
	a = min(a, clamp(veil.x, 0.0, 1.0)) * zoom_alpha * near;
	if (a <= 0.001) {
		discard;
	}
	vec3 col = acc / max(1.0 - trans, 0.0001);
	float sparkle = style.w * sparkle_on;
	if (sparkle > 0.001) {
		float now = flowing ? TIME : 0.0;
		float glint = smoothstep(0.86, 0.97, weather_hash(floor(img_surf * 0.5) + floor(now * 3.0)))
			* (0.5 + 0.5 * sin(now * 7.0 + n_surf * 40.0));
		col = mix(col, glow.rgb * 0.2 + vec3(0.85), clamp(glint * sparkle, 0.0, 1.0));
		a = max(a, glint * sparkle * 0.85 * zoom_alpha);
	}
	ALBEDO = srgb_to_linear(clamp(col, vec3(0.0), vec3(1.0)));
	ALPHA = clamp(a, 0.0, 1.0);
}
