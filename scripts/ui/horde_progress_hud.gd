extends Control
## Displays the active LDtk encounter's remaining objectives.

const HORDE: Script = preload("res://scripts/dungeon/spirit_horde_encounter.gd")
const TRACK: Texture2D = preload("res://assets/UI/horde_hud/horde_track.png")
const CHARGE: Texture2D = preload("res://assets/UI/horde_hud/horde_fill_charge.png")
const COMBAT: Texture2D = preload("res://assets/UI/horde_hud/horde_fill_combat.png")
const HEIGHT: float = 13.0
const FILL_ORIGIN: Vector2 = Vector2(4.0, 2.0)
const VISUAL_CHARGE_EXTENSION: float = 0.30
const ELITE_SHARE: float = 0.25
const PROGRESS_CURVE: float = 1.2
const START_FLASH: float = 0.25

var _encounter: HORDE
var _charging: bool = true
var _fill: float = 0.0
var _flash: float = 0.0
var _finish: Tween


func _ready() -> void:
	custom_minimum_size = Vector2(TRACK.get_width(), HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hide()
	set_process(false)


func bind_encounters(encounters: Array[Node2D]) -> void:
	for encounter: Node2D in encounters:
		var horde: HORDE = encounter as HORDE
		horde.started.connect(_on_started.bind(horde))
		horde.cleared.connect(_on_cleared.bind(horde))
		horde.aborted.connect(_on_aborted.bind(horde))


func _on_started(horde: HORDE) -> void:
	if _finish != null and _finish.is_valid():
		_finish.kill()
	_encounter = horde
	_charging = true
	_fill = 0.0
	_flash = 0.0
	modulate.a = 1.0
	show()
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if not is_instance_valid(_encounter) or _encounter.phase != HORDE.Phase.ACTIVE:
		_reset()
		return
	if _charging and _encounter.elapsed_seconds < VISUAL_CHARGE_EXTENSION:
		var charge_time: float = _encounter.opening_progress() * HORDE.OPENING_DURATION + _encounter.elapsed_seconds
		_fill = charge_time / (HORDE.OPENING_DURATION + VISUAL_CHARGE_EXTENSION)
		queue_redraw()
		return
	if _charging:
		_charging = false
		_fill = 1.0
		_flash = START_FLASH
	var elite_left: float = _encounter.elite_completion_remaining()
	var remaining: float = 1.0 - pow(_encounter.completion_progress(), PROGRESS_CURVE)
	if elite_left >= 0.0:
		remaining = remaining * (1.0 - ELITE_SHARE) + elite_left * ELITE_SHARE
	_flash = move_toward(_flash, 0.0, delta)
	# Hold the first wave at full for a beat, then smooth bursts of progress.
	if _flash <= START_FLASH * 0.5:
		_fill = lerpf(_fill, maxf(remaining, 1.0 / COMBAT.get_width()), 1.0 - exp(-19.0 * delta))
	queue_redraw()


func _on_cleared(horde: HORDE) -> void:
	if horde != _encounter:
		return
	_encounter = null
	_charging = false
	_flash = 0.0
	set_process(false)
	_finish = create_tween()
	_finish.tween_method(_set_fill, _fill, 0.0, 0.15)
	_finish.tween_interval(0.16)
	_finish.tween_property(self, "modulate:a", 0.0, 0.2)
	_finish.tween_callback(_reset)


func _on_aborted(horde: HORDE) -> void:
	if horde == _encounter:
		_reset()


func _set_fill(value: float) -> void:
	_fill = value
	queue_redraw()


func _reset() -> void:
	_encounter = null
	hide()
	set_process(false)


func _draw() -> void:
	draw_texture(TRACK, Vector2.ZERO)
	var width: int = roundi(_fill * COMBAT.get_width())
	if width > 0:
		var source: Rect2 = Rect2(0, 0, width, COMBAT.get_height())
		var color: Color = Color.WHITE.lerp(Color(1.35, 1.28, 1.14), _flash / START_FLASH)
		draw_texture_rect_region(CHARGE if _charging else COMBAT, Rect2(FILL_ORIGIN, source.size), source, color)
