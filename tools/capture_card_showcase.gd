extends SceneTree
## Offline deterministic card demos. The armed player, minotaurs and effects are game scenes.
const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const KIT: Script = preload("res://scripts/combat/player_gameplay_kit.gd")
const PLAYER: PackedScene = preload("res://scenes/player.tscn")
const ENEMY: PackedScene = preload("res://scenes/enemies/minotaur.tscn")
const MASTER: String = "res://output/card_showcase/master/"
const CAPTURE_SIZE: Vector2i = Vector2i(480, 480)
const START: Vector2 = Vector2(62, 81)
const BOUNDS: Rect2 = Rect2(-32, -32, 390, 245)
var arena: Node2D
var player: Player
var gun: Node2D
var driver: Node
var service: Node
var runtime: CardCombatRuntime
var targets: Array[Minotaur] = []
var camera: Camera2D
var life: Label
var cue: Label
var status: Label
var hits: Array[Array] = []
var frame: int = 0
var code: StringName
var variant: String

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = CAPTURE_SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	RenderingServer.set_default_clear_color(Color("#4e3751"))
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	(root.get_node("GameCursor") as CanvasLayer).hide()
	var selected: PackedStringArray = OS.get_cmdline_user_args()
	for volume: Array in CATALOG.PACK_CODES:
		for alias: StringName in volume:
			if selected.is_empty() or String(alias) in selected:
				await _take(alias)
				if alias == &"U06":
					await _take(alias, "_letal")
				if alias == &"I06":
					await _take(alias, "_b")
				if alias == &"I11":
					await _take(alias, "_feixe")
					await _take(alias, "_sopro")
	quit(0)

func _take(alias: StringName, suffix: String = "") -> void:
	code = alias
	variant = suffix
	seed(4172)
	var rewards: Node = root.get_node("BoosterRewards")
	rewards.call("start_new_run")
	arena = Node2D.new()
	arena.y_sort_enabled = true
	root.add_child(arena)
	current_scene = arena
	var floor_art: Node2D = Node2D.new()
	floor_art.z_index = -20
	arena.add_child(floor_art)
	floor_art.draw.connect(_draw_floor.bind(floor_art))
	player = PLAYER.instantiate() as Player
	player.position = START
	player.movement_bounds = BOUNDS
	player.arena_bounds = BOUNDS
	arena.add_child(player)
	var kit: Node2D = KIT.new()
	kit.name = "GameplayKit"
	kit.set("world_bounds", BOUNDS)
	player.add_child(kit)
	kit.set_process(false)
	kit.get_node("GameplayCameraRig").set_process(false)
	(arena.get_node("ArenaUI") as CanvasLayer).hide()
	gun = player.get_node("BoosterShooter") as Node2D
	driver = kit.get_node("Manifestations")
	service = kit.get_node("CardEffects")
	runtime = gun.get("card_runtime") as CardCombatRuntime
	camera = Camera2D.new()
	_frame_take()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	arena.add_child(camera)
	camera.make_current()
	camera.force_update_scroll()
	var hud: CanvasLayer = CanvasLayer.new()
	arena.add_child(hud)
	life = _label(hud, Vector2(22, 19))
	cue = _label(hud, Vector2(22, 408))
	status = _label(hud, Vector2(22, 443))
	var game_status: Label = service.get("_status") as Label
	(game_status.get_parent() as CanvasLayer).hide()
	if code in [&"I03", &"I05", &"I09", &"I10", &"U02", &"U09", &"U10", &"U11"] or variant == "_letal":
		player.health = 3.0 if variant == "_letal" else 24.0
		player.health_changed.connect(_life_update)
		_life_update(player.health, player.max_health)
	_setup()
	if String(code).begins_with("M"):
		_select_weapon(code)
	elif String(code).begins_with("I"):
		driver.call("select_infusion", int(String(code).substr(1)) - 1)
	else:
		driver.call("select_mutation", int(String(code).substr(1)) - 1)
	if code == &"I12":
		runtime.dragon_kills = 0
	if code == &"U13":
		runtime.dragon_kills = 99
	if code == &"U10":
		var charge_target: Minotaur = targets[0]
		for hit: int in range(5):
			var attack: CardAttack = runtime.create_attack()
			attack.apply_primary_hit(charge_target, charge_target.global_position, Vector2.RIGHT, service.call("effects"))
	if code in [&"I06", &"I08", &"U03"]:
		runtime.cooldowns[code] = 0.67
	if variant == "_b":
		service.get_node("Calimshan").set("_lightning_variant", 1)
	gun.set("aim_screen_override", root.get_canvas_transform() * (START + Vector2(170, 0)))
	var folder: String = MASTER + String(code) + variant
	DirAccess.make_dir_recursive_absolute(folder)
	var length: int = 330 if code == &"I04" else 240 if code in [&"I10", &"U09", &"U10", &"U11", &"I13"] else 192
	hits.clear()
	for tick: int in range(length):
		frame = tick
		_direct()
		await process_frame
		status.text = game_status.text if game_status.visible else ""
		await RenderingServer.frame_post_draw
		var raster: Image = root.get_texture().get_image()
		if raster.get_size() != CAPTURE_SIZE or raster.save_png(folder + "/%04d.png" % tick) != OK:
			push_error("Could not save %s/%04d at %s" % [folder, tick, CAPTURE_SIZE])
			quit(1)
			return
	print("TAKE ", code, variant, " hits=", JSON.stringify(hits), " life=", player.health,
		" packs=", rewards.call("pending_count"))
	Input.flush_buffered_events()
	current_scene = null
	arena.queue_free()
	targets.clear()
	await process_frame

func _frame_take() -> void:
	# Keep the player and target in frame at the closest integer pixel scale
	# that still leaves room for the card's full effect.
	var center: Vector2 = START + Vector2(40, -8)
	var zoom: float = 4.0
	match code:
		&"I10", &"U02", &"U09":
			center = START + Vector2(11, -4)
			zoom = 5.0
		&"U11", &"I01", &"I02", &"I06", &"I07", &"I08":
			center = START + Vector2(45, -11)
			zoom = 3.0
		&"M02", &"M04", &"M05", &"M07", &"M08", &"M09", &"M11", &"I04", &"I11", &"U07", &"U12":
			center = START + Vector2(65, -11)
			zoom = 3.0
		&"I12":
			center = START + Vector2(65, -26)
			zoom = 2.0
		&"U04":
			center = START + Vector2(30, -9)
			zoom = 3.0
		&"U06":
			center = START + Vector2(60, -8)
			zoom = 3.0
		&"U08":
			center = START + Vector2(48, -8)
			zoom = 3.0
	camera.position = center
	camera.zoom = Vector2.ONE * zoom

func _draw_floor(floor_art: Node2D) -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 842
	floor_art.draw_rect(BOUNDS, Color("#4e3751"))
	for index: int in range(225):
		var point: Vector2 = Vector2(random.randi_range(0, 258), random.randi_range(0, 145))
		floor_art.draw_rect(Rect2(point, Vector2(random.randi_range(1, 3), 1)), Color("#554057") if index % 3 == 0 else Color("#473149"))
	if code == &"U01":
		for x: int in range(30, 225, 18):
			floor_art.draw_line(Vector2(x, 104), Vector2(x, 109), Color("#73546f"), 1.0)

func _label(parent: Node, at: Vector2) -> Label:
	var label: Label = Label.new()
	label.position = at
	label.add_theme_font_override("font", preload("res://assets/font/determination.ttf"))
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", Color("#f4d9a8"))
	label.add_theme_color_override("font_outline_color", Color("#281c32"))
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label

func _life_update(health: float, maximum: float) -> void:
	life.text = "VIDA %s / %d" % [String.num(health, 1), int(maximum)]

func _spawn(offset: Vector2, hp: float = 130.0, active: bool = false) -> Minotaur:
	var enemy: Minotaur = ENEMY.instantiate() as Minotaur
	enemy.position = START + offset
	enemy.max_resistance = hp
	arena.add_child(enemy)
	enemy.setup(player, arena, BOUNDS)
	enemy.set_physics_process(active)
	enemy.sprite.flip_h = true
	enemy.sprite.pause()
	if active:
		enemy.sprite.play(&"walk")
	var id: int = targets.size() + 1
	enemy.damaged.connect(func(amount: float, remaining: float) -> void:
		hits.append([frame, id, snappedf(amount, 0.01), snappedf(remaining, 0.01)]))
	targets.append(enemy)
	return enemy

func _select_weapon(alias: StringName) -> void:
	var models: Array[ProceduralManifestationModel] = driver.call("available_models")
	for index: int in range(models.size()):
		if models[index].code() == alias:
			driver.call("select_model", index)
			return

func _setup() -> void:
	match code:
		&"I01":
			_spawn(Vector2(76, 0), 1)
			_spawn(Vector2(88, 11), 7)
			_spawn(Vector2(100, 22), 2)
		&"I02":
			_spawn(Vector2(88, 0), 1)
			_spawn(Vector2(113, 20))
			_spawn(Vector2(70, -26))
		&"I03", &"U01", &"U13":
			_spawn(Vector2(82, 0), 1)
		&"I04":
			_spawn(Vector2(78, -20))
			_spawn(Vector2(92, 25))
			_spawn(Vector2(127, 1))
		&"I06":
			_spawn(Vector2(68, 0), 8)
		&"I07":
			_spawn(Vector2(76, 0))
			_spawn(Vector2(99, -16))
			_spawn(Vector2(101, 18))
		&"I08":
			_spawn(Vector2(76, 0), 120, true).movement_speed = 20.0
		&"I11":
			_wall()
			_spawn(Vector2(71, 6) if variant == "_sopro" else Vector2(112, 24))
			if variant == "_feixe":
				_select_weapon(&"M04")
			elif variant == "_sopro":
				_select_weapon(&"M08")
		&"I12":
			_spawn(Vector2(68, 0), 1)
			_spawn(Vector2(109, -28))
			_spawn(Vector2(139, 24))
			_spawn(Vector2(129, -4))
		&"U02", &"U09", &"I10":
			_spawn(Vector2(32, 0), 130, true).movement_speed = 0.0
		&"U06":
			_spawn(Vector2(33 if variant == "_letal" else 65, 0), 130, true)
		&"U03", &"U05":
			_spawn(Vector2(79, 0), 110, true).movement_speed = 12.0
		&"U04":
			_spawn(Vector2(54, -14))
			_spawn(Vector2(47, 28))
		&"U07":
			_spawn(Vector2(52, 29))
		&"U08":
			_spawn(Vector2(37, 26))
		&"U11":
			_spawn(Vector2(64, -16))
			_spawn(Vector2(94, 14))
		&"U12":
			_spawn(Vector2(49, -3))
			_spawn(Vector2(53, 17))
		&"M02", &"M04":
			_spawn(Vector2(72, 0))
			_spawn(Vector2(122, 0))
		&"M05", &"M07", &"M08", &"M11":
			_spawn(Vector2(79, 0))
			_spawn(Vector2(111, 23))
			_spawn(Vector2(120, -28))
		&"M09":
			_spawn(Vector2(132, -22))
			_spawn(Vector2(132, 22))
		_:
			_spawn(Vector2(81, 0))

func _wall() -> void:
	var wall: StaticBody2D = StaticBody2D.new()
	wall.position = START + Vector2(64, -30)
	arena.add_child(wall)
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(96, 10)
	var collision: CollisionShape2D = CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	wall.draw.connect(func() -> void:
		wall.draw_rect(Rect2(-48, -6, 96, 12), Color("#241d2b"))
		for index: int in range(6):
			wall.draw_rect(Rect2(-47 + index * 16, -6, 14, 8), Color("#69526d"))
			wall.draw_line(Vector2(-47 + index * 16, -6), Vector2(-34 + index * 16, -6), Color("#947790")))

func _aim(point: Vector2) -> void:
	gun.set("aim_screen_override", root.get_canvas_transform() * point)

func _shoot(point: Vector2) -> void:
	_aim(point)
	gun.call("fire_once")

func _shoot_target(index: int = 0) -> void:
	if is_instance_valid(targets[index]):
		_shoot(targets[index].global_position + Vector2(0,-1))

func _move(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)

func _melee() -> void:
	var enemy: Minotaur = targets[0]
	enemy.spawn_grace = 0.0
	enemy.attack_time = 0.0
	enemy.attack_emitted = false
	enemy.sprite.play(&"attack")

func _activate() -> void:
	cue.text = "[F]"
	service.call("activate_mutation")

func _dash() -> void:
	cue.text = "[Shift]"
	player.try_dash(Vector2.RIGHT)

func _channel(on: bool, point: Vector2) -> void:
	gun.set_process(not on)
	_aim(point)
	driver.call("set_trigger", on)

func _direct() -> void:
	match code:
		&"M04", &"M08":
			if frame == 28 or frame == 138:
				_channel(frame == 28, START + Vector2(210, 0))
		&"M06":
			if frame in [30, 98]:
				_shoot(START + Vector2(174, -69))
		&"M05", &"M10", &"M01":
			if frame in [28, 94]:
				_shoot_target()
		&"M02", &"M07", &"M09":
			if frame == 36:
				_shoot(START + Vector2(170, 0))
		&"M11":
			if frame >= 28 and frame <= 134 and frame % 3 == 1:
				_shoot(START + Vector2(170, 0))
		&"I05", &"I13":
			if frame in [28, 59, 90, 121]:
				_shoot_target()
		&"I04":
			if frame in [28, 216]:
				_shoot_target(0 if frame == 28 else 1)
		&"I06":
			if frame == 52:
				_spawn(Vector2(93, 21))
			if frame == 77:
				_shoot_target()
		&"I08":
			if frame == 76:
				_shoot_target()
		&"I11":
			if variant in ["_feixe", "_sopro"]:
				if frame in [29, 140]:
					var aim: Vector2 = Vector2(118, -96) if variant == "_sopro" else Vector2(118, -73)
					_channel(frame == 29, START + aim)
			elif frame in [29, 105]:
				_shoot(START + Vector2(118, -73))
		&"U01":
			if frame in [19, 64]:
				_move(KEY_D, frame == 19)
			if frame == 38:
				_shoot_target()
		&"U02":
			if frame == 24:
				_melee()
			if frame in [50, 70]:
				_move(KEY_A, frame == 50)
		&"U04", &"U11":
			if frame == 31:
				_activate()
		&"U06":
			if frame == 30:
				if variant == "_letal":
					_melee()
				else:
					_activate()
		&"U07", &"U12":
			if frame == 29:
				_dash()
			if code == &"U07" and frame >= 48 and frame < 151:
				_cross_trap()
		&"U08":
			if frame in [28, 85, 165]:
				_activate()
			if frame in [38, 82]:
				_move(KEY_D, frame == 38)
			if frame >= 99 and frame < 158:
				_cross_trap()
		&"U09":
			if frame == 23:
				_activate()
			if frame in [40, 143]:
				_melee()
		&"I10":
			if frame in [24, 140]:
				_melee()
			if frame == 84:
				_shoot_target()
		&"U10":
			if frame == 24:
				_shoot_target()
			if frame == 56:
				_activate()
		&"U03", &"U05":
			pass
		_:
			if frame == 38:
				_shoot_target()

func _cross_trap() -> void:
	var enemy: Minotaur = targets[0]
	if enemy.is_in_group(&"immobilized_enemies"):
		enemy.sprite.pause()
	else:
		enemy.sprite.play(&"walk")
		enemy.move_and_collide(Vector2(0, -0.72))
