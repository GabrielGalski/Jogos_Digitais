extends RefCounted

const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const PERIOD: int = 30 * 60
const SELL_PRICE: Dictionary[int, Vector2i] = {0: Vector2i(3, 5), 2: Vector2i(5, 10), 3: Vector2i(15, 20)}
const BUY_PRICE: Dictionary[int, Vector2i] = {0: Vector2i(1, 3), 2: Vector2i(3, 6), 3: Vector2i(10, 15)}

static func protects_last_copy(code: StringName) -> bool:
	return code in [&"M02", &"I01"]


static func cards_by_code() -> Dictionary[StringName, CardDefinition]:
	var cards: Dictionary[StringName, CardDefinition] = {}
	for definition: CardDefinition in CATALOG.implemented_cards():
		cards[CATALOG.alias(definition)] = definition
	return cards


static func dark_volumes() -> Array[int]:
	return [CATALOG.DRAGON_PACK, CATALOG.ELEMENTAL_PACK, CATALOG.VAMPIRE_PACK]


static func roll(merchant: StringName, expiration: int, counts: Dictionary, previous: Array, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var cards: Dictionary[StringName, CardDefinition] = cards_by_code()
	match merchant:
		&"tan":
			var volumes: Array[int] = dark_volumes()
			if not previous.is_empty():
				volumes.erase(int(previous[0].volume))
			var volume: int = volumes[rng.randi_range(0, volumes.size() - 1)]
			var price: int = rng.randi_range(15 if volume == CATALOG.DRAGON_PACK else 10, 20)
			if not previous.is_empty() and price == int(previous[0].price):
				price = price - 1 if price == 20 else price + 1
			result.append({"id": "%s:%d:0" % [merchant, expiration], "volume": volume, "price": price})
		&"ton":
			var dark: Array[int] = dark_volumes()
			for volume: int in [1, 2, 3, dark[rng.randi_range(0, dark.size() - 1)]]:
				var pack: Array = CATALOG.PACK_CODES[volume - 1]
				var code: StringName = pack[rng.randi_range(0, pack.size() - 1)]
				_add_card(result, merchant, expiration, code, cards[code], SELL_PRICE, rng)
		&"tun":
			var owned: Array[StringName] = []
			var repeat: Array[StringName] = []
			var last_codes: Array = previous.map(func(offer: Dictionary) -> StringName: return StringName(offer.code))
			for code: StringName in cards:
				if int(counts.get(cards[code].card_id, 0)) > 0:
					if code in last_codes:
						repeat.append(code)
					else:
						owned.append(code)
			for step: int in range(mini(owned.size() + repeat.size(), 3)):
				var pool: Array[StringName] = repeat if owned.is_empty() else owned
				var code: StringName = pool.pop_at(rng.randi_range(0, pool.size() - 1))
				_add_card(result, merchant, expiration, code, cards[code], BUY_PRICE, rng)
	return result


static func _add_card(result: Array[Dictionary], merchant: StringName, expiration: int, code: StringName,
		card: CardDefinition, prices: Dictionary[int, Vector2i], rng: RandomNumberGenerator) -> void:
	var limits: Vector2i = prices[card.rarity]
	result.append({"id": "%s:%d:%d" % [merchant, expiration, result.size()], "code": code,
		"price": rng.randi_range(limits.x, limits.y)})
