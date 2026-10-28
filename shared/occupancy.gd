extends Node
## One entity per tile. Collision is a dictionary lookup, not physics.

const NO_CELL := Vector2i(-1, -1)

var _by_cell: Dictionary[Vector2i, int] = {}
var _by_id: Dictionary[int, Vector2i] = {}


func clear() -> void:
	_by_cell.clear()
	_by_id.clear()


func is_free(cell: Vector2i) -> bool:
	return not _by_cell.has(cell)


func occupant(cell: Vector2i) -> int:
	return _by_cell.get(cell, 0)


func cell_of(id: int) -> Vector2i:
	return _by_id.get(id, NO_CELL)


## Puts id on cell. Fails if another entity already stands there.
func place(id: int, cell: Vector2i) -> bool:
	var current: int = _by_cell.get(cell, id)
	if current != id:
		return false
	release(id)
	_by_cell[cell] = id
	_by_id[id] = cell
	return true


func release(id: int) -> void:
	if _by_id.has(id):
		_by_cell.erase(_by_id[id])
		_by_id.erase(id)


func ids() -> Array[int]:
	return _by_id.keys()
