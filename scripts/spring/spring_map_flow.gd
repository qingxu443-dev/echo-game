class_name SpringMapFlow
extends RefCounted

const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const CollectibleOverlayViewScript = preload("res://scripts/spring/spring_collectible_overlay_view.gd")

const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const RegionProgressionScript = preload("res://scripts/spring/spring_region_progression.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const RouteOverlayScript = preload("res://scripts/spring/spring_route_overlay.gd")
const CollectibleRulesScript = preload("res://scripts/spring/spring_run_collectible_rules.gd")
const ShopViewScript = preload("res://scripts/spring/spring_shop_view.gd")

static func should_start_fresh_run(requested_mode: String, restored_run, has_battle_result: bool = false) -> bool:
	if has_battle_result:
		return false
	if restored_run != null and not restored_run.pending_battle_settlement.is_empty():
		return false
	if requested_mode in ["hard", "normal"]:
		return restored_run == null or restored_run.finished
	return restored_run == null


## Scene travel can be replaced by the owning scene or a failure-path fixture.
var scene_change: Callable = Callable()

func change_scene(view, path: String, label: String = "") -> Error:
	if scene_change.is_valid():
		return scene_change.call(view.get_tree(), path, label)
	return SceneTravel.change(view.get_tree(), path, label)

func initialize(view) -> void:
	var req_mode: String = BridgeScript.consume_requested_mode()
	var recovered_tx := false
	if SpringSaveTransaction.is_pending(view.atelier_save_path):
		if not SpringSaveTransaction.recover(view.save_path, view.atelier_save_path):
			view.status_message = "未能恢复出征存档，请返回大厅后重试。"
			return
		req_mode = ""
		recovered_tx = true
		if view.save_path == SpringRun.SAVE_PATH:
			SessionSave.clear()
	var suspended := {} if recovered_tx else SessionSave.consume("map")
	if not suspended.is_empty() and PlaySession.restore_map(view, suspended): SessionSave.clear()
	if BridgeScript.restore_map:
		view.run = SpringRun.from_dict(BridgeScript.suspended_map)
		BridgeScript.restore_map = false
	if view.run == null:
		if not BridgeScript.has_result() and req_mode in ["hard", "normal"]:
			var pending_run := SpringRun.load_from_file(view.save_path)
			if pending_run != null and not pending_run.pending_battle_settlement.is_empty():
				view.run = pending_run
			elif should_start_fresh_run(req_mode, pending_run):
				view.start_new_run(PlaytestLog.seed_for_new_run(int(Time.get_unix_time_from_system()) % 100000), req_mode == "hard")
			else:
				view.run = pending_run
		else:
			var restored := SpringRun.load_from_file(view.save_path)
			if restored != null:
				view.run = restored
				if view.run.finished:
					view.status_message = "%s已完成。" % view.run.region_name()
				else:
					view.status_message = "已恢复本局：%s。" % view.run.progress_label()
			elif should_start_fresh_run(req_mode, null, BridgeScript.has_result()):
				var refusal: String = SpringRun.last_load_error
				view.start_new_run(PlaytestLog.seed_for_new_run(int(Time.get_unix_time_from_system()) % 100000), false)
				if view.run != null and not refusal.is_empty():
					view.status_message = refusal + "本局已重新开始。"
			else:
				view.status_message = "战前存档无法读取，保留待结算结果。"
	if view.run != null and not view.run.pending_battle_settlement.is_empty():
		_redirect_after_entry(view, "res://scenes/spring/spring_battle_settlement.tscn", "战斗结算")
		return
	if view._apply_returned_battle(): return
	if view.run == null:
		return
	# 交接时 `set_pending_transition()` 把上一局的上下文留在静态里，跨场景传过来。
	# 到这里它就是"刚抵达"的凭据：说一句再清掉，别让它一直挂着（此前没有任何
	# 调用方消费它，等于一段只在写入端存在的状态）。
	var arrived: Dictionary = RegionProgressionScript.consume_pending_transition()
	if not arrived.is_empty():
		var arrival: String = str((arrived.get("region_transition", {}) as Dictionary).get("next_region_name", ""))
		if not arrival.is_empty():
			view.status_message = "已抵达%s。" % arrival
	if SpringOutro.is_complete(view.run):
		_redirect_after_entry(view, SpringOutro.SCENE_PATH, "春之境 · 此程暂歇")
		return
	if not view.run.pending_event.is_empty():
		view.event_place = view.run.map.node(StringName(view.run.pending_event["place"]))
		view.event_result = view.run.pending_event["result"]
		view.event_open = view.event_place != null


func _redirect_after_entry(view, path: String, label: String) -> void:
	if scene_change.is_valid():
		if change_scene(view, path, label) != OK: view.status_message = "记录已保留，但返回界面未能载入，请返回后重试。"
	else:
		# The map can be entering through GameShell's opening animation. Wait for
		# that handoff rather than trying to start a second transition in _ready.
		_redirect_when_idle.call_deferred(weakref(view), path, label)


func _redirect_when_idle(view_ref: WeakRef, path: String, label: String) -> void:
	var view = view_ref.get_ref()
	while is_instance_valid(view) and view.is_inside_tree():
		var shell = view.get_node_or_null("/root/GameShell")
		if shell == null or shell.stage.is_empty():
			if change_scene(view, path, label) != OK:
				view.status_message = "记录已保留，但返回界面未能载入，请返回后重试。"
			return
		await view.get_tree().process_frame
		view = view_ref.get_ref()

func start_new_run(view, seed_value: int, hard_mode: bool = false) -> void:
	var wanted_hard: bool = hard_mode and RouteOverlayScript.is_available()
	view.run = SpringRunStorage.start(seed_value, wanted_hard, view.save_path, view.atelier_save_path)
	if view.run == null:
		view.status_message = "无法读取或写入出征存档，原存档已保留。"
		return
	PlaytestLog.new_run(view.run)
	view.selected_node = &""
	if wanted_hard:
		view.status_message = "【%s】先把整条路线点出来，锁定后自动行军。" % RouteOverlayScript.BADGE_TEXT
	else:
		view.status_message = "开局了。整张地图都看得见，先规划再迈步。"
	view.confirm_end = false

func save(view) -> bool:
	if view.run.save_to_file(view.save_path):
		PlaytestLog.checkpoint(view.run, "map_saved")
		if view.save_path == SpringRun.SAVE_PATH:
			SessionSave.clear()
			if view.run.pending_battle_settlement.is_empty(): JourneyArchive.record(view.run)
		return true
	view.status_message = "%s存档写入失败。" % view.run.region_name()
	return false

func launch(view, battle_id: StringName, place_id: StringName, kind: String) -> bool:
	if not BridgeScript.prepare(view.run, battle_id, place_id, kind):
		view.status_message = "遭遇编成缺失，当前地点与事件已保留。"
		return false
	if not view._save():
		BridgeScript.clear_pending()
		return false
	var error := change_scene(view, BridgeScript.BATTLE_SCENE_PATH, "踏入春之境战场")
	if error != OK:
		BridgeScript.clear_pending()
		view.status_message = "无法进入战斗场景。Error: %s" % error
		return false
	return true

func start_battle(view, place: SpringPlace, kind: String) -> void:
	launch(view, place.payload, place.id, kind)

func apply_returned_battle(view) -> bool:
	if view.run == null or not BridgeScript.has_result():
		return false
	var result: Dictionary = BridgeScript.last_result
	if view.run.completed.has(StringName(result.get("place", ""))):
		BridgeScript.consume_result()
		return false
	# 下一站是"本局所在区域的下一站"，不是写死的夏之境：夏→秋的交接要看秋之境的门。
	var scene_available: bool = RegionProgressionScript.next_scene_available(view.run.region_id)
	var outcome: Dictionary = BridgeScript.settle_result(
		view.run, result, RegionProgressionScript.get_unlocked_region_ids(), scene_available
	)
	view.status_message = str(outcome.get("message", view.status_message))
	if not view.run.pending_event.is_empty() and view.run.completed.has(StringName(view.run.pending_event["place"])):
		view.run.pending_event.clear()
	var transition: Dictionary = outcome.get("region_transition", {})
	if view.run.pending_hidden_reveal:
		view.run.pending_hidden_reveal = false
		view._reveal_hidden_place()
	var saved := SpringRunStorage.settle(view.run, view.save_path, view.atelier_save_path, int(outcome.get("atelier_shards", 0)))
	if saved or SpringSaveTransaction.is_pending(view.atelier_save_path):
		BridgeScript.consume_result()
	if not saved:
		view.status_message = "战后结算存档未完成，请返回大厅后重试。"
		view.run = null
		return false
	if view.save_path == SpringRun.SAVE_PATH:
		var source_region := StringName(str(outcome.get("source_region_id", "")))
		JourneyArchive.record(view.run, StringName(str(result.get("encounter", ""))), JourneyArchive.PATH, source_region)
	if bool(transition.get("can_enter", false)):
		RegionProgressionScript.set_pending_transition(view.run, transition)
		# 用交接记录里那一站自己的场景路径，而不是调用方猜的。
		var error := change_scene(view, str(transition.get("scene_path", "")))
		if error == OK:
			return true
		RegionProgressionScript.clear_pending_transition()
		transition["status"] = "load_failed"
		transition["can_enter"] = false
		outcome["region_transition"] = transition
		outcome["finished_run"] = true
		outcome["message"] = "下一层已解锁，但区域场景载入失败；本次探索已结束。"
		BridgeScript.last_transition_message = str(outcome["message"])
		view.status_message = str(outcome["message"])
	return false

## 盛夏易物的交易状态保存在 run.collectible_state；界面关闭或读档后
## 不会重新抽取奖励。奖励只在首次进入预览阶段时生成一次。
func begin_summer_exchange(view, surrendered: StringName) -> Dictionary:
	if view.run == null or String(view.run.region_id) != "summer":
		return {"ok": false, "message": "这处摊位不属于夏之境。"}
	if view.event_place == null or StringName(str(view.event_place.payload)) != &"summer_exchange":
		return {"ok": false, "message": "当前地点不是盛夏易物摊位。"}
	var state: Dictionary = view.run.collectible_state
	if bool(state.get("summer_exchange_used", false)):
		return {"ok": false, "message": "这局的盛夏易物已经结束。"}
	var owned: Array[StringName] = CollectibleCatalogScript.exchange_owned_candidates(view.run)
	if not owned.has(surrendered):
		return {"ok": false, "message": "这件藏品不能用于交易。"}
	var pending: Dictionary = state.get("summer_exchange_pending", {})
	if bool(state.get("summer_exchange_started", false)) or not pending.is_empty():
		return {"ok": false, "message": "这局的交易已经开始，不能更换交出的藏品。"}
	state["summer_exchange_started"] = true
	state["summer_exchange_pending"] = {"offered": String(surrendered)}
	# Reuse the map event restoration path so an interrupted preview reopens
	# on the same exchange node after loading the run.
	view.run.pending_event = {"place": String(view.event_place.id), "result": {}}
	if not view._save():
		state.erase("summer_exchange_started")
		state.erase("summer_exchange_pending")
		view.run.pending_event.clear()
		return {"ok": false, "message": "交易状态未能保存，请重试。"}
	return {"ok": true, "offered": surrendered, "message": "已选定交出的藏品。确认交换后才会抽取奖励。"}


func confirm_summer_exchange(view) -> Dictionary:
	if view.run == null or view.event_place == null or StringName(str(view.event_place.payload)) != &"summer_exchange":
		return {"ok": false, "message": "当前地点不是盛夏易物摊位。"}
	var state: Dictionary = view.run.collectible_state
	if bool(state.get("summer_exchange_used", false)):
		return {"ok": false, "message": "这局的盛夏易物已经结束。"}
	var pending: Dictionary = state.get("summer_exchange_pending", {})
	if pending.is_empty():
		return {"ok": false, "message": "请先选择一件要交出的藏品。"}
	var exchange_place_id: StringName = view.event_place.id
	var offered := StringName(str(pending.get("offered", "")))
	if not CollectibleCatalogScript.exchange_owned_candidates(view.run).has(offered):
		return {"ok": false, "message": "交出的藏品已不可用，交易未执行。"}
	var reward := StringName(str(pending.get("reward", "")))
	if reward == &"":
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d|summer_exchange|%s" % [view.run.seed_value, String(offered)])
		reward = CollectibleCatalogScript.roll_exchange_reward(view.run, offered, rng)
		if reward == &"":
			return {"ok": false, "message": "没有符合条件的藏品可供交换。"}
		# Save the one rolled result before touching inventory. Re-entering after
		# interruption resumes this exact settlement and can never reroll it.
		pending["reward"] = String(reward)
		state["summer_exchange_pending"] = pending
		if not view._save():
			return {"ok": false, "message": "奖励已生成，但存档未成功；请勿离开游戏，稍后重试确认。"}
	if not CollectibleCatalogScript.has_collectible(reward) or view.run.has_collectible(reward):
		return {"ok": false, "message": "奖励已不可用，交易未执行。"}
	# Keep a complete rollback image. If the final disk write fails, restore the
	# exact pre-settlement run (including stat bonuses, currencies and pending
	# reward) rather than trying to reverse individual collectible effects.
	var settlement_snapshot: Dictionary = view.run.to_dict()
	if not view.run.remove_collectible(offered):
		return {"ok": false, "message": "交出的藏品已不存在，交易未执行。"}
	if not view.run.grant_collectible(reward):
		view.run = SpringRun.from_dict(settlement_snapshot)
		view.event_place = view.run.map.node(exchange_place_id)
		return {"ok": false, "message": "奖励无法收纳，已撤销交易。"}
	var note: String = view.run.collectible_acquisition_note(reward)
	state = view.run.collectible_state
	state.erase("summer_exchange_pending")
	state["summer_exchange_used"] = true
	state["summer_exchange_result"] = {"offered": String(offered), "reward": String(reward)}
	view.run.complete_node(view.event_place.id)
	view.run.pending_event.clear()
	if not view._save():
		view.run = SpringRun.from_dict(settlement_snapshot)
		view.event_place = view.run.map.node(exchange_place_id)
		view.event_open = true
		return {"ok": false, "message": "交易存档失败，已恢复交易前状态；奖励保留，可重新确认。"}
	return {"ok": true, "offered": offered, "reward": reward, "message": "交出「%s」，获得「%s」。%s" % [CollectibleCatalogScript.name_of(offered), CollectibleCatalogScript.name_of(reward), note]}


func cancel_summer_exchange_preview(view) -> bool:
	if view.run == null or view.event_place == null:
		return false
	var place_id: StringName = view.event_place.id
	var snapshot: Dictionary = view.run.to_dict()
	var state: Dictionary = view.run.collectible_state
	state.erase("summer_exchange_pending")
	state["summer_exchange_started"] = true
	state["summer_exchange_used"] = true
	state["summer_exchange_result"] = {"refused": true}
	view.run.complete_node(place_id)
	view.run.pending_event.clear()
	if not view._save():
		view.run = SpringRun.from_dict(snapshot)
		view.event_place = view.run.map.node(place_id)
		view.event_open = true
		return false
	view.event_open = false
	view.event_result = {}
	return true


func choose_event_option(view, event_id: StringName, index: int) -> void:
	var mushroom_snapshot: Dictionary = view.run.to_dict() if event_id == &"mushroom_secret_realm" else {}
	var mushroom_place_id: StringName = view.event_place.id if event_id == &"mushroom_secret_realm" and view.event_place != null else &""
	var result: Dictionary = EventCatalogScript.resolve(view.run, event_id, index)
	if not bool(result.get("ok", false)):
		view.status_message = "；".join(result.get("log", []))
		return
	if event_id == &"mushroom_secret_realm":
		var state: Dictionary = EventCatalogScript.ensure_mushroom_exploration(view.run)
		var history: Array = state.get("log", [])
		for line in result.get("log", []):
			history.append(str(line))
		if index < 3:
			var visited: Array = state.get("visited", [])
			visited.append(index)
			state["visited"] = visited
			state["actions_left"] = maxi(0, int(state.get("actions_left", 3)) - 1)
			if int(state["actions_left"]) <= 0 or visited.size() >= 3:
				state["completed"] = true
				history.append("三处菌林地点均已调查，秘境的菌丝开始收拢。")
				view.event_result = {"ok": true, "log": history.duplicate()}
			else:
				view.event_result = {}
				view.status_message = "调查完成。还剩 %d 点探索行动，可以继续调查另一处地点。" % int(state["actions_left"])
		else:
			state["completed"] = true
			history.append("你选择提前撤离，放弃剩余探索行动。")
			view.event_result = {"ok": true, "log": history.duplicate()}
		state["log"] = history
		view.run.collectible_state["summer_mushroom_exploration"] = state
		view.run.pending_event = {"place": String(view.event_place.id), "result": view.event_result}
		view.run.event_log[String(event_id)] = {"visited": state.get("visited", []).duplicate(), "actions_left": int(state.get("actions_left", 0)), "log": history.duplicate()}
		if not view._save():
			view.run = SpringRun.from_dict(mushroom_snapshot)
			view.event_place = view.run.map.node(mushroom_place_id)
			view.event_open = true
			view.event_result = {}
			view.status_message = "蘑林调查存档失败，本次调查已回滚；探索行动与资源均已恢复。"
		return
	view.event_result = result
	view.run.pending_event = {"place": String(view.event_place.id), "result": result}
	view.run.event_log[String(event_id)] = {"option": index, "log": result.get("log", [])}
	if (bool(result.get("false_star_reward", false)) or bool(result.get("unwritten_route_reward", false))) and not view.run.reward_choices.is_empty():
		view.run.collectible_state["false_star_pending_place"] = String(view.event_place.id)
		view.run.pending_event.clear()
		view.event_open = false
		view.event_result = {}
		view.status_message = "；".join(result.get("log", []))
		view._save()
		return
	if bool(result.get("reveal_hidden", false)) or view.run.pending_hidden_reveal:
		view.run.pending_hidden_reveal = false
		view._reveal_hidden_place()
	view._save()

func close_event(view) -> void:
	var battle_id := StringName(str(view.event_result.get("battle", "")))
	if battle_id != &"" and view.event_place != null:
		var kind: String = BridgeScript.KIND_BATTLE
		if EncounterCatalogScript.is_elite_or_boss(battle_id):
			kind = BridgeScript.KIND_ELITE
		launch(view, battle_id, view.event_place.id, kind)
		return
	if view.event_place != null:
		view.run.complete_node(view.event_place.id)
	view.event_open = false
	view.event_result = {}
	view.run.pending_event.clear()
	view.status_message = "「%s」已了结。" % (view.run.title_of(view.event_place) if view.event_place != null else "事件")
	view._save()

func handle_reward_tap(view, point: Vector2) -> void:
	if CollectibleOverlayViewScript.SKIP_REWARD_BTN.has_point(point) and CollectibleRulesScript.can_skip_reward(view.run):
		var offered_skip: Array = view.run.reward_choices.duplicate()
		var skipped: Dictionary = CollectibleRulesScript.skip_reward_choice(view.run)
		if bool(skipped.get("ok", false)):
			PlaytestLog.reward_choice(view.run, offered_skip, "skip")
		view.status_message = str(skipped.get("message", ""))
		var skip_place: String = str(view.run.collectible_state.get("false_star_pending_place", ""))
		if not skip_place.is_empty():
			view.run.collectible_state.erase("false_star_pending_place")
			view.run.complete_node(StringName(skip_place))
		var pending_after_skip: Array[StringName] = CollectibleRulesScript.take_pending_choices(view.run)
		if not pending_after_skip.is_empty():
			view.run.reward_choices.assign(pending_after_skip)
			view.status_message += " 灰烬车票：再选择 +50 花钿或 +1 补给。"
		view._save()
		return
	for index in range(view.run.reward_choices.size()):
		if not CollectibleOverlayViewScript.reward_card_rect(index, view.run.reward_choices.size()).has_point(point):
			continue
		var offered: Array = view.run.reward_choices.duplicate()
		var collectible_id: StringName = view.run.reward_choices[index]
		# 藏品与「选择项」都由规则层统一结算，这里不再区分伪 ID。
		var resolved: Dictionary = CollectibleRulesScript.resolve_reward_choice(view.run, collectible_id)
		if bool(resolved.get("ok", false)):
			PlaytestLog.reward_choice(view.run, offered, String(collectible_id))
		view.status_message = str(resolved.get("message", ""))
		view.run.reward_choices.clear()
		if not bool(resolved.get("ok", false)):
			var stale_choice_place: String = str(view.run.collectible_state.get("false_star_pending_place", ""))
			if not stale_choice_place.is_empty():
				view.run.collectible_state.erase("false_star_pending_place")
				view.run.complete_node(StringName(stale_choice_place))
			view._save()
			return
		var false_star_place: String = str(view.run.collectible_state.get("false_star_pending_place", ""))
		if not false_star_place.is_empty():
			view.run.collectible_state.erase("false_star_pending_place")
			view.run.complete_node(StringName(false_star_place))
		var pending_choices: Array[StringName] = CollectibleRulesScript.take_pending_choices(view.run)
		if not pending_choices.is_empty():
			view.run.reward_choices.assign(pending_choices)
			view.status_message += " 灰烬车票：再选择 +50 花钿或 +1 补给。"
		if view.run.pending_hidden_reveal:
			view.run.pending_hidden_reveal = false
			view._reveal_hidden_place()
		view._save()
		return

func handle_revive_tap(view, point: Vector2) -> void:
	if view.REVIVE_YES.has_point(point):
		if not view.run.revive_prompt or not BridgeScript.can_continue(view.run):
			return
		var outcome: Dictionary = BridgeScript.continue_run(view.run)
		view.status_message = str(outcome.get("message", ""))
		if bool(outcome.get("ok", false)):
			view.run.revive_prompt = false
			view._save()
		return
	if view.REVIVE_NO.has_point(point):
		view.run.revive_prompt = false
		view.run.finish_run("defeat")
		view._save()


func handle_shop_tap(view, point: Vector2) -> void:
	var run = view.run
	var hit := ShopViewScript.hit(point, run.shop, run, view.shop_tab, view.shop_sell_page)
	var index := int(hit.get("index", -1))
	var result: Dictionary
	match str(hit.action):
		ShopViewScript.ACTION_CLOSE:
			view._close_shop()
			return
		ShopViewScript.ACTION_TAB:
			view.shop_tab = index
			view.shop_message = ""
			return
		ShopViewScript.ACTION_PAGE_PREV:
			view.shop_sell_page = maxi(0, view.shop_sell_page - 1)
			return
		ShopViewScript.ACTION_PAGE_NEXT:
			view.shop_sell_page += 1
			return
		ShopViewScript.ACTION_BUY:
			result = run.shop.buy(index, run)
		ShopViewScript.ACTION_SELL:
			result = run.shop.sell(run, index)
		ShopViewScript.ACTION_REFRESH:
			result = run.shop.refresh(run)
		ShopViewScript.ACTION_SERVICE:
			if index == 0:
				result = run.shop.use_service(SpringShop.SERVICE_REST, run)
			else:
				result = run.shop.use_service(SpringShop.SERVICE_REFORGE, run, index - 1, hit.pair)
		_:
			return
	view.shop_message = str(result.get("message", ""))
	if result.get("ok", false) and run.pending_hidden_reveal:
		run.pending_hidden_reveal = false
		view._reveal_hidden_place()
	view._save()


func open_shop(view) -> void:
	view.run.enter_shop()
	view.shop_open = true
	view.shop_tab = 0
	view.shop_sell_page = 0
	view.shop_message = ""
