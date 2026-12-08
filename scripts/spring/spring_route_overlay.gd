class_name SpringRouteOverlay
extends RefCounted

## Hard-mode overlay for 春之境 (定轨模式, 分层图重设计 §1.8).
##
## Two phases, one file:
##   - **planning**: the player clicks nodes to build a chain from the entry layer
##     to the boss, then locks it. Every click is validated by
##     `SpringRoutePlan.can_append`, so an illegal chain cannot be built in the
##     first place rather than being rejected at lock time.
##   - **marching**: once locked, the run steps along the chain on a timer. The
##     march pauses whenever a node still owes the player something - an open
##     event, a shop, a reward hand - and resumes when it is settled.
##
## The route is enforced by `SpringRun.can_enter()`, not here. This file only
## draws the chain and feeds it clicks; a locked run refuses every other node no
## matter who asks.

const P = preload("res://scripts/ui/theme_palette.gd")
const CollectibleExplorationScript = preload("res://scripts/spring/spring_collectible_exploration.gd")

const UNDO_BTN := Rect2(600.0, 648.0, 150.0, 44.0)
const LOCK_BTN := Rect2(762.0, 648.0, 190.0, 44.0)
const BADGE_TEXT: String = "困难·定轨"
const CHAIN_COLOR := Color("#e0b96a")


## Hard mode is available now that the chain picker exists.
static func is_available() -> bool:
	return true


# --- planning input ----------------------------------------------------------

static func handle_gui_event(view, run, event: InputEvent) -> bool:
	if run == null or run.route_plan == null or not run.route_plan.is_planning():
		return false
	# Planning owns the board, not the screens drawn over it. This runs before
	# every modal branch in `spring_map_view._gui_input`, so without the guard the
	# END button could open the end-of-run confirmation and then swallow every
	# click on it - the dialog was reachable and unanswerable - and the collectible
	# bag could not be opened at all, because its button sits under the same net.
	if view.collectible_open or view.event_open or view.shop_open or view.confirm_end or view.get("items_open") == true or view.get("rest_open") == true:
		return false
	if run.finished or not run.reward_choices.is_empty() or run.revive_prompt or run.pending_item_pickup != &"":
		return false
	if not (event is InputEventMouseButton):
		return false
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return false
	var point: Vector2 = view._to_view(mouse.position)
	# The bag button is drawn while planning too, so it has to stay clickable;
	# the rest of the bottom bar belongs to the planner.
	var items_btn: Variant = view.get("ITEMS_BTN")
	if view.COLLECTIBLES_BTN.has_point(point) or (items_btn is Rect2 and (items_btn as Rect2).has_point(point)):
		return false
	if UNDO_BTN.has_point(point):
		if run.route_plan.pop():
			view.status_message = "已撤回上一站 · %s" % run.route_plan.progress_label()
		return true
	if LOCK_BTN.has_point(point):
		_lock(view, run)
		return true
	if view.END_BTN.has_point(point):
		view.confirm_end = true
		return true
	var node: SpringPlace = view.node_at(point)
	if node == null:
		return true
	if run.route_plan.append(run.map, node.id):
		view.status_message = "已加入 %s · %s" % [run.title_of(node), run.route_plan.progress_label()]
	else:
		view.status_message = "这一站接不上：只能沿边往下走，且不能重复。"
	return true


static func _lock(view, run) -> void:
	if not run.route_plan.can_lock(run.map):
		view.status_message = "路线必须从入口一路接到「王」，现在还没接上。"
		return
	if not run.route_plan.lock(run.map):
		return
	view.status_message = "定轨锁定 · 全程 %d 站，开始自动行军。" % run.route_plan.waypoints.size()
	view._save()


# --- automatic marching ------------------------------------------------------

static func tick_auto_march(view, run, delta: float) -> void:
	if run == null or run.route_plan == null:
		return
	var plan: SpringRoutePlan = run.route_plan
	if not plan.is_locked_active() or run.finished:
		return
	if _waiting_on_player(view, run):
		return
	if not _ready_to_step(run):
		return
	plan.auto_step_timer += delta
	if plan.auto_step_timer < SpringRoutePlan.AUTO_STEP_DELAY:
		return
	plan.auto_step_timer = 0.0
	var next: StringName = plan.next_waypoint()
	if next == &"":
		return
	var target: SpringPlace = run.map.node(next)
	var scout_info: String = CollectibleExplorationScript.scout_pin_preview(run, target)
	if not run.enter_node(next):
		return
	CollectibleExplorationScript.commit_scout_pin(run, target)
	var reverse_info: String = CollectibleExplorationScript.reverse_compass_info(run, target)
	var unwritten_info: String = CollectibleExplorationScript.unwritten_route_info(run, target)
	plan.advance()
	view.route_preview_message = ""
	view.status_message = "定轨前进 · %s" % run.title_of(run.node_here())
	for info in [scout_info, reverse_info, unwritten_info]:
		if not info.is_empty():
			view.status_message += " · " + info
	view._save()
	# Entering opens whatever the node holds (battle scene, event, shop, rest).
	view._enter_here()


## True while an overlay or a pending decision owns the screen. Marching through
## an open event would resolve it without the player.
static func _waiting_on_player(view, run) -> bool:
	# 背包（`items_open`）和"丢哪一件"（`pending_item_pickup`）同样是欠玩家的决定：
	# 漏掉它们时，锁轨行军会在全屏面板背后继续走——点开背包的工夫就被带进下一场
	# 战斗，或者把一个正要玩家选的道具提示压过去。
	if view.event_open or view.shop_open or view.collectible_open or view.confirm_end or view.rest_open or view.items_open:
		return true
	if run.revive_prompt or not run.reward_choices.is_empty() or run.pending_item_pickup != &"":
		return true
	return not run.pending_event.is_empty()


## The march only moves on from a node that has been dealt with. Shops complete
## when the player leaves them, so a shop stop does not stall the route.
static func _ready_to_step(run) -> bool:
	if run.current_node == &"":
		return true
	return run.completed.has(run.current_node)


# --- drawing -----------------------------------------------------------------

## The chain, drawn above the edges and below the node tiles. Walked stops are
## bright, the rest of the locked chain is dimmer, and the tail gets a ring so
## the player can see where the next click would attach.
static func draw_route(view, run, _elapsed: float) -> void:
	if run == null or run.route_plan == null:
		return
	var plan: SpringRoutePlan = run.route_plan
	if not plan.hard_mode or plan.waypoints.is_empty():
		return
	for index in range(plan.waypoints.size() - 1):
		var from_node: SpringPlace = run.map.node(plan.waypoints[index])
		var to_node: SpringPlace = run.map.node(plan.waypoints[index + 1])
		if from_node == null or to_node == null:
			continue
		var walked: bool = plan.locked and index < plan.cursor - 1
		var color: Color = CHAIN_COLOR * Color(1, 1, 1, 0.85 if walked else 0.45)
		view.draw_line(view.node_center(from_node), view.node_center(to_node), color, 4.0 if walked else 2.6)
	var tail: SpringPlace = run.map.node(plan.tail_node(&""))
	if tail != null and not plan.locked:
		view.draw_arc(view.node_center(tail), 38.0, 0.0, TAU, 30, CHAIN_COLOR * Color(1, 1, 1, 0.55), 2.0)


static func draw_mode_badge(view, run) -> void:
	if run == null or run.route_plan == null or not run.route_plan.hard_mode:
		return
	var font := ThemeDB.fallback_font
	var plan: SpringRoutePlan = run.route_plan
	var text: String = BADGE_TEXT + " · " + (plan.progress_label() if plan.locked else "选路中")
	view.draw_string(font, Vector2(36.0, 96.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CHAIN_COLOR)


## Draws the planning controls and reports that it did, so the map screen does
## not paint its own buttons underneath. After the lock the screen takes over
## again - the player still needs 进入 and 结束探索.
static func draw_bottom_controls(view, run) -> bool:
	if run == null or run.route_plan == null or not run.route_plan.is_planning():
		return false
	view._draw_button(UNDO_BTN, "撤回一站", not run.route_plan.waypoints.is_empty())
	view._draw_button(LOCK_BTN, "锁定路线", run.route_plan.can_lock(run.map))
	view._draw_button(view.END_BTN, "结束探索", true)
	return true
