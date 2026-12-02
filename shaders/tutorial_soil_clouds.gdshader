shader_type canvas_item;

#include "res://shaders/ground_cloud_shadow.gdshaderinc"
varying vec2 world_position;
varying vec4 vertex_tint;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vertex_tint = COLOR;
}

void fragment() {
	vec4 original = texture(TEXTURE, UV);
	// Only the two light interior tiles. Dark trail, rims and void stay authored.
	ivec2 atlas_cell = ivec2(floor(UV * vec2(4.0, 3.0)));
	if (atlas_cell.y == 1 && (atlas_cell.x == 1 || atlas_cell.x == 2)) {
		original.rgb *= ground_cloud_light(world_position);
	}
	COLOR = original * vertex_tint;
}
