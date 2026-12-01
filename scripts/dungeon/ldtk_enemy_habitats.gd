extends RefCounted
## Read-only habitat queries from the composed castle floor and curved river.
var castle_cells: Dictionary[Vector2i, bool] = {}
var river: RefCounted = null
var river_bounds: Rect2 = Rect2()
var arena: Node2D = null
var ground_query: Callable = Callable()


func configure(world: Node2D, layers: Array, contour: RefCounted, ground: Callable) -> void:
	arena = world
	river = contour
	ground_query = ground
	if river != null: river_bounds = river.get("bounds") as Rect2
	for layer: Dictionary in layers:
		# The castle's decorative tile layer is currently hidden; its authored footprint
		# still identifies the upper plateau without changing the map's appearance.
		if str(layer.get("__identifier", "")) != "Floor_Castle": continue
		var offset: Vector2 = Vector2(float(layer.get("__pxTotalOffsetX", 0)), float(layer.get("__pxTotalOffsetY", 0)))
		var tiles: Array = (layer.get("gridTiles", []) as Array).duplicate()
		tiles.append_array(layer.get("autoLayerTiles", []))
		for tile: Dictionary in tiles:
			var point: Vector2 = Vector2(float(tile.px[0]), float(tile.px[1])) + offset
			var cell: Vector2i = Vector2i((point / 16.0).floor())
			castle_cells[cell] = true


func is_castle(point: Vector2) -> bool:
	return castle_cells.has(Vector2i((arena.to_local(point) / 16.0).floor())) and bool(ground_query.call(point))
