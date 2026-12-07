class_name AirScrubberMinigame
extends Minigame

# total number of filter slots in the scrubber
const SLOT_COUNT := 4
# how many slots start out dirty at the beginning of the task
const DUSTY_SLOTS := 3
# labels for spare filters inside the crate
const CRATE_NAMES := ["A", "B", "C", "D"]
# name of the filter mesh node on the physical model
const FILTER_PART := "filters"

# possible states of each filter slot
enum Slot { DUSTY, EMPTY, CLEAN }

var slots: Array[int] = []
var crate_clean: Array[bool] = []
var crate_used: Array[bool] = []


func get_title() -> String:
	return "AIR SCRUBBER"


func _reset() -> void:
	# start all slots clean, then randomly mark DUSTY_SLOTS of them as dusty
	slots.clear()
	for i in SLOT_COUNT:
		slots.append(Slot.CLEAN)
	var order: Array = range(SLOT_COUNT)
	order.shuffle()
	for i in DUSTY_SLOTS:
		slots[order[i]] = Slot.DUSTY

	# pick one crate filter at random to actually be a dirty prank filter
	crate_clean.clear()
	crate_used.clear()
	var dirty: int = randi() % CRATE_NAMES.size()
	for i in CRATE_NAMES.size():
		crate_clean.append(i != dirty)
		crate_used.append(false)


func _commands() -> Array[String]:
	return ["pull <slot>", "inspect <filter>", "insert <filter> <slot>"]


func _run_command(words: PackedStringArray) -> String:
	match words[0]:
		"pull":
			return _pull(words)
		"inspect":
			return _inspect(words)
		"insert":
			return _insert(words)
	return "SYNTAX: pull <slot>, inspect <filter> OR insert <filter> <slot>"


func _pull(words: PackedStringArray) -> String:
	if words.size() != 2:
		return "SYNTAX: pull <slot>   e.g. pull 2"
	var slot: int = _slot_index(words[1])
	if slot == -1:
		return "NO SUCH SLOT."
	if slots[slot] == Slot.EMPTY:
		return "SLOT %d IS ALREADY EMPTY." % (slot + 1)
	if slots[slot] == Slot.CLEAN:
		return "SLOT %d IS RUNNING CLEAN. YOU LEAVE IT ALONE." % (slot + 1)
	slots[slot] = Slot.EMPTY
	return "YOU PULL A FILTER BLACK WITH DUST OUT OF SLOT %d. A SMALL CLOUD FOLLOWS IT." % (slot + 1)


func _inspect(words: PackedStringArray) -> String:
	if words.size() != 2:
		return "SYNTAX: inspect <filter>   e.g. inspect b"
	var filter: int = CRATE_NAMES.find(words[1].to_upper())
	if filter == -1:
		return "NO SUCH FILTER IN THE CRATE."
	if crate_used[filter]:
		return "FILTER %s IS ALREADY IN THE SCRUBBER." % CRATE_NAMES[filter]
	# inspecting reveals whether the filter is really clean or secretly dirty
	if crate_clean[filter]:
		return "FILTER %s: BRIGHT WHITE MESH. SMELLS LIKE A NEW CAR." % CRATE_NAMES[filter]
	return "FILTER %s: THE LABEL SAYS FRESH. THE MESH IS GREY AND MAKES YOU SNEEZE." % CRATE_NAMES[filter]


func _insert(words: PackedStringArray) -> String:
	if words.size() != 3:
		return "SYNTAX: insert <filter> <slot>   e.g. insert a 2"
	var filter: int = CRATE_NAMES.find(words[1].to_upper())
	var slot: int = _slot_index(words[2])
	if filter == -1:
		return "NO SUCH FILTER IN THE CRATE."
	if slot == -1:
		return "NO SUCH SLOT."
	if crate_used[filter]:
		return "FILTER %s IS ALREADY IN THE SCRUBBER." % CRATE_NAMES[filter]
	if slots[slot] != Slot.EMPTY:
		return "SLOT %d STILL HAS A FILTER IN IT. PULL IT FIRST." % (slot + 1)

	crate_used[filter] = true
	# putting in the dirty crate filter turns the slot dusty again
	if not crate_clean[filter]:
		slots[slot] = Slot.DUSTY
		return "*COUGH* FILTER %s WAS DIRTY. SLOT %d STAYS RED. SOMEONE HERE HAD A SENSE OF HUMOUR." % [CRATE_NAMES[filter], slot + 1]

	slots[slot] = Slot.CLEAN
	# win once every slot is clean and none are dusty or empty
	if not slots.has(Slot.DUSTY) and not slots.has(Slot.EMPTY):
		return _win("THE SCRUBBERS TAKE A LONG, DEEP BREATH.")
	return "FILTER %s CLICKS INTO SLOT %d. THE LIGHT TURNS GREEN." % [CRATE_NAMES[filter], slot + 1]


func get_part_states() -> Dictionary:
	# hide the filter mesh while any slot is missing a filter
	return {FILTER_PART: not slots.has(Slot.EMPTY)}


func _slot_index(word: String) -> int:
	# convert 1-based user slot input to a 0-based array index
	if not word.is_valid_int():
		return -1
	var slot: int = word.to_int() - 1
	if slot < 0 or slot >= SLOT_COUNT:
		return -1
	return slot


func _draw_screen() -> String:
	var lines: Array[String] = []
	lines.append("  AIR SCRUBBER UNIT")
	lines.append("  -------------------------------")
	for i in SLOT_COUNT:
		match slots[i]:
			Slot.DUSTY:
				lines.append("  SLOT %d  [######]  RED    DUSTY" % (i + 1))
			Slot.EMPTY:
				lines.append("  SLOT %d  [      ]  ---    EMPTY" % (i + 1))
			Slot.CLEAN:
				lines.append("  SLOT %d  [......]  GREEN  CLEAN" % (i + 1))
	lines.append("")
	var crate_text: String = ""
	for i in CRATE_NAMES.size():
		crate_text += ("-" if crate_used[i] else CRATE_NAMES[i]) + "  "
	lines.append("  FILTER CRATE:  " + crate_text)
	return "\n".join(lines)
