extends RefCounted

## Use the baked peach for icons and splash renders so the atlas, crease
## and two leaves stay in sync with the playable model.
func build() -> ArrayMesh:
	return preload("res://fruit/models/peach.tres").duplicate()
