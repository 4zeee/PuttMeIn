class_name LaneHole
extends Hole
## A mini golf hole built from lanes extruded along paths. The ground isn't
## flat, so the rules ask the physics where it is. Every floor piece says which
## zone it is with a "zone" meta; anything without one plays as fairway.

@export var lawn_y := -0.8                 # ground height where nothing's built
@export var lane_clear := 6.0              # scenery keeps this far from any lane
@export var clear_areas: Array[Rect2] = [] # and off these (buildings, rooms)
## Paddling pools and the like: x, z, radius, water height.
@export var pools: Array[Vector4] = []
## Trampolines: x, z, radius, height of the mat. They send the ball back up.
@export var trampolines: Array[Vector4] = []
@export var trampoline_kick := 15.0


func _ground_hit(p: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 60.0, p.z), Vector3(p.x, -40.0, p.z), 1)
	return get_world_3d().direct_space_state.intersect_ray(q)


func ground_y(p: Vector3) -> float:
	var hit := _ground_hit(p)
	return hit.position.y if not hit.is_empty() else lawn_y


func zone_at(p: Vector3) -> String:
	var hit := _ground_hit(p)
	if hit.is_empty():
		return "ob"
	return str(hit.collider.get_meta("zone", "fairway"))


func in_water(p: Vector3) -> bool:
	for w in pools:
		if Vector2(p.x - w.x, p.z - w.y).length() < w.z and p.y < w.w + Tuning.BALL_RADIUS:
			return true
	return false


## Out once it's down on out-of-bounds ground, not while flying over it. Over
## a pool it's the water that gets it, not the lawn.
func is_lost(p: Vector3) -> bool:
	if p.y < fall_y:
		return true
	for w in pools:
		if Vector2(p.x - w.x, p.z - w.y).length() < w.z:
			return false
	return zone_at(p) == "ob" and p.y < ground_y(p) + Tuning.BALL_RADIUS + 0.6


func bounce(p: Vector3, v: Vector3) -> Vector3:
	for t in trampolines:
		if v.y < -1.0 and Vector2(p.x - t.x, p.z - t.y).length() < t.z and p.y < t.w + Tuning.BALL_RADIUS + 0.4:
			return Vector3(v.x * 0.8, maxf(-v.y * 1.1, trampoline_kick), v.z * 0.8)
	return v


## The scatter and the grass run before the lanes have collision, so go by
## the paths.
func keep_clear(p: Vector3) -> bool:
	for path in find_children("*", "Path3D", true, false):
		var c: Curve3D = (path as Path3D).curve
		var near := (path as Path3D).global_transform * c.get_closest_point((path as Path3D).global_transform.affine_inverse() * Vector3(p.x, 1.0, p.z))
		if Vector2(p.x - near.x, p.z - near.z).length() < lane_clear:
			return true
	for r in clear_areas:
		if r.has_point(Vector2(p.x, p.z)):
			return true
	if Vector2(p.x - green.x, p.z - green.y).length() < green.z + 3.0:
		return true
	return tee_box.grow(8.0).has_point(Vector2(p.x, p.z))
