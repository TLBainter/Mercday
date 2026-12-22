shader_type spatial;
//Roaming low cloud puffs over Cyfrolaef, drawn into the mist viewport beside the volume so the blit cuts them into
//the same blocks and levels. One unit box per instance, stretched over a flattened ellipsoid of Cloud Size across that
//rides low over the broad ground and drifts puff_drift px per s along its heading.
//Each pixel meets the ellipsoid from the back faces and marches PUFF_STEPS steps through it above the block ground,
//the shape warped by slow noise, pulled into seeded lobes and frayed into block clusters at the shell, thinned where
//no mist or spill over land lies under it, gone over water and near a wall, and cut off under Wall Height over the
//ground; the march ends where the ray meets the ground. Each puff is a near-black plume body with a purple rim of
//uneven glow where the ray only grazes it, its edge cut crisp, so it stands apart from the mist under it. The puff
//eases in and out over PUFF_FADE of its life. INSTANCE_CUSTOM: x spawn time (shader TIME), y life in s, z seed 0..1,
//w heading as a share of a turn in image px.
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

#include "res://Scripts/Map/Shaders/map_cyf_common.gdshaderinc"

uniform float puff_drift = 5.0;

const int PUFF_STEPS = 5;
//Share of the life each fade spans, as MapCyfrolaefPuffs.FADE_SHARE.
const float PUFF_FADE = 0.25;
//Height and width radius shares of Cloud Size, and the centre lift over the ground as a share of the height radius.
const vec2 PUFF_RAD = vec2(0.2, 1.1);
const float PUFF_LIFT = 0.6;
const float PUFF_ALPHA = 0.6;
//Core depth range over which the rim gives way to the dark body, the body's share of the shadow tint, and the rim glow
//gain over the glow colour.
const vec2 PUFF_CORE = vec2(0.06, 0.3);
const float PUFF_BODY = 0.55;
const float PUFF_RIM = 0.7;
//Width of the density ramp inside the noisy shell, so the edge reads crisp.
const float PUFF_EDGE = 0.12;
const float PUFF_EXTINCTION = 0.6;
//Billow noise period in image px.
const float PUFF_NOISE_PX = 90.0;
//Outline warp as a share of the radius, the outline radius share at a lobe valley and crest, and the lobe count range.
const float PUFF_WARP = 0.18;
const vec2 PUFF_LOBE = vec2(0.64, 0.86);
const vec2 PUFF_LOBES = vec2(3.0, 3.0);
//Cell period in image px that frays the outline into block clusters, and how deep the fraying cuts into the shell.
const float PUFF_CELL_PX = 120.0;
const vec2 PUFF_FRAY = vec2(0.32, 0.3);
//Rim brightness span over its noise, and that noise's period in image px.
const vec2 PUFF_RIM_SPAN = vec2(0.35, 1.4);
const float PUFF_RIM_PX = 34.0;

varying vec3 v_centre;
varying vec3 v_rad;
varying vec3 v_world;
varying float v_life_a;

void vertex() {
	float age = TIME - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.z;
	float u = life > 0.0 ? age / life : -1.0;
	v_life_a = u >= 0.0 && u <= 1.0 ? smoothstep(0.0, PUFF_FADE, u) * (1.0 - smoothstep(1.0 - PUFF_FADE, 1.0, u)) : 0.0;
	float head = INSTANCE_CUSTOM.w * TAU;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 c = MODEL_MATRIX[3].xyz;
	c.xz += vec2(cos(head), sin(head)) * puff_drift * max(age, 0.0);
	v_img = c.xz + MAP_PAD;
	v_rad = vec3(size * PUFF_RAD.y, size * PUFF_RAD.x, size * PUFF_RAD.y);
	c.y = max(cyf_ground_at(v_img).y, cyf_coast.w) + v_rad.y * PUFF_LIFT;
	c = planet_place(c);
	v_centre = c;
	v_world = c + VERTEX * 2.0 * v_rad;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(v_world, 1.0));
	if (v_life_a <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = normalize(v_world - eye);
	vec3 o = (eye - v_centre) / v_rad;
	vec3 d = dir / v_rad;
	float qa = dot(d, d);
	float qb = dot(o, d);
	float disc = qb * qb - qa * (dot(o, o) - 1.0);
	if (disc <= 0.0 || fade * v_life_a <= 0.001) {
		discard;
	}
	float sq = sqrt(disc);
	float t0 = max((-qb - sq) / qa, 0.0);
	float t1 = (-qb + sq) / qa;
	float dt = (t1 - t0) / float(PUFF_STEPS);
	float trans = 1.0;
	float core = 0.0;
	vec3 sum_pos = vec3(0.0);
	float t = TIME * 0.03;
	float lobes = PUFF_LOBES.x + floor(v_seed * PUFF_LOBES.y);
	float ph = v_seed * TAU * 7.0;
	for (int i = 0; i < PUFF_STEPS; i++) {
		vec3 p = eye + dir * (t0 + (float(i) + 0.5) * dt);
		vec3 pu = planet_unplace(p);
		vec2 img = pu.xz + MAP_PAD;
		float h = pu.y - cyf_block_y(img);
		if (h <= 0.0) {
			break;
		}
		vec4 m = cyf_mask_at(img);
		float there = max(smoothstep(0.0, 24.0, m.r) * cyf_wall_hold(m.b), cyf_land(img) ? cyf_spill_at(img) : 0.0)
			* (1.0 - smoothstep(cyf_wall.y * 0.6, cyf_wall.y, h));
		if (there <= 0.01) {
			continue;
		}
		vec3 q = (p - v_centre) / v_rad;
		vec3 np = vec3(img.x, pu.y * CYF_NOISE_RISE * 0.5, img.y) / PUFF_NOISE_PX + vec3(v_seed * 7.0, t, t * 0.7);
		float n = texture(cyf_noise, np).r * 0.7 + texture(cyf_noise, np * 2.3 + 0.41).r * 0.3;
		vec3 wp = vec3(q.xz * 1.3 + v_seed * vec2(11.0, 5.0), t);
		vec2 qw = q.xz + (vec2(texture(cyf_noise, wp).r, texture(cyf_noise, wp + 0.37).r) - 0.5) * (2.0 * PUFF_WARP);
		float ang = atan(qw.y, qw.x);
		float lobe = 0.5 + 0.3 * sin(lobes * ang + ph) + 0.2 * sin((lobes + 2.0) * ang - ph * 1.7);
		float rr = mix(PUFF_LOBE.x, PUFF_LOBE.y, lobe);
		float shape = 1.0 - dot(qw, qw) / (rr * rr) - q.y * q.y - (1.0 - n) * 0.5;
		float cell = texture(cyf_cells, vec3(img / PUFF_CELL_PX, v_seed * 9.0 + t)).r;
		float inside = shape - cell * PUFF_FRAY.x * (1.0 - smoothstep(0.0, PUFF_FRAY.y, shape));
		float dens = smoothstep(0.0, PUFF_EDGE, inside) * there * smoothstep(0.0, 3.0, h);
		float a_s = 1.0 - exp(-dens * PUFF_EXTINCTION * dt);
		float w = trans * a_s;
		core = max(core, shape * there);
		sum_pos += w * vec3(img, h);
		trans *= 1.0 - a_s;
	}
	float cover = 1.0 - trans;
	float a = cover * PUFF_ALPHA * v_life_a * fade;
	if (a <= 0.002) {
		discard;
	}
	vec3 pos = sum_pos / cover;
	vec3 cf = cyf_colour_at(pos.xy, pos.z, TIME);
	vec3 body = cyf_graded(cyf_shadow, v_img) * PUFF_BODY * mix(0.7, 1.4, cf.x);
	float rn = texture(cyf_noise, vec3(pos.xy / PUFF_RIM_PX, v_seed * 3.0 + t)).r;
	float rg = clamp((rn - 0.5) * 2.5 + 0.5, 0.0, 1.0);
	vec3 rim = cyf_graded(cyf_glow, v_img) * PUFF_RIM * mix(0.8, 1.15, cf.y) * mix(PUFF_RIM_SPAN.x, PUFF_RIM_SPAN.y, rg);
	vec3 c = mix(rim, body, smoothstep(PUFF_CORE.x, PUFF_CORE.y * mix(0.5, 1.5, rg), core));
	c += cyf_glow * (0.25 * cyf_colour_glow(cf)) + cyf_flash(v_img) * 0.5;
	ALBEDO = srgb_to_linear(clamp(c, vec3(0.0), vec3(1.0)));
	ALPHA = clamp(a, 0.0, 1.0);
}
