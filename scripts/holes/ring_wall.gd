extends Node3D
## A round wall made of box segments (the teacup, the cereal bowl).

@export var radius := 3.0
@export var height := 1.0
@export var thickness := 0.4
@export var segments := 24
@export var material: Material      ## leave empty for an invisible wall


func _ready() -> void:
	var seg_len := TAU * radius / segments * 1.05     # a little overlap so there are no gaps
	var shape := BoxShape3D.new()
	shape.size = Vector3(thickness, height, seg_len)
	var mesh: BoxMesh = null
	if material != null:
		mesh = BoxMesh.new()
		mesh.size = shape.size
	for i in segments:
		var a := TAU * i / segments
		var body := StaticBody3D.new()
		body.position = Vector3(cos(a) * radius, height / 2, sin(a) * radius)
		body.rotation.y = -a
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		if mesh != null:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = material
			body.add_child(mi)
		add_child(body)
