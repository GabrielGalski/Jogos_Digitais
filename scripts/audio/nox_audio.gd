extends Node
## Short local cues and one sustained voice per player.

const NOX_BUS: StringName = &"NoxSFX"
const WEAPON_BUS: StringName = &"WeaponSFX"
const STEP_DISTANCE: float = 20.0
const HURT_WINDOW: float = 0.085
const LOOP_LEVEL: float = -21.0
const DASH: AudioStream = preload("res://assets/audio/player/nox/dash.wav")
const HURT: AudioStream = preload("res://assets/audio/player/nox/hurt.wav")
const STEPS: Array[AudioStream] = [
	preload("res://assets/audio/player/nox/step_01.wav"),
	preload("res://assets/audio/player/nox/step_02.wav"),
]
const SHOTS: Dictionary[StringName, AudioStream] = {
	&"M01": preload("res://assets/audio/weapons/manifestations/m01/fire.wav"),
	&"M02": preload("res://assets/audio/weapons/manifestations/m02/fire.wav"),
	&"M05": preload("res://assets/audio/weapons/manifestations/m05/fire.wav"),
	&"M06": preload("res://assets/audio/weapons/manifestations/m06/fire.wav"),
	&"M07": preload("res://assets/audio/weapons/manifestations/m07/fire.wav"),
	&"M09": preload("res://assets/audio/weapons/manifestations/m09/fire.wav"),
	&"M10": preload("res://assets/audio/weapons/manifestations/m10/fire.wav"),
	&"M11": preload("res://assets/audio/weapons/manifestations/m11/fire.wav"),
}
const ACCENTS: Dictionary[StringName, AudioStream] = {
	&"M02": preload("res://assets/audio/weapons/manifestations/m02/first_blast.wav"),
	&"M09": preload("res://assets/audio/weapons/manifestations/m09/split.wav"),
}
const CHANNELS: Dictionary[StringName, Array] = {
	&"M04": [
		preload("res://assets/audio/weapons/manifestations/m04/start.wav"),
		preload("res://assets/audio/weapons/manifestations/m04/loop.wav"),
		preload("res://assets/audio/weapons/manifestations/m04/release.wav"),
	],
	&"M08": [
		preload("res://assets/audio/weapons/manifestations/m08/start.wav"),
		preload("res://assets/audio/weapons/manifestations/m08/loop.wav"),
		preload("res://assets/audio/weapons/manifestations/m08/release.wav"),
	],
}

var player: Player
var _step: AudioStreamPlayer
var _dash: AudioStreamPlayer
var _hurt: AudioStreamPlayer
var _shot_voices: Array[AudioStreamPlayer] = []
var _accent: AudioStreamPlayer
var _channel_edge: AudioStreamPlayer
var _loop: AudioStreamPlayer
var _loops: Dictionary[StringName, AudioStreamWAV] = {}
var _distance: float = 0.0
var _step_index: int = 0
var _shot_index: int = 0
var _hurt_left: float = 0.0
var _elite_left: float = 0.0
var _loop_gain: float = 0.0
var _loop_target: float = 0.0


func configure(subject: Player, manifestations: Node) -> void:
	player = subject
	_step = _make_voice(NOX_BUS)
	_dash = _make_voice(NOX_BUS)
	_hurt = _make_voice(NOX_BUS)
	_shot_voices = [_make_voice(WEAPON_BUS), _make_voice(WEAPON_BUS)]
	_accent = _make_voice(WEAPON_BUS)
	_channel_edge = _make_voice(WEAPON_BUS)
	_loop = _make_voice(WEAPON_BUS)
	for code: StringName in CHANNELS:
		var loop_stream: AudioStreamWAV = CHANNELS[code][1].duplicate() as AudioStreamWAV
		loop_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop_stream.loop_end = roundi(loop_stream.get_length() * loop_stream.mix_rate)
		_loops[code] = loop_stream
	player.walked.connect(_on_walked)
	player.dash_started.connect(_on_dash_started)
	player.damage_received.connect(_on_damage_received)
	player.elite_audio_featured.connect(_on_elite_featured)
	player.defeated.connect(_stop_movement_and_weapon)
	manifestations.connect("projectile_fired", _on_projectile_fired)
	manifestations.connect("projectile_accent", _on_projectile_accent)
	manifestations.connect("channel_activity_changed", _on_channel_activity)


func _make_voice(bus: StringName) -> AudioStreamPlayer:
	var voice: AudioStreamPlayer = AudioStreamPlayer.new()
	voice.bus = bus
	add_child(voice)
	return voice


func _play(voice: AudioStreamPlayer, stream: AudioStream, level: float, pitch: float = 1.0) -> void:
	voice.stream = stream
	voice.volume_db = level
	voice.pitch_scale = pitch
	voice.play()


func _on_walked(distance: float) -> void:
	if is_instance_valid(player.audio_horde) or _elite_left > 0.0:
		return
	_distance += distance
	if _distance < STEP_DISTANCE:
		return
	_distance = fposmod(_distance, STEP_DISTANCE)
	_play(_step, STEPS[_step_index], -27.0, randf_range(0.96, 1.04))
	_step_index = 1 - _step_index


func _on_dash_started() -> void:
	_step.stop()
	_distance = 0.0
	_play(_dash, DASH, -15.0 if _elite_left > 0.0 else -12.0)


func _on_damage_received(amount: float) -> void:
	if amount <= 0.0 or _hurt_left > 0.0:
		return
	_hurt_left = HURT_WINDOW
	_play(_hurt, HURT, -18.0 if is_instance_valid(player.audio_horde) else -9.0)


func _on_elite_featured(duration: float) -> void:
	_elite_left = maxf(_elite_left, duration)
	if _hurt.playing:
		_hurt.volume_db = minf(_hurt.volume_db, -23.0)


func _on_projectile_fired(code: StringName) -> void:
	var stream: AudioStream = SHOTS.get(code) as AudioStream
	if stream == null:
		return
	_play(_shot_voices[_shot_index], stream, -15.0 if _elite_left > 0.0 else -12.0, randf_range(0.97, 1.03))
	_shot_index = (_shot_index + 1) % _shot_voices.size()


func _on_projectile_accent(code: StringName) -> void:
	var stream: AudioStream = ACCENTS.get(code) as AudioStream
	if stream != null and not _accent.playing and not player.dead:
		_play(_accent, stream, -25.0 if _elite_left > 0.0 else -20.0)


func _on_channel_activity(code: StringName, active: bool) -> void:
	if not CHANNELS.has(code) or not can_process() or player.dead:
		return
	var sounds: Array = CHANNELS[code]
	if active:
		_play(_channel_edge, sounds[0], -17.0)
		_loop_gain = 0.0
		_loop_target = 1.0
		_play(_loop, _loops[code], -60.0)
	else:
		_loop_target = 0.0
		_play(_channel_edge, sounds[2], -21.0)


func _process(delta: float) -> void:
	_elite_left = maxf(0.0, _elite_left - delta)
	_hurt_left = maxf(0.0, _hurt_left - delta)
	if is_instance_valid(player.audio_horde) or _elite_left > 0.0 or player.intro_locked:
		_step.stop()
		_distance = 0.0
	if _loop.playing:
		_loop_gain = move_toward(_loop_gain, _loop_target, delta * 16.0)
		var duck: float = -7.0 if _elite_left > 0.0 else 0.0
		_loop.volume_db = LOOP_LEVEL + duck + linear_to_db(maxf(_loop_gain, 0.001))
		if _loop_gain <= 0.0:
			_loop.stop()


func _stop_movement_and_weapon() -> void:
	_step.stop()
	_dash.stop()
	_accent.stop()
	_channel_edge.stop()
	_loop.stop()
	for voice: AudioStreamPlayer in _shot_voices:
		voice.stop()
	_loop_gain = 0.0
	_loop_target = 0.0
	_distance = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and is_instance_valid(_step):
		_stop_movement_and_weapon()
		_hurt.stop()
