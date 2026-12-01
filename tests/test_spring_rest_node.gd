extends "res://tests/framework/test_case.gd"

## 休整节点（分层图重设计 §1.3）。
##
## 设计把它定成「只够做一件事」，现在是三选一：恢复全队 50% 最大生命、获得
## 3 份补给，或取一滴本区域的四时花露（2026-11-29 加，因为花露是进终章的门槛，
## 必须在本区域有稳定来源）。这条规则
## 很容易在重构里退化成"自动判定"——只要没人受伤就发补给、有人受伤就回血，
## 看起来合理，但玩家从来没有选择权。这一套钉住三件事：进入节点先开面板而不
## 是立刻结算、两个选项各自生效且互斥、结算后节点才算完成。

const MapViewScript = preload("res://scripts/spring/spring_map_view.gd")
const OverlayScript = preload("res://scripts/spring/spring_route_overlay.gd")
const HudScript = preload("res://scripts/spring/spring_map_hud.gd")

const SEED: int = 20261129

## 只借地图视图的绘制与输入，不跑它的 `_ready`——`flow.initialize` 会去读真实
## 存档并可能直接开新局。
class RestProbe extends "res://scripts/spring/spring_map_view.gd":
	func _ready() -> void:
		set_process(false)


func _run() -> void:
	await _test_entering_a_rest_node_opens_the_panel()
	await _test_heal_takes_half_of_each_members_missing_health()
	await _test_supplies_are_the_other_half_of_the_choice()
	await _test_the_choice_is_not_skippable_by_the_route_overlay()
	await _test_closing_the_panel_leaves_the_node_unfinished()
	await _test_rest_is_a_stable_source_of_the_region_dew()


func _test_entering_a_rest_node_opens_the_panel() -> void:
	var view := _rest_view()
	_check(not view.rest_open, "the panel is closed on arrival")
	view._enter_here()
	_check(view.rest_open, "entering a rest node opens the choice instead of resolving it")
	_check(not view.run.completed.has(view.run.current_node), "the node stays unfinished until a choice is made")
	view.queue_free()
	await process_frame


func _test_heal_takes_half_of_each_members_missing_health() -> void:
	var view := _rest_view()
	view.run.party_vitals = {
		"sevrin": {"health": 1000, "max_health": 3200},
		"dest_lee": {"health": 0, "max_health": 2200},
	}
	var lead_before: int = view.run.hero_health
	view._enter_here()
	HudScript.handle_rest_tap(view, HudScript.REST_HEAL_BTN.get_center())
	_check(not view.rest_open, "choosing closes the panel")
	_check(view.run.hero_health > lead_before, "the lead is healed")
	_check(int(view.run.party_vitals["sevrin"]["health"]) > 1000, "the wounded reserve is healed too")
	_check(int(view.run.party_vitals["dest_lee"]["health"]) == 0, "a retired member is not revived by resting")
	_check(view.run.supplies == 0, "the heal branch grants no supplies")
	_check(view.run.completed.has(view.run.current_node), "the node is finished once a choice is made")
	view.queue_free()
	await process_frame


func _test_supplies_are_the_other_half_of_the_choice() -> void:
	var view := _rest_view()
	view.run.party_vitals = {"sevrin": {"health": 1000, "max_health": 3200}}
	var lead_before: int = view.run.hero_health
	view._enter_here()
	HudScript.handle_rest_tap(view, HudScript.REST_SUPPLY_BTN.get_center())
	_check(not view.rest_open, "choosing closes the panel")
	_check(view.run.supplies == 3, "the supply branch grants exactly three supplies", "got %d" % view.run.supplies)
	_check(view.run.hero_health == lead_before, "the supply branch heals nobody")
	_check(int(view.run.party_vitals["sevrin"]["health"]) == 1000, "the supply branch leaves reserves alone")
	_check(view.run.completed.has(view.run.current_node), "the node is finished once a choice is made")
	view.queue_free()
	await process_frame


func _test_the_choice_is_not_skippable_by_the_route_overlay() -> void:
	## Hard mode marches automatically; an open choice must stop it, otherwise the
	## panel is painted over and the route walks on without an answer.
	var view := _rest_view()
	view.run = SpringRun.begin(SEED, true)
	view.run.route_plan.append(view.run.map, view.run.map.nodes_in(0)[0].id)
	view.rest_open = true
	_check(OverlayScript._waiting_on_player(view, view.run), "an open rest choice pauses the auto-march")
	view.rest_open = false
	_check(not OverlayScript._waiting_on_player(view, view.run), "closing it lets the march continue")
	view.queue_free()
	await process_frame


func _test_closing_the_panel_leaves_the_node_unfinished() -> void:
	## Esc dismisses the panel without choosing. The node must stay open so the
	## player can come back to it - an Esc that silently ate the rest would be
	## worse than no Esc at all.
	var view := _rest_view()
	view._enter_here()
	view.rest_open = false
	_check(not view.run.completed.has(view.run.current_node), "dismissing the panel does not finish the node")
	_check(view.run.supplies == 0, "dismissing grants nothing")
	view.queue_free()
	await process_frame


## A view parked on a rest node, with a throwaway save path so `_save()` cannot
## touch the player's real run.
func _rest_view() -> RestProbe:
	var view := RestProbe.new()
	view.run = SpringRun.begin(SEED)
	view.save_path = "user://spring_rest_test_%d.json" % OS.get_process_id()
	view.atelier_save_path = "user://spring_rest_stash_%d.json" % OS.get_process_id()
	root.add_child(view)
	var rest: SpringPlace = view.run.map.places_of(SpringPlace.Kind.REST)[0]
	view.run.current_node = rest.id
	view.run.visited = [rest.id]
	view.run.hero_health = maxi(1, view.run.effective_max_health() / 2)
	return view


## 花露是进终章的门槛，所以休息处必须是它在本区域内稳定的来源——否则玩家走到
## 冬季才发现少一滴，就永远进不去终章了。
func _test_rest_is_a_stable_source_of_the_region_dew() -> void:
	var view := _rest_view()
	view.run.party_vitals = {"sevrin": {"health": 1000, "max_health": 3200}}
	var lead_before: int = view.run.hero_health
	var supplies_before: int = view.run.supplies
	view._enter_here()
	var dew_kind: String = RealmContent.dew_kind_of(view.run.region_id)
	_check(not dew_kind.is_empty(), "春之境 yields a dew kind")
	HudScript.handle_rest_tap(view, HudScript.REST_DEW_BTN.get_center())
	_check(not view.rest_open, "choosing the dew closes the panel")
	_check(int(view.run.dew[dew_kind]) == 1, "the rest gives exactly one drop", "got %d" % int(view.run.dew[dew_kind]))
	_check(view.run.hero_health == lead_before, "the dew branch heals nobody")
	_check(view.run.supplies == supplies_before, "the dew branch grants no supplies")
	_check(view.run.completed.has(view.run.current_node), "the node is finished once a choice is made")
	view.queue_free()

	# 容量满了就不该让玩家白跑一趟：面板上的按钮是禁用的，点了也不结算。
	var full := _rest_view()
	full.run.dew["spring"] = full.run.effective_dew_cap()
	full._enter_here()
	HudScript.handle_rest_tap(full, HudScript.REST_DEW_BTN.get_center())
	_check(full.rest_open, "a full cap leaves the panel open rather than spending the rest")
	_check(not full.run.completed.has(full.run.current_node), "and the node is not marked done")
	full.queue_free()

	# 单味封顶：手里已经有这一味时，总量可能才 1/4，按钮也不能亮。
	var held := _rest_view()
	held.run.dew["spring"] = 1
	held._enter_here()
	_check(not HudScript.rest_dew_available(held.run), "a kind you already hold greys the dew button out",
		"total=%d cap=%d" % [held.run.dew_total(), held.run.effective_dew_cap()])
	_check(held.run.dew_total() < held.run.effective_dew_cap(), "the pool is not actually full in this case")
	HudScript.handle_rest_tap(held, HudScript.REST_DEW_BTN.get_center())
	_check(held.rest_open and not held.run.completed.has(held.run.current_node),
		"a second drop of the same kind never spends the rest")
	_check(held.status_message.contains("已经持有"), "the message names the real reason, not a full pool", held.status_message)
	_check(not held.status_message.contains("已满"), "and it does not claim the pool is full", held.status_message)
	held.queue_free()
	await process_frame
