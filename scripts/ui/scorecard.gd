class_name Scorecard
extends PanelContainer
## The scorecard along the top: a row per player with their face, the points
## from each round (1-1 is hole 1 first go, 1-2 hole 1 second go...) and their
## total. The round being played is picked out.

const PAPER := Color(0.957, 0.925, 0.84)
const PENCIL := Color(0.165, 0.137, 0.125)
const FAINT := Color(0.165, 0.137, 0.125, 0.45)
const NOW := Color(1.0, 0.84, 0.04, 0.35)
const LEAD := Color(0.78, 0.5, 0.0)
const CELL := 40

var _grid: GridContainer
var _cols := 0
var _rows := 0
var _totals: Array[Label] = []
var _now_marks: Array[ColorRect] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.border_color = PENCIL
	paper.set_border_width_all(3)
	paper.set_corner_radius_all(10)
	paper.content_margin_left = 12
	paper.content_margin_right = 12
	paper.content_margin_top = 6
	paper.content_margin_bottom = 8
	paper.shadow_color = Color(0, 0, 0, 0.3)
	paper.shadow_size = 1
	paper.shadow_offset = Vector2(4, 5)
	add_theme_stylebox_override("panel", paper)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 0)
	_grid.add_theme_constant_override("v_separation", 2)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grid)


## rows: [{name, color, rounds: [int per round, -1 if not played yet], total, leader}]
## labels: a column heading per round. current: the round being played, -1 for none.
func show_rows(rows: Array, labels: PackedStringArray, current: int) -> void:
	if labels.size() != _cols or rows.size() != _rows:
		_build(rows.size(), labels)
	for k in rows.size():
		var r: Dictionary = rows[k]
		var base := (k + 1) * (_cols + 2)
		var who: HBoxContainer = _grid.get_child(base)
		(who.get_child(0) as BeanIcon).set_color(r["color"])
		var name_label: Label = who.get_child(1)
		name_label.text = r["name"]
		var rounds: Array = r["rounds"]
		for h in _cols:
			var cell: Label = _grid.get_child(base + 1 + h).get_child(1)
			var v: int = int(rounds[h]) if h < rounds.size() else -1
			cell.text = "-" if v < 0 else str(v)
			cell.add_theme_color_override("font_color", FAINT if v < 0 else PENCIL)
		var total := _totals[k]
		total.text = str(r["total"])
		total.add_theme_color_override("font_color", LEAD if r["leader"] else PENCIL)
	for h in _now_marks.size():
		_now_marks[h].visible = h % _cols == current


## Where a player's total sits on screen, for points flying in.
func total_spot(row: int) -> Vector2:
	if row < 0 or row >= _totals.size():
		return global_position + size * 0.5
	var t := _totals[row]
	return t.global_position + t.size * 0.5


## Gives a player's total a bounce.
func pop_total(row: int) -> void:
	if row < 0 or row >= _totals.size():
		return
	var t := _totals[row]
	t.pivot_offset = t.size * 0.5
	var tw := create_tween()
	tw.tween_property(t, "scale", Vector2.ONE * 1.35, 0.08)
	tw.tween_property(t, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build(rows: int, labels: PackedStringArray) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_totals.clear()
	_now_marks.clear()
	_cols = labels.size()
	_rows = rows
	_grid.columns = _cols + 2
	# header: blank, 1-1 1-2 2-1..., total
	_grid.add_child(_label("", 17))
	for h in _cols:
		_grid.add_child(_cell(labels[h], 17, FAINT))
	_grid.add_child(_label("total", 17, FAINT, CELL + 16))
	for k in rows:
		var who := HBoxContainer.new()
		who.add_theme_constant_override("separation", 6)
		who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := BeanIcon.new()
		icon.custom_minimum_size = Vector2(28, 32)
		who.add_child(icon)
		who.add_child(_label("", 20, PENCIL, 0, HORIZONTAL_ALIGNMENT_LEFT))
		who.custom_minimum_size.x = 106
		_grid.add_child(who)
		for h in _cols:
			_grid.add_child(_cell("-", 22, FAINT))
		var total := _label("0", 26, PENCIL, CELL + 16)
		total.theme_type_variation = &"DisplayLabel"
		total.add_theme_constant_override("outline_size", 0)
		_grid.add_child(total)
		_totals.append(total)


## A hole's column cell, with the yellow wash behind it on the hole being played.
func _cell(text: String, font: int, color: Color) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(CELL, 32)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mark := ColorRect.new()
	mark.color = NOW
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.offset_left = 3
	mark.offset_right = -3
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.visible = false
	holder.add_child(mark)
	_now_marks.append(mark)
	var l := _label(text, font, color, CELL)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(l)
	return holder


func _label(text: String, font: int, color := PENCIL, width := 0, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(width, 30)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
