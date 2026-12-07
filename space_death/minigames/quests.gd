class_name QuestManager
extends Minigame

# emitted when a quest is turned in on the main screen
signal quest_turned_in(quest_id: String, faction: String)

# enables the debug skip command during development
const DEBUG_SKIP := true
# max character width per wrapped dialogue line
const WRAP_WIDTH := 64
# max lines per dialogue page before prompting for next
const PAGE_LINES := 9
# special marker inside dialogue arrays that forces a page break
const PAGE_BREAK := "---"
# horizontal divider line drawn on the main screen
const RULE := "  ----------------------------------------------------------------"
# fallback response when a command makes no sense in the current state
const UNKNOWN := "You can't do that here. You're not sure you can do it anywhere."

# readable faction labels keyed by internal faction id
const FACTION_NAMES := {"company": "COMPANY", "antithesis": "ANTITHESIS", "savior": "SAVIOR"}

# dictionary of all 6 quests across 3 rounds
const QUESTS := {
	"c1": {"title": "COOLANT FLUSH", "faction": "company", "minigame": "levers", "where": "ENGINE ROOM LEVERS", "radiation": "HIGH",
		"goal": "Open the coolant valve levers in order of pressure, lowest first."},
	"a1": {"title": "QUIET LINE", "faction": "antithesis", "minigame": "wires", "where": "MAINTENANCE SCREEN", "radiation": "LOW",
		"goal": "Rewire the relay panel so Halcyon loses its feed."},
	"c2": {"title": "CLEAN AIR", "faction": "company", "minigame": "airscrubber", "where": "AIR SCRUBBER", "radiation": "MED",
		"goal": "Replace the clogged air scrubber filters."},
	"s1": {"title": "LOST AND FOUND", "faction": "savior", "minigame": "cryo", "where": "CRYO POD SCREEN", "radiation": "LOW",
		"goal": "Stabilise the failing cryo pods so the supervisor's pod lid releases."},
	"a2": {"title": "PULL THE PLUG", "faction": "antithesis", "minigame": "fuses", "where": "FUSE BOX", "radiation": "MED",
		"goal": "Pull the fire-suppression fuses in the order 3, 1, 4, 2."},
	"s2": {"title": "MAP HOME", "faction": "savior", "minigame": "navigation", "where": "BRIDGE NAV SCREEN", "radiation": "LOW",
		"goal": "Fly the route through the debris so the nav computer saves the course home."},
}

# pairs of quest ids available in each round; picking one skips the other in that round
const ROUNDS := [["c1", "a1"], ["c2", "s1"], ["a2", "s2"]]

# round 1 intro conversation with voss and wren
const INTRO_1 := [
	"* The main screen flickers on. A Halcyon Orbital logo spins in the corner.",
	"VOSS: Good morning, Contractor 0447! This is Director Marla Voss of Halcyon Orbital. On behalf of the whole Halcyon family, welcome to Nereid Station.",
	"VOSS: Fourteen months ago the reactor had what our lawyers call \"an event\", and the crew was evacuated. You're here to get the station running again.",
	[
		["All of them?", ["VOSS: Most of them. The evacuation shuttle had a seating limit. Moving on!"]],
		["What kind of event?", ["VOSS: The kind we don't discuss on recorded lines. Moving on!"]],
	],
	"VOSS: First priority: the reactor's coolant lines are clogged and the core is running hot. Please flush them using the valve levers in the Engine Room.",
	"* The screen jitters. Voss freezes mid-smile, and red static creeps in from the edges.",
	"WREN: Sorry, sorry. Didn't mean to cut her off. Actually, I did. Hi.",
	"WREN: Name's Wren. We're the Antithesis. You haven't heard of us because Halcyon pays a lot of money to keep it that way.",
	"WREN: Let me guess. She told you the crew was evacuated. Did she leave out the part about the seats?",
	[
		["Who are you people?", ["WREN: Ex-Halcyon. People who read the small print. We want this station shut down for good, and we want you out of their hands."]],
		["Why should I trust you?", ["WREN: You shouldn't. Trust is for people with options. You have two now, which is one more than you had this morning."]],
	],
	"WREN: Here's my offer. Halcyon watches you through a relay wired into the Maintenance screen. Rewire it and they're blind. Low radiation, ten minutes of work. Compare that to flushing coolant in a room that glows.",
	"* The static pulls back. Voss finishes her smile as if nothing happened.",
	"VOSS: ...as I was saying, the coolant flush. Our logs show a short interruption in your feed. Is everything all right, 0447?",
]

# round 2 intro conversation introducing lark alongside voss and wren
const INTRO_2 := [
	"* The screen goes black. A thin green line appears and starts to move whenever someone speaks.",
	"LARK: Don't say anything. Not out loud, anyway. Both of them record this microphone.",
	"LARK: My name's Lark. I was a flight controller for Halcyon, and I was on shift the day they evacuated this station.",
	"LARK: The shuttle had nine seats and there were twelve crew. Halcyon called it \"a resource decision\". I called it something else, and then I quit.",
	"LARK: You're Ellis, right? Not 0447. Ellis.",
	[
		["What do you want?", ["LARK: I want you to go home. That's it. That's the whole plan."]],
		["Are you with Wren?", ["LARK: No. Wren wants Halcyon to lose and doesn't much care what else gets lost along the way. That includes you."]],
	],
	"LARK: The three who didn't get a seat went into the cryo pods. The pods have been failing ever since. One of them was the shift supervisor, and the spare shuttle keycard is sealed in with her.",
	"* The green line goes flat. Voss's logo comes back, and Wren's static crowds in next to it. For a moment all three share the screen like an awkward family photo.",
	"VOSS: There appears to be a third party on this channel. Halcyon does not recognise third parties.",
	"WREN: Ooh, a newcomer. Hi, Lark. Still trying to save everyone one at a time?",
	"LARK: Just the one this time.",
	"VOSS: The air scrubbers are clogged. Please replace the filters so the station stays habitable for the next crew. (pause) And for you, of course. For now.",
	"LARK: Stabilise the cryo pods and the supervisor's lid will release. Radiation is low there. You've had enough.",
	"WREN: Nothing from me this round, friend. I'm saving the fun one for later.",
]

# round 3 intro conversation before the final pair of quests
const INTRO_3 := [
	"* The screen splits three ways. Nobody looks happy about sharing.",
	"VOSS: Final stretch, 0447! Your review is nearly complete. Halcyon has no further tasks for you this round, only its continued confidence.",
	"WREN: There's a fuse box for the fire-suppression system. It doubles as a tracker. Pull those fuses and Halcyon can't lock you in a room \"by accident\". Pull them in this order: 3, 1, 4, 2.",
	"LARK: I need the course home. The nav computer on the Bridge can plot it, but the route runs through debris. Fly it once and the computer saves the course. Low radiation again. I'm picking the easy ones on purpose.",
]

# ordered list of round intro scripts
const INTROS := [INTRO_1, INTRO_2, INTRO_3]

# dialogue reactions played when turning in each completed quest
const TURN_INS := {
	"c1": [
		"VOSS: Coolant flow is at 96 percent. Wonderful work! I've added a gold star to your file. It's digital, so it doesn't weigh anything.",
		"WREN: (through static) The glowing room, and no suit? She must really like you.",
	],
	"a1": [
		"WREN: That's it, they're blind. Doesn't that feel better?",
		"VOSS: (crackling) 0447, we're seeing a gap in your telemetry. Please stay where you are. Please stay where-",
		"WREN: She'll be back. They always come back. But she can't see what you're doing anymore.",
	],
	"c2": [
		"* The scrubbers take a long, deep breath. The air tastes a little less like old coins.",
		"VOSS: Air quality restored! The next crew will thank you. They won't know your name, but they will thank you.",
	],
	"s1": [
		"* The supervisor's pod lid hisses open. Clipped inside is a keycard with a small shuttle printed on it, and a sticky note that says \"Sorry. - M.\"",
		"LARK: You've got it. Good. Keep it on you, and don't wave it at the screen.",
		"VOSS: 0447, our inventory shows that a company asset has left its container. Please return it.",
	],
	"a2": [
		"* The last fuse comes out with a soft pop. Somewhere, a sprinkler system that will never sprinkle again goes to sleep.",
		"WREN: See? Easy. Now nobody can seal a door on you.",
		"LARK: Ellis... that wasn't a tracker.",
	],
	"s2": [
		"* COURSE SAVED. The file is called route_home_FINAL_v3. Someone has tried this before.",
		"LARK: That's the course. Keycard and charts, that's everything we need.",
		"VOSS: 0447, a large file has just left our network. Downloading company data without a ticket violates section 9 of your contract.",
	],
}

# lines spoken by the faction whose quest you turned down in a round
const DECLINES := {
	"company": "VOSS: Halcyon has noted that you prioritised a personal project. It's been added to your file.",
	"antithesis": "WREN: No hard feelings, friend. Well, some hard feelings.",
	"savior": "LARK: That's okay. Just stay alive long enough to change your mind.",
}

# closing dialogue after all three rounds are turned in
const FINALE := [
	"* Somewhere below you, the elevator chimes. A new button has lit up: 3. Nobody pressed it, which is somehow worse.",
	"VOSS: Please report to the Command Deck on Floor 3 for your final review.",
	"WREN: Floor 3. See you there, friend.",
	"LARK: Whatever happens up there, Ellis, keep moving.",
]

# states tracking where the player is in the story and quest loop
enum Stage { NEW, TALKING, BOARD, CONFIRM, ON_QUEST, REPORT, DONE }

var stage: Stage = Stage.NEW
var round_index: int = 0
# score counter per faction
var points: Dictionary = {"company": 0, "antithesis": 0, "savior": 0}
var active_quest: String = ""
var pending_quest: String = ""
var completed_quests: Array[String] = []

# current wrapped lines on screen, remaining dialogue queue, and reply options
var page: Array[String] = []
var queue: Array = []
var choices: Array = []
# true when the current page is full and waiting for the player to type next
var waiting_next: bool = false
# callback run once the current dialogue queue finishes
var after_dialogue: Callable


func get_title() -> String:
	return "MAIN SCREEN"


func start() -> void:
	active = true
	# resume from current story stage without resetting progress
	match stage:
		Stage.NEW:
			_play(INTROS[0], _show_board)
		Stage.REPORT:
			_turn_in()
		Stage.ON_QUEST:
			_new_page()
			_add_line("* Your order is still open. Everyone is waiting.")
	screen_changed.emit()


func is_minigame_open(minigame_id: String) -> bool:
	# a minigame is unlocked only while on a quest that matches its id
	return stage == Stage.ON_QUEST and QUESTS[active_quest]["minigame"] == minigame_id


func complete_minigame(minigame_id: String) -> bool:
	if not is_minigame_open(minigame_id):
		return false
	stage = Stage.REPORT
	_new_page()
	_add_line("* ORDER COMPLETE. The main screen chimes, waiting for you to report in.")
	screen_changed.emit()
	return true


func _commands() -> Array[String]:
	# return valid commands depending on current story stage
	match stage:
		Stage.TALKING:
			if waiting_next:
				return ["next"]
			var replies: Array[String] = []
			for i in choices.size():
				replies.append(str(i + 1))
			return replies
		Stage.BOARD:
			var accepts: Array[String] = []
			for id: String in ROUNDS[round_index]:
				accepts.append("accept " + id)
			return accepts
		Stage.CONFIRM:
			return ["confirm", "cancel"]
		Stage.ON_QUEST:
			if DEBUG_SKIP:
				return ["skip"]
	return []


func _run_command(words: PackedStringArray) -> String:
	match stage:
		Stage.TALKING:
			return _talking_command(words)
		Stage.BOARD:
			return _board_command(words)
		Stage.CONFIRM:
			return _confirm_command(words)
		Stage.ON_QUEST:
			if DEBUG_SKIP and words[0] == "skip":
				complete_minigame(QUESTS[active_quest]["minigame"])
				_turn_in()
				return "DEBUG: ORDER MARKED COMPLETE."
	return UNKNOWN


func _talking_command(words: PackedStringArray) -> String:
	if waiting_next:
		if words[0] != "next":
			return "TYPE 'next' TO CONTINUE."
		waiting_next = false
		_new_page()
		_advance()
		return ""

	if not words[0].is_valid_int():
		return "TYPE THE NUMBER OF YOUR REPLY."
	var pick: int = words[0].to_int() - 1
	if pick < 0 or pick >= choices.size():
		return "NO SUCH REPLY."
	var reply: Array = choices[pick]
	choices = []
	_new_page()
	_add_line("> " + reply[0])
	# splice chosen reply branch lines right in front of the remaining dialogue queue
	var branch: Array = reply[1]
	queue = branch + queue
	_advance()
	return ""


func _board_command(words: PackedStringArray) -> String:
	if words[0] != "accept" or words.size() != 2:
		return "TYPE 'accept' AND A QUEST CODE, E.G. accept " + ROUNDS[round_index][0]
	var id: String = words[1]
	var quest_round: int = _round_of(id)
	if quest_round == -1:
		return "NO SUCH QUEST."
	if quest_round < round_index:
		return "That offer has expired. Choices on this station come with a door that closes behind you."
	if quest_round > round_index:
		return "THAT OFFER ISN'T ON THE BOARD YET."
	pending_quest = id
	stage = Stage.CONFIRM
	return "SELECTED: " + _quest_label(id)


func _confirm_command(words: PackedStringArray) -> String:
	if words[0] == "cancel":
		pending_quest = ""
		stage = Stage.BOARD
		return "SELECTION CLEARED."
	if words[0] != "confirm":
		return "TYPE 'confirm' OR 'cancel'."

	active_quest = pending_quest
	pending_quest = ""
	# collect decline lines from the unchosen quest(s) in this round
	var reactions: Array = []
	for id: String in ROUNDS[round_index]:
		if id != active_quest:
			reactions.append(DECLINES[QUESTS[id]["faction"]])
	_play(reactions, _start_quest)
	return "ORDER ACCEPTED: " + _quest_label(active_quest)


func _show_board() -> void:
	stage = Stage.BOARD


func _start_quest() -> void:
	stage = Stage.ON_QUEST


func _turn_in() -> void:
	var faction: String = QUESTS[active_quest]["faction"]
	points[faction] += 1
	completed_quests.append(active_quest)
	quest_turned_in.emit(active_quest, faction)

	var lines: Array = TURN_INS[active_quest].duplicate()
	# tweak lark's line if s2 is completed without having recovered the s1 keycard
	if active_quest == "s2" and not completed_quests.has("s1"):
		lines[1] = "LARK: That's the course. We still don't have the keycard. I'll think of something."
	lines.append(PAGE_BREAK)
	active_quest = ""
	_play(lines, _next_round)


func _next_round() -> void:
	round_index += 1
	if round_index < ROUNDS.size():
		_play(INTROS[round_index], _show_board)
	else:
		_play(FINALE, _finish)


func _finish() -> void:
	stage = Stage.DONE


func _play(entries: Array, then: Callable) -> void:
	stage = Stage.TALKING
	queue = entries.duplicate()
	choices = []
	waiting_next = false
	after_dialogue = then
	_new_page()
	_advance()


func _advance() -> void:
	while not queue.is_empty():
		var entry: Variant = queue[0]
		# arrays inside dialogue represent player reply choices
		if entry is Array:
			queue.pop_front()
			choices = entry
			return
		var text: String = entry
		if text == PAGE_BREAK:
			queue.pop_front()
			if not page.is_empty():
				waiting_next = true
				return
			continue
		var wrapped: Array[String] = _wrap(text)
		# pause for next if adding this line would overflow PAGE_LINES
		if not page.is_empty() and page.size() + wrapped.size() > PAGE_LINES:
			waiting_next = true
			return
		queue.pop_front()
		page.append_array(wrapped)
	after_dialogue.call()


func _new_page() -> void:
	page.clear()


func _add_line(text: String) -> void:
	page.append_array(_wrap(text))


func _wrap(text: String) -> Array[String]:
	# swap leading "* " narration prefix to "~ "
	if text.begins_with("* "):
		text = "~ " + text.substr(2)
	var lines: Array[String] = []
	var line: String = ""
	for word: String in text.split(" ", false):
		if line.is_empty():
			line = word
		elif line.length() + 1 + word.length() > WRAP_WIDTH:
			lines.append(line)
			# indent continuation lines slightly for readability
			line = "    " + word
		else:
			line += " " + word
	if not line.is_empty():
		lines.append(line)
	return lines


func _round_of(id: String) -> int:
	for r in ROUNDS.size():
		if id in ROUNDS[r]:
			return r
	return -1


func _quest_label(id: String) -> String:
	return "%s %s (%s)" % [id.to_upper(), QUESTS[id]["title"], FACTION_NAMES[QUESTS[id]["faction"]]]


func _draw_screen() -> String:
	var lines: Array[String] = []
	var round_text: String = "ROUND %d/%d" % [mini(round_index + 1, ROUNDS.size()), ROUNDS.size()]
	lines.append("  NEREID STATION // MAIN SCREEN" + " ".repeat(25) + round_text)
	lines.append(RULE)
	for line in page:
		lines.append("  " + line)
	# pad blank lines so the footer stays in a consistent spot
	for i in PAGE_LINES - page.size():
		lines.append("")
	lines.append(RULE)
	lines.append_array(_footer())
	return "\n".join(lines)


func _footer() -> Array[String]:
	# render stage-specific instructions and options at the bottom of the screen
	var out: Array[String] = []
	match stage:
		Stage.NEW:
			out.append("  INCOMING TRANSMISSION. TYPE 'use' AT THE TERMINAL.")
		Stage.TALKING:
			if waiting_next:
				out.append("  [ TYPE 'next' TO CONTINUE ]")
			else:
				for i in choices.size():
					out.append("  %d. \"%s\"" % [i + 1, choices[i][0]])
		Stage.BOARD, Stage.CONFIRM:
			out.append("  QUEST BOARD - CHOOSE ONE, THE OTHERS WILL BE GONE FOR GOOD")
			for id: String in ROUNDS[round_index]:
				var mark: String = ">" if id == pending_quest else " "
				out.append(" %s %s - %s - RAD %s" % [mark, _quest_label(id), QUESTS[id]["where"], QUESTS[id]["radiation"]])
			if stage == Stage.CONFIRM:
				out.append("  CONFIRM %s? TYPE 'confirm' OR 'cancel'." % pending_quest.to_upper())
		Stage.ON_QUEST:
			out.append("  ACTIVE ORDER: " + _quest_label(active_quest))
			out.append("  WHERE: " + QUESTS[active_quest]["where"])
			for line in _wrap(QUESTS[active_quest]["goal"]):
				out.append("  " + line)
		Stage.REPORT:
			out.append("  ORDER COMPLETE. TYPE 'use' HERE TO REPORT IN.")
		Stage.DONE:
			out.append("  FLOOR 3 UNLOCKED. TO BE CONTINUED...")
	return out
