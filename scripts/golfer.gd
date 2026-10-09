class_name Golfer
extends CharacterBody3D
## A golfer on foot. Your own golfer is moved by your input on your machine;
## everyone else's follows the positions they send (apply_state).

const MODEL_HEIGHT := 1.8
const ADDRESS_DEG := 58.0
const TOP_DEG := -150.0
const FINISH_DEG := 190.0
const STAND_BACK := 1.3
const LOOPING := ["idle", "walk", "sprint", "holding-both", "fall"]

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
var _knock := Vector3.ZERO
var _shove_anim := 0.0
var _swing_deg := ADDRESS_DEG
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _has_state := false
var _last_pos := Vector3.ZERO
var _speed := 0.0
var _fall_speed := 0.0

@onready var _pivot: Node3D = $Pivot
@onready var _club: Node3D = $Pivot/Club
@onready var _label: Label3D = $NameLabel
@onready var _glow: OmniLight3D = $Glow


func _ready() -> void:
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
	_model = Art.character_scene(i).instantiate()
	_model.scale = Vector3.ONE * (MODEL_HEIGHT / Art.bounds(_model).size.y)
	$Model.add_child(_model)
	_anim = Art.anim_player(_model)
	for a in LOOPING:
		if _anim.has_animation(a):
			_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	play("idle")
	wear(hat)


## Puts the hat on the head bone so it moves with the animations.
func wear(id: int) -> void:
	hat = id
	for old in find_children("HatSlot", "", true, false):
		old.queue_free()
	var h := Hats.make(id)
	if h == null:
		return
	var skel: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	var att := BoneAttachment3D.new()
	att.name = "HatSlot"
	att.bone_name = "head"
	skel.add_child(att)
	# bone space is in the model's own units
	h.scale = Vector3.ONE / _model.scale.x
	h.position = Vector3(0, 0.31, 0)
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
	if not is_local and _has_state:
		global_position = global_position.lerp(_target_pos, 1.0 - exp(-15.0 * delta))
		rotation.y = lerp_angle(rotation.y, _target_yaw, 1.0 - exp(-15.0 * delta))
	if _shove_anim > 0.0:
		var k := 1.0 - _shove_anim / 0.35
		_pivot.rotation.x = deg_to_rad(lerpf(TOP_DEG, FINISH_DEG, k))
	else:
		_pivot.rotation.x = deg_to_rad(_swing_deg)
	_animate(delta)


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
		play("attack-melee-right")
	elif locked:
		play("holding-both")
	elif _fall_speed > 6.0:
		play("fall")
	elif _speed > 7.5:
		play("sprint")
	elif _speed > 0.6:
		play("walk")
	else:
		play("idle")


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


## Stand behind the ball facing the shot.
func take_stance(ball_pos: Vector3, yaw: float, ground_y: float) -> void:
	locked = true
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	global_position = Vector3(ball_pos.x, ground_y, ball_pos.z) - fwd * STAND_BACK
	rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	_target_pos = global_position
	_target_yaw = yaw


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
