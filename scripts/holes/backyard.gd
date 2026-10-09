extends Hole
## The Backyard: a mini golf course somebody's dad built out of whatever was in
## the shed. Plywood lanes, a ramp over the paddling pool, a lawnmower that
## doesn't stop for anyone, a leaf blower, and a toilet for a cup.
##
## The ground here is stacked (ramps, a table, the pool), so the rules ask the
## physics where the ground is instead of using flat zones. Every floor piece
## says which zone it is with a "zone" meta. The lawn is "ob"; junk without a
## zone (tyres, crates, the tops of walls) plays as fairway.

const POOL := Rect2(-6, -58, 12, 12)         # x, z of the paddling pool
const WATER_Y := -0.5
const LAWN_Y := -0.8
const TRACK := Rect2(-10, -107, 20, 115)      # keep the scenery off this
const TOILET_RADIUS := 2.0
const TOILET_RIM := 1.7
const MOWER_Z := -18.0
const MOWER_RANGE := 4.2
const MOWER_PERIOD := 7.0
const BLOWER := Rect2(-7, -74, 13, 6)         # where the leaf blower reaches
const BLOWER_PUSH := 7.0                      # m/s^2 towards -x

var _junk: Array[RigidBody3D] = []


func _ready() -> void:
	super()
	for n in find_children("*", "RigidBody3D", true, false):
		_junk.append(n)


func _ground_hit(p: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 40.0, p.z), Vector3(p.x, -40.0, p.z), 1)
	q.exclude = _junk.map(func(j): return j.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(q)


func ground_y(p: Vector3) -> float:
	var hit := _ground_hit(p)
	return hit.position.y if not hit.is_empty() else LAWN_Y


func zone_at(p: Vector3) -> String:
	var hit := _ground_hit(p)
	if hit.is_empty():
		return "ob"
	return str(hit.collider.get_meta("zone", "fairway"))


func keep_clear(p: Vector3) -> bool:
	return TRACK.has_point(Vector2(p.x, p.z))


func in_water(p: Vector3) -> bool:
	return POOL.has_point(Vector2(p.x, p.z)) and p.y < WATER_Y + Tuning.BALL_RADIUS


func is_lost(p: Vector3) -> bool:
	return p.y < fall_y or zone_at(p) == "ob"


## In the bowl, low and slow enough.
func is_holed(p: Vector3, v: Vector3) -> bool:
	var flat := Vector2(p.x - cup.x, p.z - cup.z).length()
	return flat <= TOILET_RADIUS - 0.4 and p.y < cup.y + TOILET_RIM and v.length() <= 8.0


func mower_x(host_time: float) -> float:
	return sin(host_time * TAU / MOWER_PERIOD) * MOWER_RANGE


## The mower runs over a ball sitting in its way.
func kick_at_rest(p: Vector3, host_time: float) -> Vector3:
	var mx := mower_x(host_time)
	if absf(p.z - MOWER_Z) < 1.6 and absf(p.x - mx) < 1.4:
		var away := signf(p.x - mx) if p.x != mx else 1.0
		return Vector3(away * 9.0, 7.0, 6.0)
	return Vector3.ZERO


func push(p: Vector3) -> Vector3:
	if BLOWER.has_point(Vector2(p.x, p.z)) and p.y < 4.0:
		return Vector3(-BLOWER_PUSH, 0, 0)
	return Vector3.ZERO


func update_props(host_time: float) -> void:
	$Mower.transform = Transform3D(Basis(Vector3.UP, PI / 2.0 if cos(host_time * TAU / MOWER_PERIOD) > 0.0 else -PI / 2.0),
		Vector3(mower_x(host_time), 0.0, MOWER_Z))


## The cones and boxes are only simulated on the host; everyone else follows.
func set_junk_simulated(on: bool) -> void:
	for j in _junk:
		j.freeze = not on


func junk_state() -> Array:
	var out := []
	for j in _junk:
		out.append(j.global_transform)
	return out


func apply_junk(state: Array) -> void:
	for i in mini(state.size(), _junk.size()):
		_junk[i].global_transform = _junk[i].global_transform.interpolate_with(state[i], 0.5)
