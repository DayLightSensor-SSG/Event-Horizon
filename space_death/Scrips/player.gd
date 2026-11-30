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
	print("AT: ", anchor.name, " | Neighbors: ", neighbors.map(func(n): return n.name))

	if neighbors.is_empty():
		return

	neighbors.sort_custom(_sort_clockwise)

	if preferred_target != null and neighbors.has(preferred_target):
		selected_index = neighbors.find(preferred_target)
	else:
		selected_index = _get_closest_forward_index()

	snap_to_selected()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.is_pressed() and not event.is_echo()):
		return

	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode

	if key == KEY_S:
		if history.is_empty():
			print("S -> No previous anchor yet")
		else:
			var came_from := current_anchor
			var previous_anchor: RoomNode = history.pop_back()
			print("S -> Back to: ", previous_anchor.name)
			enter_anchor(previous_anchor, came_from)
		return

	if neighbors.is_empty():
		return

	if key == KEY_D:
		selected_index = posmod(selected_index + 1, neighbors.size())
		snap_to_selected()
		print("D -> Facing: ", neighbors[selected_index].name)

	elif key == KEY_A:
		selected_index = posmod(selected_index - 1, neighbors.size())
		snap_to_selected()
		print("A -> Facing: ", neighbors[selected_index].name)

	elif key == KEY_W:
		var target := neighbors[selected_index]
		print("W -> Moving to: ", target.name)
		history.append(current_anchor)
		if history.size() > 50:
			history.pop_front()
		enter_anchor(target)

func snap_to_selected() -> void:
	var target := neighbors[selected_index]
	var dir := target.global_position - global_position
	if dir.length_squared() < 0.0001:
		return
	if absf(dir.normalized().dot(Vector3.UP)) > 0.999:
		return
	look_at(target.global_position, Vector3.UP)

func _sort_clockwise(a: RoomNode, b: RoomNode) -> bool:
	var dir_a := a.global_position - current_anchor.global_position
	var dir_b := b.global_position - current_anchor.global_position
	return atan2(dir_a.x, -dir_a.z) < atan2(dir_b.x, -dir_b.z)

func _get_closest_forward_index() -> int:
	var forward := -global_transform.basis.z
	var best_index := 0
	var best_dot := -2.0

	for i in range(neighbors.size()):
		var dir := (neighbors[i].global_position - current_anchor.global_position).normalized()
		var dot := forward.dot(dir)
		if dot > best_dot:
			best_dot = dot
			best_index = i

	return best_index
