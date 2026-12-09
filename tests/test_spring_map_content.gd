extends "res://tests/framework/test_case.gd"

## 春之境 map content (分层图重设计 2026-11-29 §2.7).
##
## The generator owns the shape, this suite owns what stands on it. Two things
## matter: every node a run can walk into must carry a playable id, and the
## assignment must be reproducible from the seed alone - otherwise a resumed run
## would face a different set of battles on the same map.

const RealmScript = preload("res://scripts/realm/realm_content.gd")
const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")
const EncounterScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EventScript = preload("res://scripts/spring/spring_event_catalog.gd")

const SAMPLE_SEEDS: int = 120


func _run() -> void:
	_test_every_combat_node_carries_a_real_encounter()
	_test_every_event_node_carries_a_real_event()
	_test_the_story_anchor_appears_once()
	_test_the_reveal_only_event_is_never_placed()
	_test_events_do_not_repeat_while_the_pool_lasts()
	_test_titles_follow_the_catalogs()
	_test_filling_is_reproducible()
	_test_filling_does_not_reshape_the_map()
	_test_different_seeds_assign_differently()
	_test_a_full_map_leaves_no_node_blank()
	_test_summer_guarantees_both_special_events_on_separate_layers()


func _test_every_combat_node_carries_a_real_encounter() -> void:
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		var map := _filled(run_seed)
		for place in map.all_nodes():
			if place.kind == SpringPlace.Kind.SHOP or place.kind == SpringPlace.Kind.REST:
				continue
			if String(place.payload).is_empty():
				problems.append("seed %d %s has no payload" % [run_seed, place.id])
				continue
			if not EncounterScript.has_encounter(place.payload) and not EventScript.has_event(place.payload):
				problems.append("seed %d %s carries unknown %s" % [run_seed, place.id, place.payload])
	_check(problems.is_empty(), "every node carries an id the catalogs know", str(problems.slice(0, 4)))

	var map := _filled(20261129)
	for place in map.places_of(SpringPlace.Kind.BATTLE):
		_check(not EncounterScript.is_elite_or_boss(place.payload), "%s is an ordinary battle" % place.id, String(place.payload))
	for place in map.places_of(SpringPlace.Kind.ELITE):
		_check(EncounterScript.is_elite_or_boss(place.payload), "%s is an elite" % place.id, String(place.payload))
		_check(String(place.payload).begins_with("E-"), "%s draws from the elite table" % place.id, String(place.payload))
	var boss := map.boss()
	_check(boss != null and EncounterScript.is_elite_or_boss(boss.payload), "the boss node carries a boss", String(boss.payload) if boss != null else "none")
	_check(EncounterScript.BOSSES.has(String(boss.payload)) if boss != null else false, "the boss id comes from the boss table", String(boss.payload) if boss != null else "none")


func _test_every_event_node_carries_a_real_event() -> void:
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		for place in _filled(run_seed).places_of(SpringPlace.Kind.EVENT):
			if not EventScript.has_event(place.payload):
				problems.append("seed %d %s carries %s" % [run_seed, place.id, place.payload])
	_check(problems.is_empty(), "every event node names a real event", str(problems.slice(0, 4)))


func _test_the_story_anchor_appears_once() -> void:
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		var count: int = 0
		for place in _filled(run_seed).places_of(SpringPlace.Kind.EVENT):
			if String(place.payload) == _anchor_event():
				count += 1
		if count != 1:
			problems.append("seed %d has the anchor %d times" % [run_seed, count])
	_check(problems.is_empty(), "「没有寄出的信」 appears exactly once per map", str(problems.slice(0, 4)))


func _test_the_reveal_only_event_is_never_placed() -> void:
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		for place in _filled(run_seed).places_of(SpringPlace.Kind.EVENT):
			if String(place.payload) == _reveal_only_event():
				problems.append("seed %d put the hoard on %s" % [run_seed, place.id])
	_check(problems.is_empty(), "the reveal-only event never lands on an ordinary event node", str(problems.slice(0, 4)))


func _test_events_do_not_repeat_while_the_pool_lasts() -> void:
	## Nine ordinary events plus the anchor. A map can hold eleven event nodes,
	## so a repeat is legitimate once the pool is dry - what is never legitimate
	## is a repeat while an unused event is still on the table.
	var pool_size: int = _event_pool().size() + 1
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		var seen: Dictionary = {}
		var nodes: int = 0
		for place in _filled(run_seed).places_of(SpringPlace.Kind.EVENT):
			seen[String(place.payload)] = true
			nodes += 1
		var expected: int = mini(nodes, pool_size)
		if seen.size() != expected:
			problems.append("seed %d used %d distinct for %d nodes (pool %d)" % [run_seed, seen.size(), nodes, pool_size])
	_check(problems.is_empty(), "events only repeat once the pool is exhausted", str(problems.slice(0, 4)))


func _test_titles_follow_the_catalogs() -> void:
	var map := _filled(20261129)
	var problems: Array[String] = []
	for place in map.all_nodes():
		if place.kind == SpringPlace.Kind.SHOP or place.kind == SpringPlace.Kind.REST:
			continue
		var event_like: bool = place.kind == SpringPlace.Kind.EVENT or place.kind == SpringPlace.Kind.HIDDEN
		var expected: String = EventScript.title_of(place.payload) if event_like else EncounterScript.title_of(place.payload)
		if place.title_zh != expected:
			problems.append("%s titled %s, expected %s" % [place.id, place.title_zh, expected])
	_check(problems.is_empty(), "every title is the catalog's own", str(problems.slice(0, 4)))


func _test_filling_is_reproducible() -> void:
	for run_seed in [0, 7, 20261129]:
		var first := _filled(run_seed)
		var second := _filled(run_seed)
		_check(_content_fingerprint(first) == _content_fingerprint(second), "seed %d assigns the same content twice" % run_seed)


func _test_filling_does_not_reshape_the_map() -> void:
	for run_seed in [0, 7, 20261129]:
		var bare := GeneratorScript.generate(run_seed)
		var before: String = "%d/%d/%d" % [bare.node_count(), bare.edge_count(), bare.path_count()]
		ContentScript.fill(bare, run_seed)
		var after: String = "%d/%d/%d" % [bare.node_count(), bare.edge_count(), bare.path_count()]
		_check(before == after, "seed %d keeps its shape after filling" % run_seed, "%s -> %s" % [before, after])


func _test_different_seeds_assign_differently() -> void:
	var seen: Dictionary = {}
	for run_seed in range(30):
		seen[_content_fingerprint(_filled(run_seed))] = true
	_check(seen.size() >= 25, "thirty seeds do not all get the same content", "distinct=%d" % seen.size())


func _test_a_full_map_leaves_no_node_blank() -> void:
	## A node with no payload would open an empty overlay instead of failing
	## loudly, so the allocator must never leave one behind - including on the
	## degraded graph, which the player only reaches when something is already
	## wrong.
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		for place in _filled(run_seed).all_nodes():
			if place.kind == SpringPlace.Kind.SHOP or place.kind == SpringPlace.Kind.REST:
				continue
			if String(place.payload).is_empty():
				problems.append("seed %d %s" % [run_seed, place.id])
	_check(problems.is_empty(), "no playable node is left without a payload", str(problems.slice(0, 4)))

	var degraded: SpringRunMap = GeneratorScript._degraded()
	ContentScript.fill(degraded, 4242)
	var blank: int = 0
	for place in degraded.all_nodes():
		if place.kind != SpringPlace.Kind.SHOP and place.kind != SpringPlace.Kind.REST and String(place.payload).is_empty():
			blank += 1
	_check(blank == 0, "the degraded graph is filled too", "blank=%d" % blank)



func _test_summer_guarantees_both_special_events_on_separate_layers() -> void:
	var problems: Array[String] = []
	for run_seed in range(SAMPLE_SEEDS):
		var map := GeneratorScript.generate(run_seed, RealmScript.SUMMER)
		ContentScript.fill(map, run_seed, RealmScript.SUMMER)
		var mushroom_nodes: Array = []
		var exchange_nodes: Array = []
		for place in map.places_of(SpringPlace.Kind.EVENT):
			if String(place.payload) == RealmScript.SUMMER_GUARANTEED_EVENT:
				mushroom_nodes.append(place)
			elif String(place.payload) == RealmScript.SUMMER_EXCHANGE_EVENT:
				exchange_nodes.append(place)
		if mushroom_nodes.size() != 1 or exchange_nodes.size() != 1:
			problems.append("seed %d mushroom=%d exchange=%d" % [run_seed, mushroom_nodes.size(), exchange_nodes.size()])
			continue
		var mushroom = mushroom_nodes[0]
		var exchange = exchange_nodes[0]
		if not EventScript.has_event(exchange.payload):
			problems.append("seed %d exchange event is missing from the event catalog" % run_seed)
		if mushroom.layer == exchange.layer:
			problems.append("seed %d both special events share layer %d" % [run_seed, mushroom.layer])
		if not map.reachable_from_entry().has(mushroom.id) or not map.reachable_to_boss().has(mushroom.id):
			problems.append("seed %d mushroom is not on a complete route" % run_seed)
		if not map.reachable_from_entry().has(exchange.id) or not map.reachable_to_boss().has(exchange.id):
			problems.append("seed %d exchange is not on a complete route" % run_seed)
	_check(problems.is_empty(), "Summer always places one mushroom secret and one exchange on separate reachable layers", str(problems.slice(0, 6)))

func _filled(run_seed: int) -> SpringRunMap:
	var map := GeneratorScript.generate(run_seed)
	ContentScript.fill(map, run_seed)
	return map


func _content_fingerprint(map: SpringRunMap) -> String:
	var parts: Array[String] = []
	for layer in range(map.layer_count()):
		for place in map.nodes_in(layer):
			parts.append("%s=%s" % [place.id, place.payload])
	return "|".join(parts)


func _profile() -> Dictionary:
	return RealmScript.profile(RealmScript.SPRING)


func _anchor_event() -> String:
	return str(_profile().get("anchor_event", ""))


func _reveal_only_event() -> String:
	return str(_profile().get("reveal_only_event", ""))


func _event_pool() -> Array:
	return _profile().get("event_pool", [])
