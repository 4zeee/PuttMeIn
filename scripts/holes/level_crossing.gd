extends Hole
## A railway across the fairway. The train comes through every PERIOD
## seconds and hits anything on the tracks, even a ball waiting for its turn.

const TRACK_Z := -70.0
const TRAIN_LENGTH := 60.0
const TRAIN_SPEED := 28.0
const TRAIN_RANGE := 140.0          # runs from -RANGE to +RANGE
const PERIOD := 14.0
const MUSHROOMS := [Vector3(-7, 3.0, -95), Vector3(6, 3.5, -108), Vector3(-3, 2.5, -122), Vector3(9, 3.0, -85)]
const MUSHROOM_RADIUS := 2.6
const BLADE_SPEED := 1.2

var _last_cycle := -1


func train_x(host_time: float) -> float:
	var ph := fposmod(host_time, PERIOD)
	if ph > 2.0 * TRAIN_RANGE / TRAIN_SPEED:
		return -1000.0
	return -TRAIN_RANGE + ph * TRAIN_SPEED


func train_coming(host_time: float) -> bool:
	var ph := fposmod(host_time, PERIOD)
	return ph > PERIOD - 3.0 or ph < (TRAIN_RANGE + TRAIN_LENGTH) / TRAIN_SPEED


func kick_at_rest(p: Vector3, host_time: float) -> Vector3:
	var front := train_x(host_time)
	if absf(p.z - TRACK_Z) < 2.4 and p.x <= front and p.x >= front - TRAIN_LENGTH:
		return Vector3(TRAIN_SPEED * 1.1, 9.0, 0)
	return Vector3.ZERO


func bounce(p: Vector3, v: Vector3) -> Vector3:
	if v.y > -1.0:
		return v
	for m: Vector3 in MUSHROOMS:
		if Vector2(p.x - m.x, p.z - m.z).length() <= MUSHROOM_RADIUS and absf(p.y - (m.y + Tuning.BALL_RADIUS)) < 0.9:
			return Vector3(v.x * 1.1, maxf(13.0, -v.y * 1.2), v.z * 1.1)
	return v


func ground_y(p: Vector3) -> float:
	for m: Vector3 in MUSHROOMS:
		if Vector2(p.x - m.x, p.z - m.z).length() <= MUSHROOM_RADIUS:
			return m.y
	return 0.0


func keep_clear(p: Vector3) -> bool:
	return absf(p.z - TRACK_Z) < 6.0 or super(p)


func update_props(host_time: float) -> void:
	$Train.transform = Transform3D(Basis.IDENTITY, Vector3(train_x(host_time) - TRAIN_LENGTH / 2, 2.2, TRACK_Z))
	$Windmill/Blades.transform = Transform3D(Basis(Vector3.BACK, host_time * BLADE_SPEED), Vector3(0, 7.0, 2.4))
	var coming := train_coming(host_time)
	var blink := coming and fposmod(host_time, 0.6) < 0.3
	for light in $CrossingLights.get_children():
		light.get_node("Light").visible = blink
	var bell: AudioStreamPlayer3D = $Bell
	if not is_inside_tree():
		return
	if coming and not bell.playing:
		bell.play()
	elif not coming and bell.playing:
		bell.stop()
	# horn once per pass, a few seconds before it arrives
	var cycle := floori((host_time + 3.0) / PERIOD)
	if fposmod(host_time, PERIOD) > PERIOD - 3.0 and cycle != _last_cycle:
		_last_cycle = cycle
		$Horn.play()
