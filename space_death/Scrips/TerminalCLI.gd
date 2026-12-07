extends CanvasLayer

# lets other scripts listen for when a screen minigame finishes
signal task_finished(game_name: String, success: bool)

# file path where slot 1 save data is stored
const SAVE_PATH: String = "user://babinga_save.cfg"
# max number of lines shown in the terminal log at once
const MAX_LOG_LINES: int = 8

# reference to the player node in the scene
@export var player: Node3D
# optional camera override; falls back to the active camera if left empty
@export var camera: Camera3D
# shifts the 3d camera frustum so the bottom footer does not block the view
@export var keep_view_above_footer: bool = true
# base font size for the terminal ui
@export var font_size: int = 16
# number of text lines the bottom terminal panel should fit
@export var footer_lines: int = 8
# font size for full-view screen minigames
@export var minigame_font_size: int = 18
# font size for the smaller corner task panel on physical objects
@export var task_font_size: int = 16

@export_group("Audio")
# sound played on normal key presses
@export var key_tak_stream: AudioStream
# volume in decibels for key_tak_stream
@export var key_tak_db: float = -10.0
# random pitch variation amount around 1.0 for keystrokes
@export_range(0.0, 0.35, 0.01) var key_pitch_jitter: float = 0.08

# sound played when pressing enter
@export var enter_beep_stream: AudioStream
# volume in decibels for enter_beep_stream
@export var enter_beep_db: float = -6.0
# random pitch variation amount around 1.0 for enter beeps
@export_range(0.0, 0.35, 0.01) var enter_pitch_jitter: float = 0.05

# sound played when moving or turning
@export var footstep_stream: AudioStream
# volume in decibels for footstep_stream
@export var footstep_db: float = -8.0
# random pitch variation amount around 1.0 for footsteps
@export_range(0.0, 0.35, 0.01) var footstep_pitch_jitter: float = 0.1

# looping background ambience track
@export var ambience_stream: AudioStream
# target volume in decibels after fading in
@export var ambience_db: float = -14.0
# how many seconds it takes to fade ambience up from quiet
@export var ambience_fade_seconds: float = 3.0

# bright green text color for the retro terminal look
const PHOSPHOR_GREEN := Color(0.2, 1.0, 0.25, 1.0)
# darker green for secondary status text
const DIM_GREEN := Color(0.12, 0.65, 0.16, 1.0)
# near-black background tint for crt panels
const CRT_BLACK := Color(0.01, 0.03, 0.01, 1.0)

# ui control references found inside the scene
var footer_panel: PanelContainer
var status_label: Label
var options_label: Label
var log_box: RichTextLabel
var prompt_label: Label
var command_input: LineEdit

# keeps the recent terminal lines in order
var log_lines: PackedStringArray = PackedStringArray()

# points to whichever minigame monitor we are currently zoomed into or using
var active_monitor: MinigameMonitor = null
# panel covering the area above the footer for screen-based minigames
var minigame_view: PanelContainer
# screen label that renders the active minigame text
var minigame_screen: MinigameScreen
# top-right panel used for physical object tasks so you can still see the 3d object
var task_panel: PanelContainer
# screen label inside the top-right physical task panel
var task_screen: MinigameScreen

# cached camera and its original aspect mode so we can adjust frustum cleanly
var _cam: Camera3D = null
var _cam_orig_keep: int = 0

# audio players created at runtime for each sound type
var _key_player: AudioStreamPlayer
var _enter_player: AudioStreamPlayer
var _footstep_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
# tween used to smoothly fade ambience volume in
var _ambience_tween: Tween


func _ready() -> void:
	# grab all expected ui nodes first
	_bind_ui_nodes()
	if not _has_ui_ready():
		push_error("TerminalCLI: Missing UI nodes under CanvasLayer. Check FooterPanel, StatusLabel, OptionsLabel, LogBox, PromptLabel, CommandInput.")
		return

	# set up audio players, styling, and minigame panels
	_setup_audio_players()
	_apply_retro_style()
	_build_minigame_view()

	# hook up command submission and keep focus locked onto command_input
	command_input.text_submitted.connect(_on_command_submitted)
	command_input.focus_exited.connect(_refocus_input)

	# update camera framing and minigame panel size whenever layout or window changes
	footer_panel.resized.connect(_fit_camera_above_footer)
	footer_panel.resized.connect(_sync_minigame_view)
	get_viewport().size_changed.connect(_fit_camera_above_footer)
	call_deferred("_fit_camera_above_footer")

	var win: Window = get_window()
	if win != null:
		win.focus_entered.connect(_refocus_input)

	# wait one frame so player setup finishes before printing initial status
	call_deferred("_boot_terminal")


func _setup_audio_players() -> void:
	# create keystroke sound player
	_key_player = AudioStreamPlayer.new()
	_key_player.name = "KeyTakPlayer"
	_key_player.stream = key_tak_stream
	_key_player.volume_db = key_tak_db
	add_child(_key_player)

	# create enter key sound player
	_enter_player = AudioStreamPlayer.new()
	_enter_player.name = "EnterBeepPlayer"
	_enter_player.stream = enter_beep_stream
	_enter_player.volume_db = enter_beep_db
	add_child(_enter_player)

	# create footstep sound player
	_footstep_player = AudioStreamPlayer.new()
	_footstep_player.name = "FootstepPlayer"
	_footstep_player.stream = footstep_stream
	_footstep_player.volume_db = footstep_db
	add_child(_footstep_player)

	# create ambience player starting low so it can fade in smoothly
	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbiencePlayer"
	_ambience_player.stream = ambience_stream
	_ambience_player.volume_db = -40.0
	add_child(_ambience_player)

	_start_ambience_fade()


func _start_ambience_fade() -> void:
	# do nothing if there is no ambience audio assigned
	if _ambience_player == null or _ambience_player.stream == null:
		return

	# enable looping across common audio stream formats when possible
	if _ambience_player.stream is AudioStreamWAV:
		(_ambience_player.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	elif _ambience_player.stream is AudioStreamOggVorbis:
		(_ambience_player.stream as AudioStreamOggVorbis).loop = true
	elif _ambience_player.stream is AudioStreamMP3:
		(_ambience_player.stream as AudioStreamMP3).loop = true

	# start playback quietly and tween volume up to ambience_db
	_ambience_player.pitch_scale = 1.0
	_ambience_player.volume_db = -40.0
	_ambience_player.play()

	if _ambience_tween != null and _ambience_tween.is_valid():
		_ambience_tween.kill()

	var fade_dur: float = maxf(0.05, ambience_fade_seconds)
	_ambience_tween = create_tween()
	_ambience_tween.set_trans(Tween.TRANS_SINE)
	_ambience_tween.set_ease(Tween.EASE_OUT)
	_ambience_tween.tween_property(_ambience_player, "volume_db", ambience_db, fade_dur)


func _play_key_tak() -> void:
	if _key_player == null or _key_player.stream == null:
		return
	_key_player.volume_db = key_tak_db
	# slight random pitch offset so repeated typing sounds less robotic
	_key_player.pitch_scale = 1.0 + randf_range(-key_pitch_jitter, key_pitch_jitter)
	_key_player.play()


func _play_enter_beep() -> void:
	if _enter_player == null or _enter_player.stream == null:
		return
	_enter_player.volume_db = enter_beep_db
	# slight pitch jitter on enter to keep it lively
	_enter_player.pitch_scale = 1.0 + randf_range(-enter_pitch_jitter, enter_pitch_jitter)
	_enter_player.play()


func _play_footstep() -> void:
	if _footstep_player == null or _footstep_player.stream == null:
		return
	_footstep_player.volume_db = footstep_db
	# randomize footstep pitch a little each step or turn
	_footstep_player.pitch_scale = 1.0 + randf_range(-footstep_pitch_jitter, footstep_pitch_jitter)
	_footstep_player.play()


func _bind_ui_nodes() -> void:
	# search recursively for each named ui control
	footer_panel = find_child("FooterPanel", true, false) as PanelContainer
	status_label = find_child("StatusLabel", true, false) as Label
	options_label = find_child("OptionsLabel", true, false) as Label
	log_box = find_child("LogBox", true, false) as RichTextLabel
	prompt_label = find_child("PromptLabel", true, false) as Label
	command_input = find_child("CommandInput", true, false) as LineEdit


func _has_ui_ready() -> bool:
	# make sure every required ui node was found
	return (
		footer_panel != null
		and status_label != null
		and options_label != null
		and log_box != null
		and prompt_label != null
		and command_input != null
	)


func _input(event: InputEvent) -> void:
	if command_input == null or not is_inside_tree():
		return
	# ignore held-down key repeats; trigger once per fresh key press
	if event is InputEventKey and event.is_pressed() and not event.echo:
		if not command_input.has_focus():
			command_input.editable = true
			command_input.grab_focus()
		# play enter beep on enter keys, otherwise play the keyboard tak sound
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_play_enter_beep()
		else:
			_play_key_tak()


func _boot_terminal() -> void:
	_log("SYS_NAV v0.94 READY. TYPE A COMMAND AND PRESS ENTER.")
	if player == null:
		_log("WARN: ASSIGN PLAYER NODE IN TERMINALCLI INSPECTOR.")
	_refresh_display()
	_fit_camera_above_footer()
	_focus_command_input()


func _refocus_input() -> void:
	# defer focus grab so godot finishes its current focus transition first
	if is_inside_tree():
		call_deferred("_focus_command_input")


func _focus_command_input() -> void:
	if not is_inside_tree() or command_input == null:
		return
	command_input.editable = true
	command_input.grab_focus()
	if command_input.has_method("edit"):
		command_input.call("edit")


func _footer_height() -> int:
	# estimate pixel height needed for footer_lines plus padding
	var line_height: int = font_size + 4
	return (line_height * footer_lines) + 16


func _fit_camera_above_footer() -> void:
	if not keep_view_above_footer or footer_panel == null or not is_inside_tree():
		return
	var cam: Camera3D = camera if camera != null else get_viewport().get_camera_3d()
	if cam == null:
		return
	# remember original aspect mode the first time we see this camera
	if cam != _cam:
		_cam = cam
		_cam_orig_keep = cam.keep_aspect
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	# calculate how much vertical screen space remains above the footer
	var footer_h: float = clampf(maxf(footer_panel.size.y, float(_footer_height())), 0.0, vp.y * 0.9)
	var visible_h: float = vp.y - footer_h
	var v: float = visible_h / vp.y
	var half: float = tan(deg_to_rad(cam.fov) * 0.5)
	var height_vis: float
	if _cam_orig_keep == Camera3D.KEEP_WIDTH:
		height_vis = 2.0 * cam.near * half * visible_h / vp.x
	else:
		height_vis = 2.0 * cam.near * half
	# switch to frustum projection and offset vertically so the scene sits cleanly above the footer
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = height_vis / v
	cam.frustum_offset = Vector2(0.0, 0.5 * height_vis * (1.0 - 1.0 / v))


func _apply_retro_style() -> void:
	# configure a crisp monospace system font with anti-aliasing off
	var retro_font: SystemFont = SystemFont.new()
	retro_font.font_names = PackedStringArray(["Consolas", "Courier New", "Liberation Mono", "Monospace"])
	retro_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	retro_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	# anchor footer_panel along the bottom edge of the screen
	var footer_height: int = _footer_height()
	footer_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer_panel.anchor_left = 0.0
	footer_panel.anchor_right = 1.0
	footer_panel.anchor_top = 1.0
	footer_panel.anchor_bottom = 1.0
	footer_panel.offset_left = 0.0
	footer_panel.offset_right = 0.0
	footer_panel.offset_top = -float(footer_height)
	footer_panel.offset_bottom = 0.0
	footer_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	footer_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	footer_panel.custom_minimum_size = Vector2.ZERO

	# dark background with a glowing green top border
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = CRT_BLACK
	panel_style.border_width_top = 2
	panel_style.border_color = PHOSPHOR_GREEN
	panel_style.content_margin_left = 10
	panel_style.content_margin_right = 10
	panel_style.content_margin_top = 6
	panel_style.content_margin_bottom = 6
	footer_panel.add_theme_stylebox_override("panel", panel_style)

	# apply font and size to labels
	for ctrl: Label in [status_label, options_label, prompt_label]:
		ctrl.add_theme_font_override("font", retro_font)
		ctrl.add_theme_font_size_override("font_size", font_size)

	status_label.add_theme_color_override("font_color", DIM_GREEN)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	options_label.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	options_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_label.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	prompt_label.text = "> "

	# configure log box as plain monospace text without scrollbars
	log_box.bbcode_enabled = false
	log_box.scroll_following = true
	log_box.scroll_active = false
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.add_theme_font_override("normal_font", retro_font)
	log_box.add_theme_font_size_override("normal_font_size", font_size)
	log_box.add_theme_color_override("default_color", PHOSPHOR_GREEN)

	# prevent non-input controls from stealing focus or blocking clicks
	for ctrl: Control in [footer_panel, status_label, options_label, log_box, prompt_label]:
		ctrl.focus_mode = Control.FOCUS_NONE
		ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# transparent box styles so command_input blends into the terminal line
	var empty_style: StyleBoxEmpty = StyleBoxEmpty.new()
	command_input.add_theme_stylebox_override("normal", empty_style)
	command_input.add_theme_stylebox_override("focus", empty_style)
	command_input.add_theme_font_override("font", retro_font)
	command_input.add_theme_font_size_override("font_size", font_size)
	command_input.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	command_input.add_theme_color_override("caret_color", PHOSPHOR_GREEN)
	command_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	command_input.editable = true
	command_input.caret_blink = true
	command_input.caret_force_displayed = true
	command_input.focus_mode = Control.FOCUS_ALL
	command_input.set("keep_editing_on_text_submit", true)

	# loop focus neighbors back onto command_input itself so arrow/tab keys do not escape it
	var self_path: NodePath = command_input.get_path()
	command_input.focus_next = self_path
	command_input.focus_previous = self_path
	command_input.focus_neighbor_left = self_path
	command_input.focus_neighbor_right = self_path
	command_input.focus_neighbor_top = self_path
	command_input.focus_neighbor_bottom = self_path


func _build_minigame_view() -> void:
	# full-area overlay above the footer for screen minigames
	minigame_view = PanelContainer.new()
	var view_style: StyleBoxFlat = StyleBoxFlat.new()
	view_style.bg_color = CRT_BLACK
	minigame_view.add_theme_stylebox_override("panel", view_style)
	minigame_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minigame_view.focus_mode = Control.FOCUS_NONE
	add_child(minigame_view)

	minigame_view.anchor_left = 0.0
	minigame_view.anchor_right = 1.0
	minigame_view.anchor_top = 0.0
	minigame_view.anchor_bottom = 1.0
	minigame_view.offset_left = 0.0
	minigame_view.offset_right = 0.0
	minigame_view.offset_top = 0.0
	minigame_view.offset_bottom = -float(_footer_height())

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minigame_view.add_child(center)

	minigame_screen = MinigameScreen.new()
	minigame_screen.font_size = minigame_font_size
	center.add_child(minigame_screen)

	minigame_view.visible = false

	# compact top-right panel for physical tasks so the 3d model stays visible
	task_panel = PanelContainer.new()
	var task_style: StyleBoxFlat = StyleBoxFlat.new()
	task_style.bg_color = CRT_BLACK
	task_style.border_color = PHOSPHOR_GREEN
	task_style.set_border_width_all(2)
	task_panel.add_theme_stylebox_override("panel", task_style)
	task_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	task_panel.focus_mode = Control.FOCUS_NONE
	add_child(task_panel)

	task_panel.anchor_left = 1.0
	task_panel.anchor_right = 1.0
	task_panel.anchor_top = 0.0
	task_panel.anchor_bottom = 0.0
	task_panel.offset_left = -16.0
	task_panel.offset_right = -16.0
	task_panel.offset_top = 16.0
	task_panel.offset_bottom = 16.0
	task_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	task_panel.grow_vertical = Control.GROW_DIRECTION_END

	task_screen = MinigameScreen.new()
	task_screen.font_size = task_font_size
	task_panel.add_child(task_screen)

	task_panel.visible = false


func _sync_minigame_view() -> void:
	# match the bottom edge of minigame_view to the top of footer_panel
	if minigame_view == null or footer_panel == null:
		return
	minigame_view.offset_bottom = -maxf(footer_panel.size.y, float(_footer_height()))


func _show_minigame(monitor: MinigameMonitor) -> void:
	# pick corner panel for physical objects or full overlay for screens
	if monitor.is_physical():
		task_screen.show_minigame(monitor.minigame)
		task_panel.visible = true
	else:
		minigame_screen.show_minigame(monitor.minigame)
		minigame_view.visible = true


func _hide_minigame() -> void:
	# clear and hide both minigame ui containers
	minigame_screen.show_minigame(null)
	minigame_view.visible = false
	task_screen.show_minigame(null)
	task_panel.visible = false


func _on_command_submitted(raw_text: String) -> void:
	var typed: String = raw_text.strip_edges()
	var cmd: String = typed.to_lower()
	command_input.clear()

	if not typed.is_empty():
		if active_monitor != null:
			# forward exact casing into the active minigame
			_log("> " + typed)
			_handle_minigame_command(typed)
		else:
			# handle normal navigation/system commands in lowercase
			_log("> " + cmd)
			var response: String = _execute_command(cmd)
			if not response.is_empty():
				_log(response)
		_refresh_display()

	# re-grab focus immediately, next frame, and after a tiny timer so typing never drops
	_focus_command_input()
	call_deferred("_focus_command_input")
	if get_tree() != null:
		get_tree().create_timer(0.02).timeout.connect(_focus_command_input, CONNECT_ONE_SHOT)


func _execute_command(cmd: String) -> String:
	if player == null:
		return "ERR: PLAYER NODE NOT LINKED TO TERMINAL."

	match cmd:
		"movef":
			if player.has_method("cmd_move_forward"):
				var res: String = str(player.call("cmd_move_forward"))
				if res.begins_with("MOVED"):
					_play_footstep()
				return res
			if player.has_method("move_forward"):
				if bool(player.call("move_forward")):
					_play_footstep()
					return "MOVED FORWARD."
				return "PATH BLOCKED."
			return "ERR: move_forward MISSING."
		"turnl":
			if player.has_method("cmd_turn_left"):
				var res: String = str(player.call("cmd_turn_left"))
				if res.begins_with("TURNED"):
					_play_footstep()
				return res
			if player.has_method("turn_left"):
				if bool(player.call("turn_left")):
					_play_footstep()
					return "TURNED LEFT."
				return "CANNOT TURN LEFT."
			return "ERR: turn_left MISSING."
		"turnr":
			if player.has_method("cmd_turn_right"):
				var res: String = str(player.call("cmd_turn_right"))
				if res.begins_with("TURNED"):
					_play_footstep()
				return res
			if player.has_method("turn_right"):
				if bool(player.call("turn_right")):
					_play_footstep()
					return "TURNED RIGHT."
				return "CANNOT TURN RIGHT."
			return "ERR: turn_right MISSING."
		"moveb":
			if player.has_method("cmd_step_back"):
				var res: String = str(player.call("cmd_step_back"))
				if res.begins_with("MOVED"):
					_play_footstep()
				return res
			if player.has_method("move_back"):
				if bool(player.call("move_back")):
					_play_footstep()
					return "MOVED BACK."
				return "CANNOT MOVE BACK."
			return "ERR: move_back MISSING."
		"use", "talk", "talk to screen":
			return _start_nearby_minigame()
		"save":
			return _save_slot_1()
		"load":
			return _load_slot_1()
		"help":
			return "COMMANDS: [movef]  [turnl]  [turnr]  [moveb]  [use]  [save]  [load]"
		_:
			return "SYNTAX ERROR: UNKNOWN OR UNAVAILABLE COMMAND: " + cmd


func _handle_minigame_command(typed: String) -> void:
	# exit the active minigame cleanly when typing quit
	if typed.to_lower() == "quit":
		active_monitor.stop_game()
		active_monitor = null
		_hide_minigame()
		_log("DISCONNECTED.")
		return
	var reply: String = active_monitor.handle_command(typed)
	if not reply.is_empty():
		_log(reply)


func _start_nearby_minigame() -> String:
	var monitor: MinigameMonitor = _find_nearby_monitor()
	if monitor == null:
		return "NO SCREEN IN RANGE."
	if not monitor.can_start():
		return monitor.get_lock_reason()
	active_monitor = monitor
	# connect once to task_finished so we get notified when the task ends
	if not monitor.task_finished.is_connected(_on_task_finished):
		monitor.task_finished.connect(_on_task_finished)
	monitor.start_game()
	_show_minigame(monitor)
	return "LINKED: " + monitor.get_title() + ". TYPE 'quit' TO DISCONNECT."


func _player_reference_position() -> Vector3:
	# measure reach from the target anchor at eye height rather than a mid-tween camera position
	var anchor: Node3D = player.get("current_anchor") as Node3D
	if anchor != null and anchor.is_inside_tree():
		var eye_h: float = 0.0
		var raw_eye: Variant = player.get("eye_height")
		if raw_eye != null:
			eye_h = float(raw_eye)
		return anchor.global_position + Vector3(0.0, eye_h, 0.0)
	return player.global_position


func _find_nearby_monitor() -> MinigameMonitor:
	if player == null or not player.is_inside_tree():
		return null
	var origin: Vector3 = _player_reference_position()
	var nearest: MinigameMonitor = null
	var best: float = INF
	# check all monitors in the group and pick the closest one within use_distance
	for node: Node in get_tree().get_nodes_in_group("minigame_monitors"):
		var monitor: MinigameMonitor = node as MinigameMonitor
		if monitor == null:
			continue
		var distance: float = origin.distance_to(monitor.global_position)
		if distance <= monitor.use_distance and distance < best:
			best = distance
			nearest = monitor
	return nearest


func _on_task_finished(game_name: String, success: bool) -> void:
	# defer log and ui updates so they appear right after the command response
	if success:
		call_deferred("_log", "[ TASK COMPLETE - TYPE 'quit', THEN REPORT TO THE MAIN SCREEN ]")
	else:
		call_deferred("_log", "[ TASK FAILED - TYPE 'retry' TO TRY AGAIN ]")
	call_deferred("_refresh_display")
	task_finished.emit(game_name, success)


func _save_slot_1() -> String:
	if player == null or player.get("current_anchor") == null:
		return "SAVE FAILED: NO ACTIVE ANCHOR."
	var cfg := ConfigFile.new()
	var anchor_node: Node = player.get("current_anchor")
	cfg.set_value("slot1", "anchor_path", str(anchor_node.get_path()))
	var err: int = cfg.save(SAVE_PATH)
	return "SAVED TO SLOT 1." if err == OK else "SAVE ERROR (%d)." % err


func _load_slot_1() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return "NO SAVE FOUND IN SLOT 1."
	var saved_path: String = cfg.get_value("slot1", "anchor_path", "")
	if saved_path.is_empty() or not has_node(saved_path):
		return "SAVE DATA CORRUPT: ANCHOR MISSING."
	var target_anchor := get_node(saved_path)
	if player.has_method("snap_to_anchor"):
		player.call("snap_to_anchor", target_anchor, false, false)
	return "LOADED SLOT 1."


func _refresh_display() -> void:
	if not _has_ui_ready():
		return

	# when linked to a monitor, show that minigame's title and available commands
	if active_monitor != null:
		status_label.text = "LINKED: " + active_monitor.get_title()
		var game_cmds: Array[String] = []
		game_cmds.append_array(active_monitor.get_commands())
		game_cmds.append("help")
		game_cmds.append("quit")
		options_label.text = "COMMANDS: [" + "]  [".join(game_cmds) + "]"
		return

	if player == null or not is_inside_tree() or not player.is_inside_tree():
		status_label.text = "NO SIGNAL"
		options_label.text = "COMMANDS: [save]  [load]"
		return

	# show player status line if available, otherwise fall back to current_anchor name
	if player.has_method("get_status_line"):
		status_label.text = str(player.call("get_status_line"))
	else:
		var current_anchor: RoomNode = player.get("current_anchor") as RoomNode
		var loc_name: String = str(current_anchor.name).to_upper() if current_anchor != null else "UNKNOWN"
		status_label.text = "LOC: %s" % loc_name

	# collect valid movement/system commands from the player
	var cmds: Array[String] = []
	if player.has_method("get_available_commands"):
		var raw_cmds = player.call("get_available_commands")
		if raw_cmds is Array:
			for c in raw_cmds:
				cmds.append(str(c))
	else:
		cmds = ["movef", "turnl", "turnr", "moveb", "save", "load"]

	# replace legacy interact prompt with use when a monitor is nearby
	cmds.erase("interact")
	if _find_nearby_monitor() != null and not cmds.has("use"):
		cmds.append("use")

	if cmds.is_empty():
		options_label.text = "COMMANDS: NONE"
	else:
		options_label.text = "COMMANDS: [" + "]  [".join(cmds) + "]"


func _log(line: String) -> void:
	if log_box == null:
		return
	# split multi-line messages and keep only the newest max_log_lines lines
	for single_line in line.split("\n"):
		log_lines.append(single_line)
		while log_lines.size() > MAX_LOG_LINES:
			log_lines.remove_at(0)
	log_box.text = "\n".join(log_lines)
