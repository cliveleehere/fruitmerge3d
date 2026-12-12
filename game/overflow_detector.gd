class_name OverflowDetector
extends Node
## Ends the game when the box overflows: when fruit in the pile stays above
## the top of the walls for grace_time seconds. Only fruits that have landed
## count (see Fruit.landed): a dropped fruit starts above the walls.

signal overflowed

## Seconds fruit may stay above the walls before the game is over, so a fruit
## that bounces or rolls over the top briefly doesn't end it.
@export_range(0.0, 10.0, 0.1) var grace_time := 2.0

var _field: PlayField
## Seconds some landed fruit has been above the walls without a break.
var _above_for := 0.0
var _overflowed := false

func _ready():
	_field = PlayField.find(get_tree())
	if _field == null:
		push_error("OverflowDetector: no PlayField in the scene.")
		set_physics_process(false)

func _physics_process(delta):
	if _overflowed:
		return
	if _any_fruit_above(_field.world_floor_y() + _field.height):
		_above_for += delta
	else:
		_above_for = 0.0
	if _above_for >= grace_time:
		_overflowed = true
		overflowed.emit()

## How far the countdown has run: 0 while no fruit is above the walls, rising
## to 1 when the game is over.
func danger() -> float:
	if _overflowed or grace_time <= 0.0:
		return 1.0 if _overflowed else 0.0
	return clampf(_above_for / grace_time, 0.0, 1.0)

func has_overflowed() -> bool:
	return _overflowed

## End the game now, as if the box had overflowed (the debug shortcut uses
## this to show the game-over screen). Does nothing if it's already over.
func force_overflow():
	if _overflowed:
		return
	_overflowed = true
	overflowed.emit()

func _any_fruit_above(limit: float) -> bool:
	for node in get_tree().get_nodes_in_group(Fruit.GROUP):
		var fruit := node as Fruit
		if fruit and fruit.landed and not fruit.merging and fruit.top_y() > limit:
			return true
	return false
