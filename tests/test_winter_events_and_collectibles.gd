extends "res://tests/framework/test_case.gd"

## Winter Realm Phase 2 regression suite:
## 8+2 Winter events, separate-layer guaranteed placement, cross-region chains,
## and all 9 region-locked Winter collectibles in live combat.

const BattleControllerScript = preload("res://scripts/battle/battle_controller.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const WinterRuntimeScript = preload("res://scripts/battle/winter_collectible_battle_runtime.gd")
const RealmScript = preload("res://scripts/realm/realm_content.gd")
const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")

var _battles: Array = []


func _run() -> void:
	_test_winter_events_and_guaranteed_placement()
	_test_winter_cross_region_chains()
	_test_winter_collectible_pool_isolation()
	_test_winter_collectibles_in_combat()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()


func _make_battle(cols: Array[StringName]) -> BattleController:
	var battle: BattleController = BattleControllerScript.new()
	root.add_child(battle)
	_battles.append(battle)
	if battle.run_state == null:
		battle.run_state = RunStateScript.new()
	battle.run_state.reset()
	battle.run_state.region_id = &"winter"
	battle.run_state.collectible_ids.assign(cols)
	var ok: bool = battle.start_encounter(
		Vector2i(3, 5), [Vector2i(3, 4)], [] as Array[Vector2i],
		["winter_frost_lancer"] as Array[String], ["sevrin"] as Array[String]
	)
	_check(ok, "winter collectible test battle starts")
	return battle


func _test_winter_events_and_guaranteed_placement() -> void:
	var table: Dictionary = EventCatalogScript.seasonal_events("winter")
	_check(table.size() == 10, "Winter registers 8 regular + 2 guaranteed events", str(table.size()))
	for legacy_id in [&"winter_shelter", &"winter_frozen_spring", &"winter_bell", &"winter_last_light"]:
		_check(EventCatalogScript.has_event(legacy_id), "legacy Winter event %s remains compatible" % String(legacy_id))

	var all_have_both := true
	var separate_layers := true
	for s in range(40):
		var m := GeneratorScript.generate(3000 + s, RealmScript.WINTER)
		ContentScript.fill(m, 3000 + s, RealmScript.WINTER)
		var sanc_layer := -1
		var exch_layer := -1
		for node in m.all_nodes():
			if node.payload == &"winter_glacier_sanctuary":
				sanc_layer = node.layer
			elif node.payload == &"winter_hearth_exchange":
				exch_layer = node.layer
		if sanc_layer < 0 or exch_layer < 0:
			all_have_both = false
		elif sanc_layer == exch_layer:
			separate_layers = false
	_check(all_have_both, "40 Winter seeds always place both guaranteed Winter events")
	_check(separate_layers, "guaranteed Winter sanctuary and hearth exchange sit on distinct layers")

	var run := SpringRun.begin(88, false, RealmScript.WINTER)
	var res := EventCatalogScript.resolve(run, &"winter_glacier_sanctuary", 0)
	_check(bool(res.get("ok", false)) and int(run.dew.get("winter", 0)) == 1, "glacier sanctuary option 0 awards Winter Dew")


func _test_winter_cross_region_chains() -> void:
	var run := SpringRun.begin(91, false, RealmScript.WINTER)
	run.event_log["stranded_caravan"] = {"option": 0}
	run.event_log["unsent_letter"] = {"option": 0}
	run.event_log["unworshipped_shrine"] = {"option": 0}
	var c0: int = run.coins
	var s0: int = run.supplies
	EventCatalogScript.resolve(run, &"winter_abandoned_sled", 0)
	_check(run.coins == c0 + 20 + 30 and run.supplies == s0 + 1, "Spring caravan chain pays bonus supplies & coins in Winter")
	var p0: int = run.memory_pages
	EventCatalogScript.resolve(run, &"winter_last_light", 2)
	_check(run.memory_pages == p0 + 2, "Spring unsent letter chain pays +2 memory pages in Winter")
	var c1: int = run.coins
	EventCatalogScript.resolve(run, &"winter_starlit_shrine", 1)
	_check(run.coins == c1 + 35, "Spring shrine chain pays +35 coins at Winter starlit shrine")


func _test_winter_collectible_pool_isolation() -> void:
	for region in [&"spring", &"summer", &"autumn"]:
		for pool in ["normal", "elite", "boss", "shop", "event", "legendary"]:
			var cands := CollectibleCatalogScript.candidates_for(pool, region)
			for cid in cands:
				_check(not cid.begins_with("col_winter_"), "%s in %s excludes Winter collectibles" % [pool, String(region)])
	var w_elite := CollectibleCatalogScript.candidates_for("elite", &"winter")
	var w_epic := CollectibleCatalogScript.candidates_for("boss_epic", &"winter")
	var w_leg := CollectibleCatalogScript.candidates_for("legendary", &"winter")
	_check(w_elite.filter(func(id): return str(id).begins_with("col_winter_")).size() == 4, "4 Winter rares enter Winter elite pool")
	_check(w_epic.filter(func(id): return str(id).begins_with("col_winter_")).size() == 3, "3 Winter epics enter Winter boss_epic pool")
	_check(w_leg.filter(func(id): return str(id).begins_with("col_winter_")).size() == 2, "2 Winter legendaries enter Winter legendary pool")


func _test_winter_collectibles_in_combat() -> void:
	# 1. ice_buckle (110) + permafrost_seal (160) starting shields + permafrost_seal +14% while shielded + frost_needle +15% on hazard
	var b1 := _make_battle([&"col_winter_ice_buckle", &"col_winter_permafrost_seal", &"col_winter_frost_needle"] as Array[StringName])
	var hero = b1.get_actor("sevrin")
	var enemy = b1.get_actor("winter_frost_lancer_00")
	_check(hero.shield >= 270, "ice_buckle (110) + permafrost_seal (160) grant 270+ opening shield", str(hero.shield))
	HazardFieldScript.spawn(b1, [enemy.cell], HazardFieldScript.KIND_ICE_SHARD, 100, hero.actor_id, 2)
	var mult: float = WinterRuntimeScript.outgoing_damage_multiplier(b1, hero, enemy, "basic_attack")
	_check(is_equal_approx(mult, 1.29), "permafrost_seal (+14%) + frost_needle (+15%) combine to 1.29x", str(mult))

	# 2. hearth_coal end-of-turn heal while shielded & glacier_mirror reflect & long_night_cloak emergency shield
	var b2 := _make_battle([&"col_winter_hearth_coal", &"col_winter_glacier_mirror", &"col_winter_long_night_cloak"] as Array[StringName])
	var h2 = b2.get_actor("sevrin")
	var e2 = b2.get_actor("winter_frost_lancer_00")
	h2.health = int(float(h2.max_health) * 0.75)
	h2.grant_shield(150)
	var e2_hp_before: int = e2.health
	b2.end_player_turn()
	_check(e2.health == e2_hp_before - 110, "glacier_mirror reflects 110 magical damage when shielded defender is struck", "%d -> %d" % [e2_hp_before, e2.health])
	h2.shield = 0
	h2.health = int(float(h2.max_health) * 0.42)
	b2._apply_damage(h2.actor_id, 400, e2.actor_id, "basic_melee", "physical", true)
	_check(h2.shield == 220, "long_night_cloak grants 220 emergency shield on first drop below 40% HP", str(h2.shield))

	# 3. snow_boot movement damage reduction, bell_clapper interrupt reward, solstice_lantern skill proc
	var b3 := _make_battle([&"col_winter_snow_boot", &"col_winter_bell_clapper", &"col_winter_solstice_lantern"] as Array[StringName])
	var h3 = b3.get_actor("sevrin")
	var e3 = b3.get_actor("winter_frost_lancer_00")
	b3._emit_event("actor_moved", h3.actor_id, "", "move")
	var red: int = WinterRuntimeScript.preview_incoming_flat_reduction(b3, h3, e3, 800, "physical")
	_check(red > 0 and red <= 180, "snow_boot previews 18% incoming reduction after moving", str(red))
	h3.shield = 0
	var energy_before: int = h3.ultimate_energy
	b3._emit_event("enemy_skill_interrupted", h3.actor_id, e3.actor_id, "test_interrupt")
	_check(h3.shield == 130 and h3.ultimate_energy == mini(h3.ultimate_energy_max, energy_before + 1),
		"bell_clapper grants 130 shield and +1 ultimate energy on first interrupt")
	b3._emit_event("skill_resolved", h3.actor_id, e3.actor_id, "oathblade")
	_check(h3.shield == 220, "solstice_lantern grants +90 shield on active skill resolution", str(h3.shield))
