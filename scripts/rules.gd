class_name Rules
extends RefCounted
## Shot maths, scoring and turn order.


## loft goes from 0 (a flat putt) to 1 (the stick's full angle). A flat shot
## is softer too. On the green every stick hits flat along the ground.
static func launch_velocity(stick_idx: int, pwr: float, mishit: bool, yaw: float, jitter_deg: float, on_green: bool,
		loft: float = 1.0) -> Vector3:
	var s: Dictionary = Tuning.STICKS[clampi(stick_idx, 0, Tuning.STICKS.size() - 1)]
	if on_green:
		loft = 0.0
	loft = clampf(loft, 0.0, 1.0)
	pwr = shot_power(pwr, minf(loft * 4.0, 1.0))
	var speed: float = float(s["speed"]) * pwr * (Tuning.MISHIT_MULT if mishit else 1.0)
	var ang := deg_to_rad(float(s["angle"])) * loft
	speed *= lerpf(Tuning.CUE_PUTT_MULT if stick_idx == Tuning.STICK_CUE else Tuning.PUTT_SPEED_MULT, 1.0, loft)
	var y := yaw + deg_to_rad(jitter_deg)
	var flat := Vector3(-sin(y), 0.0, -cos(y))
	return flat * cos(ang) * speed + Vector3.UP * sin(ang) * speed


## How hard the meter actually hits. Rolled shots (shape 0) get a gentler
## start so short putts aren't a twitch of the mouse; it eases back to
## straight power as the shot lifts (shape 1).
static func shot_power(pwr: float, shape: float) -> float:
	pwr = clampf(pwr, 0.0, 1.0)
	return lerpf(pow(pwr, Tuning.ROLL_CURVE), pwr, clampf(shape, 0.0, 1.0))


## Steps the same gravity and drag as the physics until the ball hits the
## ground. ground is the hole's ground_y.
static func predict_arc(start: Vector3, v0: Vector3, air_damp: float, ground: Callable, max_time: float = 8.0,
		gravity_scale: float = 1.0, accel: Vector3 = Vector3.ZERO) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var p := start
	var v := v0
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * gravity_scale
	var dt := 1.0 / 60.0
	var t := 0.0
	pts.append(p)
	while t < max_time:
		v.y -= g * dt
		v += accel * dt
		v *= maxf(1.0 - air_damp * dt, 0.0)
		p += v * dt
		t += dt
		var floor_y: float = ground.call(p) + Tuning.BALL_RADIUS
		if p.y <= floor_y and v.y < 0.0:
			p.y = floor_y
			pts.append(p)
			break
		pts.append(p)
	return pts


## Where a putt stops. With linear damping the distance is speed / damp.
static func predict_roll(start: Vector3, v0: Vector3, roll_damp: float) -> Vector3:
	var flat := Vector3(v0.x, 0.0, v0.z)
	if flat.length() < 0.01 or roll_damp <= 0.0:
		return start
	return start + flat.normalized() * (flat.length() / roll_damp)


# The blame screen at the end of a match: [title, stat, text].
const AWARDS := [
	["BUTTERFINGERS", "whiffs", "hit the ball in the face %d times"],
	["MENACE", "shoves", "shoved the striker %d times"],
	["PUNCHING BAG", "shoved", "got shoved %d times"],
	["SPLASH ZONE", "splashes", "found water or out of bounds %d times"],
	["SPITEFUL BALL", "denied", "refused to go in %d times"],
	["BIG SPENDER", "spent", "blew %d points in the shop"],
	["LONG DRIVE", "longest", "hit one %d m"],
	["SHARPSHOOTER", "sunk", "sank %d holes"],
	["SHOW-OFF", "abilities", "used %d ball abilities"],
	["BACKSEAT DRIVER", "leans", "leaned on %d shots"],
]


## stats is peer -> {stat: number}. Returns [[title, peer, text], ...].
static func awards(stats: Dictionary) -> Array:
	var out: Array = []
	var ids: Array = stats.keys()
	ids.sort()
	for a: Array in AWARDS:
		var best := 0.0
		var who := 0
		for p in ids:
			var v := float(stats[p].get(a[1], 0))
			if v > best:
				best = v
				who = p
		if who != 0:
			out.append([a[0], who, a[2] % roundi(best)])
	return out


## Who's the ball each round. Everyone goes once before anyone goes twice.
static func ball_order(peer_ids: Array, seed_value: int) -> Array:
	var ids := peer_ids.duplicate()
	ids.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp
	return ids


# rotates who tees off first
static func golfer_order(peer_ids: Array, ball_peer: int, round_idx: int) -> Array:
	var ids := peer_ids.duplicate()
	ids.sort()
	ids.erase(ball_peer)
	if ids.is_empty():
		return ids
	var shift := round_idx % ids.size()
	return ids.slice(shift) + ids.slice(0, shift)


## Goes off the hole's par. The sinker gets POINTS_PAR for par, more under it
## and less over it, never below POINTS_SINK_MIN. The ball gets POINTS_OVER_PAR
## for every shot over par whether it goes in or not (if it never does, that's
## every shot up to the cap), and POINTS_BALL_IN on top if it goes in. Sinking
## it is always worth more to the striker than the bonus is to the ball, so
## nobody gains by missing on purpose.
static func hole_points(sinker: int, ball_peer: int, holed: bool, strokes: int, par: int) -> Dictionary:
	var pts := {}
	strokes = maxi(strokes, 1)
	var over := maxi(strokes - par, 0)
	if ball_peer != 0:
		pts[ball_peer] = over * Tuning.POINTS_OVER_PAR + (Tuning.POINTS_BALL_IN if holed else 0)
	if holed and sinker != 0:
		pts[sinker] = Tuning.POINTS_PAR + maxi(par - strokes, 0) * Tuning.POINTS_UNDER_PAR
		pts[sinker] = maxi(pts[sinker] - over * Tuning.POINTS_OVER_PAR, Tuning.POINTS_SINK_MIN)
	return pts


## How far a shoved swing sprays off line, in degrees. A clean hit goes straight.
static func stick_jitter(stick_idx: int, mishit: bool) -> float:
	if not mishit:
		return 0.0
	var s: Dictionary = Tuning.STICKS[clampi(stick_idx, 0, Tuning.STICKS.size() - 1)]
	return Tuning.MISHIT_YAW_JITTER * float(s["wobble"])


static func usable_stick(owned: Array, wanted: int) -> int:
	return wanted if owned.has(wanted) else Tuning.STICK_WOOD


static func can_buy(points: int, price: int, already_owned: bool) -> bool:
	return not already_owned and points >= price


static func can_shove(attacker_pos: Vector3, victim_pos: Vector3, since_last: float) -> bool:
	return since_last >= Tuning.SHOVE_COOLDOWN and attacker_pos.distance_to(victim_pos) <= Tuning.SHOVE_RANGE


static func ring_spot(center: Vector3, index: int, count: int, radius: float) -> Vector3:
	var a := TAU * float(index) / float(maxi(count, 1)) + 0.4
	return center + Vector3(cos(a), 0.0, sin(a)) * radius


## Runs the shot through the actual course: rolls along the ground, banks off
## walls the way the ball does, and for a lofted shot stops where it lands.
static func simulate_shot(space: PhysicsDirectSpaceState3D, start: Vector3, v0: Vector3, ground_damp: float, air_damp: float,
		lofted: bool, wind: Vector3, gravity_scale: float, mask: int, exclude: Array[RID], fall_y: float) -> PackedVector3Array:
	var shape := SphereShape3D.new()
	shape.radius = Tuning.BALL_RADIUS * 0.96
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = mask
	q.exclude = exclude
	var gravity := Vector3.DOWN * 9.8 * gravity_scale
	var dt := 1.0 / 30.0
	var p := start
	var v := v0
	var grounded := not lofted
	var pts := PackedVector3Array([p])
	# after the first wall it only goes a little further: past one bounce
	# the guess isn't worth showing
	var after_wall := -1.0
	for step in 300:
		v += (gravity + (Vector3.ZERO if grounded else wind)) * dt
		v *= exp(-(ground_damp if grounded else air_damp) * dt)
		grounded = false
		var left := dt
		for bounce in 3:
			var motion := v * left
			q.transform = Transform3D(Basis.IDENTITY, p)
			q.motion = motion
			var frac := space.cast_motion(q)
			if frac[1] >= 1.0:
				p += motion
				break
			p += motion * frac[0]
			left *= 1.0 - frac[0]
			q.transform = Transform3D(Basis.IDENTITY, p + motion * (frac[1] - frac[0]))
			q.motion = Vector3.ZERO
			var hit := space.get_rest_info(q)
			var n: Vector3 = hit.normal if not hit.is_empty() else -motion.normalized()
			# round a bend the wall is a row of boxes, and where two meet the
			# corner gives a sideways normal. Ask the wall which way it faces,
			# the same as the ball does.
			if not hit.is_empty() and absf(n.y) < Tuning.WALL_NORMAL_Y:
				var dir: Vector3 = hit.point - p
				dir.y = 0.0
				if dir.length() > 0.01:
					var ray := PhysicsRayQueryParameters3D.create(p, p + dir.normalized() * (Tuning.BALL_RADIUS + 0.3), mask, exclude)
					var face := space.intersect_ray(ray)
					if not face.is_empty() and absf(face.normal.y) < Tuning.WALL_NORMAL_Y:
						n = face.normal
			# stand a hair off the surface: a sweep that starts touching
			# something goes straight through it
			p += n * 0.02
			var into := v.dot(n)
			if n.y >= Tuning.WALL_NORMAL_Y:
				if lofted and into < -1.0:
					pts.append(p)
					return pts
				grounded = true
				if into < 0.0:
					v -= n * into
			elif into < 0.0:
				# sideways only, like the ball
				var side := Vector3(n.x, 0.0, n.z).normalized()
				v -= side * v.dot(side) * (1.0 + Tuning.WALL_BOUNCE)
				if after_wall < 0.0:
					after_wall = 0.0
		# keep it on top of the floor; slow sweeps that start touching can slip in
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * (shape.radius + 0.08), mask, exclude)
		var floor_hit := space.intersect_ray(ray)
		if not floor_hit.is_empty() and floor_hit.normal.y >= Tuning.WALL_NORMAL_Y and p.y < floor_hit.position.y + shape.radius + 0.02:
			if lofted and v.y < -1.0:
				pts.append(p)
				return pts
			p.y = floor_hit.position.y + shape.radius + 0.02
			grounded = true
			var down := v.dot(floor_hit.normal)
			if down < 0.0:
				v -= floor_hit.normal * down
		if step % 2 == 0:
			pts.append(p)
		if after_wall >= 0.0:
			after_wall += v.length() * dt
			if after_wall > Tuning.PREVIEW_AFTER_WALL:
				break
		if grounded and v.length() < Tuning.REST_SPEED:
			break
		if p.y < fall_y:
			break
	pts.append(p)
	return pts
