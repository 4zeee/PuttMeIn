extends Node3D
## Turns to watch the ball. Gnomes, the bumper face, anything with eyes.

@export var turn_speed := 3.0

var _ball: Node3D


func _process(delta: float) -> void:
	if not is_instance_valid(_ball):
		_ball = _find_ball()
		if _ball == null:
			return
	var to := _ball.global_position - global_position
	to.y = 0.0
	if to.length() < 0.2:
		return
	var want := atan2(-to.x, -to.z)
	global_rotation.y = lerp_angle(global_rotation.y, want, 1.0 - exp(-turn_speed * delta))


## Split screen has a ball per world, so find the one in ours.
func _find_ball() -> Node3D:
	for b in get_tree().get_nodes_in_group("balls"):
		if b.get_world_3d() == get_world_3d():
			return b
	return null
