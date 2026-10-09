class_name ShotPreview
extends Node3D
## Dotted line along the predicted shot, with a ring where it lands.

const DOTS := 48
const COLOR := Color(1.0, 0.82, 0.18)

@onready var _dots: MultiMeshInstance3D = $Dots
@onready var _ring: MeshInstance3D = $Ring
@onready var _carry: Label3D = $Ring/Carry
@onready var _mat: StandardMaterial3D = _dots.material_override


func _ready() -> void:
	hide_path()


## strength 0..1 fades it (it's faint while you're only aiming).
func show_path(path: PackedVector3Array, strength: float) -> void:
	if path.size() < 2:
		hide_path()
		return
	visible = true
	_mat.albedo_color = Color(COLOR.r, COLOR.g, COLOR.b, lerpf(0.55, 1.0, strength))
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i].distance_to(path[i - 1])
	var spacing := maxf(total / DOTS, 0.8)
	var mm := _dots.multimesh
	var n := 0
	var next_at := spacing * 0.5
	var walked := 0.0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var seg := a.distance_to(b)
		while seg > 0.0 and walked + seg >= next_at and n < DOTS:
			var k := (next_at - walked) / seg
			mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, a.lerp(b, k)))
			n += 1
			next_at += spacing
		walked += seg
	mm.visible_instance_count = n
	var land := path[path.size() - 1]
	_ring.global_position = land + Vector3(0, 0.12 - Tuning.BALL_RADIUS, 0)
	_carry.text = "%d m" % roundi(Vector2(land.x - path[0].x, land.z - path[0].z).length())


func hide_path() -> void:
	visible = false
	_dots.multimesh.visible_instance_count = 0
