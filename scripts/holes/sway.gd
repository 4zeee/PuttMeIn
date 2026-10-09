extends Node3D
## Swings back and forth on its own: pants on a mop, washing on a line.

@export var swing_deg := 10.0
@export var period := 2.4
@export var axis := Vector3.FORWARD

var _rest := Basis.IDENTITY
var _t := 0.0


func _ready() -> void:
	_rest = basis
	_t = randf() * period


func _process(delta: float) -> void:
	_t += delta
	basis = _rest * Basis(axis.normalized(), deg_to_rad(swing_deg) * sin(_t * TAU / period))
