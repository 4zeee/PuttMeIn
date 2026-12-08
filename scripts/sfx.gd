extends Node
## Sound effects. Autoloaded as Sfx.

## No music in the itch build. Everything else is back, turned down to sit
## around the soft hit and bounce (the old ones came in much louder).
const SOUNDS := {
	"hit": preload("res://assets/sounds/hit_soft.wav"),
	"bounce": preload("res://assets/sounds/bounce_soft.wav"),
	"boing": preload("res://assets/sounds/boing.wav"),
	"bonk": preload("res://assets/sounds/bonk.wav"),
	"coin": preload("res://assets/sounds/coin.wav"),
	"cup": preload("res://assets/sounds/cup.wav"),
	"ding": preload("res://assets/sounds/ding.wav"),
	"fanfare": preload("res://assets/sounds/fanfare.wav"),
	"oof": preload("res://assets/sounds/oof.wav"),
	"sad": preload("res://assets/sounds/sad.wav"),
	"skip": preload("res://assets/sounds/skip.wav"),
	"splash": preload("res://assets/sounds/splash.wav"),
	"swing": preload("res://assets/sounds/swing.wav"),
	"thud": preload("res://assets/sounds/thud.wav"),
	"thwack": preload("res://assets/sounds/thwack.wav"),
	"whack": preload("res://assets/sounds/whack.wav"),
}

## dB taken off each one so they all land at about the same loudness.
## The cup and the fanfare are left a bit louder, they're the good bit.
const TRIM := {
	"boing": -20.0,
	"bonk": -21.0,
	"coin": -16.0,
	"cup": -6.0,
	"ding": -13.0,
	"fanfare": -13.0,
	"oof": -16.0,
	"sad": -16.0,
	"skip": -14.0,
	"splash": -19.0,
	"swing": -22.0,
	"thud": -19.0,
	"thwack": -17.0,
	"whack": -20.0,
}

var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)


func play(sound: String, pitch: float = 1.0) -> void:
	if not SOUNDS.has(sound):
		return
	var p := _players[_next % _players.size()]
	_next += 1
	p.stream = SOUNDS[sound]
	p.pitch_scale = pitch
	p.volume_db = TRIM.get(sound, 0.0)
	p.play()


func play_at(sound: String, pos: Vector3, parent: Node, pitch: float = 1.0, volume_db: float = 0.0, from: float = 0.0) -> void:
	if not SOUNDS.has(sound):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = SOUNDS[sound]
	p.bus = "SFX"
	p.unit_size = 14.0
	p.max_distance = 140.0
	p.pitch_scale = pitch
	p.volume_db = volume_db + TRIM.get(sound, 0.0)
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play(from)
