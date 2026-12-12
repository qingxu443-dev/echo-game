extends "res://tests/framework/test_case.gd"

## Phase 2 regression suite for Autumn Realm events, dual guaranteed placement,
## region-isolated collectibles, and all 9 Autumn battle collectible rules.

const BattleControllerScript = preload("res://scripts/battle/battle_controller.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")
const BattleRuntimeScript = preload("res://scripts/battle/spring_collectible_battle_runtime.gd")
const AutumnRuntimeScript = preload("res://scripts/battle/autumn_collectible_battle_runtime.gd")
const CatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const CompatScript = preload("res://scripts/spring/spring_collectible_compatibility.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const RealmScript = preload("res://scripts/realm/realm_content.gd")
const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")
const PlaceScript = preload("res://scripts/spring/spring_place.gd")
const RunScript = preload("res://scripts/spring/spring_run.gd")

const AUTUMN_REGULAR_EVENTS: Array[String] = [
	"autumn_harvest",
	"autumn_lantern",
	"autumn_frost",
	"autumn_last_grain",
	"autumn_maple_shrine",
	"autumn_wind_mill",
	"autumn_scarecrow_path",
	"autumn_amber_orchard",
]

const AUTUMN_GUARANTEED_EVENTS: Array[String] = [
	"autumn_frost_granary",
	"autumn_scale_exchange",
]


var _battles: Array = []


func _run() -> void:
	_test_autumn_event_catalog_and_pool_exclusion()
	_test_autumn_dual_guaranteed_events_on_separate_layers()
	_test_autumn_events_resolve_cleanly()
	_test_autumn_collectible_isolation_and_compatibility()
	_test_frost_sickle_and_amber_scale_multipliers()
	_test_gale_plume_move_bonus_damage()
	_test_husk_plate_preview_and_commit_once()
	_test_rime_lantern_and_harvest_crown_lifecycle()
	_test_reaping_bell_kill_ap_and_heal()
	_test_crimson_bough_interrupt_shield_and_bonus()
	_test_echo_balance_unscathed_vs_damaged()
	_test_autumn_collectibles_save_roundtrip()
	for battle in _battles:
		if is_instance_valid(battle):
			battle.free()
	_battles.clear()


func _make_run(collectibles: Array[StringName], region: StringName = RealmScript.AUTUMN) -> SpringRun:
	var run := RunScript.begin(20261212)
	run.region_id = region
	for cid in collectibles:
		if not run.collectibles.has(cid):
			run.collectibles.append(cid)
	return run


func _make_battle(collectibles: Array[StringName], player_pos: Vector2i, enemy_positions: Array[Vector2i], enemy_ids: Array[String], heroes: Array[String] = ["sevrin"]) -> BattleController:
	var battle: BattleController = BattleControllerScript.new()
	root.add_child(battle)
	_battles.append(battle)
	battle.start_encounter(player_pos, enemy_positions, [] as Array[Vector2i], enemy_ids, heroes, [] as Array[Vector2i], [] as Array[StringName], 0, [player_pos] as Array[Vector2i], true)
	battle.run_state = RunStateScript.new()
	battle.run_state.collectible_ids.assign(collectibles)
	battle.request_deploy(player_pos)
	battle.request_begin_battle()
	return battle


func _test_autumn_event_catalog_and_pool_exclusion() -> void:
	var table: Dictionary = EventCatalogScript.seasonal_events("autumn")
	_check(table.size() == 10, "autumn seasonal event table contains 10 total events (8 regular + 2 guaranteed)", str(table.size()))
	for event_id in AUTUMN_REGULAR_EVENTS:
		_check(EventCatalogScript.has_event(StringName(event_id)), "regular autumn event %s exists" % event_id)
	for event_id in AUTUMN_GUARANTEED_EVENTS:
		_check(EventCatalogScript.has_event(StringName(event_id)), "guaranteed autumn event %s exists" % event_id)
	var profile: Dictionary = RealmScript.profile(RealmScript.AUTUMN)
	var pool: Array = profile.get("event_pool", [])
	_check(pool.size() == 8, "autumn random event pool holds exactly the 8 regular events", str(pool.size()))
	for gid in AUTUMN_GUARANTEED_EVENTS:
		_check(not pool.has(gid), "guaranteed autumn event %s is excluded from random event_pool" % gid)
	_check(str(profile.get("guaranteed_event", "")) == "autumn_frost_granary", "autumn profile declares autumn_frost_granary as guaranteed_event")
	_check(str(profile.get("guaranteed_exchange_event", "")) == "autumn_scale_exchange", "autumn profile declares autumn_scale_exchange as guaranteed_exchange_event")
	for raw_id in table.keys():
		var entry: Dictionary = table[raw_id]
		for option in entry.get("options", []):
			for effect in option.get("effects", []):
				_verify_effect_encounters(raw_id, effect)


func _verify_effect_encounters(event_id: String, effect: Dictionary) -> void:
	if str(effect.get("kind", "")) == EventCatalogScript.EFFECT_BATTLE:
		var enc := StringName(str(effect.get("encounter", "")))
		_check(EncounterCatalogScript.has_encounter(enc), "%s battle encounter %s resolves" % [event_id, String(enc)])
	if str(effect.get("kind", "")) == EventCatalogScript.EFFECT_RISK:
		for sub in effect.get("effects", []):
			_verify_effect_encounters(event_id, sub)


func _test_autumn_dual_guaranteed_events_on_separate_layers() -> void:
	for seed_value in range(101, 131):
		var map = GeneratorScript.generate(seed_value, RealmScript.AUTUMN)
		_check(map != null, "autumn map generates for seed %d" % seed_value)
		if map == null:
			continue
		ContentScript.fill(map, seed_value, RealmScript.AUTUMN)
		var granary_layers: Array[int] = []
		var exchange_layers: Array[int] = []
		for place in map.all_nodes():
			if place.kind != PlaceScript.Kind.EVENT:
				continue
			if place.payload == &"autumn_frost_granary":
				granary_layers.append(place.layer)
			elif place.payload == &"autumn_scale_exchange":
				exchange_layers.append(place.layer)
		_check(granary_layers.size() == 1, "seed %d places autumn_frost_granary exactly once" % seed_value, str(granary_layers))
		_check(exchange_layers.size() == 1, "seed %d places autumn_scale_exchange exactly once" % seed_value, str(exchange_layers))
		if granary_layers.size() == 1 and exchange_layers.size() == 1:
			_check(granary_layers[0] != exchange_layers[0], "seed %d places the two guaranteed autumn events on distinct layers" % seed_value)


func _test_autumn_events_resolve_cleanly() -> void:
	var run := _make_run([], RealmScript.AUTUMN)
	run.coins = 100
	run.supplies = 5
	run.memory_pages = 3
	var res1: Dictionary = EventCatalogScript.resolve(run, &"autumn_wind_mill", 0)
	_check(bool(res1.get("ok", false)) and run.supplies == 7, "autumn_wind_mill option 0 grants +2 supplies", str(res1))
	var res2: Dictionary = EventCatalogScript.resolve(run, &"autumn_scale_exchange", 2)
	_check(bool(res2.get("ok", false)) and run.memory_pages == 1 and int(run.dew.get("autumn", 0)) == 1, "autumn_scale_exchange trades 2 pages for autumn dew + shop discount", str(res2))
	_check(is_equal_approx(run.shop_price_multiplier, 0.80), "autumn_scale_exchange sets 0.80 shop price multiplier")
	var res3: Dictionary = EventCatalogScript.resolve(run, &"autumn_frost_granary", 1)
	_check(bool(res3.get("ok", false)) and run.collectibles.size() >= 1, "autumn_frost_granary option 1 grants a collectible and pages", str(res3))


func _test_autumn_collectible_isolation_and_compatibility() -> void:
	var report: Dictionary = CompatScript.analyze_catalog(CatalogScript.COLLECTIBLES)
	_check(bool(report.get("ok", false)), "compatibility analyzer reports zero errors across full catalog including Autumn", str(report.get("errors", [])))
	var spring_all: Array[String] = []
	spring_all.append_array(CatalogScript.candidates_for("normal", RealmScript.SPRING))
	spring_all.append_array(CatalogScript.candidates_for("elite", RealmScript.SPRING))
	spring_all.append_array(CatalogScript.candidates_for("boss", RealmScript.SPRING))
	spring_all.append_array(CatalogScript.candidates_for("legendary", RealmScript.SPRING))
	var summer_all: Array[String] = []
	summer_all.append_array(CatalogScript.candidates_for("normal", RealmScript.SUMMER))
	summer_all.append_array(CatalogScript.candidates_for("elite", RealmScript.SUMMER))
	summer_all.append_array(CatalogScript.candidates_for("boss", RealmScript.SUMMER))
	summer_all.append_array(CatalogScript.candidates_for("legendary", RealmScript.SUMMER))
	for id in CatalogScript.all_ids():
		if str(CatalogScript.COLLECTIBLES[id].get("region", "")) != "autumn":
			continue
		_check(not spring_all.has(id), "%s never leaks into Spring pools" % id)
		_check(not summer_all.has(id), "%s never leaks into Summer pools" % id)


func _test_frost_sickle_and_amber_scale_multipliers() -> void:
	var b1 := _make_battle([&"col_autumn_frost_sickle"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_reaper"])
	var hero = b1.get_active_character()
	var enemy = b1.get_actor("autumn_reaper_00")
	# Above 60% HP: no bonus.
	var m_high: float = AutumnRuntimeScript.outgoing_damage_multiplier(b1, hero, enemy, "basic_attack")
	_check(is_equal_approx(m_high, 1.0), "frost_sickle does not proc above 60% enemy HP", str(m_high))
	# Below 60% HP: +14% once per turn, up to 3 turns.
	enemy.health = int(floor(float(enemy.max_health) * 0.50))
	var m_low_1: float = AutumnRuntimeScript.outgoing_damage_multiplier(b1, hero, enemy, "basic_attack")
	var m_low_same_turn: float = AutumnRuntimeScript.outgoing_damage_multiplier(b1, hero, enemy, "basic_attack")
	_check(is_equal_approx(m_low_1, 1.14), "frost_sickle grants +14% below 60% HP", str(m_low_1))
	_check(is_equal_approx(m_low_same_turn, 1.0), "frost_sickle procs at most once per turn", str(m_low_same_turn))
	b1.turn_number = 2
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b1, hero, enemy, "basic_attack"), 1.14), "frost_sickle second trigger")
	b1.turn_number = 3
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b1, hero, enemy, "basic_attack"), 1.14), "frost_sickle third trigger")
	b1.turn_number = 4
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b1, hero, enemy, "basic_attack"), 1.0), "frost_sickle stops after 3 battle procs")

	var b2 := _make_battle([&"col_autumn_amber_scale"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_husk_warden"])
	var hero2 = b2.get_active_character()
	var warden = b2.get_actor("autumn_husk_warden_00")
	warden.shield = 0
	warden.skill_charge = 0
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b2, hero2, warden, "basic_attack"), 1.0), "amber_scale silent when unshielded and not full charge")
	warden.shield = 120
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b2, hero2, warden, "basic_attack"), 1.15), "amber_scale grants +15% vs shielded enemy")
	warden.shield = 0
	warden.skill_charge = warden.skill_charge_max
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b2, hero2, warden, "basic_attack"), 1.15), "amber_scale grants +15% vs full-charge enemy")
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b2, hero2, warden, "basic_attack"), 1.15), "amber_scale third trigger")
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b2, hero2, warden, "basic_attack"), 1.0), "amber_scale stops after 3 procs")


func _test_gale_plume_move_bonus_damage() -> void:
	var battle := _make_battle([&"col_autumn_gale_plume"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_husk_warden"])
	var hero = battle.get_active_character()
	var warden = battle.get_actor("autumn_husk_warden_00")
	warden.shield = 0
	var hp_before: int = warden.health
	BattleRuntimeScript.on_event(battle, {"type": "actor_moved", "actor_id": hero.actor_id, "steps": 1})
	BattleRuntimeScript.on_event(battle, {"type": "damage_applied", "actor_id": hero.actor_id, "target_id": warden.actor_id, "action_id": "basic_attack", "applied": 100})
	_check(warden.health == hp_before - 75, "gale_plume deals 75 bonus damage on first direct hit after move", "%d -> %d" % [hp_before, warden.health])
	# Second hit without moving again does not proc.
	var hp_after_first: int = warden.health
	BattleRuntimeScript.on_event(battle, {"type": "damage_applied", "actor_id": hero.actor_id, "target_id": warden.actor_id, "action_id": "basic_attack", "applied": 100})
	_check(warden.health == hp_after_first, "gale_plume does not proc twice from a single move")


func _test_husk_plate_preview_and_commit_once() -> void:
	var battle := _make_battle([&"col_autumn_husk_plate"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_reaper"])
	var hero = battle.get_active_character()
	var reaper = battle.get_actor("autumn_reaper_00")
	var preview1: int = BattleRuntimeScript.preview_incoming_flat_reduction(battle, hero, reaper, 800, "physical")
	var preview2: int = BattleRuntimeScript.preview_incoming_flat_reduction(battle, hero, reaper, 800, "physical")
	_check(preview1 > 0 and preview1 == preview2 and preview1 <= 160, "husk_plate preview is pure and capped at 160", str(preview1))
	var committed: int = BattleRuntimeScript.incoming_flat_reduction(battle, hero, reaper, 800, "physical")
	_check(committed == preview1, "husk_plate commits the previewed reduction")
	var after_commit: int = BattleRuntimeScript.preview_incoming_flat_reduction(battle, hero, reaper, 800, "physical")
	_check(after_commit == 0, "husk_plate triggers only once per battle", str(after_commit))


func _test_rime_lantern_and_harvest_crown_lifecycle() -> void:
	var battle := _make_battle([&"col_autumn_rime_lantern", &"col_autumn_harvest_crown"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_reaper"])
	var hero = battle.get_active_character()
	var enemy = battle.get_actor("autumn_reaper_00")
	_check(hero.shield >= 230, "rime_lantern (90) + harvest_crown (140) grant combined starting shield", str(hero.shield))
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(battle, hero, enemy, "basic_attack"), 1.10), "harvest_crown grants +10% on turn 1")
	battle.turn_number = 4
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(battle, hero, enemy, "basic_attack"), 1.0), "harvest_crown damage bonus expires after turn 3")
	hero.health = maxi(1, hero.max_health - 200)
	var before_heal: int = hero.health
	BattleRuntimeScript.on_event(battle, {"type": "battle_victory"})
	_check(hero.health > before_heal and hero.health <= before_heal + 160, "harvest_crown heals up to 160 on victory", "%d -> %d" % [before_heal, hero.health])


func _test_reaping_bell_kill_ap_and_heal() -> void:
	var battle := _make_battle([&"col_autumn_reaping_bell"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_reaper"])
	var hero = battle.get_active_character()
	var enemy = battle.get_actor("autumn_reaper_00")
	battle.ap.current = 1
	hero.health = maxi(1, hero.max_health - 200)
	var hp_before: int = hero.health
	BattleRuntimeScript.on_event(battle, {"type": "actor_defeated", "target_id": enemy.actor_id})
	_check(battle.ap.current == 2, "reaping_bell grants +1 AP on first enemy defeat", str(battle.ap.current))
	_check(hero.health > hp_before and hero.health <= hp_before + 120, "reaping_bell heals active hero up to 120", "%d -> %d" % [hp_before, hero.health])
	# Second defeat does not trigger again.
	battle.ap.current = 1
	BattleRuntimeScript.on_event(battle, {"type": "actor_defeated", "target_id": enemy.actor_id})
	_check(battle.ap.current == 1, "reaping_bell triggers only once per battle")


func _test_crimson_bough_interrupt_shield_and_bonus() -> void:
	var battle := _make_battle([&"col_autumn_crimson_bough"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_reaper"])
	var hero = battle.get_active_character()
	var enemy = battle.get_actor("autumn_reaper_00")
	var shield_before: int = hero.shield
	BattleRuntimeScript.on_event(battle, {"type": "enemy_skill_interrupted", "actor_id": hero.actor_id, "target_id": enemy.actor_id})
	_check(hero.shield == shield_before + 120, "crimson_bough grants 120 team shield on interrupt", "%d -> %d" % [shield_before, hero.shield])
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(battle, hero, enemy, "basic_attack"), 1.12), "crimson_bough grants +12% direct damage on the interrupt turn")
	battle.turn_number += 1
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(battle, hero, enemy, "basic_attack"), 1.0), "crimson_bough damage bonus expires next turn")


func _test_echo_balance_unscathed_vs_damaged() -> void:
	# Unscathed turn 1 -> procs on turn 2.
	var b1 := _make_battle([&"col_autumn_echo_balance"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_reaper"])
	var h1 = b1.get_active_character()
	var e1 = b1.get_actor("autumn_reaper_00")
	b1.turn_number = 2
	var s_before: int = h1.shield
	BattleRuntimeScript.on_event(b1, {"type": "player_turn_started"})
	_check(h1.shield == s_before + 100, "echo_balance grants 100 shield after an unscathed turn", "%d -> %d" % [s_before, h1.shield])
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b1, h1, e1, "basic_attack"), 1.18), "echo_balance grants +18% direct damage after an unscathed turn")

	# Damaged on turn 1 -> does NOT proc on turn 2.
	var b2 := _make_battle([&"col_autumn_echo_balance"], Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_reaper"])
	var h2 = b2.get_active_character()
	var e2 = b2.get_actor("autumn_reaper_00")
	BattleRuntimeScript.on_event(b2, {"type": "damage_applied", "actor_id": e2.actor_id, "target_id": h2.actor_id, "applied": 50})
	b2.turn_number = 2
	var s2_before: int = h2.shield
	BattleRuntimeScript.on_event(b2, {"type": "player_turn_started"})
	_check(h2.shield == s2_before, "echo_balance does not proc after taking HP damage")
	_check(is_equal_approx(AutumnRuntimeScript.outgoing_damage_multiplier(b2, h2, e2, "basic_attack"), 1.0), "echo_balance grants no damage bonus after taking HP damage")


func _test_autumn_collectibles_save_roundtrip() -> void:
	var run := _make_run([&"col_autumn_frost_sickle", &"col_autumn_harvest_crown", &"col_autumn_echo_balance"], RealmScript.AUTUMN)
	var data: Dictionary = run.to_dict()
	var restored: SpringRun = RunScript.from_dict(data)
	_check(restored != null, "run with Autumn collectibles restores cleanly from save dict")
	if restored != null:
		_check(restored.has_collectible(&"col_autumn_frost_sickle")
			and restored.has_collectible(&"col_autumn_harvest_crown")
			and restored.has_collectible(&"col_autumn_echo_balance"),
			"all Autumn collectibles survive SpringRun save/load round-trip")
