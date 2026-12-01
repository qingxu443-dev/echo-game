extends "res://tests/framework/test_case.gd"

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")
const APBudgetScript = preload("res://scripts/battle/ap_budget.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const BattleFlowScript = preload("res://scripts/battle/battle_flow.gd")

func _run() -> void:
	_test_stopped_watch_grants_once_and_respects_temporary_cap()
	_test_pierced_coin_uses_zero_ap_turn_and_delays_its_cost()
	_test_battle_bridge_carries_collectible_snapshot()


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
