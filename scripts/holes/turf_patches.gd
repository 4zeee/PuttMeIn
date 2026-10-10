extends Node3D
## Lays astroturf offcuts down a lane: long patches in two close greens, and
## one bit of old living-room rug. Only for looks; the ball rolls on the floor
## underneath.

const TOON := preload("res://shaders/toon.gdshader")

@export var curve: Curve3D
@export var width := 6.0
@export var lift := 0.012                 # sits just above the real floor
@export var greens: Array[Color] = [Color("6fd27a"), Color("63c670")]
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
		var long := rng.randf_range(3.0, 5.0)
		var rug := rug_at >= 0.0 and at <= rug_at and at + long > rug_at
		if rug:
			long = 2.0
		var end := minf(at + long, length)
		if not rug and _bend(at, end) > 0.1:
			# a straight offcut can't follow a bend, so leave the bends bare;
			# the floor underneath is the first green
			at = end
			k = 1
			continue
		var colour: Color = Color("b23a48") if rug else greens[k % greens.size()]
		_lay(at, end, width - 0.04, colour, 0.0)
		if rug:
			_lay(at + 0.12, minf(at + long, length) - 0.12, width - 0.5, Color("f2c27b"), 0.004)
			_lay(at + 0.3, minf(at + long, length) - 0.3, width - 0.9, Color("b23a48"), 0.008)
		at += long
		k += 1


## How far the lane turns between two distances along it, in radians.
func _bend(a: float, b: float) -> float:
	var length := curve.get_baked_length()
	var d0 := curve.sample_baked(minf(a + 0.3, length)) - curve.sample_baked(a)
	var d1 := curve.sample_baked(b) - curve.sample_baked(maxf(b - 0.3, 0.0))
	d0.y = 0.0
	d1.y = 0.0
	if d0.length() < 0.01 or d1.length() < 0.01:
		return 0.0
	return d0.angle_to(d1)


## A flat strip from a to b along the lane, tilted to follow any slope.
func _lay(a: float, b: float, w: float, colour: Color, extra: float) -> void:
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
	mi.transform = Transform3D(Basis.looking_at(along.normalized(), Vector3.UP), (p0 + p1) * 0.5 + Vector3.UP * (lift + extra))
	add_child(mi)


func _mat(c: Color) -> ShaderMaterial:
	if not _mats.has(c):
		var m := ShaderMaterial.new()
		m.shader = TOON
		m.set_shader_parameter("base_color", c)
		m.set_shader_parameter("grain", 0.03)
		m.set_shader_parameter("outlined", false)
		m.set_shader_parameter("grain_scale", 4.0)
		_mats[c] = m
	return _mats[c]
