extends Node3D
## Lays astroturf offcuts down a lane: patches of slightly different green,
## a dark seam where they meet, tape over some seams, and one bit of old
## living-room rug. Only for looks; the ball rolls on the floor underneath.

const TOON := preload("res://shaders/toon.gdshader")

@export var curve: Curve3D
@export var width := 6.0
@export var lift := 0.012                 # sits just above the real floor
@export var greens: Array[Color] = [Color("6fd27a"), Color("5fc46a"), Color("7fe08a")]
@export var rug_at := -1.0                # distance along the lane, or -1 for none
@export var seed_value := 2

var _mats := {}


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var length := curve.get_baked_length()
	var at := 0.0
	var k := 0
	while at < length - 0.5:
		var long := rng.randf_range(1.0, 4.0)
		var rug := rug_at >= 0.0 and at <= rug_at and at + long > rug_at
		if rug:
			long = 2.0
		var colour: Color = Color("b23a48") if rug else greens[k % greens.size()]
		# every third offcut went down a bit skew
		_lay(at, minf(at + long, length), width - 0.04, colour, 0.0, deg_to_rad(8.0) if k % 3 == 2 and not rug else 0.0)
		if rug:
			_lay(at + 0.12, minf(at + long, length) - 0.12, width - 0.5, Color("f2c27b"), 0.004)
			_lay(at + 0.3, minf(at + long, length) - 0.3, width - 0.9, Color("b23a48"), 0.008)
		at += long
		if at < length - 0.5:
			_lay(at - 0.015, at + 0.015, width - 0.04, Color("3e8e4a"), 0.003)
			if rng.randf() < 0.4:
				var x := rng.randf_range(-width * 0.3, width * 0.3)
				_tape(at, x)
		k += 1


## A flat strip from a to b along the lane, tilted to follow any slope.
func _lay(a: float, b: float, w: float, colour: Color, extra: float, skew := 0.0) -> void:
	var p0 := curve.sample_baked(a)
	var p1 := curve.sample_baked(b)
	var along := p1 - p0
	if along.length() < 0.01:
		return
	var box := BoxMesh.new()
	box.size = Vector3(w, 0.02, along.length() + 0.05)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = _mat(colour)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis.looking_at(along.normalized(), Vector3.UP).rotated(Vector3.UP, skew), (p0 + p1) * 0.5 + Vector3.UP * (lift + extra))
	add_child(mi)


func _tape(at: float, x: float) -> void:
	var p0 := curve.sample_baked(at - 0.2)
	var p1 := curve.sample_baked(at + 0.2)
	var b := Basis.looking_at((p1 - p0).normalized(), Vector3.UP)
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.02, 0.5)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = _mat(Color("c9cdd2"))
	mi.transform = Transform3D(b.rotated(Vector3.UP, 0.3), (p0 + p1) * 0.5 + b.x * x + Vector3.UP * (lift + 0.012))
	add_child(mi)


func _mat(c: Color) -> ShaderMaterial:
	if not _mats.has(c):
		var m := ShaderMaterial.new()
		m.shader = TOON
		m.set_shader_parameter("base_color", c)
		m.set_shader_parameter("grain", 0.08)
		m.set_shader_parameter("grain_scale", 4.0)
		_mats[c] = m
	return _mats[c]
