class_name AbilityCard
extends PanelContainer
## A bought ability (or the ball's jumps) by the role tag: a round token with
## the key that fires it, the name next to it, and for jumps a dot for each
## one left.

const INK := Color(0.165, 0.137, 0.125)
const EMPTY := Color(0.353, 0.392, 0.459)

@onready var _key: Label = $HBox/Key
@onready var _title: Label = $HBox/Name
@onready var _pips: HBoxContainer = $HBox/Pips
@onready var _token: StyleBoxFlat = _key.get_theme_stylebox("normal", "Token").duplicate()


func _ready() -> void:
	_key.add_theme_stylebox_override("normal", _token)


## Just words, no token (the "right click to pick" in front of the cue ones).
func show_note(text: String) -> void:
	show_card("", text, Color.WHITE)


## key "" hides the token. picked lifts it (the cue that's about to go off).
## pips < 0 shows none.
func show_card(key: String, title: String, color: Color, picked := false, used := false, pips := -1, pips_max := 0) -> void:
	_key.visible = key != ""
	_key.text = key
	_title.text = title
	_token.bg_color = color if not used else EMPTY
	_key.position.y = -6.0 if picked else 0.0
	_title.add_theme_color_override("font_color", Color(1, 0.95, 0.6) if picked else Color.WHITE)
	modulate.a = 0.5 if used else 1.0
	_pips.visible = pips >= 0
	while _pips.get_child_count() < pips_max:
		var p := Panel.new()
		p.theme_type_variation = &"Pip"
		p.custom_minimum_size = Vector2(14, 14)
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pips.add_child(p)
	for i in _pips.get_child_count():
		var p: Control = _pips.get_child(i)
		p.visible = i < pips_max
		p.modulate = color if i < pips else EMPTY
