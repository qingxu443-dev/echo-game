extends "res://tests/framework/test_case.gd"

## Batch 2 audit regressions: battle correctness, 3x3 boss targeting, knockback, and collectible runtime.

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const IntentPlannerScript = preload("res://scripts/battle/intent_planner.gd")
const CollectibleRuntimeScript = preload("res://scripts/battle/spring_collectible_battle_runtime.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const BoardThreatViewScript = preload("res://scripts/ui/board_threat_view.gd")
const HudViewScript = preload("res://scripts/ui/hud_view.gd")


func _run() -> void:
	_test_body_block_resolves_once()
	_test_mushroom_boss_targeting_and_ui()
	_test_knockback_collision_interrupts_charge()
	_test_ground_pulse_charge_gating()
	_test_dead_caster_aborts_multihit_segments()
	_test_core_pipeline_fixes()
	_test_collectible_runtime_fixes()


func _new_battle() -> BattleController:
	var b := ControllerScript.new()
	b.run_state = RunState.new()
	b.run_state.reset()
	root.add_child(b)
	return b


## A broken redirect used to leave the same intent ACTIVE indefinitely.
## Step it explicitly so a regression fails here instead of hanging the suite.
func _test_body_block_resolves_once() -> void:
	for action in ["basic_melee", "shadow_raid"]:
		var b := _new_battle()
		_check(b.start_encounter(Vector2i(3, 4), [Vector2i(3, 1)], [], ["petal_archer"], ["sevrin"]), "body block fixture " + action)
		b.beacons.clear()
		var hero: BattleActor = b.get_active_character()
		var enemy: BattleActor = b.get_actor("petal_archer_00")
		var raid: bool = action == "shadow_raid"
		var mode := BattleIntent.TargetMode.ACTOR_LOCKED if raid else BattleIntent.TargetMode.TILE_LOCKED
		var intent := BattleIntent.new("blocked", enemy.actor_id, action, mode, hero.actor_id if raid else "", hero.cell, [hero.cell], 300)
		intent.move_path.assign([Vector2i(3, 2), Vector2i(3, 3)])
		b.intents.assign([intent])
		_check(b.request_player_move([Vector2i(3, 3)]) and b.start_enemy_phase_stepped(), "step into forecast path")
		var before := hero.health
		_check(b.resolve_next_enemy_intent() and intent.state == BattleIntent.IntentState.RESOLVED, "blocking consumes the action " + action)
		_check(enemy.cell == Vector2i(3, 2) and intent.target_actor_id == hero.actor_id and intent.target_cell == hero.cell and intent.affected_cells == [hero.cell], "redirect matches the blocker and stops adjacent")
		var after := hero.health
		_check(after < before and not b.resolve_next_enemy_intent() and hero.health == after, "cannot apply the interception twice")
		b.finish_enemy_phase_stepped()
		_check(b.phase == b.BattlePhase.PLAYER and b.turn_number == 2, "player regains control on turn two")
		b.free()


func _test_mushroom_boss_targeting_and_ui() -> void:
	# Sevrin judgment_mark_v2 and absolute_guard vs 3x3 mushroom_boss at (4,3)
	var b := _new_battle()
	_check(b.start_encounter(Vector2i(4, 5), [Vector2i(4, 3)], [], ["mushroom_boss"], ["sevrin"]), "mushroom boss fight starts for Sevrin")
	b.beacons.clear()
	var sevrin: BattleActor = b.get_actor("sevrin")
	var boss: BattleActor = b.get_actor("mushroom_boss_00")
	var hp_before := boss.health
	_check(b.request_skill(&"oathkeeper_judgment_mark", boss.actor_id), "Sevrin judgment_mark_v2 hits 3x3 mushroom_boss from adjacent edge")
	_check(boss.health < hp_before and b.statuses.has_status(boss.actor_id, &"oathkeeper_mark"), "judgment_mark_v2 deals damage and marks 3x3 boss")
	sevrin.ultimate_energy = sevrin.ultimate_energy_max
	var hp_before_ult := boss.health
	_check(b.request_skill(&"absolute_guard", ""), "Sevrin absolute_guard casts adjacent to 3x3 boss")
	_check(boss.health < hp_before_ult, "absolute_guard hits 3x3 mushroom_boss via occupied_cells")

	# UI hover focus & mushroom threat labels
	var slam := BattleIntent.new("m_slam", boss.actor_id, "mushroom_cap_slam", BattleIntent.TargetMode.AREA_LOCKED, "", Vector2i(4, 5), [Vector2i(4, 5)], 900, 0, "physical")
	b.intents = [slam]
	var fx := {"hover_cell": Vector2i(3, 2)}
	var focused := BoardThreatViewScript._focused_source_ids(b, fx)
	_check(focused.has(boss.actor_id), "BoardThreatView focuses 3x3 boss when hovering perimeter cell (3,2)")
	var inspected = HudViewScript._pick_inspected_enemy(b, fx)
	_check(inspected != null and inspected.actor_id == boss.actor_id, "HudView inspects 3x3 boss when hovering perimeter cell (3,2)")
	var threats := BoardThreatViewScript.incoming_threats_at(b, Vector2i(4, 5))
	_check(int(threats.get("total_dmg", 0)) > 0 and int(threats.get("hit_count", 0)) == 1, "BoardThreatView includes mushroom_cap_slam in incoming threats", str(threats))
	_check(HudViewScript.action_description("mushroom_cap_slam") != "敌方正在准备行动。", "HudView provides dedicated description for mushroom_cap_slam")
	_check(HudViewScript.action_description("mushroom_spore_erosion") != "敌方正在准备行动。", "HudView provides dedicated description for mushroom_spore_erosion")
	b.queue_free()

	# Sakura flowing_wind (by perimeter cell and by actor_id) + echo_return vs 3x3 boss
	var sb := _new_battle()
	var sb_events: Array[Dictionary] = []
	sb.battle_event.connect(func(ev: Dictionary): sb_events.append(ev))
	_check(sb.start_encounter(Vector2i(4, 6), [Vector2i(4, 3)], [], ["mushroom_boss"], ["sakura"]), "mushroom boss fight starts for Sakura")
	sb.beacons.clear()
	var s_boss: BattleActor = sb.get_actor("mushroom_boss_00")
	var hp0 := s_boss.health
	_check(sb.request_skill(&"sakura_flowing_wind", "", Vector2i(4, 4)), "Sakura flowing_wind aiming boss perimeter cell (4,4) succeeds")
	_check(s_boss.health < hp0, "Sakura flowing_wind deals damage to 3x3 boss when aiming perimeter cell")
	var hp1 := s_boss.health
	_check(sb.request_skill(&"sakura_pierce_blossom", s_boss.actor_id), "Sakura pierce_blossom hits marked 3x3 boss")
	var echo_fired := false
	for ev in sb_events:
		if str(ev.get("type", "")) == "counter_resolved" and str(ev.get("detail", "")).contains("sakura_echo_return"):
			echo_fired = true
	_check(echo_fired and s_boss.health < hp1, "Sakura echo_return triggers against marked 3x3 boss")
	sb.queue_free()

	# Dest Lee city_burn splash from adjacent ignited spore onto 3x3 boss
	var db := _new_battle()
	_check(db.start_encounter(Vector2i(1, 6), [Vector2i(4, 3), Vector2i(2, 3)], [], ["mushroom_boss", "mushroom_spore"], ["dest_lee"]), "mushroom boss + spore fight starts for Dest Lee")
	db.beacons.clear()
	var d_boss: BattleActor = db.get_actor("mushroom_boss_00")
	var d_spore: BattleActor = db.get_actor("mushroom_spore_01")
	db.statuses.apply_status(&"dest_lee_ignition", "dest_lee", d_spore.actor_id, 1, 2, -1, &"", &"add")
	var boss_hp := d_boss.health
	_check(db.request_skill(&"dest_lee_city_burn", ""), "Dest Lee city_burn detonates ignited spore adjacent to 3x3 boss")
	_check(d_boss.health < boss_hp, "city_burn splashes onto 3x3 boss from adjacent ignited spore")
	db.queue_free()


func _test_knockback_collision_interrupts_charge() -> void:
	# Wall slam interrupts crimson_sword_guard charged_strike
	var b := _new_battle()
	_check(b.start_encounter(Vector2i(2, 3), [Vector2i(1, 3)], [Vector2i(0, 3)], ["crimson_sword_guard"], ["sevrin"]), "wall knockback test starts")
	b.beacons.clear()
	var guard: BattleActor = b.get_actor("crimson_sword_guard_00")
	guard.skill_charge = guard.skill_charge_max
	b.intents = IntentPlannerScript.plan(b)
	_check(not b.intents.is_empty() and b.intents[0].action_id == "charged_strike" and b.intents[0].interruptible, "guard telegraphs interruptible charged_strike")
	_check(b.request_skill(&"oathblade", guard.actor_id), "Sevrin slams charging guard into wall")
	_check(guard.skill_charge == 0 and b.intents[0].state == BattleIntent.IntentState.CANCELED, "wall slam interrupts charged_strike and resets charge")
	b.queue_free()

	# Unit collision interrupts charged_strike
	var b2 := _new_battle()
	_check(b2.start_encounter(Vector2i(3, 3), [Vector2i(2, 3), Vector2i(1, 3)], [], ["crimson_sword_guard", "vanguard"], ["sevrin"]), "unit knockback test starts")
	b2.beacons.clear()
	var guard2: BattleActor = b2.get_actor("crimson_sword_guard_00")
	guard2.skill_charge = guard2.skill_charge_max
	b2.intents = IntentPlannerScript.plan(b2)
	var charge_intent: BattleIntent = null
	for it in b2.intents:
		if it.source_actor_id == guard2.actor_id and it.action_id == "charged_strike":
			charge_intent = it
	_check(charge_intent != null and charge_intent.interruptible, "guard2 telegraphs interruptible charged_strike")
	_check(b2.request_skill(&"oathblade", guard2.actor_id), "Sevrin slams guard2 into vanguard")
	_check(guard2.skill_charge == 0 and charge_intent.state == BattleIntent.IntentState.CANCELED, "unit slam interrupts charged_strike and resets charge")
	b2.queue_free()


func _test_ground_pulse_charge_gating() -> void:
	var b := _new_battle()
	_check(b.start_encounter(Vector2i(1, 1), [Vector2i(4, 1)], [], ["area_controller"], ["sevrin"]), "area_controller charge test starts")
	b.beacons.clear()
	var caster: BattleActor = b.get_actor("area_controller_00")
	caster.skill_charge = 0
	var low_intents := IntentPlannerScript.plan(b)
	_check(low_intents.size() == 1 and low_intents[0].action_id == "echo_bolt", "uncharged area_controller falls back to echo_bolt", str(low_intents[0].action_id if not low_intents.is_empty() else ""))
	caster.skill_charge = caster.skill_charge_max
	var full_intents := IntentPlannerScript.plan(b)
	_check(full_intents.size() == 1 and full_intents[0].action_id == "ground_pulse", "full-charge area_controller telegraphs ground_pulse")
	b.queue_free()


func _test_dead_caster_aborts_multihit_segments() -> void:
	var b := _new_battle()
	var events: Array[Dictionary] = []
	b.battle_event.connect(func(ev: Dictionary): events.append(ev))
	_check(b.start_encounter(Vector2i(3, 4), [Vector2i(3, 3)], [], ["crimson_sword_guard"], ["sakura", "sevrin"], [Vector2i(2, 4)]), "dead caster segment test starts")
	b.beacons.clear()
	var sakura: BattleActor = b.get_actor("sakura")
	var guard: BattleActor = b.get_actor("crimson_sword_guard_00")
	sakura.health = 1
	guard.melee_tolerance = guard.melee_tolerance_max - 1
	var hits_on_guard := 0
	b.request_skill(&"sakura_falling_petals", "", Vector2i(3, 3))
	for ev in events:
		if str(ev.get("type", "")) == "damage_applied" and str(ev.get("target_id", "")) == guard.actor_id and str(ev.get("actor_id", "")) == "sakura":
			hits_on_guard += 1
	_check(not sakura.is_alive(), "Sakura dies to tolerance_counter on hit 1")
	_check(hits_on_guard == 1, "dead caster does not resolve segments 2 and 3 after dying to tolerance_counter", "hits=%d" % hits_on_guard)
	b.queue_free()


func _test_core_pipeline_fixes() -> void:
	# APBudget.refund works with Angry Mushroom overflow
	var ap := APBudget.new(3)
	ap.food_bonus = 5
	ap.current = 8
	_check(ap.spend(1) and ap.current == 7, "spend 1 from 8 overflow AP")
	_check(ap.refund(1) and ap.current == 8, "APBudget.refund succeeds up to temporary_maximum()")

	# BattleActor flat reduction to 0 => hit=false, immune=false
	var hero := BattleActor.new("sevrin", "player", Vector2i(1, 1), 1000, "sevrin", 500, 0, 0)
	hero.enchanted_rice_turns = 3
	var res := hero.apply_damage_with_result(100, "true", 0, [], 1.0, 200)
	_check(not bool(res.get("hit", true)) and not bool(res.get("immune", true)) and int(res.get("final_damage", -1)) == 0,
		"flat reduction to 0 returns hit=false and immune=false even with enchanted_rice_turns > 0")

	# sakura_flowing_wind_extreme breaks boss armor
	var b := _new_battle()
	_check(b.start_encounter(Vector2i(3, 5), [Vector2i(3, 3)], [], ["boss_petalfall"], ["sakura"]), "extreme flowing wind armor break test starts")
	b.beacons.clear()
	var sakura: BattleActor = b.get_actor("sakura")
	var boss: BattleActor = b.get_actor("boss_petalfall_00")
	sakura.resource_current = sakura.resource_max
	var armor_before := boss.armor_layers
	_check(b.request_skill(&"sakura_flowing_wind", boss.actor_id), "Extreme flowing wind executes on boss")
	_check(boss.armor_layers == armor_before - 1, "Extreme flowing wind follow-up breaks 1 boss armor layer", "before=%d after=%d" % [armor_before, boss.armor_layers])
	b.queue_free()

	# col_salt_of_mercy not burned by full-HP no-op heal
	var hb := _new_battle()
	hb.run_state.collectible_ids.assign([&"col_salt_of_mercy"])
	_check(hb.start_encounter(Vector2i(2, 5), [Vector2i(2, 2)], [], ["vanguard"], ["sevrin"]), "salt_of_mercy test starts")
	var h: BattleActor = hb.get_actor("sevrin")
	var noop := HealingPipelineScript.apply(hb, "sevrin", 100, "sevrin", "test_heal")
	_check(not bool(noop.get("healed", true)), "full-HP heal is a no-op")
	h.health = h.max_health - 500
	var real_heal := HealingPipelineScript.apply(hb, "sevrin", 100, "sevrin", "test_heal")
	_check(int(real_heal.get("healing", 0)) > 100, "col_salt_of_mercy bonus still triggers on real heal after full-HP no-op", str(real_heal))
	hb.queue_free()

	# Dest Lee city_burn preserves Death Embers Ignition on surviving adjacent enemy
	var dlb := _new_battle()
	_check(dlb.start_encounter(Vector2i(1, 5), [Vector2i(4, 3), Vector2i(5, 3)], [], ["vanguard", "vanguard"], ["dest_lee"]), "city_burn death embers test starts")
	dlb.beacons.clear()
	var ea: BattleActor = dlb.get_actor("vanguard_00")
	var eb: BattleActor = dlb.get_actor("vanguard_01")
	ea.health = 10
	eb.health = 5000
	dlb.statuses.apply_status(&"dest_lee_ignition", "dest_lee", ea.actor_id, 1, 2, -1, &"", &"add")
	dlb.statuses.apply_status(&"dest_lee_ignition", "dest_lee", eb.actor_id, 1, 2, -1, &"", &"add")
	_check(dlb.request_skill(&"dest_lee_city_burn", ""), "city_burn resolves")
	_check(not ea.is_alive() and eb.is_alive() and dlb.statuses.has_status(eb.actor_id, &"dest_lee_ignition"),
		"surviving adjacent enemy retains fresh Ignition applied by dying enemy's Death Embers")
	dlb.queue_free()

	# RunState._recompute_stats preserves mushroom_rage_attack_bonus
	var rb := _new_battle()
	_check(rb.start_encounter(Vector2i(2, 5), [Vector2i(2, 2)], [], ["vanguard"], ["sevrin"]), "mushroom_rage equip test starts")
	var rh: BattleActor = rb.get_actor("sevrin")
	var base_atk := rh.attack
	rh.mushroom_rage_attack_bonus = 200
	rh.attack += 200
	rb.run_state.add_to_backpack({"id": &"test_sword", "kind": "weapon", "name": "剑", "attack": 100})
	rb.run_state.equip_from_backpack(0, rh)
	_check(rh.attack == base_atk + 300, "equipping weapon preserves mushroom_rage_attack_bonus", "got=%d want=%d" % [rh.attack, base_atk + 300])
	rb.queue_free()

	# BattleThreatPreview parity for locked_shot dodge, shadow_raid dodge, and collectible flat reduction
	var pb := _new_battle()
	pb.run_state.collectible_ids.assign([&"col_cracked_porcelain"])
	_check(pb.start_encounter(Vector2i(2, 5), [Vector2i(2, 2)], [], ["petal_archer"], ["sevrin"]), "threat preview parity test starts")
	var archer: BattleActor = pb.get_actor("petal_archer_00")
	var lock_intent := BattleIntent.new("ls", archer.actor_id, "locked_shot", BattleIntent.TargetMode.ACTOR_LOCKED, "sevrin", Vector2i(2, 5), [Vector2i(2, 5)], 1500, 0, "physical")
	var far_def := BattleThreatPreview.defender_at(pb, Vector2i(7, 7))
	_check(BattleThreatPreview.apply(pb, lock_intent, far_def) == 0, "BattleThreatPreview returns 0 for out-of-range locked_shot")
	var raid_intent := BattleIntent.new("sr", archer.actor_id, "shadow_raid", BattleIntent.TargetMode.ACTOR_LOCKED, "sevrin", Vector2i(2, 5), [Vector2i(2, 5)], 1500, 0, "physical")
	raid_intent.move_path = [Vector2i(2, 4)]
	var dodge_def := BattleThreatPreview.defender_at(pb, Vector2i(5, 5))
	_check(BattleThreatPreview.apply(pb, raid_intent, dodge_def) == 0, "BattleThreatPreview returns 0 for dodged shadow_raid")
	var near_def := BattleThreatPreview.defender_at(pb, Vector2i(2, 5))
	var expected_reduced := near_def.preview_damage(1500, "physical", CollectibleRuntimeScript.preview_incoming_flat_reduction(pb, near_def, archer, 1500, "physical"))
	var preview_dmg := BattleThreatPreview.apply(pb, lock_intent, near_def)
	_check(preview_dmg == expected_reduced, "BattleThreatPreview includes collectible flat reduction", "got=%d want=%d" % [preview_dmg, expected_reduced])
	pb.queue_free()

	# start_encounter(defer_start=false) emits battle_started -> col_blood_contract & col_borrowed_sun
	var bsb := _new_battle()
	bsb.run_state.collectible_ids.assign([&"col_blood_contract", &"col_borrowed_sun"])
	_check(bsb.start_encounter(Vector2i(2, 5), [Vector2i(2, 2)], [], ["vanguard"], ["sevrin"], [], [], 0, [], false), "defer_start=false encounter starts")
	_check(bsb.get_actor("sevrin").shield >= 280, "defer_start=false triggers col_blood_contract opening shield")
	_check(bool(bsb.ledger.collectible_flags.get("borrowed_sun_cost_pending", false)), "defer_start=false arms col_borrowed_sun turn-3 cost")
	bsb.queue_free()


func _test_collectible_runtime_fixes() -> void:
	# col_prisoner_chain routes kill through DamagePipeline and ends battle
	var pcb := _new_battle()
	pcb.run_state.collectible_ids.assign([&"col_prisoner_chain"])
	_check(pcb.start_encounter(Vector2i(2, 4), [Vector2i(2, 3), Vector2i(3, 3)], [], ["vanguard", "vanguard"], ["sevrin"]), "prisoner_chain test starts")
	pcb.beacons.clear()
	var e0: BattleActor = pcb.get_actor("vanguard_00")
	var e1: BattleActor = pcb.get_actor("vanguard_01")
	e0.health = 200
	e1.health = 50
	pcb.statuses.apply_status(&"stun", "sevrin", e0.actor_id, 1, 1, -1, &"", &"replace")
	pcb._apply_damage(e0.actor_id, 500, "sevrin", "test_prisoner_hit", "true")
	_check(not e1.is_alive() and pcb.enemies_defeated == 2 and pcb.phase == BattleController.BattlePhase.FINISHED,
		"col_prisoner_chain lethal splash kills via DamagePipeline and ends battle", "defeated=%d phase=%d" % [pcb.enemies_defeated, pcb.phase])
	pcb.queue_free()

	# col_scales_of_worlds persists 4 categories and applies +18% / -12%
	var swb := _new_battle()
	swb.run_state.collectible_ids.assign([&"col_scales_of_worlds"])
	_check(swb.start_encounter(Vector2i(2, 4), [Vector2i(2, 3)], [], ["crimson_sword_guard"], ["sevrin"]), "scales_of_worlds test starts")
	swb.beacons.clear()
	var swh: BattleActor = swb.get_actor("sevrin")
	var swe: BattleActor = swb.get_actor("crimson_sword_guard_00")
	swh.health -= 500
	CollectibleRuntimeScript.on_event(swb, {"type": "damage_applied", "actor_id": "sevrin", "target_id": swe.actor_id, "action_id": "act_atk"})
	CollectibleRuntimeScript.on_event(swb, {"type": "enemy_skill_interrupted", "actor_id": "sevrin", "target_id": swe.actor_id, "action_id": "act_ctrl"})
	CollectibleRuntimeScript.on_event(swb, {"type": "healing_applied", "actor_id": "sevrin", "target_id": "sevrin", "action_id": "act_heal"})
	CollectibleRuntimeScript.on_event(swb, {"type": "oath_shield_applied", "actor_id": "sevrin", "target_id": "sevrin", "action_id": "act_shield"})
	_check(bool(swb.ledger.collectible_triggered.get("scales_of_worlds", false)), "col_scales_of_worlds triggers after 4 distinct action categories")
	var mult := CollectibleRuntimeScript.outgoing_damage_multiplier(swb, swh, swe, "oathblade")
	_check(is_equal_approx(mult, 1.18), "col_scales_of_worlds grants +18% outgoing damage", "mult=%.3f" % mult)
	var flat_red := CollectibleRuntimeScript.preview_incoming_flat_reduction(swb, swh, swe, 1000, "true")
	_check(flat_red == 120, "col_scales_of_worlds grants -12% incoming damage reduction", "red=%d" % flat_red)
	swb.queue_free()

	# col_opening_theatre enforces 220 cap
	var otb := _new_battle()
	otb.run_state.collectible_ids.assign([&"col_opening_theatre"])
	_check(otb.start_encounter(Vector2i(2, 4), [Vector2i(2, 3)], [], ["crimson_sword_guard"], ["sevrin"]), "opening_theatre test starts")
	var ote: BattleActor = otb.get_actor("crimson_sword_guard_00")
	CollectibleRuntimeScript.on_event(otb, {"type": "enemy_skill_interrupted", "actor_id": ote.actor_id})
	var boosted := CollectibleRuntimeScript.apply_outgoing_damage(otb, otb.get_actor("sevrin"), ote, "oathblade", 2000)
	_check(boosted == 2220, "col_opening_theatre enforces +220 extra damage cap", "got=%d" % boosted)
	otb.queue_free()

	# col_iron_weather in 1-active-character battle grants +10% damage, not shield
	var iwb := _new_battle()
	iwb.single_active_party = true
	iwb.run_state.collectible_ids.assign([&"col_iron_weather"])
	_check(iwb.start_encounter(Vector2i(2, 4), [Vector2i(2, 2)], [], ["vanguard"], ["sakura", "sevrin"], [Vector2i(3, 4)]), "iron_weather single-active test starts")
	_check(int(iwb.ledger.collectible_flags.get("iron_weather_buff_turn", -1)) == iwb.turn_number, "col_iron_weather treats 1 active member as connected (+10% damage)")
	_check(iwb.get_active_character().shield == 0, "col_iron_weather does not grant shield when 1 member is active")
	iwb.queue_free()

	# col_moon_bandage does not trigger when a teammate died/retired in single_active_party
	var mbb := _new_battle()
	mbb.single_active_party = true
	mbb.run_state.collectible_ids.assign([&"col_moon_bandage"])
	_check(mbb.start_encounter(Vector2i(2, 4), [Vector2i(2, 2)], [], ["vanguard"], ["sakura", "sevrin"], [Vector2i(3, 4)]), "moon_bandage test starts")
	var sak: BattleActor = mbb.get_actor("sakura")
	var sev: BattleActor = mbb.get_actor("sevrin")
	sak.health = 0
	sak._is_defeated = true
	PartyRotation.retire(mbb, sak)
	PartyRotation.ensure_active(mbb)
	sev.health = sev.max_health - 500
	var hp_before_win := sev.health
	CollectibleRuntimeScript.on_event(mbb, {"type": "battle_victory"})
	_check(sev.health == hp_before_win, "col_moon_bandage does not heal survivors when a teammate retired/died")
	mbb.queue_free()

	# col_blood_contract depletion is strictly non-lethal even with angry_mushroom_turns > 0
	var bcb := _new_battle()
	bcb.run_state.collectible_ids.assign([&"col_blood_contract"])
	_check(bcb.start_encounter(Vector2i(2, 4), [Vector2i(2, 2)], [], ["vanguard"], ["sevrin"]), "blood_contract test starts")
	var bch: BattleActor = bcb.get_actor("sevrin")
	bch.angry_mushroom_turns = 5
	bch.health = 130
	bch.shield = 0
	CollectibleRuntimeScript.on_event(bcb, {"type": "damage_applied", "target_id": "sevrin", "absorbed": 280})
	_check(bch.is_alive() and bch.health == 10, "col_blood_contract deals exact 120 non-lethal self-damage even under Angry Mushroom", "hp=%d alive=%s" % [bch.health, str(bch.is_alive())])
	bcb.queue_free()

	# col_disgraced_will grants -10% incoming reduction
	var dwb := _new_battle()
	dwb.run_state.collectible_ids.assign([&"col_disgraced_will"])
	_check(dwb.start_encounter(Vector2i(2, 4), [Vector2i(2, 2)], [], ["vanguard"], ["sevrin"]), "disgraced_will test starts")
	dwb.ledger.collectible_flags["disgraced_will_until"] = dwb.turn_number + 1
	var dw_red := CollectibleRuntimeScript.preview_incoming_flat_reduction(dwb, dwb.get_actor("sevrin"), dwb.get_actor("vanguard_00"), 1000, "true")
	_check(dw_red == 100, "col_disgraced_will grants -10% incoming damage reduction", "red=%d" % dw_red)
	dwb.queue_free()

	# col_second_shadow cannot crit and does not consume col_silent_spur
	var ssb := _new_battle()
	var ss_events: Array[Dictionary] = []
	ssb.battle_event.connect(func(ev: Dictionary): ss_events.append(ev))
	ssb.run_state.collectible_ids.assign([&"col_second_shadow", &"col_silent_spur"])
	_check(ssb.start_encounter(Vector2i(2, 4), [Vector2i(2, 3)], [], ["vanguard"], ["sevrin"]), "second_shadow test starts")
	var ssh: BattleActor = ssb.get_actor("sevrin")
	ssh.crit_rate = 100.0
	ssh.crit_damage = 200.0
	ssb.ledger.collectible_flags["silent_spur_ready:sevrin"] = true
	CollectibleRuntimeScript.on_event(ssb, {"type": "skill_resolved", "actor_id": "sevrin", "target_id": "vanguard_00", "detail": "skill=oathblade ap=1"})
	_check(bool(ssb.ledger.collectible_flags.get("silent_spur_ready:sevrin", false)), "col_second_shadow does not consume col_silent_spur")
	var ss_critted := false
	for ev in ss_events:
		if str(ev.get("type", "")) == "damage_applied" and str(ev.get("action_id", "")) == "collectible:second_shadow":
			ss_critted = bool(ev.get("was_critical", false))
	_check(not ss_critted, "col_second_shadow does not crit even at 100% crit_rate")
	ssb.queue_free()
