@tool
extends Node3D
## Kept simple: it's a backdrop seen from afar, so each product is one low-poly
## shape, one row deep, and the fridges are plain cabinets with glowing doors.
##
## All the shelf parts and products are drawn as one MultiMesh per shape and
## material, so the hundreds of items cost a handful of draws. The layout is
## random but seeded, so the shop is the same every game.

var _web := false
@export_storage var baked := false

## Half the width of the room, and its height.
@export var room_half_size := 11.0
@export var room_height := 6.5
## Distance from the box to the ring of shelves.
@export var inner_ring := 4.2
## Changes the layout of the products.
@export var layout_seed := 7
@export var show_department_signs := true

## Everything in the shop is big and chunky, with few parts: seen from the play
## field, small parts and thin edges are only a pixel or two across and shimmer
## (aliasing).
const UNIT := Vector3(2.5, 2.0, 0.6)
## The top shelf sits well below the top of the unit: level with it, its thin
## front edge and the empty board behind shimmered (aliasing).
const SHELVES := [0.2, 0.92, 1.64]
const BOARD := 0.08
const SHELF_COLOR := Color(0.9, 0.91, 0.92)
const BACK_COLOR := Color(0.78, 0.8, 0.82)
const KICK_COLOR := Color(0.25, 0.27, 0.3)
const PRICE_COLORS := [Color(1.0, 0.85, 0.15), Color(0.95, 0.25, 0.25)]

const DEPARTMENTS := [
	{sign = "FRUITS", color = Color(0.9, 0.3, 0.2), stock = "fruit"},
	{sign = "BAKERY", color = Color(0.85, 0.5, 0.15), stock = "bakery"},
	{sign = "VEGETABLES", color = Color(0.2, 0.62, 0.25), stock = "vegetables"},
	{sign = "DRINKS", color = Color(0.6, 0.3, 0.8), stock = "drinks"},
]

const PACKAGING := [
	Color(0.9, 0.15, 0.15), Color(1.0, 0.55, 0.05), Color(1.0, 0.85, 0.1),
	Color(0.2, 0.65, 0.25), Color(0.15, 0.45, 0.9), Color(0.55, 0.25, 0.75),
	Color(0.95, 0.4, 0.6), Color(0.1, 0.7, 0.75), Color(0.95, 0.95, 0.95),
	Color(0.2, 0.2, 0.25),
]
const BREAD := [Color(0.78, 0.5, 0.22), Color(0.62, 0.36, 0.15), Color(0.9, 0.7, 0.4)]
## [top, cup]. The cups are bright so each block reads as one flavour from
## across the shop.
const MUFFINS := [
	[Color(0.88, 0.64, 0.3), Color(0.95, 0.6, 0.7)],   # vanilla, pink cup
	[Color(0.36, 0.2, 0.1), Color(0.95, 0.94, 0.9)],   # chocolate, white cup
	[Color(0.8, 0.58, 0.32), Color(0.45, 0.6, 0.92)],  # blueberry, blue cup
]
const LOAF_COLOR := Color(0.9, 0.7, 0.42)
const VEGETABLE_COLORS := {
	cucumbers = [Color(0.15, 0.4, 0.12)],
	eggplants = [Color(0.3, 0.1, 0.32)],
	red_peppers = [Color(0.85, 0.1, 0.08)],
	yellow_peppers = [Color(1.0, 0.8, 0.1)],
	corn = [Color(0.98, 0.8, 0.25)],
	lettuce = [Color(0.6, 0.85, 0.4)],
}
const VEGETABLE_GREEN := Color(0.3, 0.55, 0.2)

var _rng := RandomNumberGenerator.new()
## Parts gathered while building: shape and material name -> {transforms, colors}.
var _parts := {}
var _meshes := {}
var _materials := {}
const ShelfShadows := preload("res://level/shelf_shadows.gd")
var _shelves: ShelfShadows

func _ready():
	if Engine.is_editor_hint():
		return
	if baked:
		# Headless exports cannot read back a renderer's MultiMesh buffer.
		# Upload the packed transforms and colors in one call per batch.
		for batch in get_children():
			if batch is MultiMeshInstance3D:
				batch.multimesh.buffer = batch.get_meta(&"stock")
		return
	var field := PlayField.find(get_tree())
	if field:
		global_position = Vector3(field.global_position.x, field.world_ground_y(), field.global_position.z)
	build_store(false, false)

## Exported layouts include the fixtures, inventory and collisions.
func build_store(web: bool, bake: bool):
	_web = web
	baked = bake
	_rng.seed = layout_seed
	_make_shapes()
	_shelves = ShelfShadows.new(UNIT, BOARD, SHELVES, 4 * UNITS_PER_SIDE)
	_build_room()
	var fixtures := StaticBody3D.new()
	add_child(fixtures)
	var width := room_half_size * 2.0
	_add_box(fixtures, Vector3(width, 0.2, width), Vector3.UP * (PlayField.FLOOR_COLLISION_RAISE - 0.1))
	for side in 4:
		var offsets: Array = []
		for u in UNITS_PER_SIDE:
			offsets.append((u - (UNITS_PER_SIDE - 1) * 0.5) * UNIT.x)
		_build_side(side, inner_ring, offsets, DEPARTMENTS[side].stock)
		# One continuous face per row, including the projecting price strips.
		var normal := _side_normal(side)
		var center := normal * (inner_ring + UNIT.z * 0.5) + Vector3.UP * UNIT.y * 0.5
		_add_box(fixtures, Vector3(UNIT.x * UNITS_PER_SIDE, UNIT.y, UNIT.z + 0.06), center, Basis.looking_at(normal))
		if show_department_signs:
			_hang_sign(side, DEPARTMENTS[side])
	_shelves.atlas.convert(Image.FORMAT_L8)
	var mask := ImageTexture.create_from_image(_shelves.atlas)
	var fixture: Material = _materials.solid.duplicate()
	if _web:
		fixture.set_shader_parameter("wire_mask", mask)
	else:
		fixture.albedo_texture = mask
		fixture.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_add_mesh(_shelves.finish(), fixture, Transform3D.IDENTITY)
	_shelves = null
	for side in 4:
		_build_fridges(side)
	_draw_parts()

func _add_box(body: StaticBody3D, size: Vector3, center: Vector3, turn := Basis.IDENTITY):
	var box := BoxShape3D.new()
	box.size = size
	var collision := CollisionShape3D.new()
	collision.shape = box
	collision.transform = Transform3D(turn, center)
	body.add_child(collision)

## Shared by the vegetables, rolls and muffin tops. Three octagonal rings
## and two poles keep the full width and height without collapsed triangles.
func _produce_mesh() -> ArrayMesh:
	const SIDES := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 5:
		var phi := PI * ring / 4
		for i in (1 if ring == 0 or ring == 4 else SIDES):
			# Stagger the rings by half a side to soften the outline of long rolls.
			var theta := TAU * (i + (ring - 1) * 0.5) / SIDES
			var normal := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			st.set_normal(normal)
			st.add_vertex(normal * 0.5)
	for i in SIDES:
		var a := 1 + i
		var b := 1 + (i + 1) % SIDES
		for index in [0, a, b]:
			st.add_index(index)
		for band in 2:
			for index in [a, a + SIDES, b, b, a + SIDES, b + SIDES]:
				st.add_index(index)
			a += SIDES
			b += SIDES
		for index in [a, 1 + 3 * SIDES, b]:
			st.add_index(index)
	return st.commit()

func _make_shapes():
	var cube := BoxMesh.new()
	var can := CylinderMesh.new()
	can.top_radius = 0.5
	can.bottom_radius = 0.5
	can.height = 1.0
	can.radial_segments = 8
	can.rings = 0
	var ball := _produce_mesh()
	var gable := PrismMesh.new()
	var cup := CylinderMesh.new()
	cup.top_radius = 0.5
	cup.bottom_radius = 0.38
	cup.height = 1.0
	cup.radial_segments = 8
	cup.rings = 0
	# The dome covers the rim and the base sits flush against the board.
	cup.cap_top = false
	cup.cap_bottom = false
	_meshes = {cube = cube, can = can, ball = ball, gable = gable, cup = cup}
	if _web:
		var shelf := ShaderMaterial.new()
		shelf.shader = load("res://web/render/solid.gdshader")
		shelf.set_shader_parameter("shading", 0.75)
		var door := shelf.duplicate() as ShaderMaterial
		door.set_shader_parameter("shading", 0.0)
		_materials = {solid = shelf, glow = door}
		return
	var solid := StandardMaterial3D.new()
	solid.vertex_color_use_as_albedo = true
	solid.roughness = 0.55
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials = {solid = solid, glow = glow}

func _part(frame: Transform3D, shape: String, center: Vector3, size: Vector3, color: Color, material := "solid", turn := Basis.IDENTITY):
	var key := shape + "/" + material
	if not _parts.has(key):
		_parts[key] = {transforms = [], colors = []}
	_parts[key].transforms.append(frame * Transform3D(turn * Basis.from_scale(size), center))
	_parts[key].colors.append(color)

func _draw_parts():
	for key: String in _parts:
		var entry: Dictionary = _parts[key]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _meshes[key.get_slice("/", 0)]
		multimesh.instance_count = entry.transforms.size()
		var instance := MultiMeshInstance3D.new()
		if baked:
			instance.set_meta(&"stock", _pack_stock(entry))
		else:
			for i in multimesh.instance_count:
				multimesh.set_instance_transform(i, entry.transforms[i])
				multimesh.set_instance_color(i, entry.colors[i])
		instance.multimesh = multimesh
		instance.material_override = _materials[key.get_slice("/", 1)]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	_parts.clear()

## MultiMesh's 3D buffer uses three rows of four floats, then RGBA.
func _pack_stock(entry: Dictionary) -> PackedFloat32Array:
	var stock := PackedFloat32Array()
	for i in entry.transforms.size():
		var t: Transform3D = entry.transforms[i]
		var c: Color = entry.colors[i]
		stock.append_array(PackedFloat32Array([
			t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
			t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
			t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z,
			c.r, c.g, c.b, c.a]))
	return stock

func _build_room():
	var size := room_half_size * 2.0
	var center := global_position if is_inside_tree() else position
	var room_center := Vector2(center.x, center.z)
	var room_shader: Shader = load("res://level/store_room.gdshader")
	var floor_material := ShaderMaterial.new()
	floor_material.shader = load("res://level/store_floor.gdshader")
	floor_material.set_shader_parameter("room_center", room_center)
	floor_material.set_shader_parameter("room_half_size", room_half_size)
	floor_material.set_shader_parameter("ceiling_y", center.y + room_height)
	var floor_mesh := ShelfShadows.floor_mesh(room_half_size, inner_ring, UNIT.x * UNITS_PER_SIDE, UNIT.z)
	# Just under the cart's wheels, so the two never flicker against each other.
	_add_mesh(floor_mesh, floor_material, Transform3D(Basis.IDENTITY, Vector3(0, -0.005, 0)))

	var wall_material := ShaderMaterial.new()
	wall_material.shader = room_shader
	wall_material.set_shader_parameter("part", 0)
	var wall_mesh := QuadMesh.new()
	wall_mesh.size = Vector2(size, room_height)
	for side in 4:
		var outward := _side_normal(side)
		var turn := Basis.looking_at(outward)
		_add_mesh(wall_mesh, wall_material, Transform3D(turn, outward * room_half_size + Vector3.UP * room_height * 0.5))

	var ceiling_material := ShaderMaterial.new()
	ceiling_material.shader = room_shader
	ceiling_material.set_shader_parameter("part", 1)
	ceiling_material.set_shader_parameter("room_center", room_center)
	ceiling_material.set_shader_parameter("room_half_size", room_half_size)
	var ceiling_mesh := PlaneMesh.new()
	ceiling_mesh.size = Vector2(size, size)
	ceiling_mesh.flip_faces = true  # Seen from below.
	_add_mesh(ceiling_mesh, ceiling_material, Transform3D(Basis.IDENTITY, Vector3(0, room_height, 0)))

func _add_mesh(mesh: Mesh, material: Material, xform: Transform3D):
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.transform = xform
	add_child(instance)

func _side_normal(side: int) -> Vector3:
	return [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][side]

func _build_side(side: int, distance: float, offsets: Array, stock: String):
	var outward := _side_normal(side)
	var along := outward.cross(Vector3.UP)
	# -z faces away from the middle, so the shelves' fronts (+z) face it.
	var turn := Basis.looking_at(outward)
	for offset: float in offsets:
		var at := outward * (distance + UNIT.z * 0.5) + along * offset
		_shelf_unit(Transform3D(turn, at), stock, offset * along.dot(turn.x))

func _shelf_unit(frame: Transform3D, stock: String, row_x: float):
	var w := UNIT.x
	var h := UNIT.y
	var d := UNIT.z
	# Divider centers sit on bay boundaries, so each covers half a board.
	var span := w - BOARD
	_shelves.panel(frame, Vector3(0, h * 0.5, (BOARD - d) * 0.5), Vector3(span, h, BOARD), BACK_COLOR)
	for x in [-w * 0.5, w * 0.5]:
		_shelves.panel(frame, Vector3(x, h * 0.5, 0), Vector3(BOARD, h, d), SHELF_COLOR)
	var price_color: Color = PRICE_COLORS[_rng.randi() % PRICE_COLORS.size()]
	for i in SHELVES.size():
		var y: float = SHELVES[i]
		if i == 0:
			_shelves.shelf(frame, Vector3(0, y * 0.5, 0), Vector3(span, y, d - 0.02), KICK_COLOR)
		else:
			_shelves.shelf(frame, Vector3(0, y - BOARD * 0.5, 0), Vector3(span, BOARD, d), SHELF_COLOR)
		_part(frame, "cube", Vector3(0, y - 0.05, d * 0.5 + 0.01), Vector3(span, 0.1, 0.02), price_color)
		var ceiling: float = SHELVES[i + 1] - BOARD - 0.05 if i < SHELVES.size() - 1 else h
		_stock_shelf(frame, i, y, ceiling - y, stock, row_x)

## Bottom shelf first. The same shelf of every unit holds the same kind, so it
## makes one long row down the aisle. The top shelf has the least room, so it
## gets the small things.
const SHELF_KINDS := {
	drinks = ["drinks", "cartons", "cans"],
	bakery = ["loaves", "bakery", "muffins"],
}
## One row per shelf height, bottom first, and in each row the units left to
## right as seen from the aisle. A row shorter than UNITS_PER_SIDE repeats its
## last entry.
const VEGETABLE_SHELVES := [
	["cucumbers", "lettuce", "lettuce"],
	["yellow_peppers", "eggplants", "eggplants"],
	["red_peppers", "corn", "corn"],
]
## Laid out like VEGETABLE_SHELVES.
const FRUIT_SHELVES := [
	["watermelon", "honeydew", "pineapple"],
	["coconut", "dragonfruit", "pineapple"],
	["apple", "peach", "apple"],
]
## In metres, across the widest side; never so small that it shimmers from the
## play field.
const FRUIT_WIDTHS := {
	watermelon = 0.42, honeydew = 0.32, pineapple = 0.38, coconut = 0.24,
	dragonfruit = 0.26, apple = 0.2, peach = 0.2,
}
const UNITS_PER_SIDE := 3
const BLOCKS_PER_SHELF := 2

func _stock_shelf(frame: Transform3D, shelf: int, y: float, room: float, stock: String, row_x: float):
	var kinds: Array = SHELF_KINDS.get(stock, [stock])
	var kind: String = kinds[shelf % kinds.size()]
	var left := -UNIT.x * 0.5 + BOARD
	var span := (UNIT.x - BOARD * 2.0) / BLOCKS_PER_SHELF
	# Gaps between items, and the least between two blocks. Narrower gaps
	# are under a pixel from the play field, so they flicker in and out
	# (aliasing) as the camera moves; these stay several pixels wide.
	const GAP := 0.08
	const BLOCK_GAP := 0.2
	var unit := clampi(int((row_x + UNIT.x * UNITS_PER_SIDE * 0.5) / UNIT.x), 0, UNITS_PER_SIDE - 1)
	var shelf_color := Color.WHITE
	var per_shelf := false
	if kind == "vegetables":
		var row: Array = VEGETABLE_SHELVES[shelf % VEGETABLE_SHELVES.size()]
		var vegetable: String = row[mini(unit, row.size() - 1)]
		shelf_color = _product_color(vegetable)
		# Red and yellow peppers are the same model.
		kind = "peppers" if vegetable.ends_with("peppers") else vegetable
		per_shelf = true
	elif kind == "fruit":
		var row: Array = FRUIT_SHELVES[shelf % FRUIT_SHELVES.size()]
		# The model carries its own colours.
		kind = "fruit:" + row[mini(unit, row.size() - 1)]
		per_shelf = true
	for block in BLOCKS_PER_SHELF:
		var block_kind := kind
		var color := shelf_color if per_shelf else _product_color(stock)
		var trim := Color.WHITE
		if kind == "muffins":
			var flavour: Array = MUFFINS[_rng.randi() % MUFFINS.size()]
			color = flavour[0]
			trim = flavour[1]
		var item := _item_size(block_kind, room)
		var count := maxi(1, int((span - BLOCK_GAP + GAP) / (item.x + GAP)))
		var start := left + span * block + (span - count * (item.x + GAP) + GAP) * 0.5
		for n in count:
			var x := start + n * (item.x + GAP)
			_place_item(frame, block_kind, Vector3(x + item.x * 0.5, y, 0.05), item, color, trim)

func _place_item(frame: Transform3D, kind: String, base: Vector3, size: Vector3, color: Color, trim := Color.WHITE):
	_shelves.contact(base, size)
	var middle := base + Vector3.UP * size.y * 0.5
	if kind.begins_with("fruit:"):
		# `size` is its bounding box scaled up, so the scale is the same on
		# every axis; the model isn't always centred in its box.
		var shape := "fruit_" + kind.get_slice(":", 1)
		var bounds := _fruit_mesh(shape).get_aabb()
		var factor := size.x / bounds.size.x
		# Round fruit get a random turn so they don't look stamped out; long
		# ones (pineapples) stay lying along the shelf so they still fit.
		var turn := Basis.IDENTITY
		if absf(bounds.size.x - bounds.size.z) < 0.1:
			turn = Basis(Vector3.UP, _rng.randf_range(0.0, TAU))
		_part(frame, shape, middle - turn * (bounds.get_center() * factor), Vector3.ONE * factor, Color.WHITE, "solid", turn)
		return
	match kind:
		"drinks", "cans":
			_part(frame, "can", middle, size, color)
		"cartons":
			var roof := 0.11
			var fin := 0.05
			var body := Vector3(size.x, size.y - roof - fin, size.z)
			var tint := color.lightened(0.3)
			_part(frame, "cube", base + Vector3.UP * body.y * 0.5, body, tint)
			# The prism's ridge runs along z: scale it, then turn it to run along x.
			_part(frame, "gable", base + Vector3.UP * (body.y + roof * 0.5), Vector3(size.z, roof, size.x), tint, "solid", Basis(Vector3.UP, PI * 0.5))
			_part(frame, "cube", base + Vector3.UP * (body.y + roof + fin * 0.5), Vector3(size.x, fin, 0.04), tint)
			var lean := atan2(size.z * 0.5, roof)
			var normal := Vector3(0, sin(lean), cos(lean))
			var slope_middle := Vector3(0, body.y + roof * 0.5, size.z * 0.25)
			var cap := Vector3(0.08, 0.05, 0.08)
			_part(frame, "can", base + slope_middle + normal * cap.y * 0.5, cap, Color(0.95, 0.95, 0.95), "solid", Basis(Vector3.RIGHT, PI * 0.5 - lean))
		"loaves":
			# Set back a little so its length fits between the back panel and the
			# front.
			var at := base + Vector3(0, 0, -0.03)
			var body := Vector3(size.x, size.y * 0.62, size.z)
			_part(frame, "cube", at + Vector3.UP * body.y * 0.5, body, LOAF_COLOR)
			# A cylinder rather than a sphere: it covers the block's top corners.
			var top := Vector3(size.x * 1.1, size.z * 1.03, (size.y - body.y) * 2.0)
			_part(frame, "can", at + Vector3.UP * body.y, top, LOAF_COLOR, "solid", Basis(Vector3.RIGHT, PI * 0.5))
		"muffins":
			var cup := Vector3(size.x * 0.8, size.y * 0.5, size.z * 0.8)
			_part(frame, "cup", base + Vector3.UP * cup.y * 0.5, cup, trim)
			_part(frame, "ball", base + Vector3.UP * size.y * 0.62, Vector3(size.x, size.y * 0.76, size.z), color)
		"cucumbers":
			_part(frame, "ball", middle, size, color)
		"eggplants":
			_part(frame, "ball", middle, size, color)
			var cap := Vector3(size.y * 0.6, 0.08, size.y * 0.6)
			_part(frame, "can", middle + Vector3(size.x * 0.45, 0, 0), cap, VEGETABLE_GREEN, "solid", Basis(Vector3.BACK, PI * 0.5))
		"peppers":
			_part(frame, "ball", middle, size, color)
			_part(frame, "can", base + Vector3.UP * (size.y + 0.02), Vector3(0.06, 0.06, 0.06), VEGETABLE_GREEN)
		"corn":
			_part(frame, "ball", middle, size, color)
			_part(frame, "ball", middle - Vector3(size.x * 0.22, 0, 0), Vector3(size.x * 0.6, size.y * 1.12, size.z * 1.12), VEGETABLE_GREEN)
		"lettuce":
			_part(frame, "ball", middle + Vector3.UP * size.y * 0.05, size * Vector3(0.85, 0.9, 0.85), color)
			_part(frame, "ball", base + Vector3.UP * size.y * 0.25, size * Vector3(1.0, 0.5, 1.0), VEGETABLE_GREEN)
		_:
			_part(frame, "ball", middle, size, color)

func _item_size(kind: String, room: float) -> Vector3:
	if kind.begins_with("fruit:"):
		var fruit := kind.get_slice(":", 1)
		var bounds := _fruit_mesh("fruit_" + fruit).get_aabb()
		var width: float = FRUIT_WIDTHS.get(fruit, 0.24)
		var factor := minf(width / maxf(bounds.size.x, bounds.size.z), room * 0.85 / bounds.size.y)
		return bounds.size * factor
	match kind:
		"drinks":
			return Vector3(0.18, minf(_rng.randf_range(0.45, 0.65), room), 0.18)
		"cartons":
			return Vector3(0.22, minf(_rng.randf_range(0.4, 0.55), room), 0.22)
		"bakery":
			# Short enough that two fit in each block (four to a shelf) with the
			# anti-aliasing gaps; any longer and a block holds only one.
			return Vector3(_rng.randf_range(0.36, 0.44), 0.24, 0.3)
		"loaves":
			return Vector3(0.32, 0.34, 0.48)
		"cans":
			return Vector3(0.16, minf(0.26, room), 0.16)
		"muffins":
			return Vector3(0.22, minf(0.22, room), 0.22)
		# None is thinner than about 0.12, so they stay solid shapes from afar.
		"cucumbers":
			return Vector3(0.38, 0.12, 0.12)
		"eggplants":
			return Vector3(0.32, 0.17, 0.17)
		"peppers":
			return Vector3(0.22, 0.2, 0.22)
		"corn":
			return Vector3(0.38, 0.13, 0.13)
		"lettuce":
			return Vector3(0.3, 0.24, 0.3)
		_:
			var r := _rng.randf_range(0.2, 0.26)
			return Vector3(r, r, r)

## Kept in `_meshes` so `_draw_parts()` finds it like the built-in shapes.
func _fruit_mesh(shape: String) -> Mesh:
	if not _meshes.has(shape):
		var path := "res://fruit/models/%s_lowpoly.tres" % shape.trim_prefix("fruit_")
		_meshes[shape] = load(path)
	return _meshes[shape]

func _product_color(stock: String) -> Color:
	var palette: Array = PACKAGING
	match stock:
		"bakery":
			palette = BREAD
		_:
			if VEGETABLE_COLORS.has(stock):
				palette = VEGETABLE_COLORS[stock]
	var c: Color = palette[_rng.randi() % palette.size()]
	return c.lightened(_rng.randf_range(-0.1, 0.1))

func _hang_sign(side: int, department: Dictionary):
	var outward := _side_normal(side)
	var center := outward * (inner_ring + UNIT.z * 0.5) + Vector3.UP * 3.0
	var turn := Basis.looking_at(outward)
	var frame := Transform3D(turn, center)
	# Wide enough for the text with a good margin either side, so long names
	# (VEGETABLES) don't look cramped; never narrower than 2.4.
	const FONT_SIZE := 96
	const PIXEL_SIZE := 0.0035
	const OUTLINE := 18
	var text_width := (FruityText.font().get_string_size(department.sign, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + OUTLINE) * PIXEL_SIZE
	var board := Vector3(maxf(2.4, text_width + 0.9), 0.55, 0.1)
	_part(frame, "cube", Vector3.ZERO, board, department.color)
	# Thick enough to stay a solid line from afar, not a dotted one.
	for x in [-board.x * 0.4, board.x * 0.4]:
		var wire_height := room_height - center.y - board.y * 0.5
		_part(frame, "cube", Vector3(x, board.y * 0.5 + wire_height * 0.5, 0), Vector3(0.05, wire_height, 0.05), Color(0.3, 0.3, 0.3))
	for facing in [1.0, -1.0]:
		var label := Label3D.new()
		label.text = department.sign
		label.font = FruityText.font()
		label.font_size = FONT_SIZE
		label.pixel_size = PIXEL_SIZE
		label.outline_size = OUTLINE
		label.modulate = Color.WHITE
		label.outline_modulate = department.color.darkened(0.45)
		label.double_sided = false
		label.shaded = false
		label.transform = frame * Transform3D(Basis(Vector3.UP, 0.0 if facing > 0 else PI), Vector3(0, 0, board.z * 0.5 * facing + 0.004 * facing))
		add_child(label)

func _build_fridges(side: int):
	var outward := _side_normal(side)
	var along := outward.cross(Vector3.UP)
	var turn := Basis.looking_at(outward)
	var size := Vector3(2.4, 2.3, 0.8)
	var count := int((room_half_size * 2.0 - 3.0) / size.x)
	for i in count:
		var offset := (i - (count - 1) * 0.5) * size.x
		var frame := Transform3D(turn, outward * (room_half_size - size.z * 0.5) + along * offset)
		_part(frame, "cube", Vector3(0, size.y * 0.5, 0), size, Color(0.92, 0.93, 0.95))
		# A wide white frame round the door, so neighbours' doors are clearly apart.
		var glass := Vector3(size.x - 0.4, size.y - 0.6, 0.04)
		_part(frame, "cube", Vector3(0, 0.4 + glass.y * 0.5, size.z * 0.5), glass, Color(0.82, 0.93, 1.0), "glow")
