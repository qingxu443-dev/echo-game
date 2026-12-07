extends RefCounted

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const RulesEndless = preload("res://scripts/battle/spring_collectible_rules_endless.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const CharacterDefinitionScript = preload("res://scripts/battle/character_definition.gd")

static func _apply_shared_pulse(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_shared_pulse"):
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
	for ally in Shared._team_actors(battle):
		if ally.actor_id == caster_id:
			continue
		granted += Shared._grant_shield(battle, ally, 120, "col_shared_pulse")
	battle.ledger.collectible_flags[turn_key] = true
	battle.ledger.collectible_flags["shared_pulse_count"] = int(battle.ledger.collectible_flags.get("shared_pulse_count", 0)) + 1
	battle._emit_event("collectible_effect_resolved", caster_id, "",
		"collectible=col_shared_pulse effect=team_shield amount=%d" % granted, {"amount": granted})
	if granted > 0: RulesEndless._record_endless_equation_tag(battle, "team_synergy")


## Three distinct orthogonal attack directions converge on one target.


static func _apply_predator_line(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_predator_line"):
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
	RulesEndless._record_endless_equation_tag(battle, "spatial_formation")
	battle._emit_event("collectible_effect_resolved", attacker.actor_id, target.actor_id,
		"collectible=col_predator_line effect=converging_strike amount=220", {"amount": 220})


## Transfer an expiring mark to the healthiest unmarked enemy, at diminishing strength.


static func _apply_chain_of_marks(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_chain_of_marks"):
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
		if bool(battle.ledger.collectible_flags.get("chain_marks_received:%s" % candidate.actor_id, false)) \
			or bool(battle.ledger.collectible_flags.get("chain_marks_target:%s" % candidate.actor_id, false)):
			continue
		candidates.append(candidate)
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a, b): return a.health > b.health)
	var next_target = candidates[0]
	var vulnerability: float = 0.18 if transfers == 0 else 0.10
	var mark_key: String = "chain_marks_target:%s" % next_target.actor_id
	battle.ledger.collectible_flags[mark_key] = true
	# 「本场已承受过」永久保留，防止同一目标在待结算标记被消费后再次被选中。
	battle.ledger.collectible_flags["chain_marks_received:%s" % next_target.actor_id] = true
	battle.ledger.collectible_flags[Shared.vulnerability_key("col_chain_of_marks", next_target.actor_id, battle.turn_number)] = vulnerability
	battle.ledger.collectible_flags["chain_of_marks_transfers"] = transfers + 1
	battle._emit_event("collectible_effect_resolved", str(event.get("actor_id", "")), next_target.actor_id,
		"collectible=col_chain_of_marks effect=mark_transfer vulnerability=%.2f" % vulnerability,
		{"vulnerability": vulnerability, "transfer": transfers + 1})
	RulesEndless._record_endless_equation_tag(battle, "status_chain")


## Called immediately after the next enemy intent set is planned.
## A pending judgment cancels one interruptible charged action; otherwise it
## weakens that enemy's next damaging action instead.


static func on_intents_planned(battle) -> void:
	if Shared.owns(battle, &"col_silent_judgment"):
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
	RulesEndless._resolve_endless_equation_if_ready(battle)


static func _apply_silent_judgment(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_silent_judgment"):
		return
	if bool(battle.ledger.collectible_triggered.get("silent_judgment", false)):
		return
	var enemy_id: String = str(event.get("actor_id", ""))
	var enemy = battle.actors.get(enemy_id)
	if enemy == null or enemy.team != "enemy":
		return
	battle.ledger.collectible_triggered["silent_judgment"] = true
	battle.ledger.collectible_flags["silent_judgment_pending:%s" % enemy_id] = true


static func _apply_warmth_flask(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_warmth_flask") or bool(battle.ledger.collectible_triggered.get("warmth_flask", false)):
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
	Shared._collectible_damage(battle, target_id, amount, str(event.get("actor_id", "")), "collectible:warmth_flask")
	battle._emit_event("collectible_effect_resolved", str(event.get("actor_id", "")), target_id,
		"collectible=col_warmth_flask effect=ember_afterglow amount=%d" % amount, {"amount": amount})
	battle._check_battle_end()


static func _apply_black_sun_fragment(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_black_sun_fragment"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not target.is_alive():
		return
	if Shared._status_id_from_detail(str(event.get("detail", ""))) == "dest_lee_ignition":
		return
	var turn_key: String = "black_sun_turn:%d" % battle.turn_number
	if bool(battle.ledger.collectible_flags.get(turn_key, false)):
		return
	var ignition = battle.statuses.get_status(target.actor_id, &"dest_lee_ignition")
	var remaining: int = Shared._remaining_ignition_damage(battle, target, ignition)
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
		Shared._collectible_damage(battle, secondary.actor_id, amount, ignition.source_actor_id,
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
	RulesEndless._record_endless_equation_tag(battle, "status_chain")
	battle._check_battle_end()


static func _apply_cinder_rebirth(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_cinder_rebirth"):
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
	Shared._collectible_damage(battle, target.actor_id, amount, str(event.get("dot_source_actor_id", "")),
		"collectible:cinder_rebirth")
	battle._emit_event("collectible_effect_resolved", str(event.get("dot_source_actor_id", "")), target.actor_id,
		"collectible=col_cinder_rebirth effect=death_ember amount=%d" % amount, {"amount": amount})
	RulesEndless._record_endless_equation_tag(battle, "status_chain")
	battle._check_battle_end()



## Mirror the first successful player hit against the enemy that used a public
## damage intent in the preceding enemy phase.


static func _track_outside_mirror(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_outside_mirror") or bool(battle.ledger.collectible_triggered.get("outside_mirror", false)):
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
		Shared._grant_shield(battle, target, 150, "col_outside_mirror")
	else:
		var index: int = posmod(hash("%s:%d:%d" % [target.actor_id, battle.turn_number, int(event.get("sequence", 0))]), candidates.size())
		var reflected_target = candidates[index]
		Shared._collectible_damage(battle, reflected_target.actor_id, mirror_amount, source.actor_id,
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
	if not Shared.owns(battle, &"col_gravity_well") or bool(battle.ledger.collectible_triggered.get("gravity_well", false)):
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
	RulesEndless._record_endless_equation_tag(battle, "spatial_formation")



## Public action used by the skill dock. The cost is deferred until turn end.


static func activate_final_moment(battle) -> bool:
	if not Shared.owns(battle, &"col_final_moment") or battle.phase != battle.BattlePhase.PLAYER:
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
	for ally in Shared._team_actors(battle):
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
	if not Shared.owns(battle, &"col_echo_shell") or bool(battle.ledger.collectible_triggered.get("echo_shell", false)):
		return
	if not _is_ultimate_skill(battle, event):
		return
	var caster_id: String = str(event.get("actor_id", ""))
	var skill_id: StringName = _skill_id_from_detail(str(event.get("detail", "")))
	var candidates: Array = []
	var copied_status: StringName = &""
	match skill_id:
		&"absolute_guard":
			if not battle.statuses.has_status(caster_id, &"absolute_guard"):
				return
			copied_status = &"absolute_guard"
			for ally in Shared._team_actors(battle):
				if ally.actor_id != caster_id and not battle.statuses.has_status(ally.actor_id, copied_status):
					candidates.append(ally)
		&"dest_lee_daybreak_ends":
			copied_status = &"dest_lee_ignition"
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
	if not Shared.owns(battle, &"col_mirror_tax") or battle.phase != battle.BattlePhase.PLAYER:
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
	if amount > 0: RulesEndless._record_endless_equation_tag(battle, "cost_exchange")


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


## An ultimate is whatever the caster's own sheet puts in the ultimate slot, so
## every playable character is recognised without hard-coding skill ids here.
static func _is_ultimate_skill(battle, event: Dictionary) -> bool:
	var caster = battle.actors.get(str(event.get("actor_id", "")))
	if caster == null or caster.team != "player":
		return false
	var sheet = CharacterCatalogScript.get_definition(String(caster.character_id))
	if sheet == null:
		return false
	var ultimate_id: StringName = sheet.skill_id_for_slot(CharacterDefinitionScript.SLOT_ULTIMATE)
	return ultimate_id != &"" and _skill_id_from_detail(str(event.get("detail", ""))) == ultimate_id
