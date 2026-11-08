class_name ScoreRow
extends PanelContainer
## One player's points in the corner: their name in their colour and the
## number, which counts up (or down, after the shop) when it changes. The
## leader's number goes gold.

const LEAD := Color(1.0, 0.78, 0.1)

var points := -1

@onready var _name: Label = $HBox/Name
@onready var _points: Label = $HBox/Points


func show_player(player_name: String, color: Color, pts: int, leader: bool) -> void:
	_name.text = player_name
	_name.add_theme_color_override("font_color", color.lightened(0.35))
	_points.add_theme_color_override("font_color", LEAD if leader else Color.WHITE)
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
