class_name Minigame
extends Node

# emitted whenever the displayed screen text or state changes
signal screen_changed
# emitted once when the minigame ends in a win or loss
signal finished(success: bool)

# lifecycle states for any minigame
enum State { PLAYING, WON, FAILED }

var active: bool = false
var state: State = State.PLAYING
var end_message: String = ""


func start() -> void:
	# reset state and puzzle data for a fresh attempt
	active = true
	state = State.PLAYING
	end_message = ""
	_reset()
	screen_changed.emit()


func stop() -> void:
	# mark inactive without erasing current state
	active = false


func handle_command(text: String) -> String:
	var words: PackedStringArray = text.strip_edges().to_lower().split(" ", false)
	if words.is_empty():
		return ""
	# built-in commands handled identically across all minigames
	if words[0] == "help":
		return "COMMANDS: " + ", ".join(get_commands())
	if words[0] == "retry":
		if state != State.FAILED:
			return "NOTHING TO RETRY."
		start()
		return "SYSTEM RESET. TRY AGAIN."
	if state == State.WON:
		return "TASK ALREADY COMPLETE."
	if state == State.FAILED:
		return "TASK FAILED. TYPE 'retry'."
	var reply: String = _run_command(words)
	screen_changed.emit()
	return reply


func get_commands() -> Array[String]:
	if state == State.FAILED:
		return ["retry"]
	if state == State.WON:
		return []
	return _commands()


func render() -> String:
	# append win or failure banner below the game's custom screen output
	var text: String = _draw_screen()
	if state == State.WON:
		text += "\n\n  *** TASK COMPLETE: %s ***" % end_message
	elif state == State.FAILED:
		text += "\n\n  !!! %s TYPE 'retry' !!!" % end_message
	return text


func get_title() -> String:
	return "TASK"


func _reset() -> void:
	pass


func _commands() -> Array[String]:
	return []


func _run_command(_words: PackedStringArray) -> String:
	return ""


func _draw_screen() -> String:
	return ""


func _win(message: String) -> String:
	state = State.WON
	end_message = message
	finished.emit(true)
	return message


func _fail(message: String) -> String:
	state = State.FAILED
	end_message = message
	finished.emit(false)
	return message
