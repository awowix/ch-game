shader_type spatial;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

float stone_hash(vec2 cell) {
	vec3 h = fract(vec3(cell.xyx) * 0.1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	vec2 p = abs(world_normal.y) > 0.55 ? world_position.xz : vec2(world_position.x + world_position.z, world_position.y);
	vec2 courses = p * vec2(0.8, 1.1);
	courses.x += mod(floor(courses.y), 2.0) * 0.5;
	vec2 edge = min(fract(courses), 1.0 - fract(courses));
	float seam = smoothstep(0.014, 0.043, min(edge.x, edge.y));
	float rock = stone_hash(floor(courses));
	float grain = stone_hash(floor(p * 49.0));
	vec3 slate = mix(vec3(0.235, 0.242, 0.266), vec3(0.39, 0.361, 0.337), rock);
	ALBEDO = mix(vec3(0.135, 0.138, 0.149), slate * (0.91 + 0.15 * grain), seam);
	ROUGHNESS = 0.88;
}
