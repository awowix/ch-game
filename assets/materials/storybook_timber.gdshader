shader_type spatial;

uniform vec4 wood_tone : source_color = vec4(0.34, 0.25, 0.21, 1.0);
uniform vec3 grain_direction = vec3(0.0, 1.0, 0.0);
varying vec3 board_position;

void vertex() {
	board_position = VERTEX;
}

void fragment() {
	float along = dot(board_position, grain_direction);
	vec3 across = board_position - along * grain_direction;
	float width = dot(across, vec3(1.0, 0.93, 0.87));
	float bend = sin(along * 4.8 + width * 3.0) * 0.7;
	float fibers = sin(width * 115.0 + bend + sin(along * 12.0) * 0.22);
	float rings = sin(width * 31.0 + bend * 0.6);
	float dark_grain = smoothstep(0.6, 1.0, fibers * 0.7 + rings * 0.3);
	ALBEDO = wood_tone.rgb * (0.91 + 0.1 * rings - dark_grain * 0.15);
	ROUGHNESS = 0.85 - dark_grain * 0.09;
}
