class_name MatchOver
extends Control
## The end of the match: everyone on a podium, the winner cheering on top.
## The scorecard stays up above it.

const GolferScene := preload("res://scenes/golfer.tscn")
const DAY := preload("res://environments/day.tres")
const GREEN := preload("res://materials/putting_green.tres")
const TOON := preload("res://shaders/toon.gdshader")
const INK := preload("res://scenes/ink.tscn")

const PENCIL := Color(0.165, 0.137, 0.125)
const BLOCK := Color(0.957, 0.937, 0.902)
# where each place stands: x, how tall the block is
const STEPS := [[0.0, 1.2], [-1.9, 0.8], [1.9, 0.5]]
const BLOCK_SIZE := Vector3(1.7, 1.0, 1.4)


## rows: [{name, color, character, hat, score}], best first.
func show_result(title: String, rows: Array) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 30
	box.offset_right = -30
	box.offset_top = 150    # under the scorecard
	box.offset_bottom = -20
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)

	var head := Label.new()
	head.text = title
	head.theme_type_variation = &"DisplayLabel"
	head.add_theme_font_size_override("font_size", 60)
	head.add_theme_color_override("font_color", rows[0]["color"].lightened(0.3) if not rows.is_empty() else Color.WHITE)
	head.add_theme_color_override("font_outline_color", PENCIL)
	head.add_theme_constant_override("outline_size", 14)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)

	var stage := SubViewportContainer.new()
	stage.stretch = true
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = Vector2(0, 300)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(stage)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	stage.add_child(vp)
	_build_podium(vp, rows)

	var back := Label.new()
	back.text = "back to the menu in a few seconds"
	back.add_theme_font_size_override("font_size", 18)
	back.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(back)


func _build_podium(vp: SubViewport, rows: Array) -> void:
	var root := Node3D.new()
	vp.add_child(root)

	var cam := Camera3D.new()
	cam.fov = 34.0
	var env := Art.environment(DAY).duplicate() as Environment
	env.background_mode = Environment.BG_CLEAR_COLOR
	cam.environment = env
	root.add_child(cam)
	cam.position = Vector3(0, 3.4, 14.0)
	cam.look_at(Vector3(0, 1.7, 0))
	cam.add_child(INK.instantiate())

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.88, 0.72)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-50, 30, 0)

	# a round of putting green to stand it all on
	var lawn := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 4.6
	disc.bottom_radius = 4.4
	disc.height = 0.3
	disc.radial_segments = 48
	disc.material = GREEN
	lawn.mesh = disc
	lawn.position = Vector3(0, -0.15, 0)
	root.add_child(lawn)
	_floor(root, Vector3(0, -0.15, 0), Vector3(9.2, 0.3, 9.2))

	for i in mini(rows.size(), STEPS.size()):
		var x: float = STEPS[i][0]
		var h: float = STEPS[i][1]
		var block := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(BLOCK_SIZE.x, h, BLOCK_SIZE.z)
		var mat := ShaderMaterial.new()
		mat.shader = TOON
		mat.set_shader_parameter("base_color", BLOCK)
		mesh.material = mat
		block.mesh = mesh
		block.position = Vector3(x, h * 0.5, 0)
		root.add_child(block)
		_floor(root, block.position, mesh.size)
		var num := Label3D.new()
		num.text = str(i + 1)
		num.font_size = 96
		num.pixel_size = 0.004
		num.modulate = PENCIL
		num.outline_size = 0
		num.position = Vector3(x, h * 0.5, BLOCK_SIZE.z * 0.5 + 0.01)
		root.add_child(num)

	# everyone past third stands on the grass either side
	for i in rows.size():
		var spot: Vector3
		if i < STEPS.size():
			spot = Vector3(STEPS[i][0], STEPS[i][1], 0)
		else:
			var k := i - STEPS.size()
			spot = Vector3((3.5 + 0.9 * (k / 2)) * (-1.0 if k % 2 == 0 else 1.0), 0.0, 0.8)
		var g: Golfer = GolferScene.instantiate()
		g.character_idx = int(rows[i]["character"])
		g.hat = int(rows[i]["hat"])
		g.shirt = rows[i]["color"]
		g.is_local = true
		root.add_child(g)
		g.teleport(spot + Vector3.UP * 0.05)
		g.rotation.y = PI
		g.scale = Vector3.ONE * 0.85
		if i == 0:
			g.react("cheer", 999.0)
		var tag := Label3D.new()
		tag.text = "%s  %d" % [rows[i]["name"], rows[i]["score"]]
		tag.font_size = 48
		tag.pixel_size = 0.005
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.modulate = Color(rows[i]["color"]).lightened(0.35)
		tag.outline_modulate = PENCIL
		tag.outline_size = 14
		tag.no_depth_test = true   # tall hats would hide it
		tag.position = spot + Vector3.UP * 3.9
		root.add_child(tag)


func _floor(root: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.position = at
