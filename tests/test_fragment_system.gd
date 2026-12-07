extends "res://tests/framework/test_case.gd"

const Catalog = preload("res://scripts/fragments/fragment_catalog.gd")
const Store = preload("res://scripts/fragments/fragment_store.gd")
const Advisor = preload("res://scripts/fragments/fragment_build_advisor.gd")
const BattleControllerScript = preload("res://scripts/battle/battle_controller.gd")
const DamagePipelineScript = preload("res://scripts/battle/damage_pipeline.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const BattleActorScript = preload("res://scripts/actors/battle_actor.gd")
const RosterOverlayScript = preload("res://scripts/ui/roster_manager_overlay.gd")
const FragmentCenterPanelScript = preload("res://scripts/ui/fragment_center_panel.gd")
const FragmentModuleBadgeScript = preload("res://scripts/ui/fragment_module_badge.gd")
const FragmentFilterBarScript = preload("res://scripts/ui/fragment_filter_bar.gd")


func _run() -> void:
	_test_module_badge_mapping()
	_test_fixed_module_generation()
	_test_stale_module_values_still_load_and_save()
	_test_medium_pool_contains_all_pairs()
	_test_fixed_large_distribution()
	_test_inventory_slots_capacity_and_transfer()
	_test_warehouse_delete_protection_and_persistence()
	_test_fragment_filter_combinations()
	_test_advisor_uses_character_capabilities()
	_test_equipped_modules_apply_to_battle()
	_test_roster_overlay_fragment_center()


func _test_module_badge_mapping() -> void:
	var seen_stats := {}
	for stat in Catalog.STAT_KEYS:
		var module := {"main_stat": stat, "size": Catalog.SIZE_LARGE, "capacity": 3, "attributes": {stat: 1.0}}
		var icon := FragmentModuleBadgeScript.icon_text(module)
		seen_stats[icon] = true
	_check(seen_stats.size() == Catalog.STAT_KEYS.size(), "each primary stat has a distinct module icon")
	var attack_icons := {}
	for size in [Catalog.SIZE_SMALL, Catalog.SIZE_MEDIUM, Catalog.SIZE_LARGE]:
		var sized_module := {"main_stat": "attack", "size": size, "capacity": Catalog.capacity_of(size), "attributes": {"attack": 1.0}}
		attack_icons[FragmentModuleBadgeScript.icon_text(sized_module)] = true
	_check(attack_icons.size() == 3, "small, medium and large modules have distinct size marks")
	var details := FragmentModuleBadgeScript.detail_text({
		"size": Catalog.SIZE_SMALL,
		"capacity": 1,
		"attributes": {"attack": 4.0},
	})
	_check(details.contains("攻击力") and details.contains("+4.0%"), "module detail text exposes the actual stat and value")


func _test_warehouse_delete_protection_and_persistence() -> void:
	var path := "user://fragment_delete_test_%d.json" % OS.get_process_id()
	var absolute_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(absolute_path)
	var store = Store.load_store(path)
	var module := Catalog.create_small(_rng(4104), "delete_test_module")
	var modules: Array[Dictionary] = [module]
	_check(store.add_modules(modules), "warehouse deletion test seeds one valid module")
	_check(store.install("sevrin", 0, "delete_test_module").ok, "deletion test equips the module first")
	_check(not store.remove_module("delete_test_module").ok, "store rejects deletion while a module is equipped")
	_check(store.uninstall("sevrin", 0).ok, "deletion test can uninstall the module")
	var removed := store.remove_module("delete_test_module")
	_check(bool(removed.get("ok", false)), "store allows deletion after the module is uninstalled")
	_check(store.module_by_id("delete_test_module").is_empty(), "deleted module disappears from the in-memory inventory")
	_check(not store.remove_module("delete_test_module").ok, "store rejects deleting the same instance twice")
	_check(store.save(), "warehouse deletion persists to disk")
	var loaded = Store.load_store(path)
	_check(loaded != null and loaded.modules.is_empty(), "deleted module stays absent after reloading the inventory")
	DirAccess.remove_absolute(absolute_path)


func _test_fragment_filter_combinations() -> void:
	var filter_bar = FragmentFilterBarScript.new()
	root.add_child(filter_bar)
	await process_frame
	var small := {
		"size": Catalog.SIZE_SMALL,
		"main_stat": "attack",
		"sub_stat": "",
		"attributes": {"attack": 4.0},
	}
	var medium := {
		"size": Catalog.SIZE_MEDIUM,
		"main_stat": "",
		"sub_stat": "",
		"attributes": {"attack": 3.0, "health": 4.0},
	}
	var large := {
		"size": Catalog.SIZE_LARGE,
		"main_stat": "attack",
		"sub_stat": "health",
		"attributes": {"attack": 7.0, "health": 1.0},
	}
	_select_fragment_filter(filter_bar, "size", "small")
	_select_fragment_filter(filter_bar, "attribute_a", "attack")
	_check(filter_bar.matches(small), "filter matches a small single-stat attack module")
	_check(not filter_bar.matches(medium), "size filter excludes a medium module from small results")
	_select_fragment_filter(filter_bar, "size", "medium")
	_select_fragment_filter(filter_bar, "attribute_a", "attack")
	_select_fragment_filter(filter_bar, "attribute_b", "health")
	_check(filter_bar.matches(medium), "filter matches a medium attack-health pair")
	var medium_pair_count := 0
	for first_index in range(Catalog.STAT_KEYS.size()):
		for second_index in range(first_index + 1, Catalog.STAT_KEYS.size()):
			var first_stat := Catalog.STAT_KEYS[first_index]
			var second_stat := Catalog.STAT_KEYS[second_index]
			var pair_module := {"size": Catalog.SIZE_MEDIUM, "main_stat": "", "sub_stat": "", "attributes": {first_stat: 1.0, second_stat: 1.0}}
			_select_fragment_filter(filter_bar, "attribute_a", first_stat)
			_select_fragment_filter(filter_bar, "attribute_b", second_stat)
			if filter_bar.matches(pair_module):
				medium_pair_count += 1
	_check(medium_pair_count == 21, "filter supports every one of the 21 medium two-stat combinations")
	_select_fragment_filter(filter_bar, "attribute_a", "health")
	_select_fragment_filter(filter_bar, "attribute_b", "attack")
	_check(filter_bar.matches(medium), "filter matches the same medium pair in reversed order")
	_select_fragment_filter(filter_bar, "attribute_b", "health")
	_check(not filter_bar.matches(medium), "filter rejects a repeated attribute instead of treating it as a pair")
	_select_fragment_filter(filter_bar, "size", "small")
	_select_fragment_filter(filter_bar, "attribute_a", "")
	_select_fragment_filter(filter_bar, "attribute_b", "")
	_select_fragment_filter(filter_bar, "main_stat", "attack")
	_check(not filter_bar.matches(small), "large main-stat filter does not include small modules")
	_select_fragment_filter(filter_bar, "main_stat", "")
	_select_fragment_filter(filter_bar, "sub_stat", "health")
	_check(not filter_bar.matches(small), "large sub-stat filter does not include small modules")
	_select_fragment_filter(filter_bar, "sub_stat", "")
	_select_fragment_filter(filter_bar, "size", "large")
	_select_fragment_filter(filter_bar, "attribute_a", "")
	_select_fragment_filter(filter_bar, "attribute_b", "")
	var large_pair_count := 0
	for main_stat in Catalog.STAT_KEYS:
		for sub_stat in Catalog.STAT_KEYS:
			if main_stat == sub_stat:
				continue
			var large_module := {"size": Catalog.SIZE_LARGE, "main_stat": main_stat, "sub_stat": sub_stat, "attributes": {main_stat: 7.0, sub_stat: 1.0}}
			_select_fragment_filter(filter_bar, "main_stat", main_stat)
			_select_fragment_filter(filter_bar, "sub_stat", sub_stat)
			if filter_bar.matches(large_module):
				large_pair_count += 1
	_check(large_pair_count == 42, "filter supports every one of the 42 ordered large main/sub-stat combinations")
	_select_fragment_filter(filter_bar, "main_stat", "attack")
	_select_fragment_filter(filter_bar, "sub_stat", "health")
	_check(filter_bar.matches(large), "filter matches a large module by its main and sub stats")
	_select_fragment_filter(filter_bar, "main_stat", "health")
	_check(not filter_bar.matches(large), "filter excludes a large module with a different main stat")
	filter_bar.queue_free()
	await process_frame


func _select_fragment_filter(filter_bar, key: String, value: String) -> void:
	var option := filter_bar.controls[key] as OptionButton
	for index in range(option.item_count):
		if str(option.get_item_metadata(index)) == value:
			option.select(index)
			return
	_check(false, "filter option exists for %s=%s" % [key, value])


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _test_fixed_module_generation() -> void:
	var rng := _rng(1001)
	var small := Catalog.create_small(rng)
	_check(Catalog.validate_module(small), "a small module is valid")
	_check(small.attributes.size() == 1, "a small module has exactly one fixed attribute")
	var small_stat := str(small.attributes.keys()[0])
	_check(Catalog.STAT_KEYS.has(small_stat), "a small module chooses from the seven-stat pool")
	_check(is_equal_approx(float(small.attributes[small_stat]), float(Catalog.VALUES[Catalog.SIZE_SMALL][small_stat])), "small-module values match the first test library")

	var medium := Catalog.create_medium(rng)
	_check(Catalog.validate_module(medium), "a medium module is valid")
	_check(medium.attributes.size() == 2, "a medium module has exactly two attributes")
	var medium_keys: Array = medium.attributes.keys()
	_check(medium_keys[0] != medium_keys[1], "a medium module never repeats its attribute")
	var medium_values_match := true
	for stat in medium_keys:
		medium_values_match = medium_values_match and is_equal_approx(float(medium.attributes[stat]), float(Catalog.VALUES[Catalog.SIZE_MEDIUM][str(stat)]))
	_check(medium_values_match, "both medium attributes use their fixed values")

	var large := Catalog.create_large("attack", rng)
	_check(Catalog.validate_module(large), "a large module is valid")
	_check(large.main_stat == "attack", "a large module keeps the player-selected main stat")
	_check(large.sub_stat != large.main_stat, "a large module's random sub stat differs from its main stat")
	_check(is_equal_approx(float(large.attributes.attack), 7.0), "a large main stat uses the main-stat value")
	_check(is_equal_approx(float(large.attributes[large.sub_stat]), float(Catalog.VALUES[Catalog.SIZE_LARGE_SUB][large.sub_stat])), "a large sub stat uses the sub-stat value")
	_check(Catalog.create_large("unknown", rng).is_empty(), "invalid large main stats are rejected")
	_check(not Catalog.validate_module({"instance_id": "broken", "size": "small", "capacity": 1, "attributes": {"attack": 999.0}, "main_stat": "attack"}), "forged values are rejected by module validation")


func _test_medium_pool_contains_all_pairs() -> void:
	var seen := {}
	for seed_value in range(400):
		var medium := Catalog.create_medium(_rng(seed_value))
		var keys := PackedStringArray()
		for key in medium.attributes.keys():
			keys.append(str(key))
		keys.sort()
		seen["|".join(keys)] = true
	_check(seen.size() == 21, "the medium generator can produce all 21 unique two-stat pairs")


func _test_fixed_large_distribution() -> void:
	var modules := Catalog.create_fixed_large_bundle(_rng(3003))
	_check(modules.size() == 10, "the specified large-module reward creates ten modules")
	var expected := {"attack": 2, "health": 2, "defense": 1, "crit_rate": 1, "crit_damage": 1, "magic_resistance": 1, "healing_efficiency": 2}
	var actual := {}
	var valid := true
	for module in modules:
		valid = valid and Catalog.validate_module(module)
		var stat := str(module.main_stat)
		actual[stat] = int(actual.get(stat, 0)) + 1
		valid = valid and module.sub_stat != module.main_stat
	_check(valid, "all fixed large modules have valid and distinct main/sub stats")
	_check(actual == expected, "the fixed main-stat distribution is 2/2/1/1/1/1/2")


func _test_inventory_slots_capacity_and_transfer() -> void:
	var path := "user://fragment_inventory_test_%d.json" % OS.get_process_id()
	var store = Store.load_store(path)
	var rng := _rng(4004)
	var modules: Array[Dictionary] = []
	for index in range(6):
		modules.append(Catalog.create_large("health", rng))
	_check(store.add_modules(modules), "the inventory accepts independent duplicate-type instances")
	_check(store.install("sevrin", 0, str(modules[0].instance_id)).ok, "a module can be installed in a character slot")
	_check(not store.remove_module(str(modules[0].instance_id)).ok, "an equipped module cannot be deleted from the warehouse")
	_check(not store.module_by_id(str(modules[0].instance_id)).is_empty(), "a rejected equipped-module deletion preserves the inventory instance")
	_check(not store.install("sakura", 0, str(modules[0].instance_id)).ok, "one instance cannot be equipped by two characters")
	_check(not store.install("sevrin", 1, str(modules[0].instance_id)).ok, "one instance cannot occupy two slots on the same character")
	_check(store.install("sevrin", 1, str(modules[1].instance_id)).ok, "different instances of the same module type may be equipped together")
	_check(store.install("sevrin", 2, str(modules[2].instance_id)).ok, "a third large module fits within the capacity budget")
	_check(store.install("sevrin", 3, str(modules[3].instance_id)).ok, "a fourth large module fills capacity exactly")
	_check(store.equipped_capacity("sevrin") == 12, "four large modules consume all 12 capacity")
	_check(not store.install("sevrin", 4, str(modules[4].instance_id)).ok, "capacity 12 blocks another module even with open slots")
	_check(store.available_modules("sakura").size() == 2, "modules equipped by another character are unavailable")
	_check(store.uninstall("sevrin", 0).ok, "uninstalling a module is allowed")
	_check(store.install("sakura", 0, str(modules[0].instance_id)).ok, "an uninstalled module can be transferred")
	_check(store.validate_equipment(), "slot and ownership constraints remain valid")
	_check(store.save(), "the module inventory persists")
	var loaded = Store.load_store(path)
	_check(loaded != null and loaded.modules.size() == 6, "the saved inventory round-trips")
	_check(loaded.equipped_ids("sakura").has(str(modules[0].instance_id)), "the transferred module owner persists")
	DirAccess.remove_absolute(path)


func _test_advisor_uses_character_capabilities() -> void:
	var path := "user://fragment_advisor_test_%d.json" % OS.get_process_id()
	var store = Store.load_store(path)
	var rng := _rng(5005)
	var modules: Array[Dictionary] = [
		Catalog.create_small(rng, "adv_small_1"),
		Catalog.create_small(rng, "adv_small_2"),
		Catalog.create_large("attack", rng, "adv_large_1"),
		Catalog.create_large("health", rng, "adv_large_2"),
	]
	_check(store.add_modules(modules), "advisor test inventory is seeded")
	var attack := Advisor.recommend(store, "sevrin", Advisor.DIRECTION_ATTACK)
	_check(attack.ok and attack.instance_ids.size() <= 6 and attack.capacity <= 12, "attack advice returns one feasible loadout")
	var recomputed := 0.0
	for row in attack.stat_breakdown:
		recomputed += row.weighted_score
	_check(is_equal_approx(recomputed, attack.score) and not attack.stat_breakdown.is_empty(), "recommendation explanation reconciles to the actual optimizer score")
	_check(attack.stat_breakdown[0].current == 0.0 and attack.stat_breakdown[0].recommended > 0.0,
		"explained stats compare equipped bonuses with the proposed bonuses")
	var defense := Advisor.recommend(store, "sakura", Advisor.DIRECTION_DEFENSE)
	_check(defense.ok and defense.capacity <= 12, "defense advice evaluates the selected character")
	_check(not Advisor.directions_for_character("sevrin").has(Advisor.DIRECTION_SUPPORT), "a character without healing cannot select treatment support")
	_check(not Advisor.directions_for_character("sakura").has(Advisor.DIRECTION_SUPPORT), "the second current character also has no healing kit")
	var empty_store = Store.load_store(path + ".empty")
	var empty := Advisor.recommend(empty_store, "sevrin", Advisor.DIRECTION_ATTACK)
	_check(empty.ok and empty.instance_ids.is_empty() and empty.already_optimal, "an empty inventory does not fill slots with zero-value modules")
	DirAccess.remove_absolute(path)


func _test_equipped_modules_apply_to_battle() -> void:
	var path := "user://fragment_battle_test_%d.json" % OS.get_process_id()
	var store = Store.load_store(path)
	var rng := _rng(6006)
	var attack_module := {
		"instance_id": "battle_attack_4",
		"size": Catalog.SIZE_SMALL,
		"capacity": 1,
		"main_stat": "attack",
		"sub_stat": "",
		"attributes": {"attack": 4.0},
		"created_seed": 6006,
	}
	var crit_module := {
		"instance_id": "battle_crit_1",
		"size": Catalog.SIZE_LARGE,
		"capacity": 3,
		"main_stat": "crit_rate",
		"sub_stat": "health",
		"attributes": {"crit_rate": 2.5, "health": 1.0},
		"created_seed": 6007,
	}
	var defense_crit_damage_module := {
		"instance_id": "battle_defense_crit_damage",
		"size": Catalog.SIZE_MEDIUM,
		"capacity": 2,
		"main_stat": "",
		"sub_stat": "",
		"attributes": {"defense": 2.0, "crit_damage": 4.0},
		"created_seed": 6008,
	}
	var resistance_healing_module := {
		"instance_id": "battle_resistance_healing",
		"size": Catalog.SIZE_MEDIUM,
		"capacity": 2,
		"main_stat": "",
		"sub_stat": "",
		"attributes": {"magic_resistance": 2.0, "healing_efficiency": 3.0},
		"created_seed": 6009,
	}
	var battle_modules: Array[Dictionary] = [attack_module, crit_module, defense_crit_damage_module, resistance_healing_module]
	_check(store.add_modules(battle_modules), "battle test modules are added")
	_check(store.install("sevrin", 0, str(attack_module.instance_id)).ok, "attack module is equipped")
	_check(store.install("sevrin", 1, str(crit_module.instance_id)).ok, "critical module is equipped")
	_check(store.install("sevrin", 2, str(defense_crit_damage_module.instance_id)).ok, "defense and critical-damage module is equipped")
	_check(store.install("sevrin", 3, str(resistance_healing_module.instance_id)).ok, "magic-resistance and healing module is equipped")
	_check(store.save(), "battle test loadout is saved")
	Store.default_path_override = path
	var battle = BattleControllerScript.new()
	battle.run_state = RunState.new()
	battle.run_state.reset()
	root.add_child(battle)
	var no_obstacles: Array[Vector2i] = []
	var no_enemy_archetypes: Array[String] = []
	var no_deployment_cells: Array[Vector2i] = []
	var no_ally_cells: Array[Vector2i] = []
	var no_chest_items: Array[StringName] = []
	battle.start_encounter(Vector2i(1, 1), [Vector2i(2, 1)], no_obstacles, no_enemy_archetypes, ["sevrin"], no_ally_cells, no_chest_items, 0, no_deployment_cells)
	var actor = battle.get_actor("sevrin")
	_check(actor.attack == roundi(650.0 * (1.0 + float(attack_module.attributes.attack) / 100.0)), "equipped attack percentage modifies the spawned character")
	_check(is_equal_approx(actor.crit_rate, float(crit_module.attributes.crit_rate)), "equipped critical-rate modules reach combat runtime")
	_check(is_equal_approx(actor.crit_damage, 154.0), "equipped critical-damage modules raise the real combat critical multiplier")
	_check(actor.defense == roundi(float(CharacterCatalogScript.get_definition("sevrin").defense) * 1.02), "equipped defense modules modify the spawned combatant's defense")
	_check(actor.magic_resistance == roundi(float(CharacterCatalogScript.get_definition("sevrin").magic_resistance) * 1.02), "equipped resistance modules modify the spawned combatant's magic resistance")
	_check(is_equal_approx(actor.healing_efficiency, 3.0), "equipped healing modules reach the combatant healing modifier")
	actor.health = 1000
	battle.run_state.add_to_backpack({"id": &"fragment_probe_armor", "kind": "armor", "name": "复验护甲", "attack": 100, "max_health": 400})
	battle.run_state.equip_from_backpack(0, actor)
	_check(actor.attack == 780, "equipping armor retains the captured 4% fragment attack bonus")
	_check(actor.max_health == 3636 and actor.health == 1404, "equipment HP changes retain the captured 1% fragment multiplier")
	battle.run_state.unequip_slot("armor", actor)
	_check(actor.attack == 676, "unequipping returns to fragment-scaled attack instead of removing the module")
	_check(actor.max_health == 3232 and actor.health == 1000, "unequipping scaled HP is symmetric")
	var physical_before: int = actor.health
	var physical_expected: int = CombatMathScript.calculate_damage(100, actor.defense, battle.attenuation_k)
	DamagePipelineScript.apply(battle, "sevrin", 100, "vanguard_00", "fragment_physical_defense_test", "physical")
	_check(physical_before - actor.health == physical_expected, "fragment defense reduces physical damage through the real battle pipeline")
	var magic_before: int = actor.health
	var magic_expected: int = CombatMathScript.calculate_damage(100, actor.magic_resistance, battle.attenuation_k)
	DamagePipelineScript.apply(battle, "sevrin", 100, "vanguard_00", "fragment_magic_resistance_test", "magical")
	_check(magic_before - actor.health == magic_expected, "fragment magic resistance reduces magical damage through the real battle pipeline")
	actor.health = 1000
	var fields: Dictionary = SessionCodec.decode(JSON.parse_string(JSON.stringify(SessionCodec.encode(SessionCodec.fields(actor)))))
	var restored := BattleActor.new("sevrin", "player", Vector2i.ZERO, 3200)
	SessionCodec.apply_fields(restored, fields)
	_check(restored.fragment_bonuses == actor.fragment_bonuses, "fragment composition survives the actual JSON codec")
	var restored_state := RunState.new()
	restored_state.reset()
	restored_state.add_to_backpack({"id": &"resume_armor", "kind": "armor", "name": "续行护甲", "attack": 100})
	restored_state.equip_from_backpack(0, restored)
	_check(restored.attack == 780, "post-resume equipment uses the saved fragment composition")
	var enemy = battle.get_actor("vanguard_00")
	var normal_hit_sequence := -1
	for candidate in range(battle.event_sequence, battle.event_sequence + 10000):
		var roll_key := "%s|%s|%d|%d|%s" % ["sevrin", "vanguard_00", battle.turn_number, candidate, "fragment_attack_test"]
		var roll := float(posmod(hash(roll_key), 10000)) / 100.0
		if roll >= actor.crit_rate:
			normal_hit_sequence = candidate
			break
	_check(normal_hit_sequence >= 0, "test finds a deterministic non-critical sequence for the attack-stat check")
	if normal_hit_sequence >= 0:
		battle.event_sequence = normal_hit_sequence
		var attack_before: int = enemy.health
		var fragment_raw_damage: int = CombatMathScript.calculate_raw_damage(actor.attack, 1.0)
		DamagePipelineScript.apply(battle, "vanguard_00", fragment_raw_damage, "sevrin", "fragment_attack_test", "physical")
		var fragment_expected_damage: int = CombatMathScript.calculate_damage(fragment_raw_damage, enemy.defense, battle.attenuation_k)
		_check(attack_before - enemy.health == fragment_expected_damage, "fragment-scaled attack is used by the real damage pipeline")
	var crit_sequence := -1
	for candidate in range(battle.event_sequence, battle.event_sequence + 10000):
		var roll_key := "%s|%s|%d|%d|%s" % ["sevrin", "vanguard_00", battle.turn_number, candidate, "fragment_crit_test"]
		var roll := float(posmod(hash(roll_key), 10000)) / 100.0
		if roll < actor.crit_rate:
			crit_sequence = candidate
			break
	_check(crit_sequence >= 0, "test finds a deterministic combat sequence inside the equipped fragment critical-rate chance")
	if crit_sequence >= 0:
		battle.event_sequence = crit_sequence
		var before: int = enemy.health
		DamagePipelineScript.apply(battle, "vanguard_00", 100, "sevrin", "fragment_crit_test", "physical")
		var expected := CombatMathScript.calculate_damage(roundi(100.0 * actor.crit_damage / 100.0), enemy.defense, battle.attenuation_k)
		_check(before - enemy.health == expected, "equipped critical rate triggers a real critical hit using equipped critical damage")
	actor.health = 900
	var healing_result := HealingPipelineScript.apply(battle, "sevrin", 100, "sevrin", "fragment_healing_test")
	_check(int(healing_result.get("healing", 0)) == 103 and actor.health == 1003, "equipped healing efficiency increases an actual healing-pipeline result")
	var healing_target := BattleActorScript.new("healing_target_probe", "player", Vector2i.ZERO, 1000)
	healing_target.health = 500
	battle.actors["healing_target_probe"] = healing_target
	var ally_healing_result := HealingPipelineScript.apply(battle, "healing_target_probe", 100, "sevrin", "fragment_ally_healing_test")
	_check(int(ally_healing_result.get("healing", 0)) == 103 and healing_target.health == 603, "healing efficiency is taken from the equipped healer when restoring an ally")
	actor.health = 1000
	var healing_item_index: int = battle.run_state.backpack.size()
	var backpack_count_before_heal: int = healing_item_index + 1
	battle.run_state.add_to_backpack({"kind": "consumable", "name": "fragment healing test potion", "heal": 100})
	_check(not battle.run_state.use_backpack_item(healing_item_index, battle, actor).is_empty(), "healing consumable can be used through the battle inventory")
	_check(actor.health == 1103 and battle.run_state.backpack.size() == backpack_count_before_heal - 1, "healing efficiency also affects actual consumable recovery", "health=%d efficiency=%.1f backpack=%d" % [actor.health, actor.healing_efficiency, battle.run_state.backpack.size()])
	actor.health = actor.max_health - 5
	var capped_heal := HealingPipelineScript.apply(battle, "sevrin", 100, "sevrin", "fragment_healing_cap_test")
	_check(int(capped_heal.get("healing", 0)) == 5 and actor.health == actor.max_health, "healing pipeline never restores health beyond maximum")
	var full_health := HealingPipelineScript.apply(battle, "sevrin", 100, "sevrin", "fragment_healing_full_test")
	_check(int(full_health.get("healing", 0)) == 0 and actor.health == actor.max_health, "healing a full-health actor has no effect")
	var no_amount := HealingPipelineScript.apply(battle, "sevrin", 0, "sevrin", "fragment_healing_zero_test")
	_check(not bool(no_amount.get("healed", false)) and str(no_amount.get("reason", "")) == "non_positive_amount", "healing pipeline rejects zero-value healing")
	var environmental_heal := HealingPipelineScript.apply(battle, "healing_target_probe", 50, "", "fragment_environmental_heal_test")
	_check(int(environmental_heal.get("healing", 0)) == 50 and healing_target.health == 653, "environmental healing without a source actor uses its base amount")
	var downed_result: Dictionary = healing_target.apply_damage_with_result(1000, "true")
	_check(bool(downed_result.get("hit", false)) and healing_target.is_downed(), "test ally enters the downed state")
	var blocked_recovery := HealingPipelineScript.apply(battle, "healing_target_probe", 100, "sevrin", "fragment_down_target_test")
	_check(not bool(blocked_recovery.get("healed", false)) and healing_target.is_downed(), "ordinary healing cannot revive a downed ally")
	_check(healing_target.revive(100) and healing_target.health == 100, "revival remains an explicit separate operation")
	_check(battle.statuses.apply_status(&"fragment_integrity_probe", "vanguard_00", "sevrin"), "temporary status can coexist with fragment-derived stats")
	var cleared_status_count: int = battle.statuses.clear_all()
	_check(cleared_status_count == 1, "battle status cleanup removes only the temporary status")
	_check(actor.attack == 676 and actor.defense == roundi(float(CharacterCatalogScript.get_definition("sevrin").defense) * 1.02) and actor.fragment_bonuses.attack == 4.0, "clearing battle statuses preserves fragment-derived attack, defense, and source bonuses", "attack=%d defense=%d bonuses=%s" % [actor.attack, actor.defense, str(actor.fragment_bonuses)])
	_check(is_equal_approx(actor.crit_rate, 2.5) and is_equal_approx(actor.crit_damage, 154.0) and is_equal_approx(actor.healing_efficiency, 3.0), "clearing battle statuses preserves fragment-derived critical and healing stats")
	_check(battle.start_encounter(Vector2i(1, 1), [Vector2i(2, 1)], no_obstacles, no_enemy_archetypes, ["sevrin"], no_ally_cells, no_chest_items, 0, no_deployment_cells), "a second encounter can start with the same saved fragment loadout")
	var second_encounter_actor = battle.get_actor("sevrin")
	_check(second_encounter_actor.attack == 676 and second_encounter_actor.crit_damage == 154.0, "starting a second encounter reapplies fragments once instead of accumulating old combat bonuses", "attack=%d crit_damage=%.1f" % [second_encounter_actor.attack, second_encounter_actor.crit_damage])
	_check(second_encounter_actor.defense == roundi(float(CharacterCatalogScript.get_definition("sevrin").defense) * 1.02) and second_encounter_actor.magic_resistance == roundi(float(CharacterCatalogScript.get_definition("sevrin").magic_resistance) * 1.02), "second encounter reconstructs defensive fragment bonuses from the base character sheet")
	var sakura_attack_module := {
		"instance_id": "battle_sakura_attack_3_health_4",
		"size": Catalog.SIZE_MEDIUM,
		"capacity": 2,
		"main_stat": "",
		"sub_stat": "",
		"attributes": {"attack": 3.0, "health": 4.0},
		"created_seed": 6010,
	}
	_check(Catalog.validate_module(sakura_attack_module), "the second character fixture uses a catalog-valid medium module")
	var sakura_module_added: bool = store.add_modules([sakura_attack_module])
	_check(sakura_module_added, "the second character fragment module is valid and added", "module=%s" % str(sakura_attack_module))
	var sakura_install_result: Dictionary = store.install("sakura", 0, "battle_sakura_attack_3_health_4") if sakura_module_added else {"ok": false, "message": "module add failed"}
	_check(bool(sakura_install_result.get("ok", false)), "the second character can equip its own fragment module", str(sakura_install_result))
	_check(store.save(), "the second character fragment loadout is saved")
	_check(battle.start_encounter(Vector2i(1, 1), [Vector2i(2, 1)], no_obstacles, no_enemy_archetypes, ["sevrin", "sakura"], [Vector2i(1, 2)], no_chest_items, 0, no_deployment_cells), "a multi-character encounter can spawn two independently configured fragment loadouts")
	var squad_sevrin = battle.get_actor("sevrin")
	var squad_sakura = battle.get_actor("sakura")
	_check(squad_sevrin.attack == roundi(650.0 * 1.04) and squad_sakura.attack == roundi(600.0 * 1.03), "each deployed character receives only their own saved fragment bonuses")
	_check(squad_sevrin.fragment_bonuses.attack == 4.0 and squad_sakura.fragment_bonuses.attack == 3.0, "multi-character encounter snapshots preserve distinct per-character fragment sources")
	battle.queue_free()
	Store.default_path_override = ""
	DirAccess.remove_absolute(path)


func _test_roster_overlay_fragment_center() -> void:
	var overlay = RosterOverlayScript.new()
	root.add_child(overlay)
	overlay.size = Vector2(1280, 720)
	await process_frame
	overlay.open_characters()
	_check(overlay.current_mode == "characters", "the merged roster overlay remains the character detail entry")
	overlay.open_fragments("dest_lee")
	await process_frame
	_check(overlay.current_mode == "fragments" and overlay.selected_character_id == "dest_lee", "the fragment center opens with the selected character")
	var fragment_panel = _find_script_node(overlay, FragmentCenterPanelScript)
	_check(fragment_panel != null, "the roster overlay embeds the independent fragment center panel")
	if fragment_panel != null:
		_check(fragment_panel.store != null, "the fragment center reads the persistent inventory")
	overlay.queue_free()
	await process_frame


func _find_script_node(node: Node, script: Script):
	if node.get_script() == script:
		return node
	for child in node.get_children():
		var found = _find_script_node(child, script)
		if found != null:
			return found
	return null


## 词条数值以存档为准：调一次生成表，不该让含该模块的存档变成"损坏"。
func _test_stale_module_values_still_load_and_save() -> void:
	var path := "user://fragment_stale_%d.json" % OS.get_process_id()
	var store = Store.load_store(path)
	var stale := {
		"instance_id": "stale_small", "size": Catalog.SIZE_SMALL, "capacity": 1,
		"main_stat": "attack", "sub_stat": "", "attributes": {"attack": 4.5}, "created_seed": 1,
	}
	# 4.5 不等于当前表的 4.0：这是"上线后调过平衡"的形状。
	_check(not Catalog.validate_module(stale), "the exact-value validator still rejects a stale roll")
	_check(Catalog.is_loadable_module(stale), "but the structural validator accepts its shape")
	# 旧档里的模块不是"新生成"的，绕过 add_modules 的严格校验直接写进去。
	store.modules.append(stale.duplicate(true))
	_check(store.save(), "the store with a stale module is writable")
	var loaded = Store.load_store(path)
	_check(loaded != null, "a save containing a stale module loads instead of reporting corruption")
	_check(loaded != null and is_equal_approx(float(loaded.module_by_id("stale_small")["attributes"]["attack"]), 4.5),
		"the stored value is kept as-is, not rewritten to the current table")
	DirAccess.remove_absolute(path)
