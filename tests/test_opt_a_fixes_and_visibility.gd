extends "res://tests/framework/test_case.gd"

const RealmRulesScript = preload("res://scripts/battle/realm_battle_rules.gd")
const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")
const MapHudScript = preload("res://scripts/spring/spring_map_hud.gd")
const ThreatPreviewScript = preload("res://scripts/battle/battle_threat_preview.gd")

var _battles: Array = []


func _run() -> void:
	_test_summer_law_is_bidirectional_and_matches_telegraph()
	_test_synergy_summary_and_badge_format()
	_test_map_resource_hover_hints_and_dew_blessing()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()


func _make_battle(region: StringName) -> BattleController:
	var battle := BattleController.new()
	var run_state := RunState.new()
	run_state.reset()
	run_state.region_id = region
	battle.run_state = run_state
	root.add_child(battle)
	_battles.append(battle)
	battle.start_encounter(Vector2i(1, 5), [Vector2i(2, 5)], [] as Array[Vector2i], ["vanguard"], ["sakura"], [])
	battle.beacons.clear()
	return battle


func _test_summer_law_is_bidirectional_and_matches_telegraph() -> void:
	var plain := _make_battle(&"")
	var summer := _make_battle(&"summer")
	plain.turn_number = 3
	summer.turn_number = 3
	var p_hero = plain.get_active_character()
	var s_hero = summer.get_active_character()
	var p_enemy = plain.actors["vanguard_00"]
	var s_enemy = summer.actors["vanguard_00"]
	p_hero.shield = 0
	s_hero.shield = 0

	var p_intent := BattleIntent.new("i_plain", p_enemy.actor_id, "basic_attack", BattleIntent.TargetMode.ACTOR_LOCKED, p_hero.actor_id, p_hero.cell, [p_hero.cell], 400, 0, "physical")
	var s_intent := BattleIntent.new("i_summer", s_enemy.actor_id, "basic_attack", BattleIntent.TargetMode.ACTOR_LOCKED, s_hero.actor_id, s_hero.cell, [s_hero.cell], 400, 0, "physical")
	var p_preview: int = p_intent.preview_health_damage(plain)
	var s_preview: int = s_intent.preview_health_damage(summer)
	_check(s_preview > p_preview, "summer law scales incoming enemy telegraph damage on turn 3", "%d vs %d" % [s_preview, p_preview])

	var threat_def := ThreatPreviewScript.defender_at(summer, s_hero.cell)
	var threat_dmg: int = ThreatPreviewScript.apply(summer, s_intent, threat_def)
	_check(threat_dmg == s_preview, "BattleThreatPreview agrees with BattleIntent under summer law", "%d vs %d" % [threat_dmg, s_preview])

	var hp_before: int = s_hero.health
	summer._apply_damage(s_hero.actor_id, 400, s_enemy.actor_id, "basic_attack", "physical", true, s_intent.intent_id)
	var actual_loss: int = hp_before - s_hero.health
	_check(actual_loss == s_preview, "actual enemy damage under summer law matches telegraph exactly", "%d vs %d" % [actual_loss, s_preview])
	_check(str(RealmRulesScript.describe(&"summer").get("desc", "")).contains("双方"), "summer law description states bidirectional scaling")


func _test_synergy_summary_and_badge_format() -> void:
	var ids: Array[StringName] = [&"col_warm_ash", &"col_scorched_seed", &"col_relay_catalyst_bell"]
	var lines := SynergyCatalogScript.active_summary_lines(ids, 3)
	_check(lines.size() >= 2 and lines[0].contains("连携·焚锋(2件)"), "summary lines list active tier first", str(lines))
	var badge := SynergyCatalogScript.compact_badge_text(ids)
	_check(badge.contains("焚锋2"), "compact HUD badge formats active synergy cleanly", badge)


func _test_map_resource_hover_hints_and_dew_blessing() -> void:
	var run := SpringRun.begin(1122)
	run.add_dew("spring", 1)
	_check(MapHudScript.resource_hint_at(run, Vector2(440.0, 40.0)).contains("花钿"), "hovering coins shows coin purpose")
	_check(MapHudScript.resource_hint_at(run, Vector2(540.0, 40.0)).contains("补给"), "hovering supplies shows supply purpose")
	var dew_hint := MapHudScript.resource_hint_at(run, Vector2(650.0, 40.0))
	_check(dew_hint.contains("四时花露") and dew_hint.contains("春露(生命+5%)"), "hovering dew shows purpose and active dew blessing", dew_hint)
	_check(MapHudScript.resource_hint_at(run, Vector2(780.0, 40.0)).contains("记忆残页"), "hovering memory pages shows page purpose")
	_check(MapHudScript.resource_hint_at(run, Vector2(650.0, 200.0)).is_empty(), "points outside top bar return no resource hint")
