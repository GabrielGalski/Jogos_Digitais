extends Node
## Reuses Asterion's cloud layers and the two interior soil tiles.

const FAR: Texture2D = preload("res://assets/tiles/clouds/clouds_far.png")
const NEAR: Texture2D = preload("res://assets/tiles/clouds/clouds_near.png")
const SOIL_ATLAS: Texture2D = preload("res://assets/tiles/floor/floor_tileset2.png")
const SOIL: ShaderMaterial = preload("res://resources/visual/tutorial_soil_clouds.tres")
const AUTHORED_INTERIORS: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 3)]

var _material: ShaderMaterial
var _elapsed: float = 0.0


func configure(map_root: Node2D, authored_atlas: Texture2D) -> void:
	_add_clouds("FarClouds", FAR, 0.18, -5.0, -40)
	_add_clouds("NearClouds", NEAR, 0.42, -12.0, -30)
	_material = SOIL.duplicate() as ShaderMaterial
	var atlas: TileSetAtlasSource = TileSetAtlasSource.new()
	atlas.texture = SOIL_ATLAS
	atlas.texture_region_size = Vector2i(16, 16)
	atlas.use_texture_padding = false
	atlas.create_tile(Vector2i(1, 1))
	atlas.create_tile(Vector2i(2, 1))
	var soil_tiles: TileSet = TileSet.new()
	soil_tiles.tile_size = Vector2i(16, 16)
	var soil_id: int = soil_tiles.add_source(atlas)
	for node: Node in map_root.get_children():
		var original: TileMapLayer = node as TileMapLayer
		if original == null or not String(original.name).begins_with("Floor_"):
			continue
		var interior: TileMapLayer = TileMapLayer.new()
		interior.tile_set = soil_tiles
		interior.material = _material
		interior.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		interior.position = original.position
		interior.z_index = original.z_index
		interior.collision_enabled = false
		interior.navigation_enabled = false
		for cell: Vector2i in original.get_used_cells():
			if original.get_cell_atlas_coords(cell) not in AUTHORED_INTERIORS:
				continue
			var source: TileSetAtlasSource = original.tile_set.get_source(original.get_cell_source_id(cell)) as TileSetAtlasSource
			if source == null or source.texture != authored_atlas:
				continue
			var has_pebble: bool = posmod(hash(cell), 7) == 0
			interior.set_cell(cell, soil_id, Vector2i(2 if has_pebble else 1, 1))
			original.erase_cell(cell)
		if interior.get_used_cells().is_empty():
			interior.free()
		else:
			interior.name = "GhostSoil_" + String(original.name)
			map_root.add_child(interior)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_material.set_shader_parameter(&"cloud_elapsed", _elapsed)


func _add_clouds(layer_name: String, texture: Texture2D, scroll: float, speed: float, depth: int) -> void:
	var layer: Parallax2D = Parallax2D.new()
	layer.name = layer_name
	layer.z_index = depth
	layer.scroll_scale = Vector2.ONE * scroll
	layer.repeat_size = texture.get_size()
	layer.autoscroll = Vector2(speed, 0)
	layer.repeat_times = 3
	add_child(layer)
	var field: Sprite2D = Sprite2D.new()
	field.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	field.texture = texture
	field.position = -texture.get_size() * 0.5
	field.centered = false
	layer.add_child(field)
