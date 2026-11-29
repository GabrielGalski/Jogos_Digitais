shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;

void fragment() {
	vec2 s = SCREEN_PIXEL_SIZE * vec2(3.5);
	vec3 c = texture(screen, SCREEN_UV).rgb * 4.0;
	c += texture(screen, SCREEN_UV + vec2(s.x, 0.0)).rgb * 2.0;
	c += texture(screen, SCREEN_UV - vec2(s.x, 0.0)).rgb * 2.0;
	c += texture(screen, SCREEN_UV + vec2(0.0, s.y)).rgb * 2.0;
	c += texture(screen, SCREEN_UV - vec2(0.0, s.y)).rgb * 2.0;
	c += texture(screen, SCREEN_UV + s).rgb;
	c += texture(screen, SCREEN_UV - s).rgb;
	c += texture(screen, SCREEN_UV + vec2(s.x, -s.y)).rgb;
	c += texture(screen, SCREEN_UV + vec2(-s.x, s.y)).rgb;
	COLOR = vec4(c * (0.62 / 16.0), 1.0);
}
