extends MultiMeshInstance3D
## Cartoon grass over the lawn: thousands of tufts, seeded so it comes out the
## same for everyone. The course itself (whatever the hole keeps clear) stays
## bare.

@export var count := 20000
@export var band := 25.0                 # how far past the bounds it reaches
@export var height := Vector2(0.45, 0.9)
@export var seed_value := 3


func _ready() -> void:
	var hole := get_parent() as Hole
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft(rng)
	mm.instance_count = count
	var area := hole.bounds.grow(band)
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 4:
		tries += 1
		var p := Vector3(rng.randf_range(area.position.x, area.end.x), 0.0, rng.randf_range(area.position.y, area.end.y))
		if hole.keep_clear(p):
			continue
		p.y = hole.ground_y(p)
		var s := rng.randf_range(height.x, height.y)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s, s * 1.3))
		mm.set_instance_transform(placed, Transform3D(b, p))
		placed += 1
	mm.visible_instance_count = placed
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Seven blades leaning out from a point, one metre tall before scaling.
func _tuft(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := out.cross(Vector3.UP) * 0.07
		var root := out * rng.randf_range(0.0, 0.25)
		var tip := root + out * rng.randf_range(0.2, 0.45) + Vector3.UP * rng.randf_range(0.7, 1.0)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(root - side)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(root + side)
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(tip)
	st.generate_normals()
	return st.commit()
