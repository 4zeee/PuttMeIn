extends Node3D
## Bounces up and down forever, squashing a little each time it lands.

@export var height := 0.6
@export var period := 1.2

var _rest := Vector3.ZERO
var _scale := Vector3.ONE
var _t := 0.0


func _ready() -> void:
	_rest = position
	_scale = scale


func _process(delta: float) -> void:
	_t = fmod(_t + delta, period)
	var k := _t / period
	position = _rest + Vector3.UP * height * 4.0 * k * (1.0 - k)
	var squash := 1.0 - 0.2 * maxf(0.0, 1.0 - k * 10.0) - 0.2 * maxf(0.0, k * 10.0 - 9.0)
	scale = _scale * Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))
