extends SkeletonModifier3D
## Points the character's arms down the club and turns the shoulders with the
## swing. The mini characters have no golf animation, so this runs after the
## normal animation and bends the arms into place.

var swing: Node3D             # the golfer's Swing node: its -Y is the club
var turn := 0.0               # shoulder turn in radians

var _arms: Array[int] = []
var _torso := -1


func _ready() -> void:
	var skel := get_skeleton()
	_torso = skel.find_bone("torso")
	_arms = [skel.find_bone("arm-left"), skel.find_bone("arm-right")]


func _process_modification() -> void:
	var skel := get_skeleton()
	if swing == null or _torso < 0:
		return
	skel.set_bone_pose_rotation(_torso, Quaternion(Vector3.UP, turn))
	# the club's direction, in the skeleton's own space
	var down := (skel.global_basis.inverse() * (swing.global_basis * Vector3.DOWN)).normalized()
	var torso_pose := skel.get_bone_global_pose(_torso)
	# the arms are modelled sticking straight out (a T-pose), left arm along +X
	for i in _arms.size():
		var along := Vector3.RIGHT if i == 0 else Vector3.LEFT
		var want := Quaternion(along, down)
		skel.set_bone_pose_rotation(_arms[i], torso_pose.basis.get_rotation_quaternion().inverse() * want)
