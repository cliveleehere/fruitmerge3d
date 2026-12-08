class_name FruitPicker
extends Resource
## Decides which fruit the player drops next.
##
## The player can drop any of the first max(base_count, N) fruits in
## Fruit.CATALOG, where N reaches up to and including the largest fruit in play.
## Among those, fruits in the middle of the range are the most likely, following
## a bell curve (normal distribution) whose width is set by spread.

## How many of the smallest fruits can always be dropped.
@export var base_count := 5
## Width of the bell curve, as a fraction of the number of choices (it is the
## curve's standard deviation). Smaller = more concentrated in the middle;
## very large = close to every fruit being equally likely.
@export_range(0.05, 2.0, 0.01) var spread := 0.25

var _rng := RandomNumberGenerator.new()

## Pick the next fruit, given the catalog position of the largest fruit in play
## (-1 if there is none). Returns null only if the catalog is empty.
func pick(largest_index_in_play: int) -> FruitData:
	var choices: Array[FruitData] = Fruit.CATALOG.smallest(choice_count(largest_index_in_play))
	if choices.is_empty():
		return null
	return choices[_rng.rand_weighted(weights(choices.size()))]

## How many fruits (from the smallest up) can be dropped.
func choice_count(largest_index_in_play: int) -> int:
	return maxi(base_count, largest_index_in_play + 1)

## Bell-curve weights for `count` choices: highest in the middle of the range,
## falling off towards both ends.
func weights(count: int) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var mean := (count - 1) * 0.5
	var sigma := maxf(count * spread, 0.001)
	for i in count:
		var z := (i - mean) / sigma
		result.append(exp(-0.5 * z * z))
	return result
