shader_type canvas_item;

//Pulls every drawn colour toward its grey; amount 1 is fully grey. bright scales the result.
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float bright : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	float grey = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	COLOR.rgb = mix(COLOR.rgb, vec3(grey), amount) * bright;
}
