shader_type spatial;
//Pixel model props: atlas texel per model unit through the rect wrap, prop face shade, nation dim and rim, sway.
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

global uniform sampler2D map_prop_atlas : filter_nearest;
global uniform sampler2D map_prop_light : filter_nearest;
global uniform sampler2D map_light_map : filter_nearest;
//World units of sway at the model top.
uniform float sway_amp = 1.5;
uniform float rim_r = 0.0;
//Mirrors MapConst.SETTLEMENT_TINT; used as the hover tint for settlements without a nation.
uniform vec4 settlement_tint : source_color = vec4(0.949, 0.549, 0.157, 1.0);

const int KIND_SETTLEMENT = 1;
//Face codes 0 top, 1 s, 2 w, 3 e, 4 n, 5 rs.
const float PROP_SHADE[6] = float[6](1.0, 0.9, 0.96, 0.76, 0.82, 0.98);

varying flat vec4 v_tag;
//Atlas rect in texels: x, y origin, z width, w height.
varying flat vec4 v_rect;
//Image px of the vertex for the crater test.
varying vec2 v_img;
varying float v_wy;

void vertex() {
	vec4 tag = decode_tag(CUSTOM0);
	v_tag = tag;
	v_rect = CUSTOM1;
	v_img = VERTEX.xz + MAP_PAD;
	v_wy = VERTEX.y;
	VERTEX.y += prop_flat_delta(VERTEX) + lift_offset(tag);
	float sway = float(int(tag.w) >> 4);
	VERTEX.x += sway / 15.0 * map_wind * sway_amp * UV2.x * sin(TIME * 1.3 + UV2.y);
}

void fragment() {
	ivec2 sz = max(ivec2(v_rect.zw + 0.5), ivec2(1));
	ivec2 c = ((ivec2(floor(UV)) % sz) + sz) % sz;
	ivec2 tx = ivec2(v_rect.xy + 0.5) + ivec2(c.x, sz.y - 1 - c.y);
	vec4 col = texelFetch(map_prop_atlas, tx, 0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA = col.a;
	int nation = tag_nation(v_tag);
	vec3 rgb = col.rgb * COLOR.rgb * PROP_SHADE[clamp(tag_face(v_tag), 0, 5)];
	rgb *= 1.0 - MAP_DIM * nation_dim(nation);
	vec3 rim = texelFetch(map_nation_rim, ivec2(clamp(nation, 0, 255), 0), 0).rgb;
	rgb = mix(rgb, rim, rim_r * group_state(KIND_NATION, nation).r);
	if (int(v_tag.y) == KIND_SETTLEMENT) {
		float sh = group_state(KIND_SETTLEMENT, int(v_tag.z)).r;
		vec3 hc = nation == 0 ? settlement_tint.rgb : rim;
		rgb = mix(rgb, hc, 0.42 * sh) * mix(1.0, 1.12, sh);
	}
	vec4 lt = texelFetch(map_prop_light, tx, 0);
	vec4 lm = texelFetch(map_light_map, clamp_texel(ivec2(floor(v_img * 0.5)), textureSize(map_light_map, 0)), 0);
	bool lit = lt.r > 0.5 && lt.a > 0.5 && !glow_blocked(v_img, v_tag) && lm.g < 0.998;
	vec3 base = lit ? light_emissive(rgb, nation) : day_night(rgb);
	ALBEDO = srgb_to_linear(prop_pool(base, torch_pool(lm, v_wy), tag_face(v_tag), nation));
}
