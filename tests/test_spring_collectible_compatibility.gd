extends "res://tests/framework/test_case.gd"

const CatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const AnalyzerScript = preload("res://scripts/spring/spring_collectible_compatibility.gd")
const RunScript = preload("res://scripts/spring/spring_run.gd")


func _run() -> void:
	_test_current_catalog_has_valid_effect_contracts()
	_test_live_catalog_pair_matrix_is_exhaustive()
	_test_stat_bonuses_stack_in_the_real_run_model()
	_test_healing_pair_respects_real_health_cap()
	_test_duplicate_dew_is_reported_without_corrupting_the_run()
	_test_seeded_random_combinations_preserve_run_invariants()
	_test_additive_stat_bonuses_are_compatible()
	_test_incompatible_write_policies_are_blocked()
	_test_duplicate_ids_are_rejected()
	_test_event_cycles_are_detected()
	_test_catalog_reactive_contracts_are_included_in_cycle_analysis()
	_test_unbounded_reactive_effects_are_blocked()
	_test_explicit_exclusions_are_detected()
	_test_ordered_read_write_interaction_is_not_misreported()
	_test_per_resource_stack_policies()


func _test_current_catalog_has_valid_effect_contracts() -> void:
	var report: Dictionary = AnalyzerScript.analyze_catalog(CatalogScript.COLLECTIBLES)
	_check(bool(report.get("ok", false)), "all registered collectibles pass structural and pair compatibility checks", str(report.get("errors", [])))
	_check(int(report.get("catalog_size", 0)) == CatalogScript.all_ids().size(), "analysis is derived from every live catalogue entry")
	var entry_count := CatalogScript.COLLECTIBLES.size()
	var expected_pairs := int(entry_count * (entry_count - 1) / 2)
	_check(int(report.get("pair_count", 0)) == expected_pairs, "every pair is analyzed; expected %d from %d entries" % [expected_pairs, entry_count], str(report.get("pair_count", -1)))
	print("COLLECTIBLE_QA entries=%d pairs=%d compatible_shared_writes=%d warnings=%d" % [
		int(report.get("catalog_size", 0)), int(report.get("pair_count", 0)),
		report.get("compatible_pairs", []).size(), report.get("warnings", []).size(),
	])


func _test_live_catalog_pair_matrix_is_exhaustive() -> void:
	var contracts := AnalyzerScript.contracts_from_catalog(CatalogScript.COLLECTIBLES)
	_check(contracts.size() == CatalogScript.COLLECTIBLES.size(), "every live catalogue entry receives a resource contract")
	var found_attack_contract := false
	var found_dew_contract := false
	for contract in contracts:
		if contract.id == "col_blunt_training_ring" and contract.writes.has("hero.stat.attack"):
			found_attack_contract = true
		if contract.id == "col_spring_vial" and contract.writes.has("run.dew.spring"):
			found_dew_contract = true
	_check(found_attack_contract, "attack stat collectibles map to the shared attack resource")
	_check(found_dew_contract, "dew collectibles map to both their kind and shared total capacity")
	var report: Dictionary = AnalyzerScript.analyze_catalog(CatalogScript.COLLECTIBLES)
	var dew_warning_found := false
	for warning in report.warnings:
		if str(warning).contains("col_black_salt") and str(warning).contains("col_spring_vial") and str(warning).contains("run.dew.spring"):
			dew_warning_found = true
	_check(dew_warning_found, "same-kind dew contention is surfaced as a soft compatibility warning")


func _test_stat_bonuses_stack_in_the_real_run_model() -> void:
	var run = RunScript.begin(4401)
	_check(run != null, "a real SpringRun fixture can be created")
	if run == null:
		return
	var before := run.stat_bonus("attack")
	_check(run.grant_collectible(&"col_blunt_training_ring"), "first attack collectible can be granted")
	_check(run.grant_collectible(&"col_broken_arrowhead"), "second attack collectible can be granted")
	_check(run.stat_bonus("attack") == before + 45, "two attack bonuses add exactly once in the real run model")


func _test_healing_pair_respects_real_health_cap() -> void:
	var run = RunScript.begin(4402)
	_check(run != null, "a real SpringRun healing fixture can be created")
	if run == null:
		return
	run.hero_health = run.effective_max_health() - 300
	_check(run.grant_collectible(&"col_dried_pear"), "first healing collectible can be granted")
	var first := run.collectible_acquisition_note(&"col_dried_pear")
	_check(first.contains("恢复"), "first healing effect resolves")
	_check(run.grant_collectible(&"col_medicinal_sachet"), "second healing collectible can be granted")
	var second := run.collectible_acquisition_note(&"col_medicinal_sachet")
	_check(second.contains("恢复"), "second healing effect resolves")
	_check(run.hero_health == run.effective_max_health(), "the two 160 HP heals restore the available 300 HP without exceeding the cap")


func _test_duplicate_dew_is_reported_without_corrupting_the_run() -> void:
	var run = RunScript.begin(4403)
	_check(run != null, "a real SpringRun dew fixture can be created")
	if run == null:
		return
	_check(run.grant_collectible(&"col_spring_vial"), "first spring dew collectible can be granted")
	var first := run.collectible_acquisition_note(&"col_spring_vial")
	_check(first.begins_with("获得 1 滴春露"), "first spring dew is accepted")
	_check(run.grant_collectible(&"col_black_salt"), "second spring dew collectible can be granted")
	var second := run.collectible_acquisition_note(&"col_black_salt")
	_check(second == "已收纳；四时花露容量不足，未获得额外花露。", "same-kind dew capacity refusal is clearly reported without implying the collectible was lost")
	_check(run.dew_total() == 1 and int(run.dew.get("spring", 0)) == 1, "duplicate dew does not exceed the one-per-kind cap")


func _test_seeded_random_combinations_preserve_run_invariants() -> void:
	for seed_value in range(24):
		var run = RunScript.begin(88000 + seed_value)
		_check(run != null, "seed %d creates a valid SpringRun" % seed_value)
		if run == null:
			continue
		run.hero_health = maxi(1, run.effective_max_health() - 500)
		var rng := RandomNumberGenerator.new()
		rng.seed = 88000 + seed_value
		var ids: Array = CatalogScript.all_ids()
		for shuffle_index in range(ids.size() - 1, 0, -1):
			var swap_index := rng.randi_range(0, shuffle_index)
			var temporary = ids[shuffle_index]
			ids[shuffle_index] = ids[swap_index]
			ids[swap_index] = temporary
		var sample_size := mini(10, ids.size())
		for index in range(sample_size):
			var collectible_id := StringName(ids[index])
			_check(run.grant_collectible(collectible_id), "seed %d grants unique collectible %s" % [seed_value, String(collectible_id)])
			run.collectible_acquisition_note(collectible_id)
			_check(run.hero_health >= 0 and run.hero_health <= run.effective_max_health(),
				"seed %d keeps hero health within its ceiling" % seed_value)
			_check(run.memory_pages >= 0 and run.memory_pages <= run.effective_page_cap(),
				"seed %d keeps memory pages within their ceiling" % seed_value)
			_check(run.dew_total() <= run.effective_dew_cap(),
				"seed %d keeps total dew within its capacity" % seed_value)
			for dew_kind in run.dew:
				_check(int(run.dew[dew_kind]) >= 0 and int(run.dew[dew_kind]) <= 1,
					"seed %d keeps %s dew within the per-kind limit" % [seed_value, str(dew_kind)])
		_check(run.collectibles.size() == sample_size, "seed %d keeps every granted collectible unique" % seed_value)
		for stat_name in ["attack", "defense", "max_health", "page_cap", "dew_cap"]:
			var expected_bonus := 0
			for owned_id in run.collectibles:
				expected_bonus += CatalogScript.stat_amount(owned_id, stat_name)
			_check(run.stat_bonus(stat_name) == expected_bonus,
				"seed %d derives %s bonus exactly once" % [seed_value, stat_name])


func _test_additive_stat_bonuses_are_compatible() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "ring", "writes": ["attack"], "stack_policy": "additive"},
		{"id": "blade", "writes": ["attack"], "stack_policy": "additive"},
	])
	_check(bool(report.ok), "same-stat additive bonuses are a valid combination", str(report.errors))
	_check(report.compatible_pairs.size() == 1, "compatible shared writes are reported explicitly", str(report.compatible_pairs))


func _test_incompatible_write_policies_are_blocked() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "a", "writes": ["shield"], "stack_policy": "highest_only"},
		{"id": "b", "writes": ["shield"], "stack_policy": "additive"},
	])
	_check(not bool(report.ok), "different policies writing the same resource are rejected")
	_check(not report.errors.is_empty(), "write-policy conflict includes a diagnostic")
	var invalid_policy := AnalyzerScript.analyze([
		{"id": "solo", "writes": ["attack"], "stack_policy": "unknown_policy"},
	])
	_check(not bool(invalid_policy.ok), "unknown stack policies are rejected even when no second collectible writes the same resource")


func _test_duplicate_ids_are_rejected() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "same", "writes": ["attack"], "stack_policy": "additive"},
		{"id": "same", "writes": ["attack"], "stack_policy": "additive"},
	])
	_check(not bool(report.ok), "duplicate collectible ids are rejected before pair analysis")


func _test_event_cycles_are_detected() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "a", "triggers": ["kill"], "emits": ["bonus_attack"], "max_triggers": 1, "trigger_scope": "per_action"},
		{"id": "b", "triggers": ["bonus_attack"], "emits": ["kill"], "max_triggers": 1, "trigger_scope": "per_action"},
	])
	_check(not bool(report.ok), "mutually-triggering collectible effects are rejected")
	_check(not report.cycles.is_empty(), "event cycle path is returned for debugging")


func _test_catalog_reactive_contracts_are_included_in_cycle_analysis() -> void:
	var synthetic_catalog := {
		"reactive_a": {
			"name": "Reactive A", "rarity": "普通",
			"effect": {"kind": "coins", "amount": 1},
			"interaction": {"triggers": ["hit"], "emits": ["bonus"], "max_triggers": 1, "trigger_scope": "per_action"},
		},
		"reactive_b": {
			"name": "Reactive B", "rarity": "普通",
			"effect": {"kind": "supplies", "amount": 1},
			"interaction": {"triggers": ["bonus"], "emits": ["hit"], "max_triggers": 1, "trigger_scope": "per_action"},
		},
	}
	var report: Dictionary = AnalyzerScript.analyze_catalog(synthetic_catalog)
	_check(not bool(report.ok), "catalogue-declared reactive cycles are rejected")
	_check(not report.cycles.is_empty(), "catalogue-declared event cycle path is reported")


func _test_unbounded_reactive_effects_are_blocked() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "unbounded", "triggers": ["hit"], "emits": ["hit"]},
	])
	_check(not bool(report.ok), "reactive effects without a trigger budget are rejected")
	var recursive_report: Dictionary = AnalyzerScript.analyze([
		{"id": "recursive", "triggers": ["hit"], "emits": ["other"], "max_triggers": 2, "recursive": true},
	])
	_check(not bool(recursive_report.ok), "explicitly recursive event generation is rejected")


func _test_explicit_exclusions_are_detected() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "one", "exclusive_with": ["two"]},
		{"id": "two"},
	])
	_check(not bool(report.ok), "an exclusion declared by either side rejects the pair")
	var unknown_target := AnalyzerScript.analyze([
		{"id": "one", "exclusive_with": ["missing_collectible"]},
	])
	_check(not bool(unknown_target.ok), "an exclusion referencing an unknown collectible id is rejected")




func _test_per_resource_stack_policies() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{
			"id": "compass",
			"writes": ["map.pending_hidden_reveal", "run.coins"],
			"stack_policy": "independent",
			"write_policies": {
				"map.pending_hidden_reveal": "boolean_or",
				"run.coins": "additive",
			},
		},
		{"id": "old_map", "writes": ["map.pending_hidden_reveal"], "stack_policy": "boolean_or"},
		{"id": "coin_purse", "writes": ["run.coins"], "stack_policy": "additive"},
	])
	_check(bool(report.ok), "one effect may declare distinct compatible policies per resource", str(report.errors))

func _test_ordered_read_write_interaction_is_not_misreported() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "reader", "reads": ["health"], "phase": 10},
		{"id": "writer", "writes": ["health"], "stack_policy": "additive", "phase": 20},
	])
	_check(bool(report.ok), "ordered read/write interaction is not a hard conflict")
	_check(report.warnings.is_empty(), "explicitly ordered phases avoid ambiguity warnings", str(report.warnings))
