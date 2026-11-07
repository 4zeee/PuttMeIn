extends Node3D
## The live backyard behind the title: the camera drifts past a golfer lining
## up on a very nervous ball, which hops every few seconds.

const GolferScene := preload("res://scenes/golfer.tscn")
const BeanScene := preload("res://scenes/bean.tscn")
const HOP_EVERY := 6.0
const HOP_TIME := 0.45
const DRIFT_PERIOD := 24.0
const CAM_DIST := 6.5
const CAM_SHIFT := 1.6       # metres the frame slides left, putting the beans right of centre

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
	# no flag marker through the logo
	camera.set_cull_mask_value(Hole.MARKER_LAYER, false)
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


## Chest high, in front of the golfer at three quarters, swaying a few
## degrees either way. The frame is pushed left so the beans sit on the right
## and the menu has the left side.
func _place_camera() -> void:
	var sway := deg_to_rad(6.0) * sin(_t * TAU / DRIFT_PERIOD)
	var golfer := Golfer.stance_spot(_ball_rest, _yaw)
	var mid := (golfer + _ball_rest) * 0.5 + Vector3.UP * 1.0
	# the golfer faces the ball, so stand past the ball looking back, a bit round towards the hole
	var toward := (_ball_rest - golfer).normalized()
	var fwd := Vector3(sin(_yaw), 0, cos(_yaw)) * -1.0
	var out := (toward + fwd * 0.9).normalized().rotated(Vector3.UP, sway)
	camera.global_position = mid + out * CAM_DIST + Vector3.UP * (0.3 + 0.05 * sin(_t * 0.9))
	camera.look_at(mid, Vector3.UP)
	camera.h_offset = -CAM_SHIFT
