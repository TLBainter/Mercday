shader_type spatial;
//Fire cards: 4-frame strip of the prop atlas, shown only at night; frames step with map_anim_frame.
render_mode unshaded, cull_disabled, depth_draw_opaque;
#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"
global uniform sampler2D map_prop_atlas : filter_nearest;
const ivec2 FIRE_ORIGIN = ivec2(31, 0);
const int MAP_FIRE_W = 5;
const int MAP_FIRE_H = 8;
const int MAP_FIRE_FRAMES = 4;
varying flat vec4 v_tag;

void vertex() {
	vec4 tag = decode_tag(INSTANCE_CUSTOM);
	v_tag = tag;
	VERTEX.y += prop_flat_delta(MODEL_MATRIX[3].xyz) + lift_offset(tag);
}

void fragment() {
	if (map_night < 0.5) {
		discard;
	}
	int f = (map_anim_frame + int(v_tag.w)) % MAP_FIRE_FRAMES;
	ivec2 c = ivec2(min(int(UV.x * float(MAP_FIRE_W)), MAP_FIRE_W - 1),
		min(int(UV.y * float(MAP_FIRE_H)), MAP_FIRE_H - 1));
	vec4 col = texelFetch(map_prop_atlas, FIRE_ORIGIN + ivec2(f * MAP_FIRE_W + c.x, c.y), 0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA = col.a;
	ALBEDO = srgb_to_linear(col.rgb);
}
