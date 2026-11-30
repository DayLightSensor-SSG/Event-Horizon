extends Marker3D
class_name RoomNode

# Keep this exact name so your existing Inspector assignments stay intact
@export var connected_rooms: Array[RoomNode] = []

func get_valid_neighbors() -> Array[RoomNode]:
	var valid: Array[RoomNode] = []
	for room in connected_rooms:
		if room != null and room != self and not valid.has(room):
			valid.append(room)
	return valid
