extends RefCounted

## One inventory stack may match a material id, a rarity and an item type.
## Use a small capacity graph so a broad cost can give back units needed by
## a more specific cost. Each augmentation moves a whole quantity at once.
var debits: Dictionary[int, int] = {}
var valid: bool = false
var frees_slot: bool = false
var _edges: Array[Dictionary] = []


func _link(a: int, b: int, capacity: int) -> void:
	_edges[a][b] = capacity
	_edges[b][a] = 0


func _augment(sink: int) -> int:
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(_edges.size())
	parent.fill(-1)
	parent[0] = 0
	var queue: Array[int] = [0]
	var head: int = 0
	while head < queue.size() and parent[sink] < 0:
		var node: int = queue[head]
		head += 1
		for neighbor: int in _edges[node]:
			if parent[neighbor] < 0 and _edges[node][neighbor] > 0:
				parent[neighbor] = node
				queue.append(neighbor)
	if parent[sink] < 0:
		return 0
	var amount: int = 2147483647
	var cursor: int = sink
	while cursor != 0:
		amount = mini(amount, _edges[parent[cursor]][cursor])
		cursor = parent[cursor]
	cursor = sink
	while cursor != 0:
		_edges[parent[cursor]][cursor] -= amount
		_edges[cursor][parent[cursor]] += amount
		cursor = parent[cursor]
	return amount


func _init(slots: Array[InventorySlot], costs: Dictionary, accepts: Callable) -> void:
	var first_slot: int = 1 + costs.size()
	var sink: int = first_slot + slots.size()
	for i: int in range(sink + 1):
		_edges.append({})
	var cost_index: int = 0
	for key: Variant in costs:
		if not (key is String or key is StringName) or not costs[key] is int or costs[key] < 0:
			return
		cost_index += 1
		_link(0, cost_index, costs[key])
		for i: int in slots.size():
			var slot: InventorySlot = slots[i]
			if slot == null or slot.locked or slot.instance_id != -1 or slot.quantity <= 0:
				continue
			if accepts.call(slot, StringName(key)):
				_link(cost_index, first_slot + i, slot.quantity)
				if not _edges[first_slot + i].has(sink):
					_link(first_slot + i, sink, slot.quantity)
	while _augment(sink) > 0:
		pass
	for outstanding: int in _edges[0].values():
		if outstanding > 0:
			return
	for node: int in _edges[sink]:
		var taken: int = _edges[sink][node]
		if taken > 0:
			var index: int = node - first_slot
			debits[index] = taken
			frees_slot = frees_slot or taken == slots[index].quantity
	valid = true
