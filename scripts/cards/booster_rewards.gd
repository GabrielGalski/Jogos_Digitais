extends Node
## Collection and unopened boosters shared by the maps and retry scenes.

const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const VIEWER: PackedScene = preload("res://scenes/cards/booster_viewer.tscn")
const REPEAT_DECAY: float = 0.45
const MARKET: Script = preload("res://scripts/cards/merchant_market.gd")
const STARTER: CardLoadout = preload("res://resources/cards/starter_loadout.tres")
const TUTORIAL_ARENA: String = "res://scenes/tutorial_arena.tscn"
const TUTORIAL_PACK_PREFIX: String = "asterion:tutorial:"

signal balance_changed(balance: int, delta: int)

var _counts: Dictionary[StringName, int] = {}
var _pending: Array[Dictionary] = []
var _pedestals: Dictionary = {}
var _last_volume: int = 0
var _volume_streak: int = 0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _wallet: Dictionary = {}
var _play_session: String = "%s:%d" % [Time.get_unix_time_from_system(), randi()]


func _ready() -> void:
	_random.randomize()
	for card: CardDefinition in [CATALOG.MANIFESTATIONS[0].card, STARTER.infusion]:
		_counts[card.card_id] = 1


func _commit(counts: Dictionary[StringName, int], pending: Array[Dictionary], wallet: Dictionary, delta: int = 0) -> bool:
	_counts = counts
	_pending = pending
	_wallet = wallet
	if delta != 0:
		balance_changed.emit(balance(), delta)
	return true


func balance() -> int:
	return int(_wallet.get("balance", 0))


func wallet_visible() -> bool:
	return bool(_wallet.get("unlocked", false))


func owns(card: CardDefinition) -> bool:
	if card == null:
		return false
	var count_id: StringName = card.card_id
	if CATALOG.alias(card) == &"M01":
		count_id = CATALOG.MANIFESTATIONS[0].card.card_id
	return count(count_id) > 0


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
	return amount if _commit(_counts, _pending, wallet, amount) else 0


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
	return _commit(_counts, pending, wallet, 1)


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
	return cycle.duplicate(true) if _commit(_counts, _pending, wallet) else {}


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
				if current != reviewed_count:
					return &"changed"
				counts[card.card_id] = current - 1
			else:
				counts[card.card_id] = current + 1
		offer["used"] = true
		_change_balance(wallet, delta)
		return &"ok" if _commit(counts, pending, wallet, delta) else &"save_error"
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
	return {"volume": volume, "codes": codes}


func pedestal_respawn_at_msec(id: String) -> int:
	var entry: Dictionary = _pedestals.get(id, {})
	return int(entry.get("respawn_at", 0))


func record_pedestal_victory(id: String, cooldown_seconds: int, volume: int = 0, grant_booster: bool = true) -> bool:
	var now: int = Time.get_ticks_msec()
	if now < pedestal_respawn_at_msec(id):
		return false
	var queue: Array = pending_pedestal_packs(id)
	if grant_booster:
		queue.append(_make_pack(volume if volume > 0 else _roll_starter_volume()))
	_pedestals[id] = {"respawn_at": now + cooldown_seconds * 1000, "packs": queue}
	return true


func pending_pedestal_packs(id: String) -> Array:
	var entry: Dictionary = _pedestals.get(id, {})
	return entry.get("packs", [])


func claim_pedestal_pack(id: String, cards: Array[CardDefinition]) -> void:
	var queue: Array = pending_pedestal_packs(id)
	if queue.is_empty():
		return
	queue.pop_front()
	grant(cards)


func queue_random_pack() -> void:
	queue_pack(randi_range(1, CATALOG.PACK_CODES.size()))


func queue_pack(volume: int, amount: int = 1) -> void:
	for index: int in range(amount):
		_pending.append(_make_pack(volume))

func grant_asterion_card(card: CardDefinition) -> bool:
	if bool(_wallet.get("asterion_intro_card", false)):
		return true
	var wallet: Dictionary = _wallet.duplicate(true)
	var counts: Dictionary[StringName, int] = _counts.duplicate()
	wallet["asterion_intro_card"] = true
	counts[card.card_id] = count(card.card_id) + 1
	return _commit(counts, _pending, wallet)


func queue_asterion_packs() -> bool:
	if bool(_wallet.get("asterion_intro_packs", false)):
		return true
	var wallet: Dictionary = _wallet.duplicate(true)
	var pending: Array[Dictionary] = _pending.duplicate()
	for volume: int in range(1, CATALOG.STARTER_PACK_COUNT + 1):
		var pack: Dictionary = _make_pack(volume)
		pack["id"] = TUTORIAL_PACK_PREFIX + str(volume)
		pending.append(pack)
	wallet["asterion_intro_packs"] = true
	return _commit(_counts, pending, wallet)


func next_asterion_pack() -> String:
	for pack: Dictionary in _pending:
		var id: String = str(pack.get("id", ""))
		if id.begins_with(TUTORIAL_PACK_PREFIX):
			return id
	return ""


func _can_open_from_inventory(pack: Dictionary) -> bool:
	var current: Node = get_tree().current_scene
	return current == null or current.scene_file_path != TUTORIAL_ARENA \
		or not str(pack.get("id", "")).begins_with(TUTORIAL_PACK_PREFIX)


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
	layer.add_child(viewer)
	viewer.viewer_closed.connect(layer.queue_free, CONNECT_ONE_SHOT)
	viewer.booster_opened.connect(_claim_pending.bind(pack), CONNECT_ONE_SHOT)
	tree.paused = true
	viewer.open_pack(volume, cards)
	return true


func _claim_pending(cards: Array[CardDefinition], pack: Dictionary) -> void:
	var index: int = _pending.find(pack)
	if index < 0:
		return
	var pending: Array[Dictionary] = _pending.duplicate()
	pending.remove_at(index)
	var counts: Dictionary[StringName, int] = _counts.duplicate()
	for card: CardDefinition in cards:
		counts[card.card_id] = count(card.card_id) + 1
	_commit(counts, pending, _wallet)


func grant(cards: Array[CardDefinition]) -> void:
	for card: CardDefinition in cards:
		_counts[card.card_id] = count(card.card_id) + 1


func count(card_id: StringName) -> int:
	return _counts.get(card_id, 0)
