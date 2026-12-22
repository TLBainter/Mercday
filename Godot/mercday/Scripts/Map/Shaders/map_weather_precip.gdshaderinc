//Rain, snow, dust and pollen pools: camera facing quads that fall through PRECIP_FALL_H and drift with the wind,
//wrapping inside a camera box sized to the view, so the CPU writes only the box and sizes on camera moves. A box
//resize moves the drops to the new layout a share at a time as blend runs 0..1, each fading out and back in at its
//switch. Instances past shown_n fade out over fade_band, and each drop keeps the share of the frame peak amount that
//the weather field holds where it falls, so a storm draws its drops only over its own ground. A column that would
//reach above cloud_base wraps its fall under it, so the drops keep their speed and never show above the clouds.
#ifndef MAP_WEATHER_PRECIP
#define MAP_WEATHER_PRECIP

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

//x rain, y snow amount of the current kind.
global uniform vec2 map_precip;
global uniform vec3 map_rain_tint;
//xy offset written at map_wind_scroll.z, zw its rate per second; drift turns it into world units.
global uniform vec4 map_wind_scroll;
global uniform vec4 map_precip_offset;

//Share of instances around the layout switch point that fade out and in.
const float PRECIP_SWITCH_W = 0.15;
//Near quads grow with the inverse square root of their depth up to this factor of the screen size.
const float PRECIP_NEAR_GROW = 2.0;
//Drops fade out between these multiples of the eye height over base_y, so the band near the horizon stays clear.
const vec2 PRECIP_FAR_FADE = vec2(3.0, 4.6);
//Shortest column a drop falls through under cloud_base, in world units.
const float PRECIP_MIN_SPAN = 20.0;

//Image px box minimum corner and edge; ground y at the box centre.
uniform vec2 box_origin = vec2(0.0);
uniform float box_size = 2400.0;
uniform float base_y = 0.0;
uniform float fall_h = 220.0;
//World y, before the planet drop, that the top of every column stays under.
uniform float cloud_base = 1e9;
//Seconds per fall at instance speed 1.
uniform float fall_s = 0.7;
//Sideways world units per second at full wind.
uniform float drift = 60.0;
//Quad width and length in screen px at the box centre depth, written from the zoom on camera moves.
uniform vec2 quad_px = vec2(1.5, 16.0);
//Least share of its length a streak along the fall keeps on screen when seen end on; lower stretches it further.
uniform float seen_floor = 0.15;
//World units of side to side flutter; 0 for rain.
uniform float flutter = 0.0;
//Land block level per 2 image px (MapData.block_level_texture); each column stands on the block under its fall.
uniform sampler2D ground_level : filter_nearest, repeat_disable;
uniform bool has_ground = false;
//Previous box (origin xy, edge z) and the 0..1 move to the current one.
uniform vec4 box_from = vec4(0.0, 0.0, 2400.0, 0.0);
uniform float blend = 1.0;
//Instances drawn in full, and the instance count over which those past it fade out.
uniform float shown_n = 1e9;
uniform float fade_band = 1.0;
//Weather field amount the pool reads (0 rain, 1 snow, 2 dust, 3 pollen) and the frame peak of that amount
//the count is drawn for.
uniform int field_key = 0;
uniform float field_peak = 0.0;

varying vec2 v_img;
varying vec2 v_wrap;
varying float v_fall;
varying float v_near;
varying float v_keep;

//Top y of the land block under image px img, raised by its nation lift; water and sea blocks give the land minimum.
float precip_ground_y(vec2 img) {
	ivec2 size = textureSize(ground_level, 0);
	ivec2 block = clamp(ivec2(floor(img * 0.5)), ivec2(0), max(size - ivec2(1), ivec2(0)));
	int level = int(texelFetch(ground_level, block, 0).r * 255.0 + 0.5) & 63;
	return (level < 2 ? MAP_LAND_MIN_Y : level_top_y(level)) + ground_lift(img);
}

//World units per screen px at view depth.
float precip_px_world(float depth, mat4 proj, vec2 viewport) {
	return max(depth, 1.0) * 2.0 / (proj[1][1] * max(viewport.y, 1.0));
}

vec2 precip_offset_now() {
	return map_precip_offset.xy + map_precip_offset.zw * (TIME - map_wind_scroll.z);
}

//0..1 share of the frame peak amount at image px img; 1 without a field.
float precip_wet(vec2 img) {
	if (!wf_on() || !(field_peak > 0.0)) {
		return 1.0;
	}
	float here = 0.0;
	if (field_key == 3) {
		here = wf_layer(img, 2.0).b;
	} else {
		vec4 v = wf_layer(img, 0.0);
		here = field_key == 0 ? v.r : (field_key == 1 ? v.g : v.b);
	}
	return smoothstep(0.0, 1.0, clamp(here / field_peak, 0.0, 1.0));
}

//INSTANCE_CUSTOM: xy anchor 0..1 of the box, z speed 0.6..1.4, w phase. The column spans fall_h above the higher land
//block of the fall's start and end, or above base_y without the level texture, cut to end under cloud_base; fall runs
//0..1 down the cut column.
//Each drop rides the shared side offset, which moves at the wind velocity and never jumps on a wind write. Each new
//fall starts at a fresh spot drawn from the fall count. along_motion stretches the quad along the fall direction
//(rain); otherwise it faces the camera upright (snow). keep carries the layout switch, shown_n and wet fades.
vec3 precip_vertex(vec3 vertex, vec4 c, float time, mat4 inv_view, mat4 proj, vec2 viewport, bool along_motion,
		int id, out vec2 img_out, out vec2 wrap, out float fall, out float near, out float keep) {
	float k2 = fract(float(id) * 0.6180339);
	float p = mix(-PRECIP_SWITCH_W, 1.0 + PRECIP_SWITCH_W, blend);
	bool now_box = k2 < p;
	vec2 b_origin = now_box ? box_origin : box_from.xy;
	float b_size = now_box ? box_size : box_from.z;
	keep = smoothstep(0.0, PRECIP_SWITCH_W, abs(k2 - p)) * (1.0 - smoothstep(shown_n, shown_n + fade_band, float(id)));
	float period = fall_s / c.z;
	float cycles = time / period + c.w;
	float t = fract(cycles);
	float n = floor(cycles);
	vec2 hop = fract(vec2(sin(n * 12.9898 + c.w * 78.233), sin(n * 39.346 + c.w * 11.135)) * 43758.5453);
	vec2 side = map_precip_offset.zw * drift;
	vec2 sway = flutter * vec2(sin(time * 1.3 + c.w * 40.0), cos(time * 1.1 + c.w * 23.0));
	vec2 home = (c.xy + hop) * b_size;
	vec2 anchor = home + precip_offset_now() * drift + sway;
	vec2 at_start = anchor - sway - side * period * t;
	vec2 img = b_origin + mod(anchor - b_origin, vec2(b_size));
	wrap = (img - b_origin) / b_size;
	img_out = img;
	keep *= precip_wet(img);
	float floor_y = base_y;
	if (has_ground) {
		vec2 start = b_origin + mod(at_start - b_origin, vec2(b_size));
		vec2 end = b_origin + mod(at_start + side * period - b_origin, vec2(b_size));
		floor_y = max(precip_ground_y(start), precip_ground_y(end));
	}
	float span = clamp(cloud_base - floor_y, PRECIP_MIN_SPAN, fall_h);
	float h = mod(fall_h * (1.0 - t), span);
	fall = 1.0 - h / span;
	vec2 xz = img - MAP_PAD;
	vec3 centre = planet_place(vec3(xz.x, floor_y + h, xz.y));
	vec3 cam = inv_view[3].xyz;
	vec3 fwd = normalize(-inv_view[2].xyz);
	vec2 mid = b_origin + vec2(b_size * 0.5) - MAP_PAD;
	float ref = max(dot(vec3(mid.x, base_y, mid.y) - cam, fwd), 1.0);
	float depth = max(dot(centre - cam, fwd), 1.0);
	float eye_h = max(cam.y - base_y, 1.0);
	near = 1.0 - smoothstep(eye_h * PRECIP_FAR_FADE.x, eye_h * PRECIP_FAR_FADE.y, depth);
	vec2 wl = quad_px * precip_px_world(depth, proj, viewport) * clamp(sqrt(ref / depth), 1.0, PRECIP_NEAR_GROW);
	vec3 right = normalize(inv_view[0].xyz);
	vec3 up = normalize(inv_view[1].xyz);
	if (along_motion) {
		vec3 dir = normalize(planet_tilt(vec3(side.x, -fall_h / period, side.y), xz));
		vec3 across = cross(dir, normalize(centre - cam));
		float seen = length(across);
		right = seen > 0.001 ? across / seen : right;
		up = -dir;
		wl.y /= max(seen, seen_floor);
	}
	return centre + right * vertex.x * wl.x + up * vertex.y * wl.y;
}

//0 at the box edges where instances wrap, 1 inside.
float precip_wrap_fade(vec2 w) {
	vec2 e = smoothstep(vec2(0.0), vec2(0.06), w) * smoothstep(vec2(1.0), vec2(0.94), w);
	return e.x * e.y;
}

//Fades in at the top of the column and out as the drop reaches base_y.
float precip_fall_fade(float t) {
	return smoothstep(0.0, 0.08, t) * smoothstep(1.0, 0.9, t);
}

#endif
