uniform bool clouds_enabled = true;
uniform float cloud_elapsed = 0.0;
uniform vec2 cloud_velocity = vec2(7.0, 1.5);
uniform float cloud_scale = 96.0;
uniform float shadow_strength = 0.08;

float cloud_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float cloud_value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 smooth_f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cloud_hash(cell), cloud_hash(cell + vec2(1.0, 0.0)), smooth_f.x),
		mix(cloud_hash(cell + vec2(0.0, 1.0)), cloud_hash(cell + vec2(1.0)), smooth_f.x), smooth_f.y);
}

float ground_cloud_light(vec2 world_position) {
	if (!clouds_enabled) {
		return 1.0;
	}
	vec2 sample_world = floor(world_position / 2.0) * 2.0 - cloud_velocity * cloud_elapsed;
	vec2 p = (sample_world + vec2(35.0, 81.0)) / cloud_scale;
	float cloud = cloud_value_noise(p * vec2(0.75, 1.15)) * 0.78 + cloud_value_noise(p * 2.1 + 19.0) * 0.22;
	return cloud > 0.72 ? 1.0 - shadow_strength : 1.0;
}
