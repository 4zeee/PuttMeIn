extends Node3D
## Behind the title: a golfer lining up on the ball on one green, the flag on
## the other. Every few seconds the golfer swings and the ball hops out of
## the way. Drawn over the striped lawn, so nothing else shows.

const GolferScene := preload("res://scenes/golfer.tscn")
const BallScene := preload("res://scenes/ball.tscn")
const SWING_EVERY := 4.0
const HOP_TIME := 0.55

@onready var camera: Camera3D = $Camera3D
@onready var _tee: Node3D = $Tee
@onready var _pin: Node3D = $Pin
@onready var _flag: Node3D = $Pin/Flag

var _golfer: Golfer
var _ball: Ball
var _rest := Vector3.ZERO
var _yaw := 0.0
var _t := 0.0
var _next := 1.5


func _ready() -> void:
	# the day's light and colour, but no sky: the lawn shows through
	var env := Art.environment(camera.environment).duplicate() as Environment
	env.background_mode = Environment.BG_CLEAR_COLOR
	camera.environment = env
	var top := _tee.global_position.y + 0.15
	_rest = Vector3(_tee.global_position.x + 0.25, top + Tuning.BALL_RADIUS, 0.5)
	# aiming off to the left and a little towards us, so we see them three quarters on
	_yaw = Hole.yaw_towards(_rest, _rest + Vector3(-1.0, 0, 0.8))
	_ball = BallScene.instantiate()
	_ball.simulate = false
	add_child(_ball)
	_ball.set_look(3, 5, Color(0.45, 0.72, 1.0))
	_ball.teleport_rest(_rest)
	# a touch bigger than in a match, so it reads from across the screen
	_ball.scale = Vector3.ONE * 1.5
	_golfer = GolferScene.instantiate()
	_golfer.character_idx = 1
	_golfer.hat = 2
	_golfer.shirt = Color(1.0, 0.45, 0.7)
	_golfer.is_local = true
	add_child(_golfer)
	# on the far side of the ball, so they face the camera
	_golfer.take_stance(_rest, _yaw, top, true)
	_golfer.scale = Vector3.ONE * 0.8


func _process(delta: float) -> void:
	_t += delta
	if _t >= _next:
		_next = _t + SWING_EVERY
		_golfer.react("hit", 0.6)
	# the ball jumps clear just as the club comes through
	var since := _t - (_next - SWING_EVERY) - 0.25
	var up := 0.0
	if since > 0.0 and since < HOP_TIME and _t > 1.5:
		up = sin(since / HOP_TIME * PI) * 0.8
	# the ball draws itself where it was last put, facing face_yaw
	_ball.teleport_rest(_rest + Vector3.UP * up)
	_ball.face_yaw = PI - 0.35 + sin(_t * 2.5) * 0.3
	_flag.rotation.z = sin(_t * 1.7) * 0.04
