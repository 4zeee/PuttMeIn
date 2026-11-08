class_name Bean
extends Node3D
## The bean everyone plays as: a capsule with googly eyes and floating hands.
## It's all animated here in code: waddling, wobbling, flailing.

const STYLES := ["Classic", "Sleepy", "Grumpy", "Shocked", "Derpy", "Cool"]
const LEG_ROOM := 0.1          # the body stands this far up, so the shoes show under it
const OUTLINE := preload("res://materials/hull_outline.tres")

## What it's doing: idle, walk, run, fall, hold, shove, hit, cheer.
var mode := "idle"
var speed := 0.0               # m/s along the ground, for the waddle
var grip: Node3D               # while holding the club the hands go here
var turn := 0.0                # body twist (the swing's shoulder turn)
var ball_pose := -1            # curled up as the ball (Tuning.POSE_*), or -1
var screaming := false
var eye_boost := 1.0           # the ball has bigger eyes

var _t := 0.0
var _mode_t := 0.0
var _last_mode := ""
var _blink_at := 2.0
var _style := 0
var _last_pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _tilt := Vector2.ZERO      # spring lean from speeding up and stopping
var _tilt_v := Vector2.ZERO
var _look := Vector2.ZERO      # googly pupils
var _look_v := Vector2.ZERO
var _has_pos := false

@onready var _wobble: Node3D = $Wobble
@onready var _body: Node3D = $Wobble/Body
@onready var _hands: Array[Node3D] = [$Wobble/HandL, $Wobble/HandR]
@onready var _feet: Array[Node3D] = [$Wobble/FootL, $Wobble/FootR]
@onready var _eyes: Array[Node3D] = [$Wobble/Body/Face/EyeL, $Wobble/Body/Face/EyeR]
@onready var _smile: Node3D = $Wobble/Body/Face/Smile
@onready var _open: Node3D = $Wobble/Body/Face/Open
@onready var _grin: Node3D = $Wobble/Body/Face/Grin


func _ready() -> void:
	_blink_at = randf_range(1.0, 4.0)
	set_style(_style)
	if Art.is_web_renderer():
		for path in ["Wobble/Body/BodyMesh", "Wobble/Body/Face/Nose", "Wobble/HandL", "Wobble/HandR", "Wobble/FootL", "Wobble/FootR"]:
			(get_node(path) as MeshInstance3D).material_overlay = OUTLINE
		for h in $Wobble/Body/Tuft.get_children():
			h.material_overlay = OUTLINE


func set_color(c: Color) -> void:
	var m: ShaderMaterial = $Wobble/Body/BodyMesh.material_override.duplicate()
	m.set_shader_parameter("base_color", c)
	$Wobble/Body/BodyMesh.material_override = m
	var hands := m.duplicate() as ShaderMaterial
	hands.set_shader_parameter("base_color", c.lightened(0.15))
	for h in _hands_nodes():
		h.material_override = hands
	var nose := m.duplicate() as ShaderMaterial
	nose.set_shader_parameter("base_color", c.darkened(0.2))
	$Wobble/Body/Face/Nose.material_override = nose
	var hair := m.duplicate() as ShaderMaterial
	hair.set_shader_parameter("base_color", c.darkened(0.25))
	for h in $Wobble/Body/Tuft.get_children():
		h.material_override = hair


func _hands_nodes() -> Array:
	return [$Wobble/HandL, $Wobble/HandR]


func set_style(i: int) -> void:
	_style = posmod(i, STYLES.size())
	if not is_node_ready():
		return
	var face := $Wobble/Body/Face
	face.get_node("BrowL").visible = _style == 2
	face.get_node("BrowR").visible = _style == 2
	face.get_node("Shades").visible = _style == 5
	_smile.rotation.z = PI / 2.0 + (0.17 if _style == 1 else 0.0)
	for e in _eyes:
		e.visible = _style != 5
	# never a matching pair; derpy is the worst of it
	_eyes[0].scale = Vector3.ONE * (1.35 if _style == 4 else (1.25 if _style == 3 else 1.0)) * eye_boost
	_eyes[1].scale = Vector3.ONE * (0.7 if _style == 4 else (1.25 if _style == 3 else 1.0)) * 0.72 * eye_boost


static func style_name(i: int) -> String:
	return STYLES[posmod(i, STYLES.size())]


func hat_slot() -> Node3D:
	return $Wobble/Body/HatSlot


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_t += delta
	if mode != _last_mode:
		_last_mode = mode
		_mode_t = 0.0
	_mode_t += delta
	var gp := global_position
	if not _has_pos:
		_has_pos = true
		_last_pos = gp
	var vel := (gp - _last_pos) / delta
	_last_pos = gp
	var accel := (vel - _vel) / delta
	_vel = _vel.lerp(vel, 1.0 - exp(-12.0 * delta))
	_springs(accel, delta)
	if ball_pose >= 0:
		_pose_ball()
	else:
		_animate()
	_face(delta)


## Leans and googly eyes: both are springs pushed around by acceleration.
func _springs(accel: Vector3, delta: float) -> void:
	var local := global_basis.inverse() * accel.limit_length(60.0)
	var push := Vector2(local.z, -local.x) * 0.004
	_tilt_v += (push - _tilt) * 90.0 * delta - _tilt_v * 9.0 * delta
	_tilt += _tilt_v * delta
	_tilt = _tilt.limit_length(0.5)
	_wobble.rotation = Vector3(_tilt.x, 0, _tilt.y)
	var eye_push := Vector2(-local.x, local.y) * 0.0012
	_look_v += (eye_push - _look) * 140.0 * delta - _look_v * 5.0 * delta
	_look += _look_v * delta
	_look = _look.limit_length(0.065)


func _animate() -> void:
	var stride := _t * clampf(speed, 2.0, 12.0) * 1.6
	var body_y := 0.0
	var squash := 1.0 + 0.02 * sin(_t * 2.5)
	var lean := 0.0
	var roll := 0.0
	var hand_l := Vector3(-0.66, 0.72 + 0.02 * sin(_t * 2.5), 0)
	var hand_r := Vector3(0.66, 0.72 + 0.02 * sin(_t * 2.5 + 0.6), 0)
	var foot_lift := [0.0, 0.0]
	var foot_step := [0.0, 0.0]
	_body.rotation.y = 0.0
	match mode:
		"walk", "run":
			var run := mode == "run"
			body_y = absf(sin(stride)) * (0.12 if run else 0.07)
			roll = sin(stride) * (0.08 if run else 0.13)
			lean = 0.3 if run else 0.08
			var swing := sin(stride) * (0.45 if run else 0.3)
			hand_l += Vector3(0, 0, swing)
			hand_r += Vector3(0, 0, -swing)
			for k in 2:
				var s := sin(stride + PI * k)
				foot_step[k] = -s * (0.3 if run else 0.2)
				foot_lift[k] = maxf(0.0, -cos(stride + PI * k)) * 0.12
		"fall":
			# arms up, flailing
			hand_l = Vector3(-0.6 + 0.1 * sin(_t * 20.0), 1.6, 0.1 * cos(_t * 17.0))
			hand_r = Vector3(0.6 + 0.1 * sin(_t * 19.0 + 1.0), 1.6, 0.1 * cos(_t * 21.0))
			foot_lift = [0.1 + 0.08 * sin(_t * 15.0), 0.1 + 0.08 * cos(_t * 15.0)]
		"hold":
			squash = 0.97
			_body.rotation.y = turn
			lean = 0.12
		"shove":
			var k := clampf(_mode_t / 0.18, 0.0, 1.0)
			var back := clampf((_mode_t - 0.18) / 0.2, 0.0, 1.0)
			hand_r = hand_r.lerp(Vector3(0.15, 0.9, -0.85), k - back)
			hand_l = hand_l.lerp(Vector3(-0.2, 0.85, -0.6), (k - back) * 0.6)
			lean = 0.25 * (k - back)
		"hit":
			var k := exp(-_mode_t * 4.0)
			squash = 1.0 - 0.25 * k * absf(sin(_mode_t * 18.0))
			roll = 0.4 * k * sin(_mode_t * 14.0)
			hand_l = Vector3(-0.7, 1.2, 0.2)
			hand_r = Vector3(0.7, 1.2, 0.2)
		"cheer":
			body_y = absf(sin(_mode_t * 9.0)) * 0.35
			hand_l = Vector3(-0.45, 1.75 + 0.1 * sin(_t * 18.0), 0)
			hand_r = Vector3(0.45, 1.75 + 0.1 * cos(_t * 18.0), 0)
	_body.position = Vector3(0, LEG_ROOM + body_y, 0)
	_body.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))
	_body.rotation.x = -lean
	_body.rotation.z = roll
	if mode == "hold" and grip != null:
		# both hands on the grip, one just above the other
		var down := grip.global_basis.y.normalized()
		hand_l = _wobble.to_local(grip.global_position + down * 0.12)
		hand_r = _wobble.to_local(grip.global_position)
	else:
		hand_l = _body.transform * hand_l
		hand_r = _body.transform * hand_r
	_hands[0].position = hand_l
	_hands[1].position = hand_r
	for k in 2:
		var side := -0.19 if k == 0 else 0.19
		_feet[k].position = Vector3(side, 0.11 + foot_lift[k], -0.26 + foot_step[k])


## Curled up inside the ball. Positions are in the bean's own units; the ball
## shrinks it and keeps it centred.
func _pose_ball() -> void:
	_body.rotation = Vector3.ZERO
	_body.position = Vector3.ZERO
	match ball_pose:
		Tuning.POSE_TUCK:
			_body.scale = Vector3(1.15, 0.7, 1.15)
			_hands[0].position = Vector3(-0.25, 0.45, -0.45)
			_hands[1].position = Vector3(0.25, 0.45, -0.45)
			_feet[0].position = Vector3(-0.2, 0.15, -0.4)
			_feet[1].position = Vector3(0.2, 0.15, -0.4)
		Tuning.POSE_STARFISH:
			_body.scale = Vector3.ONE
			_hands[0].position = Vector3(-0.85, 1.3, 0)
			_hands[1].position = Vector3(0.85, 1.3, 0)
			_feet[0].position = Vector3(-0.45, -0.05, 0)
			_feet[1].position = Vector3(0.45, -0.05, 0)
		_:
			_body.scale = Vector3(1.0, 1.05, 1.0)
			_hands[0].position = Vector3(-0.2, 1.85, 0)
			_hands[1].position = Vector3(0.2, 1.85, 0)
			_feet[0].position = Vector3(-0.12, -0.08, 0)
			_feet[1].position = Vector3(0.12, -0.08, 0)


func _face(delta: float) -> void:
	# blinking (sleepy beans keep their eyes half shut)
	_blink_at -= delta
	var open := 0.45 if _style == 1 else 1.0
	if _blink_at < 0.0:
		open = 0.1
		if _blink_at < -0.12:
			_blink_at = randf_range(2.0, 5.0)
	if mode == "hit" or screaming:
		open = 1.25
	for e in _eyes:
		var white: Node3D = e.get_node("White")
		white.scale = Vector3(1.0, open, 0.55)
		var pupil: Node3D = e.get_node("Pupil")
		pupil.position = Vector3(_look.x, _look.y * open, -0.075)
		pupil.visible = open > 0.3
	# mouth: a little smile, or wide open
	var shouting := screaming or mode == "hit" or mode == "cheer" or _style == 3
	# sleepy keeps a flat line, everyone else grins with their tongue out
	_smile.visible = not shouting and _style == 1
	_grin.visible = not shouting and _style != 1
	_open.visible = shouting
	var o := 1.6 if screaming else 1.0
	_open.scale = Vector3(o, 1.2 * o, 0.5)
