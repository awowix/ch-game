shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

varying vec3 carved;

void vertex() {
	carved = VERTEX;
}

void fragment() {
	vec3 p = carved * 15.0;
	float grain = abs(sin(p.y + sin(p.x * 0.68 + p.z * 1.08) * 2.25 + sin(p.z * 0.42) * 2.0));
	float branch = abs(sin(p.z * 1.6 + sin(p.y * 0.65 + p.x) * 1.7));
	float seam = smoothstep(0.95, 1.0, grain) * smoothstep(0.37, 0.9, branch);
	float pulse = sin(TIME * 7.0 + p.y) * 0.22 + 0.78;
	ALBEDO = mix(vec3(0.95,0.12,0.04),vec3(1.0,0.57,0.17),seam);
	ALPHA = seam * pulse * 0.70;
}
