extends Node
## Collection and unopened boosters shared by the maps and retry scenes.

const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const VAMPIRE_CYCLE: Script = preload("res://scripts/game/vampire_cycle.gd")
const VIEWER: PackedScene = preload("res://scenes/cards/booster_viewer.tscn")
const TABLE: Script = preload("res://scripts/pack_opening/booster_table.gd")
const REPEAT_DECAY: float = 0.45
const MARKET: Script = preload("res://scripts/cards/merchant_market.gd")
const STARTER: CardLoadout = preload("res://resources/cards/starter_loadout.tres")
const ASTERION_PACK_ID: String = "asterion:tutorial"

signal balance_changed(balance: int, delta: int)
signal progress_changed

var _counts: Dictionary[StringName, int] = {}
var _pending: Array[Dictionary] = []
var _pack_serial: int = 0
var _table_order: int = 0
var _pedestals: Dictionary = {}
var _last_volume: int = 0
var _volume_streak: int = 0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _wallet: Dictionary = {}
var _progress: Dictionary = {}
var _play_session: String


func _ready() -> void:
	start_new_run()


func start_new_run() -> void:
	_counts.clear()
	_pending.clear()
	_wallet.clear()
	_pedestals.clear()
	_progress.clear()
	_pack_serial = 0
	_table_order = 0
	_last_volume = 0
	_volume_streak = 0
	if has_meta(&"tin_introduction_seen"):
		remove_meta(&"tin_introduction_seen")
	_play_session = "%s:%d" % [Time.get_unix_time_from_system(), randi()]
	_random.randomize()
	for card: CardDefinition in [CATALOG.MANIFESTATIONS[0].card, STARTER.infusion]:
		_counts[card.card_id] = 1


func _commit(counts: Dictionary[StringName, int], pending: Array[Dictionary], wallet: Dictionary, delta: int = 0) -> void:
	_counts = counts
	_pending = pending
	_wallet = wallet
	if delta != 0:
		balance_changed.emit(balance(), delta)
	progress_changed.emit()


func export_run() -> Dictionary:
	return {"cards": _counts.duplicate(), "packs": _pending.duplicate(true),
		"wallet": _wallet.duplicate(true), "pedestals": _pedestals.duplicate(true),
		"progress": _progress.duplicate(), "pack_serial": _pack_serial,
		"table_order": _table_order, "last_volume": _last_volume, "volume_streak": _volume_streak}


func restore_run(data: Dictionary) -> void:
	start_new_run()
	_counts.assign(data.get("cards", {}))
	_pending.assign(data.get("packs", []).duplicate(true))
	_wallet = data.get("wallet", {}).duplicate(true)
	_pedestals = data.get("pedestals", {}).duplicate(true)
	_progress = data.get("progress", {}).duplicate()
	_pack_serial = int(data.get("pack_serial", 0))
	_table_order = int(data.get("table_order", 0))
	_last_volume = int(data.get("last_volume", 0))
	_volume_streak = int(data.get("volume_streak", 0))


func has_progress(id: StringName) -> bool:
	return bool(_progress.get(id, false))


func mark_progress(id: StringName) -> void:
	set_progress(id, true)


func set_progress(id: StringName, enabled: bool) -> void:
	if has_progress(id) == enabled:
		return
	if enabled:
		_progress[id] = true
	else:
		_progress.erase(id)
	progress_changed.emit()


func complete_boss(id: StringName, volume: int) -> void:
	if has_progress(id):
		return
	mark_progress(id)
	queue_pack(volume, CATALOG.BOSS_PACK_COUNT)
	award_combat(String(id), true)


func finish_vampire_round() -> void:
	if not has_progress(VAMPIRE_CYCLE.DEFEATED):
		return
	for id: String in VAMPIRE_CYCLE.ALTARS:
		_pedestals.erase(id)
	for flag: StringName in [VAMPIRE_CYCLE.DEFEATED, VAMPIRE_CYCLE.REWARD_VISITED,
			VAMPIRE_CYCLE.FINAL_OPEN_SEEN, VAMPIRE_CYCLE.GUIDE_FINISHED]:
		_progress.erase(flag)
	var awarded: Dictionary = _wallet.get("victories", {})
	awarded.erase(String(VAMPIRE_CYCLE.DEFEATED))
	_progress[VAMPIRE_CYCLE.RETURN_NOTICE] = true
	progress_changed.emit()


func balance() -> int:
	return int(_wallet.get("balance", 0))


func wallet_visible() -> bool:
	return bool(_wallet.get("unlocked", false))


func owns(card: CardDefinition) -> bool:
	return card_count(card) > 0


func card_count(card: CardDefinition) -> int:
	if card == null:
		return 0
	var count_id: StringName = card.card_id
	if CATALOG.alias(card) == &"M01":
		count_id = CATALOG.MANIFESTATIONS[0].card.card_id
	return count(count_id)


func _change_balance(wallet: Dictionary, delta: int) -> void:
	wallet["balance"] = balance() + delta
	wallet["unlocked"] = wallet_visible() or delta > 0


func award_combat(victory: String, boss: bool = false) -> int:
	var wallet: Dictionary = _wallet.duplicate(true)
	var awarded: Dictionary = wallet.get("victories", {})
	if awarded.has(victory):
		return 0
	var amount: int = 3 if boss else (_random.randi_range(1, 3) if _random.randf() < 0.50 else 0)
	awarded[victory] = true
	if awarded.size() > 512:
		awarded.erase(awarded.keys().front())
	wallet["victories"] = awarded
	_change_balance(wallet, amount)
	_commit(_counts, _pending, wallet, amount)
	return amount


func award_fight(source: Node, round_id: int, boss: bool = false) -> int:
	return award_combat("%s:%d:%d" % [_play_session, source.get_instance_id(), round_id], boss)


func merchant_introduced(merchant: StringName) -> bool:
	return (_wallet.get("introductions", {}) as Dictionary).has(merchant)


func complete_merchant_intro(merchant: StringName) -> bool:
	if merchant_introduced(merchant):
		return true
	var wallet: Dictionary = _wallet.duplicate(true)
	var pending: Array[Dictionary] = _pending.duplicate()
	var introductions: Dictionary = wallet.get("introductions", {})
	var gift_id: String = ""
	if merchant == &"tan":
		gift_id = "tan:first_gift"
		var volumes: Array[int] = MARKET.dark_volumes()
		var gift: Dictionary = _make_pack(volumes[_random.randi_range(0, volumes.size() - 1)])
		gift["id"] = gift_id
		pending.append(gift)
	introductions[merchant] = gift_id
	wallet["introductions"] = introductions
	_change_balance(wallet, 1)
	_commit(_counts, pending, wallet, 1)
	return true


func merchant_gift_pending() -> String:
	for pack: Dictionary in _pending:
		if pack.get("id", "") == "tan:first_gift":
			return "tan:first_gift"
	return ""


func merchant_catalog(merchant: StringName) -> Dictionary:
	var now: int = int(Time.get_unix_time_from_system())
	var wallet: Dictionary = _wallet.duplicate(true)
	var cycles: Dictionary = wallet.get("cycles", {})
	var cycle: Dictionary = cycles.get(merchant, {})
	if int(cycle.get("until", 0)) > now:
		return cycle.duplicate(true)
	var expiration: int = now + MARKET.PERIOD
	cycle = {"until": expiration, "offers": MARKET.roll(merchant, expiration, _counts, cycle.get("offers", []), _random)}
	cycles[merchant] = cycle
	wallet["cycles"] = cycles
	_commit(_counts, _pending, wallet)
	return cycle.duplicate(true)


func confirm_offer(merchant: StringName, offer_id: String, reviewed_count: int) -> StringName:
	var wallet: Dictionary = _wallet.duplicate(true)
	var cycles: Dictionary = wallet.get("cycles", {})
	var cycle: Dictionary = cycles.get(merchant, {})
	if int(cycle.get("until", 0)) <= int(Time.get_unix_time_from_system()):
		return &"expired"
	for offer: Dictionary in cycle.get("offers", []):
		if str(offer.id) != offer_id:
			continue
		if bool(offer.get("used", false)):
			return &"used"
		var counts: Dictionary[StringName, int] = _counts.duplicate()
		var pending: Array[Dictionary] = _pending.duplicate()
		var delta: int = int(offer.price) * (1 if merchant == &"tun" else -1)
		if balance() + delta < 0:
			return &"insufficient"
		if merchant == &"tan":
			var pack: Dictionary = _make_pack(int(offer.volume))
			pack["id"] = offer_id
			pending.append(pack)
		else:
			var card: CardDefinition = MARKET.cards_by_code().get(StringName(offer.code))
			if card == null:
				return &"expired"
			var current: int = count(card.card_id)
			if merchant == &"tun":
				if current <= 0:
					offer["used"] = true
					_commit(_counts, _pending, wallet)
					return &"missing"
				if current == 1 and MARKET.protects_last_copy(StringName(offer.code)):
					return &"protected"
				if current != reviewed_count:
					return &"changed"
				counts[card.card_id] = current - 1
			else:
				counts[card.card_id] = current + 1
		offer["used"] = true
		_change_balance(wallet, delta)
		_commit(counts, pending, wallet, delta)
		return &"ok"
	return &"expired"


func _roll_starter_volume() -> int:
	var weights: PackedFloat32Array = PackedFloat32Array()
	for volume: int in range(1, CATALOG.STARTER_PACK_COUNT + 1):
		weights.append(pow(REPEAT_DECAY, _volume_streak) if volume == _last_volume else 1.0)
	var volume: int = _random.rand_weighted(weights) + 1
	_volume_streak = _volume_streak + 1 if volume == _last_volume else 1
	_last_volume = volume
	return volume


func _make_pack(volume: int) -> Dictionary:
	var codes: Array[StringName] = []
	for card: CardDefinition in CATALOG.draw_pack(volume):
		codes.append(CATALOG.alias(card))
	_pack_serial += 1
	return {"id": "pack:%d" % _pack_serial, "volume": volume, "codes": codes}


func pedestal_respawn_at_msec(id: String) -> int:
	var entry: Dictionary = _pedestals.get(id, {})
	if entry.is_empty():
		return 0
	var remaining: int = int(entry.get("respawn_at_unix_msec", 0)) - _unix_msec()
	return maxi(1, Time.get_ticks_msec() + remaining)


func pedestal_cleared(id: String) -> bool:
	return _pedestals.has(id)


func pedestal_first_clear_msec(id: String) -> int:
	var entry: Dictionary = _pedestals.get(id, {})
	return int(entry.get("first_cleared_at_unix_msec", 0))


func _unix_msec() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


func record_pedestal_victory(id: String, cooldown_seconds: int, volume: int = 0, pack_count: int = 1) -> bool:
	var now: int = _unix_msec()
	var previous: Dictionary = _pedestals.get(id, {})
	if now < int(previous.get("respawn_at_unix_msec", 0)):
		return false
	for index: int in range(pack_count):
		var pack: Dictionary = _make_pack(volume if volume > 0 else _roll_starter_volume())
		pack["source"] = id
		_pending.append(pack)
	_pedestals[id] = {"respawn_at_unix_msec": now + cooldown_seconds * 1000,
		"first_cleared_at_unix_msec": int(previous.get("first_cleared_at_unix_msec", now if previous.is_empty() else 0))}
	progress_changed.emit()
	return true


func pending_pedestal_packs(id: String) -> Array:
	return _pending.filter(func(pack: Dictionary) -> bool: return pack.get("source", "") == id)


func table_packs() -> Array[Dictionary]:
	return _pending.duplicate(true)


func table_count() -> int:
	return _pending.size()


func place_table_pack(id: String, point: Vector2, page: int) -> void:
	for pack: Dictionary in _pending:
		if pack.id == id:
			_table_order += 1
			pack["position"] = point
			pack["page"] = page
			pack["order"] = _table_order
			progress_changed.emit()
			return


func open_table(player: Player, on_closed: Callable = Callable(), start_horde: Callable = Callable(),
		allow_empty: bool = false, opening_lesson: bool = false) -> bool:
	var tree: SceneTree = get_tree()
	if (_pending.is_empty() and not allow_empty) or tree.current_scene == null or tree.paused or player.dead or player.intro_locked:
		return false
	if tree.has_group(&"card_table_modal") or tree.has_group(DialogueBox.ACTIVE_GROUP):
		return false
	var driver: Node = player.get_node_or_null("GameplayKit/Manifestations")
	if driver != null:
		driver.call("suspend_trigger")
	var table: CanvasLayer = TABLE.new() as CanvasLayer
	table.name = "BoosterTable"
	table.call("configure", self, start_horde, opening_lesson)
	if on_closed.is_valid():
		table.connect("closed", on_closed, CONNECT_DEFERRED)
	tree.current_scene.add_child(table)
	return true


func table_pack_cards(id: String) -> Array[CardDefinition]:
	for pack: Dictionary in _pending:
		if pack.id == id:
			return CATALOG.restore_pack(int(pack.volume), pack.codes)
	return []


func claim_table_pack(id: String) -> Array[CardDefinition]:
	for index: int in range(_pending.size()):
		var pack: Dictionary = _pending[index]
		if pack.id == id:
			var cards: Array[CardDefinition] = CATALOG.restore_pack(int(pack.volume), pack.codes)
			if cards.size() != 3:
				return []
			var counts: Dictionary[StringName, int] = _counts.duplicate()
			for card: CardDefinition in cards:
				counts[card.card_id] = counts.get(card.card_id, 0) + 1
			var pending: Array[Dictionary] = _pending.duplicate()
			pending.remove_at(index)
			_commit(counts, pending, _wallet)
			return cards
	return []


func queue_random_pack() -> void:
	queue_pack(randi_range(1, CATALOG.PACK_CODES.size()))


func queue_pack(volume: int, amount: int = 1) -> void:
	for index: int in range(amount):
		_pending.append(_make_pack(volume))
	progress_changed.emit()

func grant_asterion_card(card: CardDefinition) -> bool:
	if bool(_wallet.get("asterion_intro_card", false)):
		return true
	var wallet: Dictionary = _wallet.duplicate(true)
	var counts: Dictionary[StringName, int] = _counts.duplicate()
	wallet["asterion_intro_card"] = true
	counts[card.card_id] = count(card.card_id) + 1
	_commit(counts, _pending, wallet)
	return true


func queue_asterion_pack() -> void:
	if asterion_pack_granted():
		return
	var wallet: Dictionary = _wallet.duplicate(true)
	var pending: Array[Dictionary] = _pending.duplicate()
	var pack: Dictionary = _make_pack(_random.randi_range(1, CATALOG.STARTER_PACK_COUNT))
	pack["id"] = ASTERION_PACK_ID
	pending.append(pack)
	wallet["asterion_intro_pack"] = true
	_commit(_counts, pending, wallet)


func asterion_pack_granted() -> bool:
	return bool(_wallet.get("asterion_intro_pack", false))


func has_asterion_pack() -> bool:
	for pack: Dictionary in _pending:
		if pack.id == ASTERION_PACK_ID:
			return true
	return false


func _can_open_from_inventory(pack: Dictionary) -> bool:
	var current: Node = get_tree().current_scene
	if pack.has("source"):
		return false
	var in_tutorial: bool = current != null and "test_enemy_health" in current
	return not in_tutorial or pack.id != ASTERION_PACK_ID


func pending_count() -> int:
	return _pending.filter(_can_open_from_inventory).size()


func open_pending(player: Player, pack_id: String = "", on_closed: Callable = Callable()) -> bool:
	var tree: SceneTree = get_tree()
	if _pending.is_empty() or tree.current_scene == null or tree.paused or player.dead or player.intro_locked:
		return false
	if tree.get_first_node_in_group(&"card_table_modal") != null:
		return false
	var pack: Dictionary = {}
	for candidate: Dictionary in _pending:
		if (_can_open_from_inventory(candidate) if pack_id.is_empty() else candidate.get("id", "") == pack_id):
			pack = candidate
			break
	if pack.is_empty():
		return false
	var volume: int = int(pack.volume)
	var cards: Array[CardDefinition] = CATALOG.restore_pack(volume, pack.codes)
	if cards.is_empty():
		return false
	var driver: Node = player.get_node_or_null("GameplayKit/Manifestations")
	if driver != null:
		driver.call("suspend_trigger")
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "PendingPack"
	layer.layer = 100
	layer.add_to_group(&"card_table_modal")
	layer.tree_exiting.connect(func() -> void: tree.paused = false, CONNECT_ONE_SHOT)
	if on_closed.is_valid():
		layer.tree_exiting.connect(on_closed, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	tree.current_scene.add_child(layer)
	var viewer: BoosterViewer = VIEWER.instantiate() as BoosterViewer
	viewer.show_close_button = not pack_id.is_empty()
	layer.add_child(viewer)
	viewer.viewer_closed.connect(layer.queue_free, CONNECT_ONE_SHOT)
	var reward_id: String = pack.id
	viewer.booster_opened.connect(func(_preview: Array[CardDefinition]) -> void: claim_table_pack(reward_id), CONNECT_ONE_SHOT)
	tree.paused = true
	viewer.open_pack(volume, cards, card_count)
	return true


func grant(cards: Array[CardDefinition]) -> void:
	for card: CardDefinition in cards:
		_counts[card.card_id] = count(card.card_id) + 1
	progress_changed.emit()


func count(card_id: StringName) -> int:
	return _counts.get(card_id, 0)
