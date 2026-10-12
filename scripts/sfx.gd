extends Node
## Sound effects. Autoloaded as Sfx.

## The itch build only has the ball being hit and bouncing. Anything else
## the game asks for is just skipped.
const SOUNDS := {
	"hit": preload("res://assets/sounds/hit_soft.wav"),
	"bounce": preload("res://assets/sounds/bounce_soft.wav"),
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
	p.volume_db = volume_db
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play(from)
