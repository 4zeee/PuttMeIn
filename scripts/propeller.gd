extends Node3D

@export var speed := 12.0


func _process(delta: float) -> void:
	rotation.y += delta * speed
