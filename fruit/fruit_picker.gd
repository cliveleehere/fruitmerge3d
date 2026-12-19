class_name FruitPicker
extends RefCounted
## Unlocks depend on drops so merging cannot accelerate the queue.
const BAGS := [
	[2, 2],
	[1, 2, 1],
	[2, 2, 3, 1, 1],
	[3, 3, 4, 3, 2, 1],
	[3, 3, 4, 5, 4, 3, 1],
	[4, 4, 5, 6, 5, 3, 2, 1],
	[4, 4, 5, 6, 5, 4, 1, 1, 1],
	[4, 4, 5, 6, 5, 4, 1, 1, 1, 1],
]

var _bag: Array[FruitData] = []
var _stage := 0

## Consuming one slot per drop keeps unlock timing independent of queue length.
func pick() -> FruitData:
	if _bag.is_empty():
		var counts: Array = BAGS[_stage]
		for i in counts.size():
			for copy in counts[i]:
				_bag.append(Fruit.CATALOG.fruits[i])
		_bag.shuffle()
		_stage = mini(_stage + 1, BAGS.size() - 1)
	return _bag.pop_back()
