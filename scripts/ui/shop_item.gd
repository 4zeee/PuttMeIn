class_name ShopItem
extends HBoxContainer

signal buy_pressed

const BALL_COLOR := Color(1.0, 0.31, 0.64)
const CUE_COLOR := Color(1.0, 0.78, 0.1)
const STAMP := Color(0.784, 0.208, 0.18)

@onready var _tag: Label = $Tag
@onready var _name: Label = $Text/Name
@onready var _label: Label = $Text/Label
@onready var _button: Button = $BuyButton

var _color := CUE_COLOR


## The price tag is in the colour of the role it's for.
func set_side(ball: bool) -> void:
	_color = BALL_COLOR if ball else CUE_COLOR
	_tag.text = "BALL" if ball else "CUE"
	for state in ["normal", "hover", "pressed"]:
		var sb := _button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		sb.bg_color = _color if state == "normal" else (_color.lightened(0.2) if state == "hover" else _color.darkened(0.1))
		_button.add_theme_stylebox_override(state, sb)


## key is the number key that sets it off, if it has one.
func show_item(item: Dictionary, owned: bool, points: int, key: String = "") -> void:
	var name_text: String = item["name"]
	if key != "":
		name_text = "%s  (%s)" % [name_text, key]
	_name.text = name_text
	_label.text = item["blurb"]
	var price: int = item["price"]
	if owned:
		_stamp("got it")
	elif points < price:
		_button.text = str(price)
		_button.disabled = true
	else:
		_button.text = str(price)


## You've bought all you can this visit.
func sold_out() -> void:
	if not _button.disabled:
		_stamp("no more")


## A rubber stamp instead of a price.
func _stamp(word: String) -> void:
	_button.text = word
	_button.disabled = true
	_button.rotation_degrees = -8.0
	_button.pivot_offset = _button.size * 0.5
	_button.add_theme_color_override("font_disabled_color", Color(STAMP, 0.85))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(STAMP, 0.85)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(2)
	_button.add_theme_stylebox_override("disabled", sb)


## Something that isn't in the game yet.
func show_coming(item_name: String) -> void:
	_name.text = item_name
	_label.text = "not in yet"
	_button.text = "soon"
	_button.disabled = true


func _on_buy_button_pressed() -> void:
	buy_pressed.emit()
