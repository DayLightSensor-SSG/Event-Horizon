extends CanvasLayer

# Drag your Player node from the Scene Tree into this slot in the Inspector
@export var player: Node3D
@export var font_size: int = 16
@export var footer_lines: int = 8

@onready var footer_panel: PanelContainer = $FooterPanel
@onready var status_label: Label = $FooterPanel/VBox/StatusLabel
@onready var options_label: Label = $FooterPanel/VBox/OptionsLabel
@onready var log_box: RichTextLabel = $FooterPanel/VBox/LogBox
@onready var prompt_label: Label = $FooterPanel/VBox/InputRow/PromptLabel
@onready var command_input: LineEdit = $FooterPanel/VBox/InputRow/CommandInput

const PHOSPHOR_GREEN := Color(0.2, 1.0, 0.25, 1.0)
const DIM_GREEN := Color(0.12, 0.65, 0.16, 1.0)
const CRT_BLACK := Color(0.01, 0.03, 0.01, 1.0)

func _ready() -> void:
	_apply_retro_style()
	command_input.text_submitted.connect(_on_command_submitted)
	command_input.focus_exited.connect(_refocus_input)
	var win: Window = get_window()
	if win != null:
		win.focus_entered.connect(_refocus_input)
	# Wait one frame so Player._ready() finishes placing the camera first
	call_deferred("_boot_terminal")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_pressed() and not command_input.has_focus():
		_focus_command_input()

func _boot_terminal() -> void:
	print("SYS_NAV v0.94 READY. TYPE A COMMAND AND PRESS ENTER.")
	_refresh_display()
	_focus_command_input()

func _refocus_input() -> void:
	if is_inside_tree():
		call_deferred("_focus_command_input")

func _focus_command_input() -> void:
	if not is_inside_tree():
		return
	command_input.grab_focus()
	if command_input.has_method("edit"):
		command_input.call("edit")

func _on_command_submitted(raw_text: String) -> void:
	var typed: String = raw_text.strip_edges()
	command_input.clear()
	call_deferred("_focus_command_input")

	if typed.is_empty():
		return

	print("> " + typed)

	if player == null:
		push_error("ERR: PLAYER NODE NOT LINKED TO TERMINAL.")
		return

	var response: String = ""
	match typed.to_lower():
		"movef":
			response = player.cmd_move_forward()
		"turnl":
			response = player.cmd_turn_left()
		"turnr":
			response = player.cmd_turn_right()
		"moveb":
			response = player.cmd_step_back()
		_:
			print("SYNTAX ERROR: UNKNOWN OR UNAVAILABLE COMMAND: " + typed)

	if not response.is_empty():
		_log(response)

	_refresh_display()

func _refresh_display() -> void:
	if player == null:
		status_label.text = "NO SIGNAL"
		options_label.text = "OPTIONS: NONE"
		return

	status_label.text = player.get_status_line()
	var cmds: Array[String] = player.get_available_commands()
	if cmds.is_empty():
		options_label.text = "COMMANDS: NONE"
	else:
		options_label.text = "COMMANDS: [" + "]  [".join(cmds) + "]"

func _log(line: String) -> void:
	log_box.add_text(line + "\n")

func _apply_retro_style() -> void:
	# Crisp, aliased monospace font for a low-res terminal look
	var retro_font: SystemFont = SystemFont.new()
	retro_font.font_names = PackedStringArray(["Consolas", "Courier New", "Liberation Mono", "Monospace"])
	retro_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	retro_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	# Anchor footer across the full viewport width at ~8 lines tall, responsive to any aspect ratio
	var line_height: int = font_size + 4
	var footer_height: int = (line_height * footer_lines) + 16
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

	# Black background with green CRT divider border
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = CRT_BLACK
	panel_style.border_width_top = 2
	panel_style.border_color = PHOSPHOR_GREEN
	panel_style.content_margin_left = 10
	panel_style.content_margin_right = 10
	panel_style.content_margin_top = 6
	panel_style.content_margin_bottom = 6
	footer_panel.add_theme_stylebox_override("panel", panel_style)

	# Apply font and phosphor colors to every text control
	for ctrl: Label in [status_label, options_label, prompt_label]:
		ctrl.add_theme_font_override("font", retro_font)
		ctrl.add_theme_font_size_override("font_size", font_size)

	status_label.add_theme_color_override("font_color", DIM_GREEN)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	options_label.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	options_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_label.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	prompt_label.text = "> "

	# Configure the scrolling log (occupies the remaining ~5 lines)
	log_box.bbcode_enabled = false
	log_box.scroll_following = true
	log_box.scroll_active = false
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.add_theme_font_override("normal_font", retro_font)
	log_box.add_theme_font_size_override("normal_font_size", font_size)
	log_box.add_theme_color_override("default_color", PHOSPHOR_GREEN)

	# Prevent non-input controls from stealing keyboard focus
	for ctrl: Control in [footer_panel, status_label, options_label, log_box, prompt_label]:
		ctrl.focus_mode = Control.FOCUS_NONE

	# Strip modern gray box and lock keyboard focus exclusively to CommandInput
	var empty_style: StyleBoxEmpty = StyleBoxEmpty.new()
	command_input.add_theme_stylebox_override("normal", empty_style)
	command_input.add_theme_stylebox_override("focus", empty_style)
	command_input.add_theme_font_override("font", retro_font)
	command_input.add_theme_font_size_override("font_size", font_size)
	command_input.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	command_input.add_theme_color_override("caret_color", PHOSPHOR_GREEN)
	command_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	command_input.caret_blink = true
	command_input.caret_force_displayed = true
	command_input.focus_mode = Control.FOCUS_ALL
	command_input.set("keep_editing_on_text_submit", true)

	var self_path: NodePath = command_input.get_path()
	command_input.focus_next = self_path
	command_input.focus_previous = self_path
	command_input.focus_neighbor_left = self_path
	command_input.focus_neighbor_right = self_path
	command_input.focus_neighbor_top = self_path
	command_input.focus_neighbor_bottom = self_path
