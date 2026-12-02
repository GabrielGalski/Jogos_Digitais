extends Node

const DEATH_SPEED: float = 0.26
const DEATH_HOLD: float = 0.58
var player: Player
var _camera: Camera2D
var _player_camera: Camera2D
var _previous_speed: float = 1.0
var _slowing: bool = false


func bind(subject: Player) -> void:
	player = subject
	_player_camera = player.get_node("Camera2D") as Camera2D


func play_intro(focus: Vector2) -> void:
	_take_camera()
	await _pan(focus, 0.63)
	await get_tree().create_timer(0.55, false, false, true).timeout
	await _return_camera()


func play_victory(focus: Vector2, reward_point: Vector2, reveal: Callable) -> void:
	_take_camera()
	_previous_speed = Engine.time_scale
	Engine.time_scale = minf(_previous_speed, DEATH_SPEED)
	_slowing = true
	await _pan(focus, DEATH_HOLD)
	_restore_speed()

	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 115
	add_child(layer)
	var cover: ColorRect = ColorRect.new()
	cover.color = Color(0.10, 0.06, 0.10, 0.0)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cover)
	await create_tween().tween_property(cover, "color:a", 1.0, 0.12).finished
	reveal.call()
	var fade: Tween = create_tween()
	fade.tween_property(cover, "color:a", 0.0, 0.17)
	await _pan(reward_point, 0.65)
	layer.queue_free()
	await get_tree().create_timer(0.42, false, false, true).timeout
	await _return_camera()


func _take_camera() -> void:
	player.intro_locked = true
	player.velocity = Vector2.ZERO
	player.knockback_velocity = Vector2.ZERO
	player.dash_remaining = 0.0
	player.body.end_roll()
	_camera = Camera2D.new()
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	_camera.zoom = _player_camera.zoom
	add_child(_camera)
	_camera.global_position = _player_camera.get_screen_center_position()
	_camera.reset_physics_interpolation()
	_camera.make_current()


func _pan(point: Vector2, duration: float) -> void:
	var tween: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_camera, "global_position", point, duration)
	await tween.finished


func _return_camera() -> void:
	_player_camera.reset_smoothing()
	_player_camera.force_update_scroll()
	await _pan(_player_camera.get_screen_center_position(), 0.5)
	_player_camera.make_current()
	_camera.queue_free()
	_camera = null
	player.intro_locked = false


func _restore_speed() -> void:
	if _slowing:
		Engine.time_scale = _previous_speed
		_slowing = false


func _exit_tree() -> void:
	_restore_speed()
