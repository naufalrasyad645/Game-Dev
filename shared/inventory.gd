class_name Inventory
extends RefCounted
## A fixed number of slots holding item instances (see Items). Stackables merge up to STACK_MAX;
## equipment never stacks (§7.3). Used for the backpack (30 slots) and the bank (120).

var slots: Array = []


func _init(size: int) -> void:
	slots.resize(size)


func size() -> int:
	return slots.size()


## A deep copy, for trying a change before committing it.
func copy() -> Inventory:
	var clone := Inventory.new(slots.size())
	clone.slots = slots.duplicate(true)
	return clone


func at(index: int) -> Variant:
	return slots[index] if index >= 0 and index < slots.size() else null


## Adds as much of `instance` as fits. Returns how many did not fit (0 when everything went in).
func add(instance: Dictionary) -> int:
	var item_id := str(instance.id)
	var left := int(instance.get("count", 1))
	var cap := Items.max_stack(item_id)
	if cap > 1:
		for slot: Variant in slots:
			if left <= 0:
				break
			if slot is Dictionary and slot.id == item_id and int(slot.count) < cap:
				var moved := mini(cap - int(slot.count), left)
				slot.count = int(slot.count) + moved
				left -= moved
	for i in slots.size():
		if left <= 0:
			break
		if slots[i] == null:
			var placed := instance.duplicate(true)
			placed.count = mini(cap, left)
			slots[i] = placed
			left -= int(placed.count)
	return left


func can_fit(instance: Dictionary) -> bool:
	var probe := Inventory.new(slots.size())
	probe.slots = slots.duplicate(true)
	return probe.add(instance) == 0


func count(item_id: String) -> int:
	var total := 0
	for slot: Variant in slots:
		if slot is Dictionary and slot.id == item_id:
			total += int(slot.count)
	return total


## Removes `amount` of an item across stacks. Refuses (and changes nothing) if there are not enough.
func remove(item_id: String, amount: int) -> bool:
	if count(item_id) < amount:
		return false
	for i in slots.size():
		if amount <= 0:
			break
		var slot: Variant = slots[i]
		if slot is Dictionary and slot.id == item_id:
			var taken := mini(int(slot.count), amount)
			slot.count = int(slot.count) - taken
			amount -= taken
			if int(slot.count) <= 0:
				slots[i] = null
	return true


## Takes `amount` (all when -1) out of one slot and returns it as its own instance.
func take_at(index: int, amount: int = -1) -> Dictionary:
	var slot: Variant = at(index)
	if not slot is Dictionary:
		return {}
	var taken := int(slot.count) if amount < 0 else clampi(amount, 1, int(slot.count))
	var out: Dictionary = slot.duplicate(true)
	out.count = taken
	slot.count = int(slot.count) - taken
	if int(slot.count) <= 0:
		slots[index] = null
	return out


## §7.3: splitting takes half, rounded down, into the first empty slot; with `amount` (Stack Selector)
## exactly that many, which must leave at least one behind.
func split(index: int, amount: int = -1) -> bool:
	var slot: Variant = at(index)
	var empty := slots.find(null)
	if not slot is Dictionary or empty < 0 or int(slot.count) < 2:
		return false
	var taken: int = Rules.split_stack(int(slot.count))[1] if amount < 0 else amount
	if taken < 1 or taken >= int(slot.count):
		return false
	slots[empty] = take_at(index, taken)
	return true


## Moves a slot onto another: merges equal stacks, otherwise swaps. With an `amount` below the stack
## size only that many go, onto an empty slot or an equal stack; a part of a stack never swaps.
func move(from: int, to: int, amount: int = -1) -> bool:
	if from == to or at(from) == null or to < 0 or to >= slots.size():
		return false
	var a: Dictionary = slots[from]
	var b: Variant = slots[to]
	if amount >= 1 and amount < int(a.count):
		if b == null:
			slots[to] = take_at(from, amount)
			return true
		if not b is Dictionary or b.id != a.id:
			return false
		var part := mini(Items.max_stack(a.id) - int(b.count), amount)
		if part <= 0:
			return false
		b.count = int(b.count) + part
		a.count = int(a.count) - part
		return true
	if b is Dictionary and b.id == a.id and Items.max_stack(a.id) > 1:
		var moved := mini(Items.max_stack(a.id) - int(b.count), int(a.count))
		b.count = int(b.count) + moved
		a.count = int(a.count) - moved
		if int(a.count) <= 0:
			slots[from] = null
		return true
	slots[from] = b
	slots[to] = a
	return true


func to_array() -> Array:
	return slots.duplicate(true)


## Loads saved slots, dropping anything whose template no longer exists.
func from_array(saved: Array) -> void:
	for i in slots.size():
		var entry: Variant = saved[i] if i < saved.size() else null
		slots[i] = entry if entry is Dictionary and Items.exists(str(entry.get("id", ""))) else null
