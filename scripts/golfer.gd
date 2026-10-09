class_name Golfer
extends CharacterBody3D
## A golfer on foot. Your own golfer is moved by your input on your machine;
## everyone else's follows the positions they send (apply_state).

const ArmSwing := preload("res://scripts/arm_swing.gd")

const MODEL_SCALE := 0.9       # the KayKit characters come out about 2.2 m tall
const SHOULDER := 1.107 * MODEL_SCALE
const ARM := 0.575 * MODEL_SCALE
const BALL_HEIGHT := 0.5       # where the club meets the ball
const STANCE := 1.25           # how far to the side of the ball the golfer stands
const CLUB_LENGTH := 1.0505    # the club model, top to bottom
const CLUB_TOP := 0.2818
# Swing angles, round the tilted swing plane. 0 is the club resting on the
# ball, positive is the backswing over the right shoulder.
const HAT_SCALE := 1.9
const HAT_HEIGHT := 0.86       # above the head bone, in the model's units
const ADDRESS_DEG := 0.0
const TOP_DEG := 150.0
const FINISH_DEG := -160.0

var player_name := ""
var shirt := Color.WHITE
var character_idx := 0
var hat := 0
var is_local := false
var locked := false                 # in the striker's stance
var move_input := Vector2.ZERO
var sprinting := false
var cam_yaw := 0.0                  # movement is relative to the camera

var _model: Node3D
var _anim: AnimationPlayer
var _arms: ArmSwing
var _knock := Vector3.ZERO
var _shove_anim := 0.0
var _react := ""               # a one-off animation (cheering, getting hit)
var _react_left := 0.0
var _swing_deg := ADDRESS_DEG
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _has_state := false
var _last_pos := Vector3.ZERO
var _speed := 0.0
var _fall_speed := 0.0

@onready var _swing: Node3D = $Pivot/Swing
@onready var _club: Node3D = $Pivot/Swing/Club
@onready var _label: Label3D = $NameLabel
@onready var _glow: OmniLight3D = $Glow


func _ready() -> void:
	_fit_club()
	set_character(character_idx)
	_label.text = player_name
	_label.modulate = shirt.lightened(0.4)
	_label.visible = not is_local
	_glow.light_color = shirt.lightened(0.3)
	set_swing(ADDRESS_DEG)


func set_character(i: int) -> void:
	character_idx = i
	for old in $Model.get_children():
		old.queue_free()
	_model = Art.make_character(i)
	_model.scale = Vector3.ONE * MODEL_SCALE
	$Model.add_child(_model)
	_anim = Art.anim_player(_model)
	_arms = ArmSwing.new()
	_arms.swing = _swing
	_arms.grip = ARM
	_model.find_children("*", "Skeleton3D", true, false)[0].add_child(_arms)
	play("Idle")
	wear(hat)


## Puts the club where the hands are and tilts the swing plane so the club
## head sits on the ball.
func _fit_club() -> void:
	var drop := SHOULDER - BALL_HEIGHT
	var reach := Vector2(STANCE, drop).length()
	$Pivot.position = Vector3(0, SHOULDER, 0)
	$Pivot.rotation = Vector3(atan2(STANCE, drop), 0, 0)
	var s := (reach - ARM) / CLUB_LENGTH
	_club.scale = Vector3.ONE * s
	_club.position = Vector3(0, -ARM - CLUB_TOP * s, 0)


## Puts the hat on the head bone so it moves with the animations.
func wear(id: int) -> void:
	hat = id
	for old in find_children("HatSlot", "", true, false):
		old.queue_free()
	Art.show_headgear(_model, id <= 0)
	var h := Hats.make(id)
	if h == null:
		return
	var skel: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	var att := BoneAttachment3D.new()
	att.name = "HatSlot"
	att.bone_name = "head"
	skel.add_child(att)
	# the hats are sized for a normal head; these heads are huge
	h.scale = Vector3.ONE * HAT_SCALE
	h.position = Vector3(0, HAT_HEIGHT, 0)
	h.name = "Hat"
	att.add_child(h)


func play(anim_name: String) -> void:
	if _anim != null and _anim.has_animation(anim_name) and _anim.current_animation != anim_name:
		_anim.play(anim_name, 0.15)


func _physics_process(delta: float) -> void:
	if not is_local:
		return
	var v := velocity
	if not locked:
		var dir := Vector3(move_input.x, 0, move_input.y).rotated(Vector3.UP, cam_yaw)
		var speed := Tuning.SPRINT_SPEED if sprinting else Tuning.WALK_SPEED
		var want := dir.limit_length(1.0) * speed
		v.x = move_toward(v.x, want.x, 60.0 * delta)
		v.z = move_toward(v.z, want.z, 60.0 * delta)
		if dir.length_squared() > 0.04:
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-12.0 * delta))
	else:
		v.x = 0.0
		v.z = 0.0
	v += _knock
	_knock = _knock.move_toward(Vector3.ZERO, 30.0 * delta)
	v.y = 0.0 if is_on_floor() and v.y < 0.0 else v.y - Tuning.GRAVITY * delta
	velocity = v
	move_and_slide()


func _process(delta: float) -> void:
	_shove_anim = maxf(0.0, _shove_anim - delta)
	_react_left = maxf(0.0, _react_left - delta)
	if not is_local and _has_state:
		global_position = global_position.lerp(_target_pos, 1.0 - exp(-15.0 * delta))
		rotation.y = lerp_angle(rotation.y, _target_yaw, 1.0 - exp(-15.0 * delta))
	var deg := _swing_deg
	if _shove_anim > 0.0:
		deg = lerpf(TOP_DEG, FINISH_DEG, 1.0 - _shove_anim / 0.35)
	_swing.rotation.z = deg_to_rad(deg)
	_animate(delta)
	# the shoulders turn with the club, and the arms only follow it while it's in use
	_arms.turn = deg_to_rad(deg) * 0.35
	_arms.active = _club.visible


## Speed comes from how far it moved, so it works for remote golfers too.
func _animate(delta: float) -> void:
	if delta <= 0.0:
		return
	var moved := global_position - _last_pos
	_last_pos = global_position
	_speed = lerpf(_speed, Vector2(moved.x, moved.z).length() / delta, 1.0 - exp(-10.0 * delta))
	_fall_speed = lerpf(_fall_speed, -moved.y / delta, 1.0 - exp(-10.0 * delta))
	_club.visible = locked or _shove_anim > 0.0
	if _shove_anim > 0.0:
		play("Unarmed_Melee_Attack_Punch_A")
	elif _react_left > 0.0:
		play(_react)
	elif locked:
		play("2H_Melee_Idle")
	elif _fall_speed > 6.0:
		play("Jump_Idle")
	elif _speed > 7.5:
		play("Running_A")
	elif _speed > 0.6:
		play("Walking_A")
	else:
		play("Idle")


func set_swing(deg: float) -> void:
	_swing_deg = deg


func swing_deg() -> float:
	return _swing_deg


func is_shoving() -> bool:
	return _shove_anim > 0.0


func set_glow(on: bool) -> void:
	_glow.visible = on


func play_shove() -> void:
	_shove_anim = 0.35


func knock(impulse: Vector3) -> void:
	_knock += Vector3(impulse.x, 0, impulse.z)
	velocity.y = maxf(velocity.y, 4.0)
	react("Hit_A", 0.6)


func react(anim_name: String, seconds: float) -> void:
	_react = anim_name
	_react_left = seconds


## Stand side-on to the ball with the left shoulder towards the target, like
## a right-handed golfer.
static func stance_spot(ball_pos: Vector3, yaw: float) -> Vector3:
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	return ball_pos - right * STANCE


func take_stance(ball_pos: Vector3, yaw: float, ground_y: float) -> void:
	locked = true
	var spot := stance_spot(ball_pos, yaw)
	global_position = Vector3(spot.x, ground_y, spot.z)
	rotation = Vector3(0, yaw - PI / 2.0, 0)
	velocity = Vector3.ZERO
	_target_pos = global_position
	_target_yaw = rotation.y


func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_target_pos = pos


func apply_state(pos: Vector3, yaw: float, swing: float, shoving: bool) -> void:
	_target_pos = pos
	_target_yaw = yaw
	_swing_deg = swing
	if shoving and _shove_anim <= 0.0:
		play_shove()
	if not _has_state:
		_has_state = true
		global_position = pos
		rotation.y = yaw
