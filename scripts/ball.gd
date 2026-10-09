class_name Ball
extends RigidBody3D
## The ball is a person. Physically it's just one sphere; the body on top
## is only for looks.
##
## Only the host simulates it. On clients the ball stays frozen and follows
## apply_snapshot(), so the visuals there go off at_rest/grabbing/etc, never
## off freeze.

signal came_to_rest
signal hard_hit(dv: float)

var simulate := true
var pose: int = Tuning.POSE_TUCK
var zone: String = "tee"
var at_rest: bool = true
var grabbing: bool = false
var grab_kind: String = ""
var grab_word: String = ""
var air_stamina: float = Tuning.AIR_STAMINA
var face_yaw: float = 0.0
var squash: float = 0.0
var damp_scale := 1.0               # the ICE modifier
var sinking := false

var _has_pending := false
var _pending_velocity := Vector3.ZERO
var _pending_spin := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _rest_timer := 0.0
var _flight_time := 0.0
var _grab_timer := 0.0
var _grab_used := false
var _hard_cooldown := 0.0
var _sink := 0.0
var _pin := Transform3D.IDENTITY
var _pin_frames := 0
var _snap_pos := Vector3.ZERO
var _snap_vel := Vector3.ZERO
var _snap_quat := Quaternion.IDENTITY
var _snap_age := 0.0
var _has_snap := false
var _targets := {}

@onready var _body: Node3D = $Body
@onready var _parts := {
	"torso": $Body/Torso, "head": $Body/Head,
	"arm_l": $Body/ArmL, "arm_r": $Body/ArmR,
	"leg_l": $Body/LegL, "leg_r": $Body/LegR,
}


func _ready() -> void:
	# if it falls asleep while frozen it ignores the next launch
	can_sleep = false
	set_pose(Tuning.POSE_TUCK)
	freeze = true


func launch(v: Vector3, spin: Vector3) -> void:
	at_rest = false
	grabbing = false
	_grab_used = false
	_flight_time = 0.0
	_rest_timer = 0.0
	air_stamina = Tuning.AIR_STAMINA
	squash = 0.0
	_pin_frames = 0
	freeze = false
	sleeping = false
	_pending_velocity = v
	_pending_spin = spin
	_has_pending = true


# Setting freeze = true on its own snaps a kinematic body back to wherever it
# was last teleported (usually the tee), so freeze in place instead.
func _freeze_here() -> void:
	var here := global_transform
	freeze = true
	_pin_to(here)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


# Keeps putting the frozen ball back for a few frames. Without this a late
# physics sync sometimes undid a teleport and left the ball hanging in the air.
func _pin_to(t: Transform3D) -> void:
	global_transform = t
	_pin = t
	_pin_frames = 3


func request_velocity(v: Vector3) -> void:
	_pending_velocity = v
	_pending_spin = angular_velocity
	_has_pending = true


func teleport_rest(pos: Vector3) -> void:
	freeze = true
	at_rest = true
	grabbing = false
	_has_pending = false
	squash = 0.0
	_pin_to(Transform3D(Basis.IDENTITY, pos))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


func crawl_to(pos: Vector3) -> void:
	if freeze and at_rest:
		_pin_to(Transform3D(global_transform.basis, pos))


func steer(dir: Vector3, delta: float) -> void:
	if freeze or at_rest or get_contact_count() > 0:
		return
	if air_stamina <= 0.0 or dir.length_squared() < 0.01:
		return
	air_stamina = maxf(0.0, air_stamina - delta)
	var p: Dictionary = Tuning.POSES[pose]
	apply_central_force(dir.limit_length(1.0) * float(p["steer"]) * mass)


## Grab the first grab point in reach. Once per shot, and only in the air
## (otherwise a putt could grab the flagpole from a metre away).
func try_grab(points: Array, cup: Vector3) -> bool:
	if _grab_used or freeze or at_rest or get_contact_count() > 0:
		return false
	for pt: GrabPoint in points:
		if global_position.distance_to(pt.global_position) <= pt.radius:
			grabbing = true
			grab_kind = pt.kind
			grab_word = pt.shout if pt.shout != "" else ("FLAGPOLE!" if pt.kind == "flag" else "The ball grabbed a tree!")
			_grab_used = true
			_grab_timer = 0.0
			_freeze_here()
			if grab_kind == "flag":
				_pin_to(Transform3D(global_transform.basis, Vector3(cup.x + 0.35, clampf(global_position.y, 0.9, 2.8), cup.z)))
			return true
	return false


func release_grab() -> void:
	if not grabbing:
		return
	grabbing = false
	freeze = false
	sleeping = false
	_rest_timer = 0.0
	_pending_velocity = Vector3.ZERO
	_pending_spin = Vector3.ZERO
	_has_pending = true


func wear(id: int) -> void:
	var head: Node3D = _parts["head"]
	for old in head.find_children("Hat", "", false, false):
		old.queue_free()
	var h := Hats.make(id)
	if h == null:
		return
	h.name = "Hat"
	h.scale = Vector3.ONE * 0.55
	h.position = Vector3(0, 0.14, 0)
	head.add_child(h)


func set_glow(on: bool) -> void:
	$Glow.visible = on


func set_pose(i: int) -> void:
	pose = i
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	pm.bounce = float(Tuning.POSES[i]["bounce"])
	physics_material_override = pm
	_targets = _pose_layout(i)


func sink() -> void:
	_freeze_here()
	at_rest = true
	grabbing = false
	sinking = true


func reset_visual() -> void:
	sinking = false
	_sink = 0.0
	squash = 0.0


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _has_pending:
		state.linear_velocity = _pending_velocity
		state.angular_velocity = _pending_spin
		_last_velocity = _pending_velocity
		_has_pending = false
		return
	var v := state.linear_velocity
	var dv := (v - _last_velocity).length()
	_last_velocity = v
	if dv > Tuning.HARD_HIT_DV and _hard_cooldown <= 0.0:
		_hard_cooldown = 0.5
		hard_hit.emit.call_deferred(dv)


func _physics_process(delta: float) -> void:
	if not simulate:
		return
	_hard_cooldown = maxf(0.0, _hard_cooldown - delta)
	if freeze:
		if _pin_frames > 0:
			_pin_frames -= 1
			global_transform = _pin
		if grabbing:
			_grab_timer += delta
			if _grab_timer >= Tuning.GRAB_MAX_TIME:
				release_grab()
		return
	_flight_time += delta
	var grounded := get_contact_count() > 0
	var p: Dictionary = Tuning.POSES[pose]
	if grounded:
		var d: float = float(Tuning.ZONE_DAMP.get(zone, 2.0)) * float(p["roll_mult"]) * damp_scale
		linear_damp = d
		angular_damp = d
	else:
		linear_damp = float(p["air_damp"])
		angular_damp = 0.2
	if grounded and linear_velocity.length() < Tuning.REST_SPEED:
		_rest_timer += delta
	else:
		_rest_timer = 0.0
	if _rest_timer >= Tuning.REST_TIME or _flight_time >= Tuning.MAX_FLIGHT_TIME:
		_freeze_here()
		at_rest = true
		came_to_rest.emit()


## Clients: the host's view of the ball, smoothed in _process.
func apply_snapshot(pos: Vector3, vel: Vector3, rot: Quaternion, pose_i: int, rest: bool,
		grab: bool, squash_f: float, is_sinking: bool, facing: float) -> void:
	_snap_pos = pos
	_snap_vel = vel
	_snap_quat = rot
	_snap_age = 0.0
	if pose_i != pose:
		set_pose(pose_i)
	at_rest = rest
	grabbing = grab
	squash = squash_f
	face_yaw = facing
	if is_sinking and not sinking:
		sinking = true
	elif not is_sinking and sinking:
		reset_visual()
	if not _has_snap:
		_has_snap = true
		global_position = pos


func snapshot_velocity() -> Vector3:
	return _snap_vel


func _follow_snapshot(delta: float) -> void:
	if not _has_snap:
		return
	_snap_age += delta
	var target := _snap_pos + _snap_vel * minf(_snap_age, 0.2)
	if global_position.distance_to(target) > 12.0:
		global_position = target
	else:
		global_position = global_position.lerp(target, 1.0 - exp(-20.0 * delta))
	var q := global_transform.basis.get_rotation_quaternion().slerp(_snap_quat, 1.0 - exp(-20.0 * delta))
	global_transform = Transform3D(Basis(q), global_position)


func _process(delta: float) -> void:
	if not simulate:
		_follow_snapshot(delta)
	if sinking:
		_sink = minf(1.0, _sink + delta * 1.6)
	var b := Basis.IDENTITY
	if at_rest and not grabbing:
		# sit upright facing the shot, whatever the sphere is doing
		b = global_transform.basis.orthonormalized().inverse() * Basis(Vector3.UP, face_yaw)
	var s := Vector3(1.0 + squash * 0.4, 1.0 - squash * 0.5, 1.0 + squash * 0.4) * (1.0 - _sink * 0.8)
	_body.transform = Transform3D(b * Basis.from_scale(s), b * Vector3(0, -_sink * 1.2, 0))
	var k := 1.0 - exp(-14.0 * delta)
	for part_name: String in _parts:
		var part: Node3D = _parts[part_name]
		part.transform = part.transform.interpolate_with(_targets[part_name], k)


## Position and rotation (degrees) of each body part for a pose. -Z is forward.
func _pose_layout(i: int) -> Dictionary:
	var layout: Dictionary
	match i:
		Tuning.POSE_STARFISH:
			layout = {
				"torso": [Vector3(0, 0, 0), Vector3(0, 0, 0)],
				"head": [Vector3(0, 0.47, 0), Vector3(0, 0, 0)],
				"arm_l": [Vector3(-0.38, 0.22, 0), Vector3(0, 0, 65)],
				"arm_r": [Vector3(0.38, 0.22, 0), Vector3(0, 0, -65)],
				"leg_l": [Vector3(-0.2, -0.45, 0), Vector3(0, 0, -22)],
				"leg_r": [Vector3(0.2, -0.45, 0), Vector3(0, 0, 22)],
			}
		Tuning.POSE_PLANK:
			layout = {
				"torso": [Vector3(0, 0, 0), Vector3(90, 0, 0)],
				"head": [Vector3(0, 0.02, -0.46), Vector3(0, 0, 0)],
				"arm_l": [Vector3(-0.13, 0, -0.78), Vector3(90, 0, 0)],
				"arm_r": [Vector3(0.13, 0, -0.78), Vector3(90, 0, 0)],
				"leg_l": [Vector3(-0.1, 0, 0.55), Vector3(90, 0, 0)],
				"leg_r": [Vector3(0.1, 0, 0.55), Vector3(90, 0, 0)],
			}
		_:
			layout = {
				"torso": [Vector3(0, 0, 0.05), Vector3(55, 0, 0)],
				"head": [Vector3(0, 0.14, -0.22), Vector3(40, 0, 0)],
				"arm_l": [Vector3(-0.21, 0, -0.1), Vector3(80, 0, 20)],
				"arm_r": [Vector3(0.21, 0, -0.1), Vector3(80, 0, -20)],
				"leg_l": [Vector3(-0.12, -0.18, -0.06), Vector3(100, 0, 0)],
				"leg_r": [Vector3(0.12, -0.18, -0.06), Vector3(100, 0, 0)],
			}
	var out := {}
	for part_name: String in layout:
		var rot: Vector3 = layout[part_name][1]
		out[part_name] = Transform3D(Basis.from_euler(rot * PI / 180.0), layout[part_name][0])
	return out
