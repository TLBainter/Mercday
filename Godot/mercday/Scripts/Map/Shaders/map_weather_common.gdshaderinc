//Weather pools: instances wrap inside a camera box from a world anchored drift, plus the scene depth fade.
#ifndef MAP_WEATHER_COMMON
#define MAP_WEATHER_COMMON

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

global uniform float map_cloud_cover;
global uniform vec4 map_fog;
//Wind heading summed over the wind clock seconds: xy at the write time map_wind_scroll.z, zw per second since then.
global uniform vec4 map_wind_scroll;
global uniform vec4 map_weather_drift_vel;

vec2 weather_drift_now() {
	return map_weather_drift_vel.xy + map_weather_drift_vel.zw * (TIME - map_wind_scroll.z);
}

#define map_weather_drift weather_drift_now()

//World vector w at world_xz turned back from planet_up(world_xz) to +y; inverse of planet_tilt.
vec3 planet_untilt(vec3 w, vec2 world_xz) {
	vec3 n = planet_up(world_xz);
	vec3 k = vec3(n.z, 0.0, -n.x);
	return w * n.y - cross(k, w) + k * (dot(k, w) / (1.0 + n.y));
}

//First t > 0 where o + d t meets the bent level surface of unbent world y; -1 when it never does. Mirrors MapCurve._quad_t.
float planet_ray_t(vec3 o, vec3 d, float y) {
	float kk = map_curve_k / max(1.0 + 2.0 * map_curve_k * (y - MAP_CURVE_REF_Y), 1e-3);
	vec2 a = o.xz - map_curve.xy;
	float qa = dot(d.xz, d.xz) * kk;
	float qb = 2.0 * kk * dot(a, d.xz) + d.y;
	float qc = dot(a, a) * kk + o.y - y;
	if (abs(qa) < 1e-9) {
		float tl = abs(qb) > 1e-12 ? -qc / qb : -1.0;
		return tl > 0.0 ? tl : -1.0;
	}
	float disc = qb * qb - 4.0 * qa * qc;
	if (disc < 0.0) {
		return -1.0;
	}
	float q = -0.5 * (qb + (qb < 0.0 ? -1.0 : 1.0) * sqrt(disc));
	float t1 = q / qa;
	float t2 = q != 0.0 ? qc / q : -1.0;
	float t = (t1 > 0.0 && t2 > 0.0) ? min(t1, t2) : max(t1, t2);
	return t > 0.0 ? t : -1.0;
}

//Image px box minimum corner and edge; ground y at the box centre.
uniform vec2 box_origin = vec2(0.0);
uniform float box_size = 2400.0;
uniform float base_y = 0.0;
//True: each quad stands lift over the land block under it, raised by its nation lift, rather than over base_y.
uniform bool follow_ground = false;
uniform sampler2D ground_level : filter_nearest, repeat_disable;
uniform bool has_ground = false;
//Quad edge in world units at instance scale 1.
uniform float quad_size = 300.0;
uniform float lift = 100.0;
uniform float drift = 6.0;
//Zoom fade written on camera moves.
uniform float zoom_alpha = 1.0;
uniform float depth_fade = 40.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec2 v_img;
varying vec2 v_wrap;
varying float v_seed;

float weather_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float weather_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = mix(weather_hash(i), weather_hash(i + vec2(1.0, 0.0)), u.x);
	float b = mix(weather_hash(i + vec2(0.0, 1.0)), weather_hash(i + vec2(1.0, 1.0)), u.x);
	return mix(a, b, u.y);
}

float weather_fbm(vec2 p) {
	return 0.55 * weather_noise(p) + 0.3 * weather_noise(p * 2.03 + 7.1) + 0.15 * weather_noise(p * 4.1 + 3.3);
}

vec2 weather_hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

vec3 weather_hash3(float s) {
	return fract(sin(s * vec3(91.31, 47.73, 23.17) + vec3(0.13, 1.71, 3.29)) * 43758.5453);
}

//Four octaves turned at each step so the layers never line up on the grid.
float weather_fbm4(vec2 p) {
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * weather_noise(p);
		p = turn * p * 2.02 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return s / 0.9375;
}

//Distance to the nearest jittered cell point.
float weather_worley(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + weather_hash2(i + g) - f;
			d = min(d, dot(r, r));
		}
	}
	return sqrt(d);
}

//Turns and stretches a unit quad vertex by a per instance seed: x angle, y stretch 0..1 toward max_stretch.
vec2 weather_turn(vec2 v, vec3 h, float max_stretch, out vec2 stretch) {
	float st = mix(1.0, max_stretch, h.y);
	stretch = vec2(st, 1.0 / sqrt(st));
	float ang = h.x * TAU;
	return mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * (v * stretch);
}

//Cloud body of one quad: q the quad uv as -1..1, k the noise cells across each axis, seed 0..1, evo the slow noise
//slide, bias the coverage, soft the edge width. Domain warped fbm blended with worley cells; returns alpha 0..1 and n
//for shading.
float weather_cloud(vec2 q, vec2 k, float seed, vec2 evo, float bias, float soft, out float n) {
	vec2 p = q * k + weather_hash2(vec2(seed * 61.7, seed * 13.3)) * 97.0;
	vec2 w = vec2(weather_fbm(p * 0.7 + evo), weather_fbm(p * 0.7 + vec2(5.2, 1.3) - evo.yx)) - 0.5;
	n = weather_fbm4(p + w * 2.2 + evo * 0.6);
	float cell = 1.0 - weather_worley(p * 0.9 + w * 1.4 - evo * 0.3);
	float r = length(q);
	float d = mix(n, cell, 0.4) + bias - r * r * 1.6;
	return smoothstep(0.0, soft, d) *(1.0 - smoothstep(0.82, 1.0, r));
}

//Top y of the land block under image px img; base_y without the level texture or with relief off.
float weather_ground_y(vec2 img) {
	if (!has_ground || !map_show_relief) {
		return base_y;
	}
	ivec2 size = textureSize(ground_level, 0);
	ivec2 block = clamp(ivec2(floor(img * 0.5)), ivec2(0), max(size - ivec2(1), ivec2(0)));
	int level = int(texelFetch(ground_level, block, 0).r * 255.0 + 0.5) & 63;
	return level < 2 ? MAP_LAND_MIN_Y : level_top_y(level);
}

//INSTANCE_CUSTOM: xy anchor 0..1 of the box, z scale, w seed. Returns the world vertex; img_out and wrap feed the varyings.
vec3 weather_vertex(vec3 vertex, vec4 c, out vec2 img_out, out vec2 wrap) {
	vec2 anchor = c.xy * box_size + map_weather_drift * drift * (0.6 + 0.4 * c.w);
	vec2 img = box_origin + mod(anchor - box_origin, vec2(box_size));
	wrap = (img - box_origin) / box_size;
	float s = quad_size * c.z;
	vec2 xz = img - MAP_PAD + vertex.xz * s;
	img_out = xz + MAP_PAD;
	float floor_y = follow_ground ? weather_ground_y(img) + ground_lift(img) : base_y;
	return planet_place(vec3(xz.x, floor_y + lift * (0.85 + 0.3 * c.w), xz.y));
}

//0 at the box edges where instances wrap, 1 inside.
float wrap_fade(vec2 w) {
	vec2 e = smoothstep(vec2(0.0), vec2(0.08), w) * smoothstep(vec2(1.0), vec2(0.92), w);
	return e.x * e.y;
}

//0 where the quad meets opaque geometry, rising to 1 over depth_fade world units in front of it.
float scene_fade(vec2 screen_uv, float frag_z, mat4 inv_proj) {
	float d = texture(depth_tex, screen_uv).r;
	vec4 v = inv_proj * vec4(screen_uv * 2.0 - 1.0, d, 1.0);
	float scene_z = -v.z / v.w;
	return clamp((scene_z - frag_z) / depth_fade, 0.0, 1.0);
}

#endif
