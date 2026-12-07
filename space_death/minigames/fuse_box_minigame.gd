class_name FuseBoxMinigame
extends Minigame

# number of fuses in the bank
const FUSE_COUNT := 4
# required pull sequence: 3, then 1, then 4, then 2
const ORDER := [3, 1, 4, 2]
# max wrong pulls allowed before locking out with failure
const MAX_BUZZES := 3
# node names for each fuse on the 3d fuse box model
const FUSE_PARTS := ["Fuze On", "Fuze Off", "Fuze 3", "Fuze 4"]

var pulled: Array[int] = []
var buzzes: int = 0


func get_title() -> String:
	return "FUSE BOX"


func _reset() -> void:
	pulled.clear()
	buzzes = 0


func _commands() -> Array[String]:
	return ["pull <fuse>"]


func _run_command(words: PackedStringArray) -> String:
	if words[0] != "pull" or words.size() != 2 or not words[1].is_valid_int():
		return "SYNTAX: pull <fuse number>   e.g. pull 3"
	var fuse: int = words[1].to_int()
	if fuse < 1 or fuse > FUSE_COUNT:
		return "NO SUCH FUSE."
	if pulled.has(fuse):
		return "FUSE %d IS ALREADY OUT." % fuse

	# check against the next expected fuse in ORDER
	if fuse != ORDER[pulled.size()]:
		buzzes += 1
		# wrong fuse resets all pulled fuses back in
		pulled.clear()
		if buzzes >= MAX_BUZZES:
			return _fail("THE BUZZER HOLDS ONE LONG NOTE. THE BANK LOCKS ITSELF.")
		return "*BZZZT* WRONG FUSE. EVERY FUSE SNAPS BACK IN. BUZZES: %d/%d" % [buzzes, MAX_BUZZES]

	pulled.append(fuse)
	if pulled.size() == FUSE_COUNT:
		return _win("THE LAST FUSE COMES OUT WITH A SOFT POP.")
	return "FUSE %d COMES OUT. NOTHING BUZZES. SO FAR." % fuse


func get_part_states() -> Dictionary:
	# visible while still in the bank, hidden once pulled out
	var states: Dictionary = {}
	for i in FUSE_COUNT:
		states[FUSE_PARTS[i]] = not pulled.has(i + 1)
	return states


func _draw_screen() -> String:
	var labels: String = ""
	var bodies: String = ""
	var states: String = ""
	for i in FUSE_COUNT:
		var out: bool = pulled.has(i + 1)
		labels += "[%d]    " % (i + 1)
		bodies += ("| |    " if out else "|#|    ")
		states += ("OUT    " if out else "IN     ")

	var lines: Array[String] = []
	lines.append("  FIRE SUPPRESSION FUSE BANK   BUZZES %d/%d" % [buzzes, MAX_BUZZES])
	lines.append("  LABEL: DO NOT REMOVE.")
	lines.append("  ----------------------------------------")
	lines.append("    " + labels)
	lines.append("    " + bodies)
	lines.append("    " + bodies)
	lines.append("    " + states)
	return "\n".join(lines)
