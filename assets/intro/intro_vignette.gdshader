shader_type canvas_item;
// Soft dark frame around the screen.

uniform float strength : hint_range(0.0, 1.0) = 0.6;
uniform vec4 tint : source_color = vec4(0.01, 0.02, 0.05, 1.0);

void fragment() {
	vec2 offset = (UV - 0.5) * vec2(1.0, 0.85);
	float shade = smoothstep(0.32, 0.78, length(offset) * 1.25);
	COLOR = vec4(tint.rgb, shade * strength);
}
