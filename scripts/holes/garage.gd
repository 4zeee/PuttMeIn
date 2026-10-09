extends LaneHole
## The Garage: it rained, so dad moved the course inside. Over mum's car, along
## an ironing board, into a paint tin. A robot hoover does laps of the first
## straight and doesn't care who's putting.

@export var roomba_z := -10.0
@export var roomba_range := 2.1
@export var roomba_period := 6.0


func roomba_x(host_time: float) -> float:
	return sin(host_time * TAU / roomba_period) * roomba_range


func update_props(host_time: float) -> void:
	var r := get_node_or_null("Roomba") as Node3D
	if r == null:
		return
	var heading := 1.0 if cos(host_time * TAU / roomba_period) > 0.0 else -1.0
	r.transform = Transform3D(Basis(Vector3.UP, PI / 2.0 * heading), Vector3(roomba_x(host_time), r.position.y, roomba_z))


## Bumps a ball that's sitting in its way.
func kick_at_rest(p: Vector3, host_time: float) -> Vector3:
	var x := roomba_x(host_time)
	if absf(p.z - roomba_z) < 1.4 and absf(p.x - x) < 1.4:
		var away := signf(p.x - x) if p.x != x else 1.0
		return Vector3(away * 4.0, 1.5, 1.0)
	return Vector3.ZERO
