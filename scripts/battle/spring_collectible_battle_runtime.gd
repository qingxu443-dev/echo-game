extends RefCounted

## Battle-side runtime for passive SpringRun collectibles.
##
## AP 上限一律读 `ap.temporary_maximum()`，不要自己用 `temporary_limit(maximum)`：
## 食物（愤怒蘑菇）会往同一个池子里加 `food_bonus`，写成 `limit` 的话，池子被食物
## 撑高之后这两处会把 +1 AP 当成"已满"直接吞掉。
## All state lives in BattleLedger so suspended fights resume without replaying a proc.

const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")

## Pure preview of the flat reduction, shared with telegraph calculation.
## This function never mutates trigger budgets or actor state.
static func preview_incoming_flat_reduction(battle, target, attacker, raw_amount: int, damage_type: String, crit_multiplier: float = 1.0) -> int:
	if target == null or target.team != "player" or raw_amount <= 0:
		return 0
	var no_additional_reductions: Array[int] = []
	var preview: int = target.mitigated_damage(raw_amount, damage_type, 0, no_additional_reductions, crit_multiplier)
	var reduction: int = 0
	if owns(battle, &"col_cracked_porcelain") and not bool(battle.ledger.collectible_triggered.get("col_cracked_porcelain", false)):
		if preview >= ceili(float(target.max_health) * 0.20):
			reduction += mini(300, roundi(float(preview) * 0.30))
	if owns(battle, &"col_rootbound_stone") and attacker != null and attacker.team == "enemy":
		var moved_key: String = "rootbound_moved_turn:%s" % target.actor_id
		if int(battle.ledger.collectible_flags.get(moved_key, -1)) != battle.turn_number:
			var reduced_by_actor: Dictionary = battle.ledger.collectible_flags.get("rootbound_reduced", {})
			var actor_record: Dictionary = reduced_by_actor.get(target.actor_id, {})
			var already: int = int(actor_record.get("amount", 0)) if int(actor_record.get("turn", -1)) == battle.turn_number else 0
			var remaining: int = maxi(0, 180 - already)
			reduction += mini(remaining, roundi(float(preview) * 0.15))
	return reduction


## Commit the reductions selected by the pure preview. State is changed only
## when the actual hit resolves, never while the telegraph is being drawn.
static func incoming_flat_reduction(battle, target, attacker, raw_amount: int, damage_type: String, crit_multiplier: float = 1.0) -> int:
	var reduction: int = preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier)
	if reduction <= 0 or target == null:
		return 0
	var no_additional_reductions: Array[int] = []
	var preview: int = target.mitigated_damage(raw_amount, damage_type, 0, no_additional_reductions, crit_multiplier)
	if owns(battle, &"col_cracked_porcelain") and not bool(battle.ledger.collectible_triggered.get("col_cracked_porcelain", false)):
		if preview >= ceili(float(target.max_health) * 0.20):
			var porcelain_reduction: int = mini(300, roundi(float(preview) * 0.30))
			if porcelain_reduction > 0:
				battle.ledger.collectible_triggered["col_cracked_porcelain"] = true
				battle.ledger.collectible_flags["cracked_porcelain_healing_penalty"] = true
				battle._emit_event("collectible_effect_resolved", "", target.actor_id,
					"collectible=col_cracked_porcelain effect=damage_reduction amount=%d" % porcelain_reduction,
					{"amount": porcelain_reduction})
	if owns(battle, &"col_rootbound_stone") and attacker != null and attacker.team == "enemy":
		var moved_key: String = "rootbound_moved_turn:%s" % target.actor_id
		if int(battle.ledger.collectible_flags.get(moved_key, -1)) != battle.turn_number:
			var reduced_by_actor: Dictionary = battle.ledger.collectible_flags.get("rootbound_reduced", {})
			var actor_record: Dictionary = reduced_by_actor.get(target.actor_id, {})
			var already: int = int(actor_record.get("amount", 0)) if int(actor_record.get("turn", -1)) == battle.turn_number else 0
			var remaining: int = maxi(0, 180 - already)
			var rootbound_reduction: int = mini(remaining, roundi(float(preview) * 0.15))
			if rootbound_reduction > 0:
				reduced_by_actor[target.actor_id] = {"turn": battle.turn_number, "amount": already + rootbound_reduction}
				battle.ledger.collectible_flags["rootbound_reduced"] = reduced_by_actor
				battle._emit_event("collectible_effect_resolved", "", target.actor_id,
					"collectible=col_rootbound_stone effect=damage_reduction amount=%d" % rootbound_reduction,
					{"amount": rootbound_reduction})
	return reduction

static func owns(battle, collectible_id: StringName) -> bool:
	return battle.run_state != null and battle.run_state.collectible_ids.has(collectible_id)


static func on_event(battle, event: Dictionary) -> void:
	if battle.run_state == null:
		return
	match str(event.get("type", "")):
		"battle_started":
			_apply_blood_contract_start(battle)
		"damage_applied":
			_resolve_blood_contract_depletion(battle, event)
		"enemy_skill_interrupted":
			_apply_stopped_watch(battle, event)
		"turn_ended":
			_arm_pierced_coin(battle, event)
		"player_turn_started":
			_resolve_pierced_coin(battle)
		"healing_applied":
			_apply_shared_cup(battle, event)
			_apply_undying_stoneheart(battle, event)
		"battle_victory":
			_apply_moon_bandage(battle)
		"actor_moved":
			var moved_actor = battle.actors.get(str(event.get("actor_id", "")))
			if moved_actor != null and moved_actor.team == "player":
				battle.ledger.collectible_flags["rootbound_moved_turn:%s" % moved_actor.actor_id] = battle.turn_number


static func _apply_stopped_watch(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_stopped_watch"):
		return
	var key := "col_stopped_watch"
	if bool(battle.ledger.collectible_triggered.get(key, false)):
		return
	var limit: int = battle.ap.temporary_maximum()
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
	var limit: int = battle.ap.temporary_maximum()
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


static func _apply_shared_cup(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_shared_cup"):
		return
	if int(battle.ledger.collectible_flags.get("shared_cup_turn", -1)) == battle.turn_number:
		return
	if int(battle.ledger.collectible_flags.get("shared_cup_processing_turn", -1)) == battle.turn_number:
		return
	var healed_actor_id := str(event.get("target_id", ""))
	var healed_actor = battle.actors.get(healed_actor_id)
	if healed_actor == null or healed_actor.team != "player":
		return
	var lowest_actor = null
	var lowest_ratio: float = INF
	for actor_id in battle.actors.keys():
		var candidate = battle.actors[actor_id]
		if str(actor_id) == healed_actor_id or candidate.team != "player" or candidate.health <= 0 or candidate.is_downed():
			continue
		var ratio := float(candidate.health) / maxf(1.0, float(candidate.max_health))
		if ratio < lowest_ratio:
			lowest_ratio = ratio
			lowest_actor = candidate
	if lowest_actor == null:
		return
	var heal_amount: int = mini(110, maxi(1, roundi(float(lowest_actor.max_health) * 0.05)))
	battle.ledger.collectible_flags["shared_cup_processing_turn"] = battle.turn_number
	var result: Dictionary = HealingPipelineScript.apply(
		battle, lowest_actor.actor_id, heal_amount, "", "col_shared_cup", true
	)
	battle.ledger.collectible_flags.erase("shared_cup_processing_turn")
	if not bool(result.get("healed", false)):
		return
	battle.ledger.collectible_flags["shared_cup_turn"] = battle.turn_number
	battle._emit_event("collectible_effect_resolved", healed_actor_id, lowest_actor.actor_id,
		"collectible=col_shared_cup effect=healing amount=%d" % int(result.get("healing", 0)),
		{"amount": int(result.get("healing", 0))})


static func _apply_undying_stoneheart(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_undying_stoneheart"):
		return
	if bool(battle.ledger.collectible_triggered.get("col_undying_stoneheart", false)):
		return
	var applied: int = int(event.get("applied", 0))
	if applied <= 0:
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.is_defeated():
		return
	var overflowed: bool = int(event.get("scaled", applied)) > applied
	var ratio: float = 0.60 if overflowed else 0.40
	var shield_amount: int = mini(260, roundi(float(applied) * ratio))
	if shield_amount <= 0:
		return
	var shield_before: int = target.shield
	target.grant_shield(shield_before + shield_amount)
	var granted: int = maxi(0, target.shield - shield_before)
	battle.ledger.collectible_triggered["col_undying_stoneheart"] = true
	battle._emit_event("collectible_effect_resolved", str(event.get("actor_id", "")), str(event.get("target_id", "")),
		"collectible=col_undying_stoneheart effect=shield amount=%d" % granted, {"amount": granted})


static func _apply_moon_bandage(battle) -> void:
	if not owns(battle, &"col_moon_bandage"):
		return
	if bool(battle.ledger.collectible_triggered.get("col_moon_bandage", false)):
		return
	var living_ids: Array[String] = []
	for actor_id in battle.actors.keys():
		var actor = battle.actors[actor_id]
		if actor.team != "player":
			continue
		if actor.is_downed():
			return
		if actor.health > 0:
			living_ids.append(str(actor_id))
	if living_ids.is_empty():
		return
	battle.ledger.collectible_triggered["col_moon_bandage"] = true
	var total_healing: int = 0
	for actor_id in living_ids:
		var actor = battle.actors[actor_id]
		var heal_amount: int = mini(160, maxi(1, roundi(float(actor.max_health) * 0.08)))
		var result: Dictionary = HealingPipelineScript.apply(
			battle, actor_id, heal_amount, "", "col_moon_bandage", true
		)
		total_healing += int(result.get("healing", 0))
	battle._emit_event("collectible_effect_resolved", "", "",
		"collectible=col_moon_bandage effect=team_healing amount=%d" % total_healing,
		{"amount": total_healing})


static func _apply_blood_contract_start(battle) -> void:
	if not owns(battle, &"col_blood_contract"):
		return
	if bool(battle.ledger.collectible_triggered.get("blood_contract_started", false)):
		return
	var holder_id: String = battle.active_character_id
	var holder = battle.actors.get(holder_id)
	if holder == null or holder.team != "player" or not holder.is_alive():
		holder = null
		for actor_id in battle.actors:
			var candidate = battle.actors[actor_id]
			if candidate.team == "player" and candidate.is_alive():
				holder = candidate
				holder_id = str(actor_id)
				break
	if holder == null:
		return
	var before: int = holder.shield
	holder.grant_shield(holder.shield + 280)
	var granted: int = maxi(0, holder.shield - before)
	if granted <= 0:
		return
	battle.ledger.collectible_triggered["blood_contract_started"] = true
	battle.ledger.collectible_flags["blood_contract_holder"] = holder_id
	battle._emit_event("collectible_effect_resolved", holder_id, holder_id,
		"collectible=col_blood_contract effect=opening_shield amount=%d" % granted,
		{"amount": granted})


static func _resolve_blood_contract_depletion(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_blood_contract"):
		return
	if not bool(battle.ledger.collectible_triggered.get("blood_contract_started", false)):
		return
	if bool(battle.ledger.collectible_triggered.get("blood_contract_depleted", false)):
		return
	var holder_id: String = str(battle.ledger.collectible_flags.get("blood_contract_holder", ""))
	if holder_id.is_empty() or str(event.get("target_id", "")) != holder_id:
		return
	var holder = battle.actors.get(holder_id)
	if holder == null or holder.shield > 0 or int(event.get("absorbed", 0)) <= 0:
		return
	battle.ledger.collectible_triggered["blood_contract_depleted"] = true
	var cost: int = mini(120, maxi(0, holder.health - 1))
	if cost > 0:
		var result: Dictionary = holder.apply_damage_with_result(cost, "true")
		var applied: int = int(result.get("health_damage", 0))
		battle.damage_taken += applied
		battle._emit_event("collectible_effect_resolved", holder_id, holder_id,
			"collectible=col_blood_contract effect=shield_depletion_cost amount=%d" % applied,
			{"amount": applied, "damage_type": "true"})
	else:
		battle._emit_event("collectible_effect_resolved", holder_id, holder_id,
			"collectible=col_blood_contract effect=shield_depletion_cost amount=0", {"amount": 0})
