extends Control

const PLAZA: VideoStream = preload("res://assets/visual/title/plaza_loop.ogv")
const PLAZA_STILL: Texture2D = preload("res://assets/visual/title/plaza_still.png")
const LOGO: Texture2D = preload("res://assets/visual/title/monster_booster.svg")
const MENU_FONT: FontFile = preload("res://assets/font/PixelifySans-Medium.ttf")
const MUSIC: Script = preload("res://scripts/audio/scene_music.gd")

var _video: VideoStreamPlayer
var _game_cursor: CanvasLayer
var _prior_cursor_visibility: bool
var _prior_mouse_mode: Input.MouseMode
var _column: VBoxContainer
var _save_panel: PanelContainer
var _cover: ColorRect
var _loading: bool = false
@onready var _saves: Node = get_node("/root/RunSaves")


func _ready() -> void:
	add_to_group(&"title_menu")
	_saves.call("leave_run")
	_prior_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_game_cursor = get_node("/root/GameCursor") as CanvasLayer
	_prior_cursor_visibility = _game_cursor.visible
	_game_cursor.hide()

	_build_background()
	var scene_music: MUSIC = MUSIC.attach_to(self) as MUSIC
	scene_music.play_track(MUSIC.BASE, 0.75)
	var alignment: CenterContainer = CenterContainer.new()
	add_child(alignment)
	alignment.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	alignment.anchor_top = 0.075
	alignment.anchor_bottom = 0.075
	alignment.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var column: VBoxContainer = VBoxContainer.new()
	_column = column
	column.theme = _button_theme()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 7)
	alignment.add_child(column)

	var logo: TextureRect = TextureRect.new()
	logo.texture = LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(152.0, 76.0)
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(logo)

	var start: Button = _add_button(column, &"NewGame", "Novo jogo")
	start.pressed.connect(_show_slots.bind(true))
	var resume: Button = _add_button(column, &"Continue", "Continuar")
	resume.pressed.connect(_show_slots.bind(false))
	_refresh_continue()
	var exit: Button = _add_button(column, &"Quit", "Sair")
	exit.pressed.connect(get_tree().quit)
	start.grab_focus()
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	_cover.hide()
	_cover.z_index = 100
	add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_background() -> void:
	var cover: AspectRatioContainer = AspectRatioContainer.new()
	cover.ratio = 16.0 / 9.0
	cover.stretch_mode = AspectRatioContainer.STRETCH_COVER
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var still: TextureRect = TextureRect.new()
	still.texture = PLAZA_STILL
	still.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(still)

	_video = VideoStreamPlayer.new()
	_video.name = "PlazaCapture"
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_video.stream = PLAZA
	_video.expand = true
	_video.loop = true
	cover.add_child(_video)
	_video.play()

	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.085, 0.035, 0.08, 0.30)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _add_button(column: VBoxContainer, button_name: StringName, label: String) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.text = label
	button.custom_minimum_size = Vector2(112.0, 21.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	column.add_child(button)
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			button.grab_focus()
	)
	return button


func _button_theme() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font = MENU_FONT
	theme.default_font_size = 12
	theme.set_color(&"font_color", &"Button", Color("#f5e9ed"))
	theme.set_color(&"font_disabled_color", &"Button", Color("#9b829c"))
	var normal: StyleBoxFlat = _button_box(Color(0.11, 0.065, 0.12, 0.88), Color("#634863"))
	var selected: StyleBoxFlat = _button_box(Color(0.17, 0.085, 0.18, 0.94), Color("#aa639f"))
	var focus: StyleBoxFlat = _button_box(Color.TRANSPARENT, Color("#c777b5"))
	focus.draw_center = false
	theme.set_stylebox(&"normal", &"Button", normal)
	theme.set_stylebox(&"hover", &"Button", selected)
	theme.set_stylebox(&"pressed", &"Button", selected)
	theme.set_stylebox(&"focus", &"Button", focus)
	theme.set_stylebox(&"disabled", &"Button", _button_box(Color(0.11, 0.065, 0.12, 0.65), Color("#4e394d")))
	for style: StringName in [&"scroll", &"scroll_focus"]:
		var track: StyleBoxFlat = _button_box(Color("#1c1220"), Color("#4e394d"))
		track.content_margin_left = 4.0
		track.content_margin_right = 4.0
		theme.set_stylebox(style, &"VScrollBar", track)
	theme.set_stylebox(&"grabber", &"VScrollBar", _button_box(Color("#725071"), Color("#9b6891")))
	theme.set_stylebox(&"grabber_highlight", &"VScrollBar", _button_box(Color("#9b6891"), Color("#c777b5")))
	theme.set_stylebox(&"grabber_pressed", &"VScrollBar", _button_box(Color("#aa639f"), Color("#edb4d5")))
	theme.set_stylebox(&"panel", &"AcceptDialog", _button_box(Color("#25182b"), Color("#725071")))
	var input_box: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	input_box.content_margin_left = 5.0
	input_box.content_margin_right = 5.0
	theme.set_stylebox(&"normal", &"LineEdit", input_box)
	theme.set_stylebox(&"focus", &"LineEdit", focus)
	theme.set_color(&"font_color", &"LineEdit", Color("#f5e9ed"))
	theme.set_color(&"font_placeholder_color", &"LineEdit", Color("#9b829c"))
	var window: StyleBoxFlat = _button_box(Color("#25182b"), Color("#725071"))
	window.expand_margin_top = 18.0
	theme.set_stylebox(&"embedded_border", &"Window", window)
	theme.set_stylebox(&"embedded_unfocused_border", &"Window", window)
	theme.set_color(&"title_color", &"Window", Color("#f5e9ed"))
	theme.set_constant(&"title_height", &"Window", 18)
	return theme


func _button_box(fill: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	return box


func _refresh_continue() -> void:
	var button: Button = _column.get_node("Continue") as Button
	button.disabled = (_saves.call("list_slots") as Dictionary).is_empty()


func _input(event: InputEvent) -> void:
	if _loading and event is InputEventKey:
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_ESCAPE or _save_panel == null:
		return
	get_viewport().set_input_as_handled()
	var cancel_delete: Button = _save_panel.get_node_or_null("DeleteConfirmation/CancelDelete") as Button
	if cancel_delete != null:
		cancel_delete.pressed.emit()
	elif _save_panel.find_child("SaveName", true, false) != null:
		_show_slots(true)
	else:
		_close_slots()


func _show_slots(creating: bool) -> void:
	if is_instance_valid(_save_panel):
		remove_child(_save_panel)
		_save_panel.queue_free()
	_column.hide()
	var slots: Dictionary = _saves.call("list_slots")
	var total: int = mini(10, maxi(3, slots.size() + int(creating)))
	_save_panel = PanelContainer.new()
	_save_panel.name = "SaveSlots"
	_save_panel.theme = _column.theme
	var frame: StyleBoxFlat = _button_box(Color("#25182b"), Color("#725071"))
	frame.content_margin_top = 10
	frame.content_margin_bottom = 10
	frame.content_margin_left = 12
	frame.content_margin_right = 12
	_save_panel.add_theme_stylebox_override("panel", frame)
	add_child(_save_panel)
	_save_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_save_panel.offset_left = -94
	_save_panel.offset_right = 94
	var half_height: float = minf(105.0, 30.0 + total * 13.5)
	_save_panel.offset_top = -half_height
	_save_panel.offset_bottom = half_height

	var contents: VBoxContainer = VBoxContainer.new()
	contents.add_theme_constant_override("separation", 7)
	_save_panel.add_child(contents)
	var heading: Label = Label.new()
	heading.text = "Novo jogo" if creating else "Carregar jogo"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	contents.add_child(heading)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "SaveScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	contents.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)
	var back: Button = _add_button(contents, &"Back", "Voltar")
	back.pressed.connect(_close_slots)

	var visible_slots: Array[int] = []
	visible_slots.assign(slots.keys())
	for slot: int in range(1, 11):
		if visible_slots.size() >= total:
			break
		if not slots.has(slot):
			visible_slots.append(slot)
	visible_slots.sort()
	var initial_focus: Button = back
	for slot: int in visible_slots:
		var row: HBoxContainer = HBoxContainer.new()
		rows.add_child(row)
		var occupied: bool = slots.has(slot)
		var item: Button = Button.new()
		item.name = "Slot%d" % slot
		item.text = str(slots[slot]) if occupied else "Espaço %d · Vazio" % slot
		item.tooltip_text = item.text
		item.custom_minimum_size.y = 23
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		item.disabled = occupied == creating
		row.add_child(item)
		if not item.disabled and initial_focus == back:
			initial_focus = item
		if occupied:
			var erase: Button = Button.new()
			erase.name = "Delete%d" % slot
			erase.text = "×"
			erase.tooltip_text = "Apagar " + str(slots[slot])
			erase.custom_minimum_size = Vector2(22, 16)
			erase.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			row.add_child(erase)
			erase.pressed.connect(_confirm_delete.bind(slot, str(slots[slot]), creating, erase))
			item.pressed.connect(_load_slot.bind(slot))
		else:
			item.pressed.connect(_ask_name.bind(slot))
	initial_focus.grab_focus()


func _close_slots() -> void:
	_save_panel.queue_free()
	_save_panel = null
	_column.show()
	_refresh_continue()
	(_column.get_node("NewGame") as Button).grab_focus()


func _ask_name(slot: int) -> void:
	var slot_list: Control = _save_panel.get_child(0) as Control
	slot_list.hide()
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	_save_panel.add_child(content)
	var heading: Label = Label.new()
	heading.text = "Nome do save"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(heading)
	var input: LineEdit = LineEdit.new()
	input.name = "SaveName"
	input.placeholder_text = "Digite um nome"
	input.custom_minimum_size.y = 22
	input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(input)
	var status: Label = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", Color("#f1b7ce"))
	status.hide()
	content.add_child(status)
	var create: Button = _add_button(content, &"CreateSave", "Criar")
	var back: Button = _add_button(content, &"BackToSlots", "Voltar")
	var submit: Callable = func() -> void:
		if _loading:
			return
		var problem: String = _saves.call("create_slot", slot, input.text)
		if not problem.is_empty():
			status.text = problem
			status.show()
			input.grab_focus()
			return
		_load_slot(slot)
	create.pressed.connect(submit)
	input.text_submitted.connect(func(_value: String) -> void: submit.call())
	back.pressed.connect(func() -> void: _show_slots(true))
	input.grab_focus()


func _confirm_delete(slot: int, save_name: String, creating: bool, erase: Button) -> void:
	var slot_list: Control = _save_panel.get_child(0) as Control
	slot_list.hide()
	var content: VBoxContainer = VBoxContainer.new()
	content.name = "DeleteConfirmation"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 6)
	_save_panel.add_child(content)
	var heading: Label = Label.new()
	heading.text = "Apagar save?"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(heading)
	var name_label: Label = Label.new()
	name_label.text = save_name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(name_label)
	var status: Label = Label.new()
	status.text = "Não foi possível apagar o save."
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", Color("#f1b7ce"))
	status.hide()
	content.add_child(status)
	var confirm: Button = _add_button(content, &"ConfirmDelete", "Apagar")
	var cancel: Button = _add_button(content, &"CancelDelete", "Cancelar")
	confirm.pressed.connect(func() -> void:
		if _saves.call("delete_slot", slot) == OK:
			_show_slots(creating)
		else:
			status.show()
	)
	cancel.pressed.connect(func() -> void:
		content.hide()
		content.queue_free()
		slot_list.show()
		erase.grab_focus()
	)
	cancel.grab_focus()


func _show_error(message: String) -> void:
	var dialog: AcceptDialog = AcceptDialog.new()
	dialog.title = "Save"
	dialog.dialog_text = message
	dialog.theme = _column.theme
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()


func _load_slot(slot: int) -> void:
	if _loading:
		return
	var data: Dictionary = _saves.call("read_slot", slot)
	if data.is_empty():
		_show_error("Não foi possível ler esse save.")
		return
	var path: String = data.scene
	_loading = true
	_cover.show()
	_cover.color.a = 0.0
	var fade: Tween = create_tween()
	fade.tween_property(_cover, "color:a", 1.0, 0.30)
	await fade.finished
	_video.paused = true
	# Draw the black cover before constructing the destination and its LDtk data.
	await get_tree().process_frame
	var packed: PackedScene = load(path) as PackedScene
	if packed != null and _saves.call("enter_slot", slot, data, packed.instantiate()) == OK:
		return
	_cover.hide()
	_video.paused = false
	_loading = false
	_show_error("Não foi possível carregar esse save.")


func _exit_tree() -> void:
	Input.mouse_mode = _prior_mouse_mode
	if is_instance_valid(_game_cursor):
		_game_cursor.visible = _prior_cursor_visibility
