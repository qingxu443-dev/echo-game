extends "res://tests/framework/test_case.gd"

const CatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const AnalyzerScript = preload("res://scripts/spring/spring_collectible_compatibility.gd")


func _run() -> void:
	_test_current_catalog_has_valid_effect_contracts()
	_test_additive_stat_bonuses_are_compatible()
	_test_incompatible_write_policies_are_blocked()
	_test_event_cycles_are_detected()
	_test_unbounded_reactive_effects_are_blocked()
	_test_explicit_exclusions_are_detected()
	_test_ordered_read_write_interaction_is_not_misreported()


func _test_current_catalog_has_valid_effect_contracts() -> void:
	var report: Dictionary = AnalyzerScript.validate_catalog(CatalogScript.COLLECTIBLES)
	_check(bool(report.get("ok", false)), "all currently registered collectible definitions pass structural validation", str(report.get("errors", [])))
	_check(CatalogScript.all_ids().size() == 44, "the analyzer validates the current 44-entry implementation catalogue")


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


func _test_event_cycles_are_detected() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "a", "triggers": ["kill"], "emits": ["bonus_attack"], "max_triggers": 1},
		{"id": "b", "triggers": ["bonus_attack"], "emits": ["kill"], "max_triggers": 1},
	])
	_check(not bool(report.ok), "mutually-triggering collectible effects are rejected")
	_check(not report.cycles.is_empty(), "event cycle path is returned for debugging")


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


func _test_ordered_read_write_interaction_is_not_misreported() -> void:
	var report: Dictionary = AnalyzerScript.analyze([
		{"id": "reader", "reads": ["health"], "phase": 10},
		{"id": "writer", "writes": ["health"], "phase": 20},
	])
	_check(bool(report.ok), "ordered read/write interaction is not a hard conflict")
	_check(report.warnings.is_empty(), "explicitly ordered phases avoid ambiguity warnings", str(report.warnings))
