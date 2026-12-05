extends Node3D
class_name RoomNode

@export var connected_rooms: Array[RoomNode] = []
@export var spot_prefix: String = "spot"

var spots: Array[Node3D] = []

func _ready() -> void:
	refresh_spots()

func refresh_spots() -> void:
	spots.clear()
	for child: Node in get_children():
		if child is Node3D and not (child is MeshInstance3D):
			if spot_prefix.is_empty() or str(child.name).to_lower().begins_with(spot_prefix.to_lower()):
				spots.append(child as Node3D)

func get_spots() -> Array[Node3D]:
	if spots.is_empty():
		refresh_spots()
	return spots

func get_valid_neighbors() -> Array[RoomNode]:
	var valid: Array[RoomNode] = []
	for room: RoomNode in connected_rooms:
		if room != null and room != self and not valid.has(room):
			valid.append(room)
	return valid
