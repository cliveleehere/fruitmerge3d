extends RefCounted

const SAVE_PATH := "user://high_score.cfg"

var best := 0
var _config := ConfigFile.new()
var _path: String

func _init(path := SAVE_PATH):
	_path = path
	_load()

func _load():
	if not _path.is_empty() and _config.load(_path) == OK:
		var saved: Variant = _config.get_value("score", "best", 0)
		if saved is int:
			best = maxi(best, saved)

## Keep the record in memory across rounds even if the device cannot persist it.
func record(score: int) -> bool:
	_load()
	if score <= best:
		return false
	best = score
	_config.set_value("score", "best", best)
	if not _path.is_empty():
		_config.save(_path)
	return true
