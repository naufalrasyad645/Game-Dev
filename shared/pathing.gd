class_name Pathing
## Shortest four-direction route over the tile grid (A*). Step costs are all 1, so the open set is a
## row of buckets by f = g + h instead of a heap: h never overestimates and never drops by more than
## the step taken, so f only grows and each bucket is emptied once.

const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


## The cells to step through from `from` (not included) to the nearest cell within `reach` tiles
## (Chebyshev) of `goal`. Empty when already there, when no route exists or when the search has opened
## `limit` cells without arriving. `passable` decides every cell but the start.
static func find(from: Vector2i, goal: Vector2i, reach: int, passable: Callable, limit: int = 240) -> Array[Vector2i]:
	var steps: Array[Vector2i] = []
	if _distance(from, goal, reach) == 0:
		return steps
	var came: Dictionary[Vector2i, Vector2i] = {from: from}
	var cost: Dictionary[Vector2i, int] = {from: 0}
	var closed: Dictionary[Vector2i, bool] = {}
	var f := _distance(from, goal, reach)
	var buckets: Dictionary[int, Array] = {f: [from]}
	var waiting := 1
	var opened := 0
	while waiting > 0 and opened < limit:
		var bucket: Array = buckets.get(f, [])
		if bucket.is_empty():
			f += 1
			continue
		var cell: Vector2i = bucket.pop_back()
		waiting -= 1
		if closed.has(cell):
			continue
		closed[cell] = true
		opened += 1
		if _distance(cell, goal, reach) == 0:
			while cell != from:
				steps.append(cell)
				cell = came[cell]
			steps.reverse()
			return steps
		var g := cost[cell] + 1
		for dir in DIRS:
			var next := cell + dir
			if closed.has(next) or (cost.has(next) and cost[next] <= g) or not passable.call(next):
				continue
			cost[next] = g
			came[next] = cell
			var key := g + _distance(next, goal, reach)
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append(next)
			waiting += 1
	return steps


## Fewest steps from `cell` to any cell within `reach` of `goal` on an empty grid.
static func _distance(cell: Vector2i, goal: Vector2i, reach: int) -> int:
	var d := (cell - goal).abs()
	return maxi(d.x - reach, 0) + maxi(d.y - reach, 0)
