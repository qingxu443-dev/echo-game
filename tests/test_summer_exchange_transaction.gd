extends "res://tests/framework/test_case.gd"

## Transaction tests for the one-shot Summer exchange. These exercise the actual
## map flow with a tiny view double whose save result can be controlled.

const FlowScript = preload("res://scripts/spring/spring_map_flow.gd")
const CatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const RunScript = preload("res://scripts/spring/spring_run.gd")

class ExchangeViewFixture extends RefCounted:
	var run
	var event_place
	var event_open: bool = true
	var event_result: Dictionary = {}
	var save_results: Array[bool] = []
	var save_calls: int = 0

	func _save() -> bool:
		save_calls += 1
		if save_results.is_empty():
			return true
		return save_results.pop_front()


func _run() -> void:
	_test_pending_exchange_round_trips()
	_test_final_save_failure_restores_offer_and_reward()
	_test_refusal_save_failure_rolls_back()
	_test_success_is_idempotent()


func _fixture(seed_value: int) -> ExchangeViewFixture:
	var view := ExchangeViewFixture.new()
	view.run = RunScript.begin(seed_value, false, &"summer")
	if view.run == null:
		return view
	for place in view.run.map.all_nodes():
		if StringName(str(place.payload)) == &"summer_exchange":
			view.event_place = place
			break
	return view


func _owned_candidate() -> StringName:
	for raw_id in CatalogScript.candidates_for("event"):
		var id := StringName(raw_id)
		if not CatalogScript.is_consumable(id) and not CatalogScript.is_stat(id):
			return id
	return &""


func _test_pending_exchange_round_trips() -> void:
	var view := _fixture(701)
	var offered := _owned_candidate()
	_check(view.run != null and view.event_place != null, "summer run contains its guaranteed exchange node")
	_check(offered != &"" and view.run.grant_collectible(offered), "fixture acquires a tradable passive")
	if view.event_place == null or offered == &"":
		return
	var flow := FlowScript.new()
	var begun: Dictionary = flow.begin_summer_exchange(view, offered)
	_check(bool(begun.get("ok", false)), "selecting an offer persists the pending exchange")
	var restored = RunScript.from_dict(view.run.to_dict())
	_check(restored != null, "a pending exchange can be restored from its save image")
	_check(restored != null and str(restored.collectible_state.get("summer_exchange_pending", {}).get("offered", "")) == String(offered),
		"the offered collectible survives save/load")
	_check(restored != null and str(restored.pending_event.get("place", "")) == String(view.event_place.id),
		"the same exchange node is reopened after save/load")


func _test_final_save_failure_restores_offer_and_reward() -> void:
	var view := _fixture(702)
	var offered := _owned_candidate()
	_check(view.run != null and view.event_place != null and offered != &"", "rollback fixture is ready")
	if view.event_place == null or offered == &"":
		return
	view.run.grant_collectible(offered)
	var flow := FlowScript.new()
	_check(bool(flow.begin_summer_exchange(view, offered).get("ok", false)), "the offer is first persisted")
	# First save stores the one rolled reward; second save (settlement) fails.
	view.save_results = [true, false]
	var failed: Dictionary = flow.confirm_summer_exchange(view)
	_check(not bool(failed.get("ok", false)), "a failed final write does not report success")
	var pending: Dictionary = view.run.collectible_state.get("summer_exchange_pending", {})
	var reward := StringName(str(pending.get("reward", "")))
	_check(reward != &"" and CatalogScript.has_collectible(reward), "the already rolled reward remains pending")
	_check(view.run.has_collectible(offered), "the surrendered collectible is restored after rollback")
	_check(not view.run.has_collectible(reward), "the reward is not granted before the final save")
	_check(not view.run.completed.has(view.event_place.id), "the exchange node is not completed after rollback")
	var restored = RunScript.from_dict(view.run.to_dict())
	_check(restored != null and str(restored.collectible_state.get("summer_exchange_pending", {}).get("reward", "")) == String(reward),
		"the exact pending reward survives another save/load")
	view.save_results = [true, true]
	var retried: Dictionary = flow.confirm_summer_exchange(view)
	_check(bool(retried.get("ok", false)), "the same transaction can be retried")
	_check(view.run.has_collectible(reward) and not view.run.has_collectible(offered), "retry settles the exact offer and reward")
	_check(not view.run.collectible_state.has("summer_exchange_pending"), "successful settlement clears pending state")


func _test_refusal_save_failure_rolls_back() -> void:
	var view := _fixture(703)
	_check(view.run != null and view.event_place != null, "refusal fixture is ready")
	if view.event_place == null:
		return
	var offered := _owned_candidate()
	_check(offered != &"" and view.run.grant_collectible(offered), "refusal fixture owns a tradable passive")
	var flow := FlowScript.new()
	_check(bool(flow.begin_summer_exchange(view, offered).get("ok", false)), "refusal fixture opens a pending preview")
	view.save_results = [false]
	var refused := flow.cancel_summer_exchange_preview(view)
	_check(not refused, "a refusal whose save fails is not committed")
	_check(not bool(view.run.collectible_state.get("summer_exchange_used", false)), "failed refusal does not consume the exchange")
	_check(not view.run.completed.has(view.event_place.id), "failed refusal leaves the node incomplete")
	_check(not view.run.collectible_state.get("summer_exchange_pending", {}).is_empty(), "failed refusal restores the pending offer")
	_check(view.event_open, "failed refusal keeps the overlay open")


func _test_success_is_idempotent() -> void:
	var view := _fixture(704)
	var offered := _owned_candidate()
	_check(view.run != null and view.event_place != null and offered != &"", "idempotency fixture is ready")
	if view.event_place == null or offered == &"":
		return
	view.run.grant_collectible(offered)
	var flow := FlowScript.new()
	_check(bool(flow.begin_summer_exchange(view, offered).get("ok", false)), "idempotency offer is persisted")
	var first: Dictionary = flow.confirm_summer_exchange(view)
	_check(bool(first.get("ok", false)), "first confirmation succeeds")
	var inventory_size: int = view.run.collectibles.size()
	var second: Dictionary = flow.confirm_summer_exchange(view)
	_check(not bool(second.get("ok", false)), "a second confirmation is rejected")
	_check(view.run.collectibles.size() == inventory_size, "a second confirmation cannot grant another reward")
