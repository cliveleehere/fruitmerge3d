extends AudioStreamPlayer
## The supermarket's background music, a bossa nova track (its import settings
## loop it). Play again reloads the scene, which would restart the song every
## game; carrying on from where it was keeps it feeling like the shop's music
## rather than the game's.

const MUSIC := preload("res://game/sounds/music_for_videos-jazz-bossa-nova-163669.mp3")

static var _resume_at := 0.0

func _ready():
	stream = MUSIC
	# The shop's music plays on while the help screen pauses the game.
	process_mode = Node.PROCESS_MODE_ALWAYS
	play(_resume_at)

func _exit_tree():
	_resume_at = get_playback_position()
