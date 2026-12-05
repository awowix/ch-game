shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

varying vec3 object_position;

void vertex() {
	object_position = VERTEX;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float line = abs(sin(object_position.y * 53.0 + sin(object_position.x * 27.0) * 2.8));
	float patches = smoothstep(0.24, 0.91, sin(object_position.z * 21.0 + object_position.y * 13.0));
	ALBEDO = mix(vec3(0.19, 0.64, 0.95), vec3(0.70, 0.91, 1.0), rim);
	ALPHA = rim * 0.50 + smoothstep(0.94, 1.0, line) * patches * 0.15;
}
