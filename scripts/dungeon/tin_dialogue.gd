extends RefCounted
## Dialogue content and route selection are independent of the NPC presentation.

const PLACES: Dictionary[String, String] = {
	"room_2_forest_east": "da floresta, ao sul da praça",
	"room_2_forest_west": "do outro lado da floresta, a sudoeste",
	"room_2_river_south": "do rio, a sudeste da praça",
	"room_2_river_north": "do rio, a nordeste",
	"room_2_castle_east": "do lado leste do castelo",
	"room_2_castle_west": "do lado oeste do castelo",
}
const DIRECTIONS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const TILE_SIZE: float = 16.0
const TIN_VOICE: AudioStream = preload("res://assets/audio/dialogue beeps/bleep011.wav")

var _tin: DialogueSpeaker = DialogueSpeaker.new()
var _nox: DialogueSpeaker = DialogueSpeaker.new()


func _init() -> void:
	_tin.display_name = "Tin"
	_tin.voice = TIN_VOICE
	_nox.display_name = "Nox"


func introduction(route_lines: Array[String], replay: bool = false) -> DialogueSequence:
	var sequence: DialogueSequence = DialogueSequence.new()
	sequence.sequence_id = &"tin_intro_replay" if replay else &"tin_intro"
	sequence.lines = [
		_line(_tin, "QUEM BATEU NA TAMPA?!"),
		_line(_tin, "Ah. Foi você, coisa pequena. Eu estava dormindo."),
		_line(_nox, "Eu achei que era um baú."),
		_line(_tin, "E acertou. Mexer com baús por aqui é um perigo."),
		_line(_tin, "Mas tudo bem. As mímicas da região gostam de conversa e de fichas. Eu conheço o pessoal daqui."),
		_line(_tin, "Quando tiver duas cartas iguais, volte aqui. Posso me interessar por uma delas."),
		_line(_tin, "Por ora, siga os caminhos da praça. Termine as hordas dos seis altares para carregar o warp do castelo."),
	]
	if not replay:
		var welcome: DialogueLine = _line(_tin, "Tome uma ficha. Pode ser que faça bons negócios com ela.")
		welcome.event_name = &"tin_intro_delivered"
		sequence.lines.append(welcome)
	_append_menu(sequence, "Tem mais alguma coisa que precisa saber?", route_lines)
	return sequence


func guide(route: Array[String]) -> DialogueSequence:
	var sequence: DialogueSequence = DialogueSequence.new()
	sequence.sequence_id = &"tin_guide"
	for message: String in route:
		sequence.lines.append(_line(_tin, message))
	_append_menu(sequence, "O que precisa saber?", [], true)
	return sequence


func _append_menu(sequence: DialogueSequence, question: String, route_lines: Array[String] = [], allow_replay: bool = false) -> void:
	var menu: DialogueLine = _line(_tin, question)
	var menu_index: int = sequence.lines.size()
	sequence.lines.append(menu)
	if not route_lines.is_empty():
		_add_topic(sequence, menu, menu_index, "Qual altar devo enfrentar?", " ".join(route_lines))
	_add_topic(sequence, menu, menu_index, "Como funcionam os altares?",
		"Chegue perto de um altar e aperte E. Vença a horda e o altar libera um booster. Para o warp, basta vencer cada altar uma vez.")
	_add_topic(sequence, menu, menu_index, "Como troco minhas cartas equipadas?",
		"I abre o equipamento. A Manifestação muda o disparo, a Infusão muda seu efeito e a Mutação dá outro poder a você. R abre o livro da coleção.")
	_add_topic(sequence, menu, menu_index, "Quais são os controles?",
		"WASD para andar, Shift para rolar, botão esquerdo para disparar e direito para aparar. E para interagir. Se a Mutação tiver ação, use F.")
	_add_topic(sequence, menu, menu_index, "Sobre cartas repetidas",
		"Guarde suas cartas repetidas. Quando minha banca estiver pronta para negociar, podemos conversar sobre elas.")
	if allow_replay:
		var replay: DialogueChoice = DialogueChoice.new()
		replay.text = "Ouvir nossa primeira conversa"
		replay.event_name = &"tin_replay_intro"
		replay.next_line_index = menu_index
		menu.choices.append(replay)
	_add_topic(sequence, menu, DialogueLine.END_DIALOGUE, "Até mais.",
		"Se achar uma peça rara, lembre de quem te deu as direções.")


func route(world: Node2D, point: Vector2, pedestals: Array, walkable: Dictionary, regional: bool = false) -> Array[String]:
	var pending: Dictionary[String, Vector2] = {}
	for pedestal: Node2D in pedestals:
		var encounter: Node2D = pedestal.get("encounter") as Node2D
		if not is_instance_valid(encounter) or bool(encounter.get("has_cleared_once")):
			continue
		var id: String = str(encounter.get("encounter_id"))
		if PLACES.has(id):
			pending[id] = world.to_local(pedestal.global_position)
	if pending.is_empty():
		var portal: Node = world.get_node_or_null("FinalPortal")
		if portal != null and bool(portal.get("ready_for_final_battle")):
			return ["Os seis altares já responderam. O portal no castelo leva à arena do Vampiro. Chegue perto e pressione E.",
				"O Dragão continua no covil a oeste da praça. Quando ele levantar voo, deixe espaço para desviar dos avisos no chão."]
		return ["Procure os altares ao longo dos caminhos que saem da praça."]
	var id: String = _closest_altar(world.to_local(point), pending, walkable)
	var place: String = PLACES[id]
	var directions: String = ("Aqui falta o altar %s." if regional else "Só falta o altar %s.") % place
	if pending.size() > 1:
		directions = ("Aqui faltam %d altares. Comece pelo altar %s." if regional else "Faltam %d altares. Comece pelo altar %s.") % [pending.size(), place]
	var lines: Array[String] = [directions]
	if id == "room_2_river_south":
		lines.append("Depois da horda, procure um warp ao lado do altar. Na arena do Golem, olhe onde pisa e saia dos avisos de pouso.")
	return lines


func _closest_altar(origin: Vector2, pending: Dictionary[String, Vector2], walkable: Dictionary) -> String:
	var start: Vector2i = Vector2i((origin / TILE_SIZE).floor())
	var targets: Dictionary[Vector2i, String] = {}
	var nearest: String = ""
	var distance: float = INF
	for id: String in pending:
		var point: Vector2 = pending[id]
		targets[Vector2i((point / TILE_SIZE).floor())] = id
		if point.distance_squared_to(origin) < distance:
			distance = point.distance_squared_to(origin)
			nearest = id
	# Route through walkable tiles so an altar across the river does not win by proximity alone.
	var queue: Array[Vector2i] = [start]
	var visited: Dictionary[Vector2i, bool] = {start: true}
	var cursor: int = 0
	while cursor < queue.size():
		var cell: Vector2i = queue[cursor]
		cursor += 1
		if targets.has(cell):
			return targets[cell]
		for direction: Vector2i in DIRECTIONS:
			var next: Vector2i = cell + direction
			if walkable.has(next) and not visited.has(next):
				visited[next] = true
				queue.append(next)
	return nearest


func _line(speaker: DialogueSpeaker, message: String, next: int = DialogueLine.NEXT_LINE) -> DialogueLine:
	var line: DialogueLine = DialogueLine.new()
	line.speaker = speaker
	line.text = message
	line.next_line_index = next
	return line


func _add_topic(sequence: DialogueSequence, menu: DialogueLine, next: int, title: String, message: String) -> void:
	var choice: DialogueChoice = DialogueChoice.new()
	choice.text = title
	choice.next_line_index = sequence.lines.size()
	menu.choices.append(choice)
	sequence.lines.append(_line(_tin, message, next))
