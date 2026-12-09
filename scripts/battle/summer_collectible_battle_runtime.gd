extends RefCounted

## Runtime hooks for the 25 Summer-exclusive passive collectibles.
## All per-battle budgets live in BattleLedger, so a suspended fight cannot replay
## a proc. Run-level rewards are handled by SpringBattleBridge at settlement.

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const IntentScript = preload("res://scripts/battle/battle_intent.gd")

const SUPPORTED_RULE_IDS: Array[String] = [
	"summer_sun_scythe", "summer_cicada_coin", "summer_molt_charm", "summer_bee_mark",
	"summer_aftershock_shard", "summer_vine_finger", "summer_ripe_pit", "summer_rotleaf_pouch",
	"summer_amber", "summer_mantis_bone", "summer_mycelium_vial", "summer_solar_leaf",
	"summer_thunder_heart", "summer_many_branch_crown", "summer_reverse_molt_cocoon",
	"summer_parasitic_seed", "summer_blooming_rotfruit", "summer_mantis_shadow",
	"summer_thousand_thread_net", "summer_sunbee_hive", "summer_abundance_core",
	"summer_reversed_sun", "summer_thousand_gaze", "summer_mushroom_heart",
	"summer_thousand_eye_fragment",
]

static func supports_rule(rule_id: String) -> bool:
	return SUPPORTED_RULE_IDS.has(rule_id)

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")

static func _is_dot_damage_type(damage_type: String) -> bool:
	return damage_type in ["burn", "poison", "bleed", "rot", "toxin", "decay", "dest_lee_ignition"]


static func _owns(battle, id: String) -> bool:
	return Shared.owns(battle, StringName("col_summer_" + id))


static func _team(battle) -> Array:
	return Shared._team_actors(battle)


static func _enemies(battle) -> Array:
	var result: Array = []
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		if actor.team == "enemy" and actor.is_alive():
			result.append(actor)
	return result


static func _emit(battle, id: String, actor_id: String = "", target_id: String = "", amount: int = 0, effect: String = "trigger") -> void:
	battle._emit_event("collectible_effect_resolved", actor_id, target_id,
		"collectible=col_summer_%s effect=%s amount=%d" % [id, effect, amount], {"amount": amount})


static func _damage(battle, target, amount: int, source_id: String, id: String) -> void:
	if target == null or not target.is_alive() or amount <= 0:
		return
	Shared._collectible_damage(battle, target.actor_id, amount, source_id, "collectible:summer_" + id)
	_emit(battle, id, source_id, target.actor_id, amount, "bonus_damage")
	battle._check_battle_end()


static func _heal(battle, actor, amount: int, id: String) -> int:
	if actor == null or not actor.is_alive() or amount <= 0:
		return 0
	var result: Dictionary = HealingPipelineScript.apply(battle, actor.actor_id, amount, "", "summer_" + id, true)
	var healed: int = int(result.get("healing", 0))
	if healed > 0:
		_emit(battle, id, "", actor.actor_id, healed, "healing")
	return healed


static func _shield_team(battle, amount: int, id: String) -> int:
	var total := 0
	for actor in _team(battle):
		total += Shared._grant_shield(battle, actor, amount, "col_summer_" + id)
	return total


static func _active_or_healthiest(battle):
	var active = battle.actors.get(str(battle.active_character_id))
	if active != null and active.team == "player" and active.is_alive():
		return active
	var team := _team(battle)
	if team.is_empty():
		return null
	team.sort_custom(func(a, b): return float(a.health) / maxf(1.0, float(a.max_health)) < float(b.health) / maxf(1.0, float(b.max_health)))
	return team[0]


static func _finish_enemy_intents(battle) -> bool:
	if battle.intents.is_empty():
		return false
	for intent in battle.intents:
		if int(intent.state) == IntentScript.IntentState.ACTIVE:
			return false
	return true


static func _party_avoided_all_intents(battle) -> bool:
	var team := _team(battle)
	if team.is_empty():
		return false
	var has_damage_intent := false
	for intent in battle.intents:
		if intent.damage <= 0 or int(intent.state) == IntentScript.IntentState.CANCELED:
			continue
		has_damage_intent = true
		for actor in team:
			if intent.hazard_cells.has(actor.cell):
				return false
			match int(intent.target_mode):
				IntentScript.TargetMode.ACTOR_LOCKED:
					if intent.target_actor_id == actor.actor_id:
						return false
				IntentScript.TargetMode.TILE_LOCKED:
					if intent.target_cell == actor.cell:
						return false
				IntentScript.TargetMode.AREA_LOCKED:
					if intent.affected_cells.has(actor.cell):
						return false
	return has_damage_intent


static func _resolve_party_dodge_synergies(battle) -> void:
	if not _party_avoided_all_intents(battle):
		return
	if _owns(battle, "cicada_coin") and not bool(battle.ledger.collectible_triggered.get("summer_cicada_coin", false)):
		battle.ledger.collectible_triggered["summer_cicada_coin"] = true
		var holder = _active_or_healthiest(battle)
		if holder != null:
			var granted := Shared._grant_shield(battle, holder, 140, "col_summer_cicada_coin")
			_emit(battle, "cicada_coin", "", holder.actor_id, granted, "evade_shield")
	if _owns(battle, "thousand_gaze") and not bool(battle.ledger.collectible_triggered.get("summer_thousand_gaze", false)):
		battle.ledger.collectible_triggered["summer_thousand_gaze"] = true
		battle.ledger.collectible_flags["summer_thousand_gaze_from"] = battle.turn_number + 1
		battle.ledger.collectible_flags["summer_thousand_gaze_until"] = battle.turn_number + 1
		_emit(battle, "thousand_gaze", "", "", 15, "enemy_vulnerability")


static func _resolve_intent_synergies(battle) -> void:
	if not _finish_enemy_intents(battle):
		return
	var all_canceled: bool = not battle.intents.is_empty()
	for intent in battle.intents:
		if int(intent.state) != IntentScript.IntentState.CANCELED:
			all_canceled = false
			break
	if all_canceled and _owns(battle, "reversed_sun") and not bool(battle.ledger.collectible_triggered.get("summer_reversed_sun", false)):
		var limit: int = battle.ap.temporary_maximum()
		if battle.ap.current < limit:
			battle.ledger.collectible_triggered["summer_reversed_sun"] = true
			battle.ap.current += 1
			battle.ledger.collectible_flags["summer_reversed_sun_turn"] = battle.turn_number
			_emit(battle, "reversed_sun", "", "", 1, "temporary_ap_and_damage")
	_resolve_party_dodge_synergies(battle)


static func on_intents_planned(battle) -> void:
	# Vine Finger slows the next planned reposition by one cell. Because this
	# edits the shared intent snapshot before telegraphing, the preview and
	# resolver consume the exact same shortened path. If the next action does
	# not move, the pending 8% attack reduction is consumed on its next hit.
	for intent in battle.intents:
		var key := "summer_vine_weaken:" + str(intent.source_actor_id)
		if not bool(battle.ledger.collectible_flags.get(key, false)):
			continue
		if not intent.move_path.is_empty():
			intent.move_path.pop_back()
			battle.ledger.collectible_flags.erase(key)
			_emit(battle, "vine_finger", "", str(intent.source_actor_id), 1, "next_move_reduced")
			break


static func on_event(battle, event: Dictionary) -> void:
	if battle == null or battle.run_state == null:
		return
	var kind := str(event.get("type", ""))
	var actor_id := str(event.get("actor_id", ""))
	var target_id := str(event.get("target_id", ""))
	match kind:
		"battle_started":
			if _owns(battle, "molt_charm") and not bool(battle.ledger.collectible_triggered.get("summer_molt_charm", false)):
				battle.ledger.collectible_triggered["summer_molt_charm"] = true
				_shield_team(battle, 70, "molt_charm")
				var holder = _active_or_healthiest(battle)
				if holder != null:
					Shared._grant_shield(battle, holder, 90, "col_summer_molt_charm")
			if _owns(battle, "abundance_core") and not bool(battle.ledger.collectible_triggered.get("summer_abundance_core", false)):
				battle.ledger.collectible_triggered["summer_abundance_core"] = true
				_shield_team(battle, 160, "abundance_core")
		"actor_moved":
			var mover = battle.actors.get(actor_id)
			if mover != null and mover.team == "player":
				battle.ledger.collectible_flags["summer_moved_turn:" + actor_id] = battle.turn_number
				if int(event.get("steps", 0)) >= 1 and _owns(battle, "sun_scythe"):
					var count := int(battle.ledger.collectible_flags.get("summer_sun_scythe_count", 0))
					var turn_key := "summer_sun_scythe_turn:" + str(battle.turn_number)
					if count < 3 and not bool(battle.ledger.collectible_flags.get(turn_key, false)):
						battle.ledger.collectible_flags["summer_sun_scythe_ready:" + actor_id] = true
						battle.ledger.collectible_flags["summer_sun_scythe_ready_turn:" + actor_id] = battle.turn_number
						battle.ledger.collectible_flags[turn_key] = true
				if int(event.get("steps", 0)) >= 2 and _owns(battle, "mantis_shadow"):
					var count := int(battle.ledger.collectible_flags.get("summer_mantis_shadow_count", 0))
					if count < 2:
						battle.ledger.collectible_flags["summer_mantis_shadow_ready:" + actor_id] = true
						battle.ledger.collectible_flags["summer_mantis_shadow_ready_turn:" + actor_id] = battle.turn_number
				_resolve_party_dodge_synergies(battle)
		"damage_applied":
			var attacker = battle.actors.get(actor_id)
			var target = battle.actors.get(target_id)
			var action_id := str(event.get("action_id", ""))
			if attacker != null and target != null and attacker.team == "player" and target.team == "enemy" and not action_id.begins_with("collectible:") and not _is_dot_damage_type(str(event.get("damage_type", ""))):
				_track_player_hit(battle, attacker, target, event)
				if _owns(battle, "abundance_core"):
					battle.ledger.collectible_flags["summer_abundance_attack_turn"] = battle.turn_number
					_resolve_abundance(battle)
			if target != null and target.team == "player" and target.is_alive():
				_on_player_damaged(battle, target)
		"skill_resolved":
			_on_skill_resolved(battle, actor_id, event)
			if _owns(battle, "abundance_core"):
				battle.ledger.collectible_flags["summer_abundance_skill_turn"] = battle.turn_number
		"healing_applied":
			if _owns(battle, "abundance_core") and int(event.get("applied", 0)) > 0:
				battle.ledger.collectible_flags["summer_abundance_heal_turn"] = battle.turn_number
				_resolve_abundance(battle)
		"enemy_skill_interrupted":
			var interrupted = battle.actors.get(actor_id)
			if interrupted != null and interrupted.team == "enemy":
				if _owns(battle, "vine_finger") and not bool(battle.ledger.collectible_triggered.get("summer_vine_finger", false)):
					battle.ledger.collectible_triggered["summer_vine_finger"] = true
					battle.ledger.collectible_flags["summer_vine_weaken:" + actor_id] = true
					_emit(battle, "vine_finger", "", actor_id, 8, "next_attack_weaken")
				if _owns(battle, "thousand_thread_net") and interrupted.tier >= 1 and not bool(battle.ledger.collectible_triggered.get("summer_thousand_thread_net", false)):
					var others: Array = _enemies(battle).filter(func(enemy): return enemy.actor_id != actor_id)
					if not others.is_empty():
						battle.ledger.collectible_triggered["summer_thousand_thread_net"] = true
						for enemy in others:
							battle.ledger.collectible_flags["summer_thread_net_ready:" + enemy.actor_id] = true
						_emit(battle, "thousand_thread_net", "", actor_id, 10, "other_enemies_weakened")
				if _owns(battle, "abundance_core"):
					battle.ledger.collectible_flags["summer_abundance_interrupt_turn"] = battle.turn_number
				_resolve_abundance(battle)
				# All-canceled intent sets are complete during the player's turn,
				# so Reversed Sun must award AP before the turn handoff.
				_resolve_intent_synergies(battle)
				_resolve_party_dodge_synergies(battle)
				var interrupted_mark_key := "summer_parasitic_mark:" + actor_id
				if bool(battle.ledger.collectible_flags.get(interrupted_mark_key, false)):
					battle.ledger.collectible_flags["summer_parasitic_marked_count"] = maxi(0, int(battle.ledger.collectible_flags.get("summer_parasitic_marked_count", 0)) - 1)
					battle.ledger.collectible_flags.erase(interrupted_mark_key)
					battle.ledger.collectible_flags.erase("summer_parasitic_hits:" + actor_id)
					battle.ledger.collectible_flags.erase("summer_parasitic_vulnerability:" + actor_id)
		"enemy_action_resolved", "enemy_action_missed":
			_resolve_intent_synergies(battle)
			if _owns(battle, "parasitic_seed"):
				var mark_key := "summer_parasitic_mark:" + actor_id
				if bool(battle.ledger.collectible_flags.get(mark_key, false)):
					battle.ledger.collectible_flags["summer_parasitic_marked_count"] = maxi(0, int(battle.ledger.collectible_flags.get("summer_parasitic_marked_count", 0)) - 1)
				battle.ledger.collectible_flags.erase("summer_parasitic_hits:" + actor_id)
				battle.ledger.collectible_flags.erase("collectible_vulnerability:" + actor_id)
				battle.ledger.collectible_flags.erase("summer_parasitic_vulnerability:" + actor_id)
				battle.ledger.collectible_flags.erase(mark_key)
		"actor_defeated":
			_on_enemy_defeated(battle, actor_id)
			_resolve_intent_synergies(battle)
			_resolve_party_dodge_synergies(battle)
		"player_turn_started":
			_on_player_turn_started(battle)
		"turn_ended":
			_on_player_turn_ended(battle)
		"battle_victory":
			_on_battle_victory(battle)
		"summer_boss_phase_changed":
			_on_summer_boss_phase_changed(battle, actor_id, event)


static func _track_player_hit(battle, attacker, target, event: Dictionary) -> void:
	var action_id := str(event.get("action_id", ""))
	var turn: int = int(battle.turn_number)
	var track_skill_rules := _owns(battle, "thunder_heart") or _owns(battle, "sunbee_hive")
	if track_skill_rules and not action_id.is_empty():
		battle.ledger.collectible_flags["summer_skill_damage:" + attacker.actor_id + ":" + action_id] = true
	if _owns(battle, "bee_mark"):
		var target_key: String = "summer_bee_mark:" + str(target.actor_id)
		var pending_key: String = "summer_bee_mark_pending:" + str(target.actor_id)
		if bool(battle.ledger.collectible_flags.get(pending_key, false)):
			_damage(battle, target, 80, attacker.actor_id, "bee_mark")
			battle.ledger.collectible_flags.erase(pending_key)
		elif not bool(battle.ledger.collectible_flags.get(target_key, false)):
			var count_key := "summer_bee_mark_count:" + str(turn)
			var used_key: String = "summer_bee_mark_used:" + str(target.actor_id)
			var count := int(battle.ledger.collectible_flags.get(count_key, 0))
			if count < 3 and not bool(battle.ledger.collectible_flags.get(used_key, false)):
				battle.ledger.collectible_flags[target_key] = true
				battle.ledger.collectible_flags[pending_key] = true
				battle.ledger.collectible_flags[used_key] = true
				battle.ledger.collectible_flags[count_key] = count + 1
	# One AoE action touching two enemies creates one follow-up on the lowest-health
	# other target. Each action can resolve once and each turn is capped at one.
	if _owns(battle, "aftershock_shard"):
		var key := "summer_aftershock_targets:%d:%s:%s" % [turn, attacker.actor_id, action_id]
		var targets: Array = battle.ledger.collectible_flags.get(key, [])
		if not targets.has(target.actor_id):
			targets.append(target.actor_id)
			battle.ledger.collectible_flags[key] = targets
		var used_turn := "summer_aftershock_turn:%d" % turn
		var used_total := int(battle.ledger.collectible_flags.get("summer_aftershock_count", 0))
		if targets.size() >= 2 and not bool(battle.ledger.collectible_flags.get(used_turn, false)) and used_total < 3:
			var candidates: Array = []
			for id in targets:
				var candidate = battle.actors.get(str(id))
				if candidate != null and candidate.is_alive() and candidate.actor_id != target.actor_id:
					candidates.append(candidate)
			if not candidates.is_empty():
				candidates.sort_custom(func(a, b): return float(a.health) / maxf(1.0, float(a.max_health)) < float(b.health) / maxf(1.0, float(b.max_health)))
				battle.ledger.collectible_flags[used_turn] = true
				battle.ledger.collectible_flags["summer_aftershock_count"] = used_total + 1
				_damage(battle, candidates[0], 65, attacker.actor_id, "aftershock_shard")
	# Third direct hit on one target arms a short-lived parasitic vulnerability.
	if _owns(battle, "parasitic_seed") and not bool(battle.ledger.collectible_flags.get("summer_parasitic_mark:" + target.actor_id, false)) and not bool(battle.ledger.collectible_flags.get("summer_parasitic_used:" + target.actor_id, false)):
		var hit_key: String = "summer_parasitic_hits:" + str(target.actor_id)
		var hits := int(battle.ledger.collectible_flags.get(hit_key, 0)) + 1
		battle.ledger.collectible_flags[hit_key] = hits
		if hits >= 3:
			var marked := int(battle.ledger.collectible_flags.get("summer_parasitic_marked_count", 0))
			if marked < 2:
				battle.ledger.collectible_flags["summer_parasitic_mark:" + target.actor_id] = true
				battle.ledger.collectible_flags["summer_parasitic_used:" + target.actor_id] = true
				battle.ledger.collectible_flags["summer_parasitic_marked_count"] = marked + 1
				battle.ledger.collectible_flags["summer_parasitic_vulnerability:" + target.actor_id] = true
				_emit(battle, "parasitic_seed", attacker.actor_id, target.actor_id, 10, "vulnerability_mark")
	# Sunbee Hive counts distinct targets struck by one skill; the skill-resolved
	# event applies the reward after all individual damage events have arrived.
	if track_skill_rules and not action_id.is_empty():
		var skill_targets_key: String = "summer_skill_targets:" + str(attacker.actor_id) + ":" + action_id
		var skill_targets: Array = battle.ledger.collectible_flags.get(skill_targets_key, [])
		if not skill_targets.has(target.actor_id):
			skill_targets.append(target.actor_id)
			battle.ledger.collectible_flags[skill_targets_key] = skill_targets
	if _owns(battle, "sunbee_hive") and not action_id.is_empty():
		var hive_key: String = "summer_hive_targets:" + str(attacker.actor_id) + ":" + action_id
		var hive_targets: Array = battle.ledger.collectible_flags.get(hive_key, [])
		if not hive_targets.has(target.actor_id):
			hive_targets.append(target.actor_id)
			battle.ledger.collectible_flags[hive_key] = hive_targets


static func _on_player_damaged(battle, target) -> void:
	var ratio := float(target.health) / maxf(1.0, float(target.max_health))
	if _owns(battle, "amber") and ratio < 0.35 and not bool(battle.ledger.collectible_triggered.get("summer_amber", false)):
		battle.ledger.collectible_triggered["summer_amber"] = true
		var granted := _shield_team(battle, 110, "amber")
		_emit(battle, "amber", "", target.actor_id, granted, "low_health_team_shield")
	if _owns(battle, "reverse_molt_cocoon") and ratio < 0.30 and not bool(battle.ledger.collectible_triggered.get("summer_reverse_molt_cocoon", false)):
		battle.ledger.collectible_triggered["summer_reverse_molt_cocoon"] = true
		var healed := _heal(battle, target, mini(180, roundi(float(target.max_health) * 0.12)), "reverse_molt_cocoon")
		var shield := Shared._grant_shield(battle, target, 180, "col_summer_reverse_molt_cocoon")
		_emit(battle, "reverse_molt_cocoon", "", target.actor_id, healed + shield, "threshold_reversal")


static func _on_skill_resolved(battle, actor_id: String, event: Dictionary) -> void:
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player":
		return
	var skill_id := str(event.get("action_id", ""))
	if skill_id.is_empty():
		skill_id = str(event.get("detail", "")).split(" ")[0].trim_prefix("skill=")
	var skill_damage_key: String = "summer_skill_damage:" + actor_id + ":" + skill_id
	if not bool(battle.ledger.collectible_flags.get(skill_damage_key, false)):
		return
	var target_key: String = "summer_skill_targets:" + actor_id + ":" + skill_id
	var hive_key: String = "summer_hive_targets:" + actor_id + ":" + skill_id
	if not actor.is_alive():
		battle.ledger.collectible_flags.erase(skill_damage_key)
		battle.ledger.collectible_flags.erase(target_key)
		battle.ledger.collectible_flags.erase(hive_key)
		return
	battle.ledger.collectible_flags.erase(skill_damage_key)
	var skill_targets: Array = battle.ledger.collectible_flags.get(target_key, [])
	if _owns(battle, "thunder_heart"):
		var key := "summer_thunder_heart_turn:%d:%s" % [battle.turn_number, actor_id]
		if not bool(battle.ledger.collectible_flags.get(key, false)) and int(battle.ledger.collectible_flags.get("summer_thunder_heart_count", 0)) < 3:
			var candidates := _enemies(battle)
			candidates = candidates.filter(func(candidate): return not skill_targets.has(candidate.actor_id))
			candidates.sort_custom(func(a, b): return GridRulesScript.manhattan_distance(actor.cell, a.cell) < GridRulesScript.manhattan_distance(actor.cell, b.cell))
			if not candidates.is_empty():
				battle.ledger.collectible_flags[key] = true
				battle.ledger.collectible_flags["summer_thunder_heart_count"] = int(battle.ledger.collectible_flags.get("summer_thunder_heart_count", 0)) + 1
				_damage(battle, candidates[0], 120, actor_id, "thunder_heart")
	if _owns(battle, "sunbee_hive") and int(battle.ledger.collectible_flags.get("summer_sunbee_hive_count", 0)) < 2:
		var targets: Array = battle.ledger.collectible_flags.get(hive_key, [])
		if targets.size() >= 3:
			battle.ledger.collectible_flags["summer_sunbee_hive_count"] = int(battle.ledger.collectible_flags.get("summer_sunbee_hive_count", 0)) + 1
			for target_id in targets:
				var target = battle.actors.get(str(target_id))
				if target != null and target.is_alive():
					_damage(battle, target, 55, actor_id, "sunbee_hive")
			_emit(battle, "sunbee_hive", actor_id, "", targets.size(), "multi_target_pulse")
	battle.ledger.collectible_flags.erase(target_key)
	battle.ledger.collectible_flags.erase(hive_key)


static func _resolve_abundance(battle) -> void:
	if not _owns(battle, "abundance_core") or bool(battle.ledger.collectible_triggered.get("summer_abundance_buff", false)):
		return
	var turn: int = int(battle.turn_number)
	if int(battle.ledger.collectible_flags.get("summer_abundance_attack_turn", -1)) != turn:
		return
	if int(battle.ledger.collectible_flags.get("summer_abundance_heal_turn", -1)) != turn:
		return
	if int(battle.ledger.collectible_flags.get("summer_abundance_interrupt_turn", -1)) != turn:
		return
	battle.ledger.collectible_triggered["summer_abundance_buff"] = true
	battle.ledger.collectible_flags["summer_abundance_until"] = turn + 1
	_emit(battle, "abundance_core", "", "", 15, "team_damage_buff")


static func _on_enemy_defeated(battle, defeated_id: String) -> void:
	var defeated = battle.actors.get(defeated_id)
	if defeated == null or defeated.team != "enemy":
		return
	if _owns(battle, "mantis_bone") and defeated.tier == 0:
		var stacks := mini(2, int(battle.ledger.collectible_flags.get("summer_mantis_bone_stacks", 0)) + 1)
		battle.ledger.collectible_flags["summer_mantis_bone_stacks"] = stacks
		_emit(battle, "mantis_bone", "", defeated_id, stacks, "hunt_stack")
	if _owns(battle, "blooming_rotfruit") and int(battle.ledger.collectible_flags.get("summer_blooming_rotfruit_count", 0)) < 2:
		if bool(battle.ledger.collectible_flags.get("summer_parasitic_mark:" + defeated_id, false)) or bool(battle.ledger.collectible_flags.get("summer_bee_mark:" + defeated_id, false)):
			var holder = battle.actors.get(str(battle.active_character_id))
			if holder != null and holder.is_alive():
				var healed := _heal(battle, holder, mini(100, roundi(float(holder.max_health) * 0.05)), "blooming_rotfruit")
				var shield := Shared._grant_shield(battle, holder, 90, "col_summer_blooming_rotfruit")
				battle.ledger.collectible_flags["summer_blooming_rotfruit_count"] = int(battle.ledger.collectible_flags.get("summer_blooming_rotfruit_count", 0)) + 1
				_emit(battle, "blooming_rotfruit", "", holder.actor_id, healed + shield, "marked_enemy_kill")
	var parasitic_key := "summer_parasitic_mark:" + defeated_id
	if bool(battle.ledger.collectible_flags.get(parasitic_key, false)):
		battle.ledger.collectible_flags["summer_parasitic_marked_count"] = maxi(0, int(battle.ledger.collectible_flags.get("summer_parasitic_marked_count", 0)) - 1)
	battle.ledger.collectible_flags.erase(parasitic_key)
	battle.ledger.collectible_flags.erase("summer_parasitic_hits:" + defeated_id)
	battle.ledger.collectible_flags.erase("summer_bee_mark:" + defeated_id)
	battle.ledger.collectible_flags.erase("summer_bee_mark_pending:" + defeated_id)
	battle.ledger.collectible_flags.erase("summer_parasitic_vulnerability:" + defeated_id)


static func _on_player_turn_started(battle) -> void:
	if _owns(battle, "many_branch_crown") and int(battle.ledger.collectible_flags.get("summer_many_branch_crown_count", 0)) < 2:
		var team := _team(battle)
		var has_three_close := false
		for i in range(team.size()):
			for j in range(i + 1, team.size()):
				for k in range(j + 1, team.size()):
					if (
						GridRulesScript.manhattan_distance(team[i].cell, team[j].cell) <= 2
						and GridRulesScript.manhattan_distance(team[i].cell, team[k].cell) <= 2
						and GridRulesScript.manhattan_distance(team[j].cell, team[k].cell) <= 2
					):
						has_three_close = true
						break
				if has_three_close:
					break
			if has_three_close:
				break
		if has_three_close:
			_shield_team(battle, 100, "many_branch_crown")
			battle.ledger.collectible_flags["summer_many_branch_crown_count"] = int(battle.ledger.collectible_flags.get("summer_many_branch_crown_count", 0)) + 1
	if _owns(battle, "abundance_core"):
		battle.ledger.collectible_flags.erase("summer_abundance_attack_turn")
		battle.ledger.collectible_flags.erase("summer_abundance_heal_turn")
		battle.ledger.collectible_flags.erase("summer_abundance_interrupt_turn")


static func _on_player_turn_ended(battle) -> void:
	var moved := false
	for actor in _team(battle):
		if int(battle.ledger.collectible_flags.get("summer_moved_turn:" + actor.actor_id, -1)) == battle.turn_number:
			moved = true
			break
	var holder = battle.actors.get(str(battle.active_character_id))
	var holder_moved: bool = holder != null and int(battle.ledger.collectible_flags.get("summer_moved_turn:" + str(holder.actor_id), -1)) == battle.turn_number
	if _owns(battle, "mycelium_vial") and not holder_moved and int(battle.ledger.collectible_flags.get("summer_mycelium_vial_count", 0)) < 2:
		if holder != null and holder.is_alive():
			var total_granted := int(battle.ledger.collectible_flags.get("summer_mycelium_vial_total", 0))
			var shield := Shared._grant_shield(battle, holder, mini(100, 200 - total_granted), "col_summer_mycelium_vial")
			if shield > 0:
				battle.ledger.collectible_flags["summer_mycelium_vial_total"] = total_granted + shield
				battle.ledger.collectible_flags["summer_mycelium_vial_count"] = int(battle.ledger.collectible_flags.get("summer_mycelium_vial_count", 0)) + 1
	if not moved:
		if _owns(battle, "mushroom_heart") and int(battle.ledger.collectible_flags.get("summer_mushroom_heart_count", 0)) < 2:
			var total := 0
			for actor in _team(battle):
				total += _heal(battle, actor, mini(90, roundi(float(actor.max_health) * 0.04)), "mushroom_heart")
				total += Shared._grant_shield(battle, actor, 80, "col_summer_mushroom_heart")
			if total > 0:
				battle.ledger.collectible_flags["summer_mushroom_heart_count"] = int(battle.ledger.collectible_flags.get("summer_mushroom_heart_count", 0)) + 1
				_emit(battle, "mushroom_heart", "", "", total, "stillness_recovery")


static func _on_battle_victory(battle) -> void:
	if not _owns(battle, "ripe_pit") or bool(battle.ledger.collectible_triggered.get("summer_ripe_pit", false)):
		return
	var holder = battle.actors.get(str(battle.active_character_id))
	if holder == null or holder.team != "player" or not holder.is_alive():
		return
	battle.ledger.collectible_triggered["summer_ripe_pit"] = true
	_heal(battle, holder, mini(120, roundi(float(holder.max_health) * 0.06)), "ripe_pit")


static func _on_summer_boss_phase_changed(battle, actor_id: String, event: Dictionary) -> void:
	var boss_state: Dictionary = battle.summer_content_state
	if not _owns(battle, "thousand_eye_fragment"):
		return
	if str(boss_state.get("boss_archetype", "")) != "boss_thousand_eyes_crown" or str(boss_state.get("boss_id", "")) != actor_id:
		return
	var count := int(battle.ledger.collectible_flags.get("summer_thousand_eye_fragment_count", 0))
	if count >= 2:
		return
	var total := _shield_team(battle, 140, "thousand_eye_fragment")
	battle.ledger.collectible_flags["summer_thousand_eye_fragment_count"] = count + 1
	battle.ledger.collectible_flags["summer_thousand_eye_fragment_from"] = battle.turn_number + 1
	battle.ledger.collectible_flags["summer_thousand_eye_fragment_until"] = battle.turn_number + 1
	_emit(battle, "thousand_eye_fragment", "", actor_id, total, "boss_phase_shield")


static func preview_incoming_flat_reduction(battle, target, attacker, raw_amount: int, damage_type: String, crit_multiplier: float = 1.0) -> int:
	if target == null or attacker == null or target.team != "player" or attacker.team != "enemy" or raw_amount <= 0 or _is_dot_damage_type(damage_type):
		return 0
	var none: Array[int] = []
	var preview: int = target.mitigated_damage(raw_amount, damage_type, 0, none, crit_multiplier)
	var reduction := 0
	if _owns(battle, "rotleaf_pouch") and not bool(battle.ledger.collectible_triggered.get("summer_rotleaf_pouch", false)) and attacker.tier >= 1:
		reduction += mini(180, roundi(float(preview) * 0.12))
	if bool(battle.ledger.collectible_flags.get("summer_thread_net_ready:" + attacker.actor_id, false)):
		reduction += roundi(float(preview) * 0.10)
	if bool(battle.ledger.collectible_flags.get("summer_vine_weaken:" + attacker.actor_id, false)):
		reduction += roundi(float(preview) * 0.08)
	return mini(preview, reduction)


static func commit_incoming_reduction(battle, target, attacker, reduction: int) -> void:
	if reduction <= 0 or target == null or attacker == null:
		return
	if _owns(battle, "rotleaf_pouch") and not bool(battle.ledger.collectible_triggered.get("summer_rotleaf_pouch", false)) and attacker.team == "enemy" and attacker.tier >= 1:
		battle.ledger.collectible_triggered["summer_rotleaf_pouch"] = true
		_emit(battle, "rotleaf_pouch", "", target.actor_id, mini(180, reduction), "elite_boss_hit_reduction")
	if bool(battle.ledger.collectible_flags.get("summer_thread_net_ready:" + attacker.actor_id, false)):
		battle.ledger.collectible_flags.erase("summer_thread_net_ready:" + attacker.actor_id)
		_emit(battle, "thousand_thread_net", "", target.actor_id, reduction, "next_attack_reduction")
	if bool(battle.ledger.collectible_flags.get("summer_vine_weaken:" + attacker.actor_id, false)):
		battle.ledger.collectible_flags.erase("summer_vine_weaken:" + attacker.actor_id)
		_emit(battle, "vine_finger", "", target.actor_id, reduction, "interrupted_enemy_weakened")


static func outgoing_damage_multiplier(battle, attacker, target, action_id: String) -> float:
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy" or action_id.begins_with("collectible:"):
		return 1.0
	var multiplier := 1.0
	if _owns(battle, "parasitic_seed") and bool(battle.ledger.collectible_flags.get("summer_parasitic_vulnerability:" + target.actor_id, false)):
		multiplier *= 1.10
	var actor_id: String = str(attacker.actor_id)
	var scythe_ready_key: String = "summer_sun_scythe_ready:" + actor_id
	var scythe_turn_key: String = "summer_sun_scythe_ready_turn:" + actor_id
	if bool(battle.ledger.collectible_flags.get(scythe_ready_key, false)):
		if int(battle.ledger.collectible_flags.get(scythe_turn_key, -1)) == battle.turn_number and _owns(battle, "sun_scythe"):
			multiplier *= 1.12
			battle.ledger.collectible_flags["summer_sun_scythe_count"] = int(battle.ledger.collectible_flags.get("summer_sun_scythe_count", 0)) + 1
		battle.ledger.collectible_flags.erase(scythe_ready_key)
		battle.ledger.collectible_flags.erase(scythe_turn_key)
	var shadow_ready_key: String = "summer_mantis_shadow_ready:" + actor_id
	var shadow_turn_key: String = "summer_mantis_shadow_ready_turn:" + actor_id
	if bool(battle.ledger.collectible_flags.get(shadow_ready_key, false)):
		if int(battle.ledger.collectible_flags.get(shadow_turn_key, -1)) == battle.turn_number and _owns(battle, "mantis_shadow"):
			multiplier *= 1.22
			battle.ledger.collectible_flags["summer_mantis_shadow_count"] = int(battle.ledger.collectible_flags.get("summer_mantis_shadow_count", 0)) + 1
		battle.ledger.collectible_flags.erase(shadow_ready_key)
		battle.ledger.collectible_flags.erase(shadow_turn_key)
	if _owns(battle, "mantis_bone"):
		var stacks := int(battle.ledger.collectible_flags.get("summer_mantis_bone_stacks", 0))
		if stacks > 0:
			multiplier *= 1.0 + 0.10 * stacks
			battle.ledger.collectible_flags["summer_mantis_bone_stacks"] = stacks - 1
	if _owns(battle, "solar_leaf") and battle.turn_number <= 2:
		multiplier *= 1.07
	if _owns(battle, "abundance_core") and battle.turn_number <= int(battle.ledger.collectible_flags.get("summer_abundance_until", -1)):
		multiplier *= 1.15
	if _owns(battle, "reversed_sun") and int(battle.ledger.collectible_flags.get("summer_reversed_sun_turn", -1)) == battle.turn_number:
		multiplier *= 1.18
	if _owns(battle, "thousand_gaze") and battle.turn_number >= int(battle.ledger.collectible_flags.get("summer_thousand_gaze_from", 999999)) and battle.turn_number <= int(battle.ledger.collectible_flags.get("summer_thousand_gaze_until", -1)):
		multiplier *= 1.15
	if _owns(battle, "thousand_eye_fragment") and battle.turn_number >= int(battle.ledger.collectible_flags.get("summer_thousand_eye_fragment_from", 999999)) and battle.turn_number <= int(battle.ledger.collectible_flags.get("summer_thousand_eye_fragment_until", -1)):
		multiplier *= 1.12
	return multiplier
