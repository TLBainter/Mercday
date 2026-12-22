shader_type spatial;
//Ground cover and sea ice MultiMesh: kit colour factor and mode, instance base colour, nation lift and dim, day and night,
//merc camp light.
//INSTANCE_CUSTOM.a is nation byte + 256 * slot; slot > 0 reads each vertex position and colour from kit_table row
//slot - 1 (GroundKitTable), slot 0 draws the mesh as it is.
render_mode unshaded, cull_disabled;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

varying flat vec4 v_tag;
varying flat vec3 v_base;
varying flat vec2 v_xz;

uniform sampler2D kit_table : filter_nearest;

void vertex() {
	v_base = INSTANCE_CUSTOM.rgb;
	int tagged = int(INSTANCE_CUSTOM.a + 0.5);
	int slot = tagged >> 8;
	if (slot > 0) {
		ivec2 at = ivec2(VERTEX_ID * 2, slot - 1);
		VERTEX = texelFetch(kit_table, at, 0).xyz;
		COLOR = texelFetch(kit_table, at + ivec2(1, 0), 0);
	}
	int raw = tagged & 255;
	int nation = raw & NATION_MASK;
	v_tag = vec4(float(raw), float(KIND_NATION), float(nation), 0.0);
	v_xz = MODEL_MATRIX[3].xz;
	vec3 m0 = MODEL_MATRIX[0].xyz;
	vec3 m1 = MODEL_MATRIX[1].xyz;
	vec3 m2 = MODEL_MATRIX[2].xyz;
	float dl = prop_flat_delta(MODEL_MATRIX[3].xyz) + ground_lift(v_xz + MAP_PAD);
	float d = dl - planet_drop(v_xz);
	vec3 o = mat3(MODEL_MATRIX) * VERTEX;
	VERTEX.y += d * m1.y / max(dot(m1, m1), 1e-8);
	VERTEX += to_model(planet_tilt(o, v_xz) - o + planet_lean_y(MODEL_MATRIX[3].y + dl, v_xz), m0, m1, m2);
}

void fragment() {
	if (stream_dither(FRAGCOORD.xy, map_fade)) {
		discard;
	}
	vec3 cf = COLOR.rgb * 2.0;
	int md = int(COLOR.a * 2.0 + 0.5);
	vec3 col;
	if (md == 1) {
		col = cf;
	} else if (md == 2) {
		float gr = (v_base.r + v_base.g + v_base.b) / 3.0;
		col = min((v_base * 0.6 + gr * 0.4) * cf, vec3(1.0));
	} else {
		col = min(v_base * cf, vec3(1.0));
	}
	col *= 1.0 - MAP_DIM * nation_dim(tag_nation(v_tag));
	vec2 img = v_xz + MAP_PAD;
	vec3 lit = light_pool(day_night_at(col, img), camp_pool(img), tag_nation(v_tag));
	ALBEDO = srgb_to_linear(mix(lit, sky_horizon_srgb(), edge_fade(img)));
}
