extends RefCounted

## Battle-side runtime for passive SpringRun collectibles.
##
## AP 上限一律读 `ap.temporary_maximum()`，不要自己用 `temporary_limit(maximum)`：
## 食物（愤怒蘑菇）会往同一个池子里加 `food_bonus`，写成 `limit` 的话，池子被食物
## 撑高之后这两处会把 +1 AP 当成"已满"直接吞掉。
## All state lives in BattleLedger so suspended fights resume without replaying a proc.

const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const DamagePipelineScript = preload("res://scripts/battle/damage_pipeline.gd")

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
			_apply_borrowed_sun_start(battle)
			_apply_black_spring_start(battle)
		"damage_applied":
			_resolve_blood_contract_depletion(battle, event)
			_apply_last_petals(battle, event)
			_apply_copper_choir(battle, event)
			_apply_red_thread_engine(battle, event)
			_apply_skewed_astrolabe_action(battle, event, "attack")
			_apply_clockwork_action(battle, event, "attack")
			_apply_prisoner_chain(battle, event)
			_track_scales_of_worlds(battle, event, "attack")
			_track_kill_source(battle, event)
		"status_applied":
			_apply_broken_mask(battle, event)
			_apply_myriad_shard(battle, event)
			_track_scales_of_worlds(battle, event, "control")
		"member_downed":
			_apply_downed_collectibles(battle, event)
		"enemy_skill_interrupted":
			_apply_stopped_watch(battle, event)
			_apply_opening_theatre(battle, event)
		"turn_ended":
			_arm_pierced_coin(battle, event)
		"player_turn_started":
			_resolve_pierced_coin(battle)
			_apply_stillwater_formation(battle)
			_apply_iron_weather(battle)
			_resolve_borrowed_sun(battle)
			battle.ledger.collectible_flags["clockwork_actions:%d" % battle.turn_number] = {}
		"healing_applied":
			_apply_shared_cup(battle, event)
			_apply_undying_stoneheart(battle, event)
			_apply_fate_spindle(battle, event)
			_track_scales_of_worlds(battle, event, "healing")
			_track_black_spring_healing(battle, event)
		"oath_shield_applied":
			_track_scales_of_worlds(battle, event, "shield")
		"battle_victory":
			_apply_moon_bandage(battle)
			_apply_black_spring_cost(battle)
			_apply_disgraced_will_cost(battle)
		"actor_moved":
			var moved_actor = battle.actors.get(str(event.get("actor_id", "")))
			if moved_actor != null and moved_actor.team == "player":
				battle.ledger.collectible_flags["rootbound_moved_turn:%s" % moved_actor.actor_id] = battle.turn_number
				battle.ledger.collectible_flags["moved_turn:%s" % moved_actor.actor_id] = battle.turn_number
				if int(event.get("steps", 0)) >= 2 and owns(battle, &"col_silent_spur"):
					battle.ledger.collectible_flags["silent_spur_ready:%s" % moved_actor.actor_id] = true
				_apply_skewed_astrolabe_action(battle, event, "move")
				_apply_clockwork_action(battle, event, "move")
		"skill_resolved":
			_apply_skewed_astrolabe_action(battle, event, "skill")
			_apply_clockwork_action(battle, event, "skill")
			_apply_second_shadow(battle, event)
		"actor_defeated":
			_apply_hungry_blade_kill(battle, event)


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


## All reactive bonuses are calculated at the damage settlement boundary. They only
## read BattleLedger state and never alter the telegraph or action that produced it.
static func outgoing_damage_multiplier(battle, attacker, target, action_id: String) -> float:
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy":
		return 1.0
	var multiplier: float = 1.0
	if owns(battle, &"col_hungry_blade"):
		multiplier *= 1.12
	if owns(battle, &"col_borrowed_sun") and battle.turn_number <= 2:
		multiplier *= 1.20
	if owns(battle, &"col_empty_throne"):
		multiplier *= 1.0 + 0.12 * mini(2, int(battle.ledger.collectible_flags.get("empty_throne_stacks", 0)))
	if owns(battle, &"col_disgraced_will") and int(battle.ledger.collectible_flags.get("disgraced_will_until", -1)) >= battle.turn_number:
		multiplier *= 1.18
	if owns(battle, &"col_crown_of_zero") and int(battle.ledger.collectible_flags.get("crown_zero_until", -1)) >= battle.turn_number:
		multiplier *= 1.25
	if owns(battle, &"col_iron_weather") and int(battle.ledger.collectible_flags.get("iron_weather_buff_turn", -1)) == battle.turn_number:
		multiplier *= 1.10
	var spur_key: String = "silent_spur_ready:%s" % attacker.actor_id
	if owns(battle, &"col_silent_spur") and bool(battle.ledger.collectible_flags.get(spur_key, false)):
		multiplier *= 1.12
		battle.ledger.collectible_flags[spur_key] = false
	var skewed_key: String = "skewed_astrolabe_ready:%s" % attacker.actor_id
	if owns(battle, &"col_skewed_astrolabe") and bool(battle.ledger.collectible_flags.get(skewed_key, false)):
		multiplier *= 1.20
		battle.ledger.collectible_flags[skewed_key] = false
	var vulnerable_key: String = "collectible_vulnerability:%s" % target.actor_id
	var vulnerability: float = float(battle.ledger.collectible_flags.get(vulnerable_key, 0.0))
	if vulnerability > 0.0:
		multiplier *= 1.0 + vulnerability
		battle.ledger.collectible_flags.erase(vulnerable_key)
	if owns(battle, &"col_hunters_lens") and target.skill_charge > 0:
		var action_key: String = "%s:%s:%d" % [attacker.actor_id, action_id, battle.turn_number]
		var actions: Dictionary = battle.ledger.collectible_flags.get("hunters_lens_actions", {})
		if actions.has(action_key):
			multiplier *= 1.12
		elif int(battle.ledger.collectible_flags.get("hunters_lens_count:%d" % battle.turn_number, 0)) < 2:
			actions[action_key] = true
			battle.ledger.collectible_flags["hunters_lens_actions"] = actions
			battle.ledger.collectible_flags["hunters_lens_count:%d" % battle.turn_number] = int(battle.ledger.collectible_flags.get("hunters_lens_count:%d" % battle.turn_number, 0)) + 1
			multiplier *= 1.12
	if owns(battle, &"col_burning_contract") and _has_damage_over_time(battle, target.actor_id):
		var cost_key: String = "burning_contract_turn:%d" % battle.turn_number
		if int(battle.ledger.collectible_flags.get(cost_key, 0)) == 0:
			var cost: int = maxi(1, roundi(float(attacker.max_health) * 0.04))
			if attacker.health > cost:
				attacker.health -= cost
				battle.ledger.collectible_flags[cost_key] = 1
				multiplier *= 1.30
				battle._emit_event("collectible_effect_resolved", attacker.actor_id, attacker.actor_id,
					"collectible=col_burning_contract effect=health_cost amount=%d" % cost, {"amount": cost})
	return multiplier


static func _team_actors(battle) -> Array:
	var result: Array = []
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		if actor.team == "player" and actor.is_alive():
			result.append(actor)
	return result


static func _grant_shield(battle, actor, amount: int, collectible_id: String) -> int:
	if actor == null or not actor.is_alive() or amount <= 0:
		return 0
	var before: int = actor.shield
	actor.grant_shield(actor.shield + amount)
	var granted: int = maxi(0, actor.shield - before)
	if granted > 0:
		battle._emit_event("collectible_effect_resolved", "", actor.actor_id,
			"collectible=%s effect=shield amount=%d" % [collectible_id, granted], {"amount": granted})
	return granted


static func _apply_last_petals(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_last_petals") or bool(battle.ledger.collectible_triggered.get("last_petals", false)):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "player" or not target.is_alive():
		return
	if float(target.health) / maxf(1.0, float(target.max_health)) > 0.25:
		return
	if _grant_shield(battle, target, 300, "col_last_petals") > 0:
		battle.ledger.collectible_triggered["last_petals"] = true


static func _apply_copper_choir(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_copper_choir"):
		return
	var attacker = battle.actors.get(str(event.get("actor_id", "")))
	if attacker == null or attacker.team != "player":
		return
	var key: String = "copper_choir_actors:%d" % battle.turn_number
	var actors: Array = battle.ledger.collectible_flags.get(key, [])
	if actors.has(attacker.actor_id):
		return
	actors.append(attacker.actor_id)
	battle.ledger.collectible_flags[key] = actors
	if actors.size() == 2 and not bool(battle.ledger.collectible_triggered.get(key, false)):
		battle.ledger.collectible_triggered[key] = true
		_grant_shield(battle, attacker, 140, "col_copper_choir")


static func _apply_red_thread_engine(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_red_thread_engine"):
		return
	var attacker = battle.actors.get(str(event.get("actor_id", "")))
	var target = battle.actors.get(str(event.get("target_id", "")))
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy":
		return
	var key: String = "red_thread_attackers:%d:%s" % [battle.turn_number, target.actor_id]
	var attackers: Array = battle.ledger.collectible_flags.get(key, [])
	if not attackers.has(attacker.actor_id):
		attackers.append(attacker.actor_id)
		battle.ledger.collectible_flags[key] = attackers
	if attackers.size() >= 2:
		battle.ledger.collectible_flags["collectible_vulnerability:%s" % target.actor_id] = 0.18


static func _apply_broken_mask(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_broken_mask"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not _is_controlled(battle, target.actor_id):
		return
	var key: String = "broken_mask_turn:%d" % battle.turn_number
	if int(battle.ledger.collectible_flags.get(key, 0)) > 0:
		return
	battle.ledger.collectible_flags[key] = 1
	battle.ledger.collectible_flags["collectible_vulnerability:%s" % target.actor_id] = 0.20


static func _is_controlled(battle, actor_id: String) -> bool:
	var statuses: Dictionary = battle.statuses._statuses_by_actor.get(actor_id, {})
	for raw_id in statuses.keys():
		var id: String = str(raw_id).to_lower()
		if id in ["stun", "root", "bind", "freeze", "silence", "control", "immobilize", "petrify"]:
			return true
	return false


static func _apply_opening_theatre(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_opening_theatre"):
		return
	var target_id: String = str(event.get("actor_id", ""))
	if target_id.is_empty():
		return
	var key: String = "opening_theatre_turn:%d" % battle.turn_number
	if bool(battle.ledger.collectible_flags.get(key, false)):
		return
	battle.ledger.collectible_flags[key] = true
	battle.ledger.collectible_flags["collectible_vulnerability:%s" % target_id] = 0.25


static func _apply_downed_collectibles(battle, event: Dictionary) -> void:
	var downed_id: String = str(event.get("target_id", ""))
	if owns(battle, &"col_empty_throne"):
		var stacks: int = mini(2, int(battle.ledger.collectible_flags.get("empty_throne_stacks", 0)) + 1)
		battle.ledger.collectible_flags["empty_throne_stacks"] = stacks
	if owns(battle, &"col_disgraced_will") and not bool(battle.ledger.collectible_triggered.get("disgraced_will", false)):
		battle.ledger.collectible_triggered["disgraced_will"] = true
		battle.ledger.collectible_flags["disgraced_will_until"] = battle.turn_number + 2
	if owns(battle, &"col_crown_of_zero") and not bool(battle.ledger.collectible_triggered.get("crown_of_zero", false)):
		battle.ledger.collectible_triggered["crown_of_zero"] = true
		battle.ledger.collectible_flags["crown_zero_until"] = battle.turn_number + 2
		for actor in _team_actors(battle):
			_grant_shield(battle, actor, 360, "col_crown_of_zero")
	battle._emit_event("collectible_effect_resolved", downed_id, "",
		"collectible=team_downed_reactions", {})


static func _apply_skewed_astrolabe_action(battle, event: Dictionary, action_kind: String) -> void:
	if not owns(battle, &"col_skewed_astrolabe") or bool(battle.ledger.collectible_triggered.get("skewed_astrolabe", false)):
		return
	var actor_id: String = str(event.get("actor_id", ""))
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player":
		return
	var key: String = "skewed_actions:%s:%d" % [actor_id, battle.turn_number]
	var actions: Dictionary = battle.ledger.collectible_flags.get(key, {})
	actions[action_kind] = true
	battle.ledger.collectible_flags[key] = actions
	if actions.has("move") and actions.has("attack") and actions.has("skill"):
		var limit: int = battle.ap.temporary_maximum()
		if battle.ap.current < limit:
			battle.ap.current += 1
			battle.ledger.collectible_triggered["skewed_astrolabe"] = true
			battle.ledger.collectible_flags["skewed_astrolabe_ready:%s" % actor_id] = true
			battle._emit_event("collectible_effect_resolved", actor_id, "",
				"collectible=col_skewed_astrolabe effect=temporary_ap amount=1", {"amount": 1})


static func _apply_clockwork_action(battle, event: Dictionary, action_kind: String) -> void:
	if not owns(battle, &"col_clockwork_kingdom"):
		return
	var actor_id: String = str(event.get("actor_id", ""))
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player":
		return
	var key: String = "clockwork_actions:%d:%s" % [battle.turn_number, actor_id]
	var actions: Dictionary = battle.ledger.collectible_flags.get(key, {})
	actions[action_kind] = true
	battle.ledger.collectible_flags[key] = actions
	if actions.has("move") and actions.has("attack") and actions.has("skill"):
		var count_key: String = "clockwork_count:%d" % battle.turn_number
		var count: int = int(battle.ledger.collectible_flags.get(count_key, 0))
		if count >= 1 or int(battle.ledger.collectible_flags.get("clockwork_battle_count", 0)) >= 3:
			return
		var limit: int = battle.ap.temporary_maximum()
		if battle.ap.current >= limit:
			return
		battle.ap.current += 1
		battle.ledger.collectible_flags[count_key] = count + 1
		battle.ledger.collectible_flags["clockwork_battle_count"] = int(battle.ledger.collectible_flags.get("clockwork_battle_count", 0)) + 1
		battle._emit_event("collectible_effect_resolved", actor_id, "",
			"collectible=col_clockwork_kingdom effect=temporary_ap amount=1", {"amount": 1})


static func _apply_stillwater_formation(battle) -> void:
	if not owns(battle, &"col_stillwater_formation"):
		return
	var count: int = int(battle.ledger.collectible_flags.get("stillwater_count", 0))
	if count >= 3:
		return
	for actor in _team_actors(battle):
		_grant_shield(battle, actor, 150, "col_stillwater_formation")
	battle.ledger.collectible_flags["stillwater_count"] = count + 1


static func _apply_iron_weather(battle) -> void:
	if not owns(battle, &"col_iron_weather"):
		return
	var team: Array = _team_actors(battle)
	if team.is_empty():
		return
	var any_adjacent: bool = false
	for i in range(team.size()):
		for j in range(i + 1, team.size()):
			if abs(team[i].cell.x - team[j].cell.x) + abs(team[i].cell.y - team[j].cell.y) == 1:
				any_adjacent = true
	if not any_adjacent:
		for actor in team:
			_grant_shield(battle, actor, 130, "col_iron_weather")
		return
	var visited: Dictionary = {}
	var queue: Array = [team[0].actor_id]
	visited[team[0].actor_id] = true
	while not queue.is_empty():
		var current_id: String = str(queue.pop_front())
		var current = battle.actors.get(current_id)
		for candidate in team:
			if visited.has(candidate.actor_id):
				continue
			if abs(current.cell.x - candidate.cell.x) + abs(current.cell.y - candidate.cell.y) == 1:
				visited[candidate.actor_id] = true
				queue.append(candidate.actor_id)
	if visited.size() == team.size():
		battle.ledger.collectible_flags["iron_weather_buff_turn"] = battle.turn_number


static func _apply_borrowed_sun_start(battle) -> void:
	if not owns(battle, &"col_borrowed_sun") or bool(battle.ledger.collectible_triggered.get("borrowed_sun", false)):
		return
	battle.ledger.collectible_triggered["borrowed_sun"] = true
	battle.ledger.collectible_flags["borrowed_sun_cost_pending"] = true


static func _resolve_borrowed_sun(battle) -> void:
	if not owns(battle, &"col_borrowed_sun") or battle.turn_number < 3:
		return
	if not bool(battle.ledger.collectible_flags.get("borrowed_sun_cost_pending", false)):
		return
	battle.ledger.collectible_flags["borrowed_sun_cost_pending"] = false
	for actor in _team_actors(battle):
		var cost: int = maxi(1, roundi(float(actor.max_health) * 0.10))
		var applied: int = mini(cost, maxi(0, actor.health - 1))
		actor.health -= applied
		battle.damage_taken += applied
		battle._emit_event("collectible_effect_resolved", "", actor.actor_id,
			"collectible=col_borrowed_sun effect=health_cost amount=%d" % applied, {"amount": applied})


static func _apply_black_spring_start(battle) -> void:
	if not owns(battle, &"col_black_spring") or bool(battle.ledger.collectible_triggered.get("black_spring", false)):
		return
	battle.ledger.collectible_triggered["black_spring"] = true
	for actor in _team_actors(battle):
		var heal: int = maxi(1, roundi(float(actor.max_health) * 0.06))
		HealingPipelineScript.apply(battle, actor.actor_id, heal, "", "black_spring", true)
		_grant_shield(battle, actor, 180, "col_black_spring")


static func _track_black_spring_healing(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_black_spring") or str(event.get("action_id", "")) == "black_spring":
		return
	var current: int = int(battle.ledger.collectible_flags.get("black_spring_other_healing", 0))
	battle.ledger.collectible_flags["black_spring_other_healing"] = current + int(event.get("applied", 0))


static func _apply_black_spring_cost(battle) -> void:
	if not owns(battle, &"col_black_spring"):
		return
	var holder = battle.actors.get(battle.active_character_id)
	if holder == null or holder.team != "player" or not holder.is_alive():
		return
	var healed: int = int(battle.ledger.collectible_flags.get("black_spring_other_healing", 0))
	var cost: int = mini(roundi(float(healed) * 0.25), roundi(float(holder.max_health) * 0.08))
	cost = mini(cost, maxi(0, holder.health - 1))
	if cost > 0:
		holder.health -= cost
		battle.damage_taken += cost
		battle._emit_event("collectible_effect_resolved", holder.actor_id, holder.actor_id,
			"collectible=col_black_spring effect=health_cost amount=%d" % cost, {"amount": cost})


static func _apply_disgraced_will_cost(battle) -> void:
	if not owns(battle, &"col_disgraced_will") or not bool(battle.ledger.collectible_triggered.get("disgraced_will", false)):
		return
	for actor in _team_actors(battle):
		var cost: int = maxi(1, roundi(float(actor.health) * 0.06))
		var applied: int = mini(cost, maxi(0, actor.health - 1))
		actor.health -= applied
		battle.damage_taken += applied


static func _apply_fate_spindle(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_fate_spindle") or bool(battle.ledger.collectible_triggered.get("fate_spindle", false)):
		return
	var overflow: int = maxi(0, int(event.get("scaled", 0)) - int(event.get("applied", 0)))
	if overflow <= 0:
		return
	battle.ledger.collectible_triggered["fate_spindle"] = true
	var shield_total: int = mini(360, roundi(float(overflow) * 0.50))
	var team: Array = _team_actors(battle)
	if team.is_empty():
		return
	var each: int = maxi(1, floori(float(shield_total) / float(team.size())))
	for actor in team:
		_grant_shield(battle, actor, each, "col_fate_spindle")


static func _track_scales_of_worlds(battle, event: Dictionary, category: String) -> void:
	if not owns(battle, &"col_scales_of_worlds") or bool(battle.ledger.collectible_triggered.get("scales_of_worlds", false)):
		return
	var action_id: String = str(event.get("action_id", event.get("sequence", "")))
	var key: String = "scales_of_worlds_categories"
	var categories: Dictionary = battle.ledger.collectible_flags.get(key, {})
	categories[category] = action_id
	if categories.size() >= 4 and categories.values().size() == 4:
		var unique: Dictionary = {}
		for value in categories.values():
			unique[str(value)] = true
		if unique.size() < 4:
			return
		battle.ledger.collectible_triggered["scales_of_worlds"] = true
		battle.ledger.collectible_flags["scales_of_worlds_until"] = battle.turn_number + 2


static func _track_kill_source(battle, event: Dictionary) -> void:
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target != null and target.team == "enemy" and target.is_defeated():
		battle.ledger.collectible_flags["last_kill_source"] = str(event.get("actor_id", ""))
		battle.ledger.collectible_flags["last_kill_action"] = str(event.get("action_id", ""))


static func _apply_hungry_blade_kill(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_hungry_blade"):
		return
	var source_id: String = str(battle.ledger.collectible_flags.get("last_kill_source", ""))
	var source = battle.actors.get(source_id)
	if source == null or source.team != "player":
		return
	var count: int = int(battle.ledger.collectible_flags.get("hungry_blade_kills", 0))
	if count >= 3:
		return
	var action_key: String = "%d:%s" % [battle.turn_number, str(battle.ledger.collectible_flags.get("last_kill_action", ""))]
	var used: Dictionary = battle.ledger.collectible_flags.get("hungry_blade_action_keys", {})
	if used.has(action_key):
		return
	used[action_key] = true
	battle.ledger.collectible_flags["hungry_blade_action_keys"] = used
	var cost: int = mini(80, maxi(1, roundi(float(source.max_health) * 0.03)))
	var applied: int = mini(cost, maxi(0, source.health - 1))
	source.health -= applied
	battle.ledger.collectible_flags["hungry_blade_kills"] = count + 1
	battle.damage_taken += applied
	battle._emit_event("collectible_effect_resolved", source_id, source_id,
		"collectible=col_hungry_blade effect=health_cost amount=%d" % applied, {"amount": applied})


static func _apply_myriad_shard(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_myriad_shard"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not target.is_alive():
		return
	var count: int = int(battle.ledger.collectible_flags.get("myriad_shard_count", 0))
	if count >= 2:
		return
	var statuses: Dictionary = battle.statuses._statuses_by_actor.get(target.actor_id, {})
	if statuses.size() < 2:
		return
	battle.ledger.collectible_flags["myriad_shard_count"] = count + 1
	DamagePipelineScript.apply(battle, target.actor_id, 140, "", "col_myriad_shard", "true", false)
	var adjacent: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == target.actor_id:
			continue
		if abs(candidate.cell.x - target.cell.x) + abs(candidate.cell.y - target.cell.y) == 1:
			adjacent.append(candidate)
	for index in range(mini(2, adjacent.size())):
		DamagePipelineScript.apply(battle, adjacent[index].actor_id, 140, "", "col_myriad_shard", "true", false)


static func _apply_prisoner_chain(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_prisoner_chain"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not _is_controlled(battle, target.actor_id):
		return
	var action_id: String = str(event.get("action_id", ""))
	var key: String = "prisoner_chain_action:%d:%s" % [battle.turn_number, action_id]
	if bool(battle.ledger.collectible_flags.get(key, false)):
		return
	battle.ledger.collectible_flags[key] = true
	var base: int = mini(120, floori(float(event.get("applied", 0)) * 0.25))
	if base <= 0:
		return
	var count: int = 0
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if count >= 2:
			break
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == target.actor_id:
			continue
		if abs(candidate.cell.x - target.cell.x) + abs(candidate.cell.y - target.cell.y) != 1:
			continue
		var result: Dictionary = candidate.apply_damage_with_result(base, "true")
		var applied: int = int(result.get("health_damage", 0))
		battle.damage_dealt += applied
		count += 1


static func _apply_second_shadow(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_second_shadow") or bool(battle.ledger.collectible_triggered.get("second_shadow", false)):
		return
	var target_id: String = str(event.get("target_id", ""))
	var actor_id: String = str(event.get("actor_id", ""))
	var target = battle.actors.get(target_id)
	var actor = battle.actors.get(actor_id)
	if target == null or actor == null or target.team != "enemy" or not target.is_alive() or actor.team != "player":
		return
	var detail: String = str(event.get("detail", ""))
	if detail.contains("hits=0") or detail.contains("ap=0"):
		return
	var amount: int = mini(260, maxi(1, roundi(float(actor.combat_attack()) * 0.35)))
	battle.ledger.collectible_triggered["second_shadow"] = true
	DamagePipelineScript.apply(battle, target_id, amount, actor_id, "col_second_shadow", "physical", false)


static func _apply_skewed_astrolabe_action(battle, event: Dictionary, action_kind: String) -> void:
	if not owns(battle, &"col_skewed_astrolabe") or bool(battle.ledger.collectible_triggered.get("skewed_astrolabe", false)):
		return
	var actor_id: String = str(event.get("actor_id", ""))
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player":
		return
	var key: String = "skewed_actions:%s:%d" % [actor_id, battle.turn_number]
	var actions: Dictionary = battle.ledger.collectible_flags.get(key, {})
	actions[action_kind] = true
	battle.ledger.collectible_flags[key] = actions
	if actions.has("move") and actions.has("attack") and actions.has("skill"):
		var limit: int = battle.ap.temporary_maximum()
		if battle.ap.current < limit:
			battle.ap.current += 1
			battle.ledger.collectible_triggered["skewed_astrolabe"] = true
			battle.ledger.collectible_flags["skewed_astrolabe_ready:%s" % actor_id] = true
			battle._emit_event("collectible_effect_resolved", actor_id, "",
				"collectible=col_skewed_astrolabe effect=temporary_ap amount=1", {"amount": 1})


static func _apply_clockwork_action(battle, event: Dictionary, action_kind: String) -> void:
	if not owns(battle, &"col_clockwork_kingdom"):
		return
	var actor_id: String = str(event.get("actor_id", ""))
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player":
		return
	var key: String = "clockwork_actions:%d:%s" % [battle.turn_number, actor_id]
	var actions: Dictionary = battle.ledger.collectible_flags.get(key, {})
	actions[action_kind] = true
	battle.ledger.collectible_flags[key] = actions
	if actions.has("move") and actions.has("attack") and actions.has("skill"):
		var count_key: String = "clockwork_count:%d" % battle.turn_number
		var count: int = int(battle.ledger.collectible_flags.get(count_key, 0))
		if count >= 1 or int(battle.ledger.collectible_flags.get("clockwork_battle_count", 0)) >= 3:
			return
		var limit: int = battle.ap.temporary_maximum()
		if battle.ap.current >= limit:
			return
		battle.ap.current += 1
		battle.ledger.collectible_flags[count_key] = count + 1
		battle.ledger.collectible_flags["clockwork_battle_count"] = int(battle.ledger.collectible_flags.get("clockwork_battle_count", 0)) + 1
		battle._emit_event("collectible_effect_resolved", actor_id, "",
			"collectible=col_clockwork_kingdom effect=temporary_ap amount=1", {"amount": 1})


static func _apply_stillwater_formation(battle) -> void:
	if not owns(battle, &"col_stillwater_formation"):
		return
	var count: int = int(battle.ledger.collectible_flags.get("stillwater_count", 0))
	if count >= 3:
		return
	for actor in _team_actors(battle):
		_grant_shield(battle, actor, 150, "col_stillwater_formation")
	battle.ledger.collectible_flags["stillwater_count"] = count + 1


static func _apply_iron_weather(battle) -> void:
	if not owns(battle, &"col_iron_weather"):
		return
	var team: Array = _team_actors(battle)
	if team.is_empty():
		return
	var any_adjacent: bool = false
	for i in range(team.size()):
		for j in range(i + 1, team.size()):
			if abs(team[i].cell.x - team[j].cell.x) + abs(team[i].cell.y - team[j].cell.y) == 1:
				any_adjacent = true
	if not any_adjacent:
		for actor in team:
			_grant_shield(battle, actor, 130, "col_iron_weather")
		return
	var visited: Dictionary = {}
	var queue: Array = [team[0].actor_id]
	visited[team[0].actor_id] = true
	while not queue.is_empty():
		var current_id: String = str(queue.pop_front())
		var current = battle.actors.get(current_id)
		for candidate in team:
			if visited.has(candidate.actor_id):
				continue
			if abs(current.cell.x - candidate.cell.x) + abs(current.cell.y - candidate.cell.y) == 1:
				visited[candidate.actor_id] = true
				queue.append(candidate.actor_id)
	if visited.size() == team.size():
		battle.ledger.collectible_flags["iron_weather_buff_turn"] = battle.turn_number


static func _apply_borrowed_sun_start(battle) -> void:
	if not owns(battle, &"col_borrowed_sun") or bool(battle.ledger.collectible_triggered.get("borrowed_sun", false)):
		return
	battle.ledger.collectible_triggered["borrowed_sun"] = true
	battle.ledger.collectible_flags["borrowed_sun_cost_pending"] = true


static func _resolve_borrowed_sun(battle) -> void:
	if not owns(battle, &"col_borrowed_sun") or battle.turn_number < 3:
		return
	if not bool(battle.ledger.collectible_flags.get("borrowed_sun_cost_pending", false)):
		return
	battle.ledger.collectible_flags["borrowed_sun_cost_pending"] = false
	for actor in _team_actors(battle):
		var cost: int = maxi(1, roundi(float(actor.max_health) * 0.10))
		var applied: int = mini(cost, maxi(0, actor.health - 1))
		actor.health -= applied
		battle.damage_taken += applied
		battle._emit_event("collectible_effect_resolved", "", actor.actor_id,
			"collectible=col_borrowed_sun effect=health_cost amount=%d" % applied, {"amount": applied})


static func _apply_black_spring_start(battle) -> void:
	if not owns(battle, &"col_black_spring") or bool(battle.ledger.collectible_triggered.get("black_spring", false)):
		return
	battle.ledger.collectible_triggered["black_spring"] = true
	for actor in _team_actors(battle):
		var heal: int = maxi(1, roundi(float(actor.max_health) * 0.06))
		HealingPipelineScript.apply(battle, actor.actor_id, heal, "", "black_spring", true)
		_grant_shield(battle, actor, 180, "col_black_spring")


static func _track_black_spring_healing(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_black_spring") or str(event.get("action_id", "")) == "black_spring":
		return
	var current: int = int(battle.ledger.collectible_flags.get("black_spring_other_healing", 0))
	battle.ledger.collectible_flags["black_spring_other_healing"] = current + int(event.get("applied", 0))


static func _apply_black_spring_cost(battle) -> void:
	if not owns(battle, &"col_black_spring"):
		return
	var holder = battle.actors.get(battle.active_character_id)
	if holder == null or holder.team != "player" or not holder.is_alive():
		return
	var healed: int = int(battle.ledger.collectible_flags.get("black_spring_other_healing", 0))
	var cost: int = mini(roundi(float(healed) * 0.25), roundi(float(holder.max_health) * 0.08))
	cost = mini(cost, maxi(0, holder.health - 1))
	if cost > 0:
		holder.health -= cost
		battle.damage_taken += cost
		battle._emit_event("collectible_effect_resolved", holder.actor_id, holder.actor_id,
			"collectible=col_black_spring effect=health_cost amount=%d" % cost, {"amount": cost})


static func _apply_disgraced_will_cost(battle) -> void:
	if not owns(battle, &"col_disgraced_will") or not bool(battle.ledger.collectible_triggered.get("disgraced_will", false)):
		return
	for actor in _team_actors(battle):
		var cost: int = maxi(1, roundi(float(actor.health) * 0.06))
		var applied: int = mini(cost, maxi(0, actor.health - 1))
		actor.health -= applied
		battle.damage_taken += applied


static func _apply_fate_spindle(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_fate_spindle") or bool(battle.ledger.collectible_triggered.get("fate_spindle", false)):
		return
	var overflow: int = maxi(0, int(event.get("scaled", 0)) - int(event.get("applied", 0)))
	if overflow <= 0:
		return
	battle.ledger.collectible_triggered["fate_spindle"] = true
	var shield_total: int = mini(360, roundi(float(overflow) * 0.50))
	var team: Array = _team_actors(battle)
	if team.is_empty():
		return
	var each: int = maxi(1, floori(float(shield_total) / float(team.size())))
	for actor in team:
		_grant_shield(battle, actor, each, "col_fate_spindle")


static func _track_scales_of_worlds(battle, event: Dictionary, category: String) -> void:
	if not owns(battle, &"col_scales_of_worlds") or bool(battle.ledger.collectible_triggered.get("scales_of_worlds", false)):
		return
	var action_id: String = str(event.get("action_id", event.get("sequence", "")))
	var key: String = "scales_of_worlds_categories"
	var categories: Dictionary = battle.ledger.collectible_flags.get(key, {})
	categories[category] = action_id
	if categories.size() >= 4 and categories.values().size() == 4:
		var unique: Dictionary = {}
		for value in categories.values():
			unique[str(value)] = true
		if unique.size() < 4:
			return
		battle.ledger.collectible_triggered["scales_of_worlds"] = true
		battle.ledger.collectible_flags["scales_of_worlds_until"] = battle.turn_number + 2


static func _track_kill_source(battle, event: Dictionary) -> void:
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target != null and target.team == "enemy" and target.is_defeated():
		battle.ledger.collectible_flags["last_kill_source"] = str(event.get("actor_id", ""))


static func _apply_hungry_blade_kill(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_hungry_blade"):
		return
	var source_id: String = str(battle.ledger.collectible_flags.get("last_kill_source", ""))
	var source = battle.actors.get(source_id)
	if source == null or source.team != "player":
		return
	var count: int = int(battle.ledger.collectible_flags.get("hungry_blade_kills", 0))
	if count >= 3:
		return
	var action_key: String = "%d:%s" % [battle.turn_number, source_id]
	var used: Dictionary = battle.ledger.collectible_flags.get("hungry_blade_action_keys", {})
	if used.has(action_key):
		return
	used[action_key] = true
	battle.ledger.collectible_flags["hungry_blade_action_keys"] = used
	var cost: int = mini(80, maxi(1, roundi(float(source.max_health) * 0.03)))
	var applied: int = mini(cost, maxi(0, source.health - 1))
	source.health -= applied
	battle.ledger.collectible_flags["hungry_blade_kills"] = count + 1
	battle.damage_taken += applied
	battle._emit_event("collectible_effect_resolved", source_id, source_id,
		"collectible=col_hungry_blade effect=health_cost amount=%d" % applied, {"amount": applied})


static func _apply_myriad_shard(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_myriad_shard"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not target.is_alive():
		return
	var count: int = int(battle.ledger.collectible_flags.get("myriad_shard_count", 0))
	if count >= 2:
		return
	var statuses: Dictionary = battle.statuses._statuses_by_actor.get(target.actor_id, {})
	if statuses.size() < 2:
		return
	battle.ledger.collectible_flags["myriad_shard_count"] = count + 1
	DamagePipelineScript.apply(battle, target.actor_id, 140, "", "col_myriad_shard", "true", false)
	var adjacent: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == target.actor_id:
			continue
		if abs(candidate.cell.x - target.cell.x) + abs(candidate.cell.y - target.cell.y) == 1:
			adjacent.append(candidate)
	for index in range(mini(2, adjacent.size())):
		DamagePipelineScript.apply(battle, adjacent[index].actor_id, 140, "", "col_myriad_shard", "true", false)


static func _apply_prisoner_chain(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_prisoner_chain"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not _is_controlled(battle, target.actor_id):
		return
	var action_id: String = str(event.get("action_id", ""))
	var key: String = "prisoner_chain_action:%d:%s" % [battle.turn_number, action_id]
	if bool(battle.ledger.collectible_flags.get(key, false)):
		return
	battle.ledger.collectible_flags[key] = true
	var base: int = mini(120, floori(float(event.get("applied", 0)) * 0.25))
	if base <= 0:
		return
	var count: int = 0
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if count >= 2:
			break
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == target.actor_id:
			continue
		if abs(candidate.cell.x - target.cell.x) + abs(candidate.cell.y - target.cell.y) != 1:
			continue
		var result: Dictionary = candidate.apply_damage_with_result(base, "true")
		var applied: int = int(result.get("health_damage", 0))
		battle.damage_dealt += applied
		count += 1


static func _apply_second_shadow(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_second_shadow") or bool(battle.ledger.collectible_triggered.get("second_shadow", false)):
		return
	var target_id: String = str(event.get("target_id", ""))
	var actor_id: String = str(event.get("actor_id", ""))
	var target = battle.actors.get(target_id)
	var actor = battle.actors.get(actor_id)
	if target == null or actor == null or target.team != "enemy" or not target.is_alive() or actor.team != "player":
		return
	var detail: String = str(event.get("detail", ""))
	if detail.contains("hits=0") or detail.contains("ap=0"):
		return
	var amount: int = mini(260, maxi(1, roundi(float(actor.combat_attack()) * 0.35)))
	battle.ledger.collectible_triggered["second_shadow"] = true
	DamagePipelineScript.apply(battle, target_id, amount, actor_id, "col_second_shadow", "shadow", false)


static func _apply_disgraced_will_cost(battle) -> void:
	if not owns(battle, &"col_disgraced_will") or not bool(battle.ledger.collectible_triggered.get("disgraced_will", false)):
		return
	for actor in _team_actors(battle):
		var cost: int = maxi(1, roundi(float(actor.health) * 0.06))
		var applied: int = mini(cost, maxi(0, actor.health - 1))
		actor.health -= applied
		battle.damage_taken += applied
