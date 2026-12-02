extends Node
## Scene-owned music cues. Tracks by MintoDog.

const BASE: AudioStreamOggVorbis = preload("res://assets/soundtrack/open_world/exploration.ogg")
const HORDE: AudioStreamOggVorbis = preload("res://assets/soundtrack/open_world/horde.ogg")
const HEAVY_BATTLE: AudioStreamOggVorbis = preload("res://assets/soundtrack/heavy_battle_2_bpm185.ogg")
const HARD_BOSS: AudioStreamOggVorbis = preload("res://assets/soundtrack/hard_boss_battle_2_bpm210.ogg")
const HEAVY_BATTLE_PEAK: float = 40.0 * 240.0 / 185.0
const HARD_BOSS_PEAK: float = 64.0
const MUSIC_LEVEL: float = -20.0
const SILENCE_DB: float = -80.0

var _active: AudioStreamPlayer
var _attack: Tween


static func attach_to(parent: Node) -> Node:
	var cue: Node = (load("res://scripts/audio/scene_music.gd") as Script).new()
	cue.name = "SceneMusic"
	cue.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(cue)
	return cue


func play_track(track: AudioStreamOggVorbis, fade_in: float = 0.0, loop_start: float = 0.0) -> void:
	if is_instance_valid(_active) and _active.get_meta(&"source") == track:
		return
	fade_out(fade_in)
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.name = "MusicTrack"
	player.bus = &"Music"
	player.set_meta(&"source", track)
	var loop: AudioStreamOggVorbis = track.duplicate() as AudioStreamOggVorbis
	loop.loop = true
	loop.loop_offset = loop_start
	player.stream = loop
	player.volume_db = SILENCE_DB if fade_in > 0.0 else MUSIC_LEVEL
	add_child(player, true)
	_active = player
	player.play(loop_start)
	if fade_in > 0.0:
		_attack = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_attack.tween_property(player, "volume_db", MUSIC_LEVEL, fade_in)


func fade_out(duration: float = 0.5) -> void:
	if not is_instance_valid(_active):
		return
	if _attack != null and _attack.is_valid():
		_attack.kill()
	var player: AudioStreamPlayer = _active
	_active = null
	if duration <= 0.0:
		player.stop()
		player.queue_free()
		return
	var release: Tween = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	release.tween_property(player, "volume_db", SILENCE_DB, duration)
	release.tween_callback(player.queue_free)
