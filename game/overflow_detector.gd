class_name OverflowDetector
extends Node
## Ends the game when a fruit falls out of the cart. A pile above the walls is
## allowed.

signal overflowed

## Empty when the game-over screen was opened with the debug shortcut.
var spilled_fruit: FruitData
var _field: PlayField
var _overflowed := false
var _outside_last_step: Fruit

func _ready():
	_field = PlayField.find(get_tree())
	if _field == null:
		push_error("OverflowDetector: no PlayField in the scene.")
		set_physics_process(false)

func _physics_process(_delta):
	if _overflowed:
		return
	var rim := _field.world_floor_y() + _field.height
	for node in get_tree().get_nodes_in_group(Fruit.GROUP):
		var fruit := node as Fruit
		if fruit == null or fruit.merging or fruit.is_queued_for_deletion():
			continue
		if _fell_out(fruit, rim):
			# Give the solver one step to correct a contact before committing.
			if fruit == _outside_last_step:
				spilled_fruit = fruit.data
				_end_game()
			else:
				_outside_last_step = fruit
			return
	_outside_last_step = null

## half_width_at describes the inside surface. A fruit pressed into the wall
## can cross that surface briefly and still roll back into the cart.
func _fell_out(fruit: Fruit, rim: float) -> bool:
	var at := fruit.global_position
	if at.y < _field.world_floor_y() - Fruit.MAX_IMPACT_DIP:
		return true
	if at.y >= rim:
		return false
	var offset := at - _field.global_position
	var outside_edge := _field.half_width_at(at.y) + PlayField.WALL_THICKNESS
	if maxf(absf(offset.x), absf(offset.z)) <= outside_edge:
		return false
	# Wait until the whole fruit has dropped below the rim. Only a possible
	# spill needs the hull radius, so ordinary pile checks stay cheap.
	return at.y + fruit.get_radius() < rim

func has_overflowed() -> bool:
	return _overflowed

## For the debug shortcut that shows the game-over screen.
func force_overflow():
	if _overflowed:
		return
	_end_game()

func _end_game():
	_overflowed = true
	for fruit: Fruit in get_tree().get_nodes_in_group(Fruit.GROUP):
		fruit.can_merge = false
		fruit.continuous_cd = true
	overflowed.emit()
