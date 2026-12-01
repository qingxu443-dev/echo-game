extends "res://tests/framework/test_case.gd"

## 春之境 hard mode: the locked route chain (分层图重设计 §1.8).
##
## Two things have to be true for the mode to mean anything: an illegal chain
## cannot be built, and once locked the run cannot leave it. The second half is
## the important one - it is enforced in `SpringRun.can_enter`, so it holds no
## matter which screen or script asks.

const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")

const SEED: int = 20261129


func _run() -> void:
	_test_a_hard_run_starts_planning()
	_test_a_normal_run_is_unaffected()
	_test_the_chain_only_grows_along_edges()
	_test_a_full_chain_reaches_the_boss()
	_test_locking_requires_the_boss()
	_test_a_locked_run_refuses_every_other_node()
	_test_a_locked_chain_cannot_be_edited()
	_test_the_cursor_walks_the_chain()
	_test_the_plan_survives_a_round_trip()
	_test_a_locked_route_can_be_walked_to_the_boss()
	_test_planning_does_not_swallow_modals()
	_test_the_lock_also_checks_the_graph()
	_test_marching_waits_for_the_bag_and_the_pickup_prompt()


func _test_a_hard_run_starts_planning() -> void:
	var run := SpringRun.begin(SEED, true)
	_check(run.route_plan.hard_mode, "a hard run carries a hard plan")
	_check(run.route_plan.is_planning(), "it starts in the planning phase")
	_check(not run.route_plan.locked, "and is not locked yet")
	_check(run.route_plan.waypoints.is_empty(), "with an empty chain")
	_check(not run.can_enter(run.map.nodes_in(0)[0].id), "no step is legal until the route is locked")
	_check(not run.enter_node(run.map.nodes_in(0)[0].id), "and the attempt leaves the run at the entry")


func _test_a_normal_run_is_unaffected() -> void:
	var run := SpringRun.begin(SEED, false)
	_check(not run.route_plan.hard_mode, "a normal run carries a normal plan")
	_check(not run.route_plan.is_planning(), "it is never in the planning phase")
	_check(run.can_enter(run.map.nodes_in(0)[0].id), "normal movement is unrestricted")


func _test_the_chain_only_grows_along_edges() -> void:
	var run := SpringRun.begin(SEED, true)
	var plan := run.route_plan
	var entry: SpringPlace = run.map.nodes_in(0)[0]
	_check(plan.can_append(run.map, entry.id), "the first stop may sit on the entry layer")
	_check(not plan.can_append(run.map, run.map.nodes_in(2)[0].id), "a stop two layers down cannot start the chain")
	_check(plan.append(run.map, entry.id), "appending the entry works")
	_check(not plan.can_append(run.map, entry.id), "the same stop cannot be added twice")
	var far: SpringPlace = run.map.nodes_in(3)[0]
	_check(not plan.append(run.map, far.id), "a stop that is not an edge away is refused")
	var neighbour: StringName = run.map.next_of(entry.id)[0]
	_check(plan.append(run.map, neighbour), "an actual neighbour is accepted")


func _test_a_full_chain_reaches_the_boss() -> void:
	for run_seed in range(20):
		var run := SpringRun.begin(run_seed, true)
		var chain := _build_chain(run)
		_check(chain.size() == run.map.layer_count(), "seed %d chains one stop per layer" % run_seed, "got %d" % chain.size())
		_check(run.route_plan.ends_at_boss(run.map), "seed %d chain ends on the boss" % run_seed)
		_check(run.route_plan.can_lock(run.map), "seed %d chain can be locked" % run_seed)


func _test_locking_requires_the_boss() -> void:
	var run := SpringRun.begin(SEED, true)
	run.route_plan.append(run.map, run.map.nodes_in(0)[0].id)
	_check(not run.route_plan.can_lock(run.map), "a one-stop chain cannot be locked")
	_check(not run.route_plan.lock(run.map), "and the lock is refused")
	_check(run.route_plan.is_planning(), "the run is still planning")


func _test_a_locked_run_refuses_every_other_node() -> void:
	var run := SpringRun.begin(SEED, true)
	_build_chain(run)
	_check(run.route_plan.lock(run.map), "a full chain locks")
	_check(run.route_plan.is_locked_active(), "the plan is now active")
	var next: StringName = run.route_plan.next_waypoint()
	_check(next == run.route_plan.waypoints[0], "the first stop is the next stop")
	_check(run.can_enter(next), "the planned stop is enterable")
	for layer in range(run.map.layer_count()):
		for place in run.map.nodes_in(layer):
			if place.id == next:
				continue
			if place.kind == SpringPlace.Kind.HIDDEN and not run.hidden_revealed:
				continue
			if not run.can_enter(place.id):
				continue
			_check(false, "a locked run accepted an off-route node", String(place.id))
			return
	_check(true, "no off-route node is enterable")


func _test_a_locked_chain_cannot_be_edited() -> void:
	var run := SpringRun.begin(SEED, true)
	_build_chain(run)
	var before: int = run.route_plan.waypoints.size()
	run.route_plan.lock(run.map)
	_check(not run.route_plan.pop(), "a locked chain cannot lose a stop")
	_check(not run.route_plan.clear(), "a locked chain cannot be cleared")
	_check(run.route_plan.waypoints.size() == before, "the chain is unchanged")


func _test_the_cursor_walks_the_chain() -> void:
	var run := SpringRun.begin(SEED, true)
	_build_chain(run)
	run.route_plan.lock(run.map)
	var total: int = run.route_plan.waypoints.size()
	_check(run.route_plan.cursor == 0, "a fresh lock starts at the first stop")
	for index in range(total):
		_check(run.route_plan.next_waypoint() == run.route_plan.waypoints[index], "stop %d is next" % index)
		run.route_plan.advance()
	_check(run.route_plan.next_waypoint() == &"", "the chain is exhausted at the end")
	run.route_plan.advance()
	_check(run.route_plan.cursor == total, "the cursor cannot run past the end", "cursor=%d" % run.route_plan.cursor)


func _test_the_plan_survives_a_round_trip() -> void:
	var run := SpringRun.begin(SEED, true)
	_build_chain(run)
	run.route_plan.lock(run.map)
	run.route_plan.advance()
	run.route_plan.advance()
	var restored := SpringRun.from_dict(run.to_dict())
	_check(restored != null, "a hard run with a locked chain restores")
	if restored == null:
		return
	_check(restored.route_plan.hard_mode and restored.route_plan.locked, "the lock survives the save")
	_check(restored.route_plan.waypoints == run.route_plan.waypoints, "the chain survives the save")
	_check(restored.route_plan.cursor == run.route_plan.cursor, "the march position survives the save")


func _test_a_locked_route_can_be_walked_to_the_boss() -> void:
	var run := SpringRun.begin(SEED, true)
	_build_chain(run)
	run.route_plan.lock(run.map)
	var steps: int = 0
	while not run.finished and steps < run.map.layer_count() + 2:
		var next: StringName = run.route_plan.next_waypoint()
		if next == &"":
			break
		if not run.enter_node(next):
			_check(false, "the planned stop was refused", String(next))
			return
		run.route_plan.advance()
		run.complete_here()
		steps += 1
	_check(run.finished, "walking the chain reaches the boss and ends the run")
	_check(run.finish_reason == "cleared", "and it ends as a clear", run.finish_reason)


## Builds a full chain for a hard run, always keeping the boss reachable.
## Picking the first legal neighbour can walk into a dead end, so the chain
## follows the reverse-reachable set the way a player reading the map would.
func _build_chain(run: SpringRun) -> Array:
	var plan := run.route_plan
	var can_reach := _can_reach(run.map, run.map.boss().id)
	var tail: StringName = &""
	var guard: int = 0
	while guard < GeneratorScript.LAYER_COUNT + 2:
		var candidates: Array = run.map.nodes_in(0) if tail == &"" else run.map.nodes_in(run.map.layer_of(tail) + 1)
		var picked: StringName = &""
		for place in candidates:
			if place.kind == SpringPlace.Kind.HIDDEN and not run.hidden_revealed:
				continue
			if not can_reach.has(place.id):
				continue
			if plan.append(run.map, place.id):
				picked = place.id
				break
		if picked == &"":
			break
		tail = picked
		guard += 1
	return plan.waypoints


func _can_reach(map: SpringRunMap, target: StringName) -> Dictionary:
	var seen: Dictionary = {}
	var stack: Array[StringName] = [target]
	while not stack.is_empty():
		var current: StringName = stack.pop_back()
		if seen.has(current):
			continue
		seen[current] = true
		for source_id in map.prev_of(current):
			stack.append(source_id)
	return seen


## A bare view stub: the guard under test must bail out before touching any of
## this, so it stays empty on purpose. If a future edit starts reading the view
## before the modal check, this class will raise and the test will notice.
class _StubView:
	extends RefCounted
	var collectible_open := false
	var event_open := false
	var shop_open := false
	var confirm_end := false
	var items_open := false
	var rest_open := false
	var status_message := ""
	const COLLECTIBLES_BTN := Rect2(1000.0, 0.0, 120.0, 40.0)
	## 覆盖层不再自己定义 END_BTN，而是读地图视图那一份；桩必须提供它，否则
	## 点击分发会在这一句上炸掉（`test_spring_route_plan` 就因此整份中断过）。
	const END_BTN := Rect2(1040.0, 648.0, 196.0, 44.0)
	func _to_view(point: Vector2) -> Vector2: return point
	func node_at(_point: Vector2) -> SpringPlace: return null


## `handle_gui_event` runs before every modal branch of the map screen's input
## handler, so planning used to eat the clicks of whatever was drawn on top of
## the board: END opened the end-of-run confirmation and then swallowed both of
## its buttons, and the bag button never opened the bag.
func _test_planning_does_not_swallow_modals() -> void:
	var run := SpringRun.begin(SEED, true)
	_check(run.route_plan.is_planning(), "the fixture is in the planning phase")
	var view := _StubView.new()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	view.confirm_end = true
	_check(not SpringRouteOverlay.handle_gui_event(view, run, click),
		"the end-of-run confirmation keeps its clicks while planning")
	view.confirm_end = false
	view.collectible_open = true
	_check(not SpringRouteOverlay.handle_gui_event(view, run, click),
		"the collectible bag keeps its clicks while planning")
	view.collectible_open = false
	view.shop_open = true
	_check(not SpringRouteOverlay.handle_gui_event(view, run, click),
		"the shop keeps its clicks while planning")
	view.shop_open = false
	_check(SpringRouteOverlay.handle_gui_event(view, run, click),
		"a plain planning click still belongs to the route")
	var bag_click := InputEventMouseButton.new()
	bag_click.button_index = MOUSE_BUTTON_LEFT
	bag_click.pressed = true
	bag_click.position = _StubView.COLLECTIBLES_BTN.get_center()
	_check(not SpringRouteOverlay.handle_gui_event(view, run, bag_click),
		"the bag button stays clickable while planning")
	var end_click := InputEventMouseButton.new()
	end_click.button_index = MOUSE_BUTTON_LEFT
	end_click.pressed = true
	end_click.position = _StubView.END_BTN.get_center()
	_check(SpringRouteOverlay.handle_gui_event(view, run, end_click), "the end button is consumed by the route")
	_check(view.confirm_end, "and it opens the end-of-run confirmation")
	view.confirm_end = false
	run.route_plan.locked = true
	view.confirm_end = true
	_check(not SpringRouteOverlay.handle_gui_event(view, run, click),
		"a locked route leaves every click to the map screen")


## The lock is enforced in the model, so it has to refuse more than "an id that
## is not the next stop": a chain that names a node the graph has no edge to, and
## a chain that names an unrevealed hidden node, must both be unwalkable. The
## check used to compare ids only and never asked `available_next()`.
func _test_the_lock_also_checks_the_graph() -> void:
	var hidden_run := SpringRun.begin(SEED, true)
	_check(hidden_run.hidden_node_id != &"", "the fixture map has a hidden node")
	_check(not hidden_run.hidden_revealed, "and it starts unrevealed")
	# White-box on purpose: the public builder refuses a hidden node as a first
	# stop, so the chain is written directly to exercise the model's own guard.
	hidden_run.route_plan.waypoints.assign([hidden_run.hidden_node_id])
	hidden_run.route_plan.locked = true
	_check(hidden_run.route_plan.next_waypoint() == hidden_run.hidden_node_id, "the forced chain points at the hidden node")
	_check(not hidden_run.can_enter(hidden_run.hidden_node_id), "an unrevealed hidden node is not walkable even when a chain names it")
	_check(not hidden_run.enter_node(hidden_run.hidden_node_id), "and the run refuses to move")
	_check(hidden_run.current_node == &"", "the run stays at the entrance")

	var far_run := SpringRun.begin(SEED, true)
	_build_chain(far_run)
	_check(far_run.route_plan.lock(far_run.map), "the second fixture locks a full chain")
	var far: StringName = &""
	for place in far_run.map.nodes_in(1):
		if place.kind != SpringPlace.Kind.HIDDEN:
			far = place.id
			break
	_check(far != &"", "the fixture has a layer-1 node")
	far_run.route_plan.waypoints[0] = far
	_check(not far_run.can_enter(far), "a stop the entrance has no edge to is not walkable")


## 锁轨行军只在"没人欠决定"时前进。背包和"丢哪一件"也是决定——漏掉时会在全屏
## 面板背后继续走：点开背包的工夫就被带进下一场战斗，或把正要玩家选的道具提示
## 压过去。
func _test_marching_waits_for_the_bag_and_the_pickup_prompt() -> void:
	var run := SpringRun.begin(SEED, true)
	var view := _StubView.new()
	_check(not SpringRouteOverlay._waiting_on_player(view, run), "a plain map does not block the march")
	view.items_open = true
	_check(SpringRouteOverlay._waiting_on_player(view, run), "the item bar blocks the march")
	view.items_open = false
	run.pending_item_pickup = &"item_field_ration"
	_check(SpringRouteOverlay._waiting_on_player(view, run), "a pending pickup blocks the march")
	run.pending_item_pickup = &""
	view.rest_open = true
	_check(SpringRouteOverlay._waiting_on_player(view, run), "the rest panel blocks the march")
