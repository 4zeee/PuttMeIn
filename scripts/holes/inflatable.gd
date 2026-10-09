extends Node3D
## A cheap blow-up on a fan: leans in, bobs up and down, and flaps one arm.

@export var lean_deg := 18.0
@export var bob := 0.35
@export var period := 2.0

var _t := 0.0
var _rest := Vector3.ZERO
var _floor := 0.0


func _ready() -> void:
	# an inflatable has a valve, not hair
	var tuft := get_node_or_null("Body/Wobble/Body/Tuft") as Node3D
	if tuft != null:
		tuft.visible = false
	_rest = rotation
	_floor = position.y
	_t = randf() * period


func _process(delta: float) -> void:
	_t += delta
	var w := sin(_t * TAU / period)
	rotation = _rest + Vector3(deg_to_rad(-lean_deg - w * 5.0), 0.0, deg_to_rad(w * 3.0))
	position.y = _floor + bob * (w * 0.5 + 0.5)
	var arm := get_node_or_null("Arm") as Node3D
	if arm != null:
		arm.rotation.z = sin(_t * 4.3) * 0.8 + sin(_t * 7.1) * 0.25 + 0.3
