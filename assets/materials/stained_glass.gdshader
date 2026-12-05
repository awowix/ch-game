shader_type spatial;

// A rose window: petals and rings of coloured glass between dark lead cames.
// Drawn on a disc mesh whose flat faces lie in its local XZ plane.

uniform float radius = 2.35;
uniform float energy = 1.6;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	const vec3 GLASS[5] = vec3[5](
		vec3(0.13, 0.25, 0.78), vec3(0.72, 0.09, 0.16), vec3(0.95, 0.68, 0.16),
		vec3(0.46, 0.18, 0.66), vec3(0.10, 0.55, 0.42));
	vec2 p = local_position.xz / radius;
	float r = length(p);
	float a = atan(p.y, p.x) + PI;
	float petal_width = TAU / 16.0;
	float petal = floor(a / petal_width);
	float ring = floor(r * 4.0);
	int pick = int(mod(petal * 3.0 + ring * 2.0, 5.0));
	vec3 glass = GLASS[pick];
	float along = fract(a / petal_width);
	float lead = min(min(along, 1.0 - along) * r * 8.0, min(fract(r * 4.0), 1.0 - fract(r * 4.0)));
	float came = smoothstep(0.02, 0.09, lead);
	float shimmer = 0.85 + 0.15 * sin(petal * 1.7 + ring * 2.3);
	ALBEDO = mix(vec3(0.05), glass * 0.45, came);
	EMISSION = glass * energy * came * shimmer;
	ROUGHNESS = 0.3;
}
