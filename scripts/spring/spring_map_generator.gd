class_name SpringMapGenerator
extends RefCounted

## 春之境 map generator (分层图重设计 2026-11-29 §2).
##
## Turns one run seed into one layered graph. The contract is that the same
## seed and the same GRAPH_VERSION always produce the same graph, byte for byte,
## so a save only has to record the seed instead of the map (§1.9).
##
## Everything here is integer or seeded-random. Nothing reads the clock, the
## frame rate, or a global RNG, because a save that restores differently
## depending on when it was loaded is not a save.
##
## Three rules in this file were not obvious and were settled by prototype:
##   - Combat anchors (see `_anchor_layers`) instead of a per-path "at least N
##     battles" check. A path-level rule over ~200 paths is a lottery: the first
##     draft passed ~40% of the time and still fell back on 2 of 400 seeds.
##   - Mandatory-plus-optional pools instead of truncating a fixed pool, so the
##     shop and rest quotas cannot drift when a layer's node count changes.
##   - The in-degree cap is checked while adding an edge, never by pruning
##     afterwards. Pruning deleted the only out-edge of some nodes and pushed
##     other targets back over the cap.

const GRAPH_VERSION: int = 1
## 春之境的骨架与隐藏层现在由 `RealmContent` 持有；这两个常量保留给外部引用，
## 生成器内部一律走 `RealmContent.profile(region)`，这样夏之境只需加一份档案。
const LAYER_COUNT: int = RealmContent.SPRING_LAYER_COUNT
const OUT_CAP: int = 2
const IN_CAP: int = 3
const BRANCH_CHANCE: float = 0.80
const MIN_PATHS: int = 24
const MAX_ATTEMPTS: int = 8

## How many attempts the last `generate` call spent. 1 means the first graph was
## accepted; tests assert this stays 1 so a rule change cannot quietly turn the
## generator into a retry loop.
static var last_attempts: int = 0

## Layers a hidden node may hang on (§4.4: not L0/L1, where revealing it would
## arrive before the player has any information, and not L8/L9, where it would
## arrive too late). L4 and L7 are combat anchors and are excluded on top of
## that, because a hidden node there would break the "every option is a fight"
## promise the anchor exists to make.
const HIDDEN_LAYERS: Array = RealmContent.SPRING_HIDDEN_LAYERS


## Layer skeleton (§2.2 + §2.3): node-count range, mandatory kinds, optional
## pool. Read as data so `validate` can derive every quota from the same table
## instead of repeating the numbers.
static func layer_spec(region: StringName = RealmContent.SPRING) -> Array:
	return RealmContent.profile(region).get("layer_spec", [])


## Seeded mixer. `hash()` on a String would be shorter but its result is an
## engine implementation detail; if it ever changed, old saves would regenerate a
## different map and no version number could tell. This is plain int64
## arithmetic, so the value is pinned by this file alone.
static func graph_seed(run_seed: int, attempt: int) -> int:
	var value: int = (run_seed * 0x9E3779B1 + GRAPH_VERSION * 0x85EBCA77 + attempt * 0xC2B2AE3D) & 0x7FFFFFFFFFFFFFFF
	value = value ^ (value >> 15)
	value = (value * 0x2545F491) & 0x7FFFFFFFFFFFFFFF
	value = value ^ (value >> 13)
	return value


static func generate(run_seed: int, region: StringName = RealmContent.SPRING) -> SpringRunMap:
	# 未实现的区域必须响亮地失败：空档案会生成零层地图，`_degraded` 再撞空数组，
	# 表现成"能开局但地图是空的"，比直接返回 null 难查得多。
	if RealmContent.profile(region).is_empty():
		push_error("%s has no content profile; refusing to generate a map" % region)
		return null
	last_attempts = 0
	for attempt in range(MAX_ATTEMPTS):
		last_attempts = attempt + 1
		var rng := RandomNumberGenerator.new()
		rng.seed = graph_seed(run_seed, attempt)
		var map := _build(rng, region)
		if validate(map, region).is_empty():
			return map
	push_warning("%s map: %d attempts failed for seed %d, using the degraded graph" % [region, MAX_ATTEMPTS, run_seed])
	return _degraded(region)


static func _build(rng: RandomNumberGenerator, region: StringName = RealmContent.SPRING) -> SpringRunMap:
	var map := SpringRunMap.new()
	var spec := layer_spec(region)
	for layer in range(int(RealmContent.profile(region).get("layer_count", 0))):
		map.add_layer()
		var row: Dictionary = spec[layer]
		var count: int = int(row["min"])
		if int(row["max"]) > count:
			count = rng.randi_range(count, int(row["max"]))
		var kinds := _compose_kinds(rng, row, count)
		for slot in range(count):
			map.add_node(SpringPlace.create_in_layer(
				StringName("n_%d_%d" % [layer, slot]), kinds[slot], layer, slot))
	_add_hidden_node(map, rng, region)
	_connect(map, rng)
	return map


## One hidden node per map (§1.7), hung on an allowed layer as an extra slot.
##
## It is a normal node in the graph - it gets edges from the same three steps as
## everything else - and the only thing that makes it hidden is that the run
## refuses to offer it until a reveal has been earned. Building it up front
## instead of splicing it in later is what keeps the graph reproducible: a node
## inserted mid-run would move every slot after it and rebuild a different map.
##
## The extra slot costs the layer above one more out-edge, and step 1 of
## `_connect` gives each node `ceil(n/m)` of them. So a layer only takes the
## hidden node when its predecessor can still cover the wider row inside
## OUT_CAP - otherwise the map would need a third exit to satisfy step 1 and
## `validate` would reject every attempt.
static func _add_hidden_node(map: SpringRunMap, rng: RandomNumberGenerator, region: StringName = RealmContent.SPRING) -> void:
	var eligible: Array = []
	for layer in RealmContent.profile(region).get("hidden_layers", []):
		var above: int = map.nodes_in(layer - 1).size()
		var here: int = map.nodes_in(layer).size() + 1
		if above * OUT_CAP >= here:
			eligible.append(layer)
	if eligible.is_empty():
		return
	var layer: int = int(eligible[rng.randi_range(0, eligible.size() - 1)])
	var slot: int = map.nodes_in(layer).size()
	map.add_node(SpringPlace.create_in_layer(
		StringName("n_%d_%d" % [layer, slot]), SpringPlace.Kind.HIDDEN, layer, slot, "隐秘之地", &"hidden_hoard"))


## Mandatory kinds first, then the optional pool in shuffled order, then filler.
## The whole row is shuffled afterwards so "is the shop above or below" differs
## per run - that is what makes a branch worth taking.
static func _compose_kinds(rng: RandomNumberGenerator, row: Dictionary, count: int) -> Array:
	var kinds: Array = (row["must"] as Array).duplicate()
	var optional: Array = (row["may"] as Array).duplicate()
	_shuffle(rng, optional)
	while kinds.size() < count:
		if not optional.is_empty():
			kinds.append(optional.pop_front())
		else:
			kinds.append(SpringPlace.Kind.BATTLE if rng.randf() < 0.5 else SpringPlace.Kind.EVENT)
	_shuffle(rng, kinds)
	return kinds


## Fisher-Yates over our own generator. Array.shuffle() draws from the global
## RNG, which is exactly the hidden state §2.1 forbids.
static func _shuffle(rng: RandomNumberGenerator, values: Array) -> void:
	for index in range(values.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var held = values[index]
		values[index] = values[other]
		values[other] = held


static func _connect(map: SpringRunMap, rng: RandomNumberGenerator) -> void:
	for layer in range(map.layer_count() - 1):
		var upper: Array = map.nodes_in(layer)
		var lower: Array = map.nodes_in(layer + 1)
		var m: int = upper.size()
		var n: int = lower.size()
		# Step 1: cover every lower node. floor(j*m/n) is monotonic, so these
		# edges never cross each other.
		for j in range(n):
			map.connect_node(upper[(j * m) / n].id, lower[j].id)
		# Step 2: cover every upper node. Runs before any random edge, so a node
		# can never be left without an exit.
		for i in range(m):
			if map.next_of(upper[i].id).is_empty():
				map.connect_node(upper[i].id, lower[(i * n) / m].id)
		# Step 3: widen. Only to a slot adjacent to the existing exit, and only
		# while the target still has room - the cap is a condition here, not a
		# cleanup pass.
		for i in range(m):
			var source: SpringPlace = upper[i]
			var exits: Array = map.next_of(source.id)
			if exits.size() >= OUT_CAP:
				continue
			if rng.randf() >= BRANCH_CHANCE:
				continue
			var anchor: int = map.node(exits[0]).slot
			var candidates: Array = []
			for j in [anchor - 1, anchor + 1]:
				if j < 0 or j >= n:
					continue
				if exits.has(lower[j].id):
					continue
				if map.prev_of(lower[j].id).size() >= IN_CAP:
					continue
				candidates.append(j)
			if candidates.is_empty():
				continue
			map.connect_node(source.id, lower[candidates[rng.randi_range(0, candidates.size() - 1)]].id)


## Layers where every kind on offer is combat, derived from the skeleton rather
## than listed a second time. A run can never reach the boss without fighting
## through each of them (§2.5).
static func anchor_layers(region: StringName = RealmContent.SPRING) -> Array:
	var anchors: Array = []
	var spec := layer_spec(region)
	for layer in range(spec.size() - 1):
		var row: Dictionary = spec[layer]
		var all_combat: bool = true
		for kind in (row["must"] as Array) + (row["may"] as Array):
			if not is_combat_kind(kind):
				all_combat = false
				break
		if all_combat and not (row["must"] as Array).is_empty():
			anchors.append(layer)
	return anchors


static func is_combat_kind(kind: int) -> bool:
	return kind == SpringPlace.Kind.BATTLE or kind == SpringPlace.Kind.ELITE or kind == SpringPlace.Kind.BOSS


## Smallest and largest node total the skeleton can produce, plus the hidden
## node every map carries. Used by `validate` so the bound follows the table
## instead of being restated.
static func node_bounds(region: StringName = RealmContent.SPRING) -> Vector2i:
	var lowest: int = 1
	var highest: int = 1
	for row in layer_spec(region):
		lowest += int(row["min"])
		highest += int(row["max"])
	return Vector2i(lowest, highest)


## The kind quota each layer table implies: a kind appears at least once per
## mandatory slot and at most once per mandatory-or-optional slot.
static func kind_bounds(kind: int, region: StringName = RealmContent.SPRING) -> Vector2i:
	var lowest: int = 0
	var highest: int = 0
	for row in layer_spec(region):
		for entry in row["must"]:
			if entry == kind:
				lowest += 1
				highest += 1
		for entry in row["may"]:
			if entry == kind:
				highest += 1
	return Vector2i(lowest, highest)


## The ten invariants of §2.5. Returns an empty array when the graph is sound.
static func validate(map: SpringRunMap, region: StringName = RealmContent.SPRING) -> Array[String]:
	var problems: Array[String] = []
	var profile := RealmContent.profile(region)
	if map == null:
		problems.append("map is null")
		return problems
	var expected_layers: int = int(profile.get("layer_count", 0))
	if map.layer_count() != expected_layers:
		problems.append("layer count %d, expected %d" % [map.layer_count(), expected_layers])
	var total: int = map.node_count()
	if total != map.all_nodes().size():
		problems.append("node index holds %d, layers hold %d" % [total, map.all_nodes().size()])
	var forward := map.reachable_from_entry()
	if forward.size() != total:
		problems.append("%d of %d nodes are unreachable from the entry" % [total - forward.size(), total])
	var backward := map.reachable_to_boss()
	if backward.size() != total:
		problems.append("%d of %d nodes cannot reach the boss" % [total - backward.size(), total])

	var bounds := node_bounds(region)
	if total < bounds.x or total > bounds.y:
		problems.append("node total %d outside %d..%d" % [total, bounds.x, bounds.y])

	var last: int = map.layer_count() - 1
	for layer in range(map.layer_count()):
		for place in map.nodes_in(layer):
			var inbound: int = map.prev_of(place.id).size()
			var outbound: int = map.next_of(place.id).size()
			if layer > 0 and inbound < 1:
				problems.append("%s has no way in" % place.id)
			if layer < last and outbound < 1:
				problems.append("%s has no way out" % place.id)
			if inbound > IN_CAP:
				problems.append("%s has in-degree %d, cap %d" % [place.id, inbound, IN_CAP])
			if outbound > OUT_CAP:
				problems.append("%s has out-degree %d, cap %d" % [place.id, outbound, OUT_CAP])

	var counts := map.kind_counts()
	for kind in [SpringPlace.Kind.BATTLE, SpringPlace.Kind.ELITE, SpringPlace.Kind.EVENT,
			SpringPlace.Kind.SHOP, SpringPlace.Kind.REST, SpringPlace.Kind.BOSS]:
		var quota := kind_bounds(kind, region)
		var seen: int = int(counts.get(kind, 0))
		if seen < quota.x or seen > quota.y:
			problems.append("kind %d appears %d times, expected %d..%d" % [kind, seen, quota.x, quota.y])

	for layer in anchor_layers(region):
		for place in map.nodes_in(layer):
			if not is_combat_kind(place.kind):
				problems.append("anchor layer %d holds a non-combat node %s" % [layer, place.id])

	var hidden: Array = map.places_of(SpringPlace.Kind.HIDDEN)
	if hidden.size() != 1:
		problems.append("%d hidden nodes, expected exactly one" % hidden.size())
	for place in hidden:
		if not (profile.get("hidden_layers", []) as Array).has(place.layer):
			problems.append("hidden node sits on layer %d, which is not allowed" % place.layer)

	var paths: int = map.path_count()
	var min_paths: int = int(profile.get("min_paths", MIN_PATHS))
	if paths < min_paths:
		problems.append("only %d complete paths, floor %d" % [paths, min_paths])
	return problems


## Last resort when every attempt failed. Every node connects to every node of
## the next layer, which breaks the degree caps on purpose: this graph is only
## ever shown after a WARNING, and a reachable boss matters more than a pretty
## one. Deliberately does not consume the seed, so the shape is the same for
## every run that lands here and is recognisable in a bug report.
static func _degraded(region: StringName = RealmContent.SPRING) -> SpringRunMap:
	var map := SpringRunMap.new()
	var spec := layer_spec(region)
	for layer in range(int(RealmContent.profile(region).get("layer_count", 0))):
		map.add_layer()
		var row: Dictionary = spec[layer]
		var rng := RandomNumberGenerator.new()
		rng.seed = 0
		var kinds := _compose_kinds(rng, row, int(row["min"]))
		for slot in range(kinds.size()):
			map.add_node(SpringPlace.create_in_layer(
				StringName("n_%d_%d" % [layer, slot]), kinds[slot], layer, slot))
	var hidden_layer: int = int((RealmContent.profile(region).get("hidden_layers", [0]) as Array)[0])
	var hidden_slot: int = map.nodes_in(hidden_layer).size()
	map.add_node(SpringPlace.create_in_layer(
		StringName("n_%d_%d" % [hidden_layer, hidden_slot]), SpringPlace.Kind.HIDDEN,
		hidden_layer, hidden_slot, "隐秘之地", &"hidden_hoard"))
	for layer in range(map.layer_count() - 1):
		for source in map.nodes_in(layer):
			for target in map.nodes_in(layer + 1):
				map.connect_node(source.id, target.id)
	return map
