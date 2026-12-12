class_name FruitCatalog
extends Resource

## Every fruit in the game, from smallest to largest.
## Two touching fruits merge into the one after them in this list;
## two of the last (largest) fruit disappear instead.
@export var fruits: Array[FruitData] = []

func next_of(fruit: FruitData) -> FruitData:
	var i := fruits.find(fruit)
	if i == -1 or i + 1 >= fruits.size():
		return null
	return fruits[i + 1]

func index_of(fruit: FruitData) -> int:
	return fruits.find(fruit)

func smallest(count: int) -> Array[FruitData]:
	return fruits.slice(0, mini(count, fruits.size()))
