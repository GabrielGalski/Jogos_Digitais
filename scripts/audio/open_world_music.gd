extends AudioStreamPlayer
## Open-world arrangements from three MintoDog tracks, led by Heavy Dungeon.

const CHECK_INTERVAL: float = 0.20
const CROSSFADE_BEATS: float = 0.85
const HORDE_META: StringName = &"active_pedestal_encounter"
const DEPARTURE_DISTANCE: float = 46.0
const START_DELAY: float = 0.55
const START_FADE_SECONDS: float = 2.0
const DUCK_DB: float = -9.0
const CLEAR_CUTOFF: float = 20500.0
const MUFFLED_CUTOFF: float = 950.0

enum Clip { EXPLORATION, HORDE, DRAGON, RELEASE }

const CLIPS: Array[AudioStreamOggVorbis] = [
	preload("res://assets/soundtrack/open_world/exploration.ogg"),
	preload("res://assets/soundtrack/open_world/horde.ogg"),
	preload("res://assets/soundtrack/open_world/dragon.ogg"),
	preload("res://assets/soundtrack/open_world/release.ogg"),
]
const TEMPOS: Array[float] = [160.0, 160.0, 210.0, 160.0]
const BEATS: Array[int] = [184, 128, 168, 64]

var _player: Player
var _gameplay: Node
var _dragon: Node
var _interval: float = 0.0
var _last_clip: int = -1
var _transition_requested: bool = false
var _arrival_position: Vector2 = Vector2.INF
var _departed_for: float = 0.0
var _base_level: float
var _entry_fade: float = 0.0
var _duck: float = 0.0
var _low_pass: AudioEffectLowPassFilter


func _ready() -> void:
	_start_music.call_deferred()


func _start_music() -> void:
	var world: Node = get_parent()
	_player = world.get_node_or_null("Nox") as Player
	if _player == null:
		return
	_gameplay = world.get_node("Gameplay")
	_dragon = world.get_node_or_null("DragonEncounter")
	stream = _build_stream()
	_base_level = volume_db
	var world_bus: int = AudioServer.get_bus_index(bus)
	if world_bus >= 0 and AudioServer.get_bus_effect_count(world_bus) > 0:
		_low_pass = AudioServer.get_bus_effect(world_bus, 0) as AudioEffectLowPassFilter
		if _low_pass != null:
			_low_pass.cutoff_hz = CLEAR_CUTOFF
	world.connect(&"entry_finished", _record_arrival, CONNECT_ONE_SHOT)


func _record_arrival() -> void:
	_arrival_position = _player.global_position


func _wait_for_departure(delta: float) -> void:
	if not _arrival_position.is_finite() or _player.dead or _player.intro_locked or get_tree().paused:
		return
	if _departed_for == 0.0 and _player.global_position.distance_to(_arrival_position) < DEPARTURE_DISTANCE:
		return
	_departed_for += delta
	if _departed_for >= START_DELAY:
		volume_db = -80.0
		play()


func _update_mix(delta: float) -> void:
	_entry_fade = move_toward(_entry_fade, 1.0, delta / START_FADE_SECONDS)
	var modal: bool = get_tree().paused or get_tree().has_group(DialogueBox.ACTIVE_GROUP) or get_tree().has_group(&"card_table_modal")
	_duck = move_toward(_duck, 1.0 if modal else 0.0, delta / 0.35)
	volume_db = _base_level + DUCK_DB * _duck + linear_to_db(maxf(_entry_fade, 0.001))
	if _low_pass != null:
		_low_pass.cutoff_hz = CLEAR_CUTOFF * pow(MUFFLED_CUTOFF / CLEAR_CUTOFF, _duck)


func _build_stream() -> AudioStreamInteractive:
	var score: AudioStreamInteractive = AudioStreamInteractive.new()
	score.clip_count = CLIPS.size()
	score.initial_clip = Clip.EXPLORATION
	for index: int in range(CLIPS.size()):
		var track: AudioStreamOggVorbis = CLIPS[index].duplicate() as AudioStreamOggVorbis
		track.bpm = TEMPOS[index]
		track.bar_beats = 4
		track.beat_count = BEATS[index]
		track.loop_offset = 0.0
		track.loop = index != Clip.RELEASE
		score.set_clip_stream(index, track)
		score.set_clip_name(index, Clip.keys()[index])

	score.add_transition(AudioStreamInteractive.CLIP_ANY, AudioStreamInteractive.CLIP_ANY,
		AudioStreamInteractive.TRANSITION_FROM_TIME_NEXT_BAR, AudioStreamInteractive.TRANSITION_TO_TIME_START,
		AudioStreamInteractive.FADE_CROSS, CROSSFADE_BEATS)
	# The end of Heavy Dungeon already joins naturally to the original opening.
	score.add_transition(Clip.RELEASE, Clip.EXPLORATION, AudioStreamInteractive.TRANSITION_FROM_TIME_END,
		AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_DISABLED, 0.0)
	score.set_clip_auto_advance(Clip.RELEASE, AudioStreamInteractive.AUTO_ADVANCE_ENABLED)
	score.set_clip_auto_advance_next_clip(Clip.RELEASE, Clip.EXPLORATION)
	return score


func _process(delta: float) -> void:
	if not playing:
		_wait_for_departure(delta)
		return
	_update_mix(delta)
	if get_tree().paused:
		return
	_interval += delta
	if _interval < CHECK_INTERVAL:
		return
	_interval = 0.0
	var playback: AudioStreamPlaybackInteractive = get_stream_playback() as AudioStreamPlaybackInteractive
	if playback == null:
		return
	var current: int = playback.get_current_clip_index()
	if current != _last_clip:
		_last_clip = current
		_transition_requested = false

	var wanted: Clip = _encounter_clip()
	if wanted == Clip.EXPLORATION:
		if current != Clip.HORDE and current != Clip.DRAGON:
			return
		wanted = Clip.RELEASE
	if current != wanted and not _transition_requested:
		_transition_requested = true
		playback.switch_to_clip(wanted)


func _encounter_clip() -> Clip:
	if not is_instance_valid(_player) or _player.dead:
		return Clip.EXPLORATION
	if is_instance_valid(_dragon) and bool(_dragon.call("is_fighting")):
		return Clip.DRAGON
	if _gameplay.has_meta(HORDE_META):
		var horde: Node = _gameplay.get_meta(HORDE_META) as Node
		if is_instance_valid(horde):
			return Clip.HORDE
	return Clip.EXPLORATION
