class_name RoomNode
extends Node3D

@export var connected_rooms: Array[RoomNode] = []
@export var is_interactable: bool = false
@export var interact_id: String = ""
@export var interact_prompt: String = "Type [interact] to use."
@export var interact_target: Node3D
@export var look_height_offset: float = 1.4

var _sorted_cache: Array[RoomNode] = []


func get_look_position() -> Vector3:
	if interact_target != null and interact_target.is_inside_tree():
		return interact_target.global_position
	return global_position + Vector3(0.0, look_height_offset, 0.0)


## Horizontal bearing to another room. 0 = -Z (north), increases clockwise.
func bearing_to(other: RoomNode) -> float:
	var d: Vector3 = other.global_position - global_position
	return atan2(d.x, -d.z)


## Neighbors ordered clockwise starting from north. Cached; treat as read-only.
func get_sorted_neighbors() -> Array[RoomNode]:
	if _sorted_cache.is_empty():
		for r: RoomNode in connected_rooms:
			if r != null and r != self and r.is_inside_tree() and not _sorted_cache.has(r):
				_sorted_cache.append(r)
		_sorted_cache.sort_custom(func(a: RoomNode, b: RoomNode) -> bool:
			var ba: float = fposmod(bearing_to(a), TAU)
			var bb: float = fposmod(bearing_to(b), TAU)
			if is_equal_approx(ba, bb):
				return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
			return ba < bb
		)
	return _sorted_cache


## Call if anchors move or connected_rooms changes at runtime.
func invalidate_neighbor_cache() -> void:
	_sorted_cache.clear()
