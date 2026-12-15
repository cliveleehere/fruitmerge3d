extends AudioStreamPlayer
## The supermarket music loops via its import settings. Keep the playback
## position across scene reloads so Play again doesn't restart the track.

const MUSIC := preload("res://game/sounds/ghost_of_shepards_pie.ogg")

static var _resume_at := 0.0

func _ready():
	stream = MUSIC
	# The shop's music plays on while the help screen pauses the game.
	process_mode = Node.PROCESS_MODE_ALWAYS
	play(_resume_at)

func _exit_tree():
	_resume_at = get_playback_position()
