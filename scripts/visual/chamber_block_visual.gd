extends Node2D
## Draws the shutter inside its assigned strip while collision stays scene-owned.
signal retracted

const TEXTURES: Script = preload("res://scripts/dungeon/ldtk_texture_source.gd")
const ATLAS: String = "assets/tiles/structures/booster_opener/warning/chamber_block_atlas.png"
const FRAME_TIME: float = 0.045
const COMPLETE: int = 7
static var _texture: Texture2D

var strips: Array[PackedVector2Array] = []
var _meshes: Dictionary[int, ArrayMesh] = {}
var _blocked: bool = false
var _frame: int = COMPLETE
var _elapsed: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _texture == null:
		_texture = TEXTURES.new().get_texture(ATLAS)
	set_process(false)
	hide()


func add_strip(start: Vector2, end: Vector2, depth: Vector2) -> void:
	add_quad(start, end, end + depth, start + depth)


func add_quad(first: Vector2, second: Vector2, third: Vector2, fourth: Vector2) -> void:
	strips.append(PackedVector2Array([first, second, third, fourth]))
	_meshes.clear()


func set_blocked(blocked: bool, animate: bool = true) -> void:
	if _blocked == blocked:
		return
	_blocked = blocked
	_elapsed = 0.0
	if not animate:
		visible = blocked
		_frame = COMPLETE
		set_process(false)
		queue_redraw()
		return
	if blocked:
		_frame = 6
		show()
	else:
		_frame = 1
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	var step: int = floori(_elapsed / FRAME_TIME)
	var previous: int = _frame
	if _blocked:
		_frame = maxi(6 - step, 0) if step < 9 else COMPLETE
		if _frame == COMPLETE:
			set_process(false)
	else:
		_frame = mini(1 + step, 6)
		if step >= 6:
			hide()
			set_process(false)
			retracted.emit()
	if _frame != previous:
		queue_redraw()


func _draw() -> void:
	if _texture == null or strips.is_empty():
		return
	if not _meshes.has(_frame):
		_meshes[_frame] = _create_mesh()
	draw_mesh(_meshes[_frame], _texture)


func _create_mesh() -> ArrayMesh:
	var region: Rect2 = Rect2(14, 16 if _frame == COMPLETE else 6, 36, 32 if _frame == COMPLETE else 52)
	var offset: Vector2 = Vector2(_frame * 64, 0)
	var texture_size: Vector2 = _texture.get_size()
	# UVs follow the long axis of the shutter. All animation frames fit the
	# same geometry, including the portions of a strip cut by a map rim.
	var uvs: PackedVector2Array = PackedVector2Array([
		(offset + region.position) / texture_size,
		(offset + Vector2(region.position.x, region.end.y)) / texture_size,
		(offset + region.end) / texture_size,
		(offset + Vector2(region.end.x, region.position.y)) / texture_size,
	])
	var vertices: PackedVector2Array = PackedVector2Array()
	var coordinates: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for strip: PackedVector2Array in strips:
		var base: int = vertices.size()
		vertices.append_array(strip)
		coordinates.append_array(uvs)
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = coordinates
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh
