extends "res://tests/framework/test_case.gd"

## 春之境 layered map generator (分层图重设计 2026-11-29 §2).
##
## The document fixes the rules; this suite pins them. Three groups:
##   - determinism: the same seed must rebuild the same graph, because saves
##     store a seed and nothing else (§1.9);
##   - the ten invariants of §2.5, over enough seeds that a rare branch cannot
##     hide;
##   - the properties the design leans on but that no single invariant states -
##     the anchor floor, the shop/rest quota, the shuffle actually shuffling.

const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const MapScript = preload("res://scripts/spring/spring_run_map.gd")

const SAMPLE_SEEDS: int = 200


func _run() -> void:
	_test_a_seed_rebuilds_the_same_graph()
	_test_different_seeds_give_different_graphs()
	_test_the_first_attempt_is_accepted()
	_test_every_invariant_holds_across_seeds()
	_test_layer_count_and_boss_position()
	_test_layer_node_counts_stay_in_their_range()
	_test_every_map_carries_one_hidden_node()
	_test_edges_only_go_one_layer_forward()
	_test_kind_quotas_match_the_skeleton()
	_test_anchor_layers_are_all_combat()
	_test_every_path_fights_at_least_three_times()
	_test_every_path_is_ten_nodes_long()
	_test_path_count_matches_enumeration()
	_test_path_floor_is_met()
	_test_shop_slot_is_shuffled()
	_test_seed_mixer_is_stable_and_per_attempt()
	_test_connect_rejects_illegal_edges()
	_test_generated_nodes_default_their_fields()
	_test_degraded_graph_still_reaches_the_boss()


func _test_a_seed_rebuilds_the_same_graph() -> void:
	for run_seed in [0, 1, 7, 20261129, 999983]:
		var first := GeneratorScript.generate(run_seed)
		var second := GeneratorScript.generate(run_seed)
		_check(_fingerprint(first) == _fingerprint(second), "seed %d rebuilds the same graph" % run_seed, _fingerprint(first))


func _test_different_seeds_give_different_graphs() -> void:
	var seen: Dictionary = {}
	for run_seed in range(50):
		seen[_fingerprint(GeneratorScript.generate(run_seed))] = true
	_check(seen.size() >= 45, "fifty seeds do not collapse into a handful of graphs", "distinct=%d" % seen.size())


func _test_the_first_attempt_is_accepted() -> void:
	var worst: int = 0
	for run_seed in range(SAMPLE_SEEDS):
		GeneratorScript.generate(run_seed)
		worst = maxi(worst, GeneratorScript.last_attempts)
	_check(worst == 1, "every seed is accepted on the first attempt", "worst=%d" % worst)


func _test_every_invariant_holds_across_seeds() -> void:
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		for problem in GeneratorScript.validate(GeneratorScript.generate(run_seed)):
			problems.append("seed %d: %s" % [run_seed, problem])
	_check(problems.is_empty(), "the ten invariants hold for %d seeds" % SAMPLE_SEEDS, str(problems.slice(0, 4)))


func _test_layer_count_and_boss_position() -> void:
	var map := GeneratorScript.generate(20261129)
	_check(map.layer_count() == GeneratorScript.LAYER_COUNT, "the graph has ten layers", "got %d" % map.layer_count())
	_check(map.boss() != null, "the graph has a boss")
	_check(map.boss().layer == GeneratorScript.LAYER_COUNT - 1, "the boss sits on the last layer", "layer %d" % map.boss().layer)
	_check(map.places_of(SpringPlace.Kind.BOSS).size() == 1, "there is exactly one boss")
	_check(map.nodes_in(GeneratorScript.LAYER_COUNT - 1).size() == 1, "the last layer holds the boss alone")


func _test_layer_node_counts_stay_in_their_range() -> void:
	var spec := GeneratorScript.layer_spec()
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		var map := GeneratorScript.generate(run_seed)
		for layer in range(spec.size()):
			# The hidden node is an extra slot on its layer, not part of the pool.
			var hidden_here: int = 0
			for place in map.nodes_in(layer):
				if place.kind == SpringPlace.Kind.HIDDEN:
					hidden_here += 1
			var count: int = map.nodes_in(layer).size() - hidden_here
			if count < int(spec[layer]["min"]) or count > int(spec[layer]["max"]):
				problems.append("seed %d layer %d has %d" % [run_seed, layer, count])
	_check(problems.is_empty(), "every layer stays inside its node range", str(problems.slice(0, 4)))

	var bounds := GeneratorScript.node_bounds()
	var total: int = GeneratorScript.generate(20261129).node_count()
	_check(total >= bounds.x and total <= bounds.y, "the node total stays inside the skeleton bounds", "got %d in %d..%d" % [total, bounds.x, bounds.y])


func _test_every_map_carries_one_hidden_node() -> void:
	var layers: Dictionary = {}
	for run_seed in range(SAMPLE_SEEDS):
		var map := GeneratorScript.generate(run_seed)
		var hidden: Array = map.places_of(SpringPlace.Kind.HIDDEN)
		if hidden.size() != 1:
			_check(false, "seed %d carries exactly one hidden node" % run_seed, "got %d" % hidden.size())
			return
		layers[hidden[0].layer] = true
	_check(true, "every seed carries exactly one hidden node")
	var allowed: bool = true
	for layer in layers.keys():
		if not GeneratorScript.HIDDEN_LAYERS.has(layer):
			allowed = false
	_check(allowed, "the hidden node only ever sits on an allowed layer", str(layers.keys()))
	_check(layers.size() >= 3, "the hidden node is not pinned to one layer", str(layers.keys()))


func _test_edges_only_go_one_layer_forward() -> void:
	var map := GeneratorScript.generate(20261129)
	var problems: Array[String] = []
	var seen: Dictionary = {}
	for layer in range(map.layer_count()):
		for source in map.nodes_in(layer):
			for target_id in map.next_of(source.id):
				var target: SpringPlace = map.node(target_id)
				if target == null:
					problems.append("%s points at an unknown node" % source.id)
					continue
				if target.layer != layer + 1:
					problems.append("%s jumps to layer %d" % [source.id, target.layer])
				var edge := "%s>%s" % [source.id, target_id]
				if seen.has(edge):
					problems.append("duplicate edge %s" % edge)
				seen[edge] = true
	_check(problems.is_empty(), "edges never skip a layer and never repeat", str(problems.slice(0, 4)))
	_check(map.edge_count() == seen.size(), "the edge count agrees with a full walk", "index=%d walked=%d" % [map.edge_count(), seen.size()])


func _test_kind_quotas_match_the_skeleton() -> void:
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		var counts: Dictionary = GeneratorScript.generate(run_seed).kind_counts()
		for kind in [SpringPlace.Kind.SHOP, SpringPlace.Kind.REST, SpringPlace.Kind.BOSS,
				SpringPlace.Kind.ELITE, SpringPlace.Kind.BATTLE, SpringPlace.Kind.EVENT]:
			var quota := GeneratorScript.kind_bounds(kind)
			var seen: int = int(counts.get(kind, 0))
			if seen < quota.x or seen > quota.y:
				problems.append("seed %d kind %d seen %d in %d..%d" % [run_seed, kind, seen, quota.x, quota.y])
	_check(problems.is_empty(), "the shop, rest and boss quotas are structural", str(problems.slice(0, 4)))

	var sample := GeneratorScript.generate(20261129).kind_counts()
	_check(int(sample.get(SpringPlace.Kind.SHOP, 0)) == 2, "two shops, one per shop layer")
	_check(int(sample.get(SpringPlace.Kind.REST, 0)) == 2, "two rests, one per rest layer")
	_check(int(sample.get(SpringPlace.Kind.ELITE, 0)) >= 1, "at least one elite is always on the map")


func _test_anchor_layers_are_all_combat() -> void:
	_check(GeneratorScript.anchor_layers() == [0, 4, 7], "the skeleton anchors layers 0, 4 and 7", str(GeneratorScript.anchor_layers()))
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		var map := GeneratorScript.generate(run_seed)
		for layer in GeneratorScript.anchor_layers():
			for place in map.nodes_in(layer):
				if not place.is_combat():
					problems.append("seed %d layer %d holds %s" % [run_seed, layer, place.id])
	_check(problems.is_empty(), "anchor layers never offer a non-combat node", str(problems.slice(0, 4)))


func _test_every_path_fights_at_least_three_times() -> void:
	## The floor the design promises. It comes from the three anchor layers, not
	## from luck, so it must hold for every path of every seed - not on average.
	var problems: Array[String] = []
	var lowest: int = 99
	for run_seed in range(40):
		var map := GeneratorScript.generate(run_seed)
		for path in map.all_paths():
			var fights: int = 0
			for place_id in path:
				var place: SpringPlace = map.node(place_id)
				if place.kind == SpringPlace.Kind.BATTLE or place.kind == SpringPlace.Kind.ELITE:
					fights += 1
			lowest = mini(lowest, fights)
			if fights < 3:
				problems.append("seed %d path with %d fights" % [run_seed, fights])
	_check(problems.is_empty(), "no path reaches the boss on fewer than three fights", str(problems.slice(0, 4)))
	_check(lowest == 3, "the floor is exactly the three anchor layers", "lowest=%d" % lowest)


func _test_every_path_is_ten_nodes_long() -> void:
	var map := GeneratorScript.generate(20261129)
	var lengths: Dictionary = {}
	for path in map.all_paths():
		lengths[path.size()] = true
	_check(lengths.keys() == [GeneratorScript.LAYER_COUNT], "every path visits exactly ten nodes", str(lengths.keys()))


func _test_path_count_matches_enumeration() -> void:
	for run_seed in [0, 3, 20261129, 424242]:
		var map := GeneratorScript.generate(run_seed)
		_check(map.path_count() == map.all_paths().size(), "seed %d path count agrees with enumeration" % run_seed,
			"dp=%d walked=%d" % [map.path_count(), map.all_paths().size()])


func _test_path_floor_is_met() -> void:
	var lowest: int = 1 << 30
	for run_seed in range(SAMPLE_SEEDS):
		lowest = mini(lowest, GeneratorScript.generate(run_seed).path_count())
	_check(lowest >= GeneratorScript.MIN_PATHS, "no seed drops below the path floor", "lowest=%d" % lowest)
	_check(lowest >= 40, "the floor has real headroom, so it is a regression guard and not a live limit", "lowest=%d" % lowest)


func _test_shop_slot_is_shuffled() -> void:
	## If the shuffle were dropped, the shop would sit in the same slot every
	## run and one half of the map would never lead to it.
	var slots: Dictionary = {}
	for run_seed in range(40):
		for place in GeneratorScript.generate(run_seed).places_of(SpringPlace.Kind.SHOP):
			slots[place.slot] = true
	_check(slots.size() >= 3, "the shop lands in more than two slots across seeds", str(slots.keys()))


func _test_seed_mixer_is_stable_and_per_attempt() -> void:
	_check(GeneratorScript.graph_seed(7, 0) == GeneratorScript.graph_seed(7, 0), "the mixer is a pure function")
	_check(GeneratorScript.graph_seed(7, 0) != GeneratorScript.graph_seed(7, 1), "a retry moves the seed")
	_check(GeneratorScript.graph_seed(7, 0) != GeneratorScript.graph_seed(8, 0), "a different run moves the seed")
	_check(GeneratorScript.graph_seed(-1, 0) > 0, "a negative run seed still yields a positive mixer value")


func _test_connect_rejects_illegal_edges() -> void:
	var map := MapScript.new()
	map.add_layer()
	map.add_layer()
	map.add_layer()
	var first := SpringPlace.create_in_layer(&"a", SpringPlace.Kind.BATTLE, 0, 0)
	var second := SpringPlace.create_in_layer(&"b", SpringPlace.Kind.BATTLE, 1, 0)
	var third := SpringPlace.create_in_layer(&"c", SpringPlace.Kind.BATTLE, 2, 0)
	map.add_node(first)
	map.add_node(second)
	map.add_node(third)
	_check(map.connect_node(&"a", &"b"), "an adjacent edge is accepted")
	_check(not map.connect_node(&"a", &"b"), "a duplicate edge is rejected")
	_check(not map.connect_node(&"a", &"a"), "a self loop is rejected")
	_check(not map.connect_node(&"a", &"c"), "a two-layer jump is rejected")
	_check(not map.connect_node(&"a", &"missing"), "an unknown target is rejected")
	_check(not map.add_node(first), "a duplicate node id is rejected")
	_check(not map.add_node(SpringPlace.create_in_layer(&"x", SpringPlace.Kind.BATTLE, 9, 0)), "a node on a missing layer is rejected")


func _test_generated_nodes_default_their_fields() -> void:
	var shop := SpringPlace.create_in_layer(&"n_2_1", SpringPlace.Kind.SHOP, 2, 1)
	_check(not shop.one_shot, "a generated shop stays repeatable")
	_check(shop.title_zh == "春市" or shop.title_zh == "商店", "a generated node names its kind", shop.title_zh)
	_check(shop.layer == 2 and shop.slot == 1, "a generated node keeps its position")
	var rest := SpringPlace.create_in_layer(&"n_8_0", SpringPlace.Kind.REST, 8, 0)
	_check(rest.one_shot, "a generated rest is one-shot")
	_check(rest.title_zh == "休整", "the rest node is labelled", rest.title_zh)
	var template := SpringPlace.create(&"t", SpringPlace.Kind.BATTLE, Vector2i(1, 2), "战斗")
	_check(template.layer == -1, "a template place has no layer")


func _test_degraded_graph_still_reaches_the_boss() -> void:
	## The fallback breaks the degree caps on purpose. What it may never break is
	## the one thing that keeps a run playable: the boss is reachable.
	var map: SpringRunMap = GeneratorScript._degraded()
	_check(map.layer_count() == GeneratorScript.LAYER_COUNT, "the degraded graph still has ten layers")
	_check(map.reachable_from_entry().size() == map.node_count(), "the degraded graph reaches every node")
	_check(map.reachable_to_boss().size() == map.node_count(), "the degraded graph reaches the boss from every node")
	_check(map.path_count() >= GeneratorScript.MIN_PATHS, "the degraded graph has paths to walk")


func _fingerprint(map: SpringRunMap) -> String:
	var parts: Array[String] = []
	for layer in range(map.layer_count()):
		var kinds: Array[String] = []
		for place in map.nodes_in(layer):
			kinds.append(str(place.kind))
		parts.append("L%d[%s]" % [layer, ",".join(kinds)])
	for layer in range(map.layer_count() - 1):
		for source in map.nodes_in(layer):
			var targets: Array[String] = []
			for target_id in map.next_of(source.id):
				targets.append(String(target_id))
			parts.append("%s>%s" % [source.id, ",".join(targets)])
	return "|".join(parts)
