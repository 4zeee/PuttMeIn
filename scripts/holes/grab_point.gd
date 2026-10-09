class_name GrabPoint
extends Marker3D
## Something the ball can grab in mid-air.

@export var radius := 2.0
@export_enum("tree", "flag") var kind := "tree"
@export var shout := ""      # what everyone sees when the ball grabs it
