extends RefCounted

## Battle-side runtime for passive SpringRun collectibles.
##
## AP 上限一律读 `ap.temporary_maximum()`，不要自己用 `temporary_limit(maximum)`：
## 食物（愤怒蘑菇）会往同一个池子里加 `food_bonus`，写成 `limit` 的话，池子被食物
## 撑高之后这两处会把 +1 AP 当成"已满"直接吞掉。
## All state lives in BattleLedger so suspended fights resume without replaying a proc.

const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const CharacterDefinitionScript = preload("res://scripts/battle/character_definition.gd")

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
	if attacker != null and attacker.team == "enemy" and bool(battle.ledger.collectible_flags.get("silent_judgment_weakened:%s" % attacker.actor_id, false)):
		reduction += roundi(float(preview) * 0.30)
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
static func incoming_flat_reduction(battle, target, attacker, raw_amount: int, damage_type: String, crit_multiplier: float = 1.0, action_id: String = "", resolving_intent_id: String = "") -> int:
	var reduction: int = preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier)
	if reduction <= 0 or target == null:
		return 0
	var no_additional_reductions: Array[int] = []
	var preview: int = target.mitigated_damage(raw_amount, damage_type, 0, no_additional_reductions, crit_multiplier)
	if attacker != null and attacker.team == "enemy":
		var weakened_key: String = "silent_judgment_weakened:%s" % attacker.actor_id
		var active_key: String = "silent_judgment_active_intent:%s" % attacker.actor_id
		if bool(battle.ledger.collectible_flags.get(weakened_key, false)):
			var token: String = resolving_intent_id if not resolving_intent_id.is_empty() else action_id
			var active_token: String = str(battle.ledger.collectible_flags.get(active_key, ""))
			if active_token.is_empty() or active_token == token:
				if active_token.is_empty():
					battle.ledger.collectible_flags[active_key] = token
					battle._emit_event("collectible_effect_resolved", attacker.actor_id, target.actor_id,
						"collectible=col_silent_judgment effect=weakened_attack amount=30")
				if resolving_intent_id.is_empty():
					battle.ledger.collectible_flags.erase(weakened_key)
					battle.ledger.collectible_flags.erase(active_key)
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
			_track_outside_mirror(battle, event)
			_resolve_blood_contract_depletion(battle, event)
			_apply_last_petals(battle, event)
			_apply_copper_choir(battle, event)
			_apply_red_thread_engine(battle, event)
			_apply_skewed_astrolabe_action(battle, event, "attack")
			_apply_clockwork_action(battle, event, "attack")
			_apply_prisoner_chain(battle, event)
			_track_scales_of_worlds(battle, event, "attack")
			_track_kill_source(battle, event)
			_apply_predator_line(battle, event)
		"status_applied":
			_apply_broken_mask(battle, event)
			_apply_myriad_shard(battle, event)
			_apply_black_sun_fragment(battle, event)
		"status_expired":
			_apply_warmth_flask(battle, event)
			_track_scales_of_worlds(battle, event, "control")
		"member_downed":
			_apply_downed_collectibles(battle, event)
		"enemy_skill_interrupted":
			_apply_stopped_watch(battle, event)
			_apply_opening_theatre(battle, event)
			_apply_silent_judgment(battle, event)
		"enemy_action_resolved", "enemy_action_missed":
			_clear_silent_judgment_action(battle, event)
		"turn_ended":
			_arm_pierced_coin(battle, event)
			_settle_mirror_tax(battle)
			_expire_outside_mirror(battle, event)
			_apply_final_moment_end_turn(battle)
			_restore_final_moment_ap_cap(battle)
			_expire_endless_equation_bonus(battle)
		"player_turn_started":
			_resolve_pierced_coin(battle)
			_apply_final_moment_ap_penalty(battle)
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
			_settle_mirror_tax(battle)
			_apply_final_moment_end_turn(battle)
			_apply_moon_bandage(battle)
			_apply_black_spring_cost(battle)
			_apply_disgraced_will_cost(battle)
		"battle_defeat":
			_settle_mirror_tax(battle)
			_apply_final_moment_end_turn(battle)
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
			_apply_echo_shell(battle, event)
			_apply_skewed_astrolabe_action(battle, event, "skill")
			_apply_clockwork_action(battle, event, "skill")
			_apply_second_shadow(battle, event)
			_apply_shared_pulse(battle, event)
		"actor_defeated":
			_apply_hungry_blade_kill(battle, event)
			_apply_chain_of_marks(battle, event)
			_apply_cinder_rebirth(battle, event)
			_apply_gravity_well(battle, event)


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
	if total_healing > 0: _record_endless_equation_tag(battle, "life_reversal")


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
	if action_id.begins_with("collectible:"):
		return 1.0
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy":
		return 1.0
	var multiplier: float = 1.0
	if owns(battle, &"col_final_moment") and int(battle.ledger.collectible_flags.get("final_moment_damage_turn", -1)) == battle.turn_number:
		multiplier *= 1.25
	if owns(battle, &"col_endless_equation") and int(battle.ledger.collectible_flags.get("endless_equation_damage_bonus_turn", -1)) == battle.turn_number:
		multiplier *= 1.12
	var mirror_skill: String = str(battle.ledger.collectible_flags.get("mirror_tax_active_skill_id", ""))
	if owns(battle, &"col_mirror_tax") and bool(battle.ledger.collectible_flags.get("mirror_tax_boosted", false)) and not mirror_skill.is_empty() and (action_id == mirror_skill or action_id.contains(mirror_skill)):
		multiplier *= 1.15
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
		battle.ledger.collectible_flags.erase("chain_marks_target:%s" % target.actor_id)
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
	var previous_multiplier: float = actor.skill_non_damage_multiplier
	actor.skill_non_damage_multiplier = 1.0
	actor.grant_shield(actor.shield + amount)
	actor.skill_non_damage_multiplier = previous_multiplier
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
			_record_endless_equation_tag(battle, "rhythm_scheduling")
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
		_record_endless_equation_tag(battle, "rhythm_scheduling")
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
	battle._apply_damage(target.actor_id, 140, "", "col_myriad_shard", "true", false)
	var adjacent: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == target.actor_id:
			continue
		if abs(candidate.cell.x - target.cell.x) + abs(candidate.cell.y - target.cell.y) == 1:
			adjacent.append(candidate)
	for index in range(mini(2, adjacent.size())):
		battle._apply_damage(adjacent[index].actor_id, 140, "", "col_myriad_shard", "true", false)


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
	battle._apply_damage(target_id, amount, actor_id, "col_second_shadow", "physical", false)

## Returns whether an enemy currently carries a damage-over-time status.
## Status ids are intentionally inspected rather than hard-coded to one character:
## all sources (skills, enemy abilities and future generic status effects) share
## BattleStatusCollection's actor -> status dictionary.
static func _has_damage_over_time(battle, actor_id: String) -> bool:
	if battle == null or battle.statuses == null or actor_id.is_empty():
		return false
	var actor_statuses: Dictionary = battle.statuses._statuses_by_actor.get(actor_id, {})
	for raw_status_id in actor_statuses.keys():
		var status_id: String = String(raw_status_id).to_lower()
		if status_id.contains("burn") or status_id.contains("poison") or status_id.contains("bleed") or status_id.contains("rot") or status_id.contains("toxin") or status_id.contains("decay"):
			return true
	return false


## Ultimate-skill resonance: shield living allies other than the caster.
static func _apply_shared_pulse(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_shared_pulse"):
		return
	if not _is_ultimate_skill(battle, event):
		return
	var caster_id: String = str(event.get("actor_id", ""))
	var turn_key: String = "shared_pulse_turn:%d" % battle.turn_number
	if bool(battle.ledger.collectible_flags.get(turn_key, false)):
		return
	if int(battle.ledger.collectible_flags.get("shared_pulse_count", 0)) >= 3:
		return
	var granted: int = 0
	for ally in _team_actors(battle):
		if ally.actor_id == caster_id:
			continue
		granted += _grant_shield(battle, ally, 120, "col_shared_pulse")
	battle.ledger.collectible_flags[turn_key] = true
	battle.ledger.collectible_flags["shared_pulse_count"] = int(battle.ledger.collectible_flags.get("shared_pulse_count", 0)) + 1
	battle._emit_event("collectible_effect_resolved", caster_id, "",
		"collectible=col_shared_pulse effect=team_shield amount=%d" % granted, {"amount": granted})
	if granted > 0: _record_endless_equation_tag(battle, "team_synergy")


## Three distinct orthogonal attack directions converge on one target.
static func _apply_predator_line(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_predator_line"):
		return
	var attacker = battle.actors.get(str(event.get("actor_id", "")))
	var target = battle.actors.get(str(event.get("target_id", "")))
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy":
		return
	if str(event.get("action_id", "")).begins_with("collectible:"):
		return
	var delta: Vector2i = target.cell - attacker.cell
	if (absi(delta.x) + absi(delta.y)) <= 0:
		return
	if delta.x != 0 and delta.y != 0:
		return
	var direction := Vector2i(signi(delta.x), signi(delta.y))
	var key: String = "predator_line_dirs:%d:%s" % [battle.turn_number, target.actor_id]
	var directions: Array = battle.ledger.collectible_flags.get(key, [])
	if not directions.has(direction):
		directions.append(direction)
		battle.ledger.collectible_flags[key] = directions
	if directions.size() < 3:
		return
	var trigger_key: String = "predator_line_triggered:%d:%s" % [battle.turn_number, target.actor_id]
	if bool(battle.ledger.collectible_flags.get(trigger_key, false)):
		return
	battle.ledger.collectible_flags[trigger_key] = true
	battle._apply_damage(target.actor_id, 220, attacker.actor_id,
		"collectible:predator_line", "true", false)
	_record_endless_equation_tag(battle, "spatial_formation")
	battle._emit_event("collectible_effect_resolved", attacker.actor_id, target.actor_id,
		"collectible=col_predator_line effect=converging_strike amount=220", {"amount": 220})


## Transfer an expiring mark to the healthiest unmarked enemy, at diminishing strength.
static func _apply_chain_of_marks(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_chain_of_marks"):
		return
	if not bool(event.get("had_oathkeeper_mark", false)) and not bool(event.get("had_chain_mark", false)):
		return
	var transfers: int = int(battle.ledger.collectible_flags.get("chain_of_marks_transfers", 0))
	if transfers >= 2:
		return
	var candidates: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == str(event.get("actor_id", "")):
			continue
		if bool(battle.ledger.collectible_flags.get("chain_marks_target:%s" % candidate.actor_id, false)):
			continue
		candidates.append(candidate)
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a, b): return a.health > b.health)
	var next_target = candidates[0]
	var vulnerability: float = 0.18 if transfers == 0 else 0.10
	var mark_key: String = "chain_marks_target:%s" % next_target.actor_id
	battle.ledger.collectible_flags[mark_key] = true
	battle.ledger.collectible_flags["collectible_vulnerability:%s" % next_target.actor_id] = vulnerability
	battle.ledger.collectible_flags["chain_of_marks_transfers"] = transfers + 1
	battle._emit_event("collectible_effect_resolved", str(event.get("actor_id", "")), next_target.actor_id,
		"collectible=col_chain_of_marks effect=mark_transfer vulnerability=%.2f" % vulnerability,
		{"vulnerability": vulnerability, "transfer": transfers + 1})
	_record_endless_equation_tag(battle, "status_chain")



## Called immediately after the next enemy intent set is planned.
## A pending judgment cancels one interruptible charged action; otherwise it
## weakens that enemy's next damaging action instead.
static func on_intents_planned(battle) -> void:
	if owns(battle, &"col_silent_judgment"):
		var pending_ids: Array[String] = []
		for key in battle.ledger.collectible_flags.keys():
			var key_text: String = str(key)
			if key_text.begins_with("silent_judgment_pending:"):
				pending_ids.append(key_text.trim_prefix("silent_judgment_pending:"))
		for enemy_id in pending_ids:
			var cancelled: bool = false
			for intent in battle.intents:
				if intent.source_actor_id != enemy_id or int(intent.state) != 0:
					continue
				if intent.action_id in ["wait", "pursuit", "ward_ally", "ward_stance", "lock_on"]:
					continue
				if intent.action_id.contains("phase") or intent.action_id.contains("summon") or not intent.interruptible:
					continue
				intent.cancel("collectible_silent_judgment")
				battle.ledger.collectible_flags.erase("silent_judgment_pending:%s" % enemy_id)
				battle._emit_event("collectible_effect_resolved", "", enemy_id,
					"collectible=col_silent_judgment effect=cancel_next_empowered_intent")
				cancelled = true
				break
			if not cancelled:
				battle.ledger.collectible_flags["silent_judgment_weakened:%s" % enemy_id] = true
				battle.ledger.collectible_flags.erase("silent_judgment_pending:%s" % enemy_id)
				battle._emit_event("collectible_effect_resolved", "", enemy_id,
					"collectible=col_silent_judgment effect=weaken_next_attack amount=30")
	_resolve_endless_equation_if_ready(battle)


static func _apply_silent_judgment(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_silent_judgment"):
		return
	if bool(battle.ledger.collectible_triggered.get("silent_judgment", false)):
		return
	var enemy_id: String = str(event.get("actor_id", ""))
	var enemy = battle.actors.get(enemy_id)
	if enemy == null or enemy.team != "enemy":
		return
	battle.ledger.collectible_triggered["silent_judgment"] = true
	battle.ledger.collectible_flags["silent_judgment_pending:%s" % enemy_id] = true



static func _collectible_damage(battle, target_id: String, amount: int, source_id: String, action_id: String, damage_type: String = "true") -> void:
	if amount <= 0 or not battle.actors.has(target_id):
		return
	var was_dispatching: bool = battle.collectible_dispatching
	battle.collectible_dispatching = true
	battle._apply_damage(target_id, amount, source_id, action_id, damage_type, false)
	battle.collectible_dispatching = was_dispatching


static func _status_id_from_detail(detail: String) -> String:
	for part in detail.split(" "):
		if str(part).begins_with("status="):
			return str(part).trim_prefix("status=")
	return ""


static func _remaining_ignition_damage(battle, target, status, action_id: String = "") -> int:
	if target == null or status == null:
		return 0
	var source = battle.actors.get(status.source_actor_id)
	if source == null:
		return 0
	var ticks: int = mini(2, maxi(0, int(status.enemy_turns_remaining)))
	if action_id == "dest_lee_ignition_dot":
		ticks = maxi(0, ticks - 1)
	var multiplier: float = 0.40 if status.stacks >= 2 else 0.25
	var per_tick: int = CombatMathScript.calculate_raw_damage(source.combat_attack(), multiplier)
	var remaining: int = per_tick * ticks
	remaining -= int(battle.ledger.collectible_flags.get("black_sun_dot_reduction:%s" % target.actor_id, 0))
	return maxi(0, remaining)


static func _apply_warmth_flask(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_warmth_flask") or bool(battle.ledger.collectible_triggered.get("warmth_flask", false)):
		return
	if str(event.get("status_id", "")) != "dest_lee_ignition" or str(event.get("reason", "")) != "natural":
		return
	var target_id: String = str(event.get("target_id", ""))
	var target = battle.actors.get(target_id)
	if target == null or target.team != "enemy" or not target.is_alive():
		return
	var amount: int = mini(180, maxi(0, roundi(float(event.get("remaining_damage", 0)) * 0.50)))
	if amount <= 0:
		return
	battle.ledger.collectible_triggered["warmth_flask"] = true
	_collectible_damage(battle, target_id, amount, str(event.get("actor_id", "")), "collectible:warmth_flask")
	battle._emit_event("collectible_effect_resolved", str(event.get("actor_id", "")), target_id,
		"collectible=col_warmth_flask effect=ember_afterglow amount=%d" % amount, {"amount": amount})
	battle._check_battle_end()


static func _apply_black_sun_fragment(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_black_sun_fragment"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not target.is_alive():
		return
	if _status_id_from_detail(str(event.get("detail", ""))) == "dest_lee_ignition":
		return
	var turn_key: String = "black_sun_turn:%d" % battle.turn_number
	if bool(battle.ledger.collectible_flags.get(turn_key, false)):
		return
	var ignition = battle.statuses.get_status(target.actor_id, &"dest_lee_ignition")
	var remaining: int = _remaining_ignition_damage(battle, target, ignition)
	if remaining <= 0:
		return
	var transfer_budget: int = mini(240, roundi(float(remaining) * 0.35))
	if transfer_budget <= 0:
		return
	var adjacent: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == target.actor_id:
			continue
		if GridRulesScript.manhattan_distance(candidate.cell, target.cell) == 1:
			adjacent.append(candidate)
	adjacent.sort_custom(func(a, b): return String(a.actor_id) < String(b.actor_id))
	var transferred: int = 0
	for index in range(mini(2, adjacent.size())):
		var amount: int = mini(120, transfer_budget - transferred)
		if amount <= 0:
			break
		var secondary = adjacent[index]
		_collectible_damage(battle, secondary.actor_id, amount, ignition.source_actor_id,
			"collectible:black_sun_fragment", "magical")
		transferred += amount
	if transferred <= 0:
		return
	battle.ledger.collectible_flags[turn_key] = true
	var reduction_key: String = "black_sun_dot_reduction:%s" % target.actor_id
	battle.ledger.collectible_flags[reduction_key] = int(battle.ledger.collectible_flags.get(reduction_key, 0)) + transferred
	battle._emit_event("collectible_effect_resolved", ignition.source_actor_id, target.actor_id,
		"collectible=col_black_sun_fragment effect=dot_transfer amount=%d" % transferred,
		{"amount": transferred, "targets": mini(2, adjacent.size())})
	_record_endless_equation_tag(battle, "status_chain")
	battle._check_battle_end()


static func _apply_cinder_rebirth(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_cinder_rebirth"):
		return
	var remaining: int = maxi(0, int(event.get("dot_remaining_damage", 0)))
	if remaining <= 0:
		return
	var turn_key: String = "cinder_rebirth_turn:%d" % battle.turn_number
	if bool(battle.ledger.collectible_flags.get(turn_key, false)):
		return
	var dead_id: String = str(event.get("actor_id", ""))
	var candidates: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team == "enemy" and candidate.is_alive() and candidate.actor_id != dead_id:
			candidates.append(candidate)
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a, b): return a.health > b.health)
	var target = candidates[0]
	var amount: int = mini(240, roundi(float(remaining) * 0.40))
	if amount <= 0:
		return
	battle.ledger.collectible_flags[turn_key] = true
	_collectible_damage(battle, target.actor_id, amount, str(event.get("dot_source_actor_id", "")),
		"collectible:cinder_rebirth")
	battle._emit_event("collectible_effect_resolved", str(event.get("dot_source_actor_id", "")), target.actor_id,
		"collectible=col_cinder_rebirth effect=death_ember amount=%d" % amount, {"amount": amount})
	_record_endless_equation_tag(battle, "status_chain")
	battle._check_battle_end()



## Mirror the first successful player hit against the enemy that used a public
## damage intent in the preceding enemy phase.
static func _track_outside_mirror(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_outside_mirror") or bool(battle.ledger.collectible_triggered.get("outside_mirror", false)):
		return
	var source = battle.actors.get(str(event.get("actor_id", "")))
	var target = battle.actors.get(str(event.get("target_id", "")))
	if source == null or target == null:
		return
	if source.team == "enemy" and target.team == "player" and bool(event.get("public_intent", false)):
		if bool(battle.ledger.collectible_flags.get("outside_mirror_recorded", false)):
			return
		battle.ledger.collectible_flags["outside_mirror_recorded"] = true
		battle.ledger.collectible_flags["outside_mirror_enemy_id"] = source.actor_id
		battle.ledger.collectible_flags["outside_mirror_damage_type"] = str(event.get("damage_type", "physical"))
		battle.ledger.collectible_flags["outside_mirror_expiry_turn"] = battle.turn_number + 1
		return
	if source.team != "player" or target.team != "enemy":
		return
	if not bool(battle.ledger.collectible_flags.get("outside_mirror_recorded", false)):
		return
	if str(battle.ledger.collectible_flags.get("outside_mirror_enemy_id", "")) != target.actor_id:
		return
	if battle.turn_number > int(battle.ledger.collectible_flags.get("outside_mirror_expiry_turn", -1)):
		return
	var applied: int = int(event.get("applied", 0))
	if applied <= 0:
		return
	battle.ledger.collectible_triggered["outside_mirror"] = true
	var mirror_amount: int = mini(300, roundi(float(applied) * 0.35))
	var candidates: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team == "enemy" and candidate.is_alive() and candidate.actor_id != target.actor_id:
			candidates.append(candidate)
	candidates.sort_custom(func(a, b): return String(a.actor_id) < String(b.actor_id))
	if candidates.is_empty():
		_grant_shield(battle, target, 150, "col_outside_mirror")
	else:
		var index: int = posmod(hash("%s:%d:%d" % [target.actor_id, battle.turn_number, int(event.get("sequence", 0))]), candidates.size())
		var reflected_target = candidates[index]
		_collectible_damage(battle, reflected_target.actor_id, mirror_amount, source.actor_id,
			"collectible:outside_mirror", str(battle.ledger.collectible_flags.get("outside_mirror_damage_type", "physical")))
		battle._emit_event("collectible_effect_resolved", source.actor_id, reflected_target.actor_id,
			"collectible=col_outside_mirror effect=mirrored_hit amount=%d" % mirror_amount, {"amount": mirror_amount})
	battle.ledger.collectible_flags.erase("outside_mirror_recorded")
	battle.ledger.collectible_flags.erase("outside_mirror_enemy_id")
	battle.ledger.collectible_flags.erase("outside_mirror_damage_type")
	battle.ledger.collectible_flags.erase("outside_mirror_expiry_turn")
	battle._check_battle_end()


static func _expire_outside_mirror(battle, event: Dictionary) -> void:
	if not bool(battle.ledger.collectible_flags.get("outside_mirror_recorded", false)):
		return
	if battle.turn_number < int(battle.ledger.collectible_flags.get("outside_mirror_expiry_turn", -1)):
		return
	battle.ledger.collectible_flags.erase("outside_mirror_recorded")
	battle.ledger.collectible_flags.erase("outside_mirror_enemy_id")
	battle.ledger.collectible_flags.erase("outside_mirror_damage_type")
	battle.ledger.collectible_flags.erase("outside_mirror_expiry_turn")



## A death opens one adjacent tile; pull the nearest adjacent enemy into it.
static func _apply_gravity_well(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_gravity_well") or bool(battle.ledger.collectible_triggered.get("gravity_well", false)):
		return
	var dead_id: String = str(event.get("actor_id", ""))
	var dead_actor = battle.actors.get(dead_id)
	if dead_actor == null or dead_actor.team != "enemy":
		return
	var death_cell: Vector2i = event.get("death_cell", dead_actor.cell)
	var occupied: Dictionary = battle.get_occupied_cells()
	if occupied.has(death_cell) or battle.blocked_cells.has(death_cell):
		return
	var adjacent: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == dead_id:
			continue
		if candidate.footprint_size != Vector2i.ONE:
			continue
		if GridRulesScript.manhattan_distance(candidate.cell, death_cell) == 1:
			adjacent.append(candidate)
	if adjacent.is_empty():
		return
	adjacent.sort_custom(func(a, b): return String(a.actor_id) < String(b.actor_id))
	var pulled = adjacent[0]
	if not GridRulesScript.is_inside_bounds(death_cell, battle.grid_size):
		return
	if occupied.has(death_cell) or battle.blocked_cells.has(death_cell):
		return
	pulled.cell = death_cell
	battle.ledger.collectible_triggered["gravity_well"] = true
	battle._emit_event("actor_moved", pulled.actor_id, "", str(death_cell), {"steps": 1, "forced": true})
	battle._emit_event("collectible_effect_resolved", dead_id, pulled.actor_id,
		"collectible=col_gravity_well effect=pulled_one_cell", {"steps": 1})
	_record_endless_equation_tag(battle, "spatial_formation")



## Public action used by the skill dock. The cost is deferred until turn end.
static func activate_final_moment(battle) -> bool:
	if not owns(battle, &"col_final_moment") or battle.phase != battle.BattlePhase.PLAYER:
		return false
	if bool(battle.ledger.collectible_triggered.get("final_moment", false)):
		return false
	var caster = battle.get_active_character()
	if caster == null or not caster.is_alive():
		return false
	var before: int = battle.ap.current
	var gained: int = mini(2, maxi(0, battle.ap.temporary_maximum() - battle.ap.current))
	battle.ap.current += gained
	battle.ledger.collectible_triggered["final_moment"] = true
	battle.ledger.collectible_flags["final_moment_damage_turn"] = battle.turn_number
	battle.ledger.collectible_flags["final_moment_end_cost_turn"] = battle.turn_number
	battle._emit_event("collectible_effect_resolved", caster.actor_id, "",
		"collectible=col_final_moment effect=damage_and_ap damage=25 ap=%d" % gained,
		{"ap_gained": gained, "ap_before": before, "ap_after": battle.ap.current})
	return true


static func _apply_final_moment_end_turn(battle) -> void:
	var activation_turn: int = int(battle.ledger.collectible_flags.get("final_moment_end_cost_turn", -1))
	if activation_turn < 0 or activation_turn != battle.turn_number:
		return
	var total_loss: int = 0
	for ally in _team_actors(battle):
		var requested: int = maxi(1, roundi(float(ally.max_health) * 0.12))
		var actual: int = mini(requested, maxi(0, ally.health - 1))
		ally.health -= actual
		total_loss += actual
	battle.ledger.collectible_flags.erase("final_moment_end_cost_turn")
	battle.ledger.collectible_flags.erase("final_moment_damage_turn")
	battle.ledger.collectible_flags["final_moment_ap_penalty_pending"] = true
	battle._emit_event("collectible_effect_resolved", "", "",
		"collectible=col_final_moment effect=nonlethal_team_cost amount=%d" % total_loss,
		{"amount": total_loss})


static func _apply_final_moment_ap_penalty(battle) -> void:
	if not bool(battle.ledger.collectible_flags.get("final_moment_ap_penalty_pending", false)):
		return
	var original_max: int = battle.ap.maximum
	battle.ap.maximum = maxi(0, original_max - 1)
	battle.ap.current = mini(battle.ap.current, battle.ap.temporary_maximum())
	battle.ledger.collectible_flags["final_moment_ap_restore_max"] = original_max
	battle.ledger.collectible_flags["final_moment_ap_restore_turn"] = battle.turn_number
	battle.ledger.collectible_flags["final_moment_ap_penalty_pending"] = false
	battle._emit_event("collectible_effect_resolved", "", "",
		"collectible=col_final_moment effect=next_turn_ap_cap amount=-1")


static func _restore_final_moment_ap_cap(battle) -> void:
	var restore_turn: int = int(battle.ledger.collectible_flags.get("final_moment_ap_restore_turn", -1))
	if restore_turn != battle.turn_number:
		return
	battle.ap.maximum = int(battle.ledger.collectible_flags.get("final_moment_ap_restore_max", battle.ap.maximum))
	battle.ledger.collectible_flags.erase("final_moment_ap_restore_max")
	battle.ledger.collectible_flags.erase("final_moment_ap_restore_turn")
	battle._emit_event("collectible_effect_resolved", "", "",
		"collectible=col_final_moment effect=restore_ap_cap")



## Absolute Guard is the current ultimate with a non-damage taunt effect.
## Echo Shell copies only that status to one other living party member at half
## duration; it never repeats the ultimate's damage or its other side effects.
static func _apply_echo_shell(battle, event: Dictionary) -> void:
	if not owns(battle, &"col_echo_shell") or bool(battle.ledger.collectible_triggered.get("echo_shell", false)):
		return
	if not _is_ultimate_skill(battle, event):
		return
	var caster_id: String = str(event.get("actor_id", ""))
	var skill_id: String = _skill_id_from_detail(str(event.get("detail", "")))
	var candidates: Array = []
	var copied_status: StringName = &""
	var target_team: String = ""
	match skill_id:
		"absolute_guard":
			if not battle.statuses.has_status(caster_id, &"absolute_guard"):
				return
			copied_status = &"absolute_guard"
			target_team = "player"
			for ally in _team_actors(battle):
				if ally.actor_id != caster_id and not battle.statuses.has_status(ally.actor_id, copied_status):
					candidates.append(ally)
		"dest_lee_daybreak_ends":
			copied_status = &"dest_lee_ignition"
			target_team = "enemy"
			for actor_id in battle.actors:
				var enemy = battle.actors[actor_id]
				if enemy.team == "enemy" and enemy.is_alive() and not battle.statuses.has_status(enemy.actor_id, copied_status):
					candidates.append(enemy)
		_:
			return
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a, b): return String(a.actor_id) < String(b.actor_id))
	var index: int = posmod(hash("%s:%d:%s:echo_shell" % [caster_id, battle.turn_number, String(skill_id)]), candidates.size())
	var target = candidates[index]
	var was_dispatching: bool = battle.collectible_dispatching
	battle.collectible_dispatching = true
	battle.statuses.apply_status(copied_status, caster_id, target.actor_id, 1, 2, -1, &"", &"replace")
	var copied = battle.statuses.get_status(target.actor_id, copied_status)
	if copied != null:
		copied.enemy_turns_remaining = 1
	battle.collectible_dispatching = was_dispatching
	if copied == null:
		return
	battle.ledger.collectible_triggered["echo_shell"] = true
	battle._emit_event("collectible_effect_resolved", caster_id, target.actor_id,
		"collectible=col_echo_shell effect=copy_%s strength=50 duration=1" % String(copied_status),
		{"status_id": String(copied_status), "duration": 1, "strength": 0.5})



## Reserve the first skill's price before execution. A failed skill releases it;
## a successful skill pays only at turn end.
static func begin_mirror_tax(battle, skill_id: StringName) -> Dictionary:
	if not owns(battle, &"col_mirror_tax") or battle.phase != battle.BattlePhase.PLAYER:
		return {"started": false}
	if int(battle.ledger.collectible_flags.get("mirror_tax_used_turn", -1)) == battle.turn_number:
		return {"started": false}
	var caster = battle.get_active_character()
	if caster == null or not caster.is_alive():
		return {"started": false}
	var flags: Dictionary = battle.ledger.collectible_flags
	var cost_type: String = ""
	var cost_amount: int = 0
	if int(flags.get("mirror_tax_coins", 0)) >= 12:
		cost_type = "coins"
		cost_amount = 12
	elif caster.health > 60:
		cost_type = "health"
		cost_amount = 60
	flags["mirror_tax_reservation_type"] = cost_type
	flags["mirror_tax_reservation_amount"] = cost_amount
	flags["mirror_tax_reservation_actor"] = caster.actor_id
	flags["mirror_tax_active_skill_id"] = String(skill_id)
	flags["mirror_tax_boosted"] = not cost_type.is_empty()
	var previous_multipliers: Dictionary = {}
	if not cost_type.is_empty():
		for actor_id in battle.actors:
			var actor = battle.actors[actor_id]
			previous_multipliers[String(actor_id)] = actor.skill_non_damage_multiplier
			actor.skill_non_damage_multiplier *= 1.25
	flags["mirror_tax_previous_actor_multipliers"] = previous_multipliers
	return {"started": true, "boosted": not cost_type.is_empty(), "skill_id": String(skill_id)}


static func finish_mirror_tax(battle, context: Dictionary, succeeded: bool) -> void:
	if not bool(context.get("started", false)):
		return
	var flags: Dictionary = battle.ledger.collectible_flags
	var previous: Dictionary = flags.get("mirror_tax_previous_actor_multipliers", {})
	for actor_id in previous:
		var actor = battle.actors.get(String(actor_id))
		if actor != null:
			actor.skill_non_damage_multiplier = float(previous[actor_id])
	flags.erase("mirror_tax_previous_actor_multipliers")
	flags.erase("mirror_tax_active_skill_id")
	flags.erase("mirror_tax_boosted")
	if succeeded:
		flags["mirror_tax_used_turn"] = battle.turn_number
		var cost_type: String = str(flags.get("mirror_tax_reservation_type", ""))
		var cost_amount: int = int(flags.get("mirror_tax_reservation_amount", 0))
		if not cost_type.is_empty() and cost_amount > 0:
			flags["mirror_tax_pending_cost_type"] = cost_type
			flags["mirror_tax_pending_cost_amount"] = cost_amount
			flags["mirror_tax_pending_cost_actor"] = str(flags.get("mirror_tax_reservation_actor", ""))
			flags["mirror_tax_pending_cost_turn"] = battle.turn_number
		else:
			flags.erase("mirror_tax_reservation_type")
			flags.erase("mirror_tax_reservation_amount")
			flags.erase("mirror_tax_reservation_actor")
		if battle.phase == battle.BattlePhase.FINISHED:
			_settle_mirror_tax(battle)
	else:
		flags.erase("mirror_tax_reservation_type")
		flags.erase("mirror_tax_reservation_amount")
		flags.erase("mirror_tax_reservation_actor")


static func _settle_mirror_tax(battle) -> void:
	var pending_turn: int = int(battle.ledger.collectible_flags.get("mirror_tax_pending_cost_turn", -1))
	if pending_turn != battle.turn_number:
		return
	var flags: Dictionary = battle.ledger.collectible_flags
	var cost_type: String = str(flags.get("mirror_tax_pending_cost_type", ""))
	var amount: int = int(flags.get("mirror_tax_pending_cost_amount", 0))
	var actor_id: String = str(flags.get("mirror_tax_pending_cost_actor", ""))
	if cost_type == "coins":
		flags["mirror_tax_coins"] = maxi(0, int(flags.get("mirror_tax_coins", 0)) - amount)
	elif cost_type == "health":
		var caster = battle.actors.get(actor_id)
		if caster != null and caster.is_alive():
			caster.health = maxi(1, caster.health - amount)
	flags.erase("mirror_tax_pending_cost_type")
	flags.erase("mirror_tax_pending_cost_amount")
	flags.erase("mirror_tax_pending_cost_actor")
	flags.erase("mirror_tax_pending_cost_turn")
	flags.erase("mirror_tax_reservation_type")
	flags.erase("mirror_tax_reservation_amount")
	flags.erase("mirror_tax_reservation_actor")
	battle._emit_event("collectible_effect_resolved", actor_id, "",
		"collectible=col_mirror_tax effect=paid_%s amount=%d" % [cost_type, amount],
		{"cost_type": cost_type, "amount": amount})
	if amount > 0: _record_endless_equation_tag(battle, "cost_exchange")



## Endless Equation records distinct mechanism families as their effects really
## occur. Three different tags resolve once per battle, in first-trigger order.
static func _record_endless_equation_tag(battle, tag: String) -> void:
	if not owns(battle, &"col_endless_equation") or bool(battle.ledger.collectible_triggered.get("endless_equation", false)):
		return
	var was_dispatching: bool = battle.collectible_dispatching
	battle.collectible_dispatching = true
	var tags: Array = battle.ledger.collectible_flags.get("endless_equation_tags", [])
	if not tags.has(tag):
		tags.append(tag)
		battle.ledger.collectible_flags["endless_equation_tags"] = tags
	if tags.size() >= 3:
		_resolve_endless_equation(battle, tags.slice(0, 3))
	battle.collectible_dispatching = was_dispatching


static func _resolve_endless_equation_if_ready(battle) -> void:
	if not owns(battle, &"col_endless_equation") or bool(battle.ledger.collectible_triggered.get("endless_equation", false)):
		return
	var tags: Array = battle.ledger.collectible_flags.get("endless_equation_tags", [])
	if tags.size() >= 3:
		_resolve_endless_equation(battle, tags.slice(0, 3))


static func _resolve_endless_equation(battle, tags: Array) -> void:
	if bool(battle.ledger.collectible_triggered.get("endless_equation", false)):
		return
	battle.ledger.collectible_triggered["endless_equation"] = true
	battle.ledger.collectible_flags["endless_equation_resolved_tags"] = tags.duplicate()
	var was_dispatching: bool = battle.collectible_dispatching
	battle.collectible_dispatching = true
	var previous_multipliers: Dictionary = {}
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		previous_multipliers[String(actor_id)] = actor.skill_non_damage_multiplier
		actor.skill_non_damage_multiplier = 1.0
	for raw_tag in tags:
		match str(raw_tag):
			"cost_exchange":
				for ally in _team_actors(battle):
					_grant_shield(battle, ally, 240, "col_endless_equation")
			"rhythm_scheduling":
				if battle.ap.current < battle.ap.temporary_maximum():
					battle.ap.current += 1
			"status_chain":
				var target = _enemy_with_most_negative_statuses(battle)
				if target != null:
					var source_id: String = battle.active_character_id
					if source_id.is_empty() or battle.actors.get(source_id) == null:
						var allies: Array = _team_actors(battle)
						if not allies.is_empty(): source_id = allies[0].actor_id
					_collectible_damage(battle, target.actor_id, 220, source_id, "collectible:endless_equation", "true")
			"spatial_formation":
				battle.ledger.collectible_flags["endless_equation_damage_bonus_turn"] = battle.turn_number + 1
			"life_reversal":
				for ally in _team_actors(battle):
					var requested: int = mini(100, maxi(1, roundi(float(ally.max_health) * 0.05)))
					ally.health = mini(ally.max_health, ally.health + requested)
			"exploration_fate":
				battle.ledger.collectible_flags["mirror_tax_coins"] = int(battle.ledger.collectible_flags.get("mirror_tax_coins", 0)) + 60
			"team_synergy":
				for ally in _team_actors(battle):
					_grant_shield(battle, ally, 160, "col_endless_equation")
			_:
				continue
	for actor_id in previous_multipliers:
		var actor = battle.actors.get(String(actor_id))
		if actor != null:
			actor.skill_non_damage_multiplier = float(previous_multipliers[actor_id])
	battle.collectible_dispatching = was_dispatching
	battle._emit_event("collectible_effect_resolved", "", "",
		"collectible=col_endless_equation effect=three_tags tags=%s" % str(tags),
		{"tags": tags.duplicate()})
	battle._check_battle_end()


static func _enemy_with_most_negative_statuses(battle):
	var candidates: Array = []
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		if actor.team != "enemy" or not actor.is_alive():
			continue
		var statuses: Dictionary = battle.statuses._statuses_by_actor.get(actor.actor_id, {})
		var negative_count: int = 0
		for raw_status_id in statuses.keys():
			var status_id: String = String(raw_status_id).to_lower()
			if status_id.contains("burn") or status_id.contains("poison") or status_id.contains("bleed") or status_id.contains("stun") or status_id.contains("slow") or status_id.contains("root") or status_id.contains("mark") or status_id.contains("vulnerable") or status_id.contains("ignition") or status_id.contains("weaken") or status_id.contains("rot"):
				negative_count += 1
		if negative_count > 0:
			candidates.append({"actor": actor, "count": negative_count})
	if candidates.is_empty():
		return null
	candidates.sort_custom(func(a, b): return int(a["count"]) > int(b["count"]))
	return candidates[0]["actor"]


static func _expire_endless_equation_bonus(battle) -> void:
	if int(battle.ledger.collectible_flags.get("endless_equation_damage_bonus_turn", -1)) == battle.turn_number:
		battle.ledger.collectible_flags.erase("endless_equation_damage_bonus_turn")



static func _clear_silent_judgment_action(battle, event: Dictionary) -> void:
	var enemy_id: String = str(event.get("actor_id", ""))
	if enemy_id.is_empty():
		return
	var active_key: String = "silent_judgment_active_intent:%s" % enemy_id
	if not battle.ledger.collectible_flags.has(active_key):
		return
	battle.ledger.collectible_flags.erase("silent_judgment_weakened:%s" % enemy_id)
	battle.ledger.collectible_flags.erase(active_key)



static func _skill_id_from_detail(detail: String) -> StringName:
	for part in detail.split(" "):
		if str(part).begins_with("skill="):
			return StringName(str(part).trim_prefix("skill="))
	return &""


static func _is_ultimate_skill(battle, event: Dictionary) -> bool:
	var caster = battle.actors.get(str(event.get("actor_id", "")))
	if caster == null or caster.team != "player":
		return false
	var sheet = CharacterCatalogScript.get_definition(String(caster.character_id))
	if sheet == null:
		return false
	var ultimate_id: StringName = sheet.skill_id_for_slot(CharacterDefinitionScript.SLOT_ULTIMATE)
	return ultimate_id != &"" and _skill_id_from_detail(str(event.get("detail", ""))) == ultimate_id
