extends RefCounted

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const RulesEndless = preload("res://scripts/battle/spring_collectible_rules_endless.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")

static func _apply_stopped_watch(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_stopped_watch"):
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
	if not Shared.owns(battle, &"col_pierced_coin"):
		return
	if bool(battle.ledger.collectible_triggered.get("col_pierced_coin", false)):
		return
	if int(event.get("ap_remaining", battle.ap.current)) != 0:
		return
	battle.ledger.collectible_triggered["col_pierced_coin"] = true
	battle.ledger.collectible_flags["pierced_coin_pending"] = true


static func _resolve_pierced_coin(battle) -> void:
	if not Shared.owns(battle, &"col_pierced_coin"):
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
	if not Shared.owns(battle, &"col_shared_cup"):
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
	if not Shared.owns(battle, &"col_undying_stoneheart"):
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
	if not Shared.owns(battle, &"col_moon_bandage"):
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
	if total_healing > 0: RulesEndless._record_endless_equation_tag(battle, "life_reversal")


static func _apply_blood_contract_start(battle) -> void:
	if not Shared.owns(battle, &"col_blood_contract"):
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
	if not Shared.owns(battle, &"col_blood_contract"):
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


## All reactive bonuses are calculated at the damage settlement boundary. They only
## read BattleLedger state and never alter the telegraph or action that produced it.
