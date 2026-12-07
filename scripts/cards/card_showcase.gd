extends Control
## Shared preview for the collection modal and the mouse dwell over a card.

const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const DELAY: float = 0.48
const GAP: float = 7.0
const SCREEN_MARGIN: float = 6.0
const TINT: Color = Color("#d9a9f4")

var _square: PanelContainer
var _video: VideoStreamPlayer
var _close: Button
var _alias: StringName
var _elapsed: float
var _pointer: Vector2
var _mouse_inside: bool = true
var _modal: bool


func _ready() -> void:
	name = "CardShowcase"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = true
	z_index = 44
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_square = PanelContainer.new()
	_square.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = Color(0.14, 0.09, 0.18, 0.94)
	frame.border_color = Color(0.76, 0.55, 0.87, 0.96)
	frame.set_border_width_all(1)
	frame.content_margin_left = 3
	frame.content_margin_right = 3
	frame.content_margin_top = 3
	frame.content_margin_bottom = 3
	_square.add_theme_stylebox_override("panel", frame)
	add_child(_square)
	var aspect: AspectRatioContainer = AspectRatioContainer.new()
	aspect.ratio = 1.0
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	aspect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_square.add_child(aspect)
	_video = VideoStreamPlayer.new()
	_video.expand = true
	_video.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.finished.connect(_video_finished)
	aspect.add_child(_video)
	_close = Button.new()
	_close.text = "×"
	_close.tooltip_text = "Fechar prévia"
	var close_fill: StyleBoxFlat = StyleBoxFlat.new()
	close_fill.bg_color = Color(0.12, 0.07, 0.16, 0.90)
	close_fill.set_border_width_all(1)
	close_fill.border_color = frame.border_color
	var close_hover: StyleBoxFlat = close_fill.duplicate() as StyleBoxFlat
	close_hover.bg_color = Color("#563969")
	_close.add_theme_stylebox_override("normal", close_fill)
	_close.add_theme_stylebox_override("hover", close_hover)
	_close.add_theme_stylebox_override("pressed", close_hover)
	_close.focus_mode = Control.FOCUS_NONE
	_close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close.pressed.connect(clear)
	add_child(_close)
	_close.hide()
	_square.hide()
	resized.connect(_refit_center)
	_pointer = get_viewport().get_mouse_position()
	get_window().mouse_exited.connect(_mouse_exited)
	get_window().focus_exited.connect(_mouse_exited)


func is_open() -> bool:
	return _square.visible


func pointer_position() -> Vector2:
	return _pointer if _mouse_inside else Vector2(-1, -1)


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer = event.position
		_mouse_inside = true


func _mouse_exited() -> void:
	_mouse_inside = false
	clear()


func open_center(card: CardDefinition) -> void:
	clear()
	_alias = CATALOG.alias(card)
	if not _play():
		clear()
		return
	_modal = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_close.show()
	_refit_center()
	queue_redraw()


func track(card: CardDefinition, bounds: Rect2, delta: float) -> void:
	if card == null or not get_viewport_rect().has_point(pointer_position()) or not get_window().has_focus():
		clear()
		return
	var code: StringName = CATALOG.alias(card)
	if code != _alias:
		clear()
		if code.is_empty() or not ResourceLoader.exists(_path(code), "VideoStream"):
			return
		_alias = code
	_elapsed = minf(DELAY, _elapsed + delta)
	if _elapsed >= DELAY:
		var view: Vector2 = get_viewport_rect().size
		var edge: float = minf(view.y * 0.36, view.x * 0.24)
		if not is_open():
			_play()
		_square.size = Vector2.ONE * edge
		var at: Vector2 = Vector2(bounds.get_center().x - edge * 0.5, bounds.position.y - edge - GAP)
		if at.y < SCREEN_MARGIN:
			at.x = bounds.end.x + GAP
			if at.x + edge > view.x - SCREEN_MARGIN:
				at.x = bounds.position.x - edge - GAP
			at.y = bounds.get_center().y - edge * 0.5
		_square.position = at.clamp(Vector2.ONE * SCREEN_MARGIN, (view - Vector2.ONE * (edge + SCREEN_MARGIN)).max(Vector2.ONE * SCREEN_MARGIN))
	queue_redraw()


func clear() -> void:
	if _alias.is_empty() and not _modal:
		return
	_alias = &""
	_elapsed = 0.0
	_modal = false
	_video.stop()
	_video.stream = null
	_square.hide()
	_close.hide()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _play() -> bool:
	var path: String = _path(_alias)
	if not ResourceLoader.exists(path, "VideoStream"):
		return false
	var stream: VideoStream = load(path) as VideoStream
	if stream == null:
		return false
	_video.stream = stream
	_square.show()
	_video.play()
	return true


func _path(code: StringName) -> String:
	return "res://assets/cards/showcase/%s/clip.ogv" % code


func _video_finished() -> void:
	if _modal:
		clear()
	elif is_open():
		_video.play()


func _refit_center() -> void:
	if not _modal:
		return
	var view: Vector2 = get_viewport_rect().size
	var edge: float = minf(view.x, view.y) * 0.78
	_square.size = Vector2.ONE * edge
	_square.position = (view - _square.size) * 0.5
	_close.size = Vector2(20, 20)
	_close.position = _square.position + Vector2(edge - _close.size.x - 3, 3)


func _gui_input(event: InputEvent) -> void:
	if _modal and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _square.get_rect().has_point(event.position):
			clear()
		accept_event()


func _draw() -> void:
	if _modal:
		draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0.08, 0.04, 0.11, 0.62))
	elif not _alias.is_empty() and _elapsed < DELAY:
		var at: Vector2 = (_pointer + Vector2(10, 10)).clamp(Vector2(6, 6), get_viewport_rect().size - Vector2(6, 6))
		draw_circle(at, 5.0, Color("#2c1b36"))
		draw_arc(at, 4.0, 0.0, TAU, 20, Color("#aa78c36c"), 1.0, true)
		draw_arc(at, 4.0, -PI * 0.5, TAU * _elapsed / DELAY - PI * 0.5, 20, TINT, 1.5, true)
