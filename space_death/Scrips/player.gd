extends Node3D

@export var current_anchor: RoomNode

var neighbors: Array[RoomNode] = []
var selected_index: int = 0
var history: Array[RoomNode] = []

func _ready() -> void:
	if current_anchor != null:
		enter_anchor(current_anchor)

func enter_anchor(anchor: RoomNode, preferred_target: RoomNode = null) -> void:
	current_anchor = anchor
	global_position = anchor.global_position

	neighbors = anchor.get_valid_neighbors()
	if neighbors.is_empty():
		return

	neighbors.sort_custom(_sort_clockwise)

	if preferred_target != null and neighbors.has(preferred_target):
		selected_index = neighbors.find(preferred_target)
	else:
		selected_index = _get_closest_forward_index()

	snap_to_selected()

# --- Commands Called by the CLI ---

func cmd_move_forward() -> String:
	if neighbors.is_empty():
		print("ERR: NO PATH FORWARD.")
		return ""
	var target: RoomNode = neighbors[selected_index]
	history.append(current_anchor)
	if history.size() > 50:
		history.pop_front()
	enter_anchor(target)
	print("MOVED TO %s." % current_anchor.name)
	return ""

func cmd_step_back() -> String:
	if history.is_empty():
		print("ERR: NO PREVIOUS POSITION.")
		return ""
	var came_from: RoomNode = current_anchor
	var previous_anchor: RoomNode = history.pop_back()
	enter_anchor(previous_anchor, came_from)
	print("STEPPED BACK TO %s." % current_anchor.name)
	return ""

func cmd_turn_left() -> String:
	if neighbors.size() <= 1:
		return "There is nothing else to examine here."
	selected_index = posmod(selected_index - 1, neighbors.size())
	snap_to_selected()
	print("FACING %s." % neighbors[selected_index].name)
	return ""

func cmd_turn_right() -> String:
	if neighbors.size() <= 1:
		return "There is nothing else to examine here."
	selected_index = posmod(selected_index + 1, neighbors.size())
	snap_to_selected()
	print("FACING %s." % neighbors[selected_index].name)
	return ""

# --- Status Helpers for the CLI Display ---

func get_available_commands() -> Array[String]:
	var cmds: Array[String] = ["movef", "turnl", "turnr", "moveb"]
	return cmds

func get_status_line() -> String:
	var loc: String = str(current_anchor.name) if current_anchor else "UNKNOWN"
	var facing: String = str(neighbors[selected_index].name) if not neighbors.is_empty() else "NONE"
	return "LOC: %s  |  TARGET: %s" % [loc, facing]

# --- Spatial Math ---

func snap_to_selected() -> void:
	var target: RoomNode = neighbors[selected_index]
	var dir: Vector3 = target.global_position - global_position
	if dir.length_squared() < 0.0001:
		return
	if absf(dir.normalized().dot(Vector3.UP)) > 0.999:
		return
	look_at(target.global_position, Vector3.UP)

func _sort_clockwise(a: RoomNode, b: RoomNode) -> bool:
	var dir_a: Vector3 = a.global_position - current_anchor.global_position
	var dir_b: Vector3 = b.global_position - current_anchor.global_position
	return atan2(dir_a.x, -dir_a.z) < atan2(dir_b.x, -dir_b.z)

func _get_closest_forward_index() -> int:
	var forward: Vector3 = -global_transform.basis.z
	var best_index: int = 0
	var best_dot: float = -2.0
	for i: int in range(neighbors.size()):
		var dir: Vector3 = (neighbors[i].global_position - current_anchor.global_position).normalized()
		var dot: float = forward.dot(dir)
		if dot > best_dot:
			best_dot = dot
			best_index = i
	return best_index
