extends "res://tests/framework/test_case.gd"

## The map <-> battle handshake and what a fight is worth (设计汇总 2026-11-26
## §11.2, §11.3, §14, §15.4, §16.1).
##
## Driven without a scene: the map writes `pending`, the battle would read it, and
## these tests write `last_result` directly and let `settle` apply it. What is
## pinned: health carries both ways, a fight keeps the map position and the
## remaining stamina, a win pays for surviving chests, a loss finishes the node
## but leaves the run alive once, an elite win offers three distinct candidates,
## and a boss win closes 春之境.

const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const RegionProgressionScript = preload("res://scripts/spring/spring_region_progression.gd")
const MapFlowScript = preload("res://scripts/spring/spring_map_flow.gd")
const SettlementViewScript = preload("res://scripts/spring/spring_battle_settlement_view.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const OverlayViewScript = preload("res://scripts/spring/spring_collectible_overlay_view.gd")


func _run() -> void:
	_test_prepare_refuses_unknown()
	_test_normal_battle_drops_collectibles()
	_test_no_kills_means_no_kill_drop()
	_test_items_are_a_capped_bag()
	_test_acquisition_note_matches_the_effect()
	_test_stat_collectibles_are_unique_and_raise_dew_capacity()
	_test_trading_a_stat_collectible_lowers_the_ceiling()
	_test_trading_a_page_cap_collectible_clamps_pages()
	_test_the_boss_reward_is_picked_on_the_settlement_screen()
	_test_ashen_ticket_choices_settle_and_save()
	_test_the_ticket_choice_queued_behind_the_boss_reward_is_not_lost()
	_test_the_bag_can_be_paged()
	_test_map_bag_only_lists_owned_collectibles()
	_test_payload_maps_vitals_and_stat_collectibles()
	_test_victory_settles()
	_test_settlement_is_idempotent()
	_test_defeat_finishes_the_node()
	_test_continue_is_one_shot()
	_test_elite_drops_without_a_choice()
	_test_boss_closes_the_region()
	_test_boss_defeat_keeps_the_node_open()
	_test_finished_spring_does_not_restart_implicitly()
	_test_region_unlock_persistence()
	_test_save_keeps_the_fight_results()
	_test_baseline_matches_the_hero_sheet()
	_test_reward_hand_follows_the_fight_seed()
	_test_the_spring_hero_fights_as_herself()
	_test_legendary_is_boss_only_and_rare()
	_test_multi_hero_stats_reach_the_reserve()


func _fresh_run(seed_value: int = 5) -> SpringRun:
	BridgeScript.clear_pending()
	BridgeScript.last_result = {}
	var run := SpringRun.begin(seed_value)
	run.add_coins(100)
	run.add_supplies(10)
	run.hero_health = run.effective_max_health()
	return run


func _result(overrides: Dictionary) -> Dictionary:
	var result := {
		"result": "victory",
		"kind": BridgeScript.KIND_BATTLE,
		"place": "battle_1",
		# 樱的档案是 1800 血（§2 把她定为这个模式的主角）。
		"hero_health": 1200,
		"hero_max_health": 2100,
		"carry": {"mods": [], "equipped_weapon": {}, "equipped_armor": {}, "backpack": []},
		"chests_saved": 0,
		"loot": [],
		"seed": 5,
	}
	for key in overrides:
		result[key] = overrides[key]
	return result


## 掉落按**每个倒下的敌人**判定（普通 15% / 精英 50% / 首领必掉），所以一场仗
## 打得越多、期望拿得越多。这里给足击杀数，让判定落在确定的一侧。
func _test_normal_battle_drops_collectibles() -> void:
	var kills: Array = []
	for index in range(60):
		kills.append({"id": "mob_%d" % index, "tier": 0})
	var run := _fresh_run()
	BridgeScript.last_result = _result({"kind": BridgeScript.KIND_BATTLE, "place": "battle_1", "kills": kills})
	var outcome: Dictionary = BridgeScript.settle(run)
	_check(run.collectibles.size() >= 1, "enough ordinary kills produce at least one drop")
	_check(str(outcome.get("message", "")).contains("藏品"), "the drop is reported to the player")
	# 击杀掉落只出普通，但战斗结束那一次用的是"普通+稀有"的通用池，所以这里
	# 只能断言"不会冒出史诗以上"。
	for collectible_id in run.collectibles:
		var rarity: String = CollectibleCatalogScript.rarity_of(collectible_id)
		_check(rarity == CollectibleCatalogScript.RARITY_COMMON or rarity == CollectibleCatalogScript.RARITY_RARE,
			"an ordinary fight never drops epic or better: %s" % String(collectible_id))


func _test_no_kills_means_no_kill_drop() -> void:
	var run := _fresh_run()
	BridgeScript.last_result = _result({"kind": BridgeScript.KIND_BATTLE, "place": "battle_1"})
	BridgeScript.settle(run)
	# 只剩战斗结束那一次 8% 判定，所以最多一件。
	_check(run.collectibles.size() <= 1, "a fight with no kills cannot produce a kill drop")


## 道具栏：一次性道具独立于藏品，最多三件、不堆叠，满了要先丢一件。
func _test_items_are_a_capped_bag() -> void:
	var run := _fresh_run()
	var supplies_before: int = run.supplies
	_check(run.add_item(&"item_field_ration"), "an item can be carried")
	_check(not run.add_item(&"item_field_ration"), "the same item cannot be carried twice - the bag does not stack")
	_check(run.supplies == supplies_before, "carrying an item does not trigger its effect")
	var used: Dictionary = run.use_item(&"item_field_ration")
	_check(bool(used.get("ok", false)), "the player can use a carried item")
	_check(run.supplies == supplies_before + 2, "using the ration grants its supplies")
	_check(run.items.is_empty(), "a used item leaves the bag")

	run.hero_health = 1000
	_check(run.add_item(&"item_medicinal_pouch"), "a pouch can be carried")
	var healed: Dictionary = run.use_item(&"item_medicinal_pouch")
	_check(bool(healed.get("ok", false)) and run.hero_health == 1300, "the pouch heals when used")
	run.hero_health = run.effective_max_health()
	_check(run.add_item(&"item_medicinal_pouch"), "carry a second pouch for the refused-use check")
	var refused: Dictionary = run.use_item(&"item_medicinal_pouch")
	_check(not bool(refused.get("ok", false)), "a full-health use is refused")
	_check(run.items.has(&"item_medicinal_pouch"), "a refused use does not consume the item")

	# 三件上限：第四件进不来，除非先丢一件。
	var bag := _fresh_run()
	_check(bag.add_item(&"item_field_ration") and bag.add_item(&"item_spring_draught")
		and bag.add_item(&"item_medicinal_pouch"), "three items fill the bag")
	_check(not bag.can_carry_item(), "a full bag reports itself full")
	_check(not bag.add_item(&"item_silk_bandage"), "a fourth item is refused while the bag is full")
	_check(bag.replace_item(&"item_field_ration", &"item_silk_bandage"), "dropping one makes room for another")
	_check(bag.items.has(&"item_silk_bandage") and not bag.items.has(&"item_field_ration"), "the swap is exact")
	_check(bag.items.size() == 3, "the bag stays at three after a swap")
	_check(not bag.replace_item(&"item_traveler_tea", &"item_field_ration"), "swapping an item you do not carry is refused")


func _test_acquisition_note_matches_the_effect() -> void:
	var run := _fresh_run()
	run.dew_cap = 0
	_check(run.collectible_acquisition_note(&"col_spring_vial") == "已收纳；四时花露容量不足，未获得额外花露。",
		"a passive whose effect cannot apply reports the precise limitation without implying the collectible was lost")
	run.dew_cap = 10
	_check(run.collectible_acquisition_note(&"col_spring_vial").begins_with("获得 1 滴春露"),
		"a passive that applies reports its own effect")
	_check(run.dew_total() == 1, "the note and the applied effect come from the same call")
	_check(run.collectible_acquisition_note(&"col_petal_purse").begins_with("获得 60 花钿"),
		"a passive collectible resolves on acquisition, not on use")
	# 原八件遗物是 stat 类藏品：加成是派生出来的，从不"施加"，所以提示必须描述
	# 加成本身，而不是走 `_` 分支报"未能生效"。
	var bonus_before: int = run.stat_bonus("max_health")
	_check(run.grant_collectible(&"relic_spring_charm"), "a stat collectible can be granted")
	_check(run.stat_bonus("max_health") == bonus_before + 300, "granting it raises the derived bonus")
	_check(run.collectible_acquisition_note(&"relic_spring_charm") == "本局最大生命 +300。",
		"a stat collectible reports its permanent bonus instead of a failure")
	_check(run.stat_bonus("max_health") == bonus_before + 300, "reporting the note does not apply the stat twice")


## The collector's "trade one of your own" takes a passive back. When that passive
## is a `stat` collectible granting max health, the ceiling has to drop with it -
## `carry_max_health` is a floor in `unscaled_maximum()`, so before the explicit
## correction the trade kept the bonus it was supposed to take away.
func _test_trading_a_stat_collectible_lowers_the_ceiling() -> void:
	var run := _fresh_run()
	var before_relic: int = run.effective_max_health()
	_check(run.grant_collectible(&"relic_spring_charm"), "the fixture can take the +300 relic")
	_check(run.effective_max_health() > before_relic, "the relic raises the ceiling")
	# Record the battle-layer core the way `prepare()` does; this is what becomes
	# `carry_max_health` and what used to ratchet the ceiling upwards forever.
	run.apply_battle_payload({
		"hero_max_health": run.effective_max_health(),
		"hero_unscaled_max_health": SpringVitality.unscaled_maximum(run),
	})
	run.hero_health = run.effective_max_health()
	var traded: StringName = run.consume_collectible()
	_check(traded == &"relic_spring_charm", "the trade takes the relic that was just picked up")
	_check(run.stat_bonus("max_health") == 0, "the derived bonus is gone")
	_check(run.effective_max_health() == before_relic, "the ceiling drops back to what it was before the relic")
	_check(run.hero_health == before_relic, "current health is clamped to the new ceiling")


## Dew has no spending path, so losing capacity used to leave a run holding more
## dew than its cap - which the save validator rejects, i.e. a run that can never
## be saved again. The excess is discarded with the trade instead.
func _test_trading_a_page_cap_collectible_clamps_pages() -> void:
	var run := _fresh_run()
	_check(run.grant_collectible(&"relic_homeward_bell"), "the fixture takes the +2 page-cap relic")
	_check(run.effective_page_cap() == SpringRun.PAGE_BASE_CAP + 2, "the bell raises the page cap")
	run.add_memory_pages(99)
	_check(run.memory_pages == SpringRun.PAGE_BASE_CAP + 2, "pages stop at the raised cap")
	var traded: StringName = run.consume_collectible()
	_check(traded == &"relic_homeward_bell", "the trade takes the page-cap relic")
	_check(run.effective_page_cap() == SpringRun.PAGE_BASE_CAP, "the cap falls back to the base")
	_check(run.memory_pages == SpringRun.PAGE_BASE_CAP, "held pages are clamped to the new cap")
	_check(SpringSaveValidation.invalid_field(run.to_dict()).is_empty(), "the run can still be saved")


func _test_stat_collectibles_are_unique_and_raise_dew_capacity() -> void:
	var run := _fresh_run()
	_check(run.grant_collectible(&"relic_homeward_bell"), "a permanent-stat collectible can be acquired")
	_check(not run.grant_collectible(&"relic_homeward_bell"), "it cannot be duplicated")
	_check(not run.grant_collectible(&"relic_unknown"), "unknown ids are rejected")
	_check(run.effective_page_cap() == SpringRun.PAGE_BASE_CAP + 2, "the homeward bell raises the page cap by two")
	_check(run.effective_dew_cap() == run.dew_cap, "and no longer touches the dew capacity")
	var health_run := _fresh_run()
	_check(health_run.grant_collectible(&"relic_spring_charm"), "the spring charm can be acquired")
	_check(health_run.effective_max_health() == SpringRun.HERO_BASE_MAX_HEALTH + 300, "the spring charm raises map-side maximum health")
	# 把基础容量清零，这样这里量的是"藏品加成 + 容量上限"这条边界本身，
	# 而不是基础容量的大小。
	# 单一味道封顶 1：第二滴同味露进不来，换一味可以。
	_check(run.add_dew("spring", 1), "the first drop of a kind fits")
	_check(not run.add_dew("spring", 1), "a second drop of the same kind is refused")
	_check(run.add_dew("winter", 1), "a different kind still fits")


func _test_prepare_refuses_unknown() -> void:
	var run := _fresh_run()
	_check(not BridgeScript.prepare(run, &"B999", &"battle_1"), "an unknown encounter cannot be prepared")
	_check(not BridgeScript.has_pending(), "a refused preparation writes nothing")
	_check(BridgeScript.prepare(run, &"B001", &"battle_1", BridgeScript.KIND_BATTLE), "a known encounter prepares")
	_check(BridgeScript.has_pending(), "preparing fills the handshake")
	_check(str(BridgeScript.pending["encounter"]) == "B001", "the handshake names the fight")
	_check(str(BridgeScript.pending["place"]) == "battle_1", "the handshake remembers the place")
	BridgeScript.clear_pending()


func _test_payload_maps_vitals_and_stat_collectibles() -> void:
	var run := _fresh_run()
	run.grant_collectible(&"relic_spring_charm")
	run.grant_collectible(&"relic_old_hairpin")
	run.hero_health = 2000
	BridgeScript.prepare(run, &"B001", &"battle_1")

	var state := RunStateScript.new()
	BridgeScript.apply_payload(state, BridgeScript.pending)
	_check(state.hero_health == 2000, "the hero's current health crosses into the battle")
	_check(state.effective_max_health() == SpringRun.HERO_BASE_MAX_HEALTH + 300, "the stat collectible raises the battle ceiling")
	_check(state.effective_attack() == SpringRun.HERO_BASE_ATTACK + 80, "the stat collectible raises the battle attack")
	BridgeScript.clear_pending()

	# Damage taken in battle comes back to the run.
	var carried := _fresh_run()
	carried.hero_health = 3300
	BridgeScript.last_result = _result({"hero_health": 1200, "place": "battle_2"})
	BridgeScript.settle(carried)
	_check(carried.hero_health == 1200, "health after the fight is the run's health")


func _test_victory_settles() -> void:
	var run := _fresh_run()
	var coins_before: int = run.coins
	var node_before: StringName = run.current_node
	BridgeScript.last_result = _result({"chests_saved": 3})

	var outcome: Dictionary = BridgeScript.settle(run)
	_check(not BridgeScript.has_result(), "settling consumes the result")
	_check(run.completed.has(&"battle_1"), "a win finishes the node")
	_check(run.battles_won == 1, "the win is counted")
	_check(run.coins == coins_before + 3 * BridgeScript.CHEST_COINS, "three surviving chests pay 30 coins")
	_check(run.current_node == node_before, "a fight leaves the party on the same node (§11.2)")
	_check(run.collectibles.size() <= 1, "a fight with no kills pays at most the battle-end roll")
	_check(run.hero_health == 1200, "the win carries the hero's health back")


func _test_settlement_is_idempotent() -> void:
	var run_path := "user://spring_idempotent_run_%d.json" % OS.get_process_id()
	var stash_path := "user://spring_idempotent_stash_%d.json" % OS.get_process_id()
	var run := _fresh_run()
	var wallet := {"shards": 100, "loadout": []}
	_check(run.save_to_file(run_path), "write the pre-settlement run image")
	_check(AtelierStash.save_state(wallet, stash_path), "write the pre-settlement wallet")
	var settlement_id := "battle-once-001"
	_check(SpringRunStorage.settle(run, run_path, stash_path, 35, settlement_id), "the first settlement commits")
	_check(int(AtelierStash.read_state(stash_path).get("shards", 0)) == 135, "the first settlement awards shards")
	_check(SpringRunStorage.settle(run, run_path, stash_path, 35, settlement_id), "the same settlement can be safely retried")
	_check(int(AtelierStash.read_state(stash_path).get("shards", 0)) == 135, "retrying does not duplicate shards")
	var restored := SpringRun.load_from_file(run_path)
	_check(restored != null and restored.settled_battle_ids.has(settlement_id), "the idempotency key survives restart")
	if restored != null:
		_check(SpringRunStorage.settle(restored, run_path, stash_path, 35, settlement_id), "a restarted settlement can be retried")
	_check(int(AtelierStash.read_state(stash_path).get("shards", 0)) == 135, "restart recovery also awards only once")
	DirAccess.remove_absolute(run_path)
	DirAccess.remove_absolute(stash_path)


func _test_defeat_finishes_the_node() -> void:
	var run := _fresh_run()
	BridgeScript.last_result = _result({"result": "defeat", "hero_health": 1, "chests_saved": 0})
	var outcome: Dictionary = BridgeScript.settle(run)
	_check(run.completed.has(&"battle_1"), "a lost node is marked done, not retryable (§11.3)")
	_check(run.battles_won == 0, "a loss does not count as a win")
	_check(run.coins == 100, "a loss pays nothing")
	_check(not bool(outcome.get("finished_run", false)), "the first loss leaves the run alive")
	_check(not run.finished, "the run is not over yet")
	var restored := SpringRun.from_dict(run.to_dict())
	_check(restored.revive_prompt and not restored.revive_used, "a restored defeat still requires the continuation decision")
	_check(str(outcome["message"]).contains("补给"), "the outcome points at the continuation")


func _test_continue_is_one_shot() -> void:
	var run := _fresh_run()
	run.hero_health = 1
	var supplies_before: int = run.supplies
	var outcome: Dictionary = BridgeScript.continue_run(run)
	_check(bool(outcome["ok"]), "the first continuation works")
	_check(run.supplies == supplies_before - BridgeScript.CONTINUE_SUPPLY_COST, "it costs three supplies")
	_check(run.hero_health == int(round(float(run.effective_max_health()) * BridgeScript.CONTINUE_HEALTH_FRACTION)),
		"it restores exactly 30% of max health")
	_check(run.revive_used, "the area's continuation is spent")

	run.hero_health = 1
	var second: Dictionary = BridgeScript.continue_run(run)
	_check(not bool(second["ok"]), "a second continuation in the same area is refused")
	_check(run.hero_health == 1, "a refused continuation heals nothing")

	# Too poor: refused and nothing is deducted.
	var poor := _fresh_run()
	poor.supplies = 1
	poor.hero_health = 1
	var denied: Dictionary = BridgeScript.continue_run(poor)
	_check(not bool(denied["ok"]), "an empty larder cannot continue")
	_check(poor.supplies == 1, "a refused continuation charges nothing")
	_check(not poor.revive_used, "a refused continuation does not spend the area's one use")


## 精英不再给三选一面板（用户 2026-11-29 定）：它只是"中概率直接掉"。
## 三选一移到了首领。
func _test_elite_drops_without_a_choice() -> void:
	var kills: Array = []
	for index in range(30):
		kills.append({"id": "elite_mob_%d" % index, "tier": 1})
	var run := _fresh_run()
	BridgeScript.last_result = _result({"kind": BridgeScript.KIND_ELITE, "place": "elite", "kills": kills})
	var outcome: Dictionary = BridgeScript.settle(run)
	_check(outcome["reward_choices"].is_empty(), "an elite win shows no choice panel")
	_check(run.reward_choices.is_empty(), "and nothing is left waiting to be picked")
	_check(run.collectibles.size() >= 1, "elite kills still drop collectibles directly")

	# 藏品集齐之后，首领也凑不出手牌，这时折算成花钿而不是弹一个空面板。
	var loaded := _fresh_run()
	for collectible_id in CollectibleCatalogScript.all_ids():
		loaded.grant_collectible(StringName(collectible_id))
	var coins_before: int = loaded.coins
	BridgeScript.settle_result(loaded, _result({"kind": BridgeScript.KIND_BOSS, "place": "boss"}))
	_check(loaded.reward_choices.is_empty(), "a completed collection shows no boss hand")
	_check(loaded.coins >= coins_before + 60, "a boss with nothing left to give converts to coins")


func _test_boss_closes_the_region() -> void:
	var run := _fresh_run()
	run.complete_node(&"battle_1")
	var boss_node: SpringPlace = run.map.boss()
	BridgeScript.last_result = _result({"kind": BridgeScript.KIND_BOSS, "place": String(boss_node.id)})
	var outcome: Dictionary = BridgeScript.settle(run)
	var transition: Dictionary = outcome.get("region_transition", {})
	_check(run.completed.has(boss_node.id), "the boss node is finished")
	_check(run.finished, "beating the boss ends 春之境 (§3)")
	_check(run.finish_reason == "cleared", "a boss victory is a clear, not a defeat")
	_check(run.available_next().is_empty(), "the finished run offers no further steps")
	_check(bool(outcome["finished_run"]), "the outcome reports the current exploration as finished")
	_check(String(transition.get("from_region", "")) == "spring", "the transition starts from 春之境")
	_check(String(transition.get("next_region", "")) == "summer", "the next floor is 夏之境")
	_check(String(transition.get("status", "")) == "locked", "夏之境 remains locked in this build")
	_check(not bool(transition.get("can_enter", true)), "the locked next floor cannot be entered")
	_check(str(outcome["message"]).contains("夏之境") and str(outcome["message"]).contains("尚未解锁"),
		"the player-facing result explains why the next floor cannot open")
	# 遗物并入藏品之后，Boss 的「必得一件永久强化」也是一件藏品，所以总数不再固定。
	_check(run.collectibles.size() >= 1, "the boss pays at least one collectible")
	_check(run.stat_bonus("max_health") + run.stat_bonus("attack") + run.stat_bonus("defense") + run.stat_bonus("page_cap") > 0,
		"the boss guarantees one permanent stat collectible while the pool remains")

	# An unlocked next region is not a completed adventure: the current floor
	# closes, while the map receives an explicit scene-transition request.
	var available_run := _fresh_run()
	var available_boss: SpringPlace = available_run.map.boss()
	var available_result := _result({"kind": BridgeScript.KIND_BOSS, "place": String(available_boss.id)})
	var available_outcome: Dictionary = BridgeScript.settle_result(available_run, available_result, [&"spring", &"summer"], true)
	var available_transition: Dictionary = available_outcome.get("region_transition", {})
	# 夏之境已经有内容档案（#200 的占位档案），所以「解锁 + 场景就绪」现在真的会把
	# 这一局带过去：本局不结束、区域换成夏之境、交接保持 available。
	_check(bool(available_transition.get("can_enter", false)), "an unlocked region with content hands the run over")
	_check(str(available_transition.get("status", "")) == "available", "the transition reports an enterable region")
	_check(not available_run.finished, "the run keeps going instead of finishing 春之境")
	_check(not bool(available_outcome.get("finished_run", true)), "the adventure is not over after a handoff")
	_check(String(available_run.region_id) == "summer", "the same run is now standing in 夏之境")
	_check(str(available_transition.get("scene_path", "")).ends_with("summer_map.tscn"), "the transition carries the next region scene path")
	# 按钮文案跟着本局所在的区域：交接之后"返回春之境"是错的（此刻人已经在夏之境）。
	_check(SettlementViewScript.return_button_label(available_outcome, available_run) == "返回夏之境",
		"the button names the region the run stands in now")
	var finale_outcome := {"region_transition": {"status": "finale", "from_region": "winter"}}
	_check(SettlementViewScript.return_button_label(finale_outcome) == "观看终章",
		"the finale has its own button label instead of a seasonal outro")

	# The boss pool may include the epic, the elite pool may not.
	var boss_candidates: Array[String] = CollectibleCatalogScript.candidates_for("boss")
	var has_epic: bool = false
	for candidate_id in boss_candidates:
		if CollectibleCatalogScript.rarity_of(StringName(candidate_id)) == CollectibleCatalogScript.RARITY_EPIC:
			has_epic = true
	_check(has_epic, "the boss pool reaches epic (§15.4)")



func _test_boss_defeat_keeps_the_node_open() -> void:
	# 首领败北与其它节点的败北同构：本局不结束，首领节点也不算完成——续行之后
	# 玩家要能回到地图上再挑战它一次。
	var run := _fresh_run()
	var boss_node: SpringPlace = run.map.boss()
	var defeat := _result({"result": "defeat", "kind": BridgeScript.KIND_BOSS, "place": String(boss_node.id), "hero_health": 1})
	BridgeScript.last_result = defeat
	var outcome: Dictionary = BridgeScript.settle(run)
	_check(not run.finished, "首领败北不结束本局")
	_check(run.finish_reason != "cleared", "首领败北不会被记成通关")
	_check(run.revive_prompt, "首领败北给出本区域的续行提示")
	_check(BridgeScript.can_continue(run), "首领败北后续行是允许的")
	_check(not run.completed.has(boss_node.id), "首领败北不把节点标记为完成")
	_check(not SpringOutro.is_complete(run), "首领败北不会送进通关收尾")
	_check(bool(outcome.get("needs_revive", false)), "结算结果要求玩家做续行决定")
	_check(not bool(outcome.get("finished_run", false)), "结算结果不报告本局结束")

	# 续行：扣补给、回到 30% 血、用掉本区域唯一一次，之后仍能对首领开战。
	var supplies_before: int = run.supplies
	var continued: Dictionary = BridgeScript.continue_run(run)
	_check(bool(continued["ok"]), "首领败北后真的能续行")
	_check(run.supplies == supplies_before - BridgeScript.CONTINUE_SUPPLY_COST, "续行扣掉补给")
	_check(run.hero_health == int(round(float(run.effective_max_health()) * BridgeScript.CONTINUE_HEALTH_FRACTION)),
		"续行把血量回复到 30%")
	_check(run.revive_used, "续行用掉本区域的唯一一次")
	_check(not run.is_completed(boss_node.id), "续行后首领节点仍未完成")
	_check(BridgeScript.prepare(run, boss_node.payload, boss_node.id, BridgeScript.KIND_BOSS),
		"续行后还能对首领节点发起战斗")

	# 续行用过之后再败北，才算真的结束。
	BridgeScript.last_result = defeat
	var second: Dictionary = BridgeScript.settle(run)
	_check(run.finished, "续行用完后再败北，本局结束")
	_check(run.finish_reason == "defeat", "收尾原因是败北而不是通关")
	_check(not bool(second.get("needs_revive", true)), "第二次败北不再给续行")
	_check(bool(second.get("finished_run", false)), "结算结果报告本局结束")


func _test_finished_spring_does_not_restart_implicitly() -> void:
	var finished_run := _fresh_run()
	finished_run.finish_run("cleared")
	_check(not MapFlowScript.should_start_fresh_run("", finished_run), "reopening a finished spring map does not silently create a new run")
	_check(MapFlowScript.should_start_fresh_run("normal", finished_run), "explicit normal-mode selection starts a fresh run after completion")
	_check(MapFlowScript.should_start_fresh_run("hard", finished_run), "explicit hard-mode selection starts a fresh run after completion")

	var active_run := _fresh_run()
	_check(not MapFlowScript.should_start_fresh_run("hard", active_run), "an active saved run is resumed instead of overwritten by a mode request")
	_check(MapFlowScript.should_start_fresh_run("normal", null), "a first-time normal-mode request creates a run")
	_check(not MapFlowScript.should_start_fresh_run("normal", finished_run, true), "a pending battle result is never replaced by a new run")

	var terminal_outcome: Dictionary = BridgeScript.settle_result(_fresh_run(), _result({"kind": BridgeScript.KIND_BOSS, "place": "boss"}))
	_check(SettlementViewScript.is_terminal_region_outcome(terminal_outcome), "a spring boss clear without an available summer scene is a terminal region handoff")
	_check(SettlementViewScript.return_button_label(terminal_outcome) == "观看春之境收尾", "the final summer-unavailable screen opens the closing presentation")
	_check(SettlementViewScript.post_settlement_scene_path(terminal_outcome) == SettlementViewScript.SpringOutroScript.SCENE_PATH, "confirming the final region result opens the closing presentation")
	_check(SettlementViewScript.terminal_region_notice(terminal_outcome).contains("尚未开放"), "the final screen explicitly says summer is not yet open")


func _test_region_unlock_persistence() -> void:
	var test_path := "user://test_region_progression.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	var initial: Array[StringName] = RegionProgressionScript.get_unlocked_region_ids(test_path)
	_check(initial.has(&"spring") and not initial.has(&"summer"), "a fresh profile unlocks spring only")
	_check(RegionProgressionScript.unlock_region(&"summer", test_path), "a valid region unlock is persisted")
	var restored: Array[StringName] = RegionProgressionScript.get_unlocked_region_ids(test_path)
	_check(restored.has(&"summer"), "the summer unlock survives reloading progression data")
	var no_scene: Dictionary = RegionProgressionScript.resolve_next(&"spring", restored, false)
	_check(str(no_scene.get("status", "")) == "content_unavailable" and not bool(no_scene.get("can_enter", true)), "an unlocked region without a scene fails closed")
	_check(not RegionProgressionScript.unlock_region(&"unknown", test_path), "unknown region ids cannot be unlocked")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))


func _test_save_keeps_the_fight_results() -> void:
	var run := _fresh_run()
	run.hero_health = 1300
	run.grant_collectible(&"col_petal_purse")
	_check(run.add_item(&"item_field_ration"), "carry one item for the save round trip")
	run.grant_collectible(&"relic_homeward_bell")
	run.battles_won = 2
	var saved_node: StringName = run.map.places_of(SpringPlace.Kind.BATTLE)[0].id
	run.complete_node(saved_node)
	run.battle_carry["mods"] = ["heavy_push"]
	run.add_battle_item({"id": &"weapon_oath_greatsword", "kind": "weapon", "name": "誓约重剑"})

	var restored: SpringRun = SpringRun.from_dict(run.to_dict())
	_check(restored != null, "a run with content restores")
	if restored == null:
		return
	_check(restored.hero_health == 1300, "health survives the save")
	_check(restored.has_collectible(&"col_petal_purse"), "passive collectibles survive the save")
	_check(restored.items == run.items, "the item bag survives the save")
	_check(restored.collectibles.has(&"relic_homeward_bell") and restored.effective_page_cap() == SpringRun.PAGE_BASE_CAP + 2, "the page-cap collectible and its bonus survive the save")
	_check(restored.battles_won == 2, "the win count survives the save")
	_check(restored.completed.has(saved_node), "finished nodes survive the save")
	_check(restored.battle_carry["mods"] == ["heavy_push"], "the battle carry survives the save")
	_check(restored.battle_carry["backpack"].size() == 1, "the backpack survives the save")


## SpringRun duplicates the hero's four stats because it must not depend on the
## battle layer (§4). Duplication drifts, so this pins the copy to the sheet:
## changing one without the other fails here rather than in a balance bug.
func _test_baseline_matches_the_hero_sheet() -> void:
	var sheet = CharacterCatalogScript.get_definition(SpringRun.HERO_CHARACTER_ID)
	_check(sheet != null, "the spring run names a character sheet that exists")
	if sheet == null:
		return
	_check(SpringRun.HERO_BASE_MAX_HEALTH == sheet.max_health, "baseline health matches the sheet", "%d vs %d" % [SpringRun.HERO_BASE_MAX_HEALTH, sheet.max_health])
	_check(SpringRun.HERO_BASE_ATTACK == sheet.attack, "baseline attack matches the sheet", "%d vs %d" % [SpringRun.HERO_BASE_ATTACK, sheet.attack])
	_check(SpringRun.HERO_BASE_DEFENSE == sheet.defense, "baseline defense matches the sheet", "%d vs %d" % [SpringRun.HERO_BASE_DEFENSE, sheet.defense])
	_check(SpringRun.HERO_BASE_MAGIC_RESISTANCE == sheet.magic_resistance, "baseline resistance matches the sheet", "%d vs %d" % [SpringRun.HERO_BASE_MAGIC_RESISTANCE, sheet.magic_resistance])


## §2: 樱 is the lead of this mode. Before this change the spring run built its
## encounter with the *default* character, so the mode was played as 瑟弗林 with
## her former 3600 HP and oath kit while the narrative kept calling the lead 樱.
func _test_the_spring_hero_fights_as_herself() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	var placed := battle.start_encounter(
		Vector2i(3, 6), [Vector2i(3, 5)], [], ["petal_warrior"], [String(SpringRun.HERO_CHARACTER_ID)]
	)
	_check(placed, "a spring encounter accepts the spring hero")
	var hero = battle.get_active_character()
	_check(hero != null and hero.character_id == &"sakura", "the deployed hero is 樱", "id=%s" % (String(hero.character_id) if hero != null else "none"))
	_check(hero.max_health == 2100, "she fights with her own health pool", "max=%d" % hero.max_health)

	# Her kit, not Sevrin's: 穿花 is a 樱 skill and must resolve; 誓刃 is not hers
	# and must be refused even though the executor exists.
	battle.ap.reset()
	var enemy = battle.get_actor("petal_warrior_00")
	enemy.cell = hero.cell + Vector2i(0, -1)
	var before: int = enemy.health
	_check(battle.request_skill(&"sakura_pierce_blossom", enemy.actor_id), "樱 can use 穿花")
	_check(enemy.health < before, "穿花 lands damage", "before=%d after=%d" % [before, enemy.health])
	_check(not battle.request_skill(&"oathblade", enemy.actor_id), "she cannot borrow 瑟弗林's 誓刃")
	battle.queue_free()


## The settlement derives every reward roll from `result["seed"]` - four readers
## in SpringBattleBridge depend on it (normal / elite / boss hands and the boss
## relic). Dropping the key does not fail loudly: it falls back to the map seed,
## which silently decouples the payout from the fight that produced it. This
## pins the wiring end to end.
func _test_reward_hand_follows_the_fight_seed() -> void:
	var first := _fresh_run()
	var first_outcome: Dictionary = BridgeScript.settle_result(
		first, _result({"kind": BridgeScript.KIND_BOSS, "place": "boss", "seed": 111}))
	var first_hand: Array = first_outcome.get("reward_choices", [])
	_check(first_hand.size() >= 2, "a boss win offers a hand to pick from", "got %d" % first_hand.size())

	# A different fight seed must roll a different hand.
	var second := _fresh_run()
	var second_outcome: Dictionary = BridgeScript.settle_result(
		second, _result({"kind": BridgeScript.KIND_BOSS, "place": "boss", "seed": 222}))
	var second_hand: Array = second_outcome.get("reward_choices", [])
	_check(first_hand != second_hand, "two boss fights with different seeds roll different hands",
		"both=%s" % str(first_hand))

	# ... and the same seed must replay exactly, so the roll is reproducible.
	var replay := _fresh_run()
	var replay_outcome: Dictionary = BridgeScript.settle_result(
		replay, _result({"kind": BridgeScript.KIND_BOSS, "place": "boss", "seed": 111}))
	_check(replay_outcome.get("reward_choices", []) == first_hand,
		"the same seed replays the same reward hand")


## A reserve that joins mid-run used to fight with its authored sheet while the
## lead carried the run's stat collectibles and health bonus. Both have to reach everyone.
func _test_multi_hero_stats_reach_the_reserve() -> void:
	var squad_run := _fresh_run(15)
	squad_run.party_character_ids = ["sakura", "sevrin"]
	squad_run.grant_collectible(&"relic_spring_charm")
	squad_run.grant_collectible(&"relic_old_hairpin")
	squad_run.grant_collectible(&"relic_fallen_petal_sachet")
	squad_run.add_bonus_max_health(400)
	_check(BridgeScript.prepare(squad_run, &"B001", &"battle_1"), "prepare multi-hero spring fight with stat collectibles")
	var battle = ControllerScript.new()
	battle.single_active_party = true
	battle.run_state = RunStateScript.new()
	BridgeScript.apply_payload(battle.run_state, BridgeScript.pending)
	root.add_child(battle)
	var started: bool = battle.start_encounter(
		Vector2i(2, 6), [Vector2i(2, 4)], [], ["petal_warrior"], ["sakura", "sevrin"], [Vector2i(3, 6)]
	)
	_check(started, "multi-hero spring encounter starts")
	var sevrin_sheet = CharacterCatalogScript.get_definition("sevrin")
	var reserve = battle.get_actor("sevrin")
	_check(reserve != null, "reserve actor exists")
	if reserve != null and sevrin_sheet != null:
		_check(PartyLoadout.unscaled_max_health(reserve) == sevrin_sheet.max_health + 300 + 400,
			"reserve inherits the max_health stat collectible and run bonus_max_health")
		_check(PartyLoadout._unscaled(reserve, "attack", reserve.attack) == sevrin_sheet.attack + 80,
			"reserve inherits the attack stat collectible")
		_check(PartyLoadout._unscaled(reserve, "defense", reserve.defense) == sevrin_sheet.defense + 60,
			"reserve inherits the defense stat collectible")
	_check(battle.request_switch_character("sevrin"), "switch to reserve before settling")
	PartyLoadout.capture(battle)
	var vitals := {}
	for actor in battle.actors.values():
		if actor.team == "player":
			vitals[actor.actor_id] = {"health": actor.health, "max_health": actor.max_health, "base_max_health": PartyLoadout.unscaled_max_health(actor)}
	BridgeScript.settle_result(squad_run, _result({
		"hero_health": battle.get_active_character().health,
		"hero_max_health": battle.get_active_character().max_health,
		"party_vitals": vitals,
		"carry": BridgeScript.pack_carry(battle.run_state),
	}))
	_check(squad_run.bonus_max_health == 400, "switching to a teammate before settlement preserves run.bonus_max_health")
	battle.queue_free()
	BridgeScript.clear_pending()


## §6.2: 普通池只开普通，精英池不开史诗与传说，Boss 池能到史诗，传说单独按
## 极低概率抽。把"传说混进 Boss 货架"当成实现会让它变成八分之一，而不是稀有。
func _test_legendary_is_boss_only_and_rare() -> void:
	var legendary: Array[String] = CollectibleCatalogScript.candidates_for("legendary")
	_check(not legendary.is_empty(), "the catalog carries at least one legendary")
	for candidate_id in legendary:
		_check(CollectibleCatalogScript.rarity_of(StringName(candidate_id)) == CollectibleCatalogScript.RARITY_LEGENDARY,
			"%s is legendary" % candidate_id)
	for source in ["normal", "elite", "boss"]:
		for candidate_id in CollectibleCatalogScript.candidates_for(source):
			_check(CollectibleCatalogScript.rarity_of(StringName(candidate_id)) != CollectibleCatalogScript.RARITY_LEGENDARY,
				"the %s pool never shelves a legendary" % source)

	# 首领的候选不低于史诗，且同一颗种子重放得到同一手牌。
	var run := _fresh_run()
	var first: Array[StringName] = BridgeScript.roll_boss_choices(run, 4242)
	_check(first == BridgeScript.roll_boss_choices(run, 4242), "the boss hand is stable for one seed")
	_check(first.size() >= 2, "the boss hand has something to pick from", "got %d" % first.size())
	for picked in first:
		var picked_rarity: String = CollectibleCatalogScript.rarity_of(picked)
		_check(picked_rarity == CollectibleCatalogScript.RARITY_EPIC
			or picked_rarity == CollectibleCatalogScript.RARITY_LEGENDARY,
			"the boss never offers below epic: %s is %s" % [String(picked), picked_rarity])
	for candidate_id in legendary:
		run.grant_collectible(StringName(candidate_id))
	var after: Array[StringName] = BridgeScript.roll_boss_choices(run, 4242)
	for picked in after:
		_check(CollectibleCatalogScript.rarity_of(picked) != CollectibleCatalogScript.RARITY_LEGENDARY,
			"an owned legendary is not offered again")


## 打赢首领的同时 `finish_run("cleared")` 就生效了，结算页的返回目标是收尾演出而
## 不是地图——地图上的三选一永远轮不到。卡片必须画在结算页上，挑完才允许离开。
func _test_the_boss_reward_is_picked_on_the_settlement_screen() -> void:
	var run := _fresh_run()
	run.reward_choices.assign([&"col_petal_purse", &"col_old_map", &"relic_spring_charm"])
	var view = SettlementViewScript.new()
	view.run = run
	view._handle_confirm(SettlementViewScript.RETURN_BUTTON.get_center())
	_check(not bool(view.get("leaving")), "the return button does not leave while the boss reward is unpicked")
	_check(run.reward_choices.size() == 3, "the hand is still there")
	var picked: StringName = run.reward_choices[1]
	view._pick_reward(SettlementViewScript.OverlayViewScript.reward_card_rect(1).get_center())
	_check(run.reward_choices.is_empty(), "picking a card clears the hand")
	_check(run.collectibles.has(picked), "the picked collectible is granted")
	view.free()


## 地图路径的领奖只需要这几个成员：卡片矩形、状态文案和落盘。
class _RewardMapStub:
	extends RefCounted
	var run: SpringRun
	var status_message := ""
	var saves := 0

	func reward_card_rect(index: int) -> Rect2:
		return OverlayViewScript.reward_card_rect(index)

	func _save() -> void:
		saves += 1

	func _reveal_hidden_place() -> void:
		pass


## 灰烬车票的二选一是「选择项」而不是藏品：它们出现在 `reward_choices` 里，
## 但不进背包。旧代码里结算页对这两个 id 直接 `grant_collectible`，返回 false，
## 玩家点了什么也拿不到；地图路径则手写一份 +50 花钿 / +1 补给。两条路径现在
## 共用 `resolve_reward_choice`，这里把两边都钉住，连同「选完能存档」。
func _test_ashen_ticket_choices_settle_and_save() -> void:
	var run := _fresh_run(31)
	_check(run.grant_collectible(&"col_ashen_ticket"), "the fixture owns the ashen ticket")
	var battle_places = run.map.places_of(SpringPlace.Kind.BATTLE)
	_check(not battle_places.is_empty(), "the fixture map has a battle node")
	if battle_places.is_empty():
		return
	var place = battle_places[0]
	run.current_node = place.id
	BridgeScript.settle_result(run, _result({
		"place": String(place.id),
		"seed": 31,
		"hero_health": run.hero_health,
		"hero_max_health": run.effective_max_health(),
	}))
	_check(run.reward_choices.size() == 2 and run.reward_choices.has(&"ashen_ticket_coins")
		and run.reward_choices.has(&"ashen_ticket_supplies"),
		"a victory with the ticket offers its two choices")
	_check(SpringSaveValidation.invalid_field(run.to_dict()).is_empty(),
		"a run holding choice ids passes save validation")
	var path := "user://spring_ashen_choice_%d.json" % OS.get_process_id()
	_check(run.save_to_file(path), "a run holding choice ids can be saved before picking")
	var restored := SpringRun.load_from_file(path)
	_check(restored != null and restored.reward_choices.size() == 2,
		"the choice hand survives save/load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	# 结算页路径：选花钿必须恰好 +50，并清空候选；第二次点击无效。
	var view = SettlementViewScript.new()
	view.run = run
	var coin_index: int = run.reward_choices.find(&"ashen_ticket_coins")
	var coins_before: int = run.coins
	view._pick_reward(SettlementViewScript.OverlayViewScript.reward_card_rect(coin_index).get_center())
	_check(run.coins == coins_before + 50, "the settlement screen pays exactly 50 coins for the choice",
		"%d -> %d" % [coins_before, run.coins])
	_check(run.reward_choices.is_empty(), "the hand clears after the pick")
	_check(not run.has_collectible(&"ashen_ticket_coins"), "a choice never becomes an owned collectible")
	_check(run.has_collectible(&"col_ashen_ticket"), "the ticket itself stays owned")
	_check(is_equal_approx(float(run.collectible_state.get("ashen_ticket_enemy_health_bonus", 0.0)), 0.08),
		"the ticket bonus is queued for the next battle")
	# 结算页把状态文案画成错误色、并按它把返回按钮切成「重试保存并返回」，
	# 所以成功领奖必须不留文案，否则一次正常领奖看起来像失败。
	_check(view.status_message.is_empty(), "a successful settlement pick leaves no error text")
	view._pick_reward(SettlementViewScript.OverlayViewScript.reward_card_rect(coin_index).get_center())
	_check(run.coins == coins_before + 50, "a second tap on the settlement screen does nothing")
	view.free()

	# 地图路径：选补给必须恰好 +1，同样清空候选、第二次点击无效。
	var map_run := _fresh_run(32)
	_check(map_run.grant_collectible(&"col_ashen_ticket"), "the map fixture owns the ashen ticket")
	map_run.reward_choices.assign(CollectibleCatalogScript.choice_ids())
	var stub := _RewardMapStub.new()
	stub.run = map_run
	var supply_index: int = map_run.reward_choices.find(&"ashen_ticket_supplies")
	var supplies_before: int = map_run.supplies
	MapFlowScript.new().handle_reward_tap(stub, OverlayViewScript.reward_card_rect(supply_index).get_center())
	_check(map_run.supplies == supplies_before + 1, "the map pays exactly one supply for the choice",
		"%d -> %d" % [supplies_before, map_run.supplies])
	_check(map_run.reward_choices.is_empty(), "the map hand clears after the pick")
	MapFlowScript.new().handle_reward_tap(stub, OverlayViewScript.reward_card_rect(supply_index).get_center())
	_check(map_run.supplies == supplies_before + 1, "a second tap on the map does nothing")


## 首领胜利时三选一先占住 `reward_choices`，灰烬车票的二选一被挂进
## `ashen_ticket_offer_pending`。而首领胜利同时 `finish_run`，结算页就是本局
## 最后一面——领完首领奖励必须把车票候选接上，否则这张票无声作废。
func _test_the_ticket_choice_queued_behind_the_boss_reward_is_not_lost() -> void:
	var run := _fresh_run(41)
	_check(run.grant_collectible(&"col_ashen_ticket"), "the boss fixture owns the ashen ticket")
	var boss: SpringPlace = run.map.boss()
	BridgeScript.settle_result(run, _result({
		"kind": BridgeScript.KIND_BOSS,
		"place": String(boss.id),
		"seed": 41,
	}))
	_check(run.finished, "the boss victory ends the run")
	_check(run.reward_choices.size() == BridgeScript.BOSS_CHOICE_COUNT,
		"the boss hand is what the settlement screen shows first")
	_check(bool(run.collectible_state.get("ashen_ticket_offer_pending", false)),
		"the ticket choice waits behind the boss hand")

	var view = SettlementViewScript.new()
	view.run = run
	var boss_pick: StringName = run.reward_choices[0]
	view._pick_reward(SettlementViewScript.OverlayViewScript.reward_card_rect(0).get_center())
	_check(run.collectibles.has(boss_pick), "the boss card is still granted")
	_check(not bool(run.collectible_state.get("ashen_ticket_offer_pending", false)),
		"picking the boss card releases the queued ticket choice")
	_check(run.reward_choices.size() == 2 and run.reward_choices.has(&"ashen_ticket_coins")
		and run.reward_choices.has(&"ashen_ticket_supplies"),
		"the settlement screen goes on to show the ticket's two choices")
	_check(view.status_message.is_empty(), "the boss pick leaves no error text")
	# 车票还没选完，返回按钮不能把玩家带走。
	view._handle_confirm(SettlementViewScript.RETURN_BUTTON.get_center())
	_check(not bool(view.get("leaving")) and run.reward_choices.size() == 2,
		"the return button stays blocked until the ticket choice is made")
	var supplies_before: int = run.supplies
	var supply_index: int = run.reward_choices.find(&"ashen_ticket_supplies")
	view._pick_reward(SettlementViewScript.OverlayViewScript.reward_card_rect(supply_index).get_center())
	_check(run.supplies == supplies_before + 1, "the ticket choice pays exactly one supply")
	_check(run.reward_choices.is_empty(), "the ticket hand clears after the pick")
	_check(view.status_message.is_empty(), "the ticket pick leaves no error text either")
	view._pick_reward(SettlementViewScript.OverlayViewScript.reward_card_rect(supply_index).get_center())
	_check(run.supplies == supplies_before + 1, "a second tap on the ticket card does nothing")
	view.free()


## 藏品面板一页 8 件，翻页按钮画了却没人处理点击——第 9 件之后的藏品永远看不到。
## 顺带：`owned_ids` 以前把一次性道具也算进去（v8 已搬进道具栏），分页会多算一页。
class _BagStub:
	extends RefCounted
	var run: SpringRun
	var collectible_page := 0
	var collectible_open := true
	const COLLECTIBLES_CLOSE := Rect2(0.0, 0.0, 10.0, 10.0)


func _test_the_bag_can_be_paged() -> void:
	var run := _fresh_run()
	var ids: Array = CollectibleCatalogScript.all_ids()
	_check(ids.size() >= 10, "the catalogue has enough entries for two pages")
	for index in range(10):
		run.collectibles.append(StringName(ids[index]))
	var view := _BagStub.new()
	view.run = run
	var page_count: int = OverlayViewScript.page_count()
	var catalogue_count: int = OverlayViewScript._visible_catalog_ids().size()
	_check(page_count > 1, "the codex spans more than one page")
	_check(OverlayViewScript.visible_ids(view).size() == 8, "the first page holds eight")
	OverlayViewScript.handle_collectible_tap(view, OverlayViewScript.NEXT_PAGE.get_center())
	_check(view.collectible_page == 1, "next page moves the cursor")
	_check(OverlayViewScript.visible_ids(view).size() == 8, "the full catalogue remains visible on the second page")
	view.collectible_page = page_count - 1
	var expected_last_page_size: int = catalogue_count - (page_count - 1) * 8
	_check(OverlayViewScript.visible_ids(view).size() == expected_last_page_size, "the final page contains exactly the remaining catalogue entries")
	OverlayViewScript.handle_collectible_tap(view, OverlayViewScript.NEXT_PAGE.get_center())
	_check(view.collectible_page == page_count - 1, "there is no page after the last one")
	OverlayViewScript.handle_collectible_tap(view, OverlayViewScript.PREVIOUS_PAGE.get_center())
	_check(view.collectible_page == page_count - 2, "previous page comes back")
	OverlayViewScript.handle_collectible_tap(view, OverlayViewScript.PREVIOUS_PAGE.get_center())
	_check(view.collectible_page == page_count - 3, "and it stops one page at a time")
	OverlayViewScript.handle_collectible_tap(view, view.COLLECTIBLES_CLOSE.get_center())
	_check(not view.collectible_open, "closing still works")



## 地图入口必须是本局清单，而不是完整图鉴；只对已拥有的藏品分页。
func _test_map_bag_only_lists_owned_collectibles() -> void:
	var run := _fresh_run()
	var all_ids: Array = CollectibleCatalogScript.all_ids()
	for index in range(10):
		run.collectibles.append(StringName(all_ids[index]))
	var view := _BagStub.new()
	view.run = run
	_check(OverlayViewScript.owned_ids(view).size() == 10, "the map bag counts only the ten owned passives")
	_check(OverlayViewScript.owned_page_count(view) == 3, "owned collectibles use their own three-page count")
	_check(OverlayViewScript.visible_owned_ids(view).size() == 4, "the map bag shows four owned collectibles per page")
	OverlayViewScript.handle_run_collectibles_tap(view, OverlayViewScript.NEXT_PAGE.get_center())
	_check(view.collectible_page == 1, "the map bag advances to its second owned-only page")
	_check(OverlayViewScript.visible_owned_ids(view).size() == 4, "the second owned-only page contains only the next four")
	OverlayViewScript.handle_run_collectibles_tap(view, OverlayViewScript.NEXT_PAGE.get_center())
	_check(view.collectible_page == 2 and OverlayViewScript.visible_owned_ids(view).size() == 2,
		"the final owned-only page contains only the remaining two")
	OverlayViewScript.handle_run_collectibles_tap(view, view.COLLECTIBLES_CLOSE.get_center())
	_check(not view.collectible_open, "the map bag closes without leaving the map")
	var empty := _fresh_run()
	view.run = empty
	view.collectible_page = 0
	_check(OverlayViewScript.owned_ids(view).is_empty(), "a fresh run has no owned collectibles")
	_check(OverlayViewScript.owned_page_count(view) == 1, "an empty run still has one empty state page")
	_check(OverlayViewScript.visible_owned_ids(view).is_empty(), "an empty run never leaks unowned catalogue entries")
