extends CanvasLayer

const COINS: Array[Texture2D] = [
	preload("res://assets/coins/coin1.png"),
	preload("res://assets/coins/coin2.png"),
	preload("res://assets/coins/coin34.png"),
	preload("res://assets/coins/coin5plus.png"),
]
const PLUS: Texture2D = preload("res://assets/coins/plus1.png")
const MINUS: Texture2D = preload("res://assets/coins/minus2.png")
const FONT: Font = preload("res://assets/font/determination.ttf")
const PULSE_DURATION: float = 0.7
const COIN_GAIN: AudioStream = preload("res://assets/audio/ui/coin_gain.wav")
const COIN_SPEND: AudioStream = preload("res://assets/audio/ui/coin_spend.wav")

var _stack: VBoxContainer
var _coin: TextureRect
var _balance: Label
var _delta_row: HBoxContainer
var _sign: TextureRect
var _amount: Label
var _time: float = 0.0
var _feedback: int = 0
var _waiting: Array[int] = []
var _plim: AudioStreamPlayer


func _ready() -> void:
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS
	_plim = AudioStreamPlayer.new()
	_plim.name = "CoinPlim"
	_plim.volume_db = -10.0
	add_child(_plim)
	var area: Control = Control.new()
	add_child(area)
	area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var margin: MarginContainer = MarginContainer.new()
	area.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var header: HBoxContainer = HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_END
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(header)
	_stack = VBoxContainer.new()
	header.add_child(_stack)
	_stack.add_theme_constant_override("separation", 0)
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top: HBoxContainer = HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(top)
	_coin = TextureRect.new()
	_coin.custom_minimum_size = Vector2(16, 24)
	_coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_coin)
	_balance = _make_label()
	_balance.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(_balance)
	_delta_row = HBoxContainer.new()
	_delta_row.custom_minimum_size.y = 9.0
	_delta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_delta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_delta_row.add_theme_constant_override("separation", 1)
	_stack.add_child(_delta_row)
	_sign = TextureRect.new()
	_sign.custom_minimum_size = Vector2(5, 8)
	_sign.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_delta_row.add_child(_sign)
	_amount = _make_label()
	_amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_delta_row.add_child(_amount)
	_delta_row.hide()
	var rewards: Node = get_node("/root/BoosterRewards")
	_update_balance(int(rewards.call("balance")), 0)
	_stack.visible = bool(rewards.call("wallet_visible"))
	rewards.connect(&"balance_changed", _update_balance)
	set_process(false)


func _make_label() -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_color_override("font_outline_color", Color("#211623"))
	return label


func _update_balance(balance: int, delta: int) -> void:
	var frame: int = 0 if balance <= 1 else (1 if balance == 2 else (2 if balance <= 4 else 3))
	_coin.texture = COINS[frame]
	_coin.modulate.a = 0.4 if balance == 0 else 1.0
	_balance.text = str(balance)
	if delta == 0:
		return
	_plim.stream = COIN_GAIN if delta > 0 else COIN_SPEND
	_plim.play()
	_stack.show()
	if _feedback != 0 and signi(_feedback) == signi(delta) and _time < 0.2 and _waiting.is_empty():
		_display_delta(_feedback + delta)
	elif not _waiting.is_empty() and signi(_waiting.back()) == signi(delta):
		_waiting[-1] += delta
	else:
		_waiting.append(delta)
	set_process(true)


func _display_delta(delta: int) -> void:
	_feedback = delta
	var glyph: AtlasTexture = AtlasTexture.new()
	glyph.atlas = PLUS if delta > 0 else MINUS
	glyph.region = Rect2(3, 7, 5, 5) if delta > 0 else Rect2(3, 9, 5, 1)
	_sign.texture = glyph
	_amount.text = str(absi(delta))
	_amount.modulate = Color.WHITE if delta > 0 else Color("#ff5858")
	_delta_row.show()


func _process(delta: float) -> void:
	if _feedback == 0 or _time >= PULSE_DURATION:
		if _waiting.is_empty():
			_feedback = 0
			_delta_row.hide()
			set_process(false)
			return
		_time = 0.0
		_display_delta(_waiting.pop_front())
	_time += delta
	_delta_row.modulate.a = 1.0 if fposmod(_time, 0.35) < 0.24 else 0.18
