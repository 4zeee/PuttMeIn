class_name PowerMeter
extends Control
## The swing meter: a fat upright bar on the right edge that fills from the
## bottom while the striker pulls back. It shows how hard the ball will
## actually go, so on a roll (where the low end of the pull is gentler) it
## fills slower.

var power := 0.0
var stage := 0
var last_power := -1.0
var shape := 1.0          # 0 for a roll, 1 for a full lofted hit (Rules.launch_velocity)
var show_help := true
var wheel := false        # the scroll wheel sets the power, a click swings

const BAR_W := 34.0
const TOP := 44.0         # room for the label above the bar
const INK := Color(0.078, 0.102, 0.141)
const GO := Color(0.24, 0.75, 0.35)
const WARM := Color(1.0, 0.78, 0.1)
const HOT := Color(1.0, 0.42, 0.16)
const CREAM := Color(0.957, 0.945, 0.91)

var _font: Font = preload("res://assets/fonts/lilita-one/LilitaOne-Regular.ttf")


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func effective(p: float) -> float:
	return Rules.shot_power(p, shape)


func _draw() -> void:
	var bar := Rect2(size.x - BAR_W, TOP, BAR_W, size.y - TOP)
	var track := _box(Color(INK, 0.55), 0, 10)
	track.border_color = Color(CREAM, 0.6)
	track.set_border_width_all(2)
	draw_style_box(track, bar.grow(4))
	for q in [0.25, 0.5, 0.75]:
		draw_rect(Rect2(bar.position.x + 6, bar.end.y - bar.size.y * q - 1.5, BAR_W - 12, 3), Color(CREAM, 0.5))
	var e := effective(power)
	if e > 0.01:
		var fill := Rect2(bar.position.x, bar.end.y - bar.size.y * e, bar.size.x, bar.size.y * e)
		var c := GO
		if power >= Tuning.POWER_HOT:
			c = HOT
		elif e > 0.6:
			c = WARM
		draw_style_box(_box(c, 0, 8), fill)
	# where your last shot was
	if last_power >= 0.0:
		var ly := bar.end.y - bar.size.y * effective(last_power)
		var notch := Rect2(bar.position.x - 8, ly - 3, BAR_W + 16, 6)
		draw_rect(notch.grow(2), INK)
		draw_rect(notch, CREAM)
	var label := ""
	if wheel and stage == 0:
		label = "CLICK!" if power >= Tuning.WHIFF_POWER else ("SCROLL / HOLD" if show_help else "")
	elif stage == 1:
		label = "LET GO!" if power >= Tuning.WHIFF_POWER else "PULL BACK"
	elif show_help:
		label = "HOLD + PULL"
	if label == "":
		return
	draw_string_outline(_font, Vector2(0, 30), label, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6, 26, 10, INK)
	draw_string(_font, Vector2(0, 30), label, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6, 26, Color.WHITE)


func _box(c: Color, border: int, radius: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(radius)
	if border > 0:
		b.border_color = INK
		b.set_border_width_all(border)
	return b
