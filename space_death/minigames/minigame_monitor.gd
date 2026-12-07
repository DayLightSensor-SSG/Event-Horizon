@tool
class_name MinigameMonitor
extends Node3D

# emitted when the attached minigame finishes
signal task_finished(game_name: String, success: bool)

# all supported station screens and physical puzzle objects
enum Game { CRYO, BRIDGE, MAINTENANCE, MAIN, AIR_SCRUBBER, FUSE_BOX, LEVERS }

# chooses which minigame or quest board this monitor runs
@export var game: Game = Game.CRYO
# size of the 3d quad mesh used for screen-based games
@export var screen_size: Vector2 = Vector2(0.6, 0.45):
	set(value):
		screen_size = value
		_update_quad()
# pixel resolution of the subviewport feeding the 3d screen
@export var resolution: Vector2i = Vector2i(800, 600)
# text size used on the 3d screen
@export var font_size: int = 20
# max distance in meters for the player to be able to use this monitor
@export var use_distance: float = 3.0

# active minigame instance (or the quests manager for game.main)
var minigame: Minigame = null
# tracks whether this task has already been beaten
var completed: bool = false

# 3d display objects for screen-based games
var _quad: MeshInstance3D = null
var _viewport: SubViewport = null
var _screen: MinigameScreen = null
# cache of named 3d child parts controlled by physical minigames
var _parts: Dictionary = {}


func _ready() -> void:
	# register in group so TerminalCLI can find nearby monitors
	add_to_group("minigame_monitors")

	# physical objects do not spawn a 3d screen quad
	if is_physical():
		if not Engine.is_editor_hint():
			_create_minigame()
			minigame.screen_changed.connect(_apply_parts)
			_apply_parts()
		return

	# create a quad mesh to act as the screen surface in 3d space
	_quad = MeshInstance3D.new()
	_quad.mesh = QuadMesh.new()
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)
	_update_quad()

	# in the editor, show a simple green placeholder so placement is easy
	if Engine.is_editor_hint():
		var placeholder := StandardMaterial3D.new()
		placeholder.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		placeholder.albedo_color = Color(0.1, 0.9, 0.2)
		_quad.material_override = placeholder
		return

	_build_screen()


func is_physical() -> bool:
	# these three tasks represent physical objects in the room rather than screens
	return game == Game.AIR_SCRUBBER or game == Game.FUSE_BOX or game == Game.LEVERS


func _create_minigame() -> void:
	# instantiate the matching minigame class for the selected enum value
	match game:
		Game.CRYO:
			minigame = CryoMinigame.new()
		Game.BRIDGE:
			minigame = BridgeMinigame.new()
		Game.MAINTENANCE:
			minigame = MaintenanceMinigame.new()
		Game.AIR_SCRUBBER:
			minigame = AirScrubberMinigame.new()
		Game.FUSE_BOX:
			minigame = FuseBoxMinigame.new()
		Game.LEVERS:
			minigame = LeverMinigame.new()
		Game.MAIN:
			# main screen hooks into the global Quests autoload instead of a mini task
			minigame = _quests()
			if minigame == null:
				push_error("MinigameMonitor: no 'Quests' autoload found for the main screen.")
			return
	add_child(minigame)
	minigame.finished.connect(_on_minigame_finished)


func _build_screen() -> void:
	# create offscreen viewport that renders MinigameScreen onto a texture
	_viewport = SubViewport.new()
	_viewport.size = resolution
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_screen = MinigameScreen.new()
	_screen.font_size = font_size
	_viewport.add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_create_minigame()
	# main screen stays visible even when not actively focused by a command
	if game == Game.MAIN and minigame != null:
		_screen.show_minigame(minigame)

	# apply the viewport texture to the 3d quad with crisp nearest-neighbor filtering
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = _viewport.get_texture()
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.disable_fog = true
	_quad.material_override = material


func _update_quad() -> void:
	if _quad == null:
		return
	(_quad.mesh as QuadMesh).size = screen_size


func _quests() -> QuestManager:
	# fetch the Quests autoload node from /root
	return get_node_or_null("/root/Quests") as QuestManager


func _minigame_id() -> String:
	# map each game enum to the string id expected by QuestManager
	match game:
		Game.CRYO:
			return "cryo"
		Game.BRIDGE:
			return "navigation"
		Game.MAINTENANCE:
			return "wires"
		Game.AIR_SCRUBBER:
			return "airscrubber"
		Game.FUSE_BOX:
			return "fuses"
		Game.LEVERS:
			return "levers"
	return ""


func _apply_parts() -> void:
	# let physical minigames toggle visibility on matching child meshes of the parent model
	if not minigame.has_method("get_part_states"):
		return
	var states: Dictionary = minigame.call("get_part_states")
	for part_name: String in states:
		if not _parts.has(part_name):
			_parts[part_name] = get_parent().find_child(part_name, true, false)
		var part: Node3D = _parts[part_name] as Node3D
		if part != null:
			part.visible = states[part_name]


func can_start() -> bool:
	if minigame == null:
		return false
	if game == Game.MAIN:
		return true
	if completed:
		return false
	var quests: QuestManager = _quests()
	# allow starting if no quest manager exists or this minigame is the active quest objective
	return quests == null or quests.is_minigame_open(_minigame_id())


func get_lock_reason() -> String:
	if minigame == null:
		return "OFFLINE."
	if completed:
		return "TASK ALREADY COMPLETE."
	return "NO ACTIVE ORDER FOR THIS STATION. CHECK THE MAIN SCREEN."


func start_game() -> void:
	minigame.start()
	if _screen != null:
		_screen.show_minigame(minigame)


func stop_game() -> void:
	minigame.stop()
	# keep main screen and completed screens displaying their state
	if _screen != null and game != Game.MAIN and not completed:
		_screen.show_minigame(null)


func handle_command(text: String) -> String:
	return minigame.handle_command(text)


func get_commands() -> Array[String]:
	return minigame.get_commands()


func get_title() -> String:
	return minigame.get_title()


func _on_minigame_finished(success: bool) -> void:
	# mark completed and notify QuestManager when a task succeeds
	if success:
		completed = true
		var quests: QuestManager = _quests()
		if quests != null:
			quests.complete_minigame(_minigame_id())
	task_finished.emit(get_title(), success)
