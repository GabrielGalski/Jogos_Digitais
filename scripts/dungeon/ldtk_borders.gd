extends Node2D
## Border/barrier tiles: shared native atlas, alpha-shaped collision on world layer 1.

const LAYER_NAME: String = "Borders"
@export var layer_name: String = LAYER_NAME
@export_range(0.5, 3.0, 0.05) var brightness: float = 1.0
var _source_images: Dictionary[TileMapLayer, Image] = {}


func build(layers: Array, definitions: Dictionary, textures: RefCounted, terrain_height: Callable = Callable()) -> void:
	z_index = -16
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	modulate = Color(brightness, brightness, brightness, 1.0)
	for layer_variant: Variant in layers:
		var layer: Dictionary = layer_variant
		if str(layer.get("__identifier", "")) != layer_name or not bool(layer.get("visible", true)):
			continue
		var tiles: Array = []
		tiles.append_array(layer.get("autoLayerTiles", []))
		tiles.append_array(layer.get("gridTiles", []))
		if tiles.is_empty():
			continue
		var definition: Dictionary = definitions.get(int(layer.get("__tilesetDefUid", -1)), {})
		var source_path: String = str(definition.get("relPath", ""))
		var texture: Texture2D = textures.call("get_texture", source_path) as Texture2D
		var image: Image = textures.call("get_source_image", source_path) as Image
		if texture == null or image == null:
			push_error("Borders: PNG ausente: " + source_path)
			continue
		var grid: int = int(definition.get("tileGridSize", 8))
		var tile_set: TileSet = TileSet.new()
		tile_set.tile_size = Vector2i(grid, grid)
		tile_set.add_physics_layer()
		tile_set.set_physics_layer_collision_layer(0, 1)
		tile_set.set_physics_layer_collision_mask(0, 0)
		var atlas: TileSetAtlasSource = TileSetAtlasSource.new()
		atlas.texture = texture
		atlas.texture_region_size = Vector2i(grid, grid)
		tile_set.add_source(atlas, 0)
		var stack_counts: Dictionary[Vector2i, int] = {}
		var render_layers: Array[TileMapLayer] = []
		var collision_variants: Dictionary[Vector3i, int] = {}
		var layer_offset: Vector2 = Vector2(float(layer.get("__pxTotalOffsetX", 0)), float(layer.get("__pxTotalOffsetY", 0)))
		for tile_variant: Variant in tiles:
			var tile: Dictionary = tile_variant
			var pixel: Array = tile.get("px", [])
			var source_pixel: Array = tile.get("src", [])
			if pixel.size() != 2 or source_pixel.size() != 2:
				continue
			var source: Vector2i = Vector2i(int(source_pixel[0]), int(source_pixel[1]))
			if source.x < 0 or source.y < 0 or source.x + grid > image.get_width() or source.y + grid > image.get_height():
				push_error("Borders: tile fora do atlas: " + str(source))
				continue
			var atlas_cell: Vector2i = Vector2i(Vector2(source) / float(grid))
			var region: Rect2i = Rect2i(source, Vector2i(grid, grid))
			if not atlas.has_tile(atlas_cell):
				atlas.create_tile(atlas_cell)
				add_alpha_collision(atlas.get_tile_data(atlas_cell, 0), image, region)
			var cell: Vector2i = Vector2i(floori(float(pixel[0]) / grid), floori(float(pixel[1]) / grid))
			var depth: int = stack_counts.get(cell, 0)
			stack_counts[cell] = depth + 1
			while render_layers.size() <= depth:
				var render_layer: TileMapLayer = TileMapLayer.new()
				render_layer.name = layer_name + "_" + str(render_layers.size())
				render_layer.tile_set = tile_set
				render_layer.position = layer_offset
				render_layer.modulate.a = float(layer.get("__opacity", 1))
				add_child(render_layer)
				_source_images[render_layer] = image
				render_layers.append(render_layer)
			var flags: int = 0
			var flip: int = int(tile.get("f", 0))
			if flip & 1:
				flags |= TileSetAtlasSource.TRANSFORM_FLIP_H
			if flip & 2:
				flags |= TileSetAtlasSource.TRANSFORM_FLIP_V
			var alternative: int = 0
			if terrain_height.is_valid():
				# LDtk shows the barrier in screen coordinates. Feet and physics remain on the ground plane.
				var center: Vector2 = render_layers[depth].to_global(Vector2(cell * grid) + Vector2.ONE * grid * 0.5)
				var height: int = roundi(float(terrain_height.call(center)))
				if height != 0:
					var offset_y: int = -height if flip & 2 else height
					var key: Vector3i = Vector3i(atlas_cell.x, atlas_cell.y, offset_y)
					if not collision_variants.has(key):
						var variant_id: int = atlas.create_alternative_tile(atlas_cell)
						add_alpha_collision(atlas.get_tile_data(atlas_cell, variant_id), image, region, offset_y)
						collision_variants[key] = variant_id
					alternative = collision_variants[key]
			render_layers[depth].set_cell(cell, 0, atlas_cell, alternative | flags)


func covers_visual_point(point: Vector2) -> bool:
	for layer: TileMapLayer in _source_images:
		var local: Vector2 = layer.to_local(point)
		var cell: Vector2i = layer.local_to_map(local)
		var source: Vector2i = layer.get_cell_atlas_coords(cell)
		if source.x < 0:
			continue
		var grid: Vector2i = layer.tile_set.tile_size
		var pixel: Vector2i = Vector2i(local.floor()) - cell * grid
		var flip: int = layer.get_cell_alternative_tile(cell)
		if flip & TileSetAtlasSource.TRANSFORM_FLIP_H:
			pixel.x = grid.x - 1 - pixel.x
		if flip & TileSetAtlasSource.TRANSFORM_FLIP_V:
			pixel.y = grid.y - 1 - pixel.y
		if _source_images[layer].get_pixelv(source * grid + pixel).a > 0.0:
			return true
	return false


static func add_alpha_collision(data: TileData, image: Image, region: Rect2i, offset_y: int = 0) -> void:
	for rect: Rect2i in alpha_rectangles(image, region):
		var top_left: Vector2 = Vector2(rect.position) - Vector2(region.size) * 0.5 + Vector2(0, offset_y)
		var bottom_right: Vector2 = top_left + Vector2(rect.size)
		var polygon_index: int = data.get_collision_polygons_count(0)
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, polygon_index, PackedVector2Array([
			top_left, Vector2(bottom_right.x, top_left.y), bottom_right, Vector2(top_left.x, bottom_right.y)
		]))


static func alpha_rectangles(image: Image, region: Rect2i) -> Array[Rect2i]:
	# Merge equal opaque runs vertically; never fill the transparent openings of a stamp.
	var rectangles: Array[Rect2i] = []
	var previous: Dictionary[Vector2i, int] = {}
	for y: int in range(region.size.y):
		var current: Dictionary[Vector2i, int] = {}
		var x: int = 0
		while x < region.size.x:
			if image.get_pixelv(region.position + Vector2i(x, y)).a < 0.5:
				x += 1
				continue
			var start: int = x
			while x < region.size.x and image.get_pixelv(region.position + Vector2i(x, y)).a >= 0.5:
				x += 1
			var run: Vector2i = Vector2i(start, x - start)
			var index: int = previous.get(run, -1)
			if index >= 0:
				var rect: Rect2i = rectangles[index]
				rect.size.y += 1
				rectangles[index] = rect
			else:
				index = rectangles.size()
				rectangles.append(Rect2i(start, y, x - start, 1))
			current[run] = index
		previous = current
	return rectangles
