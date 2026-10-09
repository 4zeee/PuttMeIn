extends Hole
## The Backyard: a mini golf hole somebody's dad built round the garden. One
## lane on a bank of earth that bends left, climbs, turns back on itself and
## drops off a ledge onto a round green.
##
## The lane is extruded along the Route path, so the ground isn't flat and the
## rules ask the physics where it is. Every floor piece says which zone it is
## with a "zone" meta. The lawn is "ob".

const LAWN_Y := -0.8
const LANE_CLEAR := 6.0       # keep the scenery this far from the lane
const BUILDINGS: Array[Rect2] = [Rect2(-32, 20, 54, 16), Rect2(5, -27, 16, 18)]   # house, shed


func _ground_hit(p: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 40.0, p.z), Vector3(p.x, -40.0, p.z), 1)
	return get_world_3d().direct_space_state.intersect_ray(q)


func ground_y(p: Vector3) -> float:
	var hit := _ground_hit(p)
	return hit.position.y if not hit.is_empty() else LAWN_Y


func zone_at(p: Vector3) -> String:
	var hit := _ground_hit(p)
	if hit.is_empty():
		return "ob"
	return str(hit.collider.get_meta("zone", "fairway"))


func in_water(_p: Vector3) -> bool:
	return false


func is_lost(p: Vector3) -> bool:
	return p.y < fall_y or zone_at(p) == "ob"


## The scatter runs before the lane has any collision, so go by the path.
func keep_clear(p: Vector3) -> bool:
	var near: Vector3 = $Route.curve.get_closest_point(Vector3(p.x, 1.0, p.z))
	if Vector2(p.x - near.x, p.z - near.z).length() < LANE_CLEAR:
		return true
	for r in BUILDINGS:
		if r.has_point(Vector2(p.x, p.z)):
			return true
	if Vector2(p.x - green.x, p.z - green.y).length() < green.z + 3.0:
		return true
	return tee_box.grow(8.0).has_point(Vector2(p.x, p.z))
