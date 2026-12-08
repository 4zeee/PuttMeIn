class_name Ball
extends RigidBody3D
## The ball is a person: a mini version of the ball player's own character.
## Physically it's just one sphere; the body on top is only for looks.
##
## Only the host simulates it. On clients the ball stays frozen and follows
## apply_snapshot(), so the visuals there go off at_rest/grabbing/etc, never
## off freeze.

signal came_to_rest
signal hard_hit(dv: float)
signal bounced(speed: float)   # off a wall
signal wall_tricked(kind: int)   # an armed Glue went off on a wall

const BeanScene := preload("res://scenes/bean.tscn")
const MODEL_SCALE := 0.55      # a mini version of the player's bean
const STICK_GAP := 0.3         # a rolling ball this close over the floor stays on it
const STICK_OFF_STEPS := 20    # after a jump or a lofted shot, don't pull it back down

var simulate := true
var pose: int = Tuning.POSE_TUCK
var zone: String = "tee"
var at_rest: bool = true
var grabbing: bool = false
var grab_kind: String = ""
var grab_word: String = ""
var air_stamina: float = Tuning.AIR_STAMINA
var _air_cap := 0.0                 # how fast it was rolling when it left the ground
var face_yaw: float = 0.0
var squash: float = 0.0
var damp_scale := 1.0               # the ICE modifier
var sinking := false
var lean := 0.0                     # which way it's leaning into a roll, -1 left to 1 right
var lean_time := 0.0                # seconds of leaning this shot
var lean_mult := 1.0                # Turbo lean
var steer_locked := false           # the shooter's Lockdown
var wall_trick := -1                # an armed Glue, for the next wall (host only)

var _has_pending := false
var _was_rolling := false
var _stick_off := 0                # steps left where the ball is let off the floor
var _lean_age := 0.0
var _lean_shown := 0.0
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
var _snaps: Array = []           # [arrival time, position, rotation], oldest first
var _clock := 0.0
var _tick_prev := Vector3.ZERO   # the last two physics positions, to draw it in between
var _tick_now := Vector3.ZERO
var _look_basis := Basis.IDENTITY  # how the bean is drawn, eased towards the roll or upright
var _rolled := Basis.IDENTITY      # the roll, from how far it has gone
var _last_drawn := Vector3.ZERO
var _target := {}              # the current pose: model transform and bone rotations
var _model: Bean
var _hat := 0
var _pop := 0.0                  # the bulge when the club hits, eases off
var _trail: MeshInstance3D
var _trail_mesh := ImmediateMesh.new()
var _trail_pts: Array = []       # [position, time], oldest first
var _trail_color := Color(0.92, 0.35, 0.48)

@onready var _body: Node3D = $Body


func _ready() -> void:
	add_to_group("balls")
	# if it falls asleep while frozen it ignores the next launch
	can_sleep = false
	set_look(0, 0)
	set_pose(Tuning.POSE_TUCK)
	freeze = true
	_make_trail()


## Dress the ball as the ball player: their character, shrunk, and their hat.
func set_look(character: int, hat: int, color: Color = Color(0.92, 0.35, 0.48)) -> void:
	if _model == null:
		_model = BeanScene.instantiate()
		_model.eye_boost = 1.15
		_body.add_child(_model)
	_model.set_color(color)
	_trail_color = color
	_model.set_style(character)
	_hat = -1
	wear(hat)
	set_pose(pose)
	_model.transform = _target["model"]


func launch(v: Vector3, spin: Vector3) -> void:
	at_rest = false
	grabbing = false
	_grab_used = false
	_flight_time = 0.0
	_rest_timer = 0.0
	air_stamina = Tuning.AIR_STAMINA
	lean_time = 0.0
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
	_trail_pts.clear()
	_tick_prev = pos
	_tick_now = pos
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
	if freeze or at_rest or steer_locked:
		return
	if dir.length_squared() < 0.01:
		return
	# on the ground you lean into the roll and turn it, for as long as it's
	# rolling. A ball that's stopped can't lean anywhere.
	if get_contact_count() > 0:
		var roll := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		if roll.length() > Tuning.REST_SPEED:
			var side := roll.normalized().cross(Vector3.UP)
			lean = clampf(dir.dot(side), -1.0, 1.0)
			_lean_age = 0.0
			lean_time += delta * absf(lean)
			# a slow ball still turns, or the end of every roll would be dead
			var speed := maxf(roll.length(), Tuning.ROLL_LEAN_MIN_SPEED)
			apply_central_force(side * lean * Tuning.ROLL_LEAN * lean_mult * speed * mass)
		return
	if air_stamina <= 0.0:
		return
	air_stamina = maxf(0.0, air_stamina - delta)
	var p: Dictionary = Tuning.POSES[pose]
	var push := dir.limit_length(1.0) * float(p["steer"])
	# steering in the air turns and slows the ball, but can't speed it up past
	# what it had leaving the ground. Holding W through a jump used to add
	# about 10 m/s.
	var flat := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var cap := maxf(_air_cap, Tuning.AIR_STEER_MIN_SPEED)
	if flat.length() > 0.01:
		var ahead := flat.normalized()
		var forward := push.dot(ahead)
		if forward > 0.0:
			push -= ahead * forward * clampf((flat.length() - cap * 0.8) / (cap * 0.2), 0.0, 1.0)
	apply_central_force(push * mass)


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
	if id == _hat or _model == null:
		return
	_hat = id
	var slot := _model.hat_slot()
	for old in slot.get_children():
		old.queue_free()
	var h := Hats.make(id)
	if h == null:
		return
	h.scale = Vector3.ONE * Golfer.HAT_SCALE
	slot.add_child(h)


func set_glow(on: bool) -> void:
	$Glow.visible = on


func set_pose(i: int) -> void:
	pose = i
	# no grip: the ball slides with exact drag, so a shot goes where the
	# preview says. The rolling you see is drawn in _process.
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = float(Tuning.POSES[i]["bounce"])
	physics_material_override = pm
	_target = _pose_layout(i)
	if _model != null:
		_model.ball_pose = i


func sink() -> void:
	_freeze_here()
	at_rest = true
	grabbing = false
	sinking = true


func reset_visual() -> void:
	sinking = false
	_sink = 0.0
	squash = 0.0


func wall_trick_done(kind: int) -> void:
	wall_tricked.emit(kind)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _has_pending:
		state.linear_velocity = _pending_velocity
		state.angular_velocity = _pending_spin
		_last_velocity = _pending_velocity
		_has_pending = false
		# jumps, lofted shots and trampolines are meant to leave the floor
		if _pending_velocity.y > 0.5:
			_stick_off = STICK_OFF_STEPS
			_was_rolling = false
		return
	var v := state.linear_velocity
	var floor_n := Vector3.ZERO
	var walled := false
	for i in state.get_contact_count():
		var n := state.get_contact_local_normal(i)
		if absf(n.y) < Tuning.WALL_NORMAL_Y:
			# the engine mostly just stops a ball that hits a wall, so bounce
			# it off using the speed it had coming in. Where two of the wall's
			# triangles meet it can report a sideways normal, so ask the wall
			# itself which way it faces.
			n = _wall_normal(state, i, n)
			# walls bounce the ball sideways only. Near the top of a wall the
			# normal tips up a little, and a hard hit there threw the ball
			# over it.
			n = Vector3(n.x, 0.0, n.z).normalized()
			var into := _last_velocity.dot(n)
			if into < -0.5 and not walled:
				v = _last_velocity - n * into * (1.0 + Tuning.WALL_BOUNCE)
				if wall_trick == Tuning.ABILITY_GLUE:
					v = Vector3.ZERO
				if wall_trick >= 0:
					wall_trick_done.call_deferred(wall_trick)
					wall_trick = -1
				walled = true
				bounced.emit.call_deferred(-into)
		else:
			floor_n += n
	if not walled and floor_n != Vector3.ZERO and _last_velocity.y > -2.0:
		var n := floor_n.normalized()
		# rolling, not landing: stay on the ground instead of hopping over the
		# seams in the floor. A fast putt can catch a seam hard enough to be
		# thrown a couple of metres up, so take off any lift the floor gave it
		# this step, however big. A jump already had its lift last step, so
		# that stays.
		var up := v.dot(n)
		var had := maxf(_last_velocity.dot(n), 0.0)
		if up > had:
			v -= n * (up - had)
		# and keep the speed the drag says it should have. Where the floor's
		# triangles meet the engine bleeds a bit off, so putts came up short of
		# the line.
		var g := state.total_gravity
		var should := (_last_velocity - n * _last_velocity.dot(n) + (g - n * g.dot(n)) * state.step) * (1.0 - linear_damp * state.step)
		var along := v - n * v.dot(n)
		if along.length() > 0.05 and along.length() < should.length() and along.length() > should.length() * 0.7:
			v += along.normalized() * (should.length() - along.length())
	var rolling := not walled and floor_n != Vector3.ZERO and _last_velocity.y > -2.0
	_stick_off = maxi(_stick_off - 1, 0)
	if not rolling and _was_rolling and _stick_off == 0 and floor_n == Vector3.ZERO and not walled:
		# a fast putt over the top of a climb used to take off and sail over
		# the walls. If the floor is still just under it, keep it on the floor.
		var q := PhysicsRayQueryParameters3D.create(state.transform.origin,
			state.transform.origin + Vector3.DOWN * (Tuning.BALL_RADIUS + STICK_GAP), collision_mask, [get_rid()])
		var hit := state.get_space_state().intersect_ray(q)
		if not hit.is_empty() and hit.normal.y >= 0.7:
			var away := v.dot(hit.normal)
			if away > 0.0:
				v -= hit.normal * away
			rolling = true
	_was_rolling = rolling
	state.linear_velocity = v
	var dv := (v - _last_velocity).length()
	_last_velocity = v
	if dv > Tuning.HARD_HIT_DV and _hard_cooldown <= 0.0:
		_hard_cooldown = 0.5
		hard_hit.emit.call_deferred(dv)


func _wall_normal(state: PhysicsDirectBodyState3D, i: int, fallback: Vector3) -> Vector3:
	var at := state.get_contact_local_position(i) + state.transform.origin
	var centre := state.transform.origin
	var dir := at - centre
	dir.y = 0.0
	if dir.length() < 0.01:
		return fallback
	dir = dir.normalized()
	var q := PhysicsRayQueryParameters3D.create(centre, centre + dir * (Tuning.BALL_RADIUS + 0.3), collision_mask, [get_rid()])
	var hit := state.get_space_state().intersect_ray(q)
	if hit.is_empty() or absf(hit.normal.y) >= Tuning.WALL_NORMAL_Y:
		return fallback
	return hit.normal


func _physics_process(delta: float) -> void:
	if not simulate:
		return
	_lean_age += delta
	if _lean_age > 0.1:
		lean = 0.0
	_tick_prev = _tick_now
	_tick_now = global_position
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
		_air_cap = Vector2(linear_velocity.x, linear_velocity.z).length()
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
	_snaps.append([_clock, pos, rot])
	if _snaps.size() > 8:
		_snaps.pop_front()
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


## Plays the host's ball back a moment late, between two real snapshots.
## Guessing ahead instead sends it through walls whenever it bounces.
func _follow_snapshot(delta: float) -> void:
	if not _has_snap:
		return
	_snap_age += delta
	var when := _clock - Tuning.SNAPSHOT_DELAY
	var pos: Vector3 = _snaps[-1][1]
	var rot: Quaternion = _snaps[-1][2]
	for i in range(_snaps.size() - 1, 0, -1):
		var a: Array = _snaps[i - 1]
		var b: Array = _snaps[i]
		if a[0] <= when:
			var k := clampf((when - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
			pos = (a[1] as Vector3).lerp(b[1], k)
			rot = (a[2] as Quaternion).slerp(b[2], k)
			break
	if _snaps.size() > 1 and when < _snaps[0][0]:
		pos = _snaps[0][1]
		rot = _snaps[0][2]
	global_transform = Transform3D(Basis(rot), pos)


## Where to draw the ball (and point the camera). On the host that's between
## the last two physics steps, so it moves smoothly at any frame rate.
func visual_position() -> Vector3:
	if not simulate or freeze:
		return global_position
	return _tick_prev.lerp(_tick_now, Engine.get_physics_interpolation_fraction())


func _process(delta: float) -> void:
	_clock += delta
	if not simulate:
		_follow_snapshot(delta)
	if sinking:
		_sink = minf(1.0, _sink + delta * 1.6)
	# tumbles with the sphere while it rolls, then settles upright facing the
	# shot. Eased both ways so it never snaps.
	var vis := visual_position()
	var step := vis - _last_drawn
	_last_drawn = vis
	step.y = 0.0
	if not at_rest and step.length() > 0.0005 and step.length() < 3.0:
		_rolled = Basis(Vector3.UP.cross(step.normalized()), step.length() / Tuning.BALL_RADIUS) * _rolled
	var want := _rolled.orthonormalized()
	if at_rest and not grabbing:
		want = Basis(Vector3.UP, face_yaw)
		_rolled = _look_basis
	_look_basis = _look_basis.slerp(want, 1.0 - exp(-14.0 * delta)).orthonormalized()
	# leaning into a roll tips it over sideways like a coin, so everyone can
	# see the ball's doing it
	_lean_shown = lerpf(_lean_shown, lean, 1.0 - exp(-10.0 * delta))
	var shown := _look_basis
	var roll := linear_velocity if simulate else _snap_vel
	roll.y = 0.0
	if absf(_lean_shown) > 0.01 and roll.length() > 0.2:
		shown = Basis(roll.normalized(), _lean_shown * deg_to_rad(Tuning.LEAN_TILT_DEG)) * _look_basis
	var b := global_transform.basis.orthonormalized().inverse() * shown
	_pop = move_toward(_pop, 0.0, delta * 4.0)
	var s := Vector3(1.0 + squash * 0.4, 1.0 - squash * 0.5, 1.0 + squash * 0.4) * (1.0 - _sink * 0.8) * (1.0 + _pop * _pop * 0.35)
	var smooth := global_transform.basis.inverse() * (visual_position() - global_position)
	_body.transform = Transform3D(b * Basis.from_scale(s), b * Vector3(0, -_sink * 1.2, 0) + smooth)
	_update_trail(vis)
	if _model == null:
		return
	var k := 1.0 - exp(-14.0 * delta)
	_model.transform = _model.transform.interpolate_with(_target["model"], k)
	# screams while it flies
	var v := linear_velocity if simulate else _snap_vel
	_model.screaming = not at_rest and not grabbing and v.length() > 7.0



## The club's just hit it: a quick bulge. Only for looks.
func pop() -> void:
	_pop = 1.0


func _make_trail() -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	_trail = MeshInstance3D.new()
	_trail.top_level = true
	_trail.mesh = _trail_mesh
	_trail.material_override = m
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.extra_cull_margin = 16384.0
	add_child(_trail)


## A ribbon along where the ball's just been, facing the camera, in the ball
## player's colour. Thick at the ball, thin at the tail.
func _update_trail(vis: Vector3) -> void:
	var v := linear_velocity if simulate else _snap_vel
	var moving := not at_rest and not grabbing and not sinking
	if moving and v.length() > Tuning.TRAIL_MIN_SPEED:
		if not _trail_pts.is_empty() and (_trail_pts[-1][0] as Vector3).distance_to(vis) > 6.0:
			_trail_pts.clear()
		if _trail_pts.is_empty() or (_trail_pts[-1][0] as Vector3).distance_to(vis) > 0.08:
			_trail_pts.append([vis, _clock])
	while not _trail_pts.is_empty() and _clock - float(_trail_pts[0][1]) > Tuning.TRAIL_TIME:
		_trail_pts.pop_front()
	_trail_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if _trail_pts.size() < 2 or cam == null:
		return
	var pts: Array = _trail_pts.duplicate()
	pts.append([vis, _clock])
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := pts.size()
	for i in n:
		var p: Vector3 = pts[i][0]
		var nxt: Vector3 = pts[mini(i + 1, n - 1)][0]
		var prv: Vector3 = pts[maxi(i - 1, 0)][0]
		var along := (nxt - prv)
		if along.length() < 0.001:
			along = Vector3.FORWARD
		var to_cam := cam.global_position - p
		var side := along.cross(to_cam).normalized()
		var age := clampf((_clock - float(pts[i][1])) / Tuning.TRAIL_TIME, 0.0, 1.0)
		var k := 1.0 - age
		var w := Tuning.TRAIL_WIDTH * 0.5 * k
		var c := Color(_trail_color, 0.95 * k)
		_trail_mesh.surface_set_color(c)
		_trail_mesh.surface_add_vertex(p + side * w)
		_trail_mesh.surface_set_color(c)
		_trail_mesh.surface_add_vertex(p - side * w)
	_trail_mesh.surface_end()


## Each pose: how the bean is turned (degrees) and where its middle is (in
## its own units), so it sits in the middle of the ball. The bean bends its
## own arms and legs for each pose.
const POSES := {
	Tuning.POSE_TUCK: {"turn": Vector3(-25, 0, 0), "middle": Vector3(0, 0.55, -0.1)},
	Tuning.POSE_STARFISH: {"turn": Vector3.ZERO, "middle": Vector3(0, 0.8, 0)},
	Tuning.POSE_PLANK: {"turn": Vector3(-90, 0, 0), "middle": Vector3(0, 0.85, 0)},
}


func _pose_layout(i: int) -> Dictionary:
	var def: Dictionary = POSES[i]
	var basis := Basis.from_euler(def["turn"] * PI / 180.0)
	var mid: Vector3 = basis * (def["middle"] * MODEL_SCALE)
	return {"model": Transform3D(basis.scaled(Vector3.ONE * MODEL_SCALE), -mid)}
