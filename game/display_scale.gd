extends Node
## An autoload. In the web build, draws the UI at the screen's pixel density.
## The page's canvas has every device pixel (a phone has about three per
## point), and the UI is laid out in pixels, so without this it comes out a
## third of the size on a phone: too small to read or tap.
##
## On very dense screens it also draws the 3D world at fewer pixels than the
## screen has: on a phone that is about 3 million a frame, hard work for its
## GPU, and at that density the difference is hard to see.

## Pixel densities above this draw the 3D world at this many pixels per point
## instead.
const MAX_3D_DENSITY := 2.0

func _ready():
	if not OS.has_feature("web"):
		return
	var density := DisplayServer.screen_get_scale()
	if density <= 0.0:
		return
	var window := get_tree().root
	window.content_scale_factor = density
	if density > MAX_3D_DENSITY:
		window.scaling_3d_scale = MAX_3D_DENSITY / density
