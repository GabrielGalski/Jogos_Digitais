extends CanvasLayer
## Owns the tutorial rewards, equipment lesson and departure handoff.

const ASTERION_SPEAKER: DialogueSpeaker = preload("res://resources/dialogue/speakers/asterion.tres")
const FURY_HEART: CardDefinition = preload("res://resources/cards/fury_heart.tres")
const OPENER: PackedScene = preload("res://scenes/structures/booster_opener.tscn")
const OPENER_POSITION: Vector2 = Vector2(0, -159)
const HANDOFF_POSITION: Vector2 = Vector2(0, -180)

var encounter: Node
var boss: Node
var player: Player
var arena: Node2D
var inventory: Node
var rewards: Node
var completed: bool = false
var _waiting_for_equipment: bool = false
var _opening_lesson_seen: bool = false
var _opener: Node2D
var _cutscene_camera: Camera2D
@onready var nox_bar: Range = $Nox/HP
@onready var boss_panel: Control = $Boss
@onready var boss_bar: Range = $Boss/HP


func setup(owner_encounter: Node) -> void:
	encounter = owner_encounter
	boss = encounter.boss
	player = encounter.player
	arena = boss.arena
	inventory = player.get_node("GameplayKit/Manifestations")
	rewards = get_node("/root/BoosterRewards")
	inventory.connect("equipment_menu_closed", _on_equipment_closed)
	player.health_changed.connect(_nox_health)
	player.defeated.connect(_on_player_defeated)
	boss.health_changed.connect(_boss_health)
	boss.defeated.connect(_on_boss_defeated)
	boss.defeat_animation_finished.connect(_begin_surrender)
	encounter.dialogue.dialogue_finished.connect(_on_dialogue_finished)
	_nox_health(player.health, player.max_health)
	_boss_health(boss.health, boss.max_resistance)


func _process(_delta: float) -> void:
	if encounter != null:
		boss_panel.visible = encounter.phase == encounter.Phase.BOSS


func _nox_health(current: float, maximum: float) -> void:
	nox_bar.max_value = maximum
	nox_bar.value = current


func _boss_health(current: float, maximum: float) -> void:
	boss_bar.max_value = maximum
	boss_bar.value = current


func _stop_combat() -> void:
	encounter.weapon.set_combat_enabled(false)
	encounter.horde.finish_chamber()
	encounter.effects.reset_random_seed()
	encounter.effects.camera_feedback_enabled = false
	for attack: Node in get_tree().get_nodes_in_group(&"minotaur_melee_attacks"):
		attack.queue_free()
	for shot: Node in get_tree().get_nodes_in_group(&"player_projectiles"):
		shot.queue_free()
	encounter.hint.hide()


func _on_boss_defeated() -> void:
	if player.dead or encounter.phase != encounter.Phase.BOSS:
		return
	encounter.phase = encounter.Phase.VICTORY
	_stop_combat()
	player.intro_locked = true
	player.velocity = Vector2.ZERO
	player.knockback_velocity = Vector2.ZERO
	player.body.set_motion(Vector2.ZERO)


func _begin_surrender() -> void:
	if encounter.phase != encounter.Phase.VICTORY:
		return
	_say(&"asterion_surrender", [
		"Chega. Eu me rendo.\nToma o Coração de Fúria.",
		"Acabei de conquistar essa carta. Nem tive tempo de aproveitar.",
		"⌁",
		"É uma Mutação. Equipa e vê. Quando derruba alguém com a arma, você fica mais rápido por um tempo.",
		"[shake rate=12 level=2]Ha![/shake] Você lutou comigo sem uma Mutação equipada nesse treco? Aperta I. Eu te mostro onde vai.",
	], 2)


func _say(id: StringName, texts: Array[String], nox_line: int = -1, speaker: DialogueSpeaker = ASTERION_SPEAKER) -> void:
	var sequence: DialogueSequence = DialogueSequence.new()
	sequence.sequence_id = id
	var nox: DialogueSpeaker = DialogueSpeaker.new()
	nox.display_name = "NOX"
	for index: int in range(texts.size()):
		var line: DialogueLine = DialogueLine.new()
		line.speaker = nox if index == nox_line else speaker
		line.text = "[wave amp=12 freq=4]%s[/wave]" % texts[index] if index == nox_line else texts[index]
		sequence.lines.append(line)
	encounter.dialogue.start_dialogue(sequence)


func _on_dialogue_finished(sequence_id: StringName) -> void:
	if encounter.phase != encounter.Phase.VICTORY:
		return
	match sequence_id:
		&"asterion_surrender":
			if not bool(rewards.call("grant_asterion_card", FURY_HEART)):
				_begin_surrender.call_deferred()
				return
			if not bool(rewards.call("owns", FURY_HEART)):
				_start_handoff.call_deferred()
				return
			_waiting_for_equipment = true
			inventory.set("tutorial_equip_card", FURY_HEART.card_id)
			encounter.hint.text = "[I] Equipar Coração de Fúria"
			encounter.hint.show()
			player.intro_locked = false
		&"asterion_pack_debt":
			_start_handoff.call_deferred()
		&"asterion_pedestal":
			_finish_handoff.call_deferred()
		&"asterion_opening_lesson":
			encounter.dialogue.process_mode = Node.PROCESS_MODE_INHERIT
			encounter.dialogue.remove_from_group(&"card_table_modal")
			get_tree().paused = false
			_start_pack_viewer.call_deferred()


func _on_equipment_closed() -> void:
	if not _waiting_for_equipment or encounter.phase != encounter.Phase.VICTORY:
		return
	var runtime: CardCombatRuntime = player.get_node("BoosterShooter").get("card_runtime") as CardCombatRuntime
	var mutation: CardDefinition = runtime.copy_loadout().mutation
	if mutation == null or mutation.card_id != FURY_HEART.card_id:
		return
	_waiting_for_equipment = false
	inventory.set("tutorial_equip_card", &"")
	encounter.hint.hide()
	player.intro_locked = true
	var lines: Array[String] = ["◎", "Você sabe contar. Ainda faltam três boosters.", "[shake rate=12 level=2]Guardaaaas![/shake] Tragam a mesa!"]
	_say.call_deferred(&"asterion_pack_debt", lines, 0)


func _start_handoff() -> void:
	if encounter.phase != encounter.Phase.VICTORY or is_instance_valid(_opener):
		return
	if not bool(rewards.call("queue_asterion_packs")):
		_say(&"asterion_pack_debt", ["Ainda faltam três boosters."])
		return
	if String(rewards.call("next_asterion_pack")).is_empty():
		_enable_departure()
		player.intro_locked = false
		return

	var spot: Vector2 = get_viewport().get_canvas_transform() * arena.to_global(OPENER_POSITION)
	var flash: CanvasLayer
	var cover: ColorRect
	if get_viewport().get_visible_rect().has_point(spot):
		flash = CanvasLayer.new()
		flash.name = "PedestalRevealFade"
		flash.layer = 115
		arena.add_child(flash)
		cover = ColorRect.new()
		cover.color = Color(0.10, 0.06, 0.10, 0.0)
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		flash.add_child(cover)
		var fade_in: Tween = create_tween()
		fade_in.tween_property(cover, "color:a", 1.0, 0.12)
		await fade_in.finished
	_place_opener()
	if flash != null:
		var fade_out: Tween = create_tween()
		fade_out.tween_property(cover, "color:a", 0.0, 0.16)
		await fade_out.finished
		flash.queue_free()
	var player_camera: Camera2D = boss.camera
	_cutscene_camera = Camera2D.new()
	_cutscene_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	_cutscene_camera.zoom = player_camera.zoom
	arena.add_child(_cutscene_camera)
	_cutscene_camera.global_position = player_camera.get_screen_center_position()
	_cutscene_camera.make_current()
	var pan: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pan.tween_property(_cutscene_camera, "global_position", arena.to_global(HANDOFF_POSITION), 0.65)
	await pan.finished
	_say(&"asterion_pedestal", [
		"Estão aí os boosters que eu ia abrir hoje à noite. Um de cada volume.",
		"É tudo o que eu tenho. Agora me deixa em paz.",
	])

func _place_opener() -> void:
	_opener = OPENER.instantiate() as Node2D
	_opener.name = "AsterionBoosterPedestal"
	_opener.set("interaction_enabled", false)
	_opener.set("show_reward_from_distance", true)
	_opener.set("click_interaction_enabled", false)
	_opener.set("activation_radius", 44.0)
	_opener.set("minimum_render_depth", arena.get_node("ThronePath").z_index + 1)
	arena.add_child(_opener)
	_opener.call("fit_on_platform", 39.375 / absf(arena.global_scale.x), OPENER_POSITION, 0.0)
	_opener.call("bind_player", player)
	_opener.call("defer_platform_collision")
	_opener.connect("interacted", _open_pedestal_pack)


func _finish_handoff() -> void:
	var player_camera: Camera2D = boss.camera
	var pan: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pan.tween_property(_cutscene_camera, "global_position", player_camera.get_screen_center_position(), 0.5)
	await pan.finished
	player_camera.make_current()
	player_camera.reset_smoothing()
	_cutscene_camera.queue_free()
	player.intro_locked = false
	_opener.set("interaction_enabled", true)
	_opener.set("action_prompt_enabled", true)
	encounter.hint.text = "[E] no pedestal · Arraste o mouse pela faixa para abrir"
	encounter.hint.show()


func _open_pedestal_pack() -> void:
	if not _opening_lesson_seen:
		_opening_lesson_seen = true
		encounter.hint.hide()
		encounter.dialogue.process_mode = Node.PROCESS_MODE_ALWAYS
		encounter.dialogue.add_to_group(&"card_table_modal")
		get_tree().paused = true
		_say(&"asterion_opening_lesson", [
			"[b]ABRIR UM BOOSTER[/b]\nSegure o botão esquerdo e arraste pela faixa do pacote, de uma ponta à outra.",
			"As cartas vão para a coleção. Depois de ver as cartas, pressione Espaço para voltar.",
		], -1, null)
		encounter.dialogue.reveal_current_line()
		return
	_start_pack_viewer()

func _start_pack_viewer() -> void:
	var id: String = rewards.call("next_asterion_pack")
	if not id.is_empty():
		if bool(rewards.call("open_pending", player, id, _on_pedestal_pack_closed.bind(id))):
			encounter.hint.hide()


func _on_pedestal_pack_closed(id: String) -> void:
	var next: String = rewards.call("next_asterion_pack")
	if next == id:
		if not completed:
			encounter.hint.show()
		return
	if next.is_empty():
		_opener.set("interaction_enabled", false)
		_opener.set("action_prompt_enabled", false)
	_enable_departure()


func _enable_departure() -> void:
	completed = true
	encounter.phase = encounter.Phase.FINISHED
	arena.call("enable_exit_warp")


func _on_player_defeated() -> void:
	encounter.phase = encounter.Phase.LOST
	_stop_combat()
	boss.set_physics_process(false)
	boss.actor.velocity = Vector2.ZERO
	boss._restore_camera()
	encounter.dialogue.close_dialogue()
