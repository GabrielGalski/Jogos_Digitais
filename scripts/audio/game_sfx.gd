extends RefCounted

const CLICK: AudioStream = preload("res://assets/audio/ui/click.wav")
const DENIED: AudioStream = preload("res://assets/audio/ui/denied.wav")
const CARD: AudioStream = preload("res://assets/audio/boosters/card_flick.wav")
const TEAR: AudioStream = preload("res://assets/audio/boosters/seal_rip.wav")
const LEGENDARY: AudioStream = preload("res://assets/audio/boosters/legendary_reveal.wav")
const TELEPORT: AudioStream = preload("res://assets/audio/world/teleport.wav")
const PARRY: AudioStream = preload("res://assets/audio/player/nox/parry.wav")
const HEAL: AudioStream = preload("res://assets/audio/cards/heal.wav")
const STONE: AudioStream = preload("res://assets/audio/cards/stone_hit.wav")
const METEOR: AudioStream = preload("res://assets/audio/cards/meteor.wav")
const ELECTRIC: AudioStream = preload("res://assets/audio/cards/electric.wav")
const CRYSTAL: AudioStream = preload("res://assets/audio/cards/crystal.wav")
const WIND: AudioStream = preload("res://assets/audio/cards/wind.wav")
const BATS: AudioStream = preload("res://assets/audio/cards/bats.wav")
const RICOCHET: AudioStream = preload("res://assets/audio/cards/ricochet.wav")
const BLADES: AudioStream = preload("res://assets/audio/weapons/manifestations/m10/blades_shot.wav")


static func play(owner: Node, stream: AudioStream, level: float, bus: StringName = &"Master",
		cooldown_ms: int = 0) -> void:
	if not owner.is_inside_tree():
		return
	if cooldown_ms > 0:
		var key: StringName = StringName("sfx_" + stream.resource_path.get_file().get_basename())
		var now: int = Time.get_ticks_msec()
		if now < int(owner.get_meta(key, 0)):
			return
		owner.set_meta(key, now + cooldown_ms)
	var voice: AudioStreamPlayer = AudioStreamPlayer.new()
	voice.stream = stream
	voice.bus = bus
	voice.volume_db = level
	owner.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()


static func ui_click(control: Node) -> void:
	play(control, CLICK, -20.0, &"Master", 90)
