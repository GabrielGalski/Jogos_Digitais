extends CanvasLayer

const NAVIGATION: Script = preload("res://scripts/dungeon/world_guide_navigation.gd")
const VAMPIRE_CYCLE: Script = preload("res://scripts/game/vampire_cycle.gd")
const TRAIL: Script = preload("res://scripts/visual/world_guide_trail.gd")
const AUDIO: Script = preload("res://scripts/audio/game_sfx.gd")
const FONT: Font = preload("res://assets/font/determination.ttf")
const RESUME_SOUND: AudioStream = preload("res://assets/audio/ui/guide_resume.wav")
const GOLEM: String = "elemental_golem"
const FINAL: String = "final"
enum IntroStep { NONE, CHOOSE, CONFIRM }

const MODE_SELECTED: StringName = &"world_guide_mode_selected"
const GUIDE_OFF: StringName = &"world_guide_disabled"
const GOLD: Color = Color("#f6d670")
const MUSTARD: Color = Color("#b68836")
const FINAL_RADIUS: float = 155.0
const INTRO_TEXT: String = (
	"Parabéns por chegar até aqui, %s! Agora a aventura começa de verdade.\n\n"
	+ "No Modo guiado, siga a trilha para encontrar desafios e descobrir como as cartas mudam seu jeito de lutar. Você pode explorar fora da rota quando quiser.\n\n"
	+ "No Modo normal, você escolhe o próximo destino e explora no seu ritmo."
)
const GUIDED_CONFIRMATION: String = "A trilha dourada vai indicar seu próximo objetivo. Pressione G a qualquer momento para desligar ou reativar o guia."
const NORMAL_CONFIRMATION: String = "Explore no seu ritmo. Se quiser uma indicação de caminho, pressione G a qualquer momento para ativar o guia."
const DEFEAT_TEXT: String = "Tudo bem morrer. Você manteve suas cartas, fichas e progresso. Repita altares concluídos quando reativarem para conseguir mais cartas e ficar mais forte."
const FINAL_OPEN_TEXT: String = "Você concluiu os seis altares. O portal está aberto e você já pode enfrentar o chefe final."
const FINAL_CHALLENGE_TEXT: String = "Este é o último desafio. Atravesse o portal quando estiver pronto para enfrentar o Vampiro."
const VICTORY_RETURN_TEXT: String = (
	"Obrigado por jogar Monster Booster! Sua jornada pode continuar.\n\n"
	+ "Explore o mapa, descubra segredos e abra mais boosters para completar sua coleção. "
	+ "Os seis altares estão prontos para uma nova rodada se quiser enfrentar o Vampiro de novo."
)

var _world: Node2D
var _player: Player
var _gameplay: Node2D
var _journey: Node
var _portal: Node2D
var _dragon: Node2D
var _rewards: Node
var _pedestals: Dictionary[String, Node2D] = {}
var _cleared: Dictionary[String, bool] = {}
var _nav: NAVIGATION = NAVIGATION.new()
var _rotation: Array[String] = []
var _rotation_start: int = 0
var _enabled: bool = true
var _finished: bool = false
var _combat: bool = false
var _resume_pending: bool = false
var _target_id: String = ""
var _trail: TRAIL
var _mark_cells: PackedVector2Array
var _destination_in_marks: bool = false
var _toast: CenterContainer
var _panel: PanelContainer
var _title: Label
var _message_scroll: ScrollContainer
var _message: Label
var _choice_buttons: HBoxContainer
var _guided_button: Button
var _exit_hint: Label
var _messages: Array[Dictionary] = []
var _message_open: bool = false
var _clear_on_close: StringName = &""
var _intro_step: IntroStep = IntroStep.NONE
var _previous_mouse: Input.MouseMode
var _reticles: Array[CanvasItem] = []


func configure(world: Node2D, player: Player, gameplay: Node2D, pedestals: Array,
		journey: Node, portal: Node2D, allowed: Dictionary, layers: Array) -> void:
	_world = world
	_player = player
	_gameplay = gameplay
	_journey = journey
	_portal = portal
	_dragon = _world.get_node_or_null("DragonEncounter") as Node2D
	_rewards = get_node("/root/BoosterRewards")
	_enabled = not bool(_rewards.call("has_progress", GUIDE_OFF))
	_finished = bool(_rewards.call("has_progress", VAMPIRE_CYCLE.GUIDE_FINISHED))
	_rotation.assign(VAMPIRE_CYCLE.ALTARS)
	_rotation.insert(3, GOLEM)
	var latest_clear: int = 0
	for pedestal: Node2D in pedestals:
		var encounter: Node2D = pedestal.get("encounter") as Node2D
		var id: String = String(encounter.get("encounter_id"))
		_pedestals[id] = pedestal
		if bool(encounter.get("has_cleared_once")):
			_cleared[id] = true
			var cleared_at: int = int(_rewards.call("pedestal_first_clear_msec", id))
			if cleared_at > latest_clear and id in _rotation:
				latest_clear = cleared_at
				_rotation_start = (_rotation.find(id) + 1) % _rotation.size()
		encounter.connect(&"cleared", _on_pedestal_cleared.bind(id))
	_world.connect(&"entry_finished", _on_entry)
	_portal.connect(&"progress_changed", _on_portal_progress)
	if not _finished:
		_nav.configure(world, allowed, layers)
	_trail = TRAIL.new()
	_trail.name = "GuideTrail"
	_trail.z_index = -3
	_trail.hide()
	_world.add_child(_trail)


func _ready() -> void:
	layer = 56
	_build_toast()


func _on_entry() -> void:
	if bool(_rewards.call("has_progress", VAMPIRE_CYCLE.RETURN_NOTICE)):
		_queue_message("Sua jornada continua", VICTORY_RETURN_TEXT, &"", VAMPIRE_CYCLE.RETURN_NOTICE)
	if bool(_world.get("respawned_from_defeat")):
		_world.set("respawned_from_defeat", false)
		_queue_message("De volta à praça", DEFEAT_TEXT)
	if not _finished and not bool(_rewards.call("has_progress", MODE_SELECTED)):
		var save_name: String = str(get_node("/root/RunSaves").call("active_save_name"))
		_queue_message("Agora o jogo começa!", INTRO_TEXT % (save_name if not save_name.is_empty() else "Nox"), MODE_SELECTED)
	_queue_final_open()


func _on_pedestal_cleared(id: String) -> void:
	if not _cleared.has(id):
		_cleared[id] = true
		var index: int = _rotation.find(id)
		if index >= 0:
			_rotation_start = (index + 1) % _rotation.size()


func _on_portal_progress(_completed: int, _runes: int, charged: bool) -> void:
	if charged:
		_queue_final_open()


func _queue_final_open() -> void:
	if bool(_portal.get("ready_for_final_battle")) and not bool(_rewards.call("has_progress", VAMPIRE_CYCLE.FINAL_OPEN_SEEN)):
		_queue_message("Portal aberto", FINAL_OPEN_TEXT, VAMPIRE_CYCLE.FINAL_OPEN_SEEN)


func _next_target() -> String:
	if bool(_portal.get("ready_for_final_battle")):
		return FINAL
	for step: int in range(_rotation.size()):
		var id: String = _rotation[(_rotation_start + step) % _rotation.size()]
		if id == GOLEM:
			if is_instance_valid(_journey.get("gate")) and not bool(_journey.get("boss_defeated")):
				return GOLEM
		elif _pedestals.has(id) and not _cleared.has(id):
			return id
	return ""


func _destination(id: String) -> Vector2:
	match id:
		GOLEM:
			var gate: Node2D = _journey.get("gate") as Node2D
			return gate.global_position
		FINAL:
			return _portal.to_global(Vector2(0, 26))
		_:
			return _pedestals[id].global_position


func _in_combat() -> bool:
	return _gameplay.has_meta(&"active_pedestal_encounter") or (
		is_instance_valid(_dragon) and bool(_dragon.call("is_fighting")))


func _can_show() -> bool:
	return (bool(_world.get("entry_complete")) and not _player.dead
		and (not _player.intro_locked or _intro_step != IntroStep.NONE)
		and not get_tree().paused and not get_tree().has_group(DialogueBox.ACTIVE_GROUP)
		and not get_tree().has_group(&"card_table_modal"))


func _input(event: InputEvent) -> void:
	if not _message_open or not _toast.visible or not _can_show() or _in_combat():
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code != KEY_E:
		return
	get_viewport().set_input_as_handled()
	if not key.echo and _intro_step != IntroStep.CHOOSE:
		if _intro_step == IntroStep.CONFIRM:
			_intro_step = IntroStep.NONE
			_player.intro_locked = false
		if _clear_on_close != &"":
			_rewards.call("set_progress", _clear_on_close, false)
			_clear_on_close = &""
		_message_open = false
		_toast.hide()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or _finished or _intro_step != IntroStep.NONE or not _can_show():
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code != KEY_G:
		return
	_enabled = not _enabled
	_rewards.call("set_progress", GUIDE_OFF, not _enabled)
	get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if not _enabled or _finished or not _can_show() or _in_combat():
		return
	if not _nav.ready:
		_nav.advance_build()
		return
	var target: String = _next_target()
	if target.is_empty():
		_target_id = ""
		return
	_target_id = target
	var origin: Vector2 = _world.to_local(_player.global_position)
	var marks: PackedVector2Array = _nav.trail_marks(origin, _world.to_local(_destination(target)))
	if marks == _mark_cells and _destination_in_marks == _nav.destination_in_marks:
		return
	_mark_cells = marks
	_destination_in_marks = _nav.destination_in_marks
	var projected: PackedVector2Array
	for point: Vector2 in marks:
		var height: float = float(_world.call("_terrain_and_warp_height", _world.to_global(point)))
		projected.append(point - Vector2(0.0, height))
	_trail.set_marks(projected, _destination_in_marks)


func _process(_delta: float) -> void:
	var in_combat: bool = _in_combat()
	if _combat and not in_combat and _enabled and not _finished and not _player.dead:
		_resume_pending = true
	_combat = in_combat
	var show_ui: bool = _can_show() and not in_combat
	_update_toast(show_ui)
	if not show_ui or _finished or _intro_step != IntroStep.NONE:
		_trail.hide()
		return
	var target: String = _next_target()
	if target == FINAL and _player.global_position.distance_to(_destination(FINAL)) <= FINAL_RADIUS:
		_finished = true
		_resume_pending = false
		_trail.hide()
		_queue_message("O último desafio", FINAL_CHALLENGE_TEXT, VAMPIRE_CYCLE.GUIDE_FINISHED)
		_update_toast(true)
		return
	if target.is_empty() or target != _target_id or not _enabled or _mark_cells.is_empty():
		_trail.hide()
		return
	_trail.show()
	if _resume_pending:
		AUDIO.play(self, RESUME_SOUND, -17.0)
		_resume_pending = false


func _build_toast() -> void:
	_toast = CenterContainer.new()
	_toast.name = "GuideMessage"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(254.0, 186.0)
	_toast.add_child(_panel)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color("#2a1b2c")
	style.border_color = MUSTARD
	style.set_border_width_all(1)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override(&"panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 8)
	_panel.add_child(column)
	_title = _toast_label(column, 12, GOLD)
	_message_scroll = ScrollContainer.new()
	_message_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_message_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_message_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_message_scroll)
	_message = _toast_label(_message_scroll, 9, Color("#f4e4ea"))
	_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.add_theme_constant_override(&"line_spacing", 4)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_choice_buttons = HBoxContainer.new()
	_choice_buttons.add_theme_constant_override(&"separation", 6)
	column.add_child(_choice_buttons)
	_guided_button = _mode_button("Modo guiado", true)
	_mode_button("Modo normal", false)
	_choice_buttons.hide()
	_exit_hint = _toast_label(column, 10, GOLD)
	_exit_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_exit_hint.text = "[E] Sair"
	_toast.hide()


func _toast_label(parent: Control, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override(&"font", FONT)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	return label


func _mode_button(text: String, guided: bool) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size.y = 24.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override(&"font", FONT)
	button.add_theme_font_size_override(&"font_size", 10)
	button.add_theme_color_override(&"font_color", Color("#f4e4ea"))
	button.add_theme_color_override(&"font_hover_color", GOLD)
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color("#3d2942") if state == &"normal" else Color("#513847")
		style.border_color = MUSTARD if state == &"normal" else GOLD
		style.set_border_width_all(1)
		if state == &"focus":
			style.draw_center = false
		button.add_theme_stylebox_override(state, style)
	_choice_buttons.add_child(button)
	button.pressed.connect(_choose_mode.bind(guided))
	return button


func _open_mode_choice() -> void:
	_intro_step = IntroStep.CHOOSE
	_player.intro_locked = true
	_previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for node: Node in get_tree().get_nodes_in_group(&"gameplay_aim_reticle"):
		var reticle: CanvasItem = node as CanvasItem
		if reticle != null and reticle.visible:
			_reticles.append(reticle)
			reticle.hide()
	_panel.custom_minimum_size = Vector2(340.0, 234.0)
	_exit_hint.hide()
	_choice_buttons.show()
	_guided_button.grab_focus.call_deferred()


func _choose_mode(guided: bool) -> void:
	if _intro_step != IntroStep.CHOOSE:
		return
	_restore_choice_cursor()
	_intro_step = IntroStep.CONFIRM
	_enabled = guided
	_rewards.call("set_progress", GUIDE_OFF, not guided)
	_rewards.call("mark_progress", MODE_SELECTED)
	_title.text = "Modo guiado" if guided else "Modo normal"
	_message.text = GUIDED_CONFIRMATION if guided else NORMAL_CONFIRMATION
	_message_scroll.scroll_vertical = 0
	_panel.custom_minimum_size = Vector2(254.0, 186.0)
	_choice_buttons.hide()
	_exit_hint.show()


func _restore_choice_cursor() -> void:
	Input.mouse_mode = _previous_mouse
	for reticle: CanvasItem in _reticles:
		if is_instance_valid(reticle):
			reticle.show()
	_reticles.clear()


func _exit_tree() -> void:
	if _intro_step == IntroStep.CHOOSE:
		_restore_choice_cursor()


func _queue_message(title: String, message: String, flag: StringName = &"", clear_on_close: StringName = &"") -> void:
	if flag != &"" and _messages.any(func(item: Dictionary) -> bool: return item.flag == flag):
		return
	if clear_on_close != &"" and (_clear_on_close == clear_on_close or
			_messages.any(func(item: Dictionary) -> bool: return item.clear_on_close == clear_on_close)):
		return
	_messages.append({"title": title, "message": message, "flag": flag, "clear_on_close": clear_on_close})


func _update_toast(show_ui: bool) -> void:
	if not show_ui:
		_toast.hide()
		return
	if not _message_open and not _messages.is_empty():
		var item: Dictionary = _messages.pop_front()
		_title.text = item.title
		_message.text = item.message
		_message_scroll.scroll_vertical = 0
		_message_open = true
		_clear_on_close = item.clear_on_close
		if item.flag == MODE_SELECTED:
			_open_mode_choice()
		elif item.flag != &"":
			_rewards.call("mark_progress", item.flag)
	_toast.visible = _message_open
