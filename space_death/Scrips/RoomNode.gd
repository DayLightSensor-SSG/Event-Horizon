class_name RoomNode
extends Node3D

# list of rooms or interactables we can reach from here
@export var connected_rooms: Array[RoomNode] = []
# true if this node is a thing you interact with instead of walking into
@export var is_interactable: bool = false
# id used to identify this interactable
@export var interact_id: String = ""
# text shown to tell the player what to type here
@export var interact_prompt: String = "Type [interact] to use."
# optional child or 3d point the camera should aim at
@export var interact_target: Node3D
# how high above the node position to look if there is no interact_target
@export var look_height_offset: float = 1.4

# saves the sorted neighbors so we do not have to sort every single frame
var _sorted_cache: Array[RoomNode] = []


func get_look_position() -> Vector3:
	# aim straight at the interact_target if one is set and in the scene tree
	if interact_target != null and interact_target.is_inside_tree():
		return interact_target.global_position
	# otherwise just look slightly up from this room node
	return global_position + Vector3(0.0, look_height_offset, 0.0)


func bearing_to(other: RoomNode) -> float:
	# get horizontal offset on the x/z plane
	var d: Vector3 = other.global_position - global_position
	# atan2(dx, -dz) makes 0 rad point toward -z (north) and increase clockwise
	return atan2(d.x, -d.z)


func get_sorted_neighbors() -> Array[RoomNode]:
	# only build the sorted list once unless the cache gets cleared
	if _sorted_cache.is_empty():
		for r: RoomNode in connected_rooms:
			# skip nulls, self links, nodes not in the tree, and duplicates
			if r != null and r != self and r.is_inside_tree() and not _sorted_cache.has(r):
				_sorted_cache.append(r)
		# sort neighbors clockwise around the y axis starting from north
		_sorted_cache.sort_custom(func(a: RoomNode, b: RoomNode) -> bool:
			var ba: float = fposmod(bearing_to(a), TAU)
			var bb: float = fposmod(bearing_to(b), TAU)
			# if two neighbors are at basically the same angle, put the closer one first
			if is_equal_approx(ba, bb):
				return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
			return ba < bb
		)
	return _sorted_cache


func invalidate_neighbor_cache() -> void:
	# wipe cached neighbors so get_sorted_neighbors recalculates next time
	_sorted_cache.clear()
