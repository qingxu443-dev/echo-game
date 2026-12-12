extends "res://tests/framework/test_case.gd"

const RealmRulesScript = preload("res://scripts/battle/realm_battle_rules.gd")
const DewRulesScript = preload("res://scripts/spring/spring_run_dew.gd")
const MapHudScript = preload("res://scripts/spring/spring_map_hud.gd")
const BossDialogueScript = preload("res://scripts/spring/boss_dialogue_catalog.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const RuntimeScript = preload("res://scripts/battle/spring_collectible_battle_runtime.gd")

var _battles: Array = []


class RestResonanceProbe extends "res://scripts/spring/spring_map_view.gd":
	func _ready() -> void:
		set_process(false)


func _run() -> void:
	_test_realm_battle_laws_and_isolation()
	_test_dew_passive_blessings_and_resonance()
	_test_map_intel_and_resource_hints()
	_test_cross_region_event_chain_and_granary_risk()
	_test_defeat_shards_boss_dialogue_and_archive_milestones()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()


func _make_battle(region: StringName, dew: Dictionary = {}, enemy_id: String = "vanguard") -> BattleController:
	var battle := BattleController.new()
	var run_state := RunState.new()
	run_state.reset()
	run_state.region_id = region
	run_state.dew_snapshot = dew.duplicate(true)
	battle.run_state = run_state
	root.add_child(battle)
	_battles.append(battle)
	battle.start_encounter(Vector2i(1, 5), [Vector2i(2, 5)], [] as Array[Vector2i], [enemy_id], ["sakura"], [])
	battle.beacons.clear()
	return battle


func _test_realm_battle_laws_and_isolation() -> void:
	# Default empty region keeps existing standalone tests completely untouched.
	var empty_b := _make_battle(&"")
	var empty_hero = empty_b.get_active_character()
	empty_hero.health = maxi(1, empty_hero.max_health - 500)
	empty_b.turn_number = 2
	BattleFlow.begin_player_turn(empty_b)
	_check(empty_hero.health == empty_hero.max_health - 500, "empty region_id triggers no seasonal heal law")

	# Spring: every 3rd turn heals active player by 5% max HP.
	var spring_b := _make_battle(&"spring")
	var s_hero = spring_b.get_active_character()
	s_hero.health = maxi(1, s_hero.max_health - 600)
	var before_hp: int = s_hero.health
	spring_b.turn_number = 2
	BattleFlow.begin_player_turn(spring_b)
	_check(s_hero.health > before_hp, "spring law restores 5% max HP on turn 3 start", "%d -> %d" % [before_hp, s_hero.health])

	# Summer: turn >= 2 grants +5%/turn ramping direct bonus (turn 3 => +10%).
	var summer_b := _make_battle(&"summer")
	var sum_hero = summer_b.get_active_character()
	var sum_enemy = summer_b.actors["vanguard_00"]
	summer_b.turn_number = 3
	var sum_mult: float = RuntimeScript.outgoing_damage_multiplier(summer_b, sum_hero, sum_enemy, "basic_attack")
	_check(is_equal_approx(sum_mult, 1.10), "summer law grants +10% on turn 3", str(sum_mult))

	# Autumn: +15% execute below 35% HP & +1 ultimate energy on shattering frost_rime.
	var autumn_b := _make_battle(&"autumn", {}, "autumn_reaper")
	var aut_hero = autumn_b.get_active_character()
	var aut_enemy = autumn_b.actors["autumn_reaper_00"]
	aut_enemy.health = int(floor(float(aut_enemy.max_health) * 0.30))
	var aut_mult: float = RuntimeScript.outgoing_damage_multiplier(autumn_b, aut_hero, aut_enemy, "basic_attack")
	_check(is_equal_approx(aut_mult, 1.15), "autumn law grants +15% below 35% enemy HP", str(aut_mult))
	HazardFieldScript.spawn(autumn_b, [aut_enemy.cell], "frost_rime", 80, aut_enemy.actor_id, 2)
	var en_before: int = aut_hero.ultimate_energy
	HazardFieldScript.trigger_enemy_knockback(autumn_b, aut_enemy, aut_hero)
	_check(aut_hero.ultimate_energy >= mini(aut_hero.ultimate_energy_max, en_before + 1), "autumn frost shatter grants +1 ultimate energy")


func _test_dew_passive_blessings_and_resonance() -> void:
	var plain_b := _make_battle(&"spring", {})
	var base_hp: int = plain_b.get_active_character().max_health
	var base_atk: int = plain_b.get_active_character().attack
	var blessed_b := _make_battle(&"spring", {"spring": 1, "summer": 1})
	var blessed_hero = blessed_b.get_active_character()
	_check(blessed_hero.max_health > base_hp, "spring dew passively raises battle max HP")
	_check(blessed_hero.attack > base_atk, "summer dew passively raises battle attack")
	_check(not DewRulesScript.blessing_summary(null).is_empty() == false, "blessing summary handles null cleanly")

	# Rest-node resonance when current region's dew is already held.
	var view := RestResonanceProbe.new()
	view.run = SpringRun.begin(9001)
	view.save_path = "user://rest_resonance_test_%d.json" % OS.get_process_id()
	var rest: SpringPlace = view.run.map.places_of(SpringPlace.Kind.REST)[0]
	view.run.current_node = rest.id
	view.run.visited = [rest.id]
	view.run.add_dew("spring", 1)
	_check(not MapHudScript.rest_dew_available(view.run), "held dew still disables REST_DEW_BTN")
	_check(MapHudScript.rest_resonance_available(view.run), "held dew enables REST_RESONANCE_BTN")
	var hp_before: int = view.run.effective_max_health()
	var coins_before: int = view.run.coins
	view._enter_here()
	MapHudScript.handle_rest_tap(view, MapHudScript.REST_RESONANCE_BTN.get_center())
	_check(not view.rest_open and view.run.completed.has(rest.id), "resonance completes the rest node")
	_check(view.run.effective_max_health() == hp_before + 60, "resonance adds +60 bonus max HP")
	_check(view.run.coins == coins_before + 20, "resonance grants +20 coins")
	_check(not MapHudScript.rest_resonance_available(view.run), "resonance is one-shot per region")
	view.free()


func _test_map_intel_and_resource_hints() -> void:
	var run := SpringRun.begin(7007)
	var battles: Array = run.map.places_of(SpringPlace.Kind.BATTLE)
	if not battles.is_empty():
		var intel := MapHudScript.node_intel_preview(run, battles[0].id)
		_check(intel.contains("情报") and intel.contains("敌"), "node intel preview describes encounter roster", intel)
	_check(not MapHudScript.resource_purpose_hint("dew").is_empty(), "resource hints explain purpose of dew")


func _test_cross_region_event_chain_and_granary_risk() -> void:
	var run := SpringRun.begin(5555)
	run.event_log["stranded_caravan"] = {"option": 0, "log": []}
	var coins_before: int = run.coins
	var res := SpringEventCatalog.resolve(run, &"autumn_wind_mill", 0)
	_check(bool(res.get("ok", false)) and run.coins == coins_before + 25, "helping caravan in spring chains into +25 autumn coins", str(run.coins - coins_before))
	var chain_log := "\n".join(PackedStringArray(res.get("log", [])))
	_check(chain_log.contains("商队"), "chain callback appears in event log")
	var again := SpringEventCatalog.resolve(run, &"autumn_scale_exchange", 3)
	_check(bool(again.get("ok", false)) and run.coins == coins_before + 25, "chain reward is paid at most once")
	_check(SpringEventCatalog.option_count(&"autumn_frost_granary") == 4, "autumn_frost_granary now offers 4 options including high-risk entry")


func _test_defeat_shards_boss_dialogue_and_archive_milestones() -> void:
	var run := SpringRun.begin(3333)
	run.battles_won = 3
	run.revive_used = true
	var outcome := BridgeScript.settle_result(run, {"result": "defeat", "kind": BridgeScript.KIND_BATTLE, "place": String(run.map.places_of(SpringPlace.Kind.BATTLE)[0].id)})
	_check(int(outcome.get("atelier_shards", 0)) == 44, "defeat pity shards scale with victories (20 + 3*8 = 44)", str(outcome.get("atelier_shards", 0)))
	_check(not str(outcome.get("run_summary", "")).is_empty(), "defeat outcome carries concise run summary")

	for boss_id in [&"boss_petalfall", &"boss_thousand_eyes_crown", &"boss_autumn_reaping_scale"]:
		_check(not BossDialogueScript.intro_line(boss_id).is_empty() and not BossDialogueScript.outro_line(boss_id).is_empty(),
			"boss dialogue exists for %s" % String(boss_id))

	var path := "user://journey_archive_b4_test_%d.json" % OS.get_process_id()
	var win_run := SpringRun.begin(8888)
	win_run.journey_id = "aa112233445566778899aabbccddeeff"
	win_run.finish_run("cleared")
	_check(JourneyArchive.record(win_run, &"boss_petalfall", path), "victory run records into JourneyArchive")
	var archive := JourneyArchive.read(path)
	_check(archive.get("milestones", {}).get("first_clear_spring", false) == true, "archive records first_clear_spring milestone on cleared victory")
	_check(JourneyArchive.record(win_run, &"boss_petalfall", path) and JourneyArchive.read(path) == archive, "milestone recording is idempotent")
	DirAccess.remove_absolute(path)
