extends Node3D
## Runs a fence round the edge of the hole's bounds.

@export var piece: PackedScene
@export var piece_length := 6.0
@export var height := 1.4


func _ready() -> void:
	var hole := get_parent() as Hole
	var b := hole.bounds
	var edges := [
		[b.position, Vector2(1, 0), b.size.x],
		[Vector2(b.position.x, b.end.y), Vector2(1, 0), b.size.x],
		[b.position, Vector2(0, 1), b.size.y],
		[Vector2(b.end.x, b.position.y), Vector2(0, 1), b.size.y],
	]
	for edge in edges:
		var start: Vector2 = edge[0]
		var dir: Vector2 = edge[1]
		var along_x := dir.x > 0.0
		var size := Vector3(piece_length + 0.2, height, 1.0) if along_x else Vector3(1.0, height, piece_length + 0.2)
		var d := 0.0
		while d < float(edge[2]):
			var p: Vector2 = start + dir * (d + piece_length / 2.0)
			var m := Art.fit(piece, size, false, 0.0 if along_x else PI / 2)
			# Rect2 doesn't count its far edges as inside, so look just inside
			var inner := p.move_toward(b.get_center(), 0.5)
			m.position = Vector3(p.x, hole.ground_y(Vector3(inner.x, 0, inner.y)), p.y)
			add_child(m)
			d += piece_length
