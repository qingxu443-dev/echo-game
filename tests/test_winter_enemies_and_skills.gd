extends "res://tests/framework/test_case.gd"

## Winter Realm Phase 1 regression suite:
## 4 Winter ordinary enemies, ice_shard hazard & shatter-knockback def-down/shield,
## Winter Realm Law (`冬凛律`), and W001..W009 encounter construction.

const BattleControllerScript = preload("res://scripts/battle/battle_controller.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const KnockbackServiceScript = preload("res://scripts/battle/knockback_service.gd")
const RealmBattleRulesScript = preload("res://scripts/battle/realm_battle_rules.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")

const WINTER_COMMON_IDS: Array[String] = [
	"winter_frost_lancer",
	"winter_snow_owl",
	"winter_glacier_guard",
	"winter_rime_wisp",
]

var _battles: Array = []


func _run() -> void:
	_test_winter_common_catalog_and_encounters()
	_test_frost_lance_interruptible_and_ice_shard()
	_test_snow_bolt_and_glacier_bulwark()
	_test_rime_lantern_and_ice_shard_shatter_with_winter_law()
	_test_winter_law_end_turn_shield_primes_next_strike()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()


func _new_battle(player_pos: Vector2i, enemy_cells: Array[Vector2i], enemy_ids: Array[String], region: StringName = &"") -> BattleController:
	var battle: BattleController = BattleControllerScript.new()
	root.add_child(battle)
	_battles.append(battle)
	if region != &"":
		if battle.run_state == null:
			battle.run_state = RunStateScript.new()
		battle.run_state.reset()
		battle.run_state.region_id = region
	var ok: bool = battle.start_encounter(
		player_pos, enemy_cells, [] as Array[Vector2i], enemy_ids, ["sevrin"] as Array[String]
	)
	_check(ok, "battle starts cleanly for %s" % str(enemy_ids))
	return battle


func _test_winter_common_catalog_and_encounters() -> void:
	_check(EnemyCatalogScript.WINTER_COMMON_DEFINITIONS.size() == 4, "winter registers 4 dedicated ordinary enemies")
	for id in WINTER_COMMON_IDS:
		var def = EnemyCatalogScript.get_definition(id)
		_check(def != null and def.is_valid(), "winter enemy %s loads and validates" % id)
		if def != null:
			_check(def.tier == 0, "winter common %s has tier 0" % id)
			_check(not def.lore_zh.is_empty() and not def.mechanics_zh.is_empty(), "%s has lore & mechanics" % id)
	for skill_id in [&"frost_lance", &"snow_bolt", &"glacier_bulwark", &"rime_lantern_burst"]:
		_check(EnemySkillCatalogScript.has(skill_id), "skill catalog registers %s" % String(skill_id))
	_check(EncounterCatalogScript.WINTER_ENCOUNTERS.size() == 9, "W001..W009 registers 9 winter encounters")
	for wid in EncounterCatalogScript.WINTER_ENCOUNTERS.keys():
		var built := EncounterCatalogScript.build(StringName(wid), ["sakura", "sevrin"])
		_check(built != null, "%s builds an EncounterDefinition" % wid)
		for unit_id in EncounterCatalogScript.roster_of(StringName(wid)):
			_check(unit_id.begins_with("winter_"), "%s uses pure Winter enemies (%s)" % [wid, unit_id])


func _test_frost_lance_interruptible_and_ice_shard() -> void:
	var battle := _new_battle(Vector2i(3, 4), [Vector2i(3, 2)], ["winter_frost_lancer"])
	var lancer = battle.get_actor("winter_frost_lancer_00")
	lancer.skill_charge = lancer.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	_check(battle.intents.size() == 1 and battle.intents[0].action_id == "frost_lance", "full-charge lancer plans frost_lance")
	_check(battle.intents[0].interruptible, "frost_lance is interruptible")
	_check(battle.intents[0].affected_cells.size() == 2, "frost_lance pierces 2 orthogonal cells")
	battle.end_player_turn()
	_check(battle.hazards.has(Vector2i(3, 4)) and str(battle.hazards[Vector2i(3, 4)].get("kind", "")) == HazardFieldScript.KIND_ICE_SHARD,
		"frost_lance leaves ice_shard hazard on impacted lane")


func _test_snow_bolt_and_glacier_bulwark() -> void:
	var battle := _new_battle(Vector2i(3, 5), [Vector2i(3, 1), Vector2i(2, 1)], ["winter_snow_owl", "winter_glacier_guard"])
	var owl = battle.get_actor("winter_snow_owl_00")
	var guard = battle.get_actor("winter_glacier_guard_01")
	var hero = battle.get_actor("sevrin")
	owl.health -= 200
	owl.skill_charge = owl.skill_charge_max
	guard.skill_charge = guard.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	battle.end_player_turn()
	_check(owl.shield == 420, "glacier_bulwark shields injured ordinary ally for 420", str(owl.shield))
	_check(hero.defense_penalty >= 70, "snow_bolt applies 70 temporary defense penalty on hit", str(hero.defense_penalty))


func _test_rime_lantern_and_ice_shard_shatter_with_winter_law() -> void:
	var battle := _new_battle(Vector2i(3, 5), [Vector2i(3, 2)], ["winter_rime_wisp"], &"winter")
	var wisp = battle.get_actor("winter_rime_wisp_00")
	var hero = battle.get_actor("sevrin")
	wisp.skill_charge = wisp.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	battle.end_player_turn()
	_check(battle.hazards.has(Vector2i(3, 5)) and str(battle.hazards[Vector2i(3, 5)].get("kind", "")) == HazardFieldScript.KIND_ICE_SHARD,
		"rime_lantern_burst lays ice_shard tiles")
	# Place ice_shard behind wisp's actual current cell and knock wisp into it -> shatters ice, applies 80 def down, and Winter Law grants 60 shield!
	var knock_dir: Vector2i = Vector2i(0, -1) if wisp.cell.y > 0 else Vector2i(1, 0)
	var ice_cell: Vector2i = wisp.cell + knock_dir
	battle.blocked_cells.erase(ice_cell)
	battle.beacons.erase(ice_cell)
	HazardFieldScript.spawn(battle, [ice_cell], HazardFieldScript.KIND_ICE_SHARD, 120, hero.actor_id, 2)
	hero.shield = 0
	var hp_before: int = wisp.health
	KnockbackServiceScript.apply(battle, hero, wisp, knock_dir, 100)
	_check(not battle.hazards.has(ice_cell), "knocking enemy onto ice_shard shatters and removes the tile", "wisp=%s ice=%s" % [str(wisp.cell), str(ice_cell)])
	_check(wisp.health < hp_before and wisp.defense_penalty >= 80, "ice_shard shatter deals bonus damage and 80 defense down")
	_check(hero.shield == 60, "Winter Law grants 60 shield on ice_shard shatter", str(hero.shield))


func _test_winter_law_end_turn_shield_primes_next_strike() -> void:
	var law := RealmBattleRulesScript.describe(&"winter")
	_check(str(law.get("title", "")).contains("冬凛律"), "Winter law describes 冬凛律")
	var plain := _new_battle(Vector2i(3, 5), [Vector2i(3, 4)], ["winter_glacier_guard"], &"winter")
	var boosted := _new_battle(Vector2i(3, 5), [Vector2i(3, 4)], ["winter_glacier_guard"], &"winter")
	plain.end_player_turn()
	boosted.get_actor("sevrin").grant_shield(200)
	boosted.end_player_turn()

	var p_enemy = plain.get_actor("winter_glacier_guard_00")
	var b_enemy = boosted.get_actor("winter_glacier_guard_00")
	p_enemy.shield = 0
	b_enemy.shield = 0
	var p_before: int = p_enemy.health
	var b_before: int = b_enemy.health
	plain._apply_damage(p_enemy.actor_id, 500, "sevrin", "basic_attack", "physical", false)
	boosted._apply_damage(b_enemy.actor_id, 500, "sevrin", "basic_attack", "physical", false)
	var p_dealt: int = p_before - p_enemy.health
	var b_dealt: int = b_before - b_enemy.health
	_check(b_dealt > p_dealt, "ending turn with shield primes +12% first direct attack next turn", "%d vs %d" % [b_dealt, p_dealt])
	# Second hit in the same turn is unprimed.
	var b2_before: int = b_enemy.health
	boosted._apply_damage(b_enemy.actor_id, 500, "sevrin", "basic_attack", "physical", false)
	_check(b2_before - b_enemy.health == p_dealt, "primed winter bonus consumes after the first strike", "%d vs %d (first=%d)" % [b2_before - b_enemy.health, p_dealt, b_dealt])
