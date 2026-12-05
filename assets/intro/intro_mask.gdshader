shader_type canvas_item;
// Reveals the image through a grayscale mask: dark parts of the mask appear first.
// With use_mask off it is a plain fade. A frosty rim glows along the moving edge.

uniform sampler2D mask : hint_default_white, filter_linear;
uniform float progress : hint_range(0.0, 1.0) = 1.0;
uniform float softness : hint_range(0.01, 0.5) = 0.12;
uniform bool use_mask = false;
uniform vec4 edge_color : source_color = vec4(0.86, 0.93, 1.0, 1.0);

void fragment() {
	vec4 color = texture(TEXTURE, UV) * COLOR;
	if (!use_mask) {
		COLOR = vec4(color.rgb, color.a * progress);
	} else {
		float m = texture(mask, UV).r;
		float edge_at = progress * (1.0 + softness);
		float reveal = 1.0 - smoothstep(edge_at - softness, edge_at, m);
		float rim = reveal * (1.0 - reveal) * 4.0;
		COLOR = vec4(mix(color.rgb, edge_color.rgb, rim * 0.85), color.a * clamp(reveal + rim * 0.5, 0.0, 1.0));
	}
}
