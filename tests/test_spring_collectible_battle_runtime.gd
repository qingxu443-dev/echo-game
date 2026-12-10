extends "res://tests/framework/test_case.gd"

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")
const APBudgetScript = preload("res://scripts/battle/ap_budget.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const BattleFlowScript = preload("res://scripts/battle/battle_flow.gd")
const ActorScript = preload("res://scripts/actors/battle_actor.gd")
const SpringRunScript = preload("res://scripts/spring/spring_run.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const CollectibleBattleRuntimeScript = preload("res://scripts/battle/spring_collectible_battle_runtime.gd")
const DestLeeSkillEffectsScript = preload("res://scripts/battle/dest_lee_skill_effects.gd")
const IntentResolverScript = preload("res://scripts/battle/intent_resolver.gd")
const SkillBarViewScript = preload("res://scripts/ui/skill_bar_view.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const SummerRuntimeScript = preload("res://scripts/battle/summer_collectible_battle_runtime.gd")

func _run() -> void:
	_test_all_summer_rules_resolve_region_scoped_ownership()
	_test_stopped_watch_grants_once_and_respects_temporary_cap()
	_test_pierced_coin_uses_zero_ap_turn_and_delays_its_cost()
	_test_battle_bridge_carries_collectible_snapshot()
	_test_shared_cup_heals_the_lowest_other_teammate_once_per_turn()
	_test_undying_stoneheart_converts_actual_healing_and_overflow()
	_test_stoneheart_shield_ignores_skill_multipliers()
	_test_burning_contract_cost_counts_as_damage_taken()
	_test_skill_upgrade_items_are_validated_before_consumption()
	_test_moon_bandage_requires_a_clean_victory_and_heals_all_living_members()
	_test_rare_and_epic_entries_reach_real_battle_reward_rolls()
	_test_cracked_porcelain_reduces_one_heavy_hit_and_weakens_later_healing()
	_test_rootbound_stone_reduction_expires_on_move_and_caps_per_turn()
	_test_defensive_collectible_telegraphs_are_pure_and_match_resolution()
	_test_blood_contract_grants_shield_and_nonlethal_depletion_cost()
	_test_shared_pulse_shields_all_other_members_and_caps_per_battle()
	_test_predator_line_requires_three_distinct_orthogonal_directions()
	_test_chain_of_marks_transfers_twice_at_diminishing_strength()
	_test_red_thread_engine_applies_once_per_target_per_turn()
	_test_red_thread_vulnerability_expires_at_turn_end()
	_test_legacy_vulnerability_key_still_consumes()
	_test_vulnerability_sources_stack_without_clobbering_chain_record()
	_test_silent_judgment_cancels_empowered_intent_or_weakens_next_attack()
	_test_warmth_flask_triggers_only_on_natural_dot_expiry()
	_test_warmth_flask_is_emitted_by_natural_ignition_expiration()
	_test_collectible_extra_damage_respects_its_cap()
	_test_capped_sources_share_their_caps_as_a_sum()
	_test_black_sun_fragment_transfers_and_subtracts_dot_damage()
	_test_cinder_rebirth_converts_remaining_dot_on_death()
	_test_outside_mirror_repeats_damage_to_another_enemy_or_grants_fallback_shield()
	_test_gravity_well_pulls_one_adjacent_enemy_into_the_vacated_tile()
	_test_final_moment_is_an_active_skill_with_deferred_cost_and_ap_penalty()
	_test_echo_shell_copies_only_the_ultimate_taunt_to_another_ally()
	_test_mirror_tax_reserves_coins_or_nonlethal_health_and_boosts_skill_effects()
	_test_endless_equation_resolves_three_distinct_tags_once_per_battle()
	_test_silent_judgment_falls_back_to_weakened_next_attack()
	_test_summer_collectible_runtime_opening_movement_and_recovery_hooks()
	_test_summer_collectible_damage_markers_and_multi_target_hooks()
	_test_summer_boss_fragment_is_live_during_its_own_encounter()
	_test_summer_remaining_control_recovery_and_formation_hooks()
	_test_summer_abundance_and_marked_kill_recovery()
	_test_summer_molt_mushroom_and_movement_shields()




func _test_all_summer_rules_resolve_region_scoped_ownership() -> void:
	var summer_ids: Array[StringName] = []
	for raw_id in CollectibleCatalogScript.all_ids():
		var entry: Dictionary = CollectibleCatalogScript.COLLECTIBLES.get(raw_id, {})
		if str(entry.get("region", "")) == "summer":
			summer_ids.append(StringName(str(raw_id)))
	var battle = _new_battle(summer_ids)
	var checked := 0
	for raw_id in summer_ids:
		var entry: Dictionary = CollectibleCatalogScript.COLLECTIBLES.get(raw_id, {})
		var effect: Dictionary = entry.get("effect", {})
		if str(effect.get("kind", "")) != "battle_rule":
			continue
		var rule_id: String = str(effect.get("rule", ""))
		var lookup_suffix: String = rule_id.trim_prefix("summer_")
		_check(SummerRuntimeScript._owns(battle, lookup_suffix), "%s resolves its actual region-scoped collectible ID" % raw_id)
		checked += 1
	_check(checked == 25, "all 25 Summer battle rules are checked against their registered collectible IDs", str(checked))
	battle.queue_free()


func _test_summer_collectible_runtime_opening_movement_and_recovery_hooks() -> void:
	var opening = _new_battle([&"col_summer_molt_charm"])
	var holder = _add_player(opening, "hero", 800)
	var ally = _add_player(opening, "ally", 800)
	opening.active_character_id = holder.actor_id
	opening._emit_event("battle_started", holder.actor_id, "", "start")
	_check(holder.shield == 160 and ally.shield == 70, "Molt Charm grants the team 70 shield and its holder another 90")
	opening.queue_free()

	var moving = _new_battle([&"col_summer_sun_scythe"])
	var hero = _add_player(moving, "hero", 1000)
	var enemy = _add_enemy(moving, "enemy", 5000)
	moving._emit_event("actor_moved", hero.actor_id, "", "step", {"steps": 1})
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(moving, hero, enemy, "basic_attack"), 1.12), "Sun Scythe empowers the next direct hit after movement")
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(moving, hero, enemy, "basic_attack"), 1.0), "Sun Scythe consumes its one-hit bonus")
	moving.queue_free()

	var still = _new_battle([&"col_summer_mushroom_heart"])
	var first = _add_player(still, "first", 800)
	var second = _add_player(still, "second", 900)
	still.active_character_id = first.actor_id
	still.turn_number = 1
	still._emit_event("turn_ended", first.actor_id, "", "turn end")
	_check(first.health == 840 and second.health == 940, "Mushroom Heart restores 4% max HP to every living teammate after a still turn")
	_check(first.shield == 80 and second.shield == 80, "Mushroom Heart grants 80 shield to every living teammate")
	still.queue_free()

	var ripe = _new_battle([&"col_summer_ripe_pit"])
	var ripe_holder = _add_player(ripe, "hero", 800)
	var ripe_ally = _add_player(ripe, "ally", 800)
	ripe.active_character_id = ripe_holder.actor_id
	ripe._emit_event("battle_victory", "", "", "victory")
	_check(ripe_holder.health == 860 and ripe_ally.health == 800, "Ripe Pit heals only its surviving holder for 6% max HP")
	ripe.queue_free()


func _test_summer_collectible_damage_markers_and_multi_target_hooks() -> void:
	var bee = _new_battle([&"col_summer_bee_mark"])
	var hero = _add_player(bee, "hero", 1000)
	var marked = _add_enemy(bee, "marked", 5000)
	bee._emit_event("damage_applied", hero.actor_id, marked.actor_id, "first hit", {"action_id": "hit_one", "applied": 10})
	bee._emit_event("damage_applied", hero.actor_id, marked.actor_id, "second hit", {"action_id": "hit_two", "applied": 10})
	_check(marked.health == 4920, "Bee Mark adds 80 true damage to the next hit on its marked target")
	bee.queue_free()

	var aftershock = _new_battle([&"col_summer_aftershock_shard"])
	var attacker = _add_player(aftershock, "hero", 1000)
	var target_a = _add_enemy(aftershock, "enemy_a", 5000)
	var target_b = _add_enemy(aftershock, "enemy_b", 5000)
	aftershock._emit_event("damage_applied", attacker.actor_id, target_a.actor_id, "area hit A", {"action_id": "area_one", "applied": 100})
	aftershock._emit_event("damage_applied", attacker.actor_id, target_b.actor_id, "area hit B", {"action_id": "area_one", "applied": 100})
	_check(target_a.health == 4935 or target_b.health == 4935, "Aftershock Shard adds 65 damage to another target after a multi-target hit")
	aftershock.queue_free()

	var parasite = _new_battle([&"col_summer_parasitic_seed"])
	var source = _add_player(parasite, "hero", 1000)
	var victim = _add_enemy(parasite, "victim", 5000)
	for hit in range(3):
		parasite._emit_event("damage_applied", source.actor_id, victim.actor_id, "repeat hit", {"action_id": "repeat_%d" % hit, "applied": 10})
	_check(bool(parasite.ledger.collectible_flags.get("summer_parasitic_vulnerability:victim", false)), "Parasitic Seed marks a target after the third direct hit")
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(parasite, source, victim, "followup"), 1.10), "Parasitic Seed increases every direct hit against the marked target")
	parasite._emit_event("enemy_action_resolved", victim.actor_id, "", "target's next action ends")
	_check(not bool(parasite.ledger.collectible_flags.get("summer_parasitic_vulnerability:victim", false)), "Parasitic Seed expires after the target's next action")
	parasite.queue_free()

	var hive = _new_battle([&"col_summer_sunbee_hive"])
	var hive_user = _add_player(hive, "hero", 1000)
	var hive_targets = [_add_enemy(hive, "a", 5000), _add_enemy(hive, "b", 5000), _add_enemy(hive, "c", 5000)]
	for target in hive_targets:
		hive._emit_event("damage_applied", hive_user.actor_id, target.actor_id, "skill hit", {"action_id": "sunbeam", "applied": 100})
	hive._emit_event("skill_resolved", hive_user.actor_id, hive_user.actor_id, "skill=sunbeam", {"action_id": "sunbeam"})
	var all_hive_targets_pulsed := true
	for target in hive_targets:
		if target.health != 4945:
			all_hive_targets_pulsed = false
	_check(all_hive_targets_pulsed, "Sunbee Hive adds 55 damage to each of three skill targets")
	hive.queue_free()


func _test_summer_boss_fragment_is_live_during_its_own_encounter() -> void:
	var run = SpringRunScript.begin(80123, false, &"summer")
	_check(run != null, "Summer run can be created for the special boss")
	if run == null:
		return
	var prepared := BridgeScript.prepare(run, &"boss_thousand_eyes_crown", &"summer_boss_test", BridgeScript.KIND_BOSS)
	_check(prepared, "the Thousand Eyes boss encounter can be prepared")
	_check(BridgeScript.pending.get("collectible_ids", []).has("col_summer_thousand_eye_fragment"), "the fragment runtime is temporarily enabled for its own boss fight")
	_check(not run.has_collectible(&"col_summer_thousand_eye_fragment"), "the boss-exclusive collectible is not permanently granted before victory")
	BridgeScript.clear_pending()

	var settlement_run = SpringRunScript.begin(80124, false, &"summer")
	BridgeScript.settle_result(settlement_run, {
		"kind": BridgeScript.KIND_BOSS,
		"result": "victory",
		"encounter": "boss_thousand_eyes_crown",
		"seed": 80124,
		"hero_health": settlement_run.hero_health,
		"hero_max_health": settlement_run.effective_max_health(),
	})
	_check(settlement_run.has_collectible(&"col_summer_thousand_eye_fragment"), "defeating the named Thousand Eyes boss grants the permanent fragment")
	var other_boss_run = SpringRunScript.begin(80125, false, &"summer")
	BridgeScript.settle_result(other_boss_run, {
		"kind": BridgeScript.KIND_BOSS,
		"result": "victory",
		"encounter": "boss_return_to_root",
		"seed": 80125,
		"hero_health": other_boss_run.hero_health,
		"hero_max_health": other_boss_run.effective_max_health(),
	})
	_check(not other_boss_run.has_collectible(&"col_summer_thousand_eye_fragment"), "the fragment is not granted by other Summer bosses")

	var battle = _new_battle([&"col_summer_thousand_eye_fragment"])
	var hero = _add_player(battle, "hero", 1000)
	var ally = _add_player(battle, "ally", 1000)
	var boss = _add_enemy(battle, "boss_thousand_eyes_crown", 10000)
	battle.active_character_id = hero.actor_id
	battle.turn_number = 1
	battle.summer_content_state = {"boss_id": boss.actor_id, "boss_archetype": "boss_thousand_eyes_crown"}
	battle._emit_event("summer_boss_phase_changed", boss.actor_id, "", "phase=2", {"phase": 2})
	_check(hero.shield == 140 and ally.shield == 140, "Thousand Eyes Fragment grants team shield on a formal boss phase change")
	battle.turn_number = 2
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(battle, hero, boss, "basic_attack"), 1.12), "the fragment empowers the next player turn after the phase transition")
	battle.queue_free()



func _test_summer_remaining_control_recovery_and_formation_hooks() -> void:
	var slow = _new_battle([&"col_summer_vine_finger"])
	var slow_target = _add_player(slow, "hero", 1000)
	var slow_enemy = _add_enemy(slow, "enemy")
	slow._emit_event("enemy_skill_interrupted", slow_enemy.actor_id, "", "interrupted")
	var move_intent = BattleIntentScript.new("slow_intent", slow_enemy.actor_id, "basic_melee", BattleIntentScript.TargetMode.ACTOR_LOCKED, slow_target.actor_id, slow_target.cell, [slow_target.cell], 100, 0)
	move_intent.move_path.assign([Vector2i(2, 0), Vector2i(3, 0)])
	slow.intents.append(move_intent)
	CollectibleBattleRuntimeScript.on_intents_planned(slow)
	_check(move_intent.move_path.size() == 1, "Vine Finger removes one cell from the interrupted enemy's next telegraphed move")
	slow.queue_free()

	var thread = _new_battle([&"col_summer_thousand_thread_net"])
	var thread_target = _add_player(thread, "hero", 1000)
	var elite = _add_enemy(thread, "elite")
	elite.tier = 1
	var other = _add_enemy(thread, "other")
	thread._emit_event("enemy_skill_interrupted", elite.actor_id, "", "elite interrupted")
	var net_reduction := CollectibleBattleRuntimeScript.incoming_flat_reduction(thread, thread_target, other, 1000, "physical")
	_check(net_reduction == 100, "Thousand Thread Net weakens another enemy's next direct hit by 10%")
	_check(not thread.ledger.collectible_flags.has("summer_thread_net_ready:" + other.actor_id), "the other enemy's attack reduction is consumed once")
	thread.queue_free()

	var rotleaf = _new_battle([&"col_summer_rotleaf_pouch"])
	var rotleaf_target = _add_player(rotleaf, "hero", 1000)
	var boss = _add_enemy(rotleaf, "elite_boss")
	boss.tier = 2
	var rotleaf_reduction := CollectibleBattleRuntimeScript.incoming_flat_reduction(rotleaf, rotleaf_target, boss, 1000, "physical")
	_check(rotleaf_reduction == 120, "Rotleaf Pouch reduces the first elite/boss hit by 12%")
	_check(bool(rotleaf.ledger.collectible_triggered.get("summer_rotleaf_pouch", false)), "Rotleaf Pouch spends its battle trigger on the real hit")
	rotleaf.queue_free()

	var low = _new_battle([&"col_summer_amber", &"col_summer_reverse_molt_cocoon"])
	var low_holder = _add_player(low, "hero", 250, 1000)
	var low_ally = _add_player(low, "ally", 700, 1000)
	var low_enemy = _add_enemy(low, "enemy")
	low._emit_event("damage_applied", low_enemy.actor_id, low_holder.actor_id, "threshold hit", {"applied": 100, "action_id": "threshold"})
	_check(low_holder.health == 370 and low_holder.shield == 290, "Reverse Molt Cocoon restores 12% max HP and grants 180 shield alongside Amber's 110 team shield")
	_check(low_ally.shield == 110, "Summer Amber grants 110 shield to the whole team below 35% HP")
	low.queue_free()

	var bone = _new_battle([&"col_summer_mantis_bone"])
	var bone_holder = _add_player(bone, "hero", 1000)
	var bone_enemy = _add_enemy(bone, "ordinary")
	bone_enemy.tier = 0
	bone._emit_event("actor_defeated", bone_enemy.actor_id, "", "enemy")
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(bone, bone_holder, _add_enemy(bone, "next"), "basic"), 1.10), "Mantis Bone grants one 10% hunt stack after a normal enemy is defeated")
	bone.queue_free()

	var shadow = _new_battle([&"col_summer_mantis_shadow", &"col_summer_solar_leaf"])
	var shadow_holder = _add_player(shadow, "hero", 1000)
	var shadow_enemy = _add_enemy(shadow, "enemy")
	shadow.turn_number = 1
	shadow._emit_event("actor_moved", shadow_holder.actor_id, "", "dash", {"steps": 2})
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(shadow, shadow_holder, shadow_enemy, "basic"), 1.22 * 1.07), "Mantis Shadow and Solar Leaf combine their first-two-turn damage bonuses")
	shadow.queue_free()

	var formation = _new_battle([&"col_summer_many_branch_crown"])
	var a = _add_player(formation, "a", 1000)
	var b = _add_player(formation, "b", 1000)
	var d = _add_player(formation, "d", 1000)
	var far_member = _add_player(formation, "far", 1000)
	a.cell = Vector2i(0, 0)
	b.cell = Vector2i(1, 0)
	d.cell = Vector2i(1, 1)
	far_member.cell = Vector2i(8, 8)
	formation._emit_event("player_turn_started", a.actor_id, "", "turn start")
	_check(a.shield == 100 and b.shield == 100 and d.shield == 100 and far_member.shield == 100, "Many-Branch Crown rewards a qualifying three-member cluster and shields the whole team")
	formation.queue_free()

	var thunder = _new_battle([&"col_summer_thunder_heart"])
	var thunder_user = _add_player(thunder, "hero", 1000)
	var thunder_enemy = _add_enemy(thunder, "skill_target", 5000)
	var thunder_other = _add_enemy(thunder, "other_enemy", 5000)
	thunder._emit_event("damage_applied", thunder_user.actor_id, thunder_enemy.actor_id, "skill hit", {"action_id": "storm_skill", "applied": 50})
	thunder._emit_event("skill_resolved", thunder_user.actor_id, thunder_user.actor_id, "skill=storm_skill", {"action_id": "storm_skill"})
	_check(thunder_other.health == 4880, "Thunder Heart adds 120 damage to the nearest other legal enemy after a damaging skill")
	thunder.queue_free()

	var still = _new_battle([&"col_summer_mycelium_vial"])
	var still_holder = _add_player(still, "hero", 1000)
	still.active_character_id = still_holder.actor_id
	still._emit_event("turn_ended", still_holder.actor_id, "", "still turn")
	still.turn_number = 2
	still._emit_event("turn_ended", still_holder.actor_id, "", "second still turn")
	_check(still_holder.shield == 200, "Mycelium Vial grants 100 shield twice and respects its 200 total cap")
	still.queue_free()

	var gaze = _new_battle([&"col_summer_cicada_coin", &"col_summer_thousand_gaze"])
	var gaze_holder = _add_player(gaze, "hero", 1000)
	var gaze_ally = _add_player(gaze, "ally", 1000)
	var gaze_enemy = _add_enemy(gaze, "enemy")
	gaze.active_character_id = gaze_holder.actor_id
	var safe_intent = BattleIntentScript.new("safe_intent", gaze_enemy.actor_id, "aimed_shot", BattleIntentScript.TargetMode.TILE_LOCKED, "", Vector2i(7, 7), [Vector2i(7, 7)], 100, 0)
	gaze.intents.append(safe_intent)
	_check(SummerRuntimeScript._party_avoided_all_intents(gaze), "the test party is outside every active damage intent")
	gaze._emit_event("actor_moved", gaze_holder.actor_id, "", "step", {"steps": 1})
	_check(gaze_holder.shield == 140, "Cicada Coin rewards the first complete team dodge of public attack cells")
	_check(bool(gaze.ledger.collectible_triggered.get("summer_thousand_gaze", false)), "Thousand Gaze records the completed team dodge")
	gaze.turn_number = 1
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(gaze, gaze_holder, gaze_enemy, "basic"), 1.15), "Thousand Gaze increases damage after a complete team dodge", str(gaze.ledger.collectible_flags))
	gaze.queue_free()

	var reversed = _new_battle([&"col_summer_reversed_sun"])
	var reverse_holder = _add_player(reversed, "hero", 1000)
	var reverse_enemy = _add_enemy(reversed, "enemy")
	reversed.active_character_id = reverse_holder.actor_id
	reversed.ap.current = 1
	var canceled_intent = BattleIntentScript.new("cancelled", reverse_enemy.actor_id, "charged_strike", BattleIntentScript.TargetMode.ACTOR_LOCKED, reverse_holder.actor_id, reverse_holder.cell, [reverse_holder.cell], 100, 0)
	canceled_intent.cancel("test_cancel")
	reversed.intents.append(canceled_intent)
	reversed._emit_event("enemy_skill_interrupted", reverse_enemy.actor_id, "", "all intents canceled")
	_check(reversed.ap.current == 2, "Reversed Sun grants one temporary AP when every public intent is canceled")
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(reversed, reverse_holder, reverse_enemy, "basic"), 1.18), "Reversed Sun grants its one-turn team damage bonus")
	reversed.queue_free()



func _test_summer_abundance_and_marked_kill_recovery() -> void:
	var abundance = _new_battle([&"col_summer_abundance_core"])
	var holder = _add_player(abundance, "hero", 800)
	var enemy = _add_enemy(abundance, "enemy", 5000)
	abundance.active_character_id = holder.actor_id
	abundance._emit_event("battle_started", holder.actor_id, "", "start")
	abundance._emit_event("damage_applied", holder.actor_id, enemy.actor_id, "direct attack", {"action_id": "strike", "applied": 100, "damage_type": "physical"})
	abundance._emit_event("healing_applied", holder.actor_id, holder.actor_id, "effective heal", {"applied": 50})
	abundance._emit_event("enemy_skill_interrupted", enemy.actor_id, "", "interrupt")
	_check(holder.shield == 160, "Abundance Core grants 160 opening shield to its holder's team")
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(abundance, holder, enemy, "followup"), 1.15), "Abundance Core activates after attack, effective healing and interruption in one player turn")
	abundance.queue_free()

	var rotfruit = _new_battle([&"col_summer_blooming_rotfruit"])
	var rotfruit_holder = _add_player(rotfruit, "hero", 800)
	var marked_enemy = _add_enemy(rotfruit, "marked_enemy", 5000)
	rotfruit.active_character_id = rotfruit_holder.actor_id
	rotfruit.ledger.collectible_flags["summer_bee_mark:" + marked_enemy.actor_id] = true
	rotfruit._emit_event("actor_defeated", marked_enemy.actor_id, "", "enemy")
	_check(rotfruit_holder.health == 850 and rotfruit_holder.shield == 90, "Blooming Rotfruit heals and shields its holder after a marked enemy is defeated")
	rotfruit.queue_free()



func _test_summer_molt_mushroom_and_movement_shields() -> void:
	var molt = _new_battle([&"col_summer_molt_charm"])
	var holder = _add_player(molt, "hero", 1000)
	var ally = _add_player(molt, "ally", 1000)
	molt.active_character_id = holder.actor_id
	molt._emit_event("battle_started", holder.actor_id, "", "start")
	_check(holder.shield == 160 and ally.shield == 70, "Molt Charm grants 70 team shield plus 90 extra to its holder")
	molt.queue_free()

	var heart = _new_battle([&"col_summer_mushroom_heart"])
	var heart_holder = _add_player(heart, "hero", 800, 1000)
	var heart_ally = _add_player(heart, "ally", 700, 1000)
	heart.active_character_id = heart_holder.actor_id
	heart._emit_event("turn_ended", heart_holder.actor_id, "", "no one moved")
	_check(heart_holder.health == 840 and heart_ally.health == 740, "Mushroom Heart restores 4% max HP to every living ally when the team stays still")
	_check(heart_holder.shield == 80 and heart_ally.shield == 80, "Mushroom Heart grants 80 shield to every living ally")
	heart.queue_free()

	var scythe = _new_battle([&"col_summer_sun_scythe"])
	var scythe_holder = _add_player(scythe, "hero", 1000)
	var scythe_enemy = _add_enemy(scythe, "enemy")
	scythe._emit_event("actor_moved", scythe_holder.actor_id, "", "move", {"steps": 1})
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(scythe, scythe_holder, scythe_enemy, "first_hit"), 1.12), "Sun Scythe boosts the next direct hit after a successful move")
	scythe._emit_event("actor_moved", scythe_holder.actor_id, "", "move_again", {"steps": 1})
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(scythe, scythe_holder, scythe_enemy, "second_hit"), 1.0), "Sun Scythe can only prime once per player turn")
	scythe.turn_number = 2
	scythe._emit_event("actor_moved", scythe_holder.actor_id, "", "next_turn_move", {"steps": 1})
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(scythe, scythe_holder, scythe_enemy, "third_hit"), 1.12), "Sun Scythe can prime again on a later turn")
	scythe.queue_free()

	var stale = _new_battle([&"col_summer_sun_scythe"])
	var stale_holder = _add_player(stale, "hero", 1000)
	var stale_enemy = _add_enemy(stale, "enemy")
	stale._emit_event("actor_moved", stale_holder.actor_id, "", "move without attacking", {"steps": 1})
	stale.turn_number = 2
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(stale, stale_holder, stale_enemy, "late_hit"), 1.0), "Sun Scythe's unused movement bonus expires at the end of its turn")
	stale._emit_event("actor_moved", stale_holder.actor_id, "", "new turn move", {"steps": 1})
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(stale, stale_holder, stale_enemy, "new_turn_hit"), 1.12), "Sun Scythe can prime a fresh bonus on the next turn")
	stale.queue_free()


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

	# 食物（#216）把同一个 AP 池撑高之后，旧的上限（maximum + 2）不再是天花板：
	# 那一格该发出去，而不是被当成"已满"吞掉。
	var fed = _new_battle([&"col_stopped_watch"])
	fed.ap.food_bonus = 5
	fed.ap.current = 5
	fed._emit_event("enemy_skill_interrupted", "enemy_1", "", "fed")
	_check(fed.ap.current == 6, "a food-extended pool is not full at the old ceiling", str(fed.ap.current))
	_check(fed.ledger.collectible_triggered.has("col_stopped_watch"), "and the trigger is spent normally")
	fed.queue_free()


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


func _add_player(battle, actor_id: String, health: int, max_health: int = 1000):
	var actor = ActorScript.new(actor_id, "player", Vector2i.ZERO, max_health, "test", 100, 0, 0)
	actor.health = health
	battle.actors[actor_id] = actor
	return actor


func _test_shared_cup_heals_the_lowest_other_teammate_once_per_turn() -> void:
	var battle = _new_battle([&"col_shared_cup"])
	var healed = _add_player(battle, "healed", 800)
	var lowest = _add_player(battle, "lowest", 200)
	lowest.is_benched = true
	var middle = _add_player(battle, "middle", 400)
	battle.turn_number = 2
	battle._emit_event("healing_applied", "healed", "healed", "test heal",
		{"applied": 100, "scaled": 100, "health": healed.health, "max_health": healed.max_health})
	_check(lowest.health == 250, "shared cup heals the lowest-ratio living teammate, including a bench member, for 5% max HP")
	_check(middle.health == 400, "shared cup does not heal a healthier teammate")
	battle._emit_event("healing_applied", "healed", "healed", "second test heal",
		{"applied": 100, "scaled": 100, "health": healed.health, "max_health": healed.max_health})
	_check(lowest.health == 250, "shared cup triggers at most once per player turn")
	battle.queue_free()


func _test_undying_stoneheart_converts_actual_healing_and_overflow() -> void:
	var battle = _new_battle([&"col_undying_stoneheart"])
	var target = _add_player(battle, "target", 400)
	battle._emit_event("healing_applied", "healer", "target", "overflow heal",
		{"applied": 100, "scaled": 120, "health": target.health, "max_health": target.max_health})
	_check(target.shield == 60, "undying stoneheart converts 60% of actual healing when the heal overflows")
	battle._emit_event("healing_applied", "healer", "target", "second heal",
		{"applied": 100, "scaled": 100, "health": target.health, "max_health": target.max_health})
	_check(target.shield == 60, "undying stoneheart triggers only once per battle")
	battle.queue_free()


func _test_moon_bandage_requires_a_clean_victory_and_heals_all_living_members() -> void:
	var battle = _new_battle([&"col_moon_bandage"])
	var first = _add_player(battle, "first", 500)
	var second = _add_player(battle, "second", 900)
	second.is_benched = true
	battle._emit_event("battle_victory", "", "", "victory")
	_check(first.health == 580 and second.health == 980,
		"moon bandage heals every living teammate, including bench members, for 8% max HP on a clean victory")
	battle.queue_free()

	var wounded = _new_battle([&"col_moon_bandage"])
	var downed = _add_player(wounded, "downed", 0)
	downed._is_downed = true
	downed._is_defeated = true
	var survivor = _add_player(wounded, "survivor", 500)
	wounded._emit_event("battle_victory", "", "", "victory with downed teammate")
	_check(survivor.health == 500, "moon bandage does not trigger if any teammate is downed")
	wounded.queue_free()


func _test_rare_and_epic_entries_reach_real_battle_reward_rolls() -> void:
	var run = SpringRunScript.begin(99127)
	var elite_hand: Array[StringName] = BridgeScript.roll_reward_choices(run, "elite", 100, 99127)
	_check(elite_hand.has(&"col_stopped_watch") and elite_hand.has(&"col_pierced_coin")
		and elite_hand.has(&"col_shared_cup") and elite_hand.has(&"col_moon_bandage"),
		"implemented rare collectibles are eligible for real elite and battle-end drop rolls")
	var normal_hand: Array[StringName] = BridgeScript.roll_reward_choices(run, "normal", 100, 99127)
	_check(not normal_hand.has(&"col_stopped_watch") and not normal_hand.has(&"col_shared_cup"),
		"rare collectibles do not leak into common-only normal battle drops")
	var boss_hand: Array[StringName] = BridgeScript.roll_boss_choices(run, 99127, 100)
	_check(boss_hand.has(&"col_undying_stoneheart"),
		"implemented epic collectible is eligible for the boss reward-choice roll")


func _add_enemy(battle, actor_id: String, health: int = 5000):
	var actor = ActorScript.new(actor_id, "enemy", Vector2i(1, 0), health, "test", 100, 0, 0)
	battle.actors[actor_id] = actor
	return actor


func _test_cracked_porcelain_reduces_one_heavy_hit_and_weakens_later_healing() -> void:
	var battle = _new_battle([&"col_cracked_porcelain"])
	var target = _add_player(battle, "hero", 1000, 1000)
	_add_enemy(battle, "enemy")
	battle._apply_damage("hero", 300, "enemy", "heavy_hit", "physical")
	_check(target.health == 790, "cracked porcelain reduces a qualifying 300-damage hit by 30%")
	_check(bool(battle.ledger.collectible_triggered.get("col_cracked_porcelain", false)),
		"cracked porcelain consumes its one trigger after a qualifying hit")
	var heal := HealingPipelineScript.apply(battle, "hero", 100, "", "test_heal")
	_check(int(heal.get("healing", 0)) == 92, "cracked porcelain reduces subsequent effective healing by 8%")
	battle.queue_free()

	var light = _new_battle([&"col_cracked_porcelain"])
	var light_target = _add_player(light, "hero", 1000, 1000)
	_add_enemy(light, "enemy")
	light._apply_damage("hero", 100, "enemy", "light_hit", "physical")
	_check(light_target.health == 900 and not light.ledger.collectible_triggered.has("col_cracked_porcelain"),
		"cracked porcelain does not consume its trigger below the 20% maximum-health threshold")
	light.queue_free()


func _test_rootbound_stone_reduction_expires_on_move_and_caps_per_turn() -> void:
	var battle = _new_battle([&"col_rootbound_stone"])
	var target = _add_player(battle, "hero", 5000, 5000)
	_add_enemy(battle, "enemy")
	battle.turn_number = 1
	battle._apply_damage("hero", 1000, "enemy", "hit_one", "physical")
	_check(target.health == 4150, "rootbound stone reduces stationary incoming damage by 15%")
	battle._apply_damage("hero", 1000, "enemy", "hit_two", "physical")
	_check(target.health == 3180, "rootbound stone caps its total reduction at 180 per member per turn")
	battle._emit_event("actor_moved", "hero", "", "moved")
	battle._apply_damage("hero", 1000, "enemy", "hit_after_move", "physical")
	_check(target.health == 2180, "rootbound stone stops protecting a member after that member moves")
	battle.turn_number = 2
	battle._apply_damage("hero", 1000, "enemy", "hit_next_turn", "physical")
	_check(target.health == 1330, "rootbound stone restores its capped reduction budget on the next player turn")
	battle.queue_free()


func _test_defensive_collectible_telegraphs_are_pure_and_match_resolution() -> void:
	var porcelain = _new_battle([&"col_cracked_porcelain"])
	var porcelain_target = _add_player(porcelain, "hero", 1000, 1000)
	_add_enemy(porcelain, "enemy")
	var porcelain_intent = BattleIntentScript.new("intent_p", "enemy", "heavy_hit",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, "hero", Vector2i.ZERO, [], 300, 0, "physical")
	var quoted_porcelain: int = porcelain_intent.preview_health_damage(porcelain)
	_check(quoted_porcelain == 210, "cracked porcelain telegraph previews the reduced final hit")
	_check(not porcelain.ledger.collectible_triggered.has("col_cracked_porcelain"),
		"previewing cracked porcelain does not consume its trigger")
	porcelain._apply_damage("hero", 300, "enemy", "heavy_hit", "physical")
	_check(porcelain_target.health == 1000 - quoted_porcelain,
		"cracked porcelain actual damage exactly matches its telegraph")
	porcelain.queue_free()

	var rootbound = _new_battle([&"col_rootbound_stone"])
	var rootbound_target = _add_player(rootbound, "hero", 5000, 5000)
	_add_enemy(rootbound, "enemy")
	rootbound.turn_number = 1
	var rootbound_intent = BattleIntentScript.new("intent_r", "enemy", "heavy_hit",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, "hero", Vector2i.ZERO, [], 1000, 0, "physical")
	var quoted_rootbound: int = rootbound_intent.preview_health_damage(rootbound)
	_check(quoted_rootbound == 850, "rootbound stone telegraph previews its stationary reduction")
	_check(not rootbound.ledger.collectible_flags.has("rootbound_reduced"),
		"previewing rootbound stone does not consume its per-turn budget")
	rootbound._apply_damage("hero", 1000, "enemy", "heavy_hit", "physical")
	_check(rootbound_target.health == 5000 - quoted_rootbound,
		"rootbound stone actual damage exactly matches its telegraph")
	rootbound.queue_free()


func _test_blood_contract_grants_shield_and_nonlethal_depletion_cost() -> void:
	var battle = _new_battle([&"col_blood_contract"])
	var holder = _add_player(battle, "hero", 1000, 1000)
	_add_enemy(battle, "enemy")
	battle.active_character_id = "hero"
	battle._emit_event("battle_started", "hero", "", "encounter start")
	_check(holder.shield == 280, "blood contract grants 280 opening shield to the active party member")
	battle._apply_damage("hero", 280, "enemy", "shield_break", "true")
	_check(holder.shield == 0 and holder.health == 880,
		"blood contract deals 120 true damage after its shield is fully depleted")
	battle._apply_damage("hero", 10, "enemy", "later_hit", "true")
	_check(holder.health == 870, "blood contract depletion cost triggers only once per battle")
	battle.queue_free()

	var low_health = _new_battle([&"col_blood_contract"])
	var fragile = _add_player(low_health, "hero", 50, 1000)
	_add_enemy(low_health, "enemy")
	low_health.active_character_id = "hero"
	low_health._emit_event("battle_started", "hero", "", "encounter start")
	low_health._apply_damage("hero", 280, "enemy", "shield_break", "true")
	_check(fragile.health == 1 and not fragile.is_defeated(),
		"blood contract's depletion cost cannot kill its holder")
	low_health.queue_free()



func _test_shared_pulse_shields_all_other_members_and_caps_per_battle() -> void:
	var battle = _new_battle([&"col_shared_pulse"])
	var caster = _add_player(battle, "caster", 1000)
	caster.character_id = "sevrin"
	var ally_a = _add_player(battle, "ally_a", 1000)
	var ally_b = _add_player(battle, "ally_b", 1000)
	battle._emit_event("skill_resolved", "caster", "caster", "skill=absolute_guard ap=2 energy=4 hits=1")
	_check(caster.shield == 0, "shared pulse does not shield the ultimate caster")
	_check(ally_a.shield == 120 and ally_b.shield == 120,
		"shared pulse grants 120 shield to every other living party member")
	battle._emit_event("skill_resolved", "caster", "caster", "skill=absolute_guard ap=2 energy=4 hits=1")
	_check(ally_a.shield == 120 and ally_b.shield == 120,
		"shared pulse triggers at most once per player turn")
	battle.turn_number = 2
	battle._emit_event("skill_resolved", "caster", "caster", "skill=absolute_guard ap=2 energy=4 hits=1")
	battle.turn_number = 3
	battle._emit_event("skill_resolved", "caster", "caster", "skill=absolute_guard ap=2 energy=4 hits=1")
	battle.turn_number = 4
	battle._emit_event("skill_resolved", "caster", "caster", "skill=absolute_guard ap=2 energy=4 hits=1")
	_check(ally_a.shield == 300 and ally_b.shield == 300,
		"shared pulse stops after three successful activations in one battle")
	battle.queue_free()


func _test_predator_line_requires_three_distinct_orthogonal_directions() -> void:
	var battle = _new_battle([&"col_predator_line"])
	var target = _add_enemy(battle, "line_target", 5000)
	target.cell = Vector2i(3, 3)
	var north = _add_player(battle, "north", 1000)
	var east = _add_player(battle, "east", 1000)
	var south = _add_player(battle, "south", 1000)
	var repeat = _add_player(battle, "repeat", 1000)
	north.cell = Vector2i(3, 2)
	east.cell = Vector2i(4, 3)
	south.cell = Vector2i(3, 4)
	repeat.cell = Vector2i(3, 1)
	battle._apply_damage(target.actor_id, 100, north.actor_id, "attack_north", "physical")
	battle._apply_damage(target.actor_id, 100, repeat.actor_id, "attack_north_again", "physical")
	_check(target.health == 4800, "repeated attacks from one direction do not complete predator line")
	battle._apply_damage(target.actor_id, 100, east.actor_id, "attack_east", "physical")
	_check(target.health == 4700, "two distinct directions do not trigger predator line early")
	battle._apply_damage(target.actor_id, 100, south.actor_id, "attack_south", "physical")
	_check(target.health == 4380, "the third distinct orthogonal direction adds exactly 220 true damage")
	battle._apply_damage(target.actor_id, 100, south.actor_id, "attack_south_again", "physical")
	_check(target.health == 4280, "predator line triggers only once per target per turn")
	battle.queue_free()


func _test_chain_of_marks_transfers_twice_at_diminishing_strength() -> void:
	var battle = _new_battle([&"col_chain_of_marks"])
	_add_player(battle, "hero", 1000)
	var marked = _add_enemy(battle, "marked", 100)
	var second = _add_enemy(battle, "second", 3000)
	var third = _add_enemy(battle, "third", 2000)
	battle.statuses.apply_status(&"oathkeeper_mark", "hero", marked.actor_id, 1, 1)
	battle._apply_damage(marked.actor_id, 200, "hero", "finish_marked", "physical")
	_check(is_equal_approx(float(battle.ledger.collectible_flags.get("collectible_vulnerability:col_chain_of_marks:%s:%d" % [second.actor_id, battle.turn_number], 0.0)), 0.18),
		"the first marked enemy's defeat transfers an 18% one-hit mark to the healthiest remaining enemy")
	battle._apply_damage(second.actor_id, 4000, "hero", "finish_second", "physical")
	_check(second.is_defeated(), "the transferred 18% mark applies to the killing hit")
	_check(is_equal_approx(float(battle.ledger.collectible_flags.get("collectible_vulnerability:col_chain_of_marks:%s:%d" % [third.actor_id, battle.turn_number], 0.0)), 0.10),
		"the second marked defeat transfers a weaker 10% mark to the next healthiest enemy")
	battle.queue_free()


func _test_red_thread_engine_applies_once_per_target_per_turn() -> void:
	var battle = _new_battle([&"col_red_thread_engine"])
	var first = _add_player(battle, "first", 1000)
	var second = _add_player(battle, "second", 1000)
	var third = _add_player(battle, "third", 1000)
	var target = _add_enemy(battle, "target", 100000)
	battle._apply_damage(target.actor_id, 1000, first.actor_id, "first_hit", "physical")
	_check(target.health == 99000, "赤线引擎在只有一名队员命中时不提供易伤")
	battle._apply_damage(target.actor_id, 1000, second.actor_id, "second_hit", "physical")
	_check(target.health == 98000, "第二名队员自己的命中不吃易伤")
	_check(is_equal_approx(float(battle.ledger.collectible_flags.get("collectible_vulnerability:col_red_thread_engine:target:%d" % battle.turn_number, 0.0)), 0.18),
		"同回合两名不同队员命中同一敌人后挂上 +18% 易伤")
	var before_third: int = target.health
	battle._apply_damage(target.actor_id, 1000, third.actor_id, "third_hit", "physical")
	_check(before_third - target.health == 1180, "同回合第三次攻击吃到 +18%")
	var before_fourth: int = target.health
	battle._apply_damage(target.actor_id, 1000, first.actor_id, "fourth_hit", "physical")
	_check(before_fourth - target.health == 1000, "同回合第四次攻击不再吃 +18%")
	_check(not battle.ledger.collectible_flags.has("collectible_vulnerability:col_red_thread_engine:target:%d" % battle.turn_number),
		"易伤被消费后不会在同回合内被后续命中重新挂上")
	battle.turn_number += 1
	battle._apply_damage(target.actor_id, 1000, first.actor_id, "next_turn_first", "physical")
	battle._apply_damage(target.actor_id, 1000, second.actor_id, "next_turn_second", "physical")
	var before_next_turn: int = target.health
	battle._apply_damage(target.actor_id, 1000, third.actor_id, "next_turn_third", "physical")
	_check(before_next_turn - target.health == 1180, "下一回合赤线引擎可以再次触发")
	battle.queue_free()


func _test_red_thread_vulnerability_expires_at_turn_end() -> void:
	var battle = _new_battle([&"col_red_thread_engine"])
	var first = _add_player(battle, "first", 1000)
	var second = _add_player(battle, "second", 1000)
	var third = _add_player(battle, "third", 1000)
	var target = _add_enemy(battle, "target", 100000)
	battle.turn_number = 1
	battle._apply_damage(target.actor_id, 1000, first.actor_id, "t1_first", "physical")
	battle._apply_damage(target.actor_id, 1000, second.actor_id, "t1_second", "physical")
	_check(battle.ledger.collectible_flags.has("collectible_vulnerability:col_red_thread_engine:target:1"),
		"赤线引擎在回合 1 挂上带回合号的易伤键")
	# 回合 1 触发但不消费，直接进入回合 2：窗口应随回合结束关闭。
	battle.turn_number = 2
	battle._emit_event("player_turn_started", first.actor_id, "", "turn=2")
	_check(not battle.ledger.collectible_flags.has("collectible_vulnerability:col_red_thread_engine:target:1"),
		"回合结束后上一回合的易伤键被清理")
	_check(not battle.ledger.collectible_flags.has("red_thread_applied:1:target"),
		"上一回合的一次性标记同样被清理")
	var before: int = target.health
	battle._apply_damage(target.actor_id, 1000, first.actor_id, "t2_first", "physical")
	_check(before - target.health == 1000, "回合 2 的首击不再吃到上一回合残留的 +18%")
	battle._apply_damage(target.actor_id, 1000, second.actor_id, "t2_second", "physical")
	before = target.health
	battle._apply_damage(target.actor_id, 1000, third.actor_id, "t2_third", "physical")
	_check(before - target.health == 1180, "回合 2 重新凑够两名队员后下一次攻击再次吃到 +18%")
	battle.queue_free()


func _test_legacy_vulnerability_key_still_consumes() -> void:
	# 旧存档只有「目标」段，没有来源与回合；仍按当前回合消费，且不报错。
	var battle = _new_battle([])
	_add_player(battle, "hero", 1000)
	var target = _add_enemy(battle, "target", 5000)
	battle.ledger.collectible_flags["collectible_vulnerability:target"] = 0.18
	var before: int = target.health
	battle._apply_damage(target.actor_id, 1000, "hero", "legacy_hit", "physical")
	_check(before - target.health == 1180, "旧格式易伤键仍按当前回合结算 +18%")
	_check(not battle.ledger.collectible_flags.has("collectible_vulnerability:target"),
		"旧格式易伤键消费后被删除")
	battle.queue_free()

	# b1d380d 的「来源 + 目标」两段键同样兼容。
	var mid = _new_battle([])
	_add_player(mid, "hero", 1000)
	var mid_target = _add_enemy(mid, "target", 5000)
	mid.ledger.collectible_flags["collectible_vulnerability:col_broken_mask:target"] = 0.20
	var mid_before: int = mid_target.health
	# 500 的 20% 只有 100，仍在裂面具 160 的上限内，所以这里量的是易伤本身。
	mid._apply_damage(mid_target.actor_id, 500, "hero", "mid_hit", "physical")
	_check(mid_before - mid_target.health == 600, "无回合段的两段旧键仍能正常消费")
	mid.queue_free()


func _test_vulnerability_sources_stack_without_clobbering_chain_record() -> void:
	var battle = _new_battle([&"col_broken_mask", &"col_chain_of_marks"])
	_add_player(battle, "hero", 1000)
	var marked = _add_enemy(battle, "marked", 100)
	var stacked = _add_enemy(battle, "stacked", 5000)
	_add_enemy(battle, "spare", 2000)
	battle.statuses.apply_status(&"oathkeeper_mark", "hero", marked.actor_id, 1, 1)
	battle._apply_damage(marked.actor_id, 200, "hero", "finish_marked", "physical")
	_check(bool(battle.ledger.collectible_flags.get("chain_marks_target:stacked", false)),
		"连环印把待结算记录挂到生命最高的未标记敌人身上")
	_check(bool(battle.ledger.collectible_flags.get("chain_marks_received:stacked", false)),
		"连环印同时写入本场永久记录")
	_check(is_equal_approx(float(battle.ledger.collectible_flags.get("collectible_vulnerability:col_chain_of_marks:stacked:%d" % battle.turn_number, 0.0)), 0.18),
		"连环印给同一目标写入自己那一份 18% 易伤")
	battle.statuses.apply_status(&"stun", "hero", stacked.actor_id, 1, 1)
	battle._emit_event("status_applied", "hero", stacked.actor_id, "status=stun")
	_check(is_equal_approx(float(battle.ledger.collectible_flags.get("collectible_vulnerability:col_broken_mask:stacked:%d" % battle.turn_number, 0.0)), 0.20),
		"裂面具的 +20% 与连环印的 +18% 并存，不互相覆盖")
	var before_hit: int = stacked.health
	# 700 的 20% 与 18% 分别是 140 与 126，都在各自上限内，量的是叠加本身。
	battle._apply_damage(stacked.actor_id, 700, "hero", "stacked_hit", "physical")
	_check(before_hit - stacked.health == 966, "一次队伍攻击同时吃到裂面具 +20% 与连环印 +18%")
	_check(not battle.ledger.collectible_flags.has("collectible_vulnerability:col_broken_mask:stacked:%d" % battle.turn_number),
		"裂面具那一份易伤被消费")
	_check(not battle.ledger.collectible_flags.has("collectible_vulnerability:col_chain_of_marks:stacked:%d" % battle.turn_number),
		"连环印那一份易伤同样被消费")
	_check(not battle.ledger.collectible_flags.has("chain_marks_target:stacked"),
		"连环印的待结算记录随自己那一份易伤一起清掉")
	_check(bool(battle.ledger.collectible_flags.get("chain_marks_received:stacked", false)),
		"本场永久记录在易伤消费后仍然保留")
	battle.queue_free()

	# 可达场景：同一目标第一次被选为转移目标并结算后，第二次必须跳过它。
	var repeat = _new_battle([&"col_chain_of_marks"])
	_add_player(repeat, "hero", 1000)
	var first_marked = _add_enemy(repeat, "first_marked", 100)
	var repeated = _add_enemy(repeat, "repeated", 5000)
	var spare = _add_enemy(repeat, "spare", 3000)
	repeat.statuses.apply_status(&"oathkeeper_mark", "hero", first_marked.actor_id, 1, 1)
	repeat._apply_damage(first_marked.actor_id, 200, "hero", "first_kill", "physical")
	_check(bool(repeat.ledger.collectible_flags.get("chain_marks_received:repeated", false)),
		"第一次转移把本场永久记录写到生命最高的敌人身上")
	repeat._apply_damage(repeated.actor_id, 1000, "hero", "consume_first_mark", "physical")
	_check(not repeat.ledger.collectible_flags.has("chain_marks_target:repeated"),
		"第一次的待结算记录随易伤消费而清除")
	_check(bool(repeat.ledger.collectible_flags.get("chain_marks_received:repeated", false)),
		"本场永久记录在战斗结束前一直存在")
	var second_marked = _add_enemy(repeat, "second_marked", 100)
	repeat.statuses.apply_status(&"oathkeeper_mark", "hero", second_marked.actor_id, 1, 1)
	repeat._apply_damage(second_marked.actor_id, 200, "hero", "second_kill", "physical")
	_check(not repeat.ledger.collectible_flags.has("collectible_vulnerability:col_chain_of_marks:repeated:%d" % repeat.turn_number),
		"同一目标第二次不会被选为转移目标")
	_check(is_equal_approx(float(repeat.ledger.collectible_flags.get("collectible_vulnerability:col_chain_of_marks:spare:%d" % repeat.turn_number, 0.0)), 0.10),
		"第二次转移改落到下一个未承受过连环印的候选")
	repeat.queue_free()

	# 过期键不参与叠加，并在结算时被顺手清掉。
	var stale = _new_battle([&"col_broken_mask"])
	_add_player(stale, "hero", 1000)
	var stale_target = _add_enemy(stale, "target", 5000)
	stale.turn_number = 2
	stale.ledger.collectible_flags["collectible_vulnerability:col_broken_mask:target:1"] = 0.20
	stale.ledger.collectible_flags["collectible_vulnerability:col_chain_of_marks:target:2"] = 0.18
	var before_stale: int = stale_target.health
	stale._apply_damage(stale_target.actor_id, 1000, "hero", "stale_hit", "physical")
	_check(before_stale - stale_target.health == 1180, "过期易伤键不参与本次结算")
	_check(not stale.ledger.collectible_flags.has("collectible_vulnerability:col_broken_mask:target:1"),
		"结算时顺手清掉该目标的过期键")
	stale.queue_free()



func _test_silent_judgment_cancels_empowered_intent_or_weakens_next_attack() -> void:
	var cancelled = _new_battle([&"col_silent_judgment"])
	var charged_enemy = _add_enemy(cancelled, "charged_enemy")
	var charged = BattleIntentScript.new("charged_intent", charged_enemy.actor_id, "charged_strike",
		BattleIntentScript.TargetMode.TILE_LOCKED, "", Vector2i.ZERO, [Vector2i.ZERO], 300, 1)
	charged.interruptible = true
	cancelled.intents.append(charged)
	cancelled._emit_event("enemy_skill_interrupted", charged_enemy.actor_id, "", "action=charged_strike reason=control")
	CollectibleBattleRuntimeScript.on_intents_planned(cancelled)
	_check(charged.state == BattleIntentScript.IntentState.CANCELED,
		"silent judgment cancels the interrupted elite's next interruptible empowered intent")
	_check(not cancelled.ledger.collectible_flags.has("silent_judgment_pending:%s" % charged_enemy.actor_id),
		"the pending judgment is consumed exactly once")
	cancelled.queue_free()

	var weakened = _new_battle([&"col_silent_judgment"])
	var enemy = _add_enemy(weakened, "enemy")
	var hero = _add_player(weakened, "hero", 1000)
	var basic = BattleIntentScript.new("basic_intent", enemy.actor_id, "basic_melee",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, hero.actor_id, hero.cell, [], 100, 1)
	weakened.intents.append(basic)
	weakened._emit_event("enemy_skill_interrupted", enemy.actor_id, "", "action=charged_strike reason=control")
	CollectibleBattleRuntimeScript.on_intents_planned(weakened)
	weakened._apply_damage(hero.actor_id, 100, enemy.actor_id, "basic_melee", "physical")
	_check(hero.health == 930, "when no empowered intent follows, silent judgment reduces the next attack by 30%")
	_check(not weakened.ledger.collectible_flags.has("silent_judgment_weakened:%s" % enemy.actor_id),
		"the fallback reduction is consumed by the enemy's next damaging action")
	weakened.queue_free()



func _test_warmth_flask_triggers_only_on_natural_dot_expiry() -> void:
	var battle = _new_battle([&"col_warmth_flask"])
	_add_player(battle, "dest_lee", 1000)
	var target = _add_enemy(battle, "target", 1000)
	battle._emit_event("status_expired", "dest_lee", target.actor_id, "status=dest_lee_ignition reason=natural", {
		"status_id": "dest_lee_ignition", "reason": "natural", "remaining_damage": 400,
	})
	_check(target.health == 820, "warmth flask converts half the final remaining ignition tick into capped ember damage")
	battle._emit_event("status_expired", "dest_lee", target.actor_id, "status=dest_lee_ignition reason=natural", {
		"status_id": "dest_lee_ignition", "reason": "natural", "remaining_damage": 400,
	})
	_check(target.health == 820, "warmth flask triggers only once per battle")
	battle.queue_free()

	var cleansed = _new_battle([&"col_warmth_flask"])
	_add_player(cleansed, "dest_lee", 1000)
	var safe_target = _add_enemy(cleansed, "safe_target", 1000)
	cleansed._emit_event("status_expired", "dest_lee", safe_target.actor_id, "status=dest_lee_ignition reason=cleansed", {
		"status_id": "dest_lee_ignition", "reason": "cleansed", "remaining_damage": 400,
	})
	_check(safe_target.health == 1000, "warmth flask does not trigger on cleanse or non-natural removal")
	cleansed.queue_free()


func _test_black_sun_fragment_transfers_and_subtracts_dot_damage() -> void:
	var battle = _new_battle([&"col_black_sun_fragment"])
	var lee = _add_player(battle, "dest_lee", 1000)
	lee.attack = 1000
	var source = _add_enemy(battle, "ignited", 5000)
	var first = _add_enemy(battle, "adjacent_a", 5000)
	var second = _add_enemy(battle, "adjacent_b", 5000)
	source.cell = Vector2i(3, 3)
	first.cell = Vector2i(4, 3)
	second.cell = Vector2i(3, 4)
	battle.statuses.apply_status(&"dest_lee_ignition", lee.actor_id, source.actor_id, 1, 2)
	var ignition = battle.statuses.get_status(source.actor_id, &"dest_lee_ignition")
	ignition.enemy_turns_remaining = 2
	battle.statuses.apply_status(&"stun", "hero", source.actor_id, 1, 1)
	battle._emit_event("status_applied", "hero", source.actor_id, "status=stun")
	var transferred: int = int(battle.ledger.collectible_flags.get("black_sun_dot_reduction:%s" % source.actor_id, 0))
	_check(transferred == 175, "black sun transfers 35% of the two remaining ignition ticks, within per-target caps")
	_check(first.health == 4880 and second.health == 4945,
		"black sun distributes the transferred amount across at most two adjacent enemies")
	DestLeeSkillEffectsScript.tick_ignition(battle)
	_check(source.health == 5000 - (250 - transferred),
		"the original ignition damage is reduced by exactly the amount transferred to neighbors")
	_check(int(battle.ledger.collectible_flags.get("black_sun_dot_reduction:%s" % source.actor_id, 0)) == 0,
		"the transferred-damage reduction is consumed by subsequent ignition ticks")
	battle.queue_free()


func _test_cinder_rebirth_converts_remaining_dot_on_death() -> void:
	var battle = _new_battle([&"col_cinder_rebirth"])
	var lee = _add_player(battle, "dest_lee", 1000)
	lee.attack = 1000
	_add_player(battle, "hero", 1000)
	var dead = _add_enemy(battle, "dot_dead", 100)
	var highest = _add_enemy(battle, "highest", 3000)
	_add_enemy(battle, "middle", 2000)
	battle.statuses.apply_status(&"dest_lee_ignition", lee.actor_id, dead.actor_id, 1, 2)
	var ignition = battle.statuses.get_status(dead.actor_id, &"dest_lee_ignition")
	ignition.enemy_turns_remaining = 2
	battle._apply_damage(dead.actor_id, 200, "hero", "finish_dot_target", "physical")
	_check(dead.is_defeated(), "the ignition carrier is defeated")
	_check(highest.health == 2800,
		"cinder rebirth converts 40% of remaining ignition damage into capped immediate damage on the healthiest enemy")
	battle.queue_free()



func _test_outside_mirror_repeats_damage_to_another_enemy_or_grants_fallback_shield() -> void:
	var battle = _new_battle([&"col_outside_mirror"])
	var hero = _add_player(battle, "hero", 1000)
	var recorded_enemy = _add_enemy(battle, "recorded_enemy", 3000)
	var secondary = _add_enemy(battle, "secondary", 3000)
	battle.turn_number = 1
	battle._emit_event("damage_applied", recorded_enemy.actor_id, hero.actor_id, "enemy public attack", {
		"public_intent": true, "damage_type": "magical", "applied": 100, "sequence": 10,
	})
	_check(bool(battle.ledger.collectible_flags.get("outside_mirror_recorded", false)),
		"outside mirror records the first enemy public damage intent")
	battle.turn_number = 2
	battle._apply_damage(recorded_enemy.actor_id, 400, hero.actor_id, "player_attack", "physical")
	_check(recorded_enemy.health == 2600 and secondary.health == 2860,
		"the next-turn hit mirrors 35% of its actual damage to another enemy using the recorded damage type")
	_check(bool(battle.ledger.collectible_triggered.get("outside_mirror", false)),
		"outside mirror can trigger only once per battle")
	battle.queue_free()

	var fallback = _new_battle([&"col_outside_mirror"])
	var fallback_hero = _add_player(fallback, "hero", 1000)
	var only_enemy = _add_enemy(fallback, "only_enemy", 3000)
	fallback.turn_number = 1
	fallback._emit_event("damage_applied", only_enemy.actor_id, fallback_hero.actor_id, "enemy public attack", {
		"public_intent": true, "damage_type": "physical", "applied": 100, "sequence": 11,
	})
	fallback.turn_number = 2
	fallback._apply_damage(only_enemy.actor_id, 200, fallback_hero.actor_id, "player_attack", "physical")
	_check(only_enemy.health == 2800 and only_enemy.shield == 150,
		"outside mirror grants 150 shield to the original target when no secondary enemy exists")
	fallback.queue_free()



func _test_gravity_well_pulls_one_adjacent_enemy_into_the_vacated_tile() -> void:
	var battle = _new_battle([&"col_gravity_well"])
	_add_player(battle, "hero", 1000)
	var dead = _add_enemy(battle, "dead", 100)
	var adjacent_a = _add_enemy(battle, "adjacent_a", 1000)
	var adjacent_b = _add_enemy(battle, "adjacent_b", 1000)
	dead.cell = Vector2i(3, 3)
	adjacent_a.cell = Vector2i(3, 2)
	adjacent_b.cell = Vector2i(4, 3)
	battle._apply_damage(dead.actor_id, 200, "hero", "finish_enemy", "physical")
	_check(dead.is_defeated(), "the first enemy is defeated")
	_check(adjacent_a.cell == Vector2i(3, 3) and adjacent_b.cell == Vector2i(4, 3),
		"gravity well pulls one adjacent enemy into the nearest newly empty tile without collisions")
	_check(bool(battle.ledger.collectible_triggered.get("gravity_well", false)),
		"gravity well spends its one battle trigger after a successful pull")
	battle.queue_free()



func _test_final_moment_is_an_active_skill_with_deferred_cost_and_ap_penalty() -> void:
	var battle = _new_battle([&"col_final_moment"])
	var hero = _add_player(battle, "hero", 1000)
	var enemy = _add_enemy(battle, "enemy", 3000)
	battle.active_character_id = hero.actor_id
	battle.phase = ControllerScript.BattlePhase.PLAYER
	battle.ap.maximum = 3
	battle.ap.current = 2
	var entries: Array = SkillBarViewScript.build_entries(battle)
	var final_entry: Dictionary = {}
	for entry in entries:
		if str(entry.get("id", "")) == "col_final_moment":
			final_entry = entry
	_check(not final_entry.is_empty(), "final moment appears as an active button in the skill dock")
	_check(SkillBarViewScript.is_affordable(battle, final_entry), "final moment is available before activation")
	_check(battle.request_skill(&"col_final_moment"), "the active final moment command succeeds")
	_check(battle.ap.current == 4, "final moment immediately grants up to two temporary AP")
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(battle, hero, enemy, "test_attack"), 1.25),
		"final moment increases this turn's outgoing damage by 25%")
	_check(not SkillBarViewScript.is_affordable(battle, final_entry), "final moment cannot be activated twice")
	battle._emit_event("turn_ended", hero.actor_id, "", "turn=1", {"ap_remaining": 0})
	_check(hero.health == 880, "final moment's end-turn cost removes 12% max health without killing")
	_check(bool(battle.ledger.collectible_flags.get("final_moment_ap_penalty_pending", false)),
		"final moment schedules its next-turn AP cap penalty")
	battle.turn_number = 2
	battle.ap.current = 5
	battle._emit_event("player_turn_started", hero.actor_id, "", "turn=2")
	_check(battle.ap.maximum == 2 and battle.ap.current == 4,
		"the next player turn temporarily lowers the AP cap by one")
	battle._emit_event("turn_ended", hero.actor_id, "", "turn=2", {"ap_remaining": 0})
	_check(battle.ap.maximum == 3, "the AP cap returns to normal after the penalty turn")
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(battle, hero, enemy, "test_attack"), 1.0),
		"the 25% damage boost expires at the end of the activation turn")
	battle.queue_free()



func _test_warmth_flask_is_emitted_by_natural_ignition_expiration() -> void:
	var battle = _new_battle([&"col_warmth_flask"])
	var lee = _add_player(battle, "dest_lee", 1000)
	lee.attack = 1000
	battle.active_character_id = lee.actor_id
	var target = _add_enemy(battle, "target", 5000)
	battle.statuses.apply_status(&"dest_lee_ignition", lee.actor_id, target.actor_id, 1, 2)
	var ignition = battle.statuses.get_status(target.actor_id, &"dest_lee_ignition")
	ignition.enemy_turns_remaining = 1
	battle.turn_number = 1
	battle.phase = ControllerScript.BattlePhase.ENEMY
	IntentResolverScript.finish_phase(battle)
	_check(target.health == 4625,
		"natural final ignition tick deals 250 damage and warmth flask adds half of that tick as 125 ember damage")
	_check(not battle.statuses.has_status(target.actor_id, &"dest_lee_ignition"),
		"the ignition status is removed after its natural final tick")
	_check(bool(battle.ledger.collectible_triggered.get("warmth_flask", false)),
		"the natural expiry event consumes warmth flask's one-battle trigger")
	battle.queue_free()



func _test_echo_shell_copies_only_the_ultimate_taunt_to_another_ally() -> void:
	var battle = _new_battle([&"col_echo_shell"])
	var caster = _add_player(battle, "caster", 1000)
	var ally = _add_player(battle, "ally", 1000)
	var enemy = _add_enemy(battle, "enemy", 5000)
	caster.cell = Vector2i(0, 0)
	enemy.cell = Vector2i(6, 6)
	caster.character_id = "sevrin"
	caster.ultimate_energy_max = 4
	caster.ultimate_energy = 4
	battle.active_character_id = caster.actor_id
	battle.phase = ControllerScript.BattlePhase.PLAYER
	battle.ap.current = battle.ap.maximum
	_check(battle.request_absolute_guard(), "the ultimate skill resolves successfully")
	var caster_guard = battle.statuses.get_status(caster.actor_id, &"absolute_guard")
	var ally_guard = battle.statuses.get_status(ally.actor_id, &"absolute_guard")
	_check(caster_guard != null and caster_guard.enemy_turns_remaining == 2,
		"the original ultimate keeps its full two-phase taunt")
	_check(ally_guard != null and ally_guard.enemy_turns_remaining == 1,
		"echo shell copies only the non-damage taunt at half duration to another ally")
	_check(bool(battle.ledger.collectible_triggered.get("echo_shell", false)),
		"echo shell triggers only once after a successful ultimate")
	battle.queue_free()



func _test_mirror_tax_reserves_coins_or_nonlethal_health_and_boosts_skill_effects() -> void:
	var battle = _new_battle([&"col_mirror_tax"])
	var hero = _add_player(battle, "hero", 1000)
	var enemy = _add_enemy(battle, "enemy", 3000)
	hero.health = 500
	battle.active_character_id = hero.actor_id
	battle.phase = ControllerScript.BattlePhase.PLAYER
	battle.ledger.collectible_flags["mirror_tax_coins"] = 12
	var context: Dictionary = CollectibleBattleRuntimeScript.begin_mirror_tax(battle, &"test_skill")
	_check(bool(context.get("boosted", false)) and is_equal_approx(hero.skill_non_damage_multiplier, 1.25),
		"mirror tax reserves 12 coins and raises non-damage output by 25% during the first skill")
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(battle, hero, enemy, "test_skill"), 1.15),
		"mirror tax raises the reserved skill's damage by 15%")
	hero.grant_shield(100)
	var heal_result: Dictionary = HealingPipelineScript.apply(battle, hero.actor_id, 100, hero.actor_id, "test_skill")
	_check(hero.shield == 125 and int(heal_result.get("healing", 0)) == 125,
		"mirror tax scales shield and healing effects by 25%")
	CollectibleBattleRuntimeScript.finish_mirror_tax(battle, context, true)
	_check(is_equal_approx(hero.skill_non_damage_multiplier, 1.0),
		"the non-damage multiplier is removed immediately after skill resolution")
	battle._emit_event("turn_ended", hero.actor_id, "", "turn=1")
	_check(int(battle.ledger.collectible_flags.get("mirror_tax_coins", -1)) == 0,
		"reserved coins are deducted at turn end")
	_check(not CollectibleBattleRuntimeScript.begin_mirror_tax(battle, &"second_skill").get("started", false),
		"mirror tax only applies to the first successful skill in a turn")
	battle.queue_free()

	var health_cost = _new_battle([&"col_mirror_tax"])
	var caster = _add_player(health_cost, "caster", 1000)
	var target = _add_enemy(health_cost, "target", 3000)
	caster.health = 1000
	health_cost.active_character_id = caster.actor_id
	health_cost.phase = ControllerScript.BattlePhase.PLAYER
	health_cost.ledger.collectible_flags["mirror_tax_coins"] = 0
	var health_context: Dictionary = CollectibleBattleRuntimeScript.begin_mirror_tax(health_cost, &"test_skill")
	_check(bool(health_context.get("boosted", false)), "mirror tax falls back to a 60-health reservation when coins are insufficient")
	CollectibleBattleRuntimeScript.finish_mirror_tax(health_cost, health_context, true)
	health_cost._emit_event("turn_ended", caster.actor_id, "", "turn=1")
	_check(caster.health == 940, "the reserved 60 health is paid at turn end without killing the caster")
	health_cost.queue_free()

	var unpaid = _new_battle([&"col_mirror_tax"])
	var fragile = _add_player(unpaid, "fragile", 1000)
	fragile.health = 60
	unpaid.active_character_id = fragile.actor_id
	unpaid.phase = ControllerScript.BattlePhase.PLAYER
	unpaid.ledger.collectible_flags["mirror_tax_coins"] = 0
	var unpaid_context: Dictionary = CollectibleBattleRuntimeScript.begin_mirror_tax(unpaid, &"test_skill")
	_check(not bool(unpaid_context.get("boosted", false)), "if neither price can be paid, the skill receives no enhancement")
	CollectibleBattleRuntimeScript.finish_mirror_tax(unpaid, unpaid_context, true)
	unpaid._emit_event("turn_ended", fragile.actor_id, "", "turn=1")
	_check(fragile.health == 60, "an unaffordable mirror tax does not charge health")
	unpaid.queue_free()

	var routed = _new_battle([&"col_mirror_tax"])
	var routed_caster = _add_player(routed, "routed_caster", 1000)
	var far_enemy = _add_enemy(routed, "far_enemy", 3000)
	far_enemy.cell = Vector2i(6, 6)
	routed_caster.character_id = "sevrin"
	routed_caster.ultimate_energy_max = 4
	routed_caster.ultimate_energy = 4
	routed.active_character_id = routed_caster.actor_id
	routed.phase = ControllerScript.BattlePhase.PLAYER
	routed.ap.current = routed.ap.maximum
	routed.ledger.collectible_flags["mirror_tax_coins"] = 12
	_check(routed.request_skill(&"absolute_guard"), "the normal battle controller skill request still resolves with mirror tax owned")
	_check(str(routed.ledger.collectible_flags.get("mirror_tax_pending_cost_type", "")) == "coins",
		"the battle controller reserves the coin cost for a real skill")
	routed._emit_event("turn_ended", routed_caster.actor_id, "", "turn=1")
	_check(int(routed.ledger.collectible_flags.get("mirror_tax_coins", -1)) == 0,
		"the controller-integrated reservation is paid at turn end")
	routed.queue_free()



func _test_endless_equation_resolves_three_distinct_tags_once_per_battle() -> void:
	var battle = _new_battle([&"col_endless_equation"])
	var hero = _add_player(battle, "hero", 1000)
	var marked = _add_enemy(battle, "marked", 5000)
	var other = _add_enemy(battle, "other", 5000)
	battle.active_character_id = hero.actor_id
	battle.ap.current = 0
	battle.ledger.collectible_flags["mirror_tax_coins"] = 10
	battle.statuses.apply_status(&"dest_lee_ignition", hero.actor_id, marked.actor_id, 1, 2)
	battle.statuses.apply_status(&"stun", hero.actor_id, marked.actor_id, 1, 1)
	battle.statuses.apply_status(&"poison", hero.actor_id, other.actor_id, 1, 1)
	CollectibleBattleRuntimeScript._record_endless_equation_tag(battle, "exploration_fate")
	CollectibleBattleRuntimeScript._record_endless_equation_tag(battle, "rhythm_scheduling")
	_check(not bool(battle.ledger.collectible_triggered.get("endless_equation", false)),
		"two different mechanism tags are not enough to resolve the equation")
	CollectibleBattleRuntimeScript._record_endless_equation_tag(battle, "status_chain")
	_check(bool(battle.ledger.collectible_triggered.get("endless_equation", false)),
		"the third distinct tag resolves Endless Equation")
	_check(int(battle.ledger.collectible_flags.get("mirror_tax_coins", 0)) == 70,
		"exploration fate adds 60 coins to the battle wallet")
	_check(battle.ap.current == 1, "rhythm scheduling grants one temporary AP")
	_check(marked.health == 4780 and other.health == 5000,
		"status chain deals 220 true damage to the enemy with the most negative statuses")
	var tags_before: Array = battle.ledger.collectible_flags.get("endless_equation_tags", []).duplicate()
	CollectibleBattleRuntimeScript._record_endless_equation_tag(battle, "team_synergy")
	_check(tags_before.size() == 3 and battle.ledger.collectible_flags.get("endless_equation_tags", []).size() == 3,
		"duplicate or later tags cannot retrigger the once-per-battle equation")
	battle.queue_free()



func _test_silent_judgment_falls_back_to_weakened_next_attack() -> void:
	var battle = _new_battle([&"col_silent_judgment"])
	var hero = _add_player(battle, "hero", 1000)
	var enemy = _add_enemy(battle, "enemy", 1000)
	battle._emit_event("enemy_skill_interrupted", enemy.actor_id, "", "action=charge reason=knockback")
	_check(bool(battle.ledger.collectible_flags.get("silent_judgment_pending:enemy", false)),
		"successful interrupt arms Silent Judgment for the next intent plan")
	battle.intents.clear()
	CollectibleBattleRuntimeScript.on_intents_planned(battle)
	_check(bool(battle.ledger.collectible_flags.get("silent_judgment_weakened:enemy", false)),
		"when no eligible empowered intent exists, Silent Judgment weakens the enemy's next attack")
	var before: int = hero.health
	var reduction: int = CollectibleBattleRuntimeScript.preview_incoming_flat_reduction(battle, hero, enemy, 300, "physical")
	_check(reduction > 0, "the next attack receives a visible 30% damage reduction")
	battle._apply_damage(hero.actor_id, 100, enemy.actor_id, "enemy_multi_hit", "physical", true, "intent_multi")
	_check(bool(battle.ledger.collectible_flags.get("silent_judgment_weakened:enemy", false)),
		"the weakened state remains active across hits in the same enemy action")
	battle._apply_damage(hero.actor_id, 100, enemy.actor_id, "enemy_multi_hit", "physical", true, "intent_multi")
	_check(hero.health > before - 200, "both hits in the weakened attack deal 30% less damage")
	battle._emit_event("enemy_action_resolved", enemy.actor_id, hero.actor_id, "enemy_multi_hit")
	_check(not bool(battle.ledger.collectible_flags.get("silent_judgment_weakened:enemy", false)),
		"the fallback is consumed after the enemy action resolves")
	battle.queue_free()



func _test_shared_pulse_recognizes_each_playable_character_ultimate() -> void:
	var cases: Array[Dictionary] = [
		{"character": "sevrin", "skill": "absolute_guard"},
		{"character": "sakura", "skill": "sakura_endless_fragrance"},
		{"character": "dest_lee", "skill": "dest_lee_daybreak_ends"},
	]
	for item in cases:
		var battle = _new_battle([&"col_shared_pulse"])
		var caster = _add_player(battle, "caster", 1000)
		caster.character_id = str(item["character"])
		var ally = _add_player(battle, "ally", 1000)
		battle._emit_event("skill_resolved", caster.actor_id, caster.actor_id, "skill=%s ap=2" % str(item["skill"]))
		_check(ally.shield == 120, "%s ultimate activates shared pulse" % str(item["character"]))
		battle.queue_free()


func _test_echo_shell_copies_dest_lee_ultimate_ignition_to_one_other_enemy() -> void:
	var battle = _new_battle([&"col_echo_shell"])
	var lee = _add_player(battle, "lee", 1000)
	lee.character_id = "dest_lee"
	lee.ultimate_energy_max = 5
	lee.ultimate_energy = 5
	var first = _add_enemy(battle, "first", 5000)
	var second = _add_enemy(battle, "second", 5000)
	first.cell = Vector2i(2, 0)
	second.cell = Vector2i(6, 6)
	lee.cell = Vector2i(0, 0)
	battle.active_character_id = lee.actor_id
	battle.phase = ControllerScript.BattlePhase.PLAYER
	battle.ap.current = battle.ap.maximum
	_check(battle.request_skill(&"dest_lee_daybreak_ends", "", Vector2i(2, 0)),
		"Dest Lee's ultimate resolves with Echo Shell owned")
	var original = battle.statuses.get_status(first.actor_id, &"dest_lee_ignition")
	var copied = battle.statuses.get_status(second.actor_id, &"dest_lee_ignition")
	_check(original != null and original.enemy_turns_remaining == 2,
		"the ultimate's original ignition keeps its normal duration")
	_check(copied != null and copied.enemy_turns_remaining == 1,
		"Echo Shell copies one ignition effect at half duration to another legal enemy")
	_check(bool(battle.ledger.collectible_triggered.get("echo_shell", false)),
		"the copied ultimate side effect consumes Echo Shell's once-per-battle trigger")
	battle.queue_free()


## 描述里的「额外伤害上限 N」：约束的是这件藏品额外贡献的伤害，不是总伤害。
## 改前一次 5000 的命中会被「+12%，上限 120」放大成 5600，多打 600。
func _test_collectible_extra_damage_respects_its_cap() -> void:
	var battle = _new_battle([&"col_hunters_lens"])
	var hero = _add_player(battle, "hero", 1000)
	var enemy = _add_enemy(battle, "enemy", 20000)
	enemy.skill_charge = 1
	_check(is_equal_approx(CollectibleBattleRuntimeScript.outgoing_damage_multiplier(battle, hero, enemy, "test_attack"), 1.12),
		"the lens still reports its 12% bonus")
	battle.queue_free()
	# 镜片每回合只有两次预算，所以大伤害与小伤害各用一场。
	var heavy = _new_battle([&"col_hunters_lens"])
	var heavy_hero = _add_player(heavy, "hero", 1000)
	var heavy_enemy = _add_enemy(heavy, "enemy", 20000)
	heavy_enemy.skill_charge = 1
	_check(CollectibleBattleRuntimeScript.apply_outgoing_damage(heavy, heavy_hero, heavy_enemy, "test_heavy", 5000) == 5120,
		"a 5000 hit gains only 120 from the capped collectible instead of 600")
	heavy.queue_free()
	var light = _new_battle([&"col_hunters_lens"])
	var light_hero = _add_player(light, "hero", 1000)
	var light_enemy = _add_enemy(light, "enemy", 20000)
	light_enemy.skill_charge = 1
	_check(CollectibleBattleRuntimeScript.apply_outgoing_damage(light, light_hero, light_enemy, "test_light", 100) == 112,
		"a small hit keeps its full percentage bonus because it is under the cap")
	light.queue_free()


## 两件有上限的藏品同时生效：各自按自己的上限截断，再相加。
func _test_capped_sources_share_their_caps_as_a_sum() -> void:
	var battle = _new_battle([&"col_hunters_lens", &"col_silent_spur"])
	var hero = _add_player(battle, "hero", 1000)
	var enemy = _add_enemy(battle, "enemy", 20000)
	enemy.skill_charge = 1
	battle.ledger.collectible_flags["silent_spur_ready:%s" % hero.actor_id] = true
	# 5000 * 12% = 600，两件各自截到 120，合计 240。
	_check(CollectibleBattleRuntimeScript.apply_outgoing_damage(battle, hero, enemy, "test_attack", 5000) == 5240,
		"two capped sources each take their own cap, then add up")
	battle.queue_free()
	# 没有上限的来源不受影响：饥饿之刃 +12% 仍按比例放大。
	var plain = _new_battle([&"col_hungry_blade"])
	var plain_hero = _add_player(plain, "hero", 1000)
	var plain_enemy = _add_enemy(plain, "enemy", 20000)
	_check(CollectibleBattleRuntimeScript.apply_outgoing_damage(plain, plain_hero, plain_enemy, "test_attack", 5000) == 5600,
		"an uncapped source keeps its full percentage bonus on a large hit")
	plain.queue_free()


## 镜税那类技能增幅会把 `skill_non_damage_multiplier` 拉到 1.25，藏品护盾是
## 固定数值，不该被再乘一遍（直接 grant_shield 会让「上限 260」变成 325）。
func _test_stoneheart_shield_ignores_skill_multipliers() -> void:
	var battle = _new_battle([&"col_undying_stoneheart"])
	var target = _add_player(battle, "target", 400)
	target.skill_non_damage_multiplier = 1.25
	battle._emit_event("healing_applied", "healer", "target", "taxed heal",
		{"applied": 200, "scaled": 200, "health": target.health, "max_health": target.max_health})
	_check(target.shield == 80, "the fixed 40% shield is not multiplied by the skill buff")
	battle.queue_free()


## 燃命契约以生命为代价：这笔血要进本场承伤，否则战后统计会少算。
func _test_burning_contract_cost_counts_as_damage_taken() -> void:
	var battle = _new_battle([&"col_burning_contract"])
	var hero = _add_player(battle, "hero", 1000)
	var enemy = _add_enemy(battle, "enemy", 5000)
	battle.statuses.apply_status(&"dest_lee_ignition", hero.actor_id, enemy.actor_id, 1, 2)
	var before: int = battle.damage_taken
	battle._apply_damage(enemy.actor_id, 1000, hero.actor_id, "contract_probe", "physical")
	_check(hero.health == 960, "burning contract pays 4% of the holder's max health")
	_check(battle.damage_taken == before + 40, "the price is counted in the run's damage taken")
	battle.queue_free()


## 技能铭文：过去先 `remove_at` 再判断 mod_id，空 id 或已拥有的铭文会被吃掉
## 却什么也不做；`actor == null` 时专属检查又被跳过。现在先校验后消耗。
func _test_skill_upgrade_items_are_validated_before_consumption() -> void:
	var battle = _new_battle([])
	var state = battle.run_state
	state.mods.append(&"probe_mod")
	state.add_to_backpack({"id": &"upgrade_owned", "kind": "skill_upgrade", "name": "已拥有铭文", "mod_id": &"probe_mod"})
	var owned_message: String = state.use_backpack_item(0, battle, null)
	_check(state.backpack.size() == 1 and owned_message.contains("未消耗"),
		"an already-owned upgrade is not consumed")
	state.backpack.clear()
	state.add_to_backpack({"id": &"upgrade_empty", "kind": "skill_upgrade", "name": "空铭文"})
	var empty_message: String = state.use_backpack_item(0, battle, null)
	_check(state.backpack.size() == 1 and empty_message.contains("未消耗"),
		"an upgrade without a mod id is not consumed")
	state.backpack.clear()
	state.add_to_backpack({"id": &"upgrade_bound", "kind": "skill_upgrade", "name": "专属铭文",
		"mod_id": &"bound_mod", "character_id": &"sakura"})
	state.use_backpack_item(0, battle, null)
	_check(state.backpack.size() == 1, "a character-bound upgrade is refused when there is no acting character")
	battle.queue_free()
