shader_type canvas_item;
render_mode unshaded;

uniform vec4 cut_color : source_color = vec4(1.0);

void fragment() {
	float intensity = max(COLOR.r, max(COLOR.g, COLOR.b));
	vec3 body = cut_color.rgb * (0.25 + intensity * 0.75);
	COLOR.rgb = mix(body, vec3(1.0), smoothstep(0.76, 1.0, intensity) * 0.75);
}
