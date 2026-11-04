class_name ShopItem
extends HBoxContainer

signal buy_pressed

const BALL_COLOR := Color(1.0, 0.31, 0.64)
const CUE_COLOR := Color(1.0, 0.78, 0.1)

@onready var _stripe: ColorRect = $Stripe
@onready var _tag: Label = $Tag
@onready var _label: Label = $Label
@onready var _button: Button = $BuyButton


func set_side(ball: bool) -> void:
	var c := BALL_COLOR if ball else CUE_COLOR
	_stripe.color = c
	_tag.text = "BALL" if ball else "CUE"
	_tag.add_theme_color_override("font_color", c)


## key is the number key that sets it off, if it has one.
func show_item(item: Dictionary, owned: bool, points: int, key: String = "") -> void:
	var name_text: String = item["name"]
	if key != "":
		name_text = "[%s] %s" % [key, name_text]
	_label.text = "%s  --  %s" % [name_text, item["blurb"]]
	var price: int = item["price"]
	if owned:
		_button.text = "OWNED"
		_button.disabled = true
		_button.add_theme_color_override("font_disabled_color", _stripe.color)
		var tint := StyleBoxFlat.new()
		tint.bg_color = Color(_stripe.color, 0.25)
		tint.set_corner_radius_all(4)
		_button.add_theme_stylebox_override("disabled", tint)
	elif points < price:
		_button.text = "%d (need %d)" % [price, price - points]
		_button.disabled = true
	else:
		_button.text = "Buy  %d" % price


## You've bought all you can this visit.
func sold_out() -> void:
	if not _button.disabled:
		_button.text = "That's your lot"
		_button.disabled = true


## Something that isn't in the game yet.
func show_coming(item_name: String) -> void:
	_label.text = "%s  --  work in progress" % item_name
	_button.text = "Coming soon"
	_button.disabled = true


func _on_buy_button_pressed() -> void:
	buy_pressed.emit()
