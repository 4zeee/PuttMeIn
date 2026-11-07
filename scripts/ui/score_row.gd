class_name ScoreRow
extends PanelContainer
## One player's points in the corner. The leader's row goes gold, and the
## number counts up (or down, after the shop) when it changes.

const LEAD := Color(1.0, 0.78, 0.1, 0.95)
const INK := Color(0.078, 0.102, 0.141)

var points := -1

@onready var _stripe: ColorRect = $HBox/Stripe
@onready var _name: Label = $HBox/Name
@onready var _points: Label = $HBox/Points
@onready var _lead_style: StyleBoxFlat = get_theme_stylebox("panel", "HudPill").duplicate()


func _ready() -> void:
	_lead_style.bg_color = LEAD
	_lead_style.border_color = Color(0.72, 0.53, 0.02)


func show_player(player_name: String, color: Color, pts: int, leader: bool) -> void:
	_stripe.color = color
	_name.text = player_name
	if leader:
		add_theme_stylebox_override("panel", _lead_style)
		_name.add_theme_color_override("font_color", INK)
		_points.add_theme_color_override("font_color", INK)
		_name.add_theme_constant_override("outline_size", 0)
		_points.add_theme_constant_override("outline_size", 0)
	else:
		remove_theme_stylebox_override("panel")
		for l in [_name, _points]:
			l.remove_theme_color_override("font_color")
			l.remove_theme_constant_override("outline_size")
	if pts == points:
		return
	var from := points
	points = pts
	if from < 0:
		_points.text = str(pts)
		return
	var t := create_tween()
	t.tween_method(func(v: float): _points.text = str(roundi(v)), float(from), float(pts), 0.4)
	_points.pivot_offset = _points.size * 0.5
	var pop := create_tween()
	pop.tween_property(_points, "scale", Vector2.ONE * 1.3, 0.08)
	pop.tween_property(_points, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
