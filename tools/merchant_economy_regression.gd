extends SceneTree
## Exercises the shipped merchant dialogue and session inventory.

const REWARDS: Script = preload("res://scripts/cards/booster_rewards.gd")
const MARKET: Script = preload("res://scripts/cards/merchant_market.gd")
const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const WORLD: PackedScene = preload("res://scenes/maps/open_world.tscn")
var _failures: int = 0
var _checked: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.content_scale_size = Vector2i(480, 270)
	var rewards: REWARDS = root.get_node("BoosterRewards")
	rewards._counts.clear()
	rewards._pending.clear()
	rewards._wallet.clear()
	rewards._ready()
	rewards._random.seed = 251
	check(rewards.balance() == 0 and not rewards.wallet_visible(), "Fresh wallet is hidden")
	check(rewards.count(&"M01") == 1, "Starter card is a real copy")
	rewards.queue_pack(1)

	var world: Node2D = WORLD.instantiate()
	world.set("warp_entry_cutscene_enabled", false)
	root.add_child(world)
	current_scene = world
	for frame: int in range(500):
		if bool(world.get("entry_complete")):
			break
		await process_frame
	var player: Player = world.get_node("Nox")
	player.set_physics_process(false)
	var wallet: Node = player.get_node("GameplayKit/CoinHUD")
	var stack: VBoxContainer = wallet.get("_stack")
	check(not stack.visible, "HUD is hidden before the first coin")
	_place_test_merchants(world)
	for merchant: String in ["Tin", "Tan", "Ton", "Tun"]:
		var node: Node2D = world.get_node_or_null("Merchant" + merchant)
		check(node != null and bool(world.call("is_ground_surface_point", node.global_position)), merchant + " stands on authored ground")
		if node != null:
			print(merchant, " ", node.position)
	var tun: Node2D = world.get_node("MerchantTun")
	check(tun.position.y < 1752.0 and tun.position.x > 432.0 and tun.position.x < 2336.0, "Tun is north of the central warp, between the castle altars")

	var tin: Node2D = world.get_node("MerchantTin")
	var reticle: Sprite2D = world.get_node("ArenaUI/Crosshair")
	var gameplay_cursor: CanvasLayer = root.get_node("GameCursor")
	var previous_mouse_mode: Input.MouseMode = Input.mouse_mode
	player.global_position = tin.global_position + Vector2(0, 22)
	player.snap_floor_height()
	_press_e()
	await process_frame
	var dialogue: DialogueBox = tin.get("_dialogue")
	check(dialogue != null and paused, "E opens Tin's conversation")
	check(not reticle.visible and not gameplay_cursor.visible, "Dialogue hides both gameplay cursors")
	check(DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Dialogue shows the operating-system cursor")
	await process_frame
	var bounds: Rect2 = dialogue.dialogue_row.get_global_rect()
	var screen: Rect2 = dialogue.interface_root.get_global_rect()
	check(absf(bounds.get_center().x - screen.get_center().x) <= 1.0
		and is_equal_approx(screen.end.y - bounds.end.y, 10.0), "Dialogue box is aligned to the bottom with the safe margin")
	check(is_equal_approx(bounds.size.y, 88.0), "Dialogue keeps the original height")
	check(dialogue.name_label.get_parent().get_parent() == dialogue.body_text.get_parent()
		and dialogue.name_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT
		and dialogue.name_label.global_position.y < dialogue.body_text.global_position.y, "Speaker name is above the text inside the left edge of the box")
	for index: int in range(12):
		dialogue.reveal_current_line()
		await process_frame
		var text_scroll: VScrollBar = dialogue.body_text.get_v_scroll_bar()
		check(dialogue.body_text.get_content_height() <= dialogue.body_text.size.y
			or (text_scroll.visible and text_scroll.max_value > text_scroll.page), "Tin's text fits or can be scrolled")
		dialogue.advance()
		if rewards.merchant_introduced(&"tin"):
			break
	check(rewards.merchant_introduced(&"tin") and rewards.balance() == 1 and stack.visible, "Finishing Tin's introduction grants one coin and reveals the wallet")
	var plim: AudioStreamPlayer = wallet.get_node("CoinPlim") as AudioStreamPlayer
	check(plim.stream.resource_path.ends_with("coin_gain.wav") and plim.can_process(), "Coin gain plays in the paused merchant dialogue")
	dialogue.reveal_current_line()
	await process_frame
	await process_frame
	var current_line: DialogueLine = dialogue.get("_line")
	var choice_titles: PackedStringArray = []
	for choice: DialogueChoice in current_line.choices:
		choice_titles.append(choice.text)
	check(not "Encerrar" in choice_titles and dialogue.body_text.get_parent().get_child_count() == 3,
		"Tin's dialogue has no exit choice or separate footer")
	var header: HBoxContainer = dialogue.name_label.get_parent() as HBoxContainer
	var hint: Label = header.get_node("SelectHint") as Label
	check(hint.visible and hint.text == "[E] Selecionar", "The select hint appears in the header")
	_click(header.get_node("CloseDialogue") as Button)
	await process_frame
	check(not paused and reticle.visible and gameplay_cursor.visible and Input.mouse_mode == previous_mouse_mode,
		"Clicking the header X restores gameplay and the gameplay cursor")
	_press_e()
	await process_frame
	dialogue = tin.get("_dialogue")
	for index: int in range(5):
		dialogue.reveal_current_line()
		var line: DialogueLine = dialogue.get("_line")
		if not line.choices.is_empty():
			for entry: int in range(line.choices.size()):
				if line.choices[entry].event_name == &"tin_replay_intro":
					await process_frame
					check(is_equal_approx(dialogue.dialogue_row.size.y, bounds.size.y),
						"Extra choices do not resize the dialogue box (%s vs %s)" % [dialogue.dialogue_row.size.y, bounds.size.y])
					var scroll: ScrollContainer = dialogue.choices_scroll
					var wheel: InputEventMouseButton = InputEventMouseButton.new()
					wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
					wheel.position = scroll.get_global_rect().get_center()
					wheel.pressed = true
					root.push_input(wheel, true)
					var wheel_release: InputEventMouseButton = wheel.duplicate() as InputEventMouseButton
					wheel_release.pressed = false
					root.push_input(wheel_release, true)
					await process_frame
					check(scroll.scroll_vertical > 0, "Mouse wheel scrolls choices inside the fixed box")
					scroll.scroll_vertical = 0
					await process_frame
					var down: InputEventKey = InputEventKey.new()
					down.physical_keycode = KEY_DOWN
					down.pressed = true
					for step: int in range(entry):
						root.push_input(down, true)
					await process_frame
					var button: Button = dialogue.choices_container.get_child(entry)
					var motion: InputEventMouseMotion = InputEventMouseMotion.new()
					motion.position = button.get_global_rect().get_center()
					check(scroll.get_global_rect().has_point(motion.position), "Keyboard navigation scrolls the selected choice into view")
					root.push_input(motion, true)
					await process_frame
					var hover: StyleBoxFlat = button.get_theme_stylebox("hover") as StyleBoxFlat
					check(button.is_hovered() and hover.bg_color.a > 0.0 and hover.bg_color.a < 1.0, "Hovering an option displays a translucent highlight")
					var click: InputEventMouseButton = InputEventMouseButton.new()
					click.button_index = MOUSE_BUTTON_LEFT
					click.position = motion.position
					click.pressed = true
					root.push_input(click, true)
					click.pressed = false
					root.push_input(click, true)
					break
			break
		dialogue.advance()
	await process_frame
	var replay: DialogueSequence = dialogue.get("_sequence")
	check(replay.sequence_id == &"tin_intro_replay" and rewards.balance() == 1, "Tin's introduction is replayable without a second coin")
	for line: DialogueLine in replay.lines:
		check(line.event_name != &"tin_intro_delivered", "Replayed introduction never grants coins")
	var close: Button = dialogue.name_label.get_parent().get_node("CloseDialogue") as Button
	_click(close)
	await process_frame
	check(not paused and tin.get("_dialogue") == null, "The X can close a revealing line")
	_press_e()
	await process_frame
	var backspace: InputEventKey = InputEventKey.new()
	backspace.physical_keycode = KEY_BACKSPACE
	backspace.pressed = true
	root.push_input(backspace, true)
	await process_frame
	check(not paused and tin.get("_dialogue") == null, "Backspace exits a merchant dialogue without navigating the options")
	var coin: TextureRect = wallet.get("_coin")
	check(coin.size == Vector2(16, 24) and stack.global_position.x > root.get_visible_rect().size.x * 0.5
		and stack.global_position.y < 20.0, "Wallet sits in the top right with half-size art")
	var tan: Node2D = world.get_node("MerchantTan")
	player.global_position = tan.global_position + Vector2(0, 22)
	player.snap_floor_height()
	_press_e()
	await process_frame
	dialogue = tan.get("_dialogue")
	check(dialogue != null and paused, "E opens Tan's conversation")
	dialogue.reveal_current_line()
	dialogue.advance()
	await process_frame
	check(rewards.balance() == 2 and rewards.pending_count() == 2, "Tan gives one coin and exactly one booster")
	var gift: Dictionary = rewards._pending.back()
	check(int(gift.volume) in MARKET.dark_volumes(), "Tan's gift is a Dark Lords pack")
	dialogue.reveal_current_line()
	dialogue.advance()
	await process_frame
	var modal: Node = world.get_node_or_null("PendingPack")
	var viewer: BoosterViewer = modal.get_child(0) if modal != null else null
	check(viewer != null, "Open now uses the real booster viewer")
	if viewer != null:
		var cards: Array[CardDefinition] = CATALOG.restore_pack(int(gift.volume), gift.codes)
		var copies: int = rewards.count(cards[0].card_id)
		viewer.booster_opened.emit(cards)
		check(rewards.pending_count() == 1 and int(rewards._pending[0].volume) == 1
			and rewards.count(cards[0].card_id) == copies + 1, "The gifted booster opens ahead of the existing queue and credits its cards")
		viewer.close_viewer()
		await process_frame
		await process_frame
		dialogue = tan.get("_dialogue")
		if dialogue != null:
			dialogue.close_dialogue()
	check(rewards.complete_merchant_intro(&"tan") and rewards.balance() == 2 and rewards.pending_count() == 1,
		"Talking again does not repeat the gift or introduction coin")
	_test_trade(rewards)
	check(plim.stream.resource_path.ends_with("coin_spend.wav"), "Spending uses the descending coin sound")
	var tab: InputEventKey = InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab, true)
	check(paused and has_group(&"card_table_modal"), "Tab opens the catalog in the open world")
	root.push_input(tab, true)
	await process_frame
	check(not paused, "Tab closes the catalog")
	var new_session: REWARDS = REWARDS.new()
	root.add_child(new_session)
	check(new_session.balance() == 0 and new_session._counts.size() == 2 and new_session.pending_count() == 0
		and not new_session.merchant_introduced(&"tan"), "New sessions start without trades or claimed merchant gifts")
	new_session.queue_free()
	world.queue_free()
	await process_frame
	print("MERCHANT_ECONOMY %s | checks=%d failures=%d" % ["PASS" if _failures == 0 else "FAIL", _checked, _failures])
	quit(0 if _failures == 0 else 1)


func _test_trade(rewards: REWARDS) -> void:
	var range_checks: int = 0
	var zero: int = 0
	for index: int in range(25):
		var amount: int = rewards.award_combat("horde:%d" % index)
		if amount == 0:
			zero += 1
		elif amount in [1, 2, 3]:
			range_checks += 1
	check(zero > 0 and range_checks > 0 and zero + range_checks == 25, "Hordes award zero or one to three coins")
	var before: int = rewards.balance()
	check(rewards.award_combat("boss:fixture", true) == 3 and rewards.award_combat("boss:fixture", true) == 0
		and rewards.balance() == before + 3, "Boss grants three coins once")
	rewards.complete_merchant_intro(&"ton")
	rewards.complete_merchant_intro(&"tun")
	var stock: Dictionary = rewards.merchant_catalog(&"ton")
	check(stock.offers.size() == 4, "Ton has four offers")
	for index: int in range(4):
		var offer: Dictionary = stock.offers[index]
		var expected_set: bool = offer.code in CATALOG.PACK_CODES[index] if index < 3 else (
			offer.code in CATALOG.PACK_CODES[3] or offer.code in CATALOG.PACK_CODES[4] or offer.code in CATALOG.PACK_CODES[5])
		var card: CardDefinition = MARKET.cards_by_code()[offer.code]
		var limits: Vector2i = MARKET.SELL_PRICE[card.rarity]
		check(expected_set and int(offer.price) >= limits.x and int(offer.price) <= limits.y, "Ton prices and set composition are valid")
	var offer: Dictionary = stock.offers[0]
	var sold: CardDefinition = MARKET.cards_by_code()[offer.code]
	var owned: int = rewards.count(sold.card_id)
	before = rewards.balance()
	check(rewards.confirm_offer(&"ton", offer.id, owned) == &"ok" and rewards.confirm_offer(&"ton", offer.id, owned) == &"used"
		and rewards.count(sold.card_id) == owned + 1 and rewards.balance() == before - int(offer.price), "Ton charges and grants one copy exactly once")
	var requests: Dictionary = rewards.merchant_catalog(&"tun")
	check(requests.offers.size() == 3, "Tun makes three distinct offers")
	offer = requests.offers[0]
	sold = MARKET.cards_by_code()[offer.code]
	owned = rewards.count(sold.card_id)
	if MARKET.protects_last_copy(offer.code) and owned == 1:
		rewards._counts[sold.card_id] = 2
		owned = 2
	check(owned > 0 and rewards.confirm_offer(&"tun", offer.id, owned + 1) == &"changed", "Tun rechecks the number of owned copies")
	before = rewards.balance()
	check(rewards.confirm_offer(&"tun", offer.id, owned) == &"ok" and rewards.count(sold.card_id) == owned - 1
		and rewards.balance() == before + int(offer.price), "Tun pays for exactly one owned copy")
	offer = requests.offers[1]
	sold = MARKET.cards_by_code()[offer.code]
	rewards._counts[sold.card_id] = 0
	before = rewards.balance()
	check(rewards.confirm_offer(&"tun", offer.id, 1) == &"missing" and rewards.balance() == before, "Missing card leaves the balance intact")
	for code: StringName in [&"M02", &"I01"]:
		var special: CardDefinition = MARKET.cards_by_code()[code]
		var special_offer: Dictionary = {"id": "protected:" + String(code), "code": code, "price": 4}
		(rewards._wallet.cycles[&"tun"].offers as Array).append(special_offer)
		rewards._counts[special.card_id] = 1
		before = rewards.balance()
		check(rewards.confirm_offer(&"tun", special_offer.id, 2) == &"protected"
			and rewards.count(special.card_id) == 1 and rewards.balance() == before,
			"Tun keeps the last %s even if the confirmation expected two copies" % code)
		rewards._counts[special.card_id] = 2
		check(rewards.confirm_offer(&"tun", special_offer.id, 2) == &"ok"
			and rewards.count(special.card_id) == 1 and rewards.balance() == before + 4,
			"Tun buys an extra %s copy" % code)
	var booster: Dictionary = rewards.merchant_catalog(&"tan")
	offer = booster.offers[0]
	check(int(offer.volume) in MARKET.dark_volumes() and int(offer.price) >= (15 if offer.volume == CATALOG.DRAGON_PACK else 10)
		and int(offer.price) <= 20, "Tan's booster respects the Dark Lords price bands")
	(rewards._wallet.cycles[&"tan"] as Dictionary)["until"] = 0
	check(rewards.confirm_offer(&"tan", offer.id, 0) == &"expired", "Old offers expire")
	var refreshed: Dictionary = rewards.merchant_catalog(&"tan")
	check(refreshed.offers[0].volume != offer.volume and refreshed.offers[0].price != offer.price, "Tan rotates both booster and price")
	offer = refreshed.offers[0]
	before = rewards.balance()
	var packs: int = rewards.pending_count()
	check(rewards.confirm_offer(&"tan", offer.id, 0) == &"ok" and rewards.balance() == before - int(offer.price)
		and rewards.pending_count() == packs + 1 and rewards._pending.back().id == offer.id,
		"Tan's purchased booster is registered in the same transaction as the debit")


func _place_test_merchants(world: Node2D) -> void:
	var points: Dictionary[String, Vector2i] = {
		"MerchantTan": Vector2i(1064, 2776),
		"MerchantTon": Vector2i(3192, 1656),
		"MerchantTun": Vector2i(1848, 1576),
	}
	var instances: Array[Dictionary] = []
	for name: String in points:
		var existing: Node = world.get_node_or_null(NodePath(name))
		if existing != null:
			world.remove_child(existing)
			existing.queue_free()
		var point: Vector2i = points[name]
		instances.append({"__identifier": name, "px": [point.x - 8, point.y]})
	var actual_layers: Array = world.get("_level_layers")
	world.set("_level_layers", [{"__pxTotalOffsetX": 8, "entityInstances": instances}])
	world.call("_build_merchants", world.get_node("HordePedestals").get("pedestals"), world.call("_combat_allowed_cells"))
	world.set("_level_layers", actual_layers)
	for name: String in points:
		var merchant: Node2D = world.get_node_or_null(NodePath(name))
		check(merchant != null and merchant.position == Vector2(points[name]), "Mercante usa as coordenadas e o offset do LDtk")


func _click(button: Button) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = button.get_global_rect().get_center()
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)


func _press_e() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	Input.parse_input_event(key)
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)


func check(ok: bool, detail: String) -> void:
	_checked += 1
	if not ok:
		_failures += 1
		push_error(detail)
