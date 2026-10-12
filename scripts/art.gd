class_name Art
extends RefCounted
## Helpers for the models in assets/ (see the License.txt in each folder).

const TOON := preload("res://shaders/toon.gdshader")
const TOON_CUTOUT := preload("res://shaders/toon_cutout.gdshader")
const WEB_EXPOSURE := 0.8
const WEB_CONTRAST := 1.0
const WEB_SATURATION := 0.85

static var _toon_cache := {}
static var _plain_cache := {}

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



## Swaps the standard materials on imported models for the game's toon look,
## keeping their colour and texture. Glass, water and glowing bits are left.
## Scenery goes without ink so it sits back behind the course.
static func toonify(root: Node, outlined: bool = true) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.material_override != null:
			var o := toon_material(mi.material_override as StandardMaterial3D, outlined)
			if o != null:
				mi.material_override = o
			continue
		for i in mi.mesh.get_surface_count():
			var m := toon_material(mi.get_active_material(i) as StandardMaterial3D, outlined)
			if m != null:
				mi.set_surface_override_material(i, m)


static func toon_material(src: StandardMaterial3D, outlined: bool = true) -> ShaderMaterial:
	if src == null or src.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or src.emission_enabled:
		return null
	if src.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS]:
		return null
	var cache := _toon_cache if outlined else _plain_cache
	if cache.has(src):
		return cache[src]
	var m := ShaderMaterial.new()
	var cut := src.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH]
	m.shader = TOON_CUTOUT if cut else TOON
	m.set_shader_parameter("base_color", src.albedo_color)
	if src.albedo_texture != null:
		m.set_shader_parameter("base_texture", src.albedo_texture)
	m.set_shader_parameter("outlined", outlined)
	cache[src] = m
	return m


## True on the Compatibility renderer (the browser build).
static func is_web_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static var _web_envs := {}

## The Compatibility renderer has no SSAO and comes out brighter and louder,
## so it gets a slightly darker, calmer copy of the environment.
static func environment(env: Environment) -> Environment:
	if not is_web_renderer() or env == null:
		return env
	if not _web_envs.has(env):
		var e := env.duplicate() as Environment
		e.tonemap_exposure *= WEB_EXPOSURE
		e.adjustment_enabled = true
		e.adjustment_contrast *= WEB_CONTRAST
		e.adjustment_saturation *= WEB_SATURATION
		_web_envs[env] = e
	return _web_envs[env]
