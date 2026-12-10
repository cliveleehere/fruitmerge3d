class_name FruitPicker
extends Resource
## Decides which fruit the player drops next.
##
## The player can drop any of the first max(base_count, N) fruits in
## Fruit.CATALOG, where N reaches up to and including the largest fruit in play.
## Among those, fruits in the middle of the range are the most likely, following
## a split bell curve (split normal distribution): its two sides have their own
## widths, so smaller fruits can fall off more gently than larger ones.

## How many of the smallest fruits can always be dropped.
@export var base_count := 3
## Width of the curve on the side of fruits smaller than the middle one, as a
## fraction of the number of choices (the standard deviation of that half).
## Larger = small fruits stay more common.
@export_range(0.05, 2.0, 0.01) var spread_small := 1.25
## Width of the curve on the side of fruits larger than the middle one, as a
## fraction of the number of choices. Smaller = large fruits become rare faster.
## Set both spreads equal for a symmetric bell curve.
@export_range(0.05, 2.0, 0.01) var spread_large := 0.175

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

## Split bell-curve weights for `count` choices: highest in the middle of the
## range, falling off towards the small end with spread_small and towards the
## large end with spread_large.
func weights(count: int) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var mean := (count - 1) * 0.5
	var sigma_small := maxf(count * spread_small, 0.001)
	var sigma_large := maxf(count * spread_large, 0.001)
	for i in count:
		var sigma := sigma_small if i < mean else sigma_large
		var z := (i - mean) / sigma
		result.append(exp(-0.5 * z * z))
	return result
