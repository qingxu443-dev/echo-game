extends "res://tests/framework/test_case.gd"

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")
const APBudgetScript = preload("res://scripts/battle/ap_budget.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const BattleFlowScript = preload("res://scripts/battle/battle_flow.gd")
const ActorScript = preload("res://scripts/actors/battle_actor.gd")
const SpringRunScript = preload("res://scripts/spring/spring_run.gd")

func _run() -> void:
	_test_stopped_watch_grants_once_and_respects_temporary_cap()
	_test_pierced_coin_uses_zero_ap_turn_and_delays_its_cost()
	_test_battle_bridge_carries_collectible_snapshot()
	_test_shared_cup_heals_the_lowest_other_teammate_once_per_turn()
	_test_undying_stoneheart_converts_actual_healing_and_overflow()
	_test_moon_bandage_requires_a_clean_victory_and_heals_all_living_members()
	_test_rare_and_epic_entries_reach_real_battle_reward_rolls()


func _new_battle(collectible_ids: Array[StringName]):
	var battle = ControllerScript.new()
	root.add_child(battle)
	battle.run_state = RunStateScript.new()
	battle.run_state.collectible_ids.assign(collectible_ids)
	battle.ap = APBudgetScript.new(3)
	battle.ap.on_spend = Callable(battle, "_on_ap_spent")
	return battle


func _test_stopped_watch_grants_once_and_respects_temporary_cap() -> void:
	var battle = _new_battle([&"col_stopped_watch"])
	var resolved_events: Array = []
	battle.battle_event.connect(func(event): 
		if str(event.get("type", "")) == "collectible_effect_resolved":
			resolved_events.append(event.duplicate(true))
	)
	battle.ap.current = 5
	battle._emit_event("enemy_skill_interrupted", "enemy_1", "", "first")
	_check(battle.ap.current == 5, "stopped watch does not overfill temporary AP")
	_check(not battle.ledger.collectible_triggered.has("col_stopped_watch"),
		"stopped watch does not consume its once-per-battle trigger while capped")
	battle.ap.current = 3
	battle._emit_event("enemy_skill_interrupted", "enemy_1", "", "second")
	_check(battle.ap.current == 4, "stopped watch grants one temporary AP below the cap")
	battle._emit_event("enemy_skill_interrupted", "enemy_2", "", "duplicate")
	_check(battle.ap.current == 4, "stopped watch cannot trigger twice in one battle")
	_check(resolved_events.size() == 1, "collectible-generated events are not recursively reprocessed")
	battle.queue_free()

	# 食物（#216）把同一个 AP 池撑高之后，旧的上限（maximum + 2）不再是天花板：
	# 那一格该发出去，而不是被当成"已满"吞掉。
	var fed = _new_battle([&"col_stopped_watch"])
	fed.ap.food_bonus = 5
	fed.ap.current = 5
	fed._emit_event("enemy_skill_interrupted", "enemy_1", "", "fed")
	_check(fed.ap.current == 6, "a food-extended pool is not full at the old ceiling", str(fed.ap.current))
	_check(fed.ledger.collectible_triggered.has("col_stopped_watch"), "and the trigger is spent normally")
	fed.queue_free()


func _test_pierced_coin_uses_zero_ap_turn_and_delays_its_cost() -> void:
	var battle = _new_battle([&"col_pierced_coin"])
	battle.phase = battle.BattlePhase.PLAYER
	battle.ap.current = 0
	_check(BattleFlowScript.start_enemy_phase_stepped(battle), "player turn can end through the real flow")
	battle.ap.current = 3
	battle._emit_event("player_turn_started", "hero", "", "next turn")
	_check(battle.ap.current == 4, "pierced coin grants one AP when the preceding turn ended at zero")
	battle.ap.current = 3
	battle._emit_event("player_turn_started", "hero", "", "following turn")
	_check(battle.ap.current == 2, "pierced coin pays its one-AP penalty on the following turn")
	battle.queue_free()

	var unused = _new_battle([&"col_pierced_coin"])
	unused.phase = unused.BattlePhase.PLAYER
	unused.ap.current = 1
	BattleFlowScript.start_enemy_phase_stepped(unused)
	unused.ap.current = 3
	unused._emit_event("player_turn_started", "hero", "", "next turn")
	_check(unused.ap.current == 3, "pierced coin does not trigger when AP remained at turn end")
	unused.queue_free()


func _test_battle_bridge_carries_collectible_snapshot() -> void:
	var state = RunStateScript.new()
	BridgeScript.apply_payload(state, {
		"hero_base_max_health": 2100,
		"hero_base_attack": 600,
		"hero_base_defense": 195,
		"hero_base_magic_resistance": 0,
		"collectible_ids": ["col_stopped_watch", "col_pierced_coin"],
	})
	_check(state.collectible_ids.has(&"col_stopped_watch"), "battle bridge transfers stopped watch ownership")
	_check(state.collectible_ids.has(&"col_pierced_coin"), "battle bridge transfers pierced coin ownership")


func _add_player(battle, actor_id: String, health: int, max_health: int = 1000):
	var actor = ActorScript.new(actor_id, "player", Vector2i.ZERO, max_health, "test", 100, 0, 0)
	actor.health = health
	battle.actors[actor_id] = actor
	return actor


func _test_shared_cup_heals_the_lowest_other_teammate_once_per_turn() -> void:
	var battle = _new_battle([&"col_shared_cup"])
	var healed = _add_player(battle, "healed", 800)
	var lowest = _add_player(battle, "lowest", 200)
	lowest.is_benched = true
	var middle = _add_player(battle, "middle", 400)
	battle.turn_number = 2
	battle._emit_event("healing_applied", "healed", "healed", "test heal",
		{"applied": 100, "scaled": 100, "health": healed.health, "max_health": healed.max_health})
	_check(lowest.health == 250, "shared cup heals the lowest-ratio living teammate, including a bench member, for 5% max HP")
	_check(middle.health == 400, "shared cup does not heal a healthier teammate")
	battle._emit_event("healing_applied", "healed", "healed", "second test heal",
		{"applied": 100, "scaled": 100, "health": healed.health, "max_health": healed.max_health})
	_check(lowest.health == 250, "shared cup triggers at most once per player turn")
	battle.queue_free()


func _test_undying_stoneheart_converts_actual_healing_and_overflow() -> void:
	var battle = _new_battle([&"col_undying_stoneheart"])
	var target = _add_player(battle, "target", 400)
	battle._emit_event("healing_applied", "healer", "target", "overflow heal",
		{"applied": 100, "scaled": 120, "health": target.health, "max_health": target.max_health})
	_check(target.shield == 60, "undying stoneheart converts 60% of actual healing when the heal overflows")
	battle._emit_event("healing_applied", "healer", "target", "second heal",
		{"applied": 100, "scaled": 100, "health": target.health, "max_health": target.max_health})
	_check(target.shield == 60, "undying stoneheart triggers only once per battle")
	battle.queue_free()


func _test_moon_bandage_requires_a_clean_victory_and_heals_all_living_members() -> void:
	var battle = _new_battle([&"col_moon_bandage"])
	var first = _add_player(battle, "first", 500)
	var second = _add_player(battle, "second", 900)
	second.is_benched = true
	battle._emit_event("battle_victory", "", "", "victory")
	_check(first.health == 580 and second.health == 980,
		"moon bandage heals every living teammate, including bench members, for 8% max HP on a clean victory")
	battle.queue_free()

	var wounded = _new_battle([&"col_moon_bandage"])
	var downed = _add_player(wounded, "downed", 0)
	downed._is_downed = true
	downed._is_defeated = true
	var survivor = _add_player(wounded, "survivor", 500)
	wounded._emit_event("battle_victory", "", "", "victory with downed teammate")
	_check(survivor.health == 500, "moon bandage does not trigger if any teammate is downed")
	wounded.queue_free()


func _test_rare_and_epic_entries_reach_real_battle_reward_rolls() -> void:
	var run = SpringRunScript.begin(99127)
	var elite_hand: Array[StringName] = BridgeScript.roll_reward_choices(run, "elite", 100, 99127)
	_check(elite_hand.has(&"col_stopped_watch") and elite_hand.has(&"col_pierced_coin")
		and elite_hand.has(&"col_shared_cup") and elite_hand.has(&"col_moon_bandage"),
		"implemented rare collectibles are eligible for real elite and battle-end drop rolls")
	var normal_hand: Array[StringName] = BridgeScript.roll_reward_choices(run, "normal", 100, 99127)
	_check(not normal_hand.has(&"col_stopped_watch") and not normal_hand.has(&"col_shared_cup"),
		"rare collectibles do not leak into common-only normal battle drops")
	var boss_hand: Array[StringName] = BridgeScript.roll_boss_choices(run, 99127, 100)
	_check(boss_hand.has(&"col_undying_stoneheart"),
		"implemented epic collectible is eligible for the boss reward-choice roll")
