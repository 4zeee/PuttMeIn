extends Node3D
## The ball's ping: a beam everyone can see, with how far it is from the ball.

var _time_left := 0.0

@onready var _label: Label3D = $Label3D


func show_at(pos: Vector3, distance: float, seconds: float) -> void:
	global_position = pos
	_label.text = "HERE!\n%d m" % roundi(distance)
	_time_left = seconds
	visible = true


func _process(delta: float) -> void:
	if not visible:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		visible = false
	# a quick pulse so it catches the eye
	$Beam.scale.x = 1.0 + 0.3 * sin(_time_left * 10.0)
	$Beam.scale.z = $Beam.scale.x
