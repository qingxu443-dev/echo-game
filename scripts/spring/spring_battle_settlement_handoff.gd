extends RefCounted

const SpringRunScript = preload("res://scripts/spring/spring_run.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const SETTLEMENT_SCENE_PATH := "res://scenes/spring/spring_battle_settlement.tscn"


## CONTRACT: _test_restored_battle_parent
## CONTRACT: _test_handoff_retries
## CONTRACT: _test_handoff_failures_preserve_state
static func open(view, result: Dictionary, save_path: String = SpringRunScript.SAVE_PATH, scene_change: Callable = Callable()) -> void:
	var run := SpringRunScript.from_dict(BridgeScript.suspended_map) if not BridgeScript.suspended_map.is_empty() else SpringRunScript.load_from_file(save_path)
	if run == null:
		view.status_message = "战斗结果无法读取原始出征存档；结果仍保留在当前战斗中。"
		view.queue_redraw()
		return
	if run.pending_battle_settlement.is_empty():
		var settlement_id := "%s-%d-%d" % [str(result.get("place", "battle")), int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
		run.pending_battle_settlement = {"id": settlement_id, "phase": "pending", "result": result.duplicate(true)}
	if not run.save_to_file(save_path):
		view.status_message = "战斗结果暂未写入存档，请重试；不会提前发放奖励。"
		view.queue_redraw()
		return
	BridgeScript.suspended_map = run.to_dict()
	var error: Error = scene_change.call(view.get_tree(), SETTLEMENT_SCENE_PATH) if scene_change.is_valid() else SceneTravel.change(view.get_tree(), SETTLEMENT_SCENE_PATH)
	if error != OK:
		view.status_message = "结算界面载入失败，战果已保存，请重试。Error: %s" % error
		view.queue_redraw()
		return
	SessionSave.clear()
	BridgeScript.clear_pending()
	BridgeScript.restore_map = false
	BridgeScript.suspended_map = {}


static func run_lead(view):
	var party_ids: Array = BridgeScript.pending.get("character_ids", [SpringRunScript.HERO_CHARACTER_ID])
	if party_ids.is_empty():
		return view.controller.get_active_character()
	return view.controller.actors.get(str(party_ids[0]))


## 把这一仗的结果打包，然后按模式交回地图或交给结算界面（§16.1）。
##
## 血量逐成员记录，并且**同时记未缩放上限**：残片的 +5% 上限是一次性加成，
## 只存缩放后的数字，下一场会再乘一遍，玩家每打一仗白涨一截血。
static func battle_result(view) -> Dictionary:
	PartyLoadout.capture(view.controller)
	var hero = view.controller.get_active_character()
	var payload: Dictionary = BridgeScript.pending
	var tally := BattleLootService.chest_counts(view.controller)
	var party_vitals: Dictionary = {}
	for actor_id in view.controller.actors:
		var actor = view.controller.actors[actor_id]
		if actor.team == "player":
			party_vitals[str(actor_id)] = {
				"health": actor.health,
				"max_health": actor.max_health,
				"base_max_health": PartyLoadout.unscaled_max_health(actor),
			}
	return {
		"result": view.controller.battle_result,
		"kills": BridgeScript.kills_from(view.controller),
		"kind": str(payload.get("kind", BridgeScript.KIND_BATTLE)),
		"encounter": str(payload.get("encounter", "")),
		"place": str(payload.get("place", "")),
		"hero_health": hero.health if hero != null else 1,
		"hero_max_health": hero.max_health if hero != null else 1,
		"party_vitals": party_vitals,
		"carry": BridgeScript.pack_carry(view.run_state),
		# 没有这个键的是旧存档：-1 让结算端知道"这一场本来就没有钱包"，
		# 不要把它当成 0 花钿去覆盖玩家身上的金币。
		"mirror_tax_coins": int(view.controller.ledger.collectible_flags.get("mirror_tax_coins", payload.get("run_coins", -1))),
		"ashen_ticket_enemy_health_bonus_applied": float(view.controller.ledger.collectible_flags.get("ashen_ticket_enemy_health_bonus_applied", payload.get("ashen_ticket_enemy_health_bonus", 0.0))),
		"chests_saved": tally.x if view.controller.battle_result == "victory" else 0,
		"chests_total": tally.y,
		"guarded_chest": view.controller.ledger.guarded_chest,
		"loot": view.pending_rewards.duplicate(true),
		"collectible_summary": BattleContribution.top_summary_lines(view.controller.ledger, 3),
		# Four settlement readers roll their rewards from this seed.
		"seed": LootCatalog.current_seed(),
	}


static func return_to_map(view) -> void:
	var result := battle_result(view)
	if view.spring_mode:
		open(view, result)
		return
	BridgeScript.last_result = result
	BridgeScript.clear_pending()
	var error := SceneTravel.change(view.get_tree(), BridgeScript.MAP_SCENE_PATH)
	if error != OK:
		push_error("无法返回春之境。Error: %s" % error)
