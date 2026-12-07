class_name LeverMinigame
extends Minigame

# number of coolant valve levers
const LEVER_COUNT := 4
# max mistakes before failing the task
const MAX_MISTAKES := 3
# min and max multiplier values (multiplied by 10 for kpa readings)
const PRESSURE_MIN := 10
const PRESSURE_MAX := 48
# base names for up and down lever states on the 3d model
const UP_PART := "Flippy"
const DOWN_PART := "Floppy"

var pressures: Array[int] = []
var order: Array[int] = []
var pulled: Array[int] = []
var mistakes: int = 0


func get_title() -> String:
	return "COOLANT VALVES"


func _reset() -> void:
	# generate four distinct pressure readings in multiples of 10 kpa
	pressures.clear()
	while pressures.size() < LEVER_COUNT:
		var p: int = randi_range(PRESSURE_MIN, PRESSURE_MAX) * 10
		if not pressures.has(p):
			pressures.append(p)

	# sort lever numbers (1..4) from lowest pressure to highest pressure
	order.clear()
	for i in LEVER_COUNT:
		order.append(i + 1)
	order.sort_custom(func(a: int, b: int) -> bool: return pressures[a - 1] < pressures[b - 1])

	pulled.clear()
	mistakes = 0


func _commands() -> Array[String]:
	return ["pull <lever>"]


func _run_command(words: PackedStringArray) -> String:
	if words[0] != "pull" or words.size() != 2 or not words[1].is_valid_int():
		return "SYNTAX: pull <lever number>   e.g. pull 2"
	var lever: int = words[1].to_int()
	if lever < 1 or lever > LEVER_COUNT:
		return "NO SUCH LEVER."
	if pulled.has(lever):
		return "LEVER %d IS ALREADY DOWN." % lever

	# levers must be pulled in ascending order of pressure
	if lever != order[pulled.size()]:
		mistakes += 1
		# mistake resets all levers back to up
		pulled.clear()
		if mistakes >= MAX_MISTAKES:
			return _fail("THE PIPES SHRIEK. THE VALVES LOCK SHUT.")
		return "THE PIPES BANG. EVERY LEVER SNAPS BACK UP. MISTAKES: %d/%d" % [mistakes, MAX_MISTAKES]

	pulled.append(lever)
	if pulled.size() == LEVER_COUNT:
		return _win("THE PIPES GROAN, GURGLE AND GO QUIET.")
	return "LEVER %d GOES DOWN. THE GAUGE NEEDLE SETTLES." % lever


func get_part_states() -> Dictionary:
	# toggle up vs down mesh parts for each lever
	var states: Dictionary = {}
	for i in LEVER_COUNT:
		var suffix: String = "" if i == 0 else str(i + 1)
		var down: bool = pulled.has(i + 1)
		states[UP_PART + suffix] = not down
		states[DOWN_PART + suffix] = down
	return states


func _draw_screen() -> String:
	var numbers: String = ""
	var gauges: String = ""
	var states: String = ""
	for i in LEVER_COUNT:
		numbers += str(i + 1).rpad(7)
		gauges += ("---" if pressures.is_empty() else str(pressures[i])).rpad(7)
		states += ("DOWN" if pulled.has(i + 1) else "UP").rpad(7)

	var lines: Array[String] = []
	lines.append("  COOLANT VALVE LEVERS        MISTAKES %d/%d" % [mistakes, MAX_MISTAKES])
	lines.append("  OPEN IN ORDER OF PRESSURE, LOWEST FIRST.")
	lines.append("  ----------------------------------------")
	lines.append("  LEVER   " + numbers)
	lines.append("  KPA     " + gauges)
	lines.append("          " + states)
	return "\n".join(lines)
