class_name SpringRoutePlan
extends RefCounted

## Hard-mode route lock for 春之境 (定轨模式, 分层图重设计 §1.8).
##
## On the 5x5 grid this was a pattern-lock stroke across cells. On the layered
## graph it is a chain of node ids: the player picks the whole root-to-boss path
## up front, locks it, and the run then marches it automatically. The choices
## *inside* a node - how to fight, which event option, what to buy - stay free;
## only the route is fixed.
##
## The chain is enforced by `SpringRun.can_enter()`, not by the screen. A locked
## plan refuses every node that is not the next stop, so no input path - clicking,
## a stale button, a future auto-march rewrite - can walk off the route.

## Seconds between automatic steps once the route is locked.
const AUTO_STEP_DELAY: float = 0.55

var hard_mode: bool = false
var locked: bool = false
## Node ids, in walking order. Empty until the player starts picking.
var waypoints: Array[StringName] = []
## How many stops have already been walked. Also the index of the next one.
var cursor: int = 0

## Runtime only, never serialised: the auto-march clock. A resumed run restarts
## it at zero, which is what you want - the player has just come back, not been
## mid-stride.
var auto_step_timer: float = 0.0


static func create(is_hard: bool = false) -> SpringRoutePlan:
	var plan := SpringRoutePlan.new()
	plan.hard_mode = is_hard
	return plan


func is_planning() -> bool:
	return hard_mode and not locked


func is_locked_active() -> bool:
	return hard_mode and locked


## The node the run is standing on, or the last stop it committed to.
func tail_node(fallback: StringName) -> StringName:
	if waypoints.is_empty():
		return fallback
	return waypoints[waypoints.size() - 1]


## The stop the run should walk to next, or empty when the chain is exhausted.
func next_waypoint() -> StringName:
	if cursor < 0 or cursor >= waypoints.size():
		return &""
	return waypoints[cursor]


## Moves the cursor past the stop just walked.
func advance() -> void:
	cursor = clampi(cursor + 1, 0, waypoints.size())


# --- building the chain ------------------------------------------------------

## Whether `node_id` may be appended next. The first stop must sit on the entry
## layer and every later one must be an actual edge away from the tail - the same
## rule the walk itself follows, so a legal chain is always walkable.
func can_append(map: SpringRunMap, node_id: StringName) -> bool:
	if map == null or map.node(node_id) == null:
		return false
	if waypoints.has(node_id):
		return false
	if waypoints.is_empty():
		return map.layer_of(node_id) == 0
	return map.next_of(tail_node(&"")).has(node_id)


func append(map: SpringRunMap, node_id: StringName) -> bool:
	if not can_append(map, node_id):
		return false
	waypoints.append(node_id)
	return true


## Drops the last stop. Refuses once the route is locked - that is the whole
## point of locking.
func pop() -> bool:
	if locked or waypoints.is_empty():
		return false
	waypoints.pop_back()
	return true


func clear() -> bool:
	if locked:
		return false
	waypoints.clear()
	cursor = 0
	return true


## A chain is lockable when it reaches the boss. Because every edge goes exactly
## one layer forward, "reaches the boss" also means "one stop per layer", so this
## single check covers the length too.
func can_lock(map: SpringRunMap) -> bool:
	return not locked and not waypoints.is_empty() and ends_at_boss(map)


func lock(map: SpringRunMap) -> bool:
	if not can_lock(map):
		return false
	locked = true
	cursor = 0
	auto_step_timer = 0.0
	return true


## A locked chain is only meaningful if it starts at the entry layer and ends on
## the boss. Checked against the live map, because node ids alone say nothing.
func ends_at_boss(map: SpringRunMap) -> bool:
	if waypoints.is_empty() or map == null:
		return false
	var last: SpringPlace = map.node(waypoints[waypoints.size() - 1])
	return last != null and last.kind == SpringPlace.Kind.BOSS


## How far along the chain the run is, for the HUD.
func progress_label() -> String:
	return "定轨 %d / %d" % [mini(cursor, waypoints.size()), waypoints.size()]


func to_dict() -> Dictionary:
	var ids: Array[String] = []
	for node_id in waypoints:
		ids.append(String(node_id))
	return {"hard_mode": hard_mode, "locked": locked, "waypoints": ids, "cursor": cursor}


static func from_dict(data: Dictionary) -> SpringRoutePlan:
	var plan := SpringRoutePlan.create(bool(data.get("hard_mode", false)))
	plan.locked = bool(data.get("locked", false))
	for node_id in data.get("waypoints", []):
		plan.waypoints.append(StringName(node_id))
	plan.cursor = clampi(int(data.get("cursor", 0)), 0, plan.waypoints.size())
	return plan
