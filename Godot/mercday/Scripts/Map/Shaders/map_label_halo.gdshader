shader_type canvas_item;

//One texel of ink around every glyph and chip in the label viewport; the Label outline leaves most outer edges bare.
//The ring turns white next to a white outline (a hovered nation); pure white text only sits inside chips.
uniform vec4 ink : source_color = vec4(0.0392, 0.0588, 0.1098, 1.0);

//Placement dim; labels are screen space, so the whole layer darkens with the map outside the building areas.
global uniform float map_guild_dim;
const float GUILD_DIM_MUL = 0.38;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec4 best = vec4(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec4 s = texture(TEXTURE, UV + vec2(float(x), float(y)) * TEXTURE_PIXEL_SIZE);
			best = s.a > best.a ? s : best;
		}
	}
	vec3 ring = all(greaterThan(best.rgb, vec3(0.97))) ? vec3(1.0) : ink.rgb;
	COLOR = c.a > 0.0 ? c : vec4(ring, best.a * ink.a);
	COLOR.rgb *= mix(1.0, GUILD_DIM_MUL, map_guild_dim);
}
