extends RefCounted

## Battle-side runtime for passive SpringRun collectibles.
## All state lives in BattleLedger so suspended fights resume without replaying a proc.

const APBudgetScript = preload("res://scripts/battle/ap_budget.gd")

static func owns(battle, collectible_id: StringName) -> bool:
	return battle.run_state != null and battle.run_state.collectible_ids.has(collectible_id)


static func on_event(battle, event: Dictionary) -> void:
	if battle.run_state == null:
		return
	match str(event.get("type", "")):
		"enemy_skill_interrupted":
			_apply_stopped_watch(battle, event)
		"turn_ended":
			_arm_pierced_coin(battle)
		"player_turn_started":
			_resolve_pierced_coin(battle)


static func _apply_stopped_watch(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_stopped_watch"):
		return
	var key := "col_stopped_watch"
	if bool(battle.ledger.collectible_triggered.get(key, false)):
		return
	var limit: int = APBudgetScript.temporary_limit(battle.ap.maximum)
	if battle.ap.current >= limit:
		return
	battle.ap.current = mini(limit, battle.ap.current + 1)
	battle.ledger.collectible_triggered[key] = true
	battle._emit_event("collectible_effect_resolved", str(event.get("actor_id", "")), "",
		"collectible=col_stopped_watch effect=temporary_ap amount=1", {"amount": 1})


static func _arm_pierced_coin(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_pierced_coin"):
		return
	if bool(battle.ledger.collectible_triggered.get("col_pierced_coin", false)):
		return
	if int(event.get("ap_remaining", battle.ap.current)) != 0:
		return
	battle.ledger.collectible_triggered["col_pierced_coin"] = true
	battle.ledger.collectible_flags["pierced_coin_pending"] = true


static func _resolve_pierced_coin(battle) -> void:
	if not owns(battle, &"col_pierced_coin"):
		return
	var limit: int = APBudgetScript.temporary_limit(battle.ap.maximum)
	if bool(battle.ledger.collectible_flags.get("pierced_coin_pending", false)):
		battle.ledger.collectible_flags["pierced_coin_pending"] = false
		if battle.ap.current < limit:
			battle.ap.current = mini(limit, battle.ap.current + 1)
			battle.ledger.collectible_flags["pierced_coin_penalty_pending"] = true
			battle._emit_event("collectible_effect_resolved", battle.active_character_id, "",
				"collectible=col_pierced_coin effect=temporary_ap amount=1", {"amount": 1})
		return
	if bool(battle.ledger.collectible_flags.get("pierced_coin_penalty_pending", false)):
		battle.ledger.collectible_flags["pierced_coin_penalty_pending"] = false
		battle.ap.current = maxi(0, battle.ap.current - 1)
		battle._emit_event("collectible_effect_resolved", battle.active_character_id, "",
			"collectible=col_pierced_coin effect=next_turn_ap_penalty amount=1", {"amount": -1})
