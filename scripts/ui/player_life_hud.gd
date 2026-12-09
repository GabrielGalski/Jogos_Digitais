extends CanvasLayer
## Reuses Nox's authored life bar; the Player remains the source of health.
const HORDE_HUD: Script = preload("res://scripts/ui/horde_progress_hud.gd")
const EXCHANGE: Texture2D = preload("res://assets/UI/changers/change.png")
const COLLECTION: Texture2D = preload("res://assets/UI/changers/change2.png")
const FONT: Font = preload("res://assets/font/determination.ttf")
const CONTROL_HINTS: PackedScene = preload("res://scenes/ui/control_hints.tscn")
const HORDE_BOTTOM_MARGIN: float = 17.0

var _player: Player = null
@onready var bar: Range = $Interface/SafeArea/Column/HP


func bind_hordes(encounters: Array[Node2D]) -> void:
	if encounters.is_empty():
		return
	var center: CenterContainer = CenterContainer.new()
	center.name = "HordeProgress"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Interface.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	center.offset_top = -(HORDE_HUD.HEIGHT + HORDE_BOTTOM_MARGIN)
	center.offset_bottom = -HORDE_BOTTOM_MARGIN
	var progress: HORDE_HUD = HORDE_HUD.new() as HORDE_HUD
	center.add_child(progress)
	progress.bind_encounters(encounters)


func show_world_shortcuts() -> void:
	$Interface.add_child(CONTROL_HINTS.instantiate())
	var column: VBoxContainer = $Interface/SafeArea/Column
	var header: HBoxContainer = HBoxContainer.new()
	header.name = "WorldHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)
	bar.reparent(header, false)
	bar.custom_minimum_size = Vector2(76, 12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var shortcuts: VBoxContainer = VBoxContainer.new()
	shortcuts.name = "CardShortcuts"
	shortcuts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shortcuts.add_theme_constant_override("separation", 1)
	header.add_child(shortcuts)
	_add_shortcut(shortcuts, EXCHANGE, "[ I ]")
	_add_shortcut(shortcuts, COLLECTION, "[ Tab ]")


func _add_shortcut(parent: VBoxContainer, texture: Texture2D, key: String) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	parent.add_child(row)
	var icon: TextureRect = TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(12, 12)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate.a = 0.82
	row.add_child(icon)
	var label: Label = Label.new()
	label.text = key
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color("#211623"))
	label.add_theme_constant_override("outline_size", 2)
	row.add_child(label)


func bind_player(subject: Player) -> void:
	if is_instance_valid(_player) and _player.health_changed.is_connected(_on_health_changed):
		_player.health_changed.disconnect(_on_health_changed)
	_player = subject
	_player.health_changed.connect(_on_health_changed)
	_on_health_changed(_player.health, _player.max_health)


func _on_health_changed(current: float, maximum: float) -> void:
	bar.max_value = maximum
	bar.value = current
