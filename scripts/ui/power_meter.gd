class_name PowerMeter
extends Control
## The swing meter: a thin bar at the bottom of the screen that fills while
## the striker pulls back. It shows how hard the ball will actually go, so on
## a roll (where the low end of the pull is gentler) it fills slower.

var power := 0.0
var stage := 0
var last_power := -1.0
var shape := 1.0          # 0 for a roll, 1 for a full lofted hit (Rules.launch_velocity)
var show_help := true
var wheel := false        # the scroll wheel sets the power, a click swings

const HEIGHT := 6.0
const WIDTH := 0.3        # of the screen, so it fits split screen too


func _ready() -> void:
	# the width follows the screen instead
	custom_minimum_size.x = 0.0


func _process(_delta: float) -> void:
	if not visible:
		return
	var w := get_parent_area_size().x * WIDTH
	offset_left = -w * 0.5
	offset_right = w * 0.5
	queue_redraw()


func effective(p: float) -> float:
	return Rules.shot_power(p, shape)


func _draw() -> void:
	var w := size.x
	var bar := Rect2(0, 40, w, HEIGHT)
	draw_rect(bar.grow(2), Color(0, 0, 0, 0.35))
	draw_rect(bar, Color(1, 1, 1, 0.18))
	var fill := bar
	var e := effective(power)
	fill.size.x = w * e
	draw_rect(fill, Color(1.0, 0.6, 0.15) if power >= Tuning.POWER_HOT else Color.WHITE)
	# where your last shot was
	if last_power >= 0.0:
		var lx := w * effective(last_power)
		draw_line(Vector2(lx, bar.position.y - 5), Vector2(lx, bar.end.y + 5), Color(1, 1, 1, 0.9), 2.0)
	if not show_help:
		return
	var font := get_theme_default_font()
	var label := "HOLD AND PULL BACK"
	if wheel and stage == 0:
		label = "CLICK TO SWING" if power >= Tuning.WHIFF_POWER else "SCROLL FOR POWER, OR HOLD AND PULL BACK"
	elif stage == 1:
		label = "let go to swing" if power >= Tuning.WHIFF_POWER else "PULL BACK FOR POWER"
	draw_string_outline(font, Vector2(0, 28), label, HORIZONTAL_ALIGNMENT_CENTER, w, 18, 6, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(0, 28), label, HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color.WHITE)
