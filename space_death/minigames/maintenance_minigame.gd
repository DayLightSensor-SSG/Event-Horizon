class_name MaintenanceMinigame
extends Minigame

# available wire and port color names
const COLORS := ["RED", "BLUE", "YELLOW", "GREEN", "WHITE", "ORANGE"]
# letter labels used for ports
const PORT_NAMES := ["A", "B", "C", "D", "E", "F"]
# number of wires/ports in each of the three rounds
const ROUND_SIZES := [4, 5, 6]
# how many port labels are hidden as ??? in each round
const BURNT_LABELS := [0, 1, 2]
# max wrong wire connections allowed before frying the panel
const MAX_SPARKS := 3

var round_index: int = 0
var wires: Array[String] = []
var ports: Array[String] = []
var burnt: Array[bool] = []
# maps wire index -> connected port index
var links: Dictionary = {}
var sparks: int = 0


func get_title() -> String:
	return "MAINTENANCE PANEL"


func _reset() -> void:
	round_index = 0
	sparks = 0
	_setup_round()


func _setup_round() -> void:
	var count: int = ROUND_SIZES[round_index]
	# build shuffled wire list and shuffled port list with matching colors
	wires.clear()
	for i in count:
		wires.append(COLORS[i])
	wires.shuffle()
	ports = wires.duplicate()
	ports.shuffle()

	# randomly mark some ports as having burnt labels
	burnt.clear()
	for i in count:
		burnt.append(false)
	var order: Array = range(count)
	order.shuffle()
	for i in BURNT_LABELS[round_index]:
		burnt[order[i]] = true

	links.clear()


func _commands() -> Array[String]:
	return ["connect <wire> <port>"]


func _run_command(words: PackedStringArray) -> String:
	# allow omitting the word "connect" if the player just types "<wire> <port>"
	if words[0] == "connect":
		words = words.slice(1)
	if words.size() != 2 or not words[0].is_valid_int():
		return "SYNTAX: connect <wire number> <port letter>   e.g. connect 2 c"

	var wire: int = words[0].to_int() - 1
	var port: int = PORT_NAMES.find(words[1].to_upper())
	if wire < 0 or wire >= wires.size():
		return "NO SUCH WIRE."
	if port < 0 or port >= ports.size():
		return "NO SUCH PORT."
	if links.has(wire):
		return "WIRE %d IS ALREADY CONNECTED." % (wire + 1)
	if links.values().has(port):
		return "PORT %s IS ALREADY IN USE." % PORT_NAMES[port]

	# check if the wire's color matches the target port's color
	if wires[wire] != ports[port]:
		sparks += 1
		if sparks >= MAX_SPARKS:
			return _fail("SHORT CIRCUIT! PANEL FRIED.")
		return "*ZAP* WRONG PORT. SPARKS: %d/%d" % [sparks, MAX_SPARKS]

	links[wire] = port
	if links.size() < wires.size():
		return "WIRE %d -> PORT %s. CONNECTED." % [wire + 1, PORT_NAMES[port]]

	# advance to the next panel or win after the final round
	round_index += 1
	if round_index >= ROUND_SIZES.size():
		return _win("ALL PANELS REWIRED. POWER RESTORED.")
	_setup_round()
	return "PANEL ONLINE. MOVING TO NEXT PANEL."


func _draw_screen() -> String:
	var shown_round: int = mini(round_index + 1, ROUND_SIZES.size())
	var lines: Array[String] = []
	lines.append("  MAINTENANCE PANEL %d/%d          SPARKS: %d/%d" % [shown_round, ROUND_SIZES.size(), sparks, MAX_SPARKS])
	lines.append("  MATCH EACH WIRE TO THE PORT OF THE SAME COLOR.")
	lines.append("")
	lines.append("  WIRES                       PORTS")
	for i in wires.size():
		var wire_text: String = "  %d [%s]" % [i + 1, wires[i].rpad(6)]
		var link_text: String = "--x"
		if links.has(i):
			link_text = "=======> %s" % PORT_NAMES[links[i]]
		var port_label: String = "???" if burnt[i] else ports[i]
		var in_use: String = "  (IN USE)" if links.values().has(i) else ""
		lines.append("%s  %s  %s [%s]%s" % [wire_text, link_text.rpad(10), PORT_NAMES[i], port_label.rpad(6), in_use])
	lines.append("")
	lines.append("  ??? = BURNT LABEL. WORK OUT WHICH COLOR IS MISSING.")
	return "\n".join(lines)
