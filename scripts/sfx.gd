extends Node
## Sound effects. Autoloaded as Sfx.

const SOUNDS := {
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

var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)


func play(sound: String, pitch: float = 1.0) -> void:
	var p := _players[_next % _players.size()]
	_next += 1
	p.stream = SOUNDS[sound]
	p.pitch_scale = pitch
	p.play()


func play_at(sound: String, pos: Vector3, parent: Node, pitch: float = 1.0, volume_db: float = 0.0, from: float = 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = SOUNDS[sound]
	p.bus = "SFX"
	p.unit_size = 14.0
	p.max_distance = 140.0
	p.pitch_scale = pitch
	p.volume_db = volume_db
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play(from)
