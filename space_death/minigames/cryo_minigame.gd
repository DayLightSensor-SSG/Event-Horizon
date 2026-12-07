class_name CryoMinigame
extends Minigame

# labels for each cryo pod
const POD_NAMES := ["A", "B", "C", "D"]
# safe temperature bounds in celsius
const SAFE_MIN := -82
const SAFE_MAX := -68
# lethal extreme bounds that fail the minigame
const FAIL_MIN := -110
const FAIL_MAX := -40
# starting temperature range for each pod
const START_MIN := -98.0
const START_MAX := -52.0
# max constant drift rate per pod per tick
const DRIFT_MAX := 0.8
# max random temperature noise added on each tick
const NOISE_MAX := 0.8
# seconds between automatic temperature drift ticks
const TICK_TIME := 1.5
# seconds all pods must stay inside the safe zone to win
const HOLD_NEEDED := 8.0
# max degrees a single heat or cool command can apply
const MAX_ADJUST := 20
# character width of each ascii temperature gauge
const BAR_WIDTH := 35

var temps: Array[float] = []
var drifts: Array[float] = []
var tick_timer: float = 0.0
var hold_time: float = 0.0


func get_title() -> String:
	return "CRYO POD THERMAL CONTROL"


func _reset() -> void:
	# randomize starting temperatures and drift rates for every pod
	temps.clear()
	drifts.clear()
	for i in POD_NAMES.size():
		temps.append(randf_range(START_MIN, START_MAX))
		drifts.append(randf_range(-DRIFT_MAX, DRIFT_MAX))
	tick_timer = 0.0
	hold_time = 0.0


func _commands() -> Array[String]:
	return ["heat <pod> <amount>", "cool <pod> <amount>"]


func _process(delta: float) -> void:
	if not active or state != State.PLAYING:
		return

	# accumulate hold time while all pods are safe; reset if any pod drifts out
	if _all_safe():
		hold_time += delta
		if hold_time >= HOLD_NEEDED:
			_win("ALL PODS STABLE. CRYO CYCLE LOCKED.")
			screen_changed.emit()
			return
	else:
		hold_time = 0.0

	# apply periodic temperature drift and random noise
	tick_timer += delta
	if tick_timer >= TICK_TIME:
		tick_timer = 0.0
		for i in temps.size():
			temps[i] += drifts[i] + randf_range(-NOISE_MAX, NOISE_MAX)
		_check_limits("")
		screen_changed.emit()


func _run_command(words: PackedStringArray) -> String:
	if words.size() != 3 or not (words[0] in ["heat", "cool"]):
		return "SYNTAX: heat <pod> <amount>  OR  cool <pod> <amount>"
	var pod: int = POD_NAMES.find(words[1].to_upper())
	if pod == -1:
		return "NO SUCH POD: " + words[1].to_upper()
	if not words[2].is_valid_int():
		return "AMOUNT MUST BE A NUMBER."

	var amount: int = clampi(words[2].to_int(), 1, MAX_ADJUST)
	if words[0] == "cool":
		amount = -amount
	temps[pod] += amount
	var verb: String = "HEATED" if amount > 0 else "COOLED"
	return _check_limits("POD %s %s BY %d C." % [POD_NAMES[pod], verb, absi(amount)])


func _check_limits(message: String) -> String:
	# fail immediately if any pod goes past freezing or thawing thresholds
	for i in temps.size():
		if temps[i] > FAIL_MAX:
			return _fail("POD %s THAWED. OCCUPANT LOST." % POD_NAMES[i])
		if temps[i] < FAIL_MIN:
			return _fail("POD %s FROZE SOLID. OCCUPANT LOST." % POD_NAMES[i])
	return message


func _all_safe() -> bool:
	for t in temps:
		if t < SAFE_MIN or t > SAFE_MAX:
			return false
	return true


func _draw_screen() -> String:
	var lines: Array[String] = []
	lines.append("  CRYO POD THERMAL CONTROL")
	lines.append("  SAFE ZONE: %d TO %d C. HOLD ALL PODS SAFE FOR %d SEC." % [SAFE_MIN, SAFE_MAX, int(HOLD_NEEDED)])
	lines.append("")
	lines.append("                  %d C%s%d C" % [FAIL_MIN, " ".repeat(BAR_WIDTH - 10), FAIL_MAX])
	for i in temps.size():
		lines.append("  POD %s  %5d C  [%s]  %s" % [POD_NAMES[i], roundi(temps[i]), _bar(temps[i]), _label(temps[i])])
	lines.append("")
	var filled: int = clampi(int(hold_time / HOLD_NEEDED * 10.0), 0, 10)
	lines.append("  STABILITY [%s%s] %d/%d SEC" % ["#".repeat(filled), ".".repeat(10 - filled), int(hold_time), int(HOLD_NEEDED)])
	lines.append("")
	lines.append("  O = POD TEMP   = = SAFE ZONE   - = DANGER")
	return "\n".join(lines)


func _bar(t: float) -> String:
	# map pod temperature onto an ascii bar between FAIL_MIN and FAIL_MAX
	var step: float = float(FAIL_MAX - FAIL_MIN) / BAR_WIDTH
	var pos: int = clampi(int((t - FAIL_MIN) / step), 0, BAR_WIDTH - 1)
	var bar: String = ""
	for i in BAR_WIDTH:
		var cell_temp: float = FAIL_MIN + (i + 0.5) * step
		if i == pos:
			bar += "O"
		elif cell_temp >= SAFE_MIN and cell_temp <= SAFE_MAX:
			bar += "="
		else:
			bar += "-"
	return bar


func _label(t: float) -> String:
	# text status tag next to each pod's bar
	if t < FAIL_MIN + 10 or t > FAIL_MAX - 10:
		return "CRITICAL"
	if t < SAFE_MIN:
		return "TOO COLD"
	if t > SAFE_MAX:
		return "TOO WARM"
	return "SAFE"
