class_name PowerMeter
extends Control
## The swing meter: fills while the striker holds the button.

var power := 0.0
var stage := 0
var last_power := -1.0


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var bar := Rect2(0, 24, w, 26)
	draw_rect(bar.grow(3), Color(0, 0, 0, 0.55))
	draw_rect(bar, Color(0.12, 0.12, 0.14, 0.85))
	# green -> yellow -> red
	var fill := bar
	fill.size.x = w * clampf(power, 0.0, 1.0)
	var c := Color(0.35, 0.85, 0.35).lerp(Color(1.0, 0.85, 0.2), clampf(power * 2.0, 0.0, 1.0))
	if power > 0.5:
		c = c.lerp(Color(1.0, 0.3, 0.2), (power - 0.5) * 2.0)
	draw_rect(fill, c)
	for k in [0.25, 0.5, 0.75]:
		var x: float = w * k
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(1, 1, 1, 0.35), 2.0)
	# where your last shot was
	if last_power >= 0.0:
		var lx := w * clampf(last_power, 0.0, 1.0)
		draw_line(Vector2(lx, bar.position.y - 6), Vector2(lx, bar.end.y + 6), Color(1, 1, 1, 0.8), 3.0)
	var font := get_theme_default_font()
	var label := "HOLD AND PULL BACK"
	if stage == 1:
		label = ("POWER  %d%%   let go to swing" % roundi(power * 100.0)) if power >= Tuning.WHIFF_POWER else "PULL BACK FOR POWER"
	draw_string_outline(font, Vector2(0, 18), label, HORIZONTAL_ALIGNMENT_CENTER, w, 20, 6, Color.BLACK)
	draw_string(font, Vector2(0, 18), label, HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color.WHITE)
