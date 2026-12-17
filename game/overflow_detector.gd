class_name OverflowDetector
extends Node
## Ends the game when a fruit falls out of the cart. A pile above the walls is
## allowed.

signal overflowed

var _field: PlayField
var _overflowed := false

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
		if fruit == null or fruit.merging:
			continue
		if _fell_out(fruit, rim):
			_end_game()
			return

## Out over the side: below the top of the walls with its centre outside them
## (a fruit balanced on top of a wall is still above it), or below the floor.
func _fell_out(fruit: Fruit, rim: float) -> bool:
	var at := fruit.global_position
	if at.y < _field.world_floor_y() - 0.1:
		return true
	if at.y >= rim:
		return false
	var limit := _field.half_width_at(at.y)
	var center := _field.global_position
	return absf(at.x - center.x) > limit or absf(at.z - center.z) > limit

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
