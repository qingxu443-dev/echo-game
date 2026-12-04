extends RefCounted

const RouteOverlayScript = preload("res://scripts/spring/spring_route_overlay.gd")
const CollectibleOverlayViewScript = preload("res://scripts/spring/spring_collectible_overlay_view.gd")


static func handle_gui_input(view, event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			view._touch_active = true
			view._touch_mouse_suppressed = true
			view._touch_start_position = event.position
			var touch_mouse := InputEventMouseButton.new()
			touch_mouse.button_index = MOUSE_BUTTON_LEFT
			touch_mouse.pressed = true
			touch_mouse.position = event.position
			if RouteOverlayScript.handle_gui_event(view, view.run, touch_mouse):
				view.queue_redraw()
				view.accept_event()
				return
			if not view.collectible_open:
				view._handle_pointer_press(event.position)
		else:
			if view._touch_active and view.collectible_open:
				var drag_y: float = event.position.y - view._touch_start_position.y
				if absf(drag_y) >= 44.0:
					_scroll_collectible_page(view, 1 if drag_y < 0.0 else -1)
				else:
					view._handle_pointer_press(event.position)
			view._touch_active = false
			view._touch_mouse_suppressed = false
		view.accept_event()
		return
	if event is InputEventMouseButton and view._touch_mouse_suppressed:
		view.accept_event()
		return
	if RouteOverlayScript.handle_gui_event(view, view.run, event):
		view.queue_redraw()
		view.accept_event()
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			view._handle_pointer_press(mouse.position)


static func _scroll_collectible_page(view, direction: int) -> void:
	if not view.collectible_open or direction == 0:
		return
	var last_page: int = CollectibleOverlayViewScript.owned_page_count(view) - 1
	var next_page: int = clampi(view.collectible_page + signi(direction), 0, last_page)
	if next_page == view.collectible_page:
		return
	view.collectible_page = next_page
	view.queue_redraw()
