extends RefCounted

## Routes direct touch gestures for the custom-drawn horizontal skill dock.
## The battle view owns gesture state and scrolling geometry; this helper keeps
## the event handling out of the scene orchestrator.

static func handle(view, event: InputEvent) -> bool:
	# With the inventory open the dock is painted over, so a drag that started on
	# it must not keep scrolling skills behind the panel.
	if view.inventory_open or view.controller == null or view.controller.phase != BattleController.BattlePhase.PLAYER:
		if view.skill_touch_start.x >= 0.0:
			view.skill_touch_start = Vector2(-1.0, -1.0)
			view.skill_touch_last = Vector2(-1.0, -1.0)
			view.skill_touch_dragging = false
		return false
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and view._is_skill_dock_point(touch.position):
			view.skill_touch_start = touch.position
			view.skill_touch_last = touch.position
			view.skill_touch_dragging = false
			return true
		if not touch.pressed and view.skill_touch_start.x >= 0.0:
			if not view.skill_touch_dragging:
				view._handle_tap(view.skill_touch_start)
			view.skill_touch_start = Vector2(-1.0, -1.0)
			view.skill_touch_last = Vector2(-1.0, -1.0)
			view.skill_touch_dragging = false
			return true
	if event is InputEventScreenDrag and view.skill_touch_start.x >= 0.0:
		var drag := event as InputEventScreenDrag
		if not view.skill_touch_dragging and view.skill_touch_start.distance_to(drag.position) >= 12.0:
			view.skill_touch_dragging = true
		if view.skill_touch_dragging:
			var delta_x: float = float(view.skill_touch_last.x) - float(drag.position.x)
			view.skill_scroll_offset = clampf(view.skill_scroll_offset + delta_x, 0.0, view._skill_scroll_max())
			view.skill_touch_last = drag.position
			view.queue_redraw()
		return true
	return false
