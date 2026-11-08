extends Node3D
## Dresses a wall in dad's scrap planks: odd lengths and heights, a touch
## off true, the odd one leaning, and every so often something that isn't a
## plank at all. Seeded, so everyone sees the same fence.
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
@export var junk_every := 16              # every so many, something else instead
@export var paints: Array[Color] = [Color("e8913a"), Color("df8636")]
@export var solid := true
## Off where the wall underneath is the one you see; the colliders stay.
@export var planks := true
@export var solid_thickness := 0.7
## Posts on the outside of a lane's walls and a soft shadow where the walls
## meet the floor. Only for walls either side of a lane, not loops.
@export var trim := true
@export var posts := false
@export var post_every := 2.4
## Tall grass and flowers along the outside, where the mower can't reach.
@export var bank_plants := false

const PLANTS := [
	preload("res://assets/stylized-nature/Grass_Common_Tall.gltf"),
	preload("res://assets/stylized-nature/Grass_Common_Tall.gltf"),
	preload("res://assets/stylized-nature/Flower_3_Group.gltf"),
	preload("res://assets/stylized-nature/Bush_Common_Flowers.gltf"),
]

var _rng := RandomNumberGenerator.new()
var _mats := {}


func _ready() -> void:
	_rng.seed = seed_value
	if solid:
		_colliders()
	if trim and offsets.size() == 2:
		if posts:
			_posts()
		_contact_shade()
		if bank_plants:
			_plants()
	if not planks:
		return
	var rows: Array = []
	for i in paints.size():
		rows.append([])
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
			# planks sit flush with each other (any twist puts an ink line at
			# every joint); only the height varies, and the odd one leans
			var b := frame.basis
			var h := height + _rng.randf_range(-0.03, 0.03)
			if junk_every > 0 and n % junk_every == 0:
				_junk(Transform3D(b, spot), h)
			else:
				var size := Vector3(thickness, h - base, long + 0.03)
				# one plank in a stretch has come loose and leans
				if n % 23 == 11:
					b = b.rotated(b.z, deg_to_rad(6.0))
				rows[_rng.randi() % paints.size()].append(Transform3D(b.scaled_local(size), spot + Vector3.UP * (base + size.y * 0.5)))
			at += long - 0.03
	for i in paints.size():
		_batch(rows[i], paints[i])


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


## The hole's cap colour, so the posts match the rail they hold up.
func _cap_color() -> Color:
	var hole := _hole()
	return hole.cap_color if hole != null else Color("fff1d6")


## Square posts along the outside of each wall, like a real course's rail.
func _posts() -> void:
	var xfs: Array = []
	var length := curve.get_baked_length()
	for off in offsets:
		var out := signf(off) * (thickness * 0.5 + 0.08)
		var at := post_every * 0.5
		var k := 0
		while at < length - 0.3:
			var frame := _frame(at, off + out)
			if not _skipped(frame.origin):
				var b := frame.basis
				# one post in the hole has had a knock
				if k == 7:
					b = b.rotated(b.z, deg_to_rad(2.0))
				var h := height - base + 0.12
				xfs.append(Transform3D(b.scaled_local(Vector3(0.2, h, 0.2)), frame.origin + Vector3.UP * (base + h * 0.5)))
			at += post_every
			k += 1
	_batch(xfs, _cap_color())


func _plants() -> void:
	var hole := _hole()
	var length := curve.get_baked_length()
	for off in offsets:
		var at := _rng.randf_range(0.0, 1.5)
		while at < length:
			var out := signf(off) * (thickness * 0.5 + _rng.randf_range(0.4, 1.2))
			var p := _frame(at, off + out).origin
			at += 1.5 * _rng.randf_range(0.7, 1.3)
			if _skipped(p) or (hole != null and _in_clear_area(hole, p)):
				continue
			if hole != null:
				p.y = hole.ground_y(p)
			var pick: PackedScene = PLANTS[_rng.randi() % PLANTS.size()]
			var h := _rng.randf_range(0.5, 1.0)
			var m := Art.fit(pick, Vector3(h * 2.0, h, h * 2.0), true, _rng.randf() * TAU)
			m.position = p
			add_child(m)


## The hole's keep-clear areas (paths, the shed door), not the lane itself.
func _in_clear_area(hole: Hole, p: Vector3) -> bool:
	for r in hole.clear_areas:
		if r.has_point(Vector2(p.x, p.z)):
			return true
	return hole.tee_box.grow(1.0).has_point(Vector2(p.x, p.z))


func _hole() -> Hole:
	var n := get_parent()
	while n != null and not n is Hole:
		n = n.get_parent()
	return n as Hole


## A dark strip on the floor along the foot of each wall, fading out, so the
## walls sit on the lane instead of floating on it. Unlit, so it reads the
## same in the browser where there's no ambient occlusion.
func _contact_shade() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := curve.get_baked_length()
	var ink := Color("1e2a4a")
	for off in offsets:
		var inside := off - signf(off) * solid_thickness * 0.5
		var into := -signf(off) * 0.35
		var at := 0.0
		var prev: Array = []
		while at <= length:
			var a := _frame(at, inside)
			var b := _frame(at, inside + into)
			var lift := Vector3.UP * 0.01
			var row := [a.origin + lift, b.origin + lift]
			if not prev.is_empty() and not _skipped(a.origin):
				st.set_color(Color(ink, 0.35)); st.add_vertex(prev[0])
				st.set_color(Color(ink, 0.0)); st.add_vertex(prev[1])
				st.set_color(Color(ink, 0.35)); st.add_vertex(row[0])
				st.set_color(Color(ink, 0.0)); st.add_vertex(prev[1])
				st.set_color(Color(ink, 0.0)); st.add_vertex(row[1])
				st.set_color(Color(ink, 0.35)); st.add_vertex(row[0])
			prev = row
			at += 0.5
	var mi := MeshInstance3D.new()
	mi.name = "ContactShade"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)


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
		m.set_shader_parameter("grain", 0.03)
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
