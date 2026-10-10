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
## Strips of old carpet laid on a lane (x/z). They play as rough.
@export var roughs: Array[Rect2] = []

const CLEAR_CELL := 1.0
var _clear := PackedByteArray()
var _clear_origin := Vector2.ZERO
var _clear_w := 0
var _clear_h := 0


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
	var zone := str(hit.collider.get_meta("zone", "fairway"))
	if zone == "fairway":
		for r in roughs:
			if r.has_point(Vector2(p.x, p.z)):
				return "rough"
	return zone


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
## the paths. They ask this for tens of thousands of points, so the lanes are
## stamped onto a grid once and each point is one lookup.
func keep_clear(p: Vector3) -> bool:
	if _clear.is_empty():
		_build_clear()
	var cx := int(floor((p.x - _clear_origin.x) / CLEAR_CELL))
	var cz := int(floor((p.z - _clear_origin.y) / CLEAR_CELL))
	if cx >= 0 and cz >= 0 and cx < _clear_w and cz < _clear_h and _clear[cz * _clear_w + cx] == 1:
		return true
	for r in clear_areas:
		if r.has_point(Vector2(p.x, p.z)):
			return true
	if Vector2(p.x - green.x, p.z - green.y).length() < green.z + 3.0:
		return true
	return tee_box.grow(8.0).has_point(Vector2(p.x, p.z))


func _build_clear() -> void:
	var area := bounds.grow(60.0)
	_clear_origin = area.position
	_clear_w = int(ceil(area.size.x / CLEAR_CELL))
	_clear_h = int(ceil(area.size.y / CLEAR_CELL))
	_clear.resize(_clear_w * _clear_h)
	_clear.fill(0)
	var reach := int(ceil(lane_clear / CLEAR_CELL))
	for node in find_children("*", "Path3D", true, false):
		var path := node as Path3D
		var pts := path.curve.get_baked_points()
		for i in range(0, pts.size(), 2):
			var q := path.transform * pts[i]
			var cx := int(floor((q.x - _clear_origin.x) / CLEAR_CELL))
			var cz := int(floor((q.z - _clear_origin.y) / CLEAR_CELL))
			for dz in range(-reach, reach + 1):
				for dx in range(-reach, reach + 1):
					if dx * dx + dz * dz > reach * reach:
						continue
					var x := cx + dx
					var z := cz + dz
					if x >= 0 and z >= 0 and x < _clear_w and z < _clear_h:
						_clear[z * _clear_w + x] = 1
