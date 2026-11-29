shader_type canvas_item;
render_mode unshaded;

uniform bool owned = true;

void fragment() {
	vec4 card = texture(TEXTURE, UV);
	float gray = dot(card.rgb, vec3(0.2126, 0.7152, 0.0722));
	COLOR = owned ? card : vec4(vec3(gray * 0.72), card.a);
}
