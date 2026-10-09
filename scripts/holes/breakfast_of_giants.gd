extends Hole
## Golf across a giant's breakfast table. Off the edge is a 40 m drop, the
## milk bowl is the water and the cup is a teacup.

const FLOOR_Y := -40.0
const SUSAN := Vector3(-14, -128, 8)       # x, z, radius
const SUSAN_HEIGHT := 0.5
const SUSAN_SPEED := 0.35
const TEACUP_RADIUS := 3.2
const TEACUP_WALL := 1.6
const WALLS := Color(1.0, 0.86, 0.66)
const CABINETS := Color(0.62, 0.84, 0.86)


func _ready() -> void:
	super()
	for n in $Kitchen/Cabinets.get_children():
		Art.tint(n, CABINETS)
	for n in $Kitchen/Walls.get_children():
		Art.tint(n, WALLS)


func ground_y(p: Vector3) -> float:
	if not bounds.has_point(Vector2(p.x, p.z)):
		return FLOOR_Y
	if Vector2(p.x - SUSAN.x, p.z - SUSAN.y).length() <= SUSAN.z:
		return SUSAN_HEIGHT
	return 0.0


## The spoon is its own (very slippery) zone.
func zone_at(p: Vector3) -> String:
	if absf(p.x - cup.x) <= 1.0 and p.z > cup.z + TEACUP_RADIUS - 0.5 and p.z < cup.z + TEACUP_RADIUS + 7.6:
		return "spoon"
	return super(p)


## Anywhere inside the teacup counts, if it's low and slow enough.
func is_holed(p: Vector3, v: Vector3) -> bool:
	var flat := Vector2(p.x - cup.x, p.z - cup.z).length()
	return flat <= TEACUP_RADIUS - 0.4 and p.y < TEACUP_WALL and v.length() <= 8.0


func update_props(host_time: float) -> void:
	$LazySusan.transform = Transform3D(Basis(Vector3.UP, host_time * SUSAN_SPEED), Vector3(SUSAN.x, SUSAN_HEIGHT / 2, SUSAN.y))
