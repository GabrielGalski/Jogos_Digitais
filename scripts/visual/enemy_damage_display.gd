extends Node2D
## One canvas item for all overhead combat feedback in the room.

const CONTACTS: Script = preload("res://scripts/combat/projectile_enemy_contacts.gd")
const CENTIPEDE: Script = preload("res://scripts/enemies/flying_centipede.gd")
const BELL: Script = preload("res://scripts/enemies/bone_bell.gd")
const GOLEM: Script = preload("res://scripts/enemies/golem_elite.gd")
const PIXEL_FONT: Font = preload("res://assets/font/determination.ttf")
const SETTINGS_PATH: String = "user://combat_display.cfg"
const NUMBER_TIME: float = 0.38
const MERGE_WINDOW: float = 0.12
const MAX_NUMBERS: int = 24
const NUMBER_SIZE: int = 6

class DamageNumber extends RefCounted:
	var target_id: int
	var point: Vector2
	var amount: float
	var started: float
	var tint: Color
	var defeated: bool
	var label: String
	var drift: float

var show_bars: bool = true
var show_numbers: bool = true
var _effects: CombatEffects
var _numbers: Array[DamageNumber] = []
var _number_pool: Array[DamageNumber] = []
var _merge: Dictionary[int, DamageNumber] = {}
var _time: float = 0.0
var _had_elites: bool = false
var _next_drift: float = 1.0
var _notice: String = ""
var _notice_until: float = 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_as_relative = false
	z_index = 40
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	var settings: ConfigFile = ConfigFile.new()
	if settings.load(SETTINGS_PATH) == OK:
		show_bars = bool(settings.get_value("combate", "barras", true))
		show_numbers = bool(settings.get_value("combate", "numeros", true))


func bind(effects: CombatEffects) -> void:
	if is_instance_valid(_effects) and _effects.damage_feedback.is_connected(_on_damage):
		_effects.damage_feedback.disconnect(_on_damage)
	_effects = effects
	effects.damage_feedback.connect(_on_damage)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	match code:
		KEY_F7:
			show_bars = not show_bars
			_notice = "Barras dos elites: " + ("sim" if show_bars else "não")
		KEY_F9:
			show_numbers = not show_numbers
			while not _numbers.is_empty():
				_recycle_number(_numbers.pop_front())
			_notice = "Números de dano: " + ("sim" if show_numbers else "não")
		_:
			return
	var settings: ConfigFile = ConfigFile.new()
	settings.set_value("combate", "barras", show_bars)
	settings.set_value("combate", "numeros", show_numbers)
	settings.save(SETTINGS_PATH)
	_notice_until = _time + 1.35
	get_viewport().set_input_as_handled()


func _on_damage(target: Node2D, id: int, at: Vector2, removed: float, _remaining: float, defeated: bool, tint: Color) -> void:
	if not show_numbers:
		return
	var point: Vector2 = _above(target, at)
	if not _on_screen(point):
		return
	var entry: DamageNumber = _merge.get(id)
	if entry == null or _time - entry.started > MERGE_WINDOW:
		if _numbers.size() >= MAX_NUMBERS:
			_recycle_number(_numbers.pop_front())
		entry = DamageNumber.new() if _number_pool.is_empty() else _number_pool.pop_back()
		entry.target_id = id
		entry.amount = 0.0
		entry.started = _time
		entry.tint = tint
		entry.point = point
		entry.drift = _next_drift * (9.0 + float(id % 6))
		_next_drift *= -1.0
		_numbers.append(entry)
		_merge[id] = entry
	elif entry.tint != tint:
		entry.tint = Color.WHITE
	entry.amount += removed
	entry.defeated = defeated
	entry.label = str(roundf(entry.amount * 10.0) / 10.0) if entry.amount >= 0.1 else "<0.1"


func _recycle_number(entry: DamageNumber) -> void:
	if _merge.get(entry.target_id) == entry:
		_merge.erase(entry.target_id)
	_number_pool.append(entry)


func _process(delta: float) -> void:
	var has_elites: bool = show_bars and (get_tree().has_group(&"bone_bells") or get_tree().has_group(&"flying_centipedes") or get_tree().has_group(&"golem_elites"))
	var needs_redraw: bool = has_elites or _had_elites or not _numbers.is_empty() or not _notice.is_empty()
	_had_elites = has_elites
	_time += delta
	for id: int in _merge.keys():
		if _time - _merge[id].started > MERGE_WINDOW:
			_merge.erase(id)
	while not _numbers.is_empty() and _time - _numbers[0].started >= NUMBER_TIME:
		_recycle_number(_numbers.pop_front())
	if _time >= _notice_until:
		_notice = ""
	if needs_redraw:
		queue_redraw()


func _above(target: Node2D, at: Vector2) -> Vector2:
	var half_height: float = 8.0
	if is_instance_valid(target) and target.has_method(&"get_projectile_hurt_capsule"):
		var capsule: Dictionary = target.call(&"get_projectile_hurt_capsule")
		half_height = float(capsule.get("height", 16.0)) * 0.5
	return at - Vector2(0.0, half_height + 5.0)


func _on_screen(point: Vector2) -> bool:
	return get_viewport_rect().grow(16.0).has_point(get_canvas_transform() * point)


func _draw() -> void:
	if show_bars:
		_draw_elite_bars()
	for entry: DamageNumber in _numbers:
		var progress: float = clampf((_time - entry.started) / NUMBER_TIME, 0.0, 1.0)
		var lift: float = 18.0 * (1.0 - pow(1.0 - progress, 2.5))
		var point: Vector2 = (entry.point + Vector2(entry.drift * progress, 3.0 - lift)).round()
		var size: int = NUMBER_SIZE + int(progress < 0.13)
		var color: Color = Color("#ffe18c") if entry.defeated or entry.amount >= 12.0 else entry.tint
		_draw_label(entry.label, point, Color(color, 1.0 - smoothstep(0.52, 1.0, progress)), size, 1)
	if not _notice.is_empty():
		var point: Vector2 = get_canvas_transform().affine_inverse() * Vector2(get_viewport_rect().size.x * 0.5, 25.0)
		_draw_label(_notice, point.round(), Color.WHITE, 10, 2)


func _draw_elite_bars() -> void:
	for golem: GOLEM in get_tree().get_nodes_in_group(&"golem_elites"):
		var center: Vector2 = _above(golem, CONTACTS.damage_center(golem))
		if golem.is_alive() and _on_screen(center):
			_draw_bar(center, 23.0, golem.get_current_health() / golem.get_maximum_health())
	for bell: BELL in get_tree().get_nodes_in_group(&"bone_bells"):
		var center: Vector2 = _above(bell, CONTACTS.damage_center(bell))
		if bell.is_alive() and _on_screen(center):
			_draw_bar(center, 21.0, bell.get_current_health() / bell.get_maximum_health())
	for centipede: CENTIPEDE in get_tree().get_nodes_in_group(&"flying_centipedes"):
		var center: Vector2 = centipede.head.global_position - Vector2(0, 13)
		if not _on_screen(center):
			continue
		var health: float = 0.0
		for segment in centipede.segments:
			health += segment.get_current_health()
		_draw_bar(center, 25.0, health / centipede.get_maximum_health())


func _draw_bar(center: Vector2, width: float, fraction: float) -> void:
	var start: Vector2 = center.round() - Vector2(floorf(width * 0.5), 0)
	draw_rect(Rect2(start, Vector2(width, 4)), Color("#241825"))
	var fill: float = ceilf((width - 2.0) * clampf(fraction, 0.0, 1.0))
	draw_rect(Rect2(start + Vector2.ONE, Vector2(fill, 2)), Color("#ffc063"))


func _draw_label(label: String, center: Vector2, color: Color, size: int, outline: int) -> void:
	var position: Vector2 = center - Vector2(floorf(PIXEL_FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5), 0)
	draw_string_outline(PIXEL_FONT, position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0.11, 0.07, 0.12, color.a))
	draw_string(PIXEL_FONT, position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
