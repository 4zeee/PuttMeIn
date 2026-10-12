extends MeshInstance3D
## The screen-space ink needs the Forward+ renderer. In the browser the
## characters get hull outlines instead (Bean), so this just goes away.


func _ready() -> void:
	if Art.is_web_renderer():
		queue_free()
