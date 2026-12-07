extends CanvasLayer
## Equipment stays separate from ownership and the paused gameplay scene.

const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const SHOWCASE: Script = preload("res://scripts/cards/card_showcase.gd")
const FONT: Font = preload("res://assets/font/determination.ttf")
const BACKGROUND: Texture2D = preload("res://assets/UI/card_change_bg.png")
const BLUR: Shader = preload("res://shaders/collection_backdrop.gdshader")
const ART_DIR: String = "res://assets/UI/card_changer/"
const DESIGN: Vector2 = Vector2(960, 540)
const EQUIPPED_PANEL: Rect2 = Rect2(38, 105, 380, 364)
const COLLECTION_PANEL: Rect2 = Rect2(435, 105, 487, 364)
const SLOT_SIZE: Vector2 = Vector2(102, 180)
const SLOT_CAPTION_WIDTH: float = 112.0
const SLOT_CAPTION_HEIGHT: float = 26.0
const CAROUSEL_CENTER: Vector2 = Vector2(241, 126)
const CARD_WIDTH: float = 126.0
const SLEEVE_SIZE: Vector2 = Vector2(220, 376)
const SELECTION_METHODS: Array[StringName] = [&"select_model", &"select_infusion", &"select_mutation"]

var controller: Node
var tutorial_card: StringName = &""
var _tutorial_panel: Control
var _help_panel: Control
var _help_button: Button
var _stage: Control
var _slot_frames: Array[StyleBoxFlat] = []
var _tab_frames: Array[StyleBoxFlat] = []
var _slot_counts: Array[Label] = []
var _slot_faces: Array[CardFace] = []
var _empty_labels: Array[Label] = []
var _carousel: Control
var _arrow_left: TextureButton
var _arrow_right: TextureButton
var _equip: TextureButton
var _equip_label: Label
var _empty_collection: Label
var _counter: Label
var _slider: HSlider
var _all: Array[CardDefinition] = []
var _available: Array[CardDefinition] = []
var _equipped: Array[CardDefinition] = []
var _faces: Dictionary[StringName, Node2D] = {}
var _visible_ids: Array[StringName] = []
var _front_id: StringName = &""
var _page: int = 0
var _aspect: int = CardDefinition.Kind.MANIFESTATION
var _slide: Tween
var _cursor: CanvasLayer
var _cursor_visible: bool
var _mouse_mode: Input.MouseMode
var _previous_pause: bool
var _showcase: SHOWCASE


func _ready() -> void:
	add_to_group(&"card_table_modal")
	_previous_pause = get_tree().paused
	get_tree().paused = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cursor = get_node_or_null("/root/GameCursor") as CanvasLayer
	if _cursor != null:
		_cursor_visible = _cursor.visible
		_cursor.hide()
	_all = CATALOG.implemented_cards()
	_build()
	_showcase = SHOWCASE.new()
	add_child(_showcase)
	_refresh(tutorial_card)
	get_node("/root/BoosterRewards").connect("progress_changed", _refresh_inventory)
	if not tutorial_card.is_empty():
		_show_tutorial()
	_fit()
	get_viewport().size_changed.connect(_fit)


func _process(delta: float) -> void:
	if _help_panel != null or is_instance_valid(_tutorial_panel) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_showcase.clear()
		return
	var pointer: Vector2 = _showcase.pointer_position()
	for face: CardFace in _slot_faces:
		var bounds: Rect2 = face.get_global_transform_with_canvas() * face.get_rect()
		if face.visible and bounds.has_point(pointer):
			_showcase.track(face.definition, bounds, delta)
			return
	var binder_bounds: Rect2 = _carousel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _carousel.size)
	if (_slide == null or not _slide.is_running()) and binder_bounds.has_point(pointer):
		var hovered: CardFace = null
		var hovered_depth: int = -1
		for id: StringName in _visible_ids:
			var page: Node2D = _faces[id]
			var sleeve: Sprite2D = page.get_node("Sleeve") as Sprite2D
			var bounds: Rect2 = sleeve.get_global_transform_with_canvas() * sleeve.get_rect()
			if page.z_index > hovered_depth and bounds.has_point(pointer):
				hovered = page.get_node("Face") as CardFace
				hovered_depth = page.z_index
		if hovered != null:
			_showcase.track(hovered.definition, hovered.get_global_transform_with_canvas() * hovered.get_rect(), delta)
			return
	_showcase.clear()


func _exit_tree() -> void:
	get_tree().paused = _previous_pause
	Input.mouse_mode = _mouse_mode
	if is_instance_valid(_cursor):
		_cursor.visible = _cursor_visible
	if is_instance_valid(controller):
		controller.call("suspend_trigger")


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if _help_panel == null or key == null or not key.pressed or key.echo:
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code in [KEY_ESCAPE, KEY_I, KEY_BACKSPACE]:
		_dismiss_help()
	elif code not in [KEY_LEFT, KEY_RIGHT]:
		return
	get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if is_instance_valid(_tutorial_panel) and (key.physical_keycode == KEY_E or key.keycode == KEY_E):
		_dismiss_tutorial()
		get_viewport().set_input_as_handled()
		return
	match key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode:
		KEY_I, KEY_BACKSPACE:
			queue_free()
		KEY_LEFT:
			_go_relative(-1)
		KEY_RIGHT:
			_go_relative(1)
		_:
			return
	get_viewport().set_input_as_handled()


func _modal_shade(node_name: String) -> ColorRect:
	var shade: ColorRect = ColorRect.new()
	shade.name = node_name
	shade.color = Color(0.055, 0.03, 0.07, 0.76)
	shade.z_index = 10
	shade.size = DESIGN
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.add_child(shade)
	return shade


func _show_tutorial() -> void:
	var shade: ColorRect = _modal_shade("EquipmentTutorial")
	_tutorial_panel = shade
	var panel: Panel = Panel.new()
	_place(panel, Rect2(130, 98, 700, 344))
	var border: StyleBoxFlat = StyleBoxFlat.new()
	border.bg_color = Color("#25182e")
	border.border_color = Color("#b28cc2")
	border.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", border)
	shade.add_child(panel)
	_label(shade, "Equipar cartas", Rect2(150, 115, 660, 40), 34)
	_label(shade, "Manifestação · Define o disparo de Nox\nInfusão · Acrescenta um efeito ao ataque\nMutação · Concede um poder a Nox",
		Rect2(152, 165, 656, 104), 25)
	_label(shade, 'Selecione Coração de Fúria e clique em "Equipar".\nUse I para voltar à arena.',
		Rect2(152, 278, 656, 72), 23)
	var done: Button = Button.new()
	done.text = "Entendi [E]"
	done.add_theme_font_override("font", FONT)
	done.add_theme_font_size_override("font_size", 22)
	_bind_button(done, shade, Rect2(390, 371, 180, 42), _dismiss_tutorial)
	done.focus_mode = Control.FOCUS_ALL
	done.grab_focus()


func _dismiss_tutorial() -> void:
	_tutorial_panel.hide()
	_tutorial_panel.queue_free()
	_tutorial_panel = null


func _build_help_button() -> void:
	_help_button = Button.new()
	_help_button.name = "EquipmentHelpButton"
	_help_button.text = "?"
	_help_button.accessibility_name = "Como trocar cartas"
	_help_button.add_theme_font_override("font", FONT)
	_help_button.add_theme_font_size_override("font_size", 23)
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		_help_button.add_theme_color_override(state, Color("#f3e0d5"))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.set_corner_radius_all(19)
		style.set_border_width_all(2)
		style.bg_color = Color("#3d2a46") if state == "hover" else Color("#25182e")
		style.border_color = Color("#dec0e9") if state != "normal" else Color("#9673a0")
		style.draw_center = state != "focus"
		_help_button.add_theme_stylebox_override(state, style)
	_bind_button(_help_button, _stage, Rect2(DESIGN.x - 62, 477, 38, 38), _show_help)
	_help_button.focus_mode = Control.FOCUS_ALL


func _show_help() -> void:
	_showcase.clear()
	_help_button.focus_mode = Control.FOCUS_NONE
	var shade: ColorRect = _modal_shade("EquipmentHelp")
	_help_panel = shade
	var panel: Panel = Panel.new()
	panel.name = "HelpPanel"
	_place(panel, Rect2(116, 59, 728, 422))
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color("#25182e")
	style.border_color = Color("#b28cc2")
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel", style)
	shade.add_child(panel)
	_label(panel, "Como trocar cartas", Rect2(84, 19, 560, 44), 33)

	var body: RichTextLabel = RichTextLabel.new()
	body.name = "Instructions"
	_place(body, Rect2(38, 75, 652, 323))
	body.bbcode_enabled = true
	body.scroll_active = false
	body.add_theme_font_override("normal_font", FONT)
	body.add_theme_font_size_override("normal_font_size", 19)
	body.add_theme_color_override("default_color", Color("#f3e0d5"))
	body.add_theme_constant_override("line_separation", 2)
	var aspects: Array[String] = ["define o disparo de Nox.", "adiciona um efeito ao ataque.", "dá um poder a Nox."]
	var lines: PackedStringArray = [
		"À esquerda ficam suas cartas equipadas.",
		"À direita estão as cartas que você tem para equipar.",
		"",
		"Você pode equipar uma carta de cada aspecto.",
	]
	for kind: int in range(aspects.size()):
		lines.append("[color=#%s]%s[/color] %s" % [CardFace.ASPECT_COLORS[kind].to_html(false), CardFace.ASPECT_NAMES[kind], aspects[kind]])
	lines.append_array([
		"",
		"Escolha o aspecto e a carta à direita.",
		"Clique em Equipar ou Substituir.",
		"Para desequipar, clique na carta à esquerda.",
	])
	body.text = "\n".join(lines)
	panel.add_child(body)
	var close: TextureButton = _button(panel, "close_button", Rect2(671, 22, 34, 34), _dismiss_help, "Fechar ajuda")
	close.name = "CloseHelp"
	close.accessibility_name = "Fechar ajuda"
	close.focus_mode = Control.FOCUS_ALL
	close.grab_focus()


func _dismiss_help() -> void:
	_help_panel.hide()
	_help_panel.queue_free()
	_help_panel = null
	_help_button.focus_mode = Control.FOCUS_ALL
	_help_button.grab_focus()


func _build() -> void:
	var copy: BackBufferCopy = BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = BLUR
	backdrop.material = material
	add_child(backdrop)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_stage)

	var background_region: AtlasTexture = AtlasTexture.new()
	background_region.atlas = BACKGROUND
	background_region.region = Rect2(12, 12, 168, 135)
	var background: TextureRect = _image(_stage, Rect2(12, 12, 936, 516), background_region)
	background.modulate.a = 0.88
	_label(_stage, "Troca de cartas", Rect2(0, 26, DESIGN.x, 46), 36)
	_button(_stage, "close_button", Rect2(884, 32, 34, 32), queue_free, "Fechar")
	_panel(EQUIPPED_PANEL, "equipped_frame")
	_panel(COLLECTION_PANEL, "collection_frame")

	var slot_gap: float = (EQUIPPED_PANEL.size.x - SLOT_SIZE.x * 3.0) / 4.0
	var row_y: float = 197.0
	for kind: int in range(3):
		var x: float = EQUIPPED_PANEL.position.x + slot_gap + kind * (SLOT_SIZE.x + slot_gap)
		var bounds: Rect2 = Rect2(Vector2(x, row_y).round(), SLOT_SIZE)
		var center: Vector2 = bounds.get_center()
		_slot_frames.append(_aspect_frame(bounds.grow(5), kind))
		_image(_stage, bounds, _texture("slot"))
		var face: CardFace = CardFace.new()
		face.position = center
		face.scale = Vector2.ONE * (86.0 / CardFace.ART_BOUNDS.size.x)
		_stage.add_child(face)
		_slot_faces.append(face)
		_empty_labels.append(_label(_stage, "Vazio", Rect2(bounds.position.x, center.y - 20, SLOT_SIZE.x, 40), 19))
		var hit: Button = _hitbox(_stage, bounds, _slot_clicked.bind(kind))
		hit.name = ["ManifestationSlot", "InfusionSlot", "MutationSlot"][kind]
		hit.accessibility_name = "Desequipar " + CardFace.ASPECT_NAMES[kind].to_lower()
		_image(_stage, Rect2(center.x - 11, 145, 22, 22), CardFace.ASPECT_ICONS[kind])
		var caption_bounds: Rect2 = Rect2(center.x - SLOT_CAPTION_WIDTH * 0.5, 167, SLOT_CAPTION_WIDTH, SLOT_CAPTION_HEIGHT)
		var caption: Label = _label(_stage, CardFace.ASPECT_NAMES[kind], caption_bounds, 14)
		caption.add_theme_color_override("font_color", CardFace.ASPECT_COLORS[kind])
		caption.name = String(hit.name) + "Caption"
		_slot_counts.append(_label(_stage, "", Rect2(center.x - 34, 386, 68, 27), 19))
		if not tutorial_card.is_empty():
			var lesson: Array[String] = ["Forma do\ndisparo", "Efeito do\nataque", "Poder de\nNox"]
			_label(_stage, lesson[kind], Rect2(caption_bounds.position.x, 476, SLOT_CAPTION_WIDTH, 49), 17)
			if kind == CardDefinition.Kind.MUTATION:
				caption.add_theme_color_override("font_color", Color("#f5d976"))

	for kind: int in range(3):
		var bounds: Rect2 = Rect2(450 + 154 * kind, 116, 146, 33)
		_tab_frames.append(_aspect_frame(bounds, kind))
		_image(_stage, Rect2(bounds.position + Vector2(8, 7), Vector2(19, 19)), CardFace.ASPECT_ICONS[kind])
		var caption: Label = _label(_stage, CardFace.ASPECT_NAMES[kind], Rect2(bounds.position + Vector2(30, 0), Vector2(110, 33)), 14)
		caption.add_theme_color_override("font_color", CardFace.ASPECT_COLORS[kind])
		var tab: Button = _hitbox(_stage, bounds, _select_aspect.bind(kind))
		tab.name = "AspectTab%d" % kind
		tab.accessibility_name = CardFace.ASPECT_NAMES[kind]

	_carousel = Control.new()
	_carousel.clip_contents = true
	_place(_carousel, Rect2(438, 150, 481, 255))
	_stage.add_child(_carousel)
	_hitbox(_stage, Rect2(486, 188, 106, 175), _go_relative.bind(-1))
	_hitbox(_stage, Rect2(767, 188, 106, 175), _go_relative.bind(1))
	_arrow_left = _button(_stage, "arrow_left", Rect2(450, 248, 36, 42), _go_relative.bind(-1), "Carta anterior")
	_arrow_right = _button(_stage, "arrow_right", Rect2(870, 248, 36, 42), _go_relative.bind(1), "Próxima carta")
	_equip = _button(_stage, "equip_button", Rect2(774, 418, 125, 39), _equip_current, "")
	_equip_label = _label(_equip, "Equipar", Rect2(0, 0, 125, 35), 19)
	_counter = _label(_stage, "", Rect2(680, 404, 85, 23), 16)
	_empty_collection = _label(_stage, "Nenhuma alternativa", Rect2(495, 242, 365, 68), 19)
	_build_slider()
	_build_help_button()


func _build_slider() -> void:
	_slider = HSlider.new()
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.step = 1.0
	_slider.add_theme_icon_override("grabber", _texture("scroll_thumb_normal"))
	_slider.add_theme_icon_override("grabber_highlight", _texture("scroll_thumb_hover"))
	_slider.add_theme_icon_override("grabber_disabled", _texture("scroll_thumb_disabled"))
	var track: StyleBoxTexture = StyleBoxTexture.new()
	track.texture = _texture("scroll_track")
	track.texture_margin_left = 2
	track.texture_margin_right = 2
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	_slider.add_theme_stylebox_override("slider", track)
	_slider.add_theme_stylebox_override("grabber_area", StyleBoxEmpty.new())
	_slider.add_theme_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	_place(_slider, Rect2(497, 407, 180, 17))
	_stage.add_child(_slider)
	_slider.value_changed.connect(func(value: float) -> void: _go_to(roundi(value)))


func _aspect_frame(rect: Rect2, kind: int) -> StyleBoxFlat:
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(4)
	var panel: Panel = Panel.new()
	_place(panel, rect)
	panel.add_theme_stylebox_override("panel", frame)
	_stage.add_child(panel)
	_tint_aspect_frame(frame, kind, false)
	return frame


func _tint_aspect_frame(frame: StyleBoxFlat, kind: int, active: bool) -> void:
	var color: Color = CardFace.ASPECT_COLORS[kind]
	frame.bg_color = Color(color, 0.12 if active else 0.03)
	frame.border_color = Color(color, 1.0 if active else 0.32)
	frame.shadow_color = Color(color, 0.30)
	frame.shadow_size = 3 if active else 0


func _panel(rect: Rect2, id: String) -> void:
	var panel: NinePatchRect = NinePatchRect.new()
	panel.name = id
	panel.texture = _texture(id)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		panel.set_patch_margin(side, 10)
	_place(panel, rect)
	_stage.add_child(panel)


func _texture(id: String) -> Texture2D:
	return load(ART_DIR + id + ".png") as Texture2D


func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _image(parent: Control, rect: Rect2, texture: Texture2D) -> TextureRect:
	var art: TextureRect = TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture = texture
	_place(art, rect)
	parent.add_child(art)
	return art


func _label(parent: Control, value: String, rect: Rect2, font_size: int) -> Label:
	var text: Label = Label.new()
	text.text = value
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_override("font", FONT)
	text.add_theme_font_size_override("font_size", font_size)
	text.add_theme_color_override("font_color", Color("#f3e0d5"))
	_place(text, rect)
	parent.add_child(text)
	return text


func _button(parent: Control, id: String, rect: Rect2, action: Callable, hint: String) -> TextureButton:
	var button: TextureButton = TextureButton.new()
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_SCALE
	button.texture_normal = _texture(id + "_normal")
	button.texture_hover = _texture(id + "_hover")
	button.texture_pressed = _texture(id + "_pressed")
	button.texture_disabled = _texture(id + "_disabled")
	button.tooltip_text = hint
	_bind_button(button, parent, rect, action)
	return button


func _hitbox(parent: Control, rect: Rect2, action: Callable) -> Button:
	var button: Button = Button.new()
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_bind_button(button, parent, rect, action)
	return button


func _bind_button(button: BaseButton, parent: Control, rect: Rect2, action: Callable) -> void:
	_place(button, rect)
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	const SFX: Script = preload("res://scripts/audio/game_sfx.gd")
	button.pressed.connect(func() -> void:
		SFX.ui_click(button)
		action.call()
	)
	parent.add_child(button)


func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var factor: float = minf(view.x / DESIGN.x, view.y / DESIGN.y)
	_stage.scale = Vector2.ONE * factor
	_stage.position = (view - DESIGN * factor) * 0.5


func _refresh(focus_id: StringName = &"") -> void:
	var runtime: CardCombatRuntime = (controller.get("gun") as Node).get("card_runtime") as CardCombatRuntime
	var loadout: CardLoadout = runtime.copy_loadout()
	_equipped = [loadout.manifestation, loadout.infusion, loadout.mutation]
	_available.clear()
	var rewards: Node = get_node("/root/BoosterRewards")
	if not focus_id.is_empty():
		for card: CardDefinition in _all:
			if card.card_id == focus_id:
				_aspect = card.get_kind()
				break
	for definition: CardDefinition in _all:
		if definition.get_kind() != _aspect or not bool(rewards.call("owns", definition)):
			continue
		var slot_card: CardDefinition = _equipped[definition.get_kind()]
		if slot_card == null or definition.card_id != slot_card.card_id:
			if definition.card_id == focus_id:
				_page = _available.size()
			_available.append(definition)
	for kind: int in range(_equipped.size()):
		var definition: CardDefinition = _equipped[kind]
		_slot_faces[kind].visible = definition != null
		_empty_labels[kind].visible = definition == null
		_slot_counts[kind].text = "1/1" if definition != null else "0/1"
		if definition != null:
			_slot_faces[kind].configure(definition, true)
			_slot_faces[kind].set_copy_count(rewards.call("card_count", definition))
	_go_to(_page, true)


func _refresh_inventory() -> void:
	_refresh(_front_id)


func _select_aspect(kind: int) -> void:
	if _aspect != kind:
		_aspect = kind
		_page = 0
		_showcase.clear()
		_refresh()


func _slot_clicked(kind: int) -> void:
	var definition: CardDefinition = _equipped[kind]
	if definition != null:
		if bool(controller.call(SELECTION_METHODS[kind], -1)):
			_refresh(definition.card_id)
		return
	_select_aspect(kind)


func _equip_current() -> void:
	if _available.is_empty():
		return
	var card: CardDefinition = _available[_page]
	var kind: int = card.get_kind()
	var index: int = -1
	if kind == CardDefinition.Kind.MANIFESTATION:
		var models: Array[ProceduralManifestationModel] = controller.call("available_models")
		for model_index: int in range(models.size()):
			if models[model_index].card.card_id == card.card_id:
				index = model_index
				break
	else:
		index = CATALOG.INFUSIONS.find(card) if kind == CardDefinition.Kind.INFUSION else CATALOG.MUTATIONS.find(card)
	if index >= 0 and bool(controller.call(SELECTION_METHODS[kind], index)):
		var replaced: CardDefinition = _equipped[kind]
		_refresh(replaced.card_id if replaced != null else &"")


func _go_relative(step: int) -> void:
	if _available.size() > 1:
		_go_to(posmod(_page + step, _available.size()), false, step)


func _go_to(index: int, refresh: bool = false, movement: int = 0) -> void:
	var next: int = clampi(index, 0, maxi(_available.size() - 1, 0))
	var direction: int = movement if movement != 0 else signi(next - _page)
	if direction == 0 and not refresh:
		return
	_page = next
	_counter.text = "%d/%d" % [0 if _available.is_empty() else _page + 1, _available.size()]
	_arrow_left.disabled = _available.size() <= 1
	_arrow_right.disabled = _available.size() <= 1
	_equip.disabled = _available.is_empty()
	_slider.max_value = maxi(0, _available.size() - 1)
	_slider.editable = _available.size() > 1
	_slider.set_value_no_signal(_page)
	for kind: int in range(_slot_frames.size()):
		_tint_aspect_frame(_slot_frames[kind], kind, kind == _aspect)
		_tint_aspect_frame(_tab_frames[kind], kind, kind == _aspect)
	var replacing: CardDefinition = _equipped[_aspect]
	_equip_label.text = "Substituir" if replacing != null and not _available.is_empty() else "Equipar"
	_equip.accessibility_name = _equip_label.text
	_empty_collection.visible = _available.is_empty()
	_render_faces(direction if not refresh else 0)


func _render_faces(direction: int) -> void:
	if _slide != null and _slide.is_running():
		_slide.kill()
		_prune_faces()
	var previous_front: Node2D = _faces.get(_front_id) as Node2D
	_front_id = &""
	_visible_ids.clear()
	if direction != 0:
		_slide = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var rewards: Node = get_node("/root/BoosterRewards")
	for side: int in range(-1, 2):
		var index: int = _page + side
		if _available.size() >= 3:
			index = posmod(index, _available.size())
		if index < 0 or index >= _available.size():
			continue
		var definition: CardDefinition = _available[index]
		var id: StringName = definition.card_id
		_visible_ids.append(id)
		if side == 0:
			_front_id = id
		if not _faces.has(id):
			var page: Node2D = _make_sleeved_card(definition)
			_faces[id] = page
			_pose(page, side + direction, false)
		var page: Node2D = _faces[id]
		var face: CardFace = page.get_node("Face") as CardFace
		face.set_copy_count(rewards.call("card_count", definition))
		_pose(page, side, direction != 0)
	if direction != 0:
		for id: StringName in _faces:
			if id in _visible_ids:
				continue
			var page: Node2D = _faces[id]
			page.z_index = -1
			_slide.tween_property(page, "position:x", page.position.x - direction * 88.0, 0.20)
			_slide.tween_property(page, "modulate:a", 0.0, 0.20)
		var next_front: Node2D = _faces.get(_front_id) as Node2D
		if previous_front != null and next_front != null and previous_front != next_front:
			var previous_depth: int = previous_front.z_index
			previous_front.z_index = 4
			next_front.z_index = 3
			_slide.tween_callback(func() -> void:
				previous_front.z_index = previous_depth
				next_front.z_index = 4
			).set_delay(0.09)
		_slide.finished.connect(_prune_faces)
	else:
		_prune_faces()


func _make_sleeved_card(definition: CardDefinition) -> Node2D:
	var page: Node2D = Node2D.new()
	var sleeve: Sprite2D = Sprite2D.new()
	sleeve.name = "Sleeve"
	sleeve.texture = _texture("card_sleeve")
	sleeve.scale = SLEEVE_SIZE / sleeve.texture.get_size()
	page.add_child(sleeve)
	var face: CardFace = CardFace.new()
	face.name = "Face"
	page.add_child(face)
	_carousel.add_child(page)
	face.configure(definition, true)
	return page


func _pose(page: Node2D, side: int, animate: bool) -> void:
	var distance: int = absi(side)
	var point: Vector2 = CAROUSEL_CENTER + Vector2(side * 132, distance * 13)
	var ratio: float = (CARD_WIDTH / CardFace.ART_BOUNDS.size.x) * (1.0 if side == 0 else 0.79)
	var size: Vector2 = Vector2.ONE * ratio
	var tint: Color = Color.WHITE if side == 0 else Color(0.67, 0.60, 0.70, 1.0 if distance == 1 else 0.0)
	page.z_index = 4 if side == 0 else 2 if distance == 1 else 1
	if animate:
		_slide.tween_property(page, "position", point, 0.22)
		_slide.tween_property(page, "scale", size, 0.22)
		_slide.tween_property(page, "modulate", tint, 0.22)
	else:
		page.position = point
		page.scale = size
		page.modulate = tint


func _prune_faces() -> void:
	for id: StringName in _faces.keys():
		if id not in _visible_ids:
			_faces[id].hide()
			_faces[id].queue_free()
			_faces.erase(id)
