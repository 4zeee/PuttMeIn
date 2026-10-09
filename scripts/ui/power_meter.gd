class_name PowerMeter
extends Control
## The swing meter. The needle runs right to set the power, then comes back
## and has to be stopped in the green sweet spot at the left.

var power := 0.0
var needle := 0.0
var stage := 0
var last_power := -1.0


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var bar := Rect2(0, 24, w, 26)
	# the bar starts a little in from the left so there's room past the sweet spot
	var zero := w * 0.08
	var span := w - zero
	var x_of := func(v: float) -> float: return zero + span * v
	draw_rect(bar.grow(3), Color(0, 0, 0, 0.55))
	draw_rect(bar, Color(0.12, 0.12, 0.14, 0.85))
	# power fill: green -> yellow -> red
	var fill := Rect2(Vector2(zero, bar.position.y), Vector2(span * clampf(power, 0.0, 1.0), bar.size.y))
	var c := Color(0.35, 0.85, 0.35).lerp(Color(1.0, 0.85, 0.2), clampf(power * 2.0, 0.0, 1.0))
	if power > 0.5:
		c = c.lerp(Color(1.0, 0.3, 0.2), (power - 0.5) * 2.0)
	draw_rect(fill, Color(c, 0.85))
	for k in [0.25, 0.5, 0.75]:
		draw_line(Vector2(x_of.call(k), bar.position.y), Vector2(x_of.call(k), bar.end.y), Color(1, 1, 1, 0.35), 2.0)
	# sweet spot
	var good := Rect2(Vector2(x_of.call(-Tuning.SWEET_GOOD), bar.position.y), Vector2(span * Tuning.SWEET_GOOD * 2.0, bar.size.y))
	var perfect := Rect2(Vector2(x_of.call(-Tuning.SWEET_PERFECT), bar.position.y), Vector2(span * Tuning.SWEET_PERFECT * 2.0, bar.size.y))
	draw_rect(good, Color(0.3, 0.9, 0.4, 0.45))
	draw_rect(perfect, Color(0.6, 1.0, 0.6, 0.9))
	if last_power >= 0.0 and stage == 0:
		var lx: float = x_of.call(clampf(last_power, 0.0, 1.0))
		draw_line(Vector2(lx, bar.position.y - 6), Vector2(lx, bar.end.y + 6), Color(1, 1, 1, 0.6), 2.0)
	if stage == 2:
		# locked power, and the needle on its way back
		var px: float = x_of.call(power)
		draw_line(Vector2(px, bar.position.y - 6), Vector2(px, bar.end.y + 6), Color.WHITE, 3.0)
		var nx: float = x_of.call(needle)
		draw_rect(Rect2(nx - 3, bar.position.y - 8, 6, bar.size.y + 16), Color(1, 1, 1))
	elif stage == 1:
		var nx: float = x_of.call(power)
		draw_rect(Rect2(nx - 3, bar.position.y - 8, 6, bar.size.y + 16), Color(1, 1, 1))
	var font := get_theme_default_font()
	var label := "PRESS TO SWING"
	if stage == 1:
		label = "POWER  %d%%   press to set it" % roundi(power * 100.0)
	elif stage == 2:
		label = "NOW in the green!"
	draw_string_outline(font, Vector2(0, 18), label, HORIZONTAL_ALIGNMENT_CENTER, w, 20, 6, Color.BLACK)
	draw_string(font, Vector2(0, 18), label, HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color.WHITE)
