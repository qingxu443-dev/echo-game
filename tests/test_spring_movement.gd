extends "res://tests/framework/test_case.gd"

## 春之境 node-to-node movement (分层图重设计 2026-11-29 §1.2).
##
## Replaces the old grid/stamina suite. The rules worth pinning are the ones a
## player would notice immediately if they broke: you may only step onto a node
## the current one actually leads to, you may never go back, the boss ends the
## run, and a hidden node does not exist until it is revealed.

const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")

const SEED: int = 20261129


func _run() -> void:
	_test_a_fresh_run_starts_at_the_entry()
	_test_only_neighbours_are_reachable()
	_test_walking_moves_one_layer_at_a_time()
	_test_a_node_cannot_be_revisited()
	_test_the_boss_ends_the_run()
	_test_a_finished_run_offers_nothing()
	_test_the_hidden_node_stays_invisible_until_revealed()
	_test_completing_marks_only_that_node()
	_test_the_progress_label_follows_the_layer()
	_test_a_full_walk_reaches_the_boss()


func _test_a_fresh_run_starts_at_the_entry() -> void:
	var run := SpringRun.begin(SEED)
	_check(run.current_node == &"", "a new run has not stepped anywhere yet")
	_check(run.visited.is_empty(), "the path walked is empty")
	_check(run.node_here() == null, "there is no node underfoot")
	_check(run.layer_here() == -1, "the layer index is -1 before the first step")
	var entry: Array[StringName] = run.available_next()
	_check(entry.size() == run.map.nodes_in(0).size(), "every entry node is offered", "got %d" % entry.size())
	for node_id in entry:
		_check(run.map.layer_of(node_id) == 0, "the first offer is always on layer 0")


func _test_only_neighbours_are_reachable() -> void:
	var run := SpringRun.begin(SEED)
	var first: StringName = run.available_next()[0]
	_check(run.enter_node(first), "stepping onto an entry node works")
	var offered: Array[StringName] = run.available_next()
	var expected: Array = run.map.next_of(first)
	_check(offered.size() <= expected.size(), "the offer never exceeds the outgoing edges", "%d vs %d" % [offered.size(), expected.size()])
	for node_id in offered:
		_check(run.map.layer_of(node_id) == 1, "every offer is one layer down")
		_check(run.map.prev_of(node_id).has(first), "every offer is an actual neighbour of where we stand")
	var far: SpringPlace = run.map.nodes_in(3)[0]
	_check(not run.can_enter(far.id), "a node three layers away cannot be entered")
	_check(not run.enter_node(far.id), "and the attempt leaves the run where it was")
	_check(run.current_node == first, "the position survived the refused step")


func _test_walking_moves_one_layer_at_a_time() -> void:
	var run := SpringRun.begin(SEED)
	for layer in range(4):
		var options: Array[StringName] = run.available_next()
		_check(not options.is_empty(), "layer %d offers at least one step" % layer)
		_check(run.enter_node(options[0]), "stepping onto layer %d works" % layer)
		_check(run.layer_here() == layer, "the run now stands on layer %d" % layer, "got %d" % run.layer_here())
	_check(run.visited.size() == 4, "the walked path lists every step", "got %d" % run.visited.size())


func _test_a_node_cannot_be_revisited() -> void:
	var run := SpringRun.begin(SEED)
	var first: StringName = run.available_next()[0]
	run.enter_node(first)
	run.enter_node(run.available_next()[0])
	_check(not run.can_enter(first), "a node already walked past is not on offer again")
	_check(not run.enter_node(first), "and cannot be entered")


func _test_the_boss_ends_the_run() -> void:
	var run := _run_at_boss()
	var boss: SpringPlace = run.node_here()
	_check(boss.kind == SpringPlace.Kind.BOSS, "the walk ends on the boss node")
	_check(not run.finished, "reaching the boss does not end the run by itself")
	run.complete_here()
	_check(run.finished, "beating the boss ends 春之境")
	_check(run.finish_reason == "cleared", "a boss victory is a clear", run.finish_reason)


func _test_a_finished_run_offers_nothing() -> void:
	var run := _run_at_boss()
	run.complete_here()
	_check(run.available_next().is_empty(), "a finished run offers no further steps")
	_check(not run.can_enter(run.current_node), "and nothing is enterable")


func _test_the_hidden_node_stays_invisible_until_revealed() -> void:
	var run := SpringRun.begin(SEED)
	_check(run.hidden_node_id != &"", "the map carries a hidden node")
	var hidden: SpringPlace = run.map.node(run.hidden_node_id)
	_check(hidden != null and hidden.kind == SpringPlace.Kind.HIDDEN, "the hidden node is the hidden one")
	# Walk a route that keeps the hidden node reachable. Picking the first option
	# every time can bypass its predecessor entirely, and once past its layer no
	# predecessor exists - so the walk follows the reverse-reachable set instead.
	var can_reach: Dictionary = _can_reach(run, hidden.id)
	var guard: int = 0
	while not run.map.next_of(run.current_node).has(hidden.id) and guard < 40:
		var step: StringName = &""
		for candidate in run.available_next():
			if can_reach.has(candidate):
				step = candidate
				break
		_check(step != &"", "the walk can still advance toward the hidden node")
		if step == &"":
			return
		run.enter_node(step)
		guard += 1
	_check(run.map.next_of(run.current_node).has(hidden.id), "a predecessor of the hidden node was reached")
	_check(not run.available_next().has(hidden.id), "an unrevealed hidden node is not on offer")
	_check(run.reveal_hidden(), "the reveal succeeds once")
	_check(run.available_next().has(hidden.id), "a revealed hidden node joins the offer")
	_check(not run.reveal_hidden(), "the reveal cannot happen twice")


func _test_completing_marks_only_that_node() -> void:
	var run := SpringRun.begin(SEED)
	var first: StringName = run.available_next()[0]
	run.enter_node(first)
	run.complete_here()
	_check(run.is_completed(first), "the node underfoot is marked done")
	var other: StringName = run.map.nodes_in(0)[0].id
	if other != first:
		_check(not run.is_completed(other), "a node never visited stays undone")
	_check(not run.finished, "completing an ordinary node does not end the run")


func _test_the_progress_label_follows_the_layer() -> void:
	var run := SpringRun.begin(SEED)
	_check(run.progress_label().contains("入口"), "before the first step the label says entry", run.progress_label())
	run.enter_node(run.available_next()[0])
	_check(run.progress_label().contains("第 1"), "after one step the label reads layer 1", run.progress_label())


func _test_a_full_walk_reaches_the_boss() -> void:
	## Every seed must be walkable from entry to boss without getting stuck -
	## that is what the reachability invariants promise, and this is the player's
	## version of the same claim.
	var problems: Array[String] = []
	for run_seed in range(30):
		var run := SpringRun.begin(run_seed)
		var steps: int = 0
		while not run.finished and steps < GeneratorScript.LAYER_COUNT + 2:
			var options: Array[StringName] = run.available_next()
			if options.is_empty():
				problems.append("seed %d stuck on layer %d" % [run_seed, run.layer_here()])
				break
			run.enter_node(options[0])
			run.complete_here()
			steps += 1
		if not run.finished:
			problems.append("seed %d never finished" % run_seed)
	_check(problems.is_empty(), "every seed can be walked to the boss", str(problems.slice(0, 4)))


## Every node from which `target` can still be reached by walking forward.
func _can_reach(run: SpringRun, target: StringName) -> Dictionary:
	var seen: Dictionary = {}
	var stack: Array[StringName] = [target]
	while not stack.is_empty():
		var current: StringName = stack.pop_back()
		if seen.has(current):
			continue
		seen[current] = true
		for source_id in run.map.prev_of(current):
			stack.append(source_id)
	return seen


## Places the run on the layer above the boss and steps onto it.
func _run_at_boss() -> SpringRun:
	var run := SpringRun.begin(SEED)
	var boss_layer: int = run.map.layer_count() - 1
	while run.layer_here() < boss_layer - 1:
		run.enter_node(run.available_next()[0])
	var boss_id: StringName = run.map.nodes_in(boss_layer)[0].id
	run.enter_node(boss_id)
	return run
