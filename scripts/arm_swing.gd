extends SkeletonModifier3D
## Holds the club: turns the chest with the swing and points both arms at the
## grip, so the hands stay together on the club. Runs after the normal
## animation. The arm bones run along their own +Y.

var swing: Node3D             # the golfer's Swing node: its -Y is the club
var grip := 0.5               # how far down the club the hands are
var turn := 0.0               # shoulder turn in radians

var _chest := -1
var _arms := []               # [[upper, lower, wrist, hand], ...]


func _ready() -> void:
	var skel := get_skeleton()
	_chest = skel.find_bone("chest")
	for side in ["l", "r"]:
		_arms.append(["upperarm", "lowerarm", "wrist", "hand"].map(func(b): return skel.find_bone("%s.%s" % [b, side])))


func _process_modification() -> void:
	var skel := get_skeleton()
	if swing == null or _chest < 0:
		return
	var chest_rest := skel.get_bone_rest(_chest)
	skel.set_bone_pose_rotation(_chest, Quaternion(Vector3.UP, turn) * chest_rest.basis.get_rotation_quaternion())
	var chest_global := skel.get_bone_global_pose(skel.get_bone_parent(_chest)) * Transform3D(Basis(skel.get_bone_pose_rotation(_chest)), skel.get_bone_pose_position(_chest))
	var to_skel := skel.global_transform.affine_inverse()
	var grip_at := to_skel * (swing.global_transform * Vector3(0, -grip, 0))
	for bones: Array in _arms:
		var upper: int = bones[0]
		var rest := skel.get_bone_rest(upper)
		var shoulder := chest_global * rest.origin
		var rest_global := chest_global.basis.get_rotation_quaternion() * rest.basis.get_rotation_quaternion()
		var along := rest_global * Vector3.UP
		var aim := Quaternion(along, (grip_at - shoulder).normalized()) * rest_global
		skel.set_bone_pose_rotation(upper, chest_global.basis.get_rotation_quaternion().inverse() * aim)
		# keep the rest of the arm straight
		for b in bones.slice(1):
			skel.set_bone_pose_rotation(b, skel.get_bone_rest(b).basis.get_rotation_quaternion())
