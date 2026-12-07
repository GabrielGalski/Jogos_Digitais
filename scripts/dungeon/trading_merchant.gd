extends "res://scripts/dungeon/tin_merchant.gd"

const MARKET: Script = preload("res://scripts/cards/merchant_market.gd")
const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const PACK_NAMES: Dictionary[int, String] = {4: "Dragão", 5: "Elementais de Calimshan", 6: "Vampiro"}
const PROTECTED_CARD_LINE: String = "Sua última cópia? Essa carta é especial pra você. Comprar uma dessas dá azar. Pode guardar."
const VOICES: Dictionary[StringName, AudioStream] = {
	&"tan": preload("res://assets/audio/dialogue beeps/bleep014.wav"),
	&"ton": preload("res://assets/audio/dialogue beeps/bleep018.wav"),
	&"tun": preload("res://assets/audio/dialogue beeps/bleep023.wav"),
}
const REGIONS: Dictionary[StringName, Array] = {
	&"tan": ["room_2_forest_west", "room_2_forest_east"],
	&"ton": ["room_2_river_north", "room_2_river_south"],
	&"tun": ["room_2_castle_west", "room_2_castle_east"],
}
const INTRO: Dictionary[StringName, String] = {
	&"tan": "Sou Tan. Pega uma ficha e esse booster dos Dark Lords. Vai lá, abre aí pra gente ver o que sai.",
	&"ton": "Sou Ton. Vendo cartas avulsas. Toma uma ficha. Se vir uma carta que não conhece, aperte Tab e consulte o catálogo.",
	&"tun": "Sou Tun. Eu compro cartas. Toma uma ficha pela conversa. Aquele portal só abre quando alguém vence os seis altares. Do outro lado está o Vampiro.",
}
const OFFER_LABEL: Dictionary[StringName, String] = {
	&"tan": "Ver booster à venda", &"ton": "Ver cartas à venda", &"tun": "Vender cartas",
}
const TOPIC_LABEL: Dictionary[StringName, String] = {
	&"tan": "Boosters especiais", &"ton": "Consultar o catálogo", &"tun": "O portal do castelo",
}
const ROUTE_LABEL: Dictionary[StringName, String] = {
	&"tan": "Altares da floresta", &"ton": "Altares do rio", &"tun": "Altares do castelo",
}
var _speaker: DialogueSpeaker = DialogueSpeaker.new()


func set_profile(id: StringName, tint: Color) -> void:
	merchant_id = id
	merchant_name = String(id).capitalize()
	merchant_tint = tint
	_speaker.display_name = merchant_name
	_speaker.voice = VOICES[id]


func _start_conversation() -> void:
	var first: bool = not _introduced()
	if first:
		var sequence: DialogueSequence = _sequence(INTRO[merchant_id])
		sequence.lines[0].event_name = &"merchant_intro"
		sequence.lines[0].next_line_index = 0
		_start_box(sequence, true)
	else:
		_start_box(_main_menu(), false)


func _sequence(message: String) -> DialogueSequence:
	var sequence: DialogueSequence = DialogueSequence.new()
	sequence.sequence_id = merchant_id
	var line: DialogueLine = DialogueLine.new()
	line.speaker = _speaker
	line.text = message
	sequence.lines.append(line)
	return sequence


func _choice(sequence: DialogueSequence, title: String, event: StringName = &"", payload: Dictionary = {}, detail: String = "") -> void:
	var choice: DialogueChoice = DialogueChoice.new()
	choice.text = title
	choice.event_name = event
	choice.event_payload = payload
	choice.detail = detail
	choice.prefer_initial_focus = title == "Voltar" and event == &"merchant_catalog"
	choice.next_line_index = DialogueLine.END_DIALOGUE if event.is_empty() else 0
	sequence.lines[0].choices.append(choice)


func _main_menu(message: String = "") -> DialogueSequence:
	var gift: String = str(_session.call("merchant_gift_pending")) if merchant_id == &"tan" else ""
	if message.is_empty():
		if not gift.is_empty():
			message = "Vai lá, abre aí pra gente ver o que sai."
		elif merchant_id == &"tan":
			message = "Quer ver qual booster trouxe hoje?"
		elif merchant_id == &"ton":
			message = "Quer ver as cartas de hoje?"
		else:
			message = "Trouxe uma carta ou veio ver se o portal abriu?"
	var sequence: DialogueSequence = _sequence(message)
	if not gift.is_empty():
		_choice(sequence, "Abrir agora", &"merchant_open_pack", {"pack": gift})
	_choice(sequence, OFFER_LABEL[merchant_id], &"merchant_catalog")
	_choice(sequence, TOPIC_LABEL[merchant_id], &"merchant_topic")
	_choice(sequence, ROUTE_LABEL[merchant_id], &"merchant_route")
	if not gift.is_empty():
		_choice(sequence, "Guardar para depois")
	return sequence


func _catalog(message: String = "") -> DialogueSequence:
	_trading = true
	var cycle: Dictionary = _session.call("merchant_catalog", merchant_id)
	var remaining: int = maxi(0, int(cycle.get("until", 0)) - int(Time.get_unix_time_from_system()))
	var sequence: DialogueSequence = _sequence(message if not message.is_empty() else
		"Você tem %d fichas. Renovo as ofertas em %02d:%02d." % [_session.call("balance"), floori(remaining / 60.0), remaining % 60])
	var cards: Dictionary[StringName, CardDefinition] = MARKET.cards_by_code()
	for offer: Dictionary in cycle.get("offers", []):
		if bool(offer.get("used", false)):
			continue
		var title: String = "Booster · " + PACK_NAMES[int(offer.volume)] if offer.has("volume") else cards[StringName(offer.code)].display_name
		_choice(sequence, title, &"merchant_review", offer, _coin_price(int(offer.price)))
	if sequence.lines[0].choices.is_empty() and message.is_empty():
		sequence.lines[0].text = "Não tenho ofertas disponíveis. Volte em %02d:%02d." % [floori(remaining / 60.0), remaining % 60]
	_choice(sequence, "Voltar", &"merchant_menu")
	return sequence


func _review(offer: Dictionary) -> DialogueSequence:
	var cost: int = int(offer.price)
	var balance: int = int(_session.call("balance"))
	var reviewed_count: int = 0
	var text: String
	if merchant_id == &"tan":
		text = "Booster de %s." % PACK_NAMES[int(offer.volume)]
	else:
		var card: CardDefinition = MARKET.cards_by_code()[StringName(offer.code)]
		reviewed_count = int(_session.call("count", card.card_id))
		if merchant_id == &"tun":
			if reviewed_count == 0:
				_session.call("confirm_offer", merchant_id, str(offer.id), 0)
				return _catalog("Essa carta não está mais no seu fichário. Achou que eu não ia conferir?")
			if reviewed_count == 1 and MARKET.protects_last_copy(StringName(offer.code)):
				return _refuse_last_copy()
			text = "%s. Cópias depois da venda: %d." % [card.display_name, reviewed_count - 1]
			if reviewed_count == 1:
				text += " É sua única cópia."
				if _is_equipped(card):
					text += " Seu espaço de %s ficará vazio." % CardFace.ASPECT_NAMES[card.get_kind()]
		else:
			text = "%s · %s · %s." % [card.display_name, _set_name(StringName(offer.code)), _rarity(card.rarity)]
	var after: int = balance + (cost if merchant_id == &"tun" else -cost)
	var sequence: DialogueSequence = _sequence(text + (" Saldo após a troca: %d." % after if after >= 0 else " Faltam %d fichas." % -after))
	if after >= 0:
		_choice(sequence, ("%s por " % ("Vender" if merchant_id == &"tun" else "Comprar")) + _coin_price(cost),
			&"merchant_confirm", {"offer": offer, "count": reviewed_count})
	_choice(sequence, "Voltar", &"merchant_catalog")
	return sequence


func _coin_price(amount: int) -> String:
	return "%d ficha%s" % [amount, "" if amount == 1 else "s"]


func _refuse_last_copy() -> DialogueSequence:
	var sequence: DialogueSequence = _sequence(PROTECTED_CARD_LINE)
	_choice(sequence, "Voltar", &"merchant_catalog")
	return sequence


func _rarity(value: int) -> String:
	var names: Dictionary[int, String] = {0: "Normal", 2: "Rara", 3: "Lendária"}
	return names.get(value, "")


func _set_name(code: StringName) -> String:
	for index: int in range(CATALOG.PACK_CODES.size()):
		if code in CATALOG.PACK_CODES[index]:
			return PACK_NAMES.get(index + 1, "Vol. %d" % (index + 1))
	return ""


func _equipped_card(kind: int) -> CardDefinition:
	var gun: Node = _player.get_node("BoosterShooter")
	var runtime: CardCombatRuntime = gun.get("card_runtime")
	var loadout: CardLoadout = runtime.copy_loadout()
	var equipped: Array[CardDefinition] = [loadout.manifestation, loadout.infusion, loadout.mutation]
	return equipped[kind]


func _is_equipped(card: CardDefinition) -> bool:
	var equipped: CardDefinition = _equipped_card(card.get_kind())
	return equipped != null and CATALOG.alias(equipped) == CATALOG.alias(card)


func _finish_trade(payload: Dictionary) -> DialogueSequence:
	var offer: Dictionary = payload.offer
	var result: StringName = _session.call("confirm_offer", merchant_id, str(offer.id), int(payload.count))
	if result != &"ok" and is_instance_valid(_dialogue):
		const SFX: Script = preload("res://scripts/audio/game_sfx.gd")
		SFX.play(_dialogue, SFX.DENIED, -21.0, &"Master", 160)
	match result:
		&"ok":
			if merchant_id == &"tan":
				var sequence: DialogueSequence = _sequence("Negócio fechado. Quer abrir o booster agora?")
				_choice(sequence, "Abrir agora", &"merchant_open_pack", {"pack": str(offer.id)})
				_choice(sequence, "Abrir depois", &"merchant_menu")
				return sequence
			if merchant_id == &"tun" and int(payload.count) == 1:
				var card: CardDefinition = MARKET.cards_by_code()[StringName(offer.code)]
				if _is_equipped(card):
					var driver: Node = _player.get_node("GameplayKit/Manifestations")
					var methods: Array[StringName] = [&"select_model", &"select_infusion", &"select_mutation"]
					driver.call(methods[card.get_kind()], -1)
			return _catalog("Negócio fechado.")
		&"missing":
			return _catalog("Essa carta não está mais com você. Eu confiro antes de pagar.")
		&"protected":
			return _refuse_last_copy()
		&"changed":
			return _review(offer)
		&"insufficient":
			return _review(offer)
		_:
			return _catalog("Essa oferta acabou. Dê uma olhada nas que estão disponíveis.")


func _regional_route() -> DialogueSequence:
	_trading = false
	var regional: Array[Node2D] = []
	for pedestal: Node2D in _pedestals:
		var encounter: Node2D = pedestal.get("encounter")
		if encounter != null and str(encounter.get("encounter_id")) in REGIONS[merchant_id] and not bool(encounter.get("has_cleared_once")):
			regional.append(pedestal)
	var message: String = "Você já venceu os altares daqui."
	if not regional.is_empty():
		# Reuse the actual world route and the referenced altar direction.
		var directions: Array[String] = _guide.route(_world, _player.global_position, regional, _walkable, true)
		message = " ".join(directions)
	var extra: Dictionary[StringName, String] = {
		&"tan": " Na floresta, os caminhos abrem em clareiras perto dos dois altares.",
		&"ton": " Siga pela margem e use as pontes para cruzar. O altar mais ao sul abre o warp do Golem.",
		&"tun": " Tem um altar de cada lado do castelo.",
	}
	var sequence: DialogueSequence = _sequence(message + extra[merchant_id])
	_choice(sequence, "Voltar", &"merchant_menu")
	return sequence


func _topic() -> DialogueSequence:
	var message: String
	match merchant_id:
		&"tan":
			message = "Os boosters especiais são do Dragão, dos Elementais de Calimshan ou do Vampiro. O pacote diz de qual coleção vêm as cartas. O resto é surpresa."
		&"ton":
			message = "Fecha a conversa e aperta Tab. Procure a carta pelo nome no catálogo pra ver o que ela faz."
		&"tun":
			var portal: Node = _world.get_node_or_null("FinalPortal")
			var left: int = 6 - int(portal.get("completed_altars")) if portal != null else 6
			if left == 0:
				message = "Os seis altares já foram vencidos. Chegue perto do portal e aperte E. O Vampiro está do outro lado."
			elif left == 1:
				message = "Ainda falta vencer um altar. Só então o portal do Vampiro abre."
			else:
				message = "Ainda faltam %d altares. Vença cada um uma vez e o portal do Vampiro abre." % left
	var sequence: DialogueSequence = _sequence(message)
	_choice(sequence, "Voltar", &"merchant_menu")
	return sequence


func _on_dialogue_event(event: StringName, payload: Dictionary) -> void:
	match event:
		&"merchant_intro":
			var success: bool = _session.call("complete_merchant_intro", merchant_id)
			_show.call_deferred(_main_menu("" if success else "Não consegui guardar o presente. Fale comigo de novo."))
		&"merchant_menu":
			_trading = false
			_show.call_deferred(_main_menu())
		&"merchant_catalog":
			_show.call_deferred(_catalog())
		&"merchant_review":
			_show.call_deferred(_review(payload))
		&"merchant_confirm":
			_show.call_deferred(_finish_trade(payload))
		&"merchant_route":
			_show.call_deferred(_regional_route())
		&"merchant_topic":
			_show.call_deferred(_topic())
		&"merchant_open_pack":
			_open_pack.call_deferred(str(payload.pack))


func _show(sequence: DialogueSequence) -> void:
	if is_instance_valid(_dialogue):
		_dialogue.start_dialogue(sequence)


func _open_pack(pack_id: String) -> void:
	if not is_instance_valid(_dialogue):
		return
	_dialogue.close_dialogue()
	_session.call("open_pending", _player, pack_id, _after_gift if pack_id == "tan:first_gift" else Callable())


func _after_gift() -> void:
	if can_interact() and str(_session.call("merchant_gift_pending")).is_empty():
		_start_box(_main_menu("E aí, saiu coisa boa? Quando eu tiver outro desses, você sabe onde me achar."), false)
