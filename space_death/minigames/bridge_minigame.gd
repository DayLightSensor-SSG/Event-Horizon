class_name BridgeMinigame
extends Minigame

# grid dimensions for the asteroid navigation map
const WIDTH := 24
const HEIGHT := 10
# probability that any non-endpoint tile has an asteroid
const ASTEROID_CHANCE := 0.2
# default visibility radius around the ship
const SENSOR_RANGE := 2
# expanded visibility radius when using the scan command
const SCAN_RANGE := 5
# fuel spent per scan
const SCAN_COST := 3
# extra fuel added on top of the shortest path length
const FUEL_SPARE := 10
# starting and maximum ship hull integrity
const MAX_HULL := 3
# max tiles a single movement command can advance
const MAX_STEPS := 9
# unit step vectors for cardinal directions
const DIRECTIONS := {
	"n": Vector2i(0, -1),
	"s": Vector2i(0, 1),
	"e": Vector2i(1, 0),
	"w": Vector2i(-1, 0),
}
# accepted direction command words
const DIRECTION_WORDS := ["n", "s", "e", "w", "north", "south", "east", "west"]

# dictionaries acting as sets of asteroid coordinates and scanned tiles
var asteroids: Dictionary = {}
var seen: Dictionary = {}
# current ship grid position and target beacon position
var ship: Vector2i = Vector2i.ZERO
var beacon: Vector2i = Vector2i.ZERO
var fuel: int = 0
var max_fuel: int = 0
var hull: int = MAX_HULL


func get_title() -> String:
	return "NAV-COMPUTER"


func _reset() -> void:
	# loop until we generate a map with a guaranteed valid path to the beacon
	while true:
		asteroids.clear()
		seen.clear()
		ship = Vector2i(1, randi_range(1, HEIGHT - 2))
		beacon = Vector2i(WIDTH - 2, randi_range(1, HEIGHT - 2))
		for y in HEIGHT:
			for x in WIDTH:
				var cell := Vector2i(x, y)
				if cell != ship and cell != beacon and randf() < ASTEROID_CHANCE:
					asteroids[cell] = true
		var shortest: int = _path_length()
		if shortest > 0:
			max_fuel = shortest + FUEL_SPARE
			break
	fuel = max_fuel
	hull = MAX_HULL
	_reveal(SENSOR_RANGE)


func _commands() -> Array[String]:
	return ["n/s/e/w <steps>", "scan"]


func _run_command(words: PackedStringArray) -> String:
	if words[0] == "scan":
		if fuel < SCAN_COST:
			return "NOT ENOUGH FUEL TO SCAN."
		fuel -= SCAN_COST
		_reveal(SCAN_RANGE)
		return _check_fuel("LONG-RANGE SCAN COMPLETE. -%d FUEL." % SCAN_COST)

	if not (words[0] in DIRECTION_WORDS):
		return "SYNTAX: <n/s/e/w> <steps>  OR  scan"

	var steps: int = 1
	if words.size() > 1:
		if not words[1].is_valid_int():
			return "STEPS MUST BE A NUMBER."
		steps = clampi(words[1].to_int(), 1, MAX_STEPS)

	var dir: Vector2i = DIRECTIONS[words[0].left(1)]
	var moved: int = 0
	# step one tile at a time so collisions, fuel loss, and reaching the beacon happen mid-move
	for i in steps:
		var next: Vector2i = ship + dir
		if not _in_bounds(next):
			return _check_fuel("EDGE OF SAFE SPACE. HALTED AFTER %d." % moved)
		if asteroids.has(next):
			seen[next] = true
			hull -= 1
			if hull <= 0:
				return _fail("HULL BREACH. SHIP LOST.")
			return _check_fuel("COLLISION! HULL DAMAGED. AUTO-STOP AFTER %d." % moved)
		ship = next
		fuel -= 1
		moved += 1
		_reveal(SENSOR_RANGE)
		if ship == beacon:
			return _win("BEACON REACHED. JUMP COORDINATES LOCKED.")
		if fuel <= 0:
			break
	return _check_fuel("MOVED %d %s." % [moved, words[0].to_upper()])


func _check_fuel(message: String) -> String:
	# fail the task if fuel hits zero after any action
	if fuel <= 0:
		return _fail("OUT OF FUEL. SHIP ADRIFT.")
	return message


func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < WIDTH and cell.y < HEIGHT


func _reveal(radius: int) -> void:
	# mark all tiles within a square radius around the ship as seen
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var cell: Vector2i = ship + Vector2i(dx, dy)
			if _in_bounds(cell):
				seen[cell] = true


func _path_length() -> int:
	# standard bfs to find the shortest safe step count from ship to beacon
	var dist: Dictionary = {ship: 0}
	var queue: Array[Vector2i] = [ship]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == beacon:
			return dist[cell]
		for dir: Vector2i in DIRECTIONS.values():
			var next: Vector2i = cell + dir
			if _in_bounds(next) and not asteroids.has(next) and not dist.has(next):
				dist[next] = dist[cell] + 1
				queue.append(next)
	return -1


func _draw_screen() -> String:
	var lines: Array[String] = []
	lines.append("  NAV-COMPUTER // PLOT COURSE TO JUMP BEACON")
	lines.append("  +" + "-".repeat(WIDTH) + "+")
	for y in HEIGHT:
		var row: String = ""
		for x in WIDTH:
			var cell := Vector2i(x, y)
			if cell == ship:
				row += "@"
			elif cell == beacon:
				row += "X"
			elif not seen.has(cell):
				row += " "
			elif asteroids.has(cell):
				row += "*"
			else:
				row += "."
		lines.append("  |" + row + "|")
	lines.append("  +" + "-".repeat(WIDTH) + "+")

	# draw ascii progress bars for fuel and hull
	var fuel_fill: int = clampi(int(float(fuel) / max_fuel * 20.0), 0, 20)
	lines.append("  FUEL [%s%s] %d   HULL [%s%s] %d/%d" % [
		"#".repeat(fuel_fill), ".".repeat(20 - fuel_fill), fuel,
		"#".repeat(hull), ".".repeat(MAX_HULL - hull), hull, MAX_HULL,
	])
	# show relative direction and distance to the beacon
	var offset: Vector2i = beacon - ship
	lines.append("  BEACON: %d %s, %d %s" % [
		absi(offset.x), "E" if offset.x >= 0 else "W",
		absi(offset.y), "S" if offset.y >= 0 else "N",
	])
	lines.append("")
	lines.append("  @ SHIP  X BEACON  * ASTEROID  . CLEAR  (BLANK = UNSCANNED)")
	return "\n".join(lines)
