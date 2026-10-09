class_name Hats
extends RefCounted

const NAMES := ["No hat", "Party hat", "Top hat", "Crown", "Chef's hat", "Propeller cap", "Viking helmet", "Traffic cone"]
const SCENES := [
	null,
	preload("res://scenes/hats/party_hat.tscn"),
	preload("res://scenes/hats/top_hat.tscn"),
	preload("res://scenes/hats/crown.tscn"),
	preload("res://scenes/hats/chef_hat.tscn"),
	preload("res://scenes/hats/propeller_cap.tscn"),
	preload("res://scenes/hats/viking_helmet.tscn"),
	preload("res://scenes/hats/traffic_cone.tscn"),
]


## A new hat, sitting on y = 0 (the top of the head). Null for no hat.
static func make(id: int) -> Node3D:
	if id <= 0 or id >= SCENES.size():
		return null
	return SCENES[id].instantiate()
