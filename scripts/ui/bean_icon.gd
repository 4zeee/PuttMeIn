class_name BeanIcon
extends Control
## A little bean in a player's colour with googly eyes, for the scorecard.

const INK := Color(0.165, 0.137, 0.125)

var color := Color.WHITE


func set_color(c: Color) -> void:
	if c == color:
		return
	color = c
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	# the body: a round top on a slightly wider bottom
	var body := PackedVector2Array()
	for i in 33:
		var a := TAU * i / 32.0
		var x := cos(a) * w * (0.44 if sin(a) < 0.0 else 0.48)
		var y := sin(a) * h * 0.46
		body.append(Vector2(w * 0.5 + x, h * 0.5 + y))
	draw_colored_polygon(body, color)
	draw_polyline(body, color.darkened(0.55), 2.0, true)
	# googly eyes, looking a bit to the side
	for side in [-1.0, 1.0]:
		var c := Vector2(w * 0.5 + side * w * 0.18, h * 0.36)
		draw_circle(c, w * 0.16, Color.WHITE)
		draw_arc(c, w * 0.16, 0.0, TAU, 16, INK, 1.2, true)
		draw_circle(c + Vector2(w * 0.05, w * 0.03), w * 0.075, INK)
