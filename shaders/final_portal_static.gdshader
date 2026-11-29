shader_type canvas_item;
render_mode unshaded;
uniform float elapsed = 0.0;
uniform float frames_per_second = 12.0;
varying vec4 vertex_tint;

void vertex() { vertex_tint = COLOR; }

float hash(vec2 value) { return fract(sin(dot(value, vec2(127.1,311.7))) * 43758.5453); }

void fragment() {
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	float frame = floor(elapsed * frames_per_second);
	float opening = step(0.5, texture(TEXTURE, UV).g);
	vec2 local = (pixel - vec2(95.5,46.0)) / vec2(25.5,25.0);
	float noise = hash(pixel + vec2(frame * 17.0,frame * -9.0));
	float drift = sin(local.x * 5.0 - frame * 0.24) * 0.16;
	float band = fract((local.y + local.x * 0.46 + drift) * 2.7 - frame * 0.075);
	float white = (1.0 - step(0.12, band)) * step(0.46, noise);
	// Strict white pixels or alpha zero: never a dark/opaque portal background.
	COLOR = vec4(1.0,1.0,1.0,opening * white) * vertex_tint;
}
