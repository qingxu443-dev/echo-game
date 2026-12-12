extends "res://tests/framework/test_case.gd"

## Phase 1 regression suite for Autumn Realm common enemies, skills, frost rime
## hazard, A001-A009 encounters, and zero-conflict guarantees with Spring/Summer.

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const EliteSkillsScript = preload("res://scripts/battle/elite_skills.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const KnockbackServiceScript = preload("res://scripts/battle/knockback_service.gd")

const AUTUMN_COMMON_IDS: Array[String] = [
	"autumn_reaper",
	"autumn_gale_owl",
	"autumn_husk_warden",
	"autumn_frost_moth",
]


func _run() -> void:
	_test_profiles_skills_and_vfx()
	_test_frost_reap_telegraph_interrupt_and_resolution()
	_test_gale_feather_two_cell_corridor_and_dodge()
	_test_husk_aegis_ally_priority_and_self_fallback()
	_test_frost_dust_and_frost_rime_hazard_lifecycle()
	_test_autumn_encounters_and_zero_conflict()


func _test_profiles_skills_and_vfx() -> void:
	_check(EnemyCatalogScript.AUTUMN_COMMON_DEFINITIONS.size() == 4, "autumn registers four independent common enemy profiles")
	var glyphs := {}
	for id in AUTUMN_COMMON_IDS:
		var def: EnemyDefinition = EnemyCatalogScript.get_definition(id)
		_check(def != null and def.is_valid(), "autumn profile %s loads and validates" % id)
		if def != null:
			_check(def.tier == 0, "autumn common enemy %s has tier 0" % id)
			glyphs[def.glyph] = true
			for action_id in def.actions:
				_check(EnemySkillCatalogScript.has(action_id), "%s action %s is registered" % [id, String(action_id)])
	_check(glyphs.size() == 4, "all four autumn common enemies have distinct board glyphs")

	for skill_id in ["frost_reap", "gale_feather", "husk_aegis", "frost_dust"]:
		_check(EliteSkillsScript.handles(StringName(skill_id)), "EliteSkills routes %s" % skill_id)
		_check(not BoardThreatView.action_label_zh(skill_id).is_empty(), "BoardThreatView has Chinese label for %s" % skill_id)
		_check(HudView.action_description(skill_id) != "敌方正在准备行动。", "HudView has tactical description for %s" % skill_id)
		var has_vfx: bool = not VfxBindings.effect_for_action(skill_id).is_empty() or not VfxBindings.effect_for_support(skill_id).is_empty()
		_check(has_vfx, "VfxBindings maps %s to a real sprite effect" % skill_id)


func _test_frost_reap_telegraph_interrupt_and_resolution() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	var ok: bool = battle.start_encounter(Vector2i(3, 4), [Vector2i(3, 2)], [], ["autumn_reaper"], ["sevrin"])
	_check(ok, "autumn_reaper battle starts cleanly")
	var reaper = battle.get_actor("autumn_reaper_00")
	var hero = battle.get_active_character()
	reaper.skill_charge = reaper.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	_check(battle.intents.size() == 1 and battle.intents[0].action_id == "frost_reap", "full-charge autumn_reaper telegraphs frost_reap at range 2")
	_check(battle.intents[0].interruptible, "frost_reap intent is marked interruptible")
	_check(battle.intents[0].affected_cells.size() == 3 and battle.intents[0].affected_cells.has(hero.cell), "frost_reap covers a 3-cell orthogonal band including the hero")

	# Preview-vs-actual damage parity
	var preview_def: BattleActor = BattleThreatPreview.defender_at(battle, hero.cell)
	var expected_dmg: int = BattleThreatPreview.apply(battle, battle.intents[0], preview_def)
	var hp_before: int = hero.health
	battle.end_player_turn()
	_check(hp_before - hero.health == expected_dmg and expected_dmg > 0,
		"frost_reap actual damage matches threat preview", "actual=%d expected=%d" % [hp_before - hero.health, expected_dmg])

	# Interrupt via knockback cancels frost_reap and zeroes charge
	battle.queue_free()
	var b2 = ControllerScript.new()
	root.add_child(b2)
	b2.start_encounter(Vector2i(3, 3), [Vector2i(3, 2)], [Vector2i(3, 1)], ["autumn_reaper"], ["sevrin"])
	var r2 = b2.get_actor("autumn_reaper_00")
	r2.skill_charge = r2.skill_charge_max
	b2.intents = IntentPlanner.plan(b2)
	_check(b2.intents[0].action_id == "frost_reap" and b2.intents[0].interruptible, "reaper telegraphs interruptible frost_reap against wall")
	KnockbackServiceScript.apply(b2, b2.get_active_character(), r2, Vector2i(0, -1), 1, 0)
	_check(b2.intents[0].state == BattleIntent.IntentState.CANCELED and r2.skill_charge == 0,
		"knockback collision interrupts frost_reap and clears charge")
	b2.queue_free()


func _test_gale_feather_two_cell_corridor_and_dodge() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	battle.start_encounter(Vector2i(3, 5), [Vector2i(3, 1)], [], ["autumn_gale_owl"], ["sevrin"])
	var owl = battle.get_actor("autumn_gale_owl_00")
	var hero = battle.get_active_character()
	owl.skill_charge = owl.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	_check(battle.intents.size() == 1 and battle.intents[0].action_id == "gale_feather", "full-charge autumn_gale_owl telegraphs gale_feather")
	var cells: Array[Vector2i] = battle.intents[0].affected_cells
	_check(cells.size() == 2 and cells.has(Vector2i(3, 5)) and cells.has(Vector2i(3, 6)),
		"gale_feather threatens target cell and 1 wind-gust cell behind it", str(cells))

	# Stepping backward along the gust line still gets hit; verify preview parity
	var preview_def: BattleActor = BattleThreatPreview.defender_at(battle, Vector2i(3, 6))
	var expected_dmg: int = BattleThreatPreview.apply(battle, battle.intents[0], preview_def)
	hero.cell = Vector2i(3, 6)
	var hp_before: int = hero.health
	battle.end_player_turn()
	_check(hp_before - hero.health == expected_dmg and expected_dmg > 0,
		"stepping back along wind axis still takes previewed gale_feather damage")

	# Stepping sideways dodges cleanly
	hero.cell = Vector2i(3, 5)
	owl.skill_charge = owl.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	hero.cell = Vector2i(4, 5)
	var hp_side: int = hero.health
	battle.end_player_turn()
	_check(hero.health == hp_side, "stepping sideways off the wind axis dodges gale_feather")
	battle.queue_free()


func _test_husk_aegis_ally_priority_and_self_fallback() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	battle.start_encounter(Vector2i(3, 6), [Vector2i(3, 2), Vector2i(4, 2), Vector2i(2, 2)], [], ["autumn_husk_warden", "autumn_reaper", "autumn_gale_owl"], ["sevrin"])
	var warden = battle.get_actor("autumn_husk_warden_00")
	var reaper = battle.get_actor("autumn_reaper_01")
	var owl = battle.get_actor("autumn_gale_owl_02")
	owl.health = int(owl.max_health * 0.4)
	warden.skill_charge = warden.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	var aegis_intent = null
	for intent in battle.intents:
		if intent.source_actor_id == warden.actor_id:
			aegis_intent = intent
			break
	_check(aegis_intent != null and aegis_intent.action_id == "husk_aegis", "warden telegraphs husk_aegis when full charge")
	_check(aegis_intent != null and aegis_intent.target_actor_id == owl.actor_id and aegis_intent.damage == 360,
		"husk_aegis prioritizes lowest-HP-ratio ordinary ally within 2 cells")
	battle.end_player_turn()
	_check(owl.shield == 360 and warden.skill_charge == 0, "husk_aegis grants 360 shield to chosen ally and consumes charge")

	# Self-shield fallback when no unshielded ally is nearby
	battle.queue_free()
	var solo = ControllerScript.new()
	root.add_child(solo)
	solo.start_encounter(Vector2i(3, 6), [Vector2i(3, 2)], [], ["autumn_husk_warden"], ["sevrin"])
	var w2 = solo.get_actor("autumn_husk_warden_00")
	w2.skill_charge = w2.skill_charge_max
	solo.intents = IntentPlanner.plan(solo)
	var expected_self: int = roundi(float(w2.max_health) * 0.12)
	_check(solo.intents[0].action_id == "husk_aegis" and solo.intents[0].target_mode == BattleIntent.TargetMode.NONE and solo.intents[0].damage == expected_self,
		"solo warden falls back to self-shielding for 12% max health")
	solo.end_player_turn()
	_check(w2.shield == expected_self, "solo husk_aegis applies self shield")
	solo.queue_free()


func _test_frost_dust_and_frost_rime_hazard_lifecycle() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	battle.start_encounter(Vector2i(3, 5), [Vector2i(3, 2)], [], ["autumn_frost_moth"], ["sevrin"])
	var moth = battle.get_actor("autumn_frost_moth_00")
	var hero = battle.get_active_character()
	moth.skill_charge = moth.skill_charge_max
	battle.intents = IntentPlanner.plan(battle)
	_check(battle.intents.size() == 1 and battle.intents[0].action_id == "frost_dust", "full-charge autumn_frost_moth telegraphs frost_dust")
	_check(battle.intents[0].hazard_kind == HazardFieldScript.KIND_FROST_RIME and battle.intents[0].hazard_duration_turns == 1,
		"frost_dust declares a 1-turn frost_rime hazard payload")

	var preview_def: BattleActor = BattleThreatPreview.defender_at(battle, hero.cell)
	var expected_direct: int = BattleThreatPreview.apply(battle, battle.intents[0], preview_def)
	var hp_before: int = hero.health
	battle.end_player_turn()
	_check(battle.hazards.has(hero.cell) and str(battle.hazards[hero.cell].get("kind", "")) == HazardFieldScript.KIND_FROST_RIME,
		"frost_dust spawns frost_rime ground hazards on affected cells")
	_check(HazardFieldScript.label_of(HazardFieldScript.KIND_FROST_RIME) == "霜痕", "frost_rime hazard reports Chinese label 霜痕")
	# Direct hit + start-of-turn stay tick on the spawned frost_rime tile both dealt damage
	_check(hp_before - hero.health > expected_direct, "hero takes frost_dust direct hit plus frost_rime stay damage on next player turn")

	# After one full player turn, frost_rime expires cleanly
	var hp_after_stay: int = hero.health
	battle.end_player_turn()
	_check(not battle.hazards.has(hero.cell), "1-turn frost_rime hazard expires after one full player turn")
	battle.queue_free()


func _test_autumn_encounters_and_zero_conflict() -> void:
	_check(EncounterCatalogScript.AUTUMN_ENCOUNTERS.size() == 9, "autumn defines nine normal encounters A001-A009")
	var seen_bands := {}
	for key in EncounterCatalogScript.AUTUMN_ENCOUNTERS:
		var entry: Dictionary = EncounterCatalogScript.AUTUMN_ENCOUNTERS[key]
		seen_bands[str(entry.get("difficulty", ""))] = true
		var roster: Array = entry.get("roster", [])
		_check(not roster.is_empty(), "%s has a non-empty roster" % key)
		for archetype_id in roster:
			_check(AUTUMN_COMMON_IDS.has(String(archetype_id)), "%s uses only autumn common enemies (got %s)" % [key, String(archetype_id)])
		var first = EncounterCatalogScript.build(StringName(key))
		var second = EncounterCatalogScript.build(StringName(key))
		_check(first != null and second != null and first.enemy_cells == second.enemy_cells, "%s builds deterministically" % key)
		if first != null:
			for i in range(first.enemy_archetypes.size()):
				var aid := String(first.enemy_archetypes[i])
				if aid in ["autumn_gale_owl", "autumn_frost_moth"]:
					_check(first.enemy_cells[i].y == 0, "%s places ranged unit %s on the back rank" % [key, aid])
	_check(seen_bands.has(EncounterCatalogScript.DIFFICULTY_EASY) and seen_bands.has(EncounterCatalogScript.DIFFICULTY_NORMAL) and seen_bands.has(EncounterCatalogScript.DIFFICULTY_HARD),
		"A001-A009 cover all three difficulty bands")

	# Zero-conflict checks: Spring & Summer encounters untouched
	_check(EncounterCatalogScript.ENCOUNTERS.size() == 12, "spring 12 encounters remain untouched")
	_check(EncounterCatalogScript.SUMMER_ENCOUNTERS.size() == 9, "summer 9 encounters remain untouched")
	for s_key in EncounterCatalogScript.SUMMER_ENCOUNTERS:
		for aid in EncounterCatalogScript.SUMMER_ENCOUNTERS[s_key].get("roster", []):
			_check(not AUTUMN_COMMON_IDS.has(String(aid)), "summer %s contains no autumn enemy" % s_key)
