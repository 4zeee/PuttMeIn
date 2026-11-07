class_name AbilityCard
extends PanelContainer
## A bought ability (or the ball's jumps) by the role tag: the key that fires
## it, its name and, for jumps, a pip for each one left.

const INK := Color(0.078, 0.102, 0.141)
const EMPTY := Color(0.227, 0.259, 0.314)

@onready var _key: Label = $HBox/Key
@onready var _title: Label = $HBox/Name
@onready var _pips: HBoxContainer = $HBox/Pips
@onready var _style: StyleBoxFlat = get_theme_stylebox("panel", "AbilityCard").duplicate()


func _ready() -> void:
	add_theme_stylebox_override("panel", _style)


## Just a key and what it does, no card round it (the "RIGHT CLICK picks"
## in front of the cue cards).
func show_key(key: String, verb: String) -> void:
	show_card(key, verb, Color.TRANSPARENT)
	_style.bg_color = Color.TRANSPARENT
	_title.add_theme_font_override("font", get_theme_default_font())
	_title.add_theme_constant_override("outline_size", 6)


## key "" hides the keycap. picked fills the card with the colour (the cue
## that's about to go off). pips < 0 shows none.
func show_card(key: String, title: String, color: Color, picked := false, used := false, pips := -1, pips_max := 0) -> void:
	_key.visible = key != ""
	_title.remove_theme_font_override("font")
	_key.text = key
	_title.text = title
	_style.border_color = color
	_style.bg_color = color if picked else Color(INK, 0.92)
	if picked:
		_title.add_theme_color_override("font_color", INK)
		_title.add_theme_constant_override("outline_size", 0)
	else:
		_title.remove_theme_color_override("font_color")
		_title.remove_theme_constant_override("outline_size")
	modulate.a = 0.35 if used else 1.0
	_pips.visible = pips >= 0
	while _pips.get_child_count() < pips_max:
		var p := Panel.new()
		p.theme_type_variation = &"Pip"
		p.custom_minimum_size = Vector2(16, 16)
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pips.add_child(p)
	for i in _pips.get_child_count():
		var p: Control = _pips.get_child(i)
		p.visible = i < pips_max
		p.modulate = color if i < pips else EMPTY
