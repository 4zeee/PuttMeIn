class_name ShopItem
extends HBoxContainer

signal buy_pressed

@onready var _label: Label = $Label
@onready var _button: Button = $BuyButton


func show_item(item: Dictionary, owned: bool, points: int) -> void:
	_label.text = "%s  --  %s" % [item["name"], item["blurb"]]
	var price: int = item["price"]
	if owned:
		_button.text = "Owned"
		_button.disabled = true
	elif points < price:
		_button.text = "%d (can't afford)" % price
		_button.disabled = true
	else:
		_button.text = "Buy  %d" % price


func _on_buy_button_pressed() -> void:
	buy_pressed.emit()
