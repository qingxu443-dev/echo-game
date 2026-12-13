class_name DamagePipeline
extends RefCounted

## The single place where a hit is resolved.
##
## Order is fixed and must not be reordered: resistances (inside BattleActor) ->
## shield absorption -> applied. Everything that reacts to a hit lives here as
## well - stat tallies, Oath Vow accumulation, Absolute Guard bookkeeping and
## defeat cleanup - because they are consequences of damage rather than of the
## action that caused it.
##
## Takes the controller as `battle` instead of inheriting from it, so the file
## can be read without the other thirty functions around it.

const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const TacticalPressureScript = preload("res://scripts/battle/tactical_pressure.gd")
const MushroomBossRuntimeScript = preload("res://scripts/battle/mushroom_boss_runtime.gd")
const SummerEnemyResolverScript = preload("res://scripts/battle/summer_enemy_resolver.gd")
const AutumnEnemyResolverScript = preload("res://scripts/battle/autumn_enemy_resolver.gd")
const WinterEnemyResolverScript = preload("res://scripts/battle/winter_enemy_resolver.gd")
const FinaleEnemyResolverScript = preload("res://scripts/battle/finale_enemy_resolver.gd")
const DestLeeSkillEffectsScript = preload("res://scripts/battle/dest_lee_skill_effects.gd")
const CollectibleBattleRuntimeScript = preload("res://scripts/battle/spring_collectible_battle_runtime.gd")
const RealmBattleRulesScript = preload("res://scripts/battle/realm_battle_rules.gd")


static func apply(
	battle,
	target_actor_id: String,
	amount: int,
	source_actor_id: String,
	action_id: String,
	damage_type: String = "physical",
	is_public_intent: bool = false,
	resolving_intent_id: String = ""
) -> void:
	var actors = battle.actors
	var statuses = battle.statuses
	# A stale id (an intent whose source died, a summon aimed at a removed actor)
	# used to raise on the dictionary read and leave the caller mid-action, with
	# AP already spent. Refuse it explicitly instead.
	var target = actors.get(target_actor_id)
	if target == null:
		push_error("DamagePipeline: unknown target '%s'" % target_actor_id)
		return
	if target.is_defeated() or target.is_benched:
		return

	var had_oathkeeper_mark: bool = target.team == "enemy" and statuses.has_status(target_actor_id, &"oathkeeper_mark")
	var chain_mark_key: String = "chain_marks_target:%s" % target_actor_id
	var had_chain_mark: bool = target.team == "enemy" and bool(battle.ledger.collectible_flags.get(chain_mark_key, false))
	var dot_remaining_damage: int = 0
	var dot_source_actor_id: String = ""
	if target.team == "enemy":
		var ignition = statuses.get_status(target_actor_id, &"dest_lee_ignition")
		if ignition != null:
			dot_source_actor_id = ignition.source_actor_id
			var remaining_ticks: int = mini(2, maxi(0, int(ignition.enemy_turns_remaining)))
			if action_id == "dest_lee_ignition_dot":
				remaining_ticks = maxi(0, remaining_ticks - 1)
			var dot_source = actors.get(dot_source_actor_id)
			if dot_source != null:
				var dot_multiplier: float = 0.40 if ignition.stacks >= 2 else 0.25
				var per_tick: int = CombatMathScript.calculate_raw_damage(dot_source.combat_attack(), dot_multiplier)
				dot_remaining_damage = per_tick * remaining_ticks
				dot_remaining_damage -= int(battle.ledger.collectible_flags.get("black_sun_dot_reduction:%s" % target_actor_id, 0))
				dot_remaining_damage = maxi(0, dot_remaining_damage)
	var effective_amount: int = amount
	# Judgment Mark vulnerability: next hit on a marked enemy deals +30% (or +55% with Deep Judgment mod) and consumes the mark.
	if target.team == "enemy" and action_id != "oathkeeper_judgment_mark" and statuses.has_status(target_actor_id, &"oathkeeper_mark"):
		var vuln_mult: float = battle.run_state.mark_vulnerability_multiplier() if battle.run_state != null else 1.30
		effective_amount = roundi(float(amount) * vuln_mult)
		statuses.remove_status(target_actor_id, &"oathkeeper_mark")
		battle._emit_event("status_consumed", source_actor_id, target_actor_id, "status=oathkeeper_mark mult=%.2f" % vuln_mult)

	effective_amount = TacticalPressureScript.adjust_incoming_damage(battle, target, effective_amount, action_id)
	# 藏品加伤：每件藏品按自己的百分比加到基础伤害上，再按它自己的「额外伤害
	# 上限」截断。不截断的话，一次 5000 的命中会让「+12%，上限 120」的马刺
	# 多打 600；而把上限套在总和上，两件同时生效时又会把没触顶的那件一起压掉。
	effective_amount = CollectibleBattleRuntimeScript.apply_outgoing_damage(
		battle, actors.get(source_actor_id), target, action_id, effective_amount)
	var attacker = actors.get(source_actor_id)
	var summer_in_mult: float = RealmBattleRulesScript.incoming_summer_multiplier(battle, attacker, target, action_id)
	if summer_in_mult > 1.0:
		effective_amount = roundi(float(effective_amount) * summer_in_mult)
	# The war spirit multiplies outgoing player damage from the second attack
	# onward. All segments in the same action see the same pre-action stack count.
	var is_collectible_hit: bool = action_id.begins_with("collectible:")
	if not is_collectible_hit and attacker != null and attacker.team == "player" and target.team == "enemy":
		var run_state = battle.run_state
		if run_state != null and run_state.mushroom_war_spirit_enabled:
			var stacks: int = clampi(run_state.mushroom_war_spirit_stacks, 0, 10)
			if stacks > 0:
				effective_amount = roundi(float(effective_amount) * (1.0 + float(stacks) * 0.03))
	var critical_multiplier := 1.0
	if not is_collectible_hit and attacker != null and attacker.team == "player" and float(attacker.crit_rate) > 0.0:
		# Hash the persisted action sequence so critical rolls remain reproducible
		# after a suspended battle is resumed.
		var roll_key := "%s|%s|%d|%d|%s" % [source_actor_id, target_actor_id, battle.turn_number, battle.event_sequence, action_id]
		var roll := float(posmod(hash(roll_key), 10000)) / 100.0
		if roll < clampf(float(attacker.crit_rate), 0.0, 100.0):
			critical_multiplier = maxf(1.0, float(attacker.crit_damage) / 100.0)
	var collectible_flat_reduction: int = CollectibleBattleRuntimeScript.incoming_flat_reduction(
		battle, target, attacker, effective_amount, damage_type, critical_multiplier, action_id, resolving_intent_id
	)
	var no_additional_reductions: Array[int] = []
	var damage_result: Dictionary = target.apply_damage_with_result(
		effective_amount, damage_type, 0, no_additional_reductions, critical_multiplier, collectible_flat_reduction
	)
	var applied: int = int(damage_result.get("health_damage", 0))
	var was_hit: bool = bool(damage_result.get("hit", false))

	## Unified hit semantics: any damage instance that reached this living actor
	## counts as a hit, even when a shield fully absorbs it. Guard bookkeeping and
	## Oath Vow follow this one rule. The settlement tallies below intentionally
	## stay health-based so they report real attrition.
	# Oath Vow belongs to the passive, not to a character id: whoever carries the
	# passive accumulates when a telegraphed enemy action lands on them. Guard
	# bookkeeping follows the status, so a guardian other than the prototype's
	# works the same way.
	if was_hit and is_public_intent and actors.has(source_actor_id) and actors[source_actor_id].team == "enemy":
		if statuses.has_status(target_actor_id, &"absolute_guard") and not resolving_intent_id.is_empty():
			battle.ledger.absolute_guard_hit_intents[resolving_intent_id] = true
		if battle.has_passive(target_actor_id, &"oath_vow"):
			# One action grants one stack per carrier: the key names the carrier
			# as well as the action, so a multi-target intent that lands on two
			# passive carriers still grants each of them their single stack, and
			# a multi-segment action still grants a lone carrier only one.
			var intent_key: String = "%s:%s" % [resolving_intent_id, target_actor_id] if not resolving_intent_id.is_empty() else "%d:%s:%s:%s" % [battle.turn_number, source_actor_id, action_id, target_actor_id]
			if not battle.ledger.oath_vow_triggered_intents.has(intent_key):
				battle.ledger.oath_vow_triggered_intents[intent_key] = true
				var current_vow_stacks: int = battle.get_oath_vow_stacks(target_actor_id)
				if current_vow_stacks < 3:
					statuses.apply_status(&"oath_vow", source_actor_id, target_actor_id, 1, 3, -1, &"", &"add")
					battle._emit_event("status_applied", source_actor_id, target_actor_id, "status=oath_vow stacks=%d" % battle.get_oath_vow_stacks(target_actor_id))

	BattleContribution.observe_damage(battle.ledger, battle.get_actor(source_actor_id), target, applied)
	if applied > 0:
		if target.team == "enemy":
			battle.damage_dealt += applied
		elif target.team == "player":
			battle.damage_taken += applied

	battle._emit_event("damage_applied", source_actor_id, target_actor_id, "action=%s type=%s public_intent=%s critical=%s raw=%d absorbed=%d applied=%d health=%d shield=%d" % [action_id, damage_type, str(is_public_intent), str(damage_result.get("was_critical", false)), amount, int(damage_result.get("absorbed", 0)), applied, target.health, target.shield], {
		"applied": applied,
		"absorbed": int(damage_result.get("absorbed", 0)),
		"raw": amount,
		"critical": bool(damage_result.get("was_critical", false)),
		"health": target.health,
		"shield": target.shield,
		"action_id": action_id,
		"damage_type": damage_type,
		"public_intent": is_public_intent,
		"source_actor_id": source_actor_id,
		"final_damage": int(damage_result.get("final_damage", 0)),
	})

	if target.team == "player" and target.is_downed():
		var downed_key: String = "member_downed:%s" % target_actor_id
		if not bool(battle.ledger.collectible_flags.get(downed_key, false)):
			battle.ledger.collectible_flags[downed_key] = true
			battle._emit_event("member_downed", source_actor_id, target_actor_id, "action=%s" % action_id, {"action_id": action_id})
	if target.is_defeated():
		# Snapshot death-time statuses before generic defeat cleanup removes them.
		DestLeeSkillEffectsScript.on_target_defeated(battle, target, source_actor_id, action_id)
		var removed_statuses: int = statuses.clear_actor(target_actor_id)
		if removed_statuses > 0:
			battle._emit_event("statuses_cleared", target_actor_id, "", "reason=actor_defeated count=%d" % removed_statuses)
	if battle.single_active_party and target.team == "player" and target.health <= 0:
		PartyRotation.ensure_active(battle)
	if target.is_defeated() and target.team == "enemy":
		if applied > 0:
			battle.enemies_defeated += 1
		battle.drop_enemy_equipment(target)
		for intent in battle.intents:
			if intent.source_actor_id == target_actor_id and intent.intent_id != resolving_intent_id:
				intent.cancel("source_defeated")
		SummerEnemyResolverScript.on_linked_ally_defeated(battle, target)
		battle._emit_event("actor_defeated", target_actor_id, "", "enemy", {
			"had_oathkeeper_mark": had_oathkeeper_mark,
			"had_chain_mark": had_chain_mark,
			"dot_remaining_damage": dot_remaining_damage,
			"dot_source_actor_id": dot_source_actor_id,
			"death_cell": target.cell,
		})
		if MushroomBossRuntimeScript.is_spore(target):
			MushroomBossRuntimeScript.on_spore_defeated(battle, target)
			TacticalPressureScript.on_enemy_defeated(battle, target)
		elif MushroomBossRuntimeScript.is_boss(target) and not battle.mushroom_boss_state.is_empty():
			MushroomBossRuntimeScript.on_boss_defeated(battle, target)
		elif SummerEnemyResolverScript.SUMMER_BOSSES.has(String(target.archetype)):
			SummerEnemyResolverScript.on_boss_defeated(battle, target)
		else:
			TacticalPressureScript.on_enemy_defeated(battle, target)
	elif was_hit and target.team == "enemy" and target.is_alive():
		TacticalPressureScript.on_enemy_hit(battle, attacker, target, action_id)
		SummerEnemyResolverScript.on_enemy_hit(battle, target)
		AutumnEnemyResolverScript.on_enemy_hit(battle, target)
		WinterEnemyResolverScript.on_enemy_hit(battle, target)
		FinaleEnemyResolverScript.on_enemy_hit(battle, target)
		SummerEnemyResolverScript.on_linked_ally_damaged(battle, target, applied, attacker)
