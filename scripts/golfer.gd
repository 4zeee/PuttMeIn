class_name Golfer
extends CharacterBody3D
## A golfer on foot. Your own golfer is moved by your input on your machine;
## everyone else's follows the positions they send (apply_state).

const SHOULDER := 1.8          # where the swing pivots
const ARM := 0.8               # how far out the hands hold the club
const BALL_HEIGHT := 0.5       # where the club meets the ball
const STANCE := 1.9            # how far to the side of the ball the golfer stands
const CLUB_LENGTH := 1.0505    # the club model, top to bottom
const CLUB_TOP := 0.2818
const HAT_SCALE := 1.35        # the hats are made for a smaller head
# Swing angles, round the tilted swing plane. 0 is the club resting on the
# ball, positive is the backswing over the right shoulder.
const ADDRESS_DEG := 0.0
const TOP_DEG := 150.0
const FINISH_DEG := -160.0

var player_name := ""
var shirt := Color.WHITE
var character_idx := 0
var hat := 0
var is_local := false
var locked := false                 # in the striker's stance
var held := -1                      # a shop item swung instead of the club (a cue ability id), -1 for the club
var move_input := Vector2.ZERO
var sprinting := false
var cam_yaw := 0.0                  # movement is relative to the camera

var _knock := Vector3.ZERO
var _shove_anim := 0.0
var _react := ""               # a one-off (cheering, getting hit)
var _react_left := 0.0
var _swing_deg := ADDRESS_DEG
var lefty := false
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _has_state := false
var _last_pos := Vector3.ZERO
var _speed := 0.0
var _fall_speed := 0.0

@onready var bean: Bean = $Bean
@onready var _swing: Node3D = $Pivot/Swing
@onready var _club: Node3D = $Pivot/Swing/Club
# what each cue ability looks like in the golfer's hands, in Tuning.CUE_ABILITIES order
@onready var _items: Array[Node3D] = [$Pivot/Swing/PoolCue, $Pivot/Swing/BaseballBat, $Pivot/Swing/FryingPan]
@onready var _label: Label3D = $NameLabel
@onready var _glow: OmniLight3D = $Glow


func _ready() -> void:
	_fit_club()
	Art.toonify(_swing)
	bean.grip = $Pivot/Swing/Grip
	bean.set_color(shirt)
	set_character(character_idx)
	wear(hat)
	_label.text = player_name
	_label.modulate = shirt.lightened(0.4)
	_label.visible = not is_local
	_glow.light_color = shirt.lightened(0.3)
	set_swing(ADDRESS_DEG)


func set_character(i: int) -> void:
	character_idx = i
	bean.set_style(i)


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
	for item in _items:
		item.scale = _club.scale
		item.position = _club.position
	$Pivot/Swing/Grip.position = Vector3(0, -ARM, 0)


func wear(id: int) -> void:
	hat = id
	var slot := bean.hat_slot()
	for old in slot.get_children():
		old.queue_free()
	var h := Hats.make(id)
	if h == null:
		return
	h.scale = Vector3.ONE * HAT_SCALE
	slot.add_child(h)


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
	var deg := visual_swing()
	if _shove_anim > 0.0:
		deg = lerpf(TOP_DEG, FINISH_DEG, 1.0 - _shove_anim / 0.35)
	_swing.rotation.z = deg_to_rad(deg)
	bean.turn = deg_to_rad(deg) * 0.3
	_animate(delta)


## Speed comes from how far it moved, so it works for remote golfers too.
func _animate(delta: float) -> void:
	if delta <= 0.0:
		return
	var moved := global_position - _last_pos
	_last_pos = global_position
	_speed = lerpf(_speed, Vector2(moved.x, moved.z).length() / delta, 1.0 - exp(-10.0 * delta))
	_fall_speed = lerpf(_fall_speed, -moved.y / delta, 1.0 - exp(-10.0 * delta))
	_club.visible = locked and held < 0
	for i in _items.size():
		_items[i].visible = locked and held == i
	bean.speed = _speed
	if _shove_anim > 0.0:
		bean.mode = "shove"
	elif _react_left > 0.0:
		bean.mode = _react
	elif locked:
		bean.mode = "hold"
	elif _fall_speed > 6.0:
		bean.mode = "fall"
	elif _speed > 7.5:
		bean.mode = "run"
	elif _speed > 0.6:
		bean.mode = "walk"
	else:
		bean.mode = "idle"


func set_swing(deg: float) -> void:
	_swing_deg = deg


func swing_deg() -> float:
	return _swing_deg


## The angle as drawn: mirrored for a left-handed stance. This is what other
## screens get, so they don't need to know which way round it is.
func visual_swing() -> float:
	return -_swing_deg if lefty else _swing_deg


func is_shoving() -> bool:
	return _shove_anim > 0.0


func set_glow(on: bool) -> void:
	_glow.visible = on


func play_shove() -> void:
	_shove_anim = 0.35


func knock(impulse: Vector3) -> void:
	_knock += Vector3(impulse.x, 0, impulse.z)
	velocity.y = maxf(velocity.y, 4.0)
	react("hit", 0.7)


func react(what: String, seconds: float) -> void:
	_react = what
	_react_left = seconds


## Stand side-on to the ball with the left shoulder towards the target, like
## a right-handed golfer.
static func stance_spot(ball_pos: Vector3, yaw: float, left_handed := false) -> Vector3:
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	return ball_pos + right * STANCE * (1.0 if left_handed else -1.0)


## Stands side-on to the ball. Left-handed when there's a wall in the way of
## the usual side: the other side of the ball, facing the other way, with
## the swing mirrored.
func take_stance(ball_pos: Vector3, yaw: float, ground_y: float, left_handed := false) -> void:
	locked = true
	lefty = left_handed
	var spot := stance_spot(ball_pos, yaw, left_handed)
	global_position = Vector3(spot.x, ground_y, spot.z)
	rotation = Vector3(0, yaw - PI / 2.0 + (PI if left_handed else 0.0), 0)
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
