shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/terrain_scenery_grade.gdshaderinc"
#include "res://shaders/scenery_asset_palette.gdshaderinc"
#include "res://shaders/river_contour.gdshaderinc"
#include "res://shaders/ground_cloud_shadow.gdshaderinc"

varying vec2 world_position;
varying vec4 vertex_tint;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vertex_tint = COLOR;
}

void fragment() {
	vec4 soil = texture(TEXTURE, UV) * vertex_tint;
	if (river_contour_enabled) {
		vec2 bank = river_distance_at(world_position);
		float land = river_land_coverage(bank);
		soil.a *= river_ground_fill ? bank.y * land : mix(1.0, land, bank.y);
		if (soil.a < 0.001) { discard; }
	}
	// Grass and cliff tops share the exact solid ground colour. Preserve it
	// so decorative atlas backgrounds join the floor without darker patches.
	bool ground_background = (asset_palette == 1 || asset_palette == 5 || asset_palette == 6) && palette_match(soil.rgb, vec3(83.0, 48.0, 72.0));
	if (asset_palette != 4 && !ground_background) {
		soil.rgb = scenery_colour(asset_colour(soil.rgb));
	}
	soil.rgb *= ground_cloud_light(world_position);
	COLOR = soil;
}
