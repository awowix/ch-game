shader_type spatial;

// Ashlar masonry laid out in world space, so blocks stay the same size on every wall.
// Upward faces collect snow; towers (tower_radius > 0) wrap their courses around the axis.

uniform vec3 stone_light : source_color = vec3(0.56, 0.59, 0.65);
uniform vec3 stone_dark : source_color = vec3(0.37, 0.40, 0.47);
uniform vec3 mortar : source_color = vec3(0.23, 0.25, 0.30);
uniform vec3 snow : source_color = vec3(0.92, 0.95, 0.99);
uniform float block_width = 1.15;
uniform float block_height = 0.58;
uniform float snow_cover = 1.0;
uniform float tower_radius = 0.0;

varying vec3 world_position;
varying vec3 world_normal;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float block_hash(vec2 cell) {
	vec3 h = fract(vec3(cell.xyx) * 0.1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	vec3 facing = abs(world_normal);
	vec2 p;
	if (tower_radius > 0.0 && facing.y < 0.7) {
		p = vec2(atan(local_position.z, local_position.x) * tower_radius, world_position.y);
	} else if (facing.y > 0.7) {
		p = world_position.xz;
	} else if (facing.x > facing.z) {
		p = world_position.zy;
	} else {
		p = world_position.xy;
	}
	vec2 size = vec2(block_width, block_height);
	vec2 course = p / size;
	course.x += mod(floor(course.y), 2.0) * 0.5;
	vec2 inside = min(fract(course), 1.0 - fract(course)) * size;
	float seam = smoothstep(0.018, 0.055, min(inside.x, inside.y));
	float tone = block_hash(floor(course));
	float grain = block_hash(floor(p * 31.0));
	vec3 block = mix(stone_dark, stone_light, 0.12 + tone * 0.8) * (0.93 + grain * 0.1);
	// Damp, darker stone near the ground and weathered streaks running down the walls.
	block *= mix(0.80, 1.0, smoothstep(0.0, 3.2, world_position.y));
	block *= 0.95 + 0.05 * sin(p.x * 2.3 + block_hash(vec2(floor(p.x * 1.7), 3.0)) * 6.0);
	vec3 color = mix(mortar, block, seam);
	float cover = smoothstep(0.52, 0.86, world_normal.y) * snow_cover;
	ALBEDO = mix(color, snow, cover);
	ROUGHNESS = mix(0.9, 0.68, cover);
}
