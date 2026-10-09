extends Node3D
## Dresses a wall in dad's scrap planks: odd lengths and heights, a bit
## crooked, mismatched paint, tape over some of the joins, and every so often
## something that isn't a plank at all. Seeded, so everyone sees the same fence.
##
## It's also what the ball actually bounces off: a row of plain boxes along
## the same line. Boxes give clean bounces; the curved wall mesh had creases
## where it met the floor that flung the ball about.

const TOON := preload("res://shaders/toon.gdshader")

@export var curve: Curve3D
## One wall per entry, this far to the side of the curve (negative is left).
@export var offsets := PackedFloat32Array([0.0])
@export var thickness := 0.78
@export var height := 1.3
@export var base := -0.25                 # bottom of the planks, from the floor
@export var skip: Array[Rect2] = []       # x/z areas to leave bare
@export var seed_value := 1
@export var junk_every := 7               # every so many, something else instead
@export var paints: Array[Color] = [Color("e8913a"), Color("c8693a"), Color("f2b04b"), Color("9c6b3f")]
@export var solid := true
@export var solid_thickness := 0.7

var _rng := RandomNumberGenerator.new()
var _mats := {}


func _ready() -> void:
	_rng.seed = seed_value
	var planks: Array = []
	for i in paints.size():
		planks.append([])
	var tape: Array[Transform3D] = []
	var length := curve.get_baked_length()
	for off in offsets:
		var at := 0.0
		var n := 0
		while at < length - 0.4:
			var long := _rng.randf_range(0.9, 1.3)
			var frame := _frame(minf(at + long * 0.5, length), off)
			var spot: Vector3 = frame.origin
			if _skipped(spot):
				at += long
				continue
			n += 1
			var b := frame.basis.rotated(Vector3.UP, deg_to_rad(_rng.randf_range(-4.0, 4.0)))
			b = b.rotated(b.z, deg_to_rad(_rng.randf_range(-3.0, 3.0)))
			var h := height + _rng.randf_range(-0.08, 0.08)
			if junk_every > 0 and n % junk_every == 0:
				_junk(Transform3D(b, spot), h)
			else:
				var size := Vector3(thickness, h - base, long - 0.05)
				planks[_rng.randi() % paints.size()].append(Transform3D(b.scaled_local(size), spot + Vector3.UP * (base + size.y * 0.5)))
			if _rng.randf() < 0.25:
				var joint := _frame(at, off)
				tape.append(Transform3D(joint.basis.scaled_local(Vector3(thickness + 0.1, 0.03, 0.42)), joint.origin + Vector3.UP * (h + 0.01)))
			at += long + _rng.randf_range(0.02, 0.07)
	for i in paints.size():
		_batch(planks[i], paints[i])
	_batch(tape, Color("c9cdd2"))
	if solid:
		_colliders()


func _colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	add_child(body)
	var length := curve.get_baked_length()
	for off in offsets:
		var at := 0.0
		while at < length - 0.05:
			var long := minf(0.6, length - at)
			var frame := _frame(at + long * 0.5, off)
			if not _skipped(frame.origin):
				var shape := BoxShape3D.new()
				shape.size = Vector3(solid_thickness, height - base, long + 0.04)
				var cs := CollisionShape3D.new()
				cs.shape = shape
				cs.transform = Transform3D(frame.basis, frame.origin + Vector3.UP * (base + (height - base) * 0.5))
				body.add_child(cs)
			at += long


## Position and facing (-z along the wall) at a distance along the curve.
func _frame(at: float, off: float) -> Transform3D:
	var length := curve.get_baked_length()
	var p := curve.sample_baked(clampf(at, 0.0, length))
	var fwd := curve.sample_baked(minf(at + 0.3, length)) - curve.sample_baked(maxf(at - 0.3, 0.0))
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.001 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP).normalized()
	return Transform3D(Basis.looking_at(fwd, Vector3.UP), p + side * off)


func _skipped(p: Vector3) -> bool:
	for r in skip:
		if r.has_point(Vector2(p.x, p.z)):
			return true
	return false


func _mat(c: Color) -> ShaderMaterial:
	if not _mats.has(c):
		var m := ShaderMaterial.new()
		m.shader = TOON
		m.set_shader_parameter("base_color", c)
		m.set_shader_parameter("grain", 0.1)
		m.set_shader_parameter("grain_scale", 3.0)
		_mats[c] = m
	return _mats[c]


func _batch(xfs: Array, c: Color) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat(c)
	add_child(mi)


func _piece(mesh: Mesh, c: Color, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.transform = xf
	add_child(mi)


## Where dad ran out of planks.
func _junk(at: Transform3D, h: float) -> void:
	var b := at.basis
	var up := Vector3.UP
	match _rng.randi() % 4:
		0:
			# a stack of bricks
			var brick := BoxMesh.new()
			brick.size = Vector3(thickness, 0.32, 0.9)
			for k in int(ceil((h - base) / 0.34)):
				var turn := b.rotated(Vector3.UP, _rng.randf_range(-0.12, 0.12))
				_piece(brick, Color("b5523b"), Transform3D(turn, at.origin + up * (base + 0.17 + k * 0.34)))
		1:
			# a cereal box
			var box := BoxMesh.new()
			box.size = Vector3(thickness, h - base, 0.8)
			_piece(box, Color("f5d33a"), Transform3D(b, at.origin + up * (base + (h - base) * 0.5)))
			var stripe := BoxMesh.new()
			stripe.size = Vector3(thickness + 0.02, 0.22, 0.82)
			_piece(stripe, Color("e8473a"), Transform3D(b, at.origin + up * (base + (h - base) * 0.62)))
		2:
			# pool noodles
			var noodle := CylinderMesh.new()
			noodle.top_radius = 0.16
			noodle.bottom_radius = 0.16
			noodle.height = 1.1
			var cols := [Color("ff4fa3"), Color("4fd1ff"), Color("a6ff4f")]
			for k in int(ceil((h - base) / 0.32)):
				var lie := b * Basis(Vector3.RIGHT, PI / 2.0)
				_piece(noodle, cols[k % 3], Transform3D(lie, at.origin + up * (base + 0.16 + k * 0.32)))
		_:
			# two tyres on their sides
			var tyre := TorusMesh.new()
			tyre.inner_radius = 0.22
			tyre.outer_radius = 0.5
			var stand := b * Basis(Vector3.FORWARD, PI / 2.0)
			for k in 2:
				_piece(tyre, Color("1e1e22"), Transform3D(stand, at.origin + up * (base + 0.5) + b.z * (k - 0.5) * 0.55))
