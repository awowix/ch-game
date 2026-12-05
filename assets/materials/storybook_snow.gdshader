shader_type spatial;

uniform vec4 snow : source_color = vec4(0.75, 0.82, 0.87, 1.0);
uniform vec4 packed_snow : source_color = vec4(0.45, 0.54, 0.61, 1.0);
uniform float lane_width = 2.25;
uniform float winding = 3.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 field = world.xz;
	float ripples = sin(field.x * 1.43 + cos(field.y * 1.72)) * sin(field.y * 1.23);
	vec2 grain_cell = floor(field * 6.0);
	float grain_seed = fract(sin(dot(grain_cell, vec2(17.11, 39.77))) * 9258.412);
	float speckle = (grain_seed - 0.5) * 0.35;
	float lane = abs(field.x - winding * sin((field.y + 6.0) * 0.12));
	float compacted = 1.0 - smoothstep(lane_width - 0.55, lane_width + 1.15, lane + ripples * 0.39);
	ALBEDO = mix(snow.rgb, packed_snow.rgb, compacted * 0.55) * (0.96 + 0.055 * ripples + 0.018 * speckle);
	ROUGHNESS = mix(0.94, 0.72, compacted);
}
