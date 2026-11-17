class_name ShopItem
extends PanelContainer

signal buy_pressed

const BALL_COLOR := Color(1.0, 0.31, 0.64)
const CUE_COLOR := Color(1.0, 0.78, 0.1)
const STAMP := Color(0.784, 0.208, 0.18)

@onready var _tag: Label = $Row/Text/Top/Tag
@onready var _icon: TextureRect = $Row/Icon
@onready var _sticker_spot: Control = $Row/Text/Top/StickerSpot
@onready var _sticker: Label = $Row/Text/Top/StickerSpot/Sticker
@onready var _name: Label = $Row/Text/Top/Name
@onready var _label: Label = $Row/Text/Label
@onready var _button: Button = $Row/PriceSpot/BuyButton

var _color := CUE_COLOR


## The price tag is in the colour of the role it's for.
func set_side(ball: bool) -> void:
	_color = BALL_COLOR if ball else CUE_COLOR
	for state in ["normal", "hover", "pressed"]:
		var sb := _button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		sb.bg_color = _color if state == "normal" else (_color.lightened(0.2) if state == "hover" else _color.darkened(0.1))
		_button.add_theme_stylebox_override(state, sb)


## key is the number key that sets it off, if it has one.
func show_item(item: Dictionary, owned: bool, points: int, key: String = "") -> void:
	_name.text = item["name"]
	_tag.text = key
	_tag.visible = key != ""
	_icon.texture = load(item["icon"]) if item.has("icon") else null
	# the sticker sits in a plain spot so the row's container doesn't straighten it
	_sticker.text = item.get("sticker", "")
	_sticker_spot.visible = _sticker.text != ""
	_sticker.size = _sticker.get_combined_minimum_size()
	_sticker.pivot_offset = _sticker.size * 0.5
	_sticker_spot.custom_minimum_size = _sticker.size
	_label.text = item["blurb"]
	var price: int = item["price"]
	_button.text = "%d pts" % price
	if owned:
		_stamp("OWNED")
	elif points < price:
		_button.disabled = true


## You've bought all you can this visit.
func sold_out() -> void:
	if not _button.disabled:
		_stamp("LIMIT %d" % Tuning.SHOP_BUYS)


## A rubber stamp instead of a price.
func _stamp(word: String) -> void:
	_button.text = word
	_button.disabled = true
	_button.rotation_degrees = -8.0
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
	_label.text = "not stocked"
	_button.text = "soon"
	_button.disabled = true


func _on_buy_button_pressed() -> void:
	buy_pressed.emit()
