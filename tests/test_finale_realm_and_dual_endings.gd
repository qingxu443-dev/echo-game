extends "res://tests/framework/test_case.gd"

## Fifth Realm "终焉之境" (`finale`) & Dual-Ending (`winter_cleared` vs `finale`) regression suite:
## 6-layer Finale map validation (100 seeds), Finale 4-season cycling law (`四时回响律`),
## Finale enemies & 3-phase Final Boss (`boss_finale_unending_spring`), 4 Finale events &
## 4 Finale collectibles, full 5-region expedition handoff, Ending 1 vs Ending 2 branching,
## SpringOutro 3-path witness choice persistence, Codex tabs, and JourneyArchive milestones.

const BattleControllerScript = preload("res://scripts/battle/battle_controller.gd")
const RealmScript = preload("res://scripts/realm/realm_content.gd")
const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")
const RegionScript = preload("res://scripts/spring/spring_region_progression.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const EndingScript = preload("res://scripts/spring/spring_ending.gd")
const OutroScript = preload("res://scripts/spring/spring_outro.gd")
const ThemeEntriesScript = preload("res://scripts/spring/spring_theme_entries.gd")
const ThemeViewScript = preload("res://scripts/spring/spring_theme_view.gd")
const FinaleResolverScript = preload("res://scripts/battle/finale_enemy_resolver.gd")
const RealmBattleRulesScript = preload("res://scripts/battle/realm_battle_rules.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")

class SettlementProbe extends "res://scripts/spring/spring_battle_settlement_view.gd":
	var destination: String = ""
	func _change_scene(path: String) -> Error:
		destination = path
		return OK

class OutroProbe extends "res://scripts/spring/spring_outro.gd":
	var destination: String = ""
	func _change_scene(path: String) -> Error:
		destination = path
		return OK

var _battles: Array = []
var _run_path: String = ""
var _stash_path: String = ""
var _archive_path: String = ""


func _run() -> void:
	var pid := OS.get_process_id()
	_run_path = "user://test_finale_run_%d.json" % pid
	_stash_path = "user://test_finale_stash_%d.json" % pid
	_archive_path = "user://test_finale_archive_%d.json" % pid
	_test_finale_6_layer_maps_and_events()
	_test_finale_four_season_cycling_law()
	_test_finale_enemies_collectibles_and_final_boss()
	await _test_dual_endings_full_five_region_flow_and_witness()
	_test_codex_tabs_and_dual_ending_milestones()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()
	for p in [_run_path, _stash_path, _archive_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _new_battle(player_pos: Vector2i, enemy_cells: Array[Vector2i], enemy_ids: Array[String], cols: Array[StringName] = [] as Array[StringName], ward_nodes: int = 0) -> BattleController:
	var battle: BattleController = BattleControllerScript.new()
	root.add_child(battle)
	_battles.append(battle)
	if battle.run_state == null:
		battle.run_state = RunStateScript.new()
	battle.run_state.reset()
	battle.run_state.region_id = &"finale"
	battle.run_state.collectible_ids.assign(cols)
	var ok: bool = battle.start_encounter(
		player_pos, enemy_cells, [] as Array[Vector2i], enemy_ids, ["sevrin"] as Array[String],
		[] as Array[Vector2i], [] as Array[StringName], ward_nodes
	)
	_check(ok, "finale battle starts cleanly for %s" % str(enemy_ids))
	return battle


func _test_finale_6_layer_maps_and_events() -> void:
	_check(RealmScript.dew_kind_of(RealmScript.FINALE).is_empty(), "Finale yields no new dew of its own")
	var all_valid := true
	var both_guaranteed := true
	for s in range(100):
		var m := GeneratorScript.generate(5000 + s, RealmScript.FINALE)
		if m == null or not GeneratorScript.validate(m, RealmScript.FINALE).is_empty():
			all_valid = false
			continue
		ContentScript.fill(m, 5000 + s, RealmScript.FINALE)
		var altar_layer := -1
		var forge_layer := -1
		for n in m.all_nodes():
			if n.payload == &"finale_season_altar":
				altar_layer = n.layer
			elif n.payload == &"finale_echo_forge":
				forge_layer = n.layer
		if altar_layer < 0 or forge_layer < 0 or altar_layer == forge_layer:
			both_guaranteed = false
	_check(all_valid, "100 Finale 6-layer maps pass full graph validation without degradation")
	_check(both_guaranteed, "100 Finale maps place finale_season_altar and finale_echo_forge on distinct layers")


func _test_finale_four_season_cycling_law() -> void:
	var law := RealmBattleRulesScript.describe(&"finale")
	_check(str(law.get("title", "")).contains("四时回响律"), "Finale law describes 四时回响律")
	var b := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["finale_echo_sentinel"])
	var hero = b.get_actor("sevrin")
	var enemy = b.get_actor("finale_echo_sentinel_00")

	# Turn 1 (Spring cycle 0) already ran on start; simulate wounded turn 5 (cycle 0 -> heal 5%)
	hero.health = 1000
	b.turn_number = 5
	RealmBattleRulesScript.on_player_turn_start(b)
	_check(hero.health > 1000, "Finale Spring cycle (turn 5) heals active character 5% max HP", str(hero.health))

	# Turn 2 (Summer cycle 1 -> +15% direct damage)
	b.turn_number = 2
	var s_extras := RealmBattleRulesScript.outgoing_extras(b, hero, enemy, "basic_attack")
	_check(s_extras.size() == 1 and is_equal_approx(float(s_extras[0]["extra"]), 0.15), "Finale Summer cycle grants +15% direct damage")

	# Turn 3 (Autumn cycle 2 -> +15% against <35% HP & +1 ultimate energy on frost/ice shatter)
	b.turn_number = 3
	enemy.health = int(float(enemy.max_health) * 0.25)
	var a_extras := RealmBattleRulesScript.outgoing_extras(b, hero, enemy, "basic_attack")
	_check(a_extras.size() == 1 and is_equal_approx(float(a_extras[0]["extra"]), 0.15), "Finale Autumn cycle grants +15% execute damage")
	hero.ultimate_energy = 0
	RealmBattleRulesScript.on_ice_shattered(b, hero.actor_id)
	_check(hero.ultimate_energy == 1, "Finale Autumn cycle grants +1 ultimate energy on ice shatter")

	# Turn 4 (Winter cycle 3 -> +80 shield at turn start & +12% while shielded)
	b.turn_number = 4
	hero.shield = 0
	RealmBattleRulesScript.on_player_turn_start(b)
	_check(hero.shield == 80, "Finale Winter cycle grants 80 shield at player turn start")
	var w_extras := RealmBattleRulesScript.outgoing_extras(b, hero, enemy, "basic_attack")
	_check(w_extras.size() == 1 and is_equal_approx(float(w_extras[0]["extra"]), 0.12), "Finale Winter cycle grants +12% while shielded")


func _test_finale_enemies_collectibles_and_final_boss() -> void:
	# Finale collectibles + season_weave cycling hazards + boss_finale_unending_spring 3 phases
	var cols: Array[StringName] = [
		&"col_finale_four_season_chalice",
		&"col_finale_chronicle_pendulum",
		&"col_finale_unending_petal",
		&"col_finale_dawn_crown",
	]
	var battle := _new_battle(Vector2i(3, 6), [Vector2i(3, 2), Vector2i(1, 6)], ["boss_finale_unending_spring", "finale_chronicle_weaver"], cols, 2)
	var hero = battle.get_actor("sevrin")
	var boss = battle.get_actor("boss_finale_unending_spring_00")
	var weaver = battle.get_actor("finale_chronicle_weaver_01")
	_check(hero.shield >= 320, "chalice (140) + dawn_crown (180) grant 320+ opening shield", str(hero.shield))

	# Chronicle Pendulum refunds 1 AP + 100 shield on first active skill
	battle.ap.spend(1)
	var ap_before: int = battle.ap.current
	battle._emit_event("skill_resolved", hero.actor_id, boss.actor_id, "oathblade")
	_check(battle.ap.current == ap_before + 1, "chronicle_pendulum refunds 1 temporary AP on first skill")

	# Weaver cycles hazard kinds across turns (clear random relic chests from sight lane)
	battle.beacons.clear()
	weaver.skill_charge = weaver.skill_charge_max
	battle.turn_number = 1
	battle.intents = IntentPlanner.plan(battle)
	var w_h1 := ""
	for it in battle.intents:
		if it.action_id == "season_weave":
			w_h1 = it.hazard_kind
	battle.turn_number = 2
	battle.intents = IntentPlanner.plan(battle)
	var w_h2 := ""
	for it in battle.intents:
		if it.action_id == "season_weave":
			w_h2 = it.hazard_kind
	battle.turn_number = 3
	battle.intents = IntentPlanner.plan(battle)
	var w_h3 := ""
	for it in battle.intents:
		if it.action_id == "season_weave":
			w_h3 = it.hazard_kind
	_check(w_h1 == "lingering_spring" and w_h2 == "frost_rime" and w_h3 == "ice_shard", "season_weave rotates seasonal hazards by turn", "%s -> %s -> %s" % [w_h1, w_h2, w_h3])

	# Final Boss 3-phase transitions: lingering_spring -> frost_rime (+420 shield) -> ice_shard (+600 shield)
	var phase_events: Array[Dictionary] = []
	battle.battle_event.connect(func(ev: Dictionary):
		if str(ev.get("type", "")) == "finale_boss_phase_changed":
			phase_events.append(ev)
	)
	boss.skill_charge = boss.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	var p1_intent = null
	for it in battle.intents:
		if it.action_id == "unending_spring_chorus":
			p1_intent = it
	_check(p1_intent != null and p1_intent.interruptible and p1_intent.hazard_kind == "lingering_spring",
		"Phase 1 unending_spring_chorus is interruptible and lays lingering_spring")

	boss.health = int(float(boss.max_health) * 0.71)
	battle._apply_damage(boss.actor_id, 900, "sevrin", "test_hit", "physical", false)
	_check(FinaleResolverScript.boss_phase(boss) == 2 and boss.shield == 420 and phase_events.size() == 1,
		"Final boss enters Phase 2 (四时逆流) with 420 shield")
	battle.intents = IntentPlanner.plan(battle)
	var p2_intent = null
	for it in battle.intents:
		if it.action_id == "unending_spring_chorus":
			p2_intent = it
	_check(p2_intent != null and p2_intent.hazard_kind == "frost_rime" and p2_intent.affected_cells.size() > p1_intent.affected_cells.size(),
		"Phase 2 unending_spring_chorus switches to frost_rime and expands geometry")

	boss.shield = 0
	boss.health = int(float(boss.max_health) * 0.36)
	battle._apply_damage(boss.actor_id, 900, "sevrin", "test_hit", "physical", false)
	_check(FinaleResolverScript.boss_phase(boss) == 3 and boss.shield == 600 and phase_events.size() == 2,
		"Final boss enters Phase 3 (花落之前) with 600 shield")
	battle.intents = IntentPlanner.plan(battle)
	var p3_intent = null
	for it in battle.intents:
		if it.action_id == "unending_spring_chorus":
			p3_intent = it
	_check(p3_intent != null and p3_intent.hazard_kind == "ice_shard" and p3_intent.affected_cells.size() > p2_intent.affected_cells.size(),
		"Phase 3 unending_spring_chorus switches to ice_shard and reaches maximum axis")


func _boss_win(run: SpringRun, s: int) -> Dictionary:
	var boss: SpringPlace = run.map.boss()
	return {
		"result": "victory",
		"kind": BridgeScript.KIND_BOSS,
		"place": String(boss.id),
		"encounter": String(boss.payload),
		"hero_health": run.hero_health,
		"hero_max_health": run.hero_max_health,
		"seed": s,
		"loot": [],
	}


func _test_dual_endings_full_five_region_flow_and_witness() -> void:
	# Branch A: Spring -> Summer -> Autumn -> Winter WITHOUT all 4 dews => Ending 1 (winter_cleared)
	var run1 := SpringRun.begin(20261213, false, RealmScript.SPRING)
	run1.add_dew("spring", 1)
	run1.add_dew("summer", 1)
	run1.add_dew("autumn", 1) # Missing "winter" dew!
	BridgeScript.settle_result(run1, _boss_win(run1, 1), [&"spring", &"summer"], true)
	BridgeScript.settle_result(run1, _boss_win(run1, 2), [&"spring", &"summer", &"autumn"], true)
	BridgeScript.settle_result(run1, _boss_win(run1, 3), [&"spring", &"summer", &"autumn", &"winter"], true)
	_check(run1.region_id == RealmScript.WINTER and not run1.finished, "expedition reaches Winter")
	var end1_out := BridgeScript.settle_result(run1, _boss_win(run1, 4), [&"spring", &"summer", &"autumn", &"winter", &"finale"], true)
	_check(run1.finished and run1.finish_reason == "winter_cleared", "missing Winter dew stops at Ending 1 (winter_cleared)", run1.finish_reason)
	_check(str(end1_out.get("message", "")).contains("冬霜") and str(end1_out.get("message", "")).contains("结局一"),
		"Ending 1 settlement names missing Winter dew and Ending 1")
	_check(EndingScript.leaves_choice_open("winter_cleared"), "Ending 1 preserves Sakura's open choice")

	# Branch B: Collect all 4 dews -> Winter SettlementView unlocks & travels to scenes/finale/finale_map.tscn -> Save/Load -> Finale Boss => Ending 2 (finale)
	var run2 := SpringRun.begin(20261214, false, RealmScript.WINTER)
	for dk in ["spring", "summer", "autumn", "winter"]:
		run2.add_dew(dk, 1)
	run2.pending_battle_settlement = {"id": "winter-to-finale-gate", "phase": "pending", "result": _boss_win(run2, 55)}
	_check(run2.save_to_file(_run_path) and AtelierStash.save_state({"shards": 0, "loadout": []}, _stash_path), "save Winter boss victory with all 4 dews")
	var settle_view := SettlementProbe.new()
	settle_view.run_path = _run_path
	settle_view.atelier_path = _stash_path
	root.add_child(settle_view)
	await process_frame
	_check(settle_view.prepared and settle_view.run.region_id == RealmScript.FINALE and not settle_view.run.finished,
		"Winter boss with all 4 dews advances run into 5th Realm Finale", String(settle_view.run.region_id))
	if not settle_view.run.reward_choices.is_empty():
		settle_view._pick_reward(settle_view.OverlayViewScript.reward_card_rect(0).get_center())
	settle_view._confirm_and_return()
	_check(settle_view.destination == "res://scenes/finale/finale_map.tscn",
		"confirming Winter settlement transitions into scenes/finale/finale_map.tscn", settle_view.destination)
	RegionScript.clear_pending_transition()
	settle_view.queue_free()
	await process_frame

	# Mid-Finale save/restore + SessionSave map scene check
	var finale_run := SpringRun.load_from_file(_run_path)
	_check(finale_run != null and finale_run.region_id == RealmScript.FINALE and finale_run.map.layer_count() == 6,
		"Finale 6-layer run persists and reloads cleanly from disk")
	_check(SessionSave.map_scene_for(finale_run.to_dict()).ends_with("finale_map.tscn"),
		"SessionSave resumes a Finale run into finale_map.tscn")

	# Defeat Final Boss -> Ending 2 (`finale`) + Witness choice click in SpringOutro
	var end2_out := BridgeScript.settle_result(finale_run, _boss_win(finale_run, 99), [&"spring", &"summer", &"autumn", &"winter", &"finale"], false)
	_check(finale_run.finished and finale_run.finish_reason == "finale" and bool(end2_out.get("finished_run", false)),
		"defeating Finale Boss completes the run with Ending 2 (finale)")
	_check(finale_run.save_to_file(_run_path), "save completed Ending 2 run")

	var outro := OutroProbe.new()
	outro.run_path = _run_path
	outro.size = Vector2(1280, 720)
	root.add_child(outro)
	outro._process(outro.DURATION + 0.5)
	_check(outro.ready_to_exit(), "Ending 2 outro reveals witness choices")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = GameplayHudLayout.map_fit(outro.size) * outro.WITNESS_RECTS[0].get_center()
	outro._gui_input(click)
	var saved_after_witness := SpringRun.load_from_file(_run_path)
	_check(saved_after_witness != null and str(saved_after_witness.collectible_state.get("finale_witness_choice", "")) == "time_flows",
		"selecting a Finale witness card persists finale_witness_choice without prematurely exiting")
	outro.queue_free()
	await process_frame


func _test_codex_tabs_and_dual_ending_milestones() -> void:
	var enemies := ThemeEntriesScript.enemy_entries()
	var winter_count := 0
	var finale_count := 0
	for e in enemies:
		if str(e.get("realm", "")) == "winter":
			winter_count += 1
		elif str(e.get("realm", "")) == "finale":
			finale_count += 1
	_check(winter_count == 10, "Codex lists all 10 Winter enemies (4 common + 3 elite + 3 boss)", str(winter_count))
	_check(finale_count == 4, "Codex lists all 4 Finale enemies (2 common + 1 elite + 1 final boss)", str(finale_count))

	var theme_view := ThemeViewScript.new()
	theme_view.enemy_filter = "冬之境"
	_check(theme_view.filtered_enemies().size() == 10, "Codex 冬之境 filter tab shows 10 Winter enemies")
	theme_view.enemy_filter = "终焉之境"
	_check(theme_view.filtered_enemies().size() == 4, "Codex 终焉之境 filter tab shows 4 Finale enemies")
	theme_view.free()

	# Dual-ending milestones in JourneyArchive
	AtelierStash.save_state({"shards": 0, "loadout": []}, _stash_path)
	var r1 := SpringRun.begin(3101, false, RealmScript.WINTER)
	r1.journey_id = "11112222333344445555666677778888"
	r1.finish_run("winter_cleared")
	_check(JourneyArchive.record(r1, &"boss_winter_glacier_warden", _archive_path), "record Ending 1 run in archive")

	var r2 := SpringRun.begin(3102, false, RealmScript.FINALE)
	r2.journey_id = "9999aaaabbbbccccddddeeeeffff0000"
	r2.finish_run("finale")
	_check(JourneyArchive.record(r2, &"boss_finale_unending_spring", _archive_path), "record Ending 2 run in archive")
	_check(JourneyArchive.record_witness_choice("new_spring", _archive_path), "record witnessed ending choice in archive")

	var arch := JourneyArchive.read(_archive_path)
	_check(bool(arch.get("witnessed_endings", {}).get("new_spring", false)), "JourneyArchive stores witnessed_endings")
	var claim_e1 := JourneyArchive.claim_milestone("ending_1_winter", _archive_path, _stash_path)
	var claim_e2 := JourneyArchive.claim_milestone("ending_2_finale", _archive_path, _stash_path)
	_check(bool(claim_e1.get("ok", false)) and int(claim_e1.get("shards", 0)) == 120, "Ending 1 milestone claims 120 shards")
	_check(bool(claim_e2.get("ok", false)) and int(claim_e2.get("shards", 0)) == 220, "Ending 2 milestone claims 220 shards")
