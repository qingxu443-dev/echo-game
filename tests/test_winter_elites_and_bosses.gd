extends "res://tests/framework/test_case.gd"

## Winter Realm Phase 3 regression suite:
## 3 Winter elites (E-W001..E-W006), 3 Winter 3-phase bosses, real 3x3 boss
## EncounterDefinition start_encounter_definition across Autumn/Winter/Finale,
## phase shields, ward nodes, and BossDialogueCatalog lines.

const BattleControllerScript = preload("res://scripts/battle/battle_controller.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const WinterResolverScript = preload("res://scripts/battle/winter_enemy_resolver.gd")
const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const RealmScript = preload("res://scripts/realm/realm_content.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const BossDialogueScript = preload("res://scripts/spring/boss_dialogue_catalog.gd")

const WINTER_ELITE_IDS: Array[String] = [
	"winter_elite_glacier_knight",
	"winter_elite_blizzard_cantor",
	"winter_elite_frost_hound",
]

const WINTER_BOSS_IDS: Array[String] = [
	"boss_winter_glacier_warden",
	"boss_winter_white_eclipse",
	"boss_winter_silent_hearth",
]

var _battles: Array = []


func _run() -> void:
	_test_winter_elite_and_boss_catalogs_and_dialogues()
	_test_winter_elite_and_boss_pools_and_real_3x3_encounter_builds()
	_test_winter_elite_skills()
	_test_glacier_warden_three_phases_and_wards()
	_test_white_eclipse_and_silent_hearth_phase_growth()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()


func _new_battle(player_pos: Vector2i, enemy_cells: Array[Vector2i], enemy_ids: Array[String], ward_nodes: int = 0) -> BattleController:
	var battle: BattleController = BattleControllerScript.new()
	root.add_child(battle)
	_battles.append(battle)
	var ok: bool = battle.start_encounter(
		player_pos, enemy_cells, [] as Array[Vector2i], enemy_ids, ["sevrin"] as Array[String],
		[] as Array[Vector2i], [] as Array[StringName], ward_nodes
	)
	_check(ok, "battle starts cleanly for %s" % str(enemy_ids))
	return battle


func _test_winter_elite_and_boss_catalogs_and_dialogues() -> void:
	_check(EnemyCatalogScript.WINTER_ELITE_DEFINITIONS.size() == 3, "winter registers 3 dedicated elites")
	_check(EnemyCatalogScript.WINTER_BOSS_DEFINITIONS.size() == 3, "winter registers 3 dedicated bosses")
	for id in WINTER_ELITE_IDS:
		var def = EnemyCatalogScript.get_definition(id)
		_check(def != null and def.is_valid() and def.tier == 1, "winter elite %s validates at tier 1" % id)
	for id in WINTER_BOSS_IDS:
		var def = EnemyCatalogScript.get_definition(id)
		_check(def != null and def.is_valid() and def.tier == 2 and def.footprint_size == Vector2i(3, 3),
			"winter boss %s validates at tier 2 with 3x3 footprint" % id)
		_check(not BossDialogueScript.intro_line(StringName(id)).is_empty(), "%s has intro dialogue" % id)
		_check(not BossDialogueScript.phase_line(StringName(id), 2).is_empty(), "%s has phase 2 dialogue" % id)
		_check(not BossDialogueScript.phase_line(StringName(id), 3).is_empty(), "%s has phase 3 dialogue" % id)
		_check(not BossDialogueScript.outro_line(StringName(id)).is_empty(), "%s has outro dialogue" % id)
	for sid in [&"glacier_charge", &"blizzard_hymn", &"frost_pounce", &"permafrost_judgment", &"whiteout_storm", &"silent_ember_wave"]:
		_check(EnemySkillCatalogScript.has(sid), "skill catalog registers %s" % String(sid))


func _start_from_def(b: BattleController, def: EncounterDefinition) -> bool:
	if def == null:
		return false
	return b.start_encounter(
		def.player_cell, def.enemy_cells, def.obstacles, def.enemy_archetypes,
		def.character_ids, def.ally_cells, def.chest_items, def.ward_nodes,
		[] as Array[Vector2i], false, def.enemy_stat_multiplier
	)


func _test_winter_elite_and_boss_pools_and_real_3x3_encounter_builds() -> void:
	var profile: Dictionary = RealmScript.profile(RealmScript.WINTER)
	var elites: Array = profile.get("elite_pool", [])
	var bosses: Array = profile.get("boss_pool", [])
	_check(elites.size() == 6, "winter elite pool has all 6 E-W001..E-W006 encounters", str(elites.size()))
	_check(bosses.size() == 3, "winter boss pool rotates across all 3 winter bosses", str(bosses))
	for eid in elites:
		var enc := StringName(str(eid))
		_check(EncounterCatalogScript.status_of(enc) == "elite" and EncounterCatalogScript.is_elite_or_boss(enc),
			"%s reports elite status" % str(eid))
		var def := EncounterCatalogScript.build(enc, ["sakura", "sevrin", "dest_lee"] as Array[String])
		var b: BattleController = BattleControllerScript.new()
		root.add_child(b)
		_battles.append(b)
		_check(_start_from_def(b, def), "%s starts cleanly via EncounterDefinition" % str(eid))
	# Verify real EncounterDefinition start for ALL 3x3 Autumn, Winter, and Finale bosses!
	var all_3x3_bosses: Array[String] = [
		"boss_autumn_reaping_scale", "boss_autumn_crimson_canopy", "boss_autumn_hollow_granary",
		"boss_winter_glacier_warden", "boss_winter_white_eclipse", "boss_winter_silent_hearth",
		"boss_finale_unending_spring",
	]
	for bid in all_3x3_bosses:
		var bdef := EncounterCatalogScript.build(StringName(bid), ["sakura", "sevrin", "dest_lee"] as Array[String])
		var bb: BattleController = BattleControllerScript.new()
		root.add_child(bb)
		_battles.append(bb)
		_check(_start_from_def(bb, bdef), "3x3 boss %s starts cleanly in 3-hero party" % bid)


func _test_winter_elite_skills() -> void:
	# glacier_charge
	var b1 := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["winter_elite_glacier_knight"])
	var knight = b1.get_actor("winter_elite_glacier_knight_00")
	knight.skill_charge = knight.skill_charge_max
	b1.intents = IntentPlanner.plan(b1)
	_check(b1.intents.size() == 1 and b1.intents[0].action_id == "glacier_charge" and b1.intents[0].interruptible,
		"glacier_knight plans interruptible glacier_charge with pursuit")
	b1.end_player_turn()
	_check(knight.skill_charge == 0 and HazardFieldScript.cells_of_kind(b1, HazardFieldScript.KIND_ICE_SHARD).size() == 3,
		"glacier_charge lays 3 ice_shard tiles")

	# blizzard_hymn
	var b2 := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["winter_elite_blizzard_cantor"])
	var cantor = b2.get_actor("winter_elite_blizzard_cantor_00")
	cantor.skill_charge = cantor.skill_charge_max
	b2.intents = IntentPlanner.plan(b2)
	_check(b2.intents.size() == 1 and b2.intents[0].action_id == "blizzard_hymn" and b2.intents[0].affected_cells.size() == 5,
		"blizzard_cantor plans 5-cell plus-cross blizzard_hymn")
	b2.end_player_turn()
	_check(cantor.shield == roundi(float(cantor.max_health) * 0.10), "blizzard_hymn grants 10% max HP shield on resolution")

	# frost_pounce
	var b3 := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["winter_elite_frost_hound"])
	var hound = b3.get_actor("winter_elite_frost_hound_00")
	hound.skill_charge = hound.skill_charge_max
	b3.intents = IntentPlanner.plan(b3)
	_check(b3.intents.size() == 1 and b3.intents[0].action_id == "frost_pounce" and b3.intents[0].affected_cells.size() == 3,
		"frost_hound plans 3-cell frost_pounce corridor")


func _test_glacier_warden_three_phases_and_wards() -> void:
	var battle := _new_battle(Vector2i(3, 6), [Vector2i(3, 2)], ["boss_winter_glacier_warden"], 2)
	var boss = battle.get_actor("boss_winter_glacier_warden_00")
	var phase_events: Array[Dictionary] = []
	battle.battle_event.connect(func(ev: Dictionary):
		if str(ev.get("type", "")) == "winter_boss_phase_changed":
			phase_events.append(ev)
	)
	var ward_count := 0
	for b in battle.alive_beacons():
		if str(b.get("kind", "")) == "ward_node":
			ward_count += 1
	_check(ward_count == 2, "glacier_warden spawns 2 ward nodes", str(ward_count))

	boss.skill_charge = boss.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	var p1_cells: int = battle.intents[0].affected_cells.size() if not battle.intents.is_empty() else 0
	_check(p1_cells > 0 and battle.intents[0].interruptible, "phase 1 permafrost_judgment is interruptible")

	boss.health = int(float(boss.max_health) * 0.71)
	battle._apply_damage(boss.actor_id, 700, "sevrin", "test_hit", "physical", false)
	_check(WinterResolverScript.boss_phase(boss) == 2 and boss.shield == 350 and phase_events.size() == 1,
		"glacier_warden enters phase 2 with 350 shield")
	battle.intents = IntentPlanner.plan(battle)
	var p2_cells: int = battle.intents[0].affected_cells.size()
	_check(p2_cells > p1_cells, "phase 2 permafrost_judgment extends cross arms", "%d -> %d" % [p1_cells, p2_cells])

	boss.shield = 0
	boss.health = int(float(boss.max_health) * 0.36)
	battle._apply_damage(boss.actor_id, 700, "sevrin", "test_hit", "physical", false)
	_check(WinterResolverScript.boss_phase(boss) == 3 and boss.shield == 520 and phase_events.size() == 2,
		"glacier_warden enters phase 3 with 520 shield")


func _test_white_eclipse_and_silent_hearth_phase_growth() -> void:
	var b1 := _new_battle(Vector2i(3, 5), [Vector2i(3, 2)], ["boss_winter_white_eclipse"])
	var eclipse = b1.get_actor("boss_winter_white_eclipse_00")
	eclipse.skill_charge = eclipse.skill_charge_max
	b1.intents = IntentPlanner.plan(b1)
	_check(b1.intents[0].affected_cells.size() == 5, "white_eclipse phase 1 covers 5-cell cross")
	eclipse.health = int(float(eclipse.max_health) * 0.60)
	b1.intents = IntentPlanner.plan(b1)
	_check(b1.intents[0].affected_cells.size() == 9, "white_eclipse phase 2 expands to 3x3 storm")

	var b2 := _new_battle(Vector2i(3, 5), [Vector2i(3, 2)], ["boss_winter_silent_hearth"])
	var hearth = b2.get_actor("boss_winter_silent_hearth_00")
	hearth.skill_charge = hearth.skill_charge_max
	b2.intents = IntentPlanner.plan(b2)
	_check(b2.intents[0].affected_cells.size() == 5 and b2.intents[0].interruptible, "silent_hearth phase 1 covers 5 diagonal X tiles")
	hearth.health = int(float(hearth.max_health) * 0.60)
	b2.intents = IntentPlanner.plan(b2)
	_check(b2.intents[0].affected_cells.size() == 7, "silent_hearth phase 2 expands to 7 tiles")
	hearth.health = int(float(hearth.max_health) * 0.30)
	b2.intents = IntentPlanner.plan(b2)
	_check(b2.intents[0].affected_cells.size() == 9, "silent_hearth phase 3 expands to full 9-tile seal")
