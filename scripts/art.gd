class_name Art
extends RefCounted
## Helpers for the models in assets/ (see the License.txt in each folder).

const TOON := preload("res://shaders/toon.gdshader")
const TOON_CUTOUT := preload("res://shaders/toon_cutout.gdshader")

static var _toon_cache := {}

## Bounds of a model in its own space. Works before it's in the tree.
static func bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var xf: Transform3D = item[1]
		if n is MeshInstance3D and n.mesh != null:
			var box: AABB = xf * n.mesh.get_aabb()
			out = box if first else out.merge(box)
			first = false
		for c in n.get_children():
			if c is Node3D:
				stack.append([c, xf * c.transform])
			else:
				stack.append([c, xf])
	return out


## Instances a model scaled to fit size, standing on the origin.
static func fit(scene: PackedScene, size: Vector3, uniform: bool = true, yaw: float = 0.0) -> Node3D:
	var model: Node3D = scene.instantiate()
	model.rotation.y = yaw
	if scene.resource_path.contains("nature-kit"):
		fix_nature_colours(model)
	var holder := Node3D.new()
	holder.name = scene.resource_path.get_file().get_basename()
	holder.add_child(model)
	var b := bounds(holder)
	var s := Vector3(size.x / maxf(b.size.x, 0.0001), size.y / maxf(b.size.y, 0.0001), size.z / maxf(b.size.z, 0.0001))
	if uniform:
		var k := minf(s.x, minf(s.y, s.z))
		s = Vector3(k, k, k)
	holder.scale = s
	var centre := b.get_center()
	model.position = -Vector3(centre.x, b.position.y, centre.z)
	return holder


static func anim_player(root: Node) -> AnimationPlayer:
	var found := root.find_children("*", "AnimationPlayer", true, false)
	return found[0] if not found.is_empty() else null


## Multiplies every material on a model by a colour. The furniture kit is
## all white otherwise.
static func tint(root: Node, tint_color: Color) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as BaseMaterial3D
			m.albedo_color = src.albedo_color * tint_color
			mi.set_surface_override_material(i, m)


## The nature kit's leaves are teal and metallic, which looks cyan next to
## the grass. Make leaves green and bark brown.
static func fix_nature_colours(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as StandardMaterial3D
			m.metallic = 0.0
			m.roughness = 0.9
			var nm := src.resource_name.to_lower()
			if nm.contains("leaf") or nm.contains("grass"):
				m.albedo_color = Color(0.2, 0.5, 0.18) if not nm.contains("dark") else Color(0.14, 0.4, 0.15)
			elif nm.contains("wood") or nm.contains("bark"):
				m.albedo_color = Color(0.42, 0.27, 0.15)
			mi.set_surface_override_material(i, m)


## Swaps the standard materials on imported models for the game's toon look,
## keeping their colour and texture. Glass, water and glowing bits are left.
static func toonify(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.material_override != null:
			var o := toon_material(mi.material_override as StandardMaterial3D)
			if o != null:
				mi.material_override = o
			continue
		for i in mi.mesh.get_surface_count():
			var m := toon_material(mi.get_active_material(i) as StandardMaterial3D)
			if m != null:
				mi.set_surface_override_material(i, m)


static func toon_material(src: StandardMaterial3D) -> ShaderMaterial:
	if src == null or src.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or src.emission_enabled:
		return null
	if src.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS]:
		return null
	if _toon_cache.has(src):
		return _toon_cache[src]
	var m := ShaderMaterial.new()
	var cut := src.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH]
	m.shader = TOON_CUTOUT if cut else TOON
	m.set_shader_parameter("base_color", src.albedo_color)
	if src.albedo_texture != null:
		m.set_shader_parameter("base_texture", src.albedo_texture)
	_toon_cache[src] = m
	return m
