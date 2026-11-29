shader_type canvas_item;
render_mode unshaded;

uniform vec2 dash_direction = vec2(1.0, 0.0);
uniform float age = 0.0;
uniform float lifetime = 2.0;
uniform float phase = 0.0;
uniform vec4 outer_color : source_color = vec4(0.91, 0.27, 0.10, 1.0);
uniform vec4 inner_color : source_color = vec4(1.0, 0.79, 0.29, 1.0);
uniform vec4 ember_color : source_color = vec4(0.58, 0.16, 0.12, 1.0);

float hash_cell(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 unit = fract(p);
	unit = unit * unit * (3.0 - 2.0 * unit);
	return mix(
		mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), unit.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0)), unit.x),
		unit.y
	);
}

void fragment() {
	// One logical pixel per unit, with the foot of the flames at (0, 0).
	vec2 pixel = floor(UV * vec2(26.0, 25.0)) + 0.5 - vec2(13.0, 18.0);
	float time = floor(age * 18.0) / 18.0;
	float cooling = smoothstep(0.28, 0.93, age / lifetime);
	float extinguish = 1.0 - smoothstep(0.86, 1.0, age / lifetime);
	// Two different upward scroll rates break up the tapered mask into flat tones.
	float slow = value_noise(vec2(pixel.x * 0.21 + phase, pixel.y * 0.23 + time * 4.1));
	float fast = value_noise(vec2(pixel.x * 0.39 - phase, pixel.y * 0.36 + time * 7.0));
	float variation = hash_cell(vec2(floor(phase * 9.0), 21.0));
	float height = mix((13.0 + dash_direction.y * 1.8) * mix(0.77, 1.17, variation), 5.0, cooling);
	float lifted = max(0.0, -pixel.y / height);
	float taper = min(lifted, 1.0);
	float lean = (-dash_direction.x * (2.4 + taper * 2.0) + (slow - fast) * 3.1) * taper;
	float flame_x = pixel.x - lean;
	float width = mix(6.5, 2.1, taper) + sin(taper * PI) * 0.7;
	float side = mix(-1.0, 1.0, step(0.5, variation));
	float body = 1.0 - abs(flame_x + side * 0.8) / width - lifted * 0.48;
	float tongue = 0.88 - abs(flame_x - side * (4.2 - lifted * 2.5)) / 3.3 - lifted * 0.91;
	float field = max(body, tongue) * (0.38 + slow * 0.52 + fast * 0.42);
	float flame = step(0.25 + cooling * 0.13, field) * step(lifted, 1.0) * step(pixel.y, 2.0);
	vec3 fire_color = mix(outer_color.rgb, inner_color.rgb, step(0.64, field));
	fire_color = mix(fire_color, ember_color.rgb, cooling * 0.67);

	vec2 ground = vec2(pixel.x, pixel.y * 1.75);
	vec2 forward = normalize(vec2(dash_direction.x, dash_direction.y * 1.75));
	vec2 across = vec2(-forward.y, forward.x);
	vec2 oval = vec2(dot(ground, forward) / 11.0, dot(ground, across) / 7.3);
	float foot = step(dot(oval, oval) + (slow - 0.5) * 0.52, 1.0);
	vec3 ground_color = mix(ember_color.rgb * 0.64, ember_color.rgb, step(0.58, fast));
	float ground_alpha = foot * mix(0.58, 0.38, cooling);
	COLOR = vec4(mix(ground_color, fire_color, flame), max(ground_alpha, flame) * extinguish);
}
