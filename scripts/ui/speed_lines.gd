class_name SpeedLines
extends Control
## Streaks rushing in from the edges of the screen when the ball's really
## going. Cheaper than motion blur, and it reads the same.

const COUNT := 24

var strength := 0.0

var _seeds := PackedFloat32Array()
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in COUNT:
		_seeds.append(rng.randf())


func _process(delta: float) -> void:
	_t += delta
	visible = strength > 0.01
	if visible:
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var reach := c.length()
	for i in COUNT:
		var s := _seeds[i]
		# each streak slides in from the edge and loops, at its own pace
		var a := TAU * (i + s * 0.8) / COUNT
		var dir := Vector2(cos(a), sin(a))
		var k := fmod(_t * (2.2 + s * 1.6) + s, 1.0)
		var outer := reach * (1.05 - k * 0.25)
		var inner := outer - reach * (0.12 + 0.18 * strength) * (0.6 + s * 0.4)
		var alpha := strength * 0.55 * sin(k * PI)
		draw_line(c + dir * inner, c + dir * outer, Color(1, 1, 1, alpha), 2.0 + 2.0 * s, true)
