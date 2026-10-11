extends Node3D
## Scatters random models over or around the hole (flowers, rocks, a tree
## line). Seeded, so it comes out the same for everyone.

@export var models: Array[PackedScene] = []
@export var count := 50
@export var height := Vector2(1.0, 2.0)
@export var seed_value := 1
## In the rough, otherwise in a band outside the bounds.
@export var inside := true
## Give each one a box collider.
@export var solid := false
@export var band := 45.0
## Ink lines round each one. Off for scenery, so the course stands out.
@export var ink := false


func _ready() -> void:
	var hole := get_parent() as Hole
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var outer := hole.bounds.grow(band)
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 20:
		tries += 1
		var p := Vector3(rng.randf_range(outer.position.x, outer.end.x), 0, rng.randf_range(outer.position.y, outer.end.y))
		var in_bounds := hole.bounds.grow(-1.5).has_point(Vector2(p.x, p.z))
		if inside != in_bounds:
			continue
		if not inside and hole.bounds.grow(3.0).has_point(Vector2(p.x, p.z)):
			continue
		if inside and hole.keep_clear(p):
			continue
		p.y = hole.ground_y(p)
		var pick: PackedScene = models[rng.randi() % models.size()]
		var h := rng.randf_range(height.x, height.y)
		var yaw := rng.randf() * TAU
		var m := Art.fit(pick, Vector3(h * 2.0, h, h * 2.0) if solid else Vector3(h * 3.0, h, h * 3.0), true, yaw)
		m.position = p
		Art.toonify(m, ink)
		add_child(m)
		if solid:
			var real := Art.bounds(m).size * m.scale
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = real
			cs.shape = box
			body.add_child(cs)
			body.position = p + Vector3(0, real.y / 2, 0)
			add_child(body)
		placed += 1
