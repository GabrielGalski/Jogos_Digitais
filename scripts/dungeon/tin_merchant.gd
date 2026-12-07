extends Node2D

const PROMPT: Script = preload("res://scripts/visual/world_action_prompt.gd")
const BOX: PackedScene = preload("res://tools/dialogue system/dialogue_box.tscn")
const GUIDE = preload("res://scripts/dungeon/tin_dialogue.gd")
const MARKED: Array[Texture2D] = [
	preload("res://assets/merchant/merchant_idle1.png"),
	preload("res://assets/merchant/merchant_idle2.png"),
	preload("res://assets/merchant/merchant_idle3.png"),
]
const CLEAN: Array[Texture2D] = [
	preload("res://assets/merchant/merchant_idle_clean1.png"),
	preload("res://assets/merchant/merchant_idle_clean2.png"),
	preload("res://assets/merchant/merchant_idle_clean3.png"),
]
const TALK: Texture2D = preload("res://assets/merchant/merchant_talk.png")
const TRADE: Texture2D = preload("res://assets/merchant/trading.png")
const GRASS: Texture2D = preload("res://assets/tiles/floor/grass_tileset.png")
const PLAZA_TINT: Color = Color(0.87, 0.80, 0.89)
const IDLE_FPS: float = 2.0
const INTRO_SEEN: StringName = &"tin_introduction_seen"
const INTERACTION_RANGE: float = 48.0

var _player: Player
var _world: Node2D
var _pedestals: Array
var _walkable: Dictionary
var _session: Node
var _sprite: AnimatedSprite2D
var _prompt: Sprite2D
var _dialogue: DialogueBox
var _guide: GUIDE = GUIDE.new()
var _height: float
var _opening_left: float = 0.0
var _voice_elapsed: float = 0.0
var _tin_speaking: bool = false
var merchant_id: StringName = &"tin"
var merchant_name: String = "Tin"
var merchant_tint: Color = PLAZA_TINT
var _trading: bool = false


func configure(player: Player, world: Node2D, pedestals: Array, walkable: Dictionary, height: float) -> void:
	_player = player
	_world = world
	_pedestals = pedestals
	_walkable = walkable
	_height = height
	_session = get_node("/root/BoosterRewards")
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_add_contact_shadow()
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "TinSprite"
	_sprite.offset = Vector2(-33, -48)
	_sprite.centered = false
	_sprite.position.y = -height
	_sprite.self_modulate = merchant_tint
	_sprite.sprite_frames = SpriteFrames.new()
	_add_clip(&"idle", MARKED)
	_add_clip(&"idle_clean", CLEAN)
	_add_clip(&"talk", [TALK])
	_add_clip(&"trade", [TRADE])
	add_child(_sprite)
	_sprite.play(&"idle_clean" if _introduced() else &"idle")
	_add_grass_tuft(Rect2(16, 52, 16, 12), Vector2(-15, -1))
	_add_grass_tuft(Rect2(18, 68, 12, 12), Vector2(15, 2))

	_prompt = PROMPT.new() as Sprite2D
	add_child(_prompt)
	_prompt.call("configure", Vector2(0, -height - 43.0))

	var body: StaticBody2D = StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var footprint: CollisionShape2D = CollisionShape2D.new()
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(26, 8)
	footprint.shape = shape
	footprint.position.y = -4.0
	body.add_child(footprint)
	add_child(body)


func _add_clip(id: StringName, textures: Array[Texture2D]) -> void:
	_sprite.sprite_frames.add_animation(id)
	if textures.size() > 1:
		_sprite.sprite_frames.set_animation_speed(id, IDLE_FPS)
	for texture: Texture2D in textures:
		_sprite.sprite_frames.add_frame(id, texture)


func _add_contact_shadow() -> void:
	var shadow: Polygon2D = Polygon2D.new()
	shadow.name = "ContactShadow"
	shadow.position.y = -_height
	shadow.color = Color("#21162380")
	shadow.polygon = PackedVector2Array([
		Vector2(-17, -3), Vector2(-13, -5), Vector2(12, -5), Vector2(17, -3),
		Vector2(18, 1), Vector2(14, 3), Vector2(-13, 3), Vector2(-17, 1),
	])
	add_child(shadow)


func _add_grass_tuft(region: Rect2, point: Vector2) -> void:
	var tuft: Sprite2D = Sprite2D.new()
	tuft.texture = GRASS
	tuft.region_enabled = true
	tuft.region_rect = region
	tuft.position = point - Vector2(0.0, _height)
	add_child(tuft)


func can_interact() -> bool:
	return is_instance_valid(_player) and not is_instance_valid(_dialogue) \
		and not get_tree().paused and not _player.dead and not _player.intro_locked and not _player.is_dashing() \
		and not is_instance_valid(_player.audio_horde) and bool(_world.get("entry_complete")) \
		and not bool(_world.get("_travel_busy")) and get_tree().get_first_node_in_group(&"card_table_modal") == null \
		and absf(_player.displayed_height - _height) <= 8.0 \
		and _player.to_global(Vector2(0, 3)).distance_to(global_position) <= INTERACTION_RANGE


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_BACKSPACE and is_instance_valid(_dialogue):
		_dialogue.close_dialogue()
	elif code == KEY_E and can_interact():
		_start_conversation()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	z_index = _player.z_index + (1 if _player.to_global(Vector2(0, 3)).y < global_position.y else -1)
	_prompt.call("set_available", can_interact())
	if not is_instance_valid(_dialogue):
		return
	_opening_left = maxf(0.0, _opening_left - delta)
	_voice_elapsed += delta
	var speaking: bool = _tin_speaking and _dialogue.is_revealing_text() and fposmod(_voice_elapsed, 0.26) < 0.12
	_sprite.play(&"talk" if _opening_left > 0.0 or speaking else (&"trade" if _trading else &"idle_clean"))


func _start_conversation() -> void:
	var first: bool = not _introduced()
	var directions: Array[String] = _guide.route(_world, _player.global_position, _pedestals, _walkable)
	var sequence: DialogueSequence = _guide.introduction(directions) if first else _guide.guide(directions)
	_start_box(sequence, first)


func _introduced() -> bool:
	return bool(_session.call("merchant_introduced", merchant_id))


func _start_box(sequence: DialogueSequence, first: bool) -> void:
	var driver: Node = _player.get_node_or_null("GameplayKit/Manifestations")
	if driver != null:
		driver.call("suspend_trigger")
	_dialogue = BOX.instantiate() as DialogueBox
	_dialogue.allow_manual_close = true
	_dialogue.voice_interval_characters = 3
	_dialogue.add_to_group(&"card_table_modal")
	_dialogue.line_started.connect(_on_line_started)
	_dialogue.dialogue_event_requested.connect(_on_dialogue_event)
	_dialogue.dialogue_finished.connect(_on_dialogue_finished)
	add_child(_dialogue)
	_dialogue.body_text.add_theme_constant_override("line_separation", 3)
	_dialogue.voice_player.volume_db = -4.0
	_opening_left = 0.33 if first else 0.18
	_sprite.play(&"talk")
	_prompt.call("set_available", false)
	get_tree().paused = true
	_dialogue.start_dialogue(sequence)


func _on_line_started(_index: int, line: DialogueLine) -> void:
	_tin_speaking = line.speaker != null and line.speaker.display_name == merchant_name
	_voice_elapsed = 0.0


func _on_dialogue_event(event: StringName, _payload: Dictionary) -> void:
	if event == &"tin_intro_delivered":
		if _session.call("complete_merchant_intro", merchant_id):
			_session.set_meta(INTRO_SEEN, true)
	elif event == &"tin_replay_intro":
		_replay_intro.call_deferred()


func _replay_intro() -> void:
	if is_instance_valid(_dialogue):
		var directions: Array[String] = _guide.route(_world, _player.global_position, _pedestals, _walkable)
		_dialogue.start_dialogue(_guide.introduction(directions, true))


func _on_dialogue_finished(_sequence_id: StringName) -> void:
	_dialogue.remove_from_group(&"card_table_modal")
	_dialogue.queue_free()
	_dialogue = null
	_trading = false
	_sprite.play(&"idle_clean" if _introduced() else &"idle")
	get_tree().paused = false


func _exit_tree() -> void:
	if is_instance_valid(_dialogue):
		get_tree().paused = false
