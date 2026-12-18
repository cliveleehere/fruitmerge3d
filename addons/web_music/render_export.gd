@tool
extends EditorExportPlugin
## Strip the lights and convert the meshes in the exported copy only.
const WEB := "res://web/render/"
const DESKTOP_SHADERS := [
	"res://cursor/drop_shadow.gdshader",
	"res://level/cart_side.gdshader", "res://level/cart_frame.gdshader",
	"res://level/cart_floor.gdshader", "res://level/cart_fade.gdshaderinc",
	"res://level/cart_wire_shadows.gdshaderinc", "res://level/ceiling_lights.gdshaderinc",
	"res://level/store_floor.gdshader", "res://level/store_room.gdshader",
]

func _get_name() -> String:
	return "CartfulWebRendering"

func _begin_customize_scenes(_platform: EditorExportPlatform, features: PackedStringArray) -> bool:
	return features.has("web")

func _begin_customize_resources(_platform: EditorExportPlatform, features: PackedStringArray) -> bool:
	return features.has("web")

func _get_customization_configuration_hash() -> int:
	return FileAccess.get_md5(get_script().resource_path).hash()

func _customize_scene(scene: Node, path: String) -> Node:
	if path != "res://game.tscn":
		return null
	for node in scene.get_children():
		if node is DirectionalLight3D:
			node.free()
	return scene

func _customize_resource(resource: Resource, path: String) -> Resource:
	if not resource is ArrayMesh or not path.begins_with("res://fruit/models/"):
		return null
	var model := resource.duplicate() as ArrayMesh
	for i in model.get_surface_count():
		var source := model.surface_get_material(i) as BaseMaterial3D
		var material := ShaderMaterial.new()
		material.shader = load(WEB + "solid.gdshader")
		if source:
			material.set_shader_parameter("gloss", 1.0 - source.roughness)
			material.set_shader_parameter("albedo", source.albedo_color)
		model.surface_set_material(i, material)
	return model

func _export_file(path: String, _type: String, features: PackedStringArray):
	if features.has("web"):
		if path in DESKTOP_SHADERS:
			skip()
	elif path.begins_with(WEB):
		skip()

func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int):
	if features.has("web"):
		add_file(WEB + "wire_mask.png", _bake_mask().save_png_to_buffer(), false)

## R = plain side, G = side with a diagonal (mirrored for the other side),
## B = square floor. UV space keeps the grid aligned when the cart tapers.
func _bake_mask() -> Image:
	const SIZE := 256
	var field := (load("res://level.tscn") as PackedScene).instantiate() as PlayField
	var width := field.half_width + field.bottom_half_width
	var height := Vector2(field.height, field.half_width - field.bottom_half_width).length()
	var base := field.bottom_half_width * 2.0
	var across := width * height / Vector2(width, height).length()
	field.free()
	var mask := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		var v := (y + 0.5) / SIZE
		var row := _shadow(v, PlayField.GRID_ROWS, height)
		var floor_row := _shadow(v, PlayField.GRID_COLUMNS, base)
		for x in SIZE:
			var u := (x + 0.5) / SIZE
			var side := maxf(row, _shadow(u, PlayField.GRID_COLUMNS, width))
			var diagonal := _stripe(absf(u - v) * across, PlayField.TUBE)
			var floor_mask := maxf(floor_row, _shadow(u, PlayField.GRID_COLUMNS, base))
			var shadows := Vector3(side, maxf(side, diagonal), floor_mask)
			var tint := Vector3.ONE - shadows * PlayField.WIRE_SHADOW_STRENGTH
			mask.set_pixel(x, y, Color(tint.x, tint.y, tint.z))
	return mask

func _shadow(uv: float, lines: int, size: float) -> float:
	var cell := uv * (lines + 1)
	var distance := absf(cell - roundf(cell)) * size / (lines + 1)
	var width := PlayField.TUBE if roundi(cell) in [0, lines + 1] else PlayField.WIRE
	return _stripe(distance, width)

func _stripe(distance: float, width: float) -> float:
	return 1.0 - smoothstep(width * 0.625, width * 2.5, distance)
