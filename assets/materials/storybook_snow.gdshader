shader_type spatial;

uniform vec4 snow : source_color = vec4(0.75, 0.82, 0.87, 1.0);
uniform vec4 packed_snow : source_color = vec4(0.45, 0.54, 0.61, 1.0);
uniform float lane_width = 2.25;
uniform float winding = 3.0;
uniform float vertex_tint = 0.0;
varying vec3 world;

float snow_grain(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * 0.1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 field = world.xz;
	float ripples = sin(field.x * 1.43 + cos(field.y * 1.72)) * sin(field.y * 1.23);
	vec2 grain_cell = floor(field * 6.0);
	float speckle = snow_grain(grain_cell) - 0.5;
	float lane = abs(field.x - winding * sin((field.y + 6.0) * 0.12));
	float compacted = 1.0 - smoothstep(lane_width - 0.55, lane_width + 1.15, lane + ripples * 0.39);
	float drifts = sin(field.y * 0.57 + field.x * 0.6);
	float dust = (0.04 * drifts + 0.042 * ripples + 0.025 * speckle) * (1.0 - 0.65 * compacted);
	vec3 ground_color = mix(snow.rgb, packed_snow.rgb, compacted * 0.52);
	ALBEDO = mix(ground_color, COLOR.rgb, vertex_tint) * (0.92 + dust);
	vec3 ripple_normal = vec3(0.052 * cos(field.x * 1.41 + field.y * 0.44), 0.0, 0.042 * cos(field.y * 1.21));
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * ripple_normal * (1.0 - compacted * 0.7));
	ROUGHNESS = mix(0.92 + 0.035 * speckle, 0.69, compacted);
	SPECULAR = 0.22;
}
