extends AudioStreamPlayer
## Keep a single player across Play again. The web shell streams its own
## copy so Godot never loads or decodes the entire track in a browser.

func _ready():
	if OS.has_feature("web"):
		return
	stream = load("res://game/sounds/ghost_of_shepards_pie.ogg")
	volume_db = -12.0
	# The shop's music plays on while the help screen pauses the game.
	process_mode = Node.PROCESS_MODE_ALWAYS
	play()
