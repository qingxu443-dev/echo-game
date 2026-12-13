extends "res://tests/framework/test_case.gd"

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const CatalogScript = preload("res://scripts/battle/enemy_catalog.gd")


func _run() -> void:
	_test_catalog_contents()
	_test_profile_values()
	_test_controller_uses_profiles()
	_test_unknown_archetype_is_rejected()
	_test_default_archetype()
	_test_actions_come_from_data()


func _test_catalog_contents() -> void:
	var definitions: Array = CatalogScript.all_definitions()
	# 3 prototype + 5 春 + 4 夏 + 4 秋 + 4 冬 + 2 终章 ordinary
	# + 6 春精英 + 3 夏精英 + 3 秋精英 + 3 冬精英 + 1 终章精英
	# + 3 春首领 + 3 夏首领 + 3 秋首领 + 3 冬首领 + 1 终章首领 + 2 蘑菇特殊 = 53.
	_check(definitions.size() == 53, "all definitions include existing profiles plus full winter and finale rosters")
	_check(CatalogScript.definitions().size() == 51, "special event profiles stay out of the general custom-level enemy palette")

	for definition in definitions:
		_check(definition != null, "profile %s loads from its .tres" % String(definition.archetype_id))
		_check(definition.is_valid(), "profile %s passes validation" % String(definition.archetype_id))
		_check(not definition.display_name_zh.strip_edges().is_empty(), "profile %s has a display name" % String(definition.archetype_id))

	var ids: Array[String] = CatalogScript.known_archetype_ids()
	_check(ids.has("vanguard"), "catalog knows the vanguard")
	_check(ids.has("marksman"), "catalog knows the marksman")
	_check(ids.has("area_controller"), "catalog knows the area controller")
	for summer_id in ["summer_mantis", "summer_cicada", "summer_shellback", "summer_sunbee"]:
		_check(ids.has(summer_id), "catalog knows the summer archetype %s" % summer_id)
	for autumn_id in ["autumn_reaper", "autumn_gale_owl", "autumn_husk_warden", "autumn_frost_moth"]:
		_check(ids.has(autumn_id), "catalog knows the autumn archetype %s" % autumn_id)
	for winter_id in ["winter_frost_lancer", "winter_snow_owl", "winter_glacier_guard", "winter_rime_wisp"]:
		_check(ids.has(winter_id), "catalog knows the winter archetype %s" % winter_id)
	for finale_id in ["finale_echo_sentinel", "finale_chronicle_weaver", "finale_elite_season_arbiter", "boss_finale_unending_spring"]:
		_check(ids.has(finale_id), "catalog knows the finale archetype %s" % finale_id)
	for spring_id in ["petal_warrior", "petal_archer", "withered_guard", "wind_ranger", "spring_blight"]:

		_check(ids.has(spring_id), "catalog knows the 春之境 archetype %s" % spring_id)
	for elite_id in ["crimson_sword_guard", "hundred_bloom_sniper", "ancient_bulwark", "gale_blade", "rotten_blossom_witch", "sakura_beast"]:
		_check(ids.has(elite_id), "catalog knows the elite %s" % elite_id)
	for boss_id in ["boss_petalfall", "boss_thousand_boughs", "boss_spring_echo"]:
		_check(ids.has(boss_id), "catalog knows the boss %s" % boss_id)
	_check(ids.has("mushroom_boss"), "catalog knows the special mushroom boss")
	_check(ids.has("mushroom_spore"), "catalog knows the mushroom spore")
	_check(CatalogScript.get_definition("mushroom_boss").footprint_size == Vector2i(3, 3), "mushroom boss declares its 3x3 footprint")
	_check(CatalogScript.DEFAULT_ARCHETYPE == "vanguard", "the default archetype is the vanguard")


func _test_profile_values() -> void:
	var vanguard = CatalogScript.get_definition("vanguard")
	_check(vanguard.health == 3000, "vanguard health matches the baseline")
	_check(vanguard.attack == 1400, "vanguard attack matches the baseline")
	_check(vanguard.defense == 450, "vanguard defense matches the baseline")
	_check(vanguard.magic_resistance == 250, "vanguard magic resistance matches the baseline")

	var marksman = CatalogScript.get_definition("marksman")
	_check(marksman.health == 1800, "marksman health matches the baseline")
	_check(marksman.attack == 1200, "marksman attack matches the baseline")
	_check(marksman.defense == 250, "marksman defense matches the baseline")
	_check(marksman.magic_resistance == 200, "marksman magic resistance matches the baseline")

	var controller = CatalogScript.get_definition("area_controller")
	_check(controller.health == 2200, "area controller health matches the baseline")
	_check(controller.attack == 1150, "area controller attack matches the baseline")
	_check(controller.defense == 300, "area controller defense matches the baseline")
	_check(controller.magic_resistance == 450, "area controller magic resistance matches the baseline")

	# The board token glyph comes from the profile, so three archetypes are
	# distinguishable at a glance instead of every enemy rendering as 锋.
	_check(vanguard.glyph == "锋", "vanguard carries its board glyph")
	_check(marksman.glyph == "射", "marksman carries its board glyph")
	_check(controller.glyph == "术", "area controller carries its board glyph")

	_check(CatalogScript.get_definition("sorcerer") == null, "an unknown id returns null")
	_check(not CatalogScript.has_definition("sorcerer"), "an unknown id is not reported as known")
	_check(not CatalogScript.has_definition(""), "the empty id is not reported as known")


func _test_controller_uses_profiles() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	var archetypes: Array[String] = ["marksman"]
	_check(battle.start_encounter(Vector2i(1, 3), [Vector2i(6, 3)], [], archetypes), "controller accepts a catalog archetype")

	var enemy = battle.get_actor("marksman_00")
	var profile = CatalogScript.get_definition("marksman")
	_check(enemy != null, "the encounter created the marksman actor")
	_check(enemy.health == profile.health, "actor health comes from the profile")
	_check(enemy.attack == profile.attack, "actor attack comes from the profile")
	_check(enemy.defense == profile.defense, "actor defense comes from the profile")
	_check(enemy.magic_resistance == profile.magic_resistance, "actor magic resistance comes from the profile")
	_check(enemy.glyph == profile.glyph and enemy.glyph == "射", "the board token glyph comes from the profile")
	battle.queue_free()


func _test_unknown_archetype_is_rejected() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	battle.start_encounter(Vector2i(1, 3), [Vector2i(5, 3)])
	var survivor = battle.get_actor("vanguard_00")
	var health_before: int = survivor.health

	var bad: Array[String] = ["sorcerer"]
	_check(not battle.start_encounter(Vector2i(1, 3), [Vector2i(2, 3)], [], bad), "controller rejects an unknown archetype")
	_check(battle.get_actor("vanguard_00") != null, "rejected setup leaves the previous encounter in place")
	_check(battle.get_actor("vanguard_00").health == health_before, "rejected setup does not damage the previous actors")
	battle.queue_free()


func _test_default_archetype() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	_check(battle.start_encounter(Vector2i(1, 3), [Vector2i(5, 3)]), "controller accepts a setup without archetypes")
	var enemy = battle.get_actor("vanguard_00")
	_check(enemy != null, "omitting archetypes falls back to the vanguard")
	_check(enemy.health == CatalogScript.get_definition("vanguard").health, "the fallback uses the vanguard profile")
	battle.queue_free()


## An enemy's behaviour is its action list, not a branch keyed on its name. These
## assertions are what makes that true: if the planner ever special-cases an
## archetype again, the lists below stop describing what happens.
func _test_actions_come_from_data() -> void:
	var vanguard = CatalogScript.get_definition("vanguard")
	var marksman = CatalogScript.get_definition("marksman")
	var area = CatalogScript.get_definition("area_controller")

	_check(vanguard.actions == [&"charged_strike", &"basic_melee", &"pursuit"], "the vanguard's action list and its order come from data")
	_check(marksman.actions == [&"aimed_shot", &"light_shot", &"pursuit"], "the marksman's action list and its order come from data")
	_check(area.actions == [&"ground_pulse", &"echo_bolt", &"pursuit"], "the area controller's action list and its order come from data")

	# The planner reads that list: a full-charge adjacent vanguard uses charged_strike,
	# and a marksman at melee range repositions via pursuit.
	var melee = ControllerScript.new()
	root.add_child(melee)
	_check(melee.start_encounter(Vector2i(1, 1), [Vector2i(2, 1)], [], ["vanguard"]), "adjacent vanguard encounter starts")
	_check(melee.intents[0].action_id == "charged_strike", "an adjacent vanguard with full charge telegraphs charged_strike")
	melee.queue_free()

	var ranged = ControllerScript.new()
	root.add_child(ranged)
	_check(ranged.start_encounter(Vector2i(1, 1), [Vector2i(2, 1)], [], ["marksman"]), "adjacent marksman encounter starts")
	_check(ranged.intents[0].action_id == "pursuit", "a marksman at melee range repositions via pursuit")

	# Each action keeps its own reach: the marksman's shot needs two to six cells on an 8-way line.
	var aligned = ControllerScript.new()
	root.add_child(aligned)
	_check(aligned.start_encounter(Vector2i(1, 3), [Vector2i(5, 3)], [], ["marksman"]), "aligned marksman encounter starts")
	_check(aligned.intents[0].action_id == "aimed_shot", "an aligned marksman inside its range shoots")
	aligned.queue_free()
	ranged.queue_free()
