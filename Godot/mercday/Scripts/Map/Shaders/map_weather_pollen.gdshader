shader_type spatial;
//Pollen motes: small soft dots that sink slowly, sway and drift with the wind just over the ground, each twinkling as
//it turns in the light. A pale warm yellow core sits in a thin dark amber ring inside a faint pale halo, so a mote
//reads by its brightness and its ring over yellow grass as well as over green.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_weather_precip.gdshaderinc"

uniform vec3 core_tint = vec3(1.0, 0.96, 0.66);
uniform vec3 ring_tint = vec3(0.5, 0.33, 0.04);
uniform vec3 halo_tint = vec3(1.0, 0.94, 0.7);
//Outer radius share of the core and of the ring; the halo fills the rest of the quad.
const vec2 POLLEN_BANDS = vec2(0.34, 0.5);
//Halo alpha at the ring and the ring alpha.
const vec2 POLLEN_EDGE_ALPHA = vec2(0.35, 0.8);
//0..1 pollen amount of the shown look.
uniform float amount = 1.0;

varying float v_phase;

void vertex() {
	vec2 img;
	vec2 wrap;
	float fall;
	float near;
	float keep;
	VERTEX = precip_vertex(VERTEX, INSTANCE_CUSTOM, TIME, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE,
		false, INSTANCE_ID, img, wrap, fall, near, keep);
	v_img = img;
	v_wrap = wrap;
	v_fall = fall;
	v_near = near;
	v_keep = keep;
	v_phase = INSTANCE_CUSTOM.w * 40.0;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float twinkle = 0.5 + 0.5 * sin(TIME * 2.2 + v_phase);
	float core = smoothstep(POLLEN_BANDS.x + 0.06, POLLEN_BANDS.x - 0.06, r);
	float ring = smoothstep(POLLEN_BANDS.y + 0.08, POLLEN_BANDS.y, r) * (1.0 - core);
	float halo = smoothstep(1.0, POLLEN_BANDS.y, r) * (1.0 - core - ring);
	float a = core + ring * POLLEN_EDGE_ALPHA.y + halo * POLLEN_EDGE_ALPHA.x;
	a *= mix(0.85, 1.0, amount) * (0.8 + 0.2 * twinkle);
	a *= precip_wrap_fade(v_wrap) * precip_fall_fade(v_fall) * v_near * v_keep * (1.0 - edge_fade(v_img));
	vec3 tint = core_tint * core + ring_tint * ring + halo_tint * halo;
	tint /= max(core + ring + halo, 0.001);
	ALBEDO = srgb_to_linear(min(day_night(tint) * (1.0 + 0.15 * twinkle * core), vec3(1.0)));
	ALPHA = clamp(a, 0.0, 1.0);
}
