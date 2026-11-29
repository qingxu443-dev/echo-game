class_name SpringRunMap
extends RefCounted

## 春之境 layered map (分层图重设计 2026-11-29 §1.1 / §2).
##
## A directed acyclic graph laid out in columns: every node sits on exactly one
## layer, every edge points from layer L to layer L+1, and the only node on the
## last layer is the boss. The player picks one node per layer, so a run is a
## root-to-boss path.
##
## This class is the container only - it never decides what is on the map. The
## generator builds it (spring_map_generator.gd), the run fills it with battles
## and events, the view draws it.

var layers: Array = []

var _by_id: Dictionary = {}
var _next: Dictionary = {}
var _prev: Dictionary = {}


func layer_count() -> int:
	return layers.size()


## Appends an empty layer and returns its index. The generator adds layers first
## so `add_node` can reject a layer that does not exist.
func add_layer() -> int:
	layers.append([])
	return layers.size() - 1


func add_node(place: SpringPlace) -> bool:
	if place == null or _by_id.has(place.id):
		return false
	if place.layer < 0 or place.layer >= layers.size():
		return false
	_by_id[place.id] = place
	var no_next: Array[StringName] = []
	var no_prev: Array[StringName] = []
	_next[place.id] = no_next
	_prev[place.id] = no_prev
	layers[place.layer].append(place)
	return true


## Adds one edge. Rejects unknown ids, self loops, duplicate edges and anything
## that is not exactly one layer forward - the "no skipping layers" rule (§2.4)
## is enforced here rather than trusted to callers.
func connect_node(from_id: StringName, to_id: StringName) -> bool:
	if not _by_id.has(from_id) or not _by_id.has(to_id):
		return false
	var from: SpringPlace = _by_id[from_id]
	var to: SpringPlace = _by_id[to_id]
	if to.layer != from.layer + 1:
		return false
	if has_edge(from_id, to_id):
		return false
	_next[from_id].append(to_id)
	_prev[to_id].append(from_id)
	return true


func has_edge(from_id: StringName, to_id: StringName) -> bool:
	return _next.has(from_id) and _next[from_id].has(to_id)


func node(place_id: StringName) -> SpringPlace:
	return _by_id.get(place_id)


func layer_of(place_id: StringName) -> int:
	var place: SpringPlace = _by_id.get(place_id)
	return place.layer if place != null else -1


func nodes_in(layer: int) -> Array:
	if layer < 0 or layer >= layers.size():
		return []
	return layers[layer]


func next_of(place_id: StringName) -> Array:
	return _next.get(place_id, [])


func prev_of(place_id: StringName) -> Array:
	return _prev.get(place_id, [])


func entry_nodes() -> Array:
	return nodes_in(0) if not layers.is_empty() else []


func boss() -> SpringPlace:
	if layers.is_empty():
		return null
	for place in layers[layers.size() - 1]:
		if place.kind == SpringPlace.Kind.BOSS:
			return place
	return null


func all_nodes() -> Array:
	var found: Array = []
	for layer in layers:
		found.append_array(layer)
	return found


func node_count() -> int:
	return _by_id.size()


func edge_count() -> int:
	var total: int = 0
	for place_id in _next:
		total += _next[place_id].size()
	return total


func places_of(kind: SpringPlace.Kind) -> Array:
	var found: Array = []
	for place in all_nodes():
		if place.kind == kind:
			found.append(place)
	return found


func kind_counts() -> Dictionary:
	var counts: Dictionary = {}
	for place in all_nodes():
		counts[place.kind] = int(counts.get(place.kind, 0)) + 1
	return counts


## Number of distinct root-to-boss paths. Counted by dynamic programming from the
## last layer backwards, so a graph with a thousand paths still costs one pass
## over the edges rather than one walk per path.
func path_count() -> int:
	if layers.is_empty():
		return 0
	var totals: Dictionary = {}
	for place in layers[layers.size() - 1]:
		totals[place.id] = 1
	for layer in range(layers.size() - 2, -1, -1):
		for place in layers[layer]:
			var sum: int = 0
			for target_id in _next[place.id]:
				sum += int(totals.get(target_id, 0))
			totals[place.id] = sum
	var total: int = 0
	for place in layers[0]:
		total += int(totals.get(place.id, 0))
	return total


## Every root-to-boss path, as a list of node ids. Only for tests and tooling -
## the view never needs the full list.
func all_paths() -> Array:
	var found: Array = []
	if layers.is_empty():
		return found
	var trail: Array[StringName] = []
	for place in layers[0]:
		_collect_paths(place.id, trail, found)
	return found


func _collect_paths(place_id: StringName, trail: Array[StringName], found: Array) -> void:
	trail.append(place_id)
	if layer_of(place_id) == layers.size() - 1:
		found.append(trail.duplicate())
	else:
		for target_id in _next[place_id]:
			_collect_paths(target_id, trail, found)
	trail.pop_back()


## Nodes reachable from the first layer by following edges forward.
func reachable_from_entry() -> Dictionary:
	var seen: Dictionary = {}
	var stack: Array[StringName] = []
	for place in entry_nodes():
		stack.append(place.id)
	while not stack.is_empty():
		var current: StringName = stack.pop_back()
		if seen.has(current):
			continue
		seen[current] = true
		for target_id in _next.get(current, []):
			stack.append(target_id)
	return seen


## Nodes from which the last layer can be reached.
func reachable_to_boss() -> Dictionary:
	var seen: Dictionary = {}
	var stack: Array[StringName] = []
	if layers.is_empty():
		return seen
	for place in layers[layers.size() - 1]:
		stack.append(place.id)
	while not stack.is_empty():
		var current: StringName = stack.pop_back()
		if seen.has(current):
			continue
		seen[current] = true
		for source_id in _prev.get(current, []):
			stack.append(source_id)
	return seen
