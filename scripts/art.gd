class_name Art
extends RefCounted
## Helpers for the Kenney models (assets/*/License.txt).

const CHARACTERS := ["Rogue", "Knight", "Barbarian", "Mage", "Rogue_Hooded"]


static func character_scene(i: int) -> PackedScene:
	return load("res://assets/kaykit-adventurers/%s.glb" % CHARACTERS[posmod(i, CHARACTERS.size())])


static func character_name(i: int) -> String:
	return CHARACTERS[posmod(i, CHARACTERS.size())].replace("_", " ")


## A KayKit character, ready to use: the weapons they come holding are
## taken away, and the movement animations loop.
static func make_character(i: int) -> Node3D:
	var m: Node3D = character_scene(i).instantiate()
	for slot in m.find_children("*", "BoneAttachment3D", true, false):
		if slot.bone_name.begins_with("handslot"):
			for item in slot.get_children():
				item.free()
	var anim := anim_player(m)
	for a in ["Idle", "Walking_A", "Running_A", "2H_Melee_Idle", "Jump_Idle", "T-Pose", "Sit_Floor_Pose", "Lie_Pose"]:
		if anim.has_animation(a):
			anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	return m


## Their own helmets and hats, hidden when a player picks a hat.
static func show_headgear(m: Node, on: bool) -> void:
	for slot in m.find_children("*", "BoneAttachment3D", true, false):
		if slot.bone_name == "head":
			for item in slot.get_children():
				item.visible = on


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
