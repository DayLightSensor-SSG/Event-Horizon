class_name Player
extends Node3D

## Snap-between-anchors first-person controller.
## Heading is tracked as state, so every move arrives facing the direction
## you'd expect (continuing straight) instead of an arbitrary neighbor.

@export var current_anchor: RoomNode
## Optional: which neighbor to face when the game starts.
@export var initial_facing: RoomNode
@export var eye_height: float = 1.6
## Seconds for move/turn easing. 0 = fully instant.
@export var transition_time: float = 0.15

const MAX_HISTORY: int = 256

var sorted_neighbors: Array[RoomNode] = []  # read-only; owned by RoomNode's cache
var facing_index: int = 0
var history: Array[RoomNode] = []
## Bearing in radians. 0 = -Z (north), increases clockwise.
var travel_heading: float = 0.0

var _tween: Tween


func _ready() -> void:
	call_deferred("_init_position")


func _init_position() -> void:
	if current_anchor == null or not current_anchor.is_inside_tree():
		return
	snap_to_anchor(current_anchor, false, false)
	if initial_facing != null:
		var idx: int = sorted_neighbors.find(initial_facing)
		if idx != -1:
			facing_index = idx
			_sync_heading_to_facing()
			_apply_facing_look(false)


# --- Core movement ----------------------------------------------------------

func snap_to_anchor(target: RoomNode, record_history: bool = false, animate: bool = true) -> void:
	if target == null or not target.is_inside_tree():
		return
	var from: RoomNode = current_anchor
	if record_history and from != null and from != target:
		history.append(from)
		if history.size() > MAX_HISTORY:
			history.pop_front()
	current_anchor = target
	sorted_neighbors = target.get_sorted_neighbors()
	if from != null and from != target and from.is_inside_tree():
		travel_heading = from.bearing_to(target)
	facing_index = _best_facing_index(travel_heading, from)
	_apply_facing_look(animate)


## Pick the neighbor that best continues the direction of travel.
func _best_facing_index(heading: float, exclude: RoomNode) -> int:
	var best: int = 0
	var best_score: float = INF
	for i: int in sorted_neighbors.size():
		var r: RoomNode = sorted_neighbors[i]
		var score: float = absf(angle_difference(heading, current_anchor.bearing_to(r)))
		if r == exclude and sorted_neighbors.size() > 1:
			score += TAU  # last resort: don't arrive staring backwards
		if r.is_interactable:
			score += PI   # prefer walkable neighbors
		if score < best_score:
			best_score = score
			best = i
	return best


func _sync_heading_to_facing() -> void:
	var target: RoomNode = get_facing_room()
	if target != null and current_anchor != null:
		travel_heading = current_anchor.bearing_to(target)


func get_facing_room() -> RoomNode:
	if sorted_neighbors.is_empty():
		return null
	facing_index = posmod(facing_index, sorted_neighbors.size())
	return sorted_neighbors[facing_index]


func get_focused_interactable() -> RoomNode:
	var target: RoomNode = get_facing_room()
	if target != null and target.is_interactable:
		return target
	return null


# --- Look / animation -------------------------------------------------------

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


## Returns Vector2(yaw, pitch). Walkable rooms keep the horizon level;
## interactables tilt toward their look position.
func _compute_aim(eye: Vector3, target: RoomNode) -> Vector2:
	var yaw: float = -current_anchor.bearing_to(target)
	var pitch: float = 0.0
	if target.is_interactable:
		var d: Vector3 = target.get_look_position() - eye
		var flat: float = Vector2(d.x, d.z).length()
		if flat > 0.001:
			yaw = -atan2(d.x, -d.z)
		pitch = atan2(d.y, flat)
	return Vector2(yaw, pitch)


func _animate_to(pos: Vector3, yaw: float, pitch: float, animate: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	pitch = clampf(pitch, -1.4, 1.4)
	rotation.z = 0.0  # never roll the camera
	if not animate or transition_time <= 0.0:
		global_position = pos
		rotation.y = yaw
		rotation.x = pitch
		return
	var target_yaw: float = lerp_angle(rotation.y, yaw, 1.0)  # shortest path
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.set_trans(Tween.TRANS_SINE)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "global_position", pos, transition_time)
	_tween.tween_property(self, "rotation:y", target_yaw, transition_time)
	_tween.tween_property(self, "rotation:x", pitch, transition_time)
	_tween.chain().tween_callback(func() -> void: rotation.y = wrapf(rotation.y, -PI, PI))


# --- Actions ----------------------------------------------------------------

func turn_left() -> bool:
	if sorted_neighbors.is_empty():
		return false
	facing_index = posmod(facing_index - 1, sorted_neighbors.size())
	_sync_heading_to_facing()
	_apply_facing_look()
	return true


func turn_right() -> bool:
	if sorted_neighbors.is_empty():
		return false
	facing_index = posmod(facing_index + 1, sorted_neighbors.size())
	_sync_heading_to_facing()
	_apply_facing_look()
	return true


func move_forward() -> bool:
	var target: RoomNode = get_facing_room()
	if target == null or target.is_interactable:
		return false
	snap_to_anchor(target, true)
	return true


func move_back() -> bool:
	while not history.is_empty():
		var prev: RoomNode = history.pop_back()
		if prev != null and prev.is_inside_tree() and prev != current_anchor:
			snap_to_anchor(prev, false)
			return true
	return false


# --- UI / command helpers ---------------------------------------------------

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
