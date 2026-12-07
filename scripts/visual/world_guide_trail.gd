extends Node2D

const SHADOW: Color = Color("#44302c")
const MUSTARD: Color = Color("#bb8c3d")
const GOLD: Color = Color("#f2cd68")

var _marks: PackedVector2Array
var _destination_visible: bool = false


func set_marks(points: PackedVector2Array, destination_visible: bool) -> void:
	if points == _marks and destination_visible == _destination_visible:
		return
	_marks = points
	_destination_visible = destination_visible
	queue_redraw()


func _draw() -> void:
	for index: int in range(_marks.size()):
		var point: Vector2 = _marks[index].round()
		var tip: bool = _destination_visible and index == _marks.size() - 1
		var width: float = 3.0 if tip else 1.0
		draw_rect(Rect2(point - Vector2(1.0, 0.0), Vector2(3.0, 3.0)), SHADOW)
		draw_rect(Rect2(point - Vector2(1.0, 0.0), Vector2(3.0, 1.0)), MUSTARD)
		draw_rect(Rect2(point - Vector2(width * 0.5 - 0.5, 1.0), Vector2(width, 1.0)), GOLD)
		if tip:
			draw_rect(Rect2(point - Vector2(2.0, 0.0), Vector2(5.0, 1.0)), GOLD)
			draw_rect(Rect2(point + Vector2(0.0, 1.0), Vector2(1.0, 1.0)), MUSTARD)
