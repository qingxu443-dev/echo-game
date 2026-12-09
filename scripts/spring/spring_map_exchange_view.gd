extends RefCounted

## Input handling for the Summer exchange overlay. Kept separate from the main
## map view so the shared map controller stays below the repository line budget.
const EventViewScript = preload("res://scripts/spring/spring_event_view.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")


static func handle_event_tap(view, point: Vector2, flow) -> void:
	var exchange_hit: Dictionary = EventViewScript.hit_exchange(point, view.run, view.run.collectible_state)
	match str(exchange_hit["action"]):
		"exchange_prev":
			view.run.collectible_state["summer_exchange_page"] = maxi(0, int(view.run.collectible_state.get("summer_exchange_page", 0)) - 1)
		"exchange_next":
			var owned_count: int = CollectibleCatalogScript.exchange_owned_candidates(view.run).size()
			var max_page: int = maxi(0, ceili(float(owned_count) / 6.0) - 1)
			view.run.collectible_state["summer_exchange_page"] = mini(max_page, int(view.run.collectible_state.get("summer_exchange_page", 0)) + 1)
		EventViewScript.ACTION_EXCHANGE_SELECT:
			var owned: Array[StringName] = CollectibleCatalogScript.exchange_owned_candidates(view.run)
			var index: int = int(exchange_hit["index"])
			if index >= 0 and index < owned.size():
				var begun: Dictionary = flow.begin_summer_exchange(view, owned[index])
				view.status_message = str(begun.get("message", ""))
		EventViewScript.ACTION_EXCHANGE_CONFIRM:
			var confirmed: Dictionary = flow.confirm_summer_exchange(view)
			view.status_message = str(confirmed.get("message", ""))
			if bool(confirmed.get("ok", false)):
				# Flow has already committed the node and saved the settled run.
				view.event_open = false
				view.event_place = null
		EventViewScript.ACTION_EXCHANGE_CANCEL:
			if flow.cancel_summer_exchange_preview(view):
				view.event_open = false
				view.event_place = null
			else:
				view.status_message = "暂不交换的记录未能保存，请重试。"
		_:
			pass
