extends Node3D
## The live backyard behind the title: the camera drifts past a golfer lining
## up on a very nervous ball, which hops every few seconds.

const GolferScene := preload("res://scenes/golfer.tscn")
const BeanScene := preload("res://scenes/bean.tscn")
const HOP_EVERY := 6.0
const HOP_TIME := 0.45
const DRIFT_PERIOD := 24.0

@onready var hole: Hole = $Backyard
@onready var camera: Camera3D = $Camera3D

var _golfer: Golfer
var _ball: Bean
var _ball_rest := Vector3.ZERO
var _yaw := 0.0
var _t := 0.0
var _next_hop := 3.0


func _ready() -> void:
	camera.environment = Art.environment(camera.environment)
	_yaw = Hole.yaw_towards(hole.tee, hole.cup)
	_ball_rest = hole.tee + Vector3(0, hole.ground_y(hole.tee) - hole.tee.y, 0)
	_ball = BeanScene.instantiate()
	add_child(_ball)
	_ball.scale = Vector3.ONE * 0.55
	_ball.set_color(Color(0.45, 0.72, 1.0))
	_ball.eye_boost = 1.15
	_ball.ball_pose = Tuning.POSE_TUCK
	_ball.global_position = _ball_rest
	_golfer = GolferScene.instantiate()
	_golfer.shirt = Color(1.0, 0.45, 0.7)
	_golfer.is_local = true
	add_child(_golfer)
	_golfer.take_stance(_ball_rest, _yaw, _ball_rest.y)
	_place_camera()


func _process(delta: float) -> void:
	_t += delta
	_place_camera()
	if _t >= _next_hop:
		_next_hop = _t + HOP_EVERY
		_golfer.react("hit", 0.6)
	var since := _t - (_next_hop - HOP_EVERY)
	var up := 0.0
	if since < HOP_TIME and _t > HOP_EVERY * 0.5:
		up = sin(since / HOP_TIME * PI) * 0.3
	_ball.global_position = _ball_rest + Vector3.UP * up
	_ball.rotation.y = _yaw + sin(_t * 3.0) * 0.15


## Low behind and to the side of the tee, swaying a few degrees either way.
func _place_camera() -> void:
	var sway := deg_to_rad(8.0) * sin(_t * TAU / DRIFT_PERIOD)
	var fwd := Vector3(sin(_yaw), 0, cos(_yaw)) * -1.0
	var right := fwd.cross(Vector3.UP)
	var look := _ball_rest + fwd * 2.0 - right * 4.5 + Vector3.UP * 1.4
	var back := (-fwd).rotated(Vector3.UP, sway - 0.5)
	camera.global_position = look + back * 13.0 + Vector3.UP * (2.6 + 0.15 * sin(_t * 0.9))
	camera.look_at(look, Vector3.UP)
