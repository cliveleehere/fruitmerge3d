class_name FruitPicker
extends RefCounted
## Each row lists copy counts in catalog order, beginning with blueberry.
## Unlocks depend on the number of drops, regardless of merges.
## After 140 drops, reshuffle the final bag every 30 drops.
const BAGS := [
	[2, 2, 2],                       # 0-5
	[2, 2, 2, 2],                    # 6-14
	[3, 3, 3, 2, 1],                 # 20-31
	[3, 3, 4, 3, 2, 1],              # 32-49
	[3, 3, 4, 5, 4, 3, 1],           # 50-74
	[4, 4, 5, 6, 5, 3, 2, 1],        # 75-109
	[4, 4, 5, 6, 5, 4, 1, 1, 1],     # 110-139
	[4, 4, 5, 6, 5, 4, 1, 1, 1, 1],  # 140+
]

var _bag: Array[FruitData] = []
var _stage := 0

## Draw once per queue slot, including previews. Consuming one slot per drop
## keeps the stage boundaries independent of how many previews are visible.
func pick() -> FruitData:
	if _bag.is_empty():
		var counts: Array = BAGS[_stage]
		for i in counts.size():
			for copy in counts[i]:
				_bag.append(Fruit.CATALOG.fruits[i])
		_bag.shuffle()
		_stage = mini(_stage + 1, BAGS.size() - 1)
	return _bag.pop_back()
