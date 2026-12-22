shader_type spatial;
//Screen glow of a lightning strike drawn over everything: the core colour at the strike's screen position falling off
//to the saturated falloff colour and to nothing past its screen radius, blended toward rather than added so it never
//clips to white. Off screen strikes glow at the nearest frame edge at a lower weight.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

#include "res://Scripts/Map/Shaders/map_sky_common.gdshaderinc"

//Screen share at full flash.
uniform float strength = 0.3;
//xy centre screen uv, z radius in screen heights, w weight 0..1.
uniform vec4 glow = vec4(0.5, 0.5, 0.5, 0.0);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float k = clamp(map_flash.a, 0.0, 1.5) * clamp(glow.w, 0.0, 1.0);
	float aspect = VIEWPORT_SIZE.x / max(VIEWPORT_SIZE.y, 1.0);
	float d = length((SCREEN_UV - glow.xy) * vec2(aspect, 1.0)) / max(glow.z, 0.001);
	float core = 1.0 - smoothstep(0.0, 1.0, d);
	float reach = 1.0 - smoothstep(0.5, 1.5, d);
	vec3 c = mix(flash_falloff(map_flash.rgb), clamp(map_flash.rgb, 0.0, 1.0), core);
	ALBEDO = srgb_to_linear(c);
	ALPHA = clamp(strength * k * mix(0.6, 1.0, core) * reach, 0.0, 0.6);
}
