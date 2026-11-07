@tool
extends Node3D
## The mat you tee off from: green with a white border, and whatever's
## printed on it (each hole has its own joke).

@export var text := "WELCOM":
	set(v):
		text = v
		if is_node_ready():
			$Print.text = v


func _ready() -> void:
	$Print.text = text
