class_name SkillExecutor
extends RefCounted

## Every player skill action, in one file.
##
## Each function validates first and only then mutates, so a rejected cast never
## spends AP, never applies a status and never emits a "resolved" event.
##
## The v1 kit (oathguard stance, echo counter, watchwall, the v1 judgment mark and
## oath severance) was removed with the systems only it produced: area effects,
## echo counter, oathguard mitigation and the intent-mark / exposed debuff.

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const CombatGeometryScript = preload("res://scripts/battle/combat_geometry.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const SkillRegistryScript = preload("res://scripts/battle/skill_registry.gd")

## Costs, ranges and damage multipliers are NOT repeated here. They live in the
## skill definitions, which is also what the skill bar reads - the two used to be
## separate constants, so editing the catalogue changed the hint and the target
## ring while the cast kept judging by the old numbers. Two sources for one rule
## is the bug; a test that compares the two would only paper over it.
##
## What stays here is what neither the catalogue nor the sheet has a field for:
## mechanism parameters that are not per-skill or per-character numbers.
##
## Ultimate energy is not one of them any more. Releasing an ultimate spends the
## caster's whole pool, and the pool's size lives on the character sheet, so
## neither this file nor the bar needs a number.
const OATH_SHIELD_DEFENSE_MULTIPLIER: float = 2.0
const OATH_SHIELD_VOW_FLAT: int = 100
const KNOCKBACK_COLLISION_DMG: int = 450


static func absolute_guard(battle) -> bool:
	## Ultimate (绝对裁决): consumes 2 AP and full ultimate energy (4),
	## deals 100% DEF to enemies within one tile, then taunts all enemies.
	## The opening strike does not knock targets back.
	var actors = battle.actors
	if battle.phase != battle.BattlePhase.PLAYER:
		return false
	var caster = battle.get_active_character()
	if caster == null:
		return false
	var skill := SkillRegistryScript.get_skill(&"absolute_guard")
	if skill == null:
		return false
	var caster_id: String = caster.actor_id
	var energy_cost: int = caster.ultimate_energy_max
	if not caster.is_alive() or not battle.ap.can_spend(skill.ap_cost) or caster.ultimate_energy < energy_cost:
		return false
	var spent_energy: bool = caster.spend_ultimate_energy(energy_cost)
	var spent_ap: bool = battle.ap.spend(skill.ap_cost)
	if not (spent_energy and spent_ap):
		if spent_energy:
			caster.gain_ultimate_energy(energy_cost)
		if spent_ap:
			battle.ap.refund(skill.ap_cost)
		return false

	var raw_damage: int = CombatMathScript.calculate_raw_damage(caster.combat_defense(), skill.damage_multiplier)
	var radius: int = battle.run_state.ultimate_radius() if battle.run_state != null else 1
	var hit_targets: Array = []
	for actor_id in actors.keys():
		var enemy = actors[actor_id]
		if enemy.team != "enemy" or not enemy.is_alive():
			continue
		var in_radius := false
		for cell in enemy.occupied_cells():
			if maxi(absi(cell.x - caster.cell.x), absi(cell.y - caster.cell.y)) <= radius:
				in_radius = true
				break
		if in_radius:
			hit_targets.append(enemy)

	for enemy in hit_targets:
		battle._apply_damage(enemy.actor_id, raw_damage, caster_id, "absolute_guard", String(skill.damage_type))

	if not hit_targets.is_empty():
		battle.trigger_mushroom_rage(caster_id, "attack")
		battle.trigger_mushroom_war_spirit(caster_id)

	# Keep the taunt active for two complete enemy phases. The status collection
	# decrements enemy_turns_remaining at each enemy-phase end.
	battle.statuses.apply_status(&"absolute_guard", caster_id, caster_id, 1, 1, -1, &"", &"replace")
	var guard_status = battle.statuses.get_status(caster_id, &"absolute_guard")
	if guard_status != null:
		guard_status.enemy_turns_remaining = 2

	battle._emit_event("skill_resolved", caster_id, caster_id, "skill=absolute_guard ap=%d energy=%d hits=%d" % [skill.ap_cost, energy_cost, hit_targets.size()])
	battle._check_battle_end()
	return true


static func _knockback_one(battle, caster, target, direction: Vector2i, collision_damage: int) -> void:
	KnockbackService.apply(battle, caster, target, direction, collision_damage, false)


static func gain_active_energy(battle, actor_id: String) -> void:
	var actors = battle.actors
	if not actors.has(actor_id):
		return
	var actor = actors[actor_id]
	if actor.team != "player" or not actor.is_alive() or actor.active_energy_gain_turn == battle.turn_number:
		return
	actor.active_energy_gain_turn = battle.turn_number
	var before: int = actor.ultimate_energy
	actor.gain_ultimate_energy(1)
	if actor.ultimate_energy != before:
		battle._emit_event("ultimate_energy_gained", actor_id, actor_id, "source=active_action energy=%d" % actor.ultimate_energy)


static func oath_shield(battle, target_actor_id: String = "") -> bool:
	var actors = battle.actors
	if battle.phase != battle.BattlePhase.PLAYER:
		return false
	var caster = battle.get_active_character()
	if caster == null or not caster.is_alive():
		return false
	var resolved_target_id: String = target_actor_id if not target_actor_id.is_empty() else caster.actor_id
	if not actors.has(resolved_target_id):
		return false
	var skill := SkillRegistryScript.get_skill(&"oath_shield")
	if skill == null:
		return false
	var target = actors[resolved_target_id]
	var reviving: bool = target.is_downed()
	if target.team != "player" or not (target.is_alive() or reviving):
		return false
	if reviving and battle.ledger.oath_shield_revived.has(resolved_target_id):
		return false
	var ally_range: int = maxi(skill.max_range, 2)
	if resolved_target_id != caster.actor_id and GridRulesScript.manhattan_distance(caster.cell, target.cell) > ally_range:
		return false
	if not battle.ap.can_spend(skill.ap_cost):
		return false
	var caster_id: String = caster.actor_id
	var vow_stacks: int = battle.get_oath_vow_stacks(caster_id)
	var mod_bonus: int = battle.run_state.shield_bonus() if battle.run_state != null else 0
	var raw_shield: int = roundi(float(caster.combat_defense()) * OATH_SHIELD_DEFENSE_MULTIPLIER) + vow_stacks * OATH_SHIELD_VOW_FLAT + mod_bonus
	var shielded_ids: Array[String] = [caster_id]
	if resolved_target_id != caster_id:
		shielded_ids.append(resolved_target_id)
	if not battle.ap.spend(skill.ap_cost):
		return false
	if reviving:
		target.revive(raw_shield)
		battle.ledger.oath_shield_revived[resolved_target_id] = true
		battle._emit_event("member_revived", caster_id, resolved_target_id, "skill=oath_shield restored=%d" % raw_shield)
	for shielded_id in shielded_ids:
		var shielded = actors[shielded_id]
		var previous_shield: int = shielded.shield
		var final_shield: int = shielded.grant_shield(raw_shield)
		battle.ledger.oath_shield_expiry_turn[shielded_id] = battle.turn_number + 1
		battle._emit_event(
			"oath_shield_applied",
			caster_id,
			shielded_id,
			"raw=%d previous=%d current=%d cap=%d expires_after_player_turn=%d" % [
				raw_shield,
				previous_shield,
				final_shield,
				floori(float(shielded.max_health) * 0.30),
				battle.turn_number + 1
			],
			{"applied": final_shield - previous_shield}
		)
	gain_active_energy(battle, caster_id)
	if vow_stacks > 0:
		battle.statuses.remove_status(caster_id, &"oath_vow")
		battle._emit_event("status_consumed", caster_id, caster_id, "status=oath_vow stacks=%d" % vow_stacks)
	# Shock Shield roguelite mod: activating Oath Shield pushes adjacent enemies back 1 tile
	if battle.run_state != null and battle.run_state.has_mod(&"shock_shield"):
		var col_dmg: int = battle.run_state.collision_damage()
		for eid in actors.keys():
			var e = actors[eid]
			if e.team == "enemy" and e.is_alive() and GridRulesScript.manhattan_distance(caster.cell, e.cell) == 1:
				_knockback_one(battle, caster, e, e.cell - caster.cell, col_dmg)
	battle._emit_event("skill_resolved", caster_id, resolved_target_id, "skill=oath_shield ap=%d vow_stacks=%d shield=%d" % [skill.ap_cost, vow_stacks, raw_shield])
	battle._check_battle_end()
	return true


static func marked_target(battle) -> String:
	for actor_id in battle.actors.keys():
		if battle.statuses.has_status(String(actor_id), &"oathkeeper_mark"):
			return String(actor_id)
	return ""


static func judgment_mark_v2(battle, target_actor_id: String) -> bool:
	## V2 Judgment Mark: a DEF-scaled strike and a single replaceable mark.
	## This is deliberately separate from the legacy judgment_mark status/API.
	var actors = battle.actors
	if battle.phase != battle.BattlePhase.PLAYER or not actors.has(target_actor_id):
		return false
	var caster = battle.get_active_character()
	if caster == null:
		return false
	var skill := SkillRegistryScript.get_skill(&"oathkeeper_judgment_mark")
	if skill == null:
		return false
	var caster_id: String = caster.actor_id
	var target = actors[target_actor_id]
	if not caster.is_alive() or not target.is_alive() or target.team != "enemy":
		return false
	var aim_cell: Vector2i = CombatGeometryScript.closest_footprint_cell(caster.cell, target)
	var distance: int = GridRulesScript.manhattan_distance(caster.cell, aim_cell)
	if distance < skill.min_range or distance > skill.max_range:
		return false
	if not GridRulesScript.has_clear_line_of_sight(caster.cell, aim_cell, battle.blocked_cells, battle.get_sight_blockers(caster.actor_id)):
		return false
	if not battle.ap.can_spend(skill.ap_cost):
		return false
	if not battle.ap.spend(skill.ap_cost):
		return false
	for actor_id in actors.keys():
		battle.statuses.remove_status(String(actor_id), &"oathkeeper_mark")
	if not battle.statuses.apply_status(&"oathkeeper_mark", caster_id, target_actor_id, 1, 1, -1, &"enemy_phase_end", &"replace"):
		battle.ap.refund(skill.ap_cost)
		return false
	gain_active_energy(battle, caster_id)
	var raw_damage: int = CombatMathScript.calculate_raw_damage(caster.combat_defense(), skill.damage_multiplier)
	battle._apply_damage(target_actor_id, raw_damage, caster_id, "oathkeeper_judgment_mark", String(skill.damage_type))
	battle.trigger_mushroom_rage(caster_id, "attack")
	battle.trigger_mushroom_war_spirit(caster_id)
	battle._emit_event(
		"skill_resolved",
		caster_id,
		target_actor_id,
		"skill=oathkeeper_judgment_mark ap=%d raw=%d mark=oathkeeper_mark expires=enemy_phase_end" % [skill.ap_cost, raw_damage]
	)
	battle._check_battle_end()
	return true

