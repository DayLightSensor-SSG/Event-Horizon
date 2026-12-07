class_name MinigameScreen
extends Label

# phosphor green text color matching the terminal theme
const PHOSPHOR_GREEN := Color(0.2, 1.0, 0.25, 1.0)
# dark background color for the screen label
const CRT_BLACK := Color(0.01, 0.03, 0.01, 1.0)
# fallback text shown when no minigame is attached
const IDLE_TEXT := "\n\n  NO TASK LOADED.\n  AWAITING INPUT..."

# font size used to render minigame text
@export var font_size: int = 18

# minigame currently being displayed by this label
var minigame: Minigame = null


func _ready() -> void:
	# set up a sharp monospace font without anti-aliasing
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Courier New", "Liberation Mono", "Monospace"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	add_theme_font_override("font", font)
	add_theme_font_size_override("font_size", font_size)
	add_theme_color_override("font_color", PHOSPHOR_GREEN)

	# add dark crt background box with inner padding
	var background := StyleBoxFlat.new()
	background.bg_color = CRT_BLACK
	background.set_content_margin_all(12)
	add_theme_stylebox_override("normal", background)
	refresh()


func show_minigame(game: Minigame) -> void:
	# disconnect from old minigame signals before switching to a new one
	if minigame != null and minigame.screen_changed.is_connected(refresh):
		minigame.screen_changed.disconnect(refresh)
	minigame = game
	# redraw automatically whenever the minigame updates its display
	if minigame != null:
		minigame.screen_changed.connect(refresh)
	refresh()


func refresh() -> void:
	# render the active minigame or show idle text if null
	text = IDLE_TEXT if minigame == null else minigame.render()
