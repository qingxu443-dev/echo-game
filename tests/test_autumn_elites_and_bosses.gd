extends "res://tests/framework/test_case.gd"

## Phase 3 regression suite for Autumn Realm elites, bosses, 3-phase boss
## transitions, skill geometry, encounter pools, and zero-conflict boundaries.

const BattleControllerScript = preload("res://scripts/battle/battle_controller.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const AutumnResolverScript = preload("res://scripts/battle/autumn_enemy_resolver.gd")
const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const RealmScript = preload("res://scripts/realm/realm_content.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")

const AUTUMN_ELITE_IDS: Array[String] = [
	"autumn_elite_frost_harvester",
	"autumn_elite_amber_bell",
	"autumn_elite_wither_shepherd",
]

const AUTUMN_BOSS_IDS: Array[String] = [
	"boss_autumn_reaping_scale",
	"boss_autumn_crimson_canopy",
	"boss_autumn_hollow_granary",
]

var _battles: Array = []


func _run() -> void:
	_test_autumn_elite_and_boss_catalogs()
	_test_autumn_elite_and_boss_encounter_pools()
	_test_harvest_cleave_interruptible_and_rime()
	_test_amber_toll_five_cell_cross_and_rime()
	_test_wither_herding_corridor_and_self_shield()
	_test_reaping_scale_three_phases_and_arm_growth()
	_test_crimson_canopy_phase_expansion_to_3x3()
	_test_hollow_granary_seal_and_ward_nodes()
	for battle in _battles:
		if is_instance_valid(battle):
			battle.free()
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


func _test_autumn_elite_and_boss_catalogs() -> void:
	_check(EnemyCatalogScript.AUTUMN_ELITE_DEFINITIONS.size() == 3, "autumn registers 3 dedicated elites")
	_check(EnemyCatalogScript.AUTUMN_BOSS_DEFINITIONS.size() == 3, "autumn registers 3 dedicated bosses")
	for id in AUTUMN_ELITE_IDS:
		var def = EnemyCatalogScript.get_definition(id)
		_check(def != null and def.is_valid(), "autumn elite %s loads and validates" % id)
		if def != null:
			_check(def.tier == 1, "autumn elite %s has tier 1" % id)
			_check(not def.lore_zh.is_empty() and not def.mechanics_zh.is_empty(), "autumn elite %s includes lore and mechanics" % id)
	for id in AUTUMN_BOSS_IDS:
		var def = EnemyCatalogScript.get_definition(id)
		_check(def != null and def.is_valid(), "autumn boss %s loads and validates" % id)
		if def != null:
			_check(def.tier == 2, "autumn boss %s has tier 2" % id)
			_check(def.footprint_size == Vector2i(3, 3), "autumn boss %s uses 3x3 footprint" % id)
			_check(not def.lore_zh.is_empty() and not def.mechanics_zh.is_empty(), "autumn boss %s includes lore and mechanics" % id)
	for skill_id in [&"harvest_cleave", &"amber_toll", &"wither_herding", &"scale_verdict", &"crimson_gale", &"granary_seal"]:
		_check(EnemySkillCatalogScript.has(skill_id), "skill catalog registers %s" % String(skill_id))


func _test_autumn_elite_and_boss_encounter_pools() -> void:
	var profile: Dictionary = RealmScript.profile(RealmScript.AUTUMN)
	var elites: Array = profile.get("elite_pool", [])
	var bosses: Array = profile.get("boss_pool", [])
	_check(elites.size() == 6, "autumn elite pool has all 6 E-A001..E-A006 encounters", str(elites.size()))
	_check(bosses.size() == 3, "autumn boss pool rotates across all 3 dedicated autumn bosses", str(bosses))
	for eid in elites:
		var enc := StringName(str(eid))
		_check(EncounterCatalogScript.status_of(enc) == "elite", "%s has elite status" % str(eid))
		_check(EncounterCatalogScript.is_elite_or_boss(enc), "%s is recognized as elite/boss" % str(eid))
		for unit_id in EncounterCatalogScript.roster_of(enc):
			_check(unit_id.begins_with("autumn_"), "%s uses pure Autumn roster (%s)" % [str(eid), unit_id])
	for bid in bosses:
		var enc := StringName(str(bid))
		_check(EncounterCatalogScript.status_of(enc) == "boss", "%s has boss status" % str(bid))
		_check(AUTUMN_BOSS_IDS.has(str(bid)), "%s is a dedicated Autumn boss" % str(bid))
	# Zero conflict: Spring and Summer pools remain untouched.
	var spring_elites: Array = RealmScript.profile(RealmScript.SPRING).get("elite_pool", [])
	var summer_bosses: Array = RealmScript.profile(RealmScript.SUMMER).get("boss_pool", [])
	_check(not spring_elites.has("E-A001"), "Autumn elites never leak into Spring elite pool")
	_check(not summer_bosses.has("boss_autumn_reaping_scale"), "Autumn bosses never leak into Summer boss pool")


func _test_harvest_cleave_interruptible_and_rime() -> void:
	var battle := _new_battle(Vector2i(3, 5), [Vector2i(3, 2)], ["autumn_elite_frost_harvester"])
	var harvester = battle.get_actor("autumn_elite_frost_harvester_00")
	harvester.skill_charge = harvester.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	_check(battle.intents.size() == 1 and battle.intents[0].action_id == "harvest_cleave",
		"full-charge frost_harvester telegraphs harvest_cleave", str(battle.intents[0].action_id if not battle.intents.is_empty() else "none"))
	_check(battle.intents[0].interruptible, "harvest_cleave is interruptible")
	_check(battle.intents[0].affected_cells.size() == 3, "harvest_cleave covers a 3-cell band", str(battle.intents[0].affected_cells.size()))
	battle.end_player_turn()
	_check(harvester.skill_charge == 0, "harvest_cleave consumes full charge on resolution")
	var rime_count := 0
	for cell in battle.hazards:
		if str(battle.hazards[cell].get("kind", "")) == HazardFieldScript.KIND_FROST_RIME:
			rime_count += 1
	_check(rime_count == 3, "harvest_cleave leaves 3 frost_rime tiles", str(rime_count))


func _test_amber_toll_five_cell_cross_and_rime() -> void:
	var battle := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["autumn_elite_amber_bell"])
	var bell = battle.get_actor("autumn_elite_amber_bell_00")
	bell.skill_charge = bell.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	_check(battle.intents.size() == 1 and battle.intents[0].action_id == "amber_toll",
		"full-charge amber_bell telegraphs amber_toll", str(battle.intents[0].action_id if not battle.intents.is_empty() else "none"))
	_check(battle.intents[0].affected_cells.size() == 5, "amber_toll covers a 5-cell plus-cross", str(battle.intents[0].affected_cells.size()))
	battle.end_player_turn()
	_check(bell.skill_charge == 0, "amber_toll consumes full charge")
	_check(battle.hazards.has(Vector2i(3, 5)) and str(battle.hazards[Vector2i(3, 5)].get("kind", "")) == HazardFieldScript.KIND_FROST_RIME,
		"amber_toll leaves frost_rime on the target center")


func _test_wither_herding_corridor_and_self_shield() -> void:
	var battle := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["autumn_elite_wither_shepherd"])
	var shepherd = battle.get_actor("autumn_elite_wither_shepherd_00")
	shepherd.skill_charge = shepherd.skill_charge_max
	shepherd.shield = 0
	battle.intents = IntentPlanner.plan(battle)
	_check(battle.intents.size() == 1 and battle.intents[0].action_id == "wither_herding",
		"full-charge wither_shepherd telegraphs wither_herding", str(battle.intents[0].action_id if not battle.intents.is_empty() else "none"))
	_check(battle.intents[0].affected_cells.size() == 3, "wither_herding covers 3 corridor tiles", str(battle.intents[0].affected_cells.size()))
	battle.end_player_turn()
	_check(shepherd.shield == roundi(float(shepherd.max_health) * 0.10),
		"wither_herding grants 10% max HP shield after resolution", str(shepherd.shield))


func _test_reaping_scale_three_phases_and_arm_growth() -> void:
	var battle := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["boss_autumn_reaping_scale"])
	var boss = battle.get_actor("boss_autumn_reaping_scale_00")
	var phase_events: Array[Dictionary] = []
	battle.battle_event.connect(func(ev: Dictionary):
		if str(ev.get("type", "")) == "autumn_boss_phase_changed":
			phase_events.append(ev)
	)
	_check(AutumnResolverScript.boss_phase(boss) == 1, "reaping_scale opens in phase 1")
	boss.skill_charge = boss.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	var p1_cells: int = 0
	for intent in battle.intents:
		if intent.action_id == "scale_verdict":
			p1_cells = intent.affected_cells.size()
			_check(intent.interruptible, "scale_verdict is interruptible")
	_check(p1_cells > 0, "phase 1 scale_verdict plans cells", str(p1_cells))

	# Cross 70% HP threshold through DamagePipeline -> triggers phase 2 + 320 shield + wider cross.
	boss.health = int(float(boss.max_health) * 0.71)
	battle._apply_damage(boss.actor_id, 600, "sevrin", "test_hit", "physical", false)
	_check(AutumnResolverScript.boss_phase(boss) == 2, "reaping_scale enters phase 2 at <=70% HP", str(boss.health))
	_check(phase_events.size() == 1 and int(phase_events[0].get("phase", 0)) == 2, "phase 2 emits autumn_boss_phase_changed")
	_check(boss.shield == 320, "phase 2 grants 320 shield", str(boss.shield))
	battle.intents = IntentPlanner.plan(battle)
	var p2_cells: int = 0
	for intent in battle.intents:
		if intent.action_id == "scale_verdict":
			p2_cells = intent.affected_cells.size()
	_check(p2_cells > p1_cells, "phase 2 scale_verdict expands axis reach", "%d -> %d" % [p1_cells, p2_cells])

	# Cross 35% HP threshold through DamagePipeline -> triggers phase 3 + 480 shield.
	boss.shield = 0
	boss.health = int(float(boss.max_health) * 0.36)
	battle._apply_damage(boss.actor_id, 600, "sevrin", "test_hit", "physical", false)
	_check(AutumnResolverScript.boss_phase(boss) == 3, "reaping_scale enters phase 3 at <=35% HP", str(boss.health))
	_check(phase_events.size() == 2 and int(phase_events[1].get("phase", 0)) == 3, "phase 3 emits autumn_boss_phase_changed")
	_check(boss.shield == 480, "phase 3 grants 480 shield", str(boss.shield))


func _test_crimson_canopy_phase_expansion_to_3x3() -> void:
	var battle := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["boss_autumn_crimson_canopy"])
	var boss = battle.get_actor("boss_autumn_crimson_canopy_00")
	boss.skill_charge = boss.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	var p1_count := 0
	for intent in battle.intents:
		if intent.action_id == "crimson_gale":
			p1_count = intent.affected_cells.size()
	_check(p1_count == 5, "phase 1 crimson_gale covers a 5-cell diamond", str(p1_count))
	boss.health = int(float(boss.max_health) * 0.60)
	battle.intents = IntentPlanner.plan(battle)
	var p2_count := 0
	for intent in battle.intents:
		if intent.action_id == "crimson_gale":
			p2_count = intent.affected_cells.size()
	_check(p2_count == 9, "phase 2 crimson_gale expands to a full 3x3 storm", str(p2_count))


func _test_hollow_granary_seal_and_ward_nodes() -> void:
	var battle := _new_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["boss_autumn_hollow_granary"], 2)
	var boss = battle.get_actor("boss_autumn_hollow_granary_00")
	var ward_count := 0
	for b in battle.alive_beacons():
		if str(b.get("kind", "")) == "ward_node":
			ward_count += 1
	_check(ward_count == 2, "hollow_granary encounter spawns 2 ward nodes", str(ward_count))
	boss.skill_charge = boss.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	var p1_count := 0
	for intent in battle.intents:
		if intent.action_id == "granary_seal":
			p1_count = intent.affected_cells.size()
	_check(p1_count == 5, "phase 1 granary_seal covers 5 diagonal X-cross tiles", str(p1_count))
	boss.health = int(float(boss.max_health) * 0.60)
	battle.intents = IntentPlanner.plan(battle)
	var p2_count := 0
	for intent in battle.intents:
		if intent.action_id == "granary_seal":
			p2_count = intent.affected_cells.size()
	_check(p2_count == 7, "phase 2 granary_seal expands to 7 tiles", str(p2_count))
