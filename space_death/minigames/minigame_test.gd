extends Control

# Standalone test bench: a minigame screen on top, a terminal underneath.
# Builds its whole UI in code, so the scene only needs this one root node.

const PHOSPHOR_GREEN := Color(0.2, 1.0, 0.25, 1.0)
const DIM_GREEN := Color(0.12, 0.65, 0.16, 1.0)
const CRT_BLACK := Color(0.01, 0.03, 0.01, 1.0)

@export var font_size: int = 16
@export var terminal_height: int = 180

var games: Dictionary = {}
var current: Minigame = null
var font: SystemFont
var screen: MinigameScreen
var options_label: Label
var log_box: RichTextLabel
var input: LineEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()

	games = {
		"cryo": CryoMinigame.new(),
		"bridge": BridgeMinigame.new(),
		"maint": MaintenanceMinigame.new(),
	}
	for game: Minigame in games.values():
		add_child(game)
		game.finished.connect(_on_game_finished)

	_log("MINIGAME TEST BENCH READY.")
	_log("TYPE 'play cryo', 'play bridge' OR 'play maint'.")
	_refresh_options()
	_focus_input()


func _build_ui() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Courier New", "Liberation Mono", "Monospace"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE

	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)

	# stand-in for the in-world screen
	screen = MinigameScreen.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(screen)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = terminal_height
	var style := StyleBoxFlat.new()
	style.bg_color = CRT_BLACK
	style.border_width_top = 2
	style.border_color = PHOSPHOR_GREEN
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	layout.add_child(panel)

	var rows := VBoxContainer.new()
	panel.add_child(rows)

	options_label = _make_label(PHOSPHOR_GREEN)
	options_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(options_label)

	log_box = RichTextLabel.new()
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.scroll_following = true
	log_box.focus_mode = Control.FOCUS_NONE
	log_box.add_theme_font_override("normal_font", font)
	log_box.add_theme_font_size_override("normal_font_size", font_size)
	log_box.add_theme_color_override("default_color", DIM_GREEN)
	rows.add_child(log_box)

	var input_row := HBoxContainer.new()
	rows.add_child(input_row)

	var prompt := _make_label(PHOSPHOR_GREEN)
	prompt.text = "> "
	input_row.add_child(prompt)

	input = LineEdit.new()
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_override("font", font)
	input.add_theme_font_size_override("font_size", font_size)
	input.add_theme_color_override("font_color", PHOSPHOR_GREEN)
	input.add_theme_color_override("caret_color", PHOSPHOR_GREEN)
	var empty := StyleBoxEmpty.new()
	input.add_theme_stylebox_override("normal", empty)
	input.add_theme_stylebox_override("focus", empty)
	input.set("keep_editing_on_text_submit", true)
	input.text_submitted.connect(_on_command_submitted)
	input_row.add_child(input)


func _make_label(color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _on_command_submitted(raw_text: String) -> void:
	var typed: String = raw_text.strip_edges()
	input.clear()
	call_deferred("_focus_input")
	if typed.is_empty():
		return

	_log("> " + typed)
	var words: PackedStringArray = typed.to_lower().split(" ", false)
	if words[0] == "play" and words.size() == 2:
		_play(words[1])
	elif words[0] == "quit":
		_quit()
	elif current != null:
		var reply: String = current.handle_command(typed)
		if not reply.is_empty():
			_log(reply)
	else:
		_log("NO TASK RUNNING. TYPE 'play cryo', 'play bridge' OR 'play maint'.")
	_refresh_options()


func _play(game_name: String) -> void:
	if not games.has(game_name):
		_log("UNKNOWN TASK: " + game_name.to_upper())
		return
	if current != null:
		current.stop()
	current = games[game_name]
	current.start()
	screen.show_minigame(current)
	_log("LOADED: " + current.get_title())


func _quit() -> void:
	if current == null:
		_log("NO TASK RUNNING.")
		return
	current.stop()
	current = null
	screen.show_minigame(null)
	_log("TASK CLOSED.")


func _on_game_finished(success: bool) -> void:
	# deferred so it lands after the command's own reply
	if success:
		call_deferred("_log", "[ TASK COMPLETE - TYPE 'quit' TO LEAVE ]")
	else:
		call_deferred("_log", "[ TASK FAILED - TYPE 'retry' TO TRY AGAIN ]")
	call_deferred("_refresh_options")


func _refresh_options() -> void:
	var cmds: Array[String] = []
	if current == null:
		cmds = ["play cryo", "play bridge", "play maint"]
	else:
		cmds.append_array(current.get_commands())
		cmds.append("help")
		cmds.append("quit")
	options_label.text = "COMMANDS: [" + "]  [".join(cmds) + "]"


func _focus_input() -> void:
	if not is_inside_tree():
		return
	input.grab_focus()
	if input.has_method("edit"):
		input.call("edit")


func _log(line: String) -> void:
	log_box.add_text(line + "\n")
