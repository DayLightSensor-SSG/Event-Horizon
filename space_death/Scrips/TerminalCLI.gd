extends CanvasLayer

const SAVE_PATH: String = "user://babinga_save.cfg"
const MAX_LOG_LINES: int = 8

@export var player: Node3D
## Optional. Leave empty to use the currently active Camera3D.
@export var camera: Camera3D
## Fits the 3D view into the area above the footer instead of rendering under it.
@export var keep_view_above_footer: bool = true
@export var font_size: int = 16
@export var footer_lines: int = 8

const PHOSPHOR_GREEN := Color(0.2, 1.0, 0.25, 1.0)
const DIM_GREEN := Color(0.12, 0.65, 0.16, 1.0)
const CRT_BLACK := Color(0.01, 0.03, 0.01, 1.0)

var footer_panel: PanelContainer
var status_label: Label
var options_label: Label
var log_box: RichTextLabel
var prompt_label: Label
var command_input: LineEdit

var log_lines: PackedStringArray = PackedStringArray()
var active_interactable: RoomNode = null

var _cam: Camera3D = null
var _cam_orig_keep: int = 0

func _ready() -> void:
	_bind_ui_nodes()
	if not _has_ui_ready():
		push_error("TerminalCLI: Missing UI nodes under CanvasLayer. Check FooterPanel, StatusLabel, OptionsLabel, LogBox, PromptLabel, CommandInput.")
		return

	_apply_retro_style()
	command_input.text_submitted.connect(_on_command_submitted)
	command_input.focus_exited.connect(_refocus_input)

	footer_panel.resized.connect(_fit_camera_above_footer)
	get_viewport().size_changed.connect(_fit_camera_above_footer)
	call_deferred("_fit_camera_above_footer")

	var win: Window = get_window()
	if win != null:
		win.focus_entered.connect(_refocus_input)

	call_deferred("_boot_terminal")

func _bind_ui_nodes() -> void:
	footer_panel = find_child("FooterPanel", true, false) as PanelContainer
	status_label = find_child("StatusLabel", true, false) as Label
	options_label = find_child("OptionsLabel", true, false) as Label
	log_box = find_child("LogBox", true, false) as RichTextLabel
	prompt_label = find_child("PromptLabel", true, false) as Label
	command_input = find_child("CommandInput", true, false) as LineEdit

func _has_ui_ready() -> bool:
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
	if event is InputEventKey and event.is_pressed() and not event.echo:
		if not command_input.has_focus():
			command_input.editable = true
			command_input.grab_focus()

func _boot_terminal() -> void:
	_log("SYS_NAV v0.94 READY. TYPE A COMMAND AND PRESS ENTER.")
	if player == null:
		_log("WARN: ASSIGN PLAYER NODE IN TERMINALCLI INSPECTOR.")
	_refresh_display()
	_fit_camera_above_footer()
	_focus_command_input()

func _refocus_input() -> void:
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
	var line_height: int = font_size + 4
	return (line_height * footer_lines) + 16

## Re-frames the camera so its full vertical FOV fits in the area above the footer.
## The world still renders under the (opaque) footer, but nothing important is hidden.
func _fit_camera_above_footer() -> void:
	if not keep_view_above_footer or footer_panel == null or not is_inside_tree():
		return
	var cam: Camera3D = camera if camera != null else get_viewport().get_camera_3d()
	if cam == null:
		return
	if cam != _cam:
		_cam = cam
		_cam_orig_keep = cam.keep_aspect
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var footer_h: float = clampf(maxf(footer_panel.size.y, float(_footer_height())), 0.0, vp.y * 0.9)
	var visible_h: float = vp.y - footer_h
	var v: float = visible_h / vp.y  # fraction of the screen that stays visible
	var half: float = tan(deg_to_rad(cam.fov) * 0.5)
	# Frustum height (measured at the near plane) the visible area must show.
	var height_vis: float
	if _cam_orig_keep == Camera3D.KEEP_WIDTH:
		height_vis = 2.0 * cam.near * half * visible_h / vp.x
	else:
		height_vis = 2.0 * cam.near * half
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = height_vis / v
	cam.frustum_offset = Vector2(0.0, 0.5 * height_vis * (1.0 - 1.0 / v))

func _apply_retro_style() -> void:
	var retro_font: SystemFont = SystemFont.new()
	retro_font.font_names = PackedStringArray(["Consolas", "Courier New", "Liberation Mono", "Monospace"])
	retro_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	retro_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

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

	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = CRT_BLACK
	panel_style.border_width_top = 2
	panel_style.border_color = PHOSPHOR_GREEN
	panel_style.content_margin_left = 10
	panel_style.content_margin_right = 10
	panel_style.content_margin_top = 6
	panel_style.content_margin_bottom = 6
	footer_panel.add_theme_stylebox_override("panel", panel_style)

	for ctrl: Label in [status_label, options_label, prompt_label]:
		ctrl.add_theme_font_override("font", retro_font)
		ctrl.add_theme_font_size_override("font_size", font_size)

	status_label.add_theme_color_override("font_color", DIM_GREEN)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	options_label.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	options_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_label.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	prompt_label.text = "> "

	log_box.bbcode_enabled = false
	log_box.scroll_following = true
	log_box.scroll_active = false
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.add_theme_font_override("normal_font", retro_font)
	log_box.add_theme_font_size_override("normal_font_size", font_size)
	log_box.add_theme_color_override("default_color", PHOSPHOR_GREEN)

	for ctrl: Control in [footer_panel, status_label, options_label, log_box, prompt_label]:
		ctrl.focus_mode = Control.FOCUS_NONE
		ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE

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

	var self_path: NodePath = command_input.get_path()
	command_input.focus_next = self_path
	command_input.focus_previous = self_path
	command_input.focus_neighbor_left = self_path
	command_input.focus_neighbor_right = self_path
	command_input.focus_neighbor_top = self_path
	command_input.focus_neighbor_bottom = self_path

func _on_command_submitted(raw_text: String) -> void:
	var cmd: String = raw_text.strip_edges().to_lower()
	command_input.clear()

	if not cmd.is_empty():
		_log("> " + cmd)
		var response: String = _execute_command(cmd)
		if not response.is_empty():
			_log(response)
		_refresh_display()

	# Re-grab focus now, on the next frame, and after one short frame tick so LineEdit never stays unfocused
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
				return str(player.call("cmd_move_forward"))
			if player.has_method("move_forward"):
				return "MOVED FORWARD." if bool(player.call("move_forward")) else "PATH BLOCKED."
			return "ERR: move_forward MISSING."
		"turnl":
			if player.has_method("cmd_turn_left"):
				return str(player.call("cmd_turn_left"))
			if player.has_method("turn_left"):
				return "TURNED LEFT." if bool(player.call("turn_left")) else "CANNOT TURN LEFT."
			return "ERR: turn_left MISSING."
		"turnr":
			if player.has_method("cmd_turn_right"):
				return str(player.call("cmd_turn_right"))
			if player.has_method("turn_right"):
				return "TURNED RIGHT." if bool(player.call("turn_right")) else "CANNOT TURN RIGHT."
			return "ERR: turn_right MISSING."
		"moveb":
			if player.has_method("cmd_step_back"):
				return str(player.call("cmd_step_back"))
			if player.has_method("move_back"):
				return "MOVED BACK." if bool(player.call("move_back")) else "CANNOT MOVE BACK."
			return "ERR: move_back MISSING."
		"interact", "use":
			return _handle_interact()
		"save":
			return _save_slot_1()
		"load":
			return _load_slot_1()
		"help":
			return "COMMANDS: [movef]  [turnl]  [turnr]  [moveb]  [interact]  [save]  [load]"
		_:
			return "SYNTAX ERROR: UNKNOWN OR UNAVAILABLE COMMAND: " + cmd

func _handle_interact() -> String:
	var focus: RoomNode = player.get_focused_interactable() if player.has_method("get_focused_interactable") else null
	if focus == null:
		return "NOTHING INTERACTABLE IN FOCUS."
	var id_text: String = focus.interact_id if not focus.interact_id.is_empty() else str(focus.name)
	print("INTERACTED WITH [%s]." % id_text.to_upper())
	return "INTERACTED [%s]: %s" % [id_text.to_upper(), focus.interact_prompt]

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

	if player == null or not is_inside_tree() or not player.is_inside_tree():
		status_label.text = "NO SIGNAL"
		options_label.text = "COMMANDS: [save]  [load]"
		return

	if player.has_method("get_status_line"):
		status_label.text = str(player.call("get_status_line"))
	else:
		var current_anchor: RoomNode = player.get("current_anchor") as RoomNode
		var loc_name: String = str(current_anchor.name).to_upper() if current_anchor != null else "UNKNOWN"
		status_label.text = "LOC: %s" % loc_name

	var current_focus: RoomNode = player.get_focused_interactable() if player.has_method("get_focused_interactable") else null
	if current_focus != active_interactable:
		active_interactable = current_focus
		if active_interactable != null:
			_log("[%s] %s" % [str(active_interactable.name).to_upper(), active_interactable.interact_prompt])

	var cmds: Array[String] = []
	if player.has_method("get_available_commands"):
		var raw_cmds = player.call("get_available_commands")
		if raw_cmds is Array:
			for c in raw_cmds:
				cmds.append(str(c))
	else:
		cmds = ["movef", "turnl", "turnr", "moveb", "save", "load"]

	if cmds.is_empty():
		options_label.text = "COMMANDS: NONE"
	else:
		options_label.text = "COMMANDS: [" + "]  [".join(cmds) + "]"

func _log(line: String) -> void:
	if log_box == null:
		return
	for single_line in line.split("\n"):
		log_lines.append(single_line)
		while log_lines.size() > MAX_LOG_LINES:
			log_lines.remove_at(0)
	log_box.text = "\n".join(log_lines)
