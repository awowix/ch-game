shader_type spatial;
render_mode cull_back, blend_mix, depth_prepass_alpha;

uniform vec4 frost_color : source_color = vec4(0.22, 0.72, 1.0, 1.0);
uniform float charge : hint_range(0.0, 2.0) = 1.0;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);
	float bands = sin(local_position.y * 33.0 + local_position.x * 17.0) * 0.5 + 0.5;
	float grain = sin(dot(local_position, vec3(42.0, 57.0, -36.0))) * cos(local_position.y * 49.0);
	float veins = smoothstep(0.75, 0.98, abs(grain)) * 0.26;
	vec3 ice = mix(frost_color.rgb, vec3(0.86, 0.96, 1.0), clamp(rim + veins + bands * 0.22, 0.0, 1.0));
	ALBEDO = ice;
	ROUGHNESS = 0.23;
	METALLIC = 0.19;
	EMISSION = ice * (0.22 + 0.65 * rim + 0.24 * charge);
	ALPHA = 0.82 + 0.15 * rim;
}
