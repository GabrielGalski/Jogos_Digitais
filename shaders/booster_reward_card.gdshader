shader_type canvas_item;
render_mode unshaded;

uniform vec4 gold : source_color = vec4(1.0, 0.83, 0.36, 1.0);
uniform float energy = 0.0;
uniform float pulse = 0.0;
varying vec4 vertex_tint;

void vertex() {
	vertex_tint = COLOR;
}

void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	// Light only the golden pixels of the existing engraving on the card.
	float golden = step(0.75, pixel.r);
	float strength = clamp(energy + pulse * 0.28, 0.0, 1.0);
	vec3 lit = mix(gold.rgb * 0.82, mix(gold.rgb, vec3(1.0, 0.96, 0.80), 0.65),
		strength);
	vec2 p = TEXTURE_PIXEL_SIZE;
	float fringe = max(max(texture(TEXTURE, UV + vec2(p.x, 0.0)).r, texture(TEXTURE, UV - vec2(p.x, 0.0)).r),
		max(texture(TEXTURE, UV + vec2(0.0, p.y)).r, texture(TEXTURE, UV - vec2(0.0, p.y)).r));
	float halo = step(0.75, fringe) * (1.0 - pixel.a) * strength * 0.32;
	COLOR = vec4(mix(pixel.rgb, lit, max(golden, step(0.001, halo))), max(pixel.a, halo)) * vertex_tint;
}
