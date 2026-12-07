extends CanvasLayer

const TITLE: String = "res://scenes/ui/title_menu.tscn"
const FONT: FontFile = preload("res://assets/font/PixelifySans-Medium.ttf")

var _screen: ColorRect
var _resume: Button
var _previous_pause: bool
var _previous_mouse: Input.MouseMode
var _previous_focus: Control
var _suspended: Dictionary[Node, Node.ProcessMode] = {}
var _hidden_cursors: Array[Node] = []


func _ready() -> void:
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_screen = ColorRect.new()
	_screen.color = Color(0.07, 0.035, 0.09, 0.83)
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	_screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = _box(Color("#25182b"), Color("#725071"))
	style.content_margin_top = 13
	style.content_margin_bottom = 13
	style.content_margin_left = 15
	style.content_margin_right = 15
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	column.theme = _theme()
	panel.add_child(column)
	var title: Label = Label.new()
	title.text = "Pausado"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_resume = _option(column, "Continuar", _close)
	var home: Button = _option(column, "Voltar ao menu inicial", _leave.bind(false))
	var exit: Button = _option(column, "Sair do jogo", _leave.bind(true))
	_resume.focus_previous = _resume.get_path_to(exit)
	exit.focus_next = exit.get_path_to(_resume)
	hide()


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or (key.keycode != KEY_ESCAPE and key.physical_keycode != KEY_ESCAPE):
		return
	var scene: Node = get_tree().current_scene
	if scene == null or scene.is_in_group(&"title_menu"):
		return
	get_viewport().set_input_as_handled()
	if visible:
		_close()
	else:
		_open(scene)


func _open(scene: Node) -> void:
	_previous_pause = get_tree().paused
	_previous_mouse = Input.mouse_mode
	_previous_focus = get_viewport().gui_get_focus_owner()
	get_tree().paused = true
	var modals: Array[Node] = get_tree().get_nodes_in_group(&"card_table_modal")
	modals.append_array(get_tree().get_nodes_in_group(DialogueBox.ACTIVE_GROUP))
	var defeat: Node = scene.get_node_or_null("PlayerDefeat")
	if defeat != null:
		modals.append(defeat)
	for modal: Node in modals:
		_suspend(modal)
		for child: Node in modal.find_children("*", "", true, false):
			if child.process_mode != Node.PROCESS_MODE_INHERIT:
				_suspend(child)
	var cursors: Array[Node] = get_tree().get_nodes_in_group(&"gameplay_aim_reticle")
	cursors.append(get_node("/root/GameCursor"))
	for cursor: Node in cursors:
		if cursor.visible:
			cursor.hide()
			_hidden_cursors.append(cursor)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	_resume.grab_focus()


func _suspend(node: Node) -> void:
	if not _suspended.has(node):
		_suspended[node] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED


func _close() -> void:
	hide()
	get_tree().paused = _previous_pause
	Input.mouse_mode = _previous_mouse
	for node: Node in _suspended:
		if is_instance_valid(node):
			node.process_mode = _suspended[node]
	_suspended.clear()
	for cursor: Node in _hidden_cursors:
		if is_instance_valid(cursor):
			cursor.show()
	_hidden_cursors.clear()
	if is_instance_valid(_previous_focus):
		_previous_focus.grab_focus()
	_previous_focus = null


func _leave(quit_game: bool) -> void:
	var saves: Node = get_node("/root/RunSaves")
	if quit_game:
		saves.call("quit_game")
		return
	saves.call("leave_run")
	var tree: SceneTree = get_tree()
	var scene: Node = tree.current_scene
	# The Golem arena may have a suspended copy of the overworld alongside it.
	var controller: Node = scene.get("return_controller") as Node if "return_controller" in scene else null
	var world: Node = controller.get("world") as Node if is_instance_valid(controller) else null
	_close()
	if is_instance_valid(world):
		world.queue_free()
	tree.change_scene_to_file(TITLE)
	tree.paused = false
	Engine.time_scale = 1.0


func _option(parent: VBoxContainer, label: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(153, 22)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(button)
	const SFX: Script = preload("res://scripts/audio/game_sfx.gd")
	button.pressed.connect(func() -> void:
		SFX.ui_click(self)
		action.call()
	)
	return button


func _theme() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 12
	theme.set_color(&"font_color", &"Button", Color("#f5e9ed"))
	theme.set_stylebox(&"normal", &"Button", _box(Color("#201421"), Color("#634863")))
	theme.set_stylebox(&"hover", &"Button", _box(Color("#311b32"), Color("#aa639f")))
	theme.set_stylebox(&"pressed", &"Button", _box(Color("#311b32"), Color("#aa639f")))
	var focus: StyleBoxFlat = _box(Color.TRANSPARENT, Color("#c777b5"))
	focus.draw_center = false
	theme.set_stylebox(&"focus", &"Button", focus)
	return theme


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	return box
