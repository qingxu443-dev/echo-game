class_name SpringRoutePlan
extends RefCounted

## Hard-mode route lock for 春之境 (定轨模式).
##
## On the 5x5 grid this was a pattern-lock stroke across cells. On the layered
## graph it is a chain of node ids: the player picks the whole root-to-boss path
## up front and the run marches it automatically (§1.8).
##
## **Currently dormant.** The redesign lands the map first and the chain picker
## in a later stage, so nothing sets `hard_mode` today and the map screen refuses
## the mode with a message rather than half-supporting it. The data shape below
## is what the picker will fill, kept here so saves already carry the field and
## the switch-over does not need a second format change.

var hard_mode: bool = false
var locked: bool = false
## Node ids, in walking order. Empty until the player commits a chain.
var waypoints: Array[StringName] = []
var cursor: int = 0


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


## A locked chain is only meaningful if it starts at the entry layer and ends on
## the boss. Checked against the live map, because node ids alone say nothing.
func ends_at_boss(map: SpringRunMap) -> bool:
	if waypoints.is_empty() or map == null:
		return false
	var last: SpringPlace = map.node(waypoints[waypoints.size() - 1])
	return last != null and last.kind == SpringPlace.Kind.BOSS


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
	plan.cursor = maxi(0, int(data.get("cursor", 0)))
	return plan
