class_name Hole
extends Node3D
## Base script for every hole. The exported data is what the rules use
## (zones, water, the cup); the scene itself is just what you see and hit.
## Metres, and -Z is down the hole.

const MARKER_LAYER := 2       # only the ball's camera renders this layer

@export var hole_name := "Hole"
@export var blurb := ""
@export var par := 4
@export var tee := Vector3.ZERO
@export var cup := Vector3(0, 0, -100)
@export var bounds := Rect2(-60, -215, 120, 235)     # outside is out of bounds
@export var tee_box := Rect2(-3, -3, 6, 6)
@export var fairways: Array[Rect2] = []
@export_group("Circles (x, z, radius)")
@export var green := Vector3(0, -100, 12)
@export var sands: Array[Vector3] = []
@export var ponds: Array[Vector3] = []
@export var jams: Array[Vector3] = []          # sticky
@export var butters: Array[Vector3] = []       # slippery
@export_group("")
@export var fall_y := -3.0                     # below this the ball is lost
@export var water_word := "SPLASH!"
@export var kick_word := "WHACK!"              # when a prop hits a resting ball

var _grab_points: Array = []


func _ready() -> void:
	for n in find_children("*", "Node3D", true, false):
		if n.scene_file_path.contains("nature-kit"):
			Art.fix_nature_colours(n)


func zone_at(p: Vector3) -> String:
	var xz := Vector2(p.x, p.z)
	if not bounds.has_point(xz):
		return "ob"
	for s: Vector3 in sands:
		if _in_circle(xz, s):
			return "sand"
	for s: Vector3 in jams:
		if _in_circle(xz, s):
			return "jam"
	for s: Vector3 in butters:
		if _in_circle(xz, s):
			return "butter"
	if _in_circle(xz, green):
		return "green"
	if tee_box.has_point(xz):
		return "tee"
	for r: Rect2 in fairways:
		if r.has_point(xz):
			return "fairway"
	return "rough"


func in_water(p: Vector3) -> bool:
	for w: Vector3 in ponds:
		if _in_circle(Vector2(p.x, p.z), w) and p.y < ground_y(p) + Tuning.BALL_RADIUS + 0.35:
			return true
	return false


func is_holed(p: Vector3, v: Vector3) -> bool:
	var flat := Vector2(p.x - cup.x, p.z - cup.z).length()
	return flat <= Tuning.HOLE_RADIUS and p.y < cup.y + 1.5 and v.length() <= Tuning.HOLE_MAX_SPEED


func is_lost(p: Vector3) -> bool:
	return p.y < fall_y or (zone_at(p) == "ob" and p.y < ground_y(p) + 2.0)


func ground_y(_p: Vector3) -> float:
	return 0.0


func grab_points() -> Array:
	if _grab_points.is_empty():
		_grab_points = find_children("*", "GrabPoint", true, false)
	return _grab_points


## For moving props that hit the ball while it's sitting still (it's frozen
## then, so the physics won't). Returns the launch velocity or ZERO.
func kick_at_rest(_p: Vector3, _host_time: float) -> Vector3:
	return Vector3.ZERO


## Surfaces that throw the ball (mushrooms). Returns the new velocity.
func bounce(_p: Vector3, v: Vector3) -> Vector3:
	return v


## A push on the ball wherever it is, in the air or rolling (fans, blowers).
func push(_p: Vector3) -> Vector3:
	return Vector3.ZERO


## Loose props (cones, boxes) are simulated on the host and copied to everyone.
func set_junk_simulated(_on: bool) -> void:
	pass


func junk_state() -> Array:
	return []


func apply_junk(_state: Array) -> void:
	pass


## Moving props are driven by the host's clock so everyone sees the same thing.
func update_props(_host_time: float) -> void:
	pass


static func yaw_towards(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))


func _in_circle(xz: Vector2, c: Vector3) -> bool:
	return xz.distance_to(Vector2(c.x, c.y)) <= c.z


## Places scenery shouldn't go (anything that isn't rough).
func keep_clear(p: Vector3) -> bool:
	var z := zone_at(p)
	if z != "rough" and z != "ob":
		return true
	for w: Vector3 in ponds:
		if Vector2(p.x - w.x, p.z - w.y).length() < w.z + 2.0:
			return true
	for g: GrabPoint in grab_points():
		if g.kind == "tree" and Vector2(p.x - g.global_position.x, p.z - g.global_position.z).length() < 3.5:
			return true
	if Vector2(p.x - cup.x, p.z - cup.z).length() < green.z + 4.0:
		return true
	for f: Rect2 in fairways:
		if f.grow(2.0).has_point(Vector2(p.x, p.z)):
			return true
	return false
