class_name Player
extends Node3D

# room node the player is currently standing at
@export var current_anchor: RoomNode
# optional neighbor to face right when the scene starts
@export var initial_facing: RoomNode
# camera height above the anchor's base position
@export var eye_height: float = 1.6
# duration in seconds for smooth move and turn tweens; 0 makes it instant
@export var transition_time: float = 0.15

# cap stored move history so it cannot grow endlessly
const MAX_HISTORY: int = 256

# clockwise-sorted neighbor list copied from the current anchor
var sorted_neighbors: Array[RoomNode] = []
# index into sorted_neighbors for what we are looking at
var facing_index: int = 0
# stack of previous rooms so move_back can retrace steps
var history: Array[RoomNode] = []
# current travel direction in radians where 0 is -z and clockwise is positive
var travel_heading: float = 0.0

# active tween handling position and rotation smoothing
var _tween: Tween


func _ready() -> void:
	# defer initial placement so all nodes in the scene are ready first
	call_deferred("_init_position")


func _init_position() -> void:
	if current_anchor == null or not current_anchor.is_inside_tree():
		return
	# snap immediately without recording history or animating on startup
	snap_to_anchor(current_anchor, false, false)
	# override facing if initial_facing is one of our neighbors
	if initial_facing != null:
		var idx: int = sorted_neighbors.find(initial_facing)
		if idx != -1:
			facing_index = idx
			_sync_heading_to_facing()
			_apply_facing_look(false)


func snap_to_anchor(target: RoomNode, record_history: bool = false, animate: bool = true) -> void:
	if target == null or not target.is_inside_tree():
		return
	var from: RoomNode = current_anchor
	# save previous room when stepping forward into a new room
	if record_history and from != null and from != target:
		history.append(from)
		if history.size() > MAX_HISTORY:
			history.pop_front()
	current_anchor = target
	sorted_neighbors = target.get_sorted_neighbors()
	# update heading from the room we just came from
	if from != null and from != target and from.is_inside_tree():
		travel_heading = from.bearing_to(target)
	facing_index = _best_facing_index(travel_heading, from)
	_apply_facing_look(animate)


func _best_facing_index(heading: float, exclude: RoomNode) -> int:
	var best: int = 0
	var best_score: float = INF
	for i: int in sorted_neighbors.size():
		var r: RoomNode = sorted_neighbors[i]
		# smaller angle difference means closer to our current travel direction
		var score: float = absf(angle_difference(heading, current_anchor.bearing_to(r)))
		# penalize facing back the way we came when other choices exist
		if r == exclude and sorted_neighbors.size() > 1:
			score += TAU
		# slightly deprioritize interactables so walking forward prefers paths
		if r.is_interactable:
			score += PI
		if score < best_score:
			best_score = score
			best = i
	return best


func _sync_heading_to_facing() -> void:
	# keep travel_heading aligned with whatever neighbor we just turned toward
	var target: RoomNode = get_facing_room()
	if target != null and current_anchor != null:
		travel_heading = current_anchor.bearing_to(target)


func get_facing_room() -> RoomNode:
	if sorted_neighbors.is_empty():
		return null
	# wrap facing_index safely into valid array bounds
	facing_index = posmod(facing_index, sorted_neighbors.size())
	return sorted_neighbors[facing_index]


func get_focused_interactable() -> RoomNode:
	# return the facing room only if it is flagged as interactable
	var target: RoomNode = get_facing_room()
	if target != null and target.is_interactable:
		return target
	return null


func _apply_facing_look(animate: bool = true) -> void:
	if not is_inside_tree() or current_anchor == null:
		return
	var eye: Vector3 = current_anchor.global_position + Vector3(0.0, eye_height, 0.0)
	var yaw: float = rotation.y
	var pitch: float = 0.0
	var target: RoomNode = get_facing_room()
	if target != null:
		var aim: Vector2 = _compute_aim(eye, target)
		yaw = aim.x
		pitch = aim.y
	_animate_to(eye, yaw, pitch, animate)


func _compute_aim(eye: Vector3, target: RoomNode) -> Vector2:
	# negate bearing because rotating around +y in godot turns counter-clockwise
	var yaw: float = -current_anchor.bearing_to(target)
	var pitch: float = 0.0
	# tilt toward the exact 3d look point when facing an interactable
	if target.is_interactable:
		var d: Vector3 = target.get_look_position() - eye
		var flat: float = Vector2(d.x, d.z).length()
		if flat > 0.001:
			yaw = -atan2(d.x, -d.z)
		pitch = atan2(d.y, flat)
	return Vector2(yaw, pitch)


func _animate_to(pos: Vector3, yaw: float, pitch: float, animate: bool) -> void:
	# stop any previous tween so overlapping moves or turns do not fight
	if _tween != null and _tween.is_valid():
		_tween.kill()
	pitch = clampf(pitch, -1.4, 1.4)
	# keep roll locked to zero so the camera stays upright
	rotation.z = 0.0
	if not animate or transition_time <= 0.0:
		global_position = pos
		rotation.y = yaw
		rotation.x = pitch
		return
	var target_yaw: float = lerp_angle(rotation.y, yaw, 1.0)
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.set_trans(Tween.TRANS_SINE)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "global_position", pos, transition_time)
	_tween.tween_property(self, "rotation:y", target_yaw, transition_time)
	_tween.tween_property(self, "rotation:x", pitch, transition_time)
	# wrap yaw back into [-pi, pi] after tweening
	_tween.chain().tween_callback(func() -> void: rotation.y = wrapf(rotation.y, -PI, PI))


func turn_left() -> bool:
	if sorted_neighbors.is_empty():
		return false
	# step backward through clockwise-sorted neighbors to turn left
	facing_index = posmod(facing_index - 1, sorted_neighbors.size())
	_sync_heading_to_facing()
	_apply_facing_look()
	return true


func turn_right() -> bool:
	if sorted_neighbors.is_empty():
		return false
	# step forward through clockwise-sorted neighbors to turn right
	facing_index = posmod(facing_index + 1, sorted_neighbors.size())
	_sync_heading_to_facing()
	_apply_facing_look()
	return true


func move_forward() -> bool:
	var target: RoomNode = get_facing_room()
	# cannot walk directly into an interactable node
	if target == null or target.is_interactable:
		return false
	snap_to_anchor(target, true)
	return true


func move_back() -> bool:
	# pop valid previous anchors from history until one is usable
	while not history.is_empty():
		var prev: RoomNode = history.pop_back()
		if prev != null and prev.is_inside_tree() and prev != current_anchor:
			snap_to_anchor(prev, false)
			return true
	return false


func get_status_line() -> String:
	if current_anchor == null:
		return "LOC: NONE (SET current_anchor IN INSPECTOR)"
	var loc: String = str(current_anchor.name).to_upper()
	var facing: RoomNode = get_facing_room()
	var aim: String = str(facing.name).to_upper() if facing != null else "NO LINKS"
	return "LOC: %s // AIM: %s (%d)" % [loc, aim, sorted_neighbors.size()]


func get_available_commands() -> Array[String]:
	var cmds: Array[String] = []
	var facing: RoomNode = get_facing_room()
	if facing != null and not facing.is_interactable:
		cmds.append("movef")
	if sorted_neighbors.size() > 1:
		cmds.append("turnl")
		cmds.append("turnr")
	if not history.is_empty():
		cmds.append("moveb")
	if get_focused_interactable() != null:
		cmds.append("interact")
	cmds.append("save")
	cmds.append("load")
	return cmds


func cmd_move_forward() -> String:
	if current_anchor == null:
		return "ERR: NO current_anchor ON PLAYER."
	if sorted_neighbors.is_empty():
		return "ERR: %s HAS 0 connected_rooms." % str(current_anchor.name).to_upper()
	if get_focused_interactable() != null:
		return "TARGET AHEAD: TYPE [interact]."
	return "MOVED FORWARD." if move_forward() else "PATH BLOCKED."


func cmd_turn_left() -> String:
	if sorted_neighbors.is_empty():
		return "CANNOT TURN: 0 NEIGHBORS ON %s." % (str(current_anchor.name).to_upper() if current_anchor != null else "PLAYER")
	return "TURNED LEFT." if turn_left() else "CANNOT TURN LEFT."


func cmd_turn_right() -> String:
	if sorted_neighbors.is_empty():
		return "CANNOT TURN: 0 NEIGHBORS ON %s." % (str(current_anchor.name).to_upper() if current_anchor != null else "PLAYER")
	return "TURNED RIGHT." if turn_right() else "CANNOT TURN RIGHT."


func cmd_step_back() -> String:
	return "MOVED BACK." if move_back() else "NO PREVIOUS ANCHOR IN HISTORY."
