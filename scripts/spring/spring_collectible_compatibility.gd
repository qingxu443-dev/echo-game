extends RefCounted

## Static compatibility checks for collectible definitions.
##
## This analyzer deliberately distinguishes a proven conflict from a possible
## interaction. Shared writes are not automatically rejected: additive bonuses
## to the same stat are an intended combination. Reactive effects must declare
## their event contract so cycles and ambiguous ordering can be detected.

const SUPPORTED_EFFECT_KINDS := [
	"coins", "supplies", "pages", "heal", "dew", "stat",
	"max_health", "reveal_hidden", "mushroom_rage", "mushroom_war_spirit",
]
const REACTIVE_FIELDS := ["triggers", "emits", "reads", "writes"]
const STACK_POLICIES := ["additive", "capped_additive", "bounded_additive", "boolean_or", "highest_only", "refresh_duration", "independent"]
const TRIGGER_SCOPES := ["per_action", "per_turn", "per_battle"]


static func analyze_catalog(catalog: Dictionary) -> Dictionary:
	var structural: Dictionary = validate_catalog(catalog)
	var definitions := contracts_from_catalog(catalog)
	var report: Dictionary = analyze(definitions)
	var errors: Array = structural.get("errors", []).duplicate()
	for definition in definitions:
		if _string_array(definition.get("writes", [])).is_empty():
			errors.append("%s: effect kind '%s' has no compatibility resource mapping" % [str(definition.get("id", "")), str(definition.get("source_kind", ""))])
		if str(definition.get("stack_policy", "")).is_empty():
			errors.append("%s: effect has no declared stack policy" % str(definition.get("id", "")))
	errors.append_array(report.get("errors", []))
	var warnings: Array = structural.get("warnings", []).duplicate()
	warnings.append_array(report.get("warnings", []))
	report["errors"] = errors
	report["warnings"] = warnings
	report["ok"] = errors.is_empty()
	report["catalog_size"] = catalog.size()
	return report


static func contracts_from_catalog(catalog: Dictionary) -> Array[Dictionary]:
	var definitions: Array[Dictionary] = []
	for raw_id in catalog.keys():
		var collectible_id := str(raw_id)
		if not catalog[raw_id] is Dictionary:
			continue
		var entry: Dictionary = catalog[raw_id]
		var effect_value = entry.get("effect", {})
		if not effect_value is Dictionary:
			continue
		var effect: Dictionary = effect_value
		var kind := str(effect.get("kind", ""))
		var resources: Array[String] = []
		var write_policies: Dictionary = {}
		var policy := ""
		match kind:
			"coins":
				resources = ["run.coins"]
				policy = "additive"
			"supplies":
				resources = ["run.supplies"]
				if int(effect.get("bonus_coins", 0)) > 0:
					resources.append("run.coins")
				policy = "additive"
			"pages":
				resources = ["run.memory_pages"]
				policy = "capped_additive"
			"heal":
				resources = ["hero.health"]
				policy = "capped_additive"
			"dew":
				var dew_kind := str(effect.get("dew_kind", ""))
				resources = ["run.dew_total", "run.dew.%s" % dew_kind]
				policy = "bounded_additive"
			"max_health":
				resources = ["hero.max_health"]
				policy = "additive"
			"stat":
				resources = ["hero.stat.%s" % str(effect.get("stat", ""))]
				policy = "additive"
			"reveal_hidden":
				resources = ["map.pending_hidden_reveal"]
				write_policies["map.pending_hidden_reveal"] = "boolean_or"
				policy = "boolean_or"
				if int(effect.get("fallback_coins", 0)) > 0:
					resources.append("run.coins")
					write_policies["run.coins"] = "additive"
					policy = "independent"
			"mushroom_rage":
				# 暴怒蘑菇：整场战斗的开关 + 战斗内攻击加成，战终由运行时清空。
				resources = ["run.mushroom_rage_enabled", "battle.attack_bonus"]
				write_policies["run.mushroom_rage_enabled"] = "boolean_or"
				write_policies["battle.attack_bonus"] = "independent"
				policy = "boolean_or"
			"mushroom_war_spirit":
				# 菌王战意：开关 + 0..10 层，层数每场战斗独立累计并在战终清零。
				resources = ["run.mushroom_war_spirit_enabled", "run.mushroom_war_spirit_stacks"]
				write_policies["run.mushroom_war_spirit_enabled"] = "boolean_or"
				write_policies["run.mushroom_war_spirit_stacks"] = "capped_additive"
				policy = "boolean_or"
			"mushroom_rage":
				# 暴怒蘑菇：整场战斗的开关 + 战斗内攻击加成，战终由运行时清空。
				resources = ["run.mushroom_rage_enabled", "battle.attack_bonus"]
				policy = "boolean_or"
			"mushroom_war_spirit":
				# 菌王战意：开关 + 0..10 层，层数每场战斗独立累计并在战终清零。
				resources = ["run.mushroom_war_spirit_enabled", "run.mushroom_war_spirit_stacks"]
				policy = "boolean_or"
		var definition := {
			"id": collectible_id,
			"name": str(entry.get("name", collectible_id)),
			"writes": resources,
			"stack_policy": policy,
			"write_policies": write_policies,
			"phase": 10,
			"source_kind": kind,
		}
		if entry.get("interaction", {}) is Dictionary:
			var interaction: Dictionary = entry.get("interaction", {})
			for field in ["triggers", "emits", "reads", "exclusive_with", "write_policies"]:
				if interaction.has(field):
					definition[field] = interaction[field]
			if interaction.has("writes"):
				var all_writes: Array = resources.duplicate()
				all_writes.append_array(_string_array(interaction.writes))
				definition["writes"] = all_writes
				definition["stack_policy"] = str(interaction.get("stack_policy", policy))
			for field in ["phase", "max_triggers", "trigger_scope", "recursive"]:
				if interaction.has(field):
					definition[field] = interaction[field]
		definitions.append(definition)
	return definitions


static func validate_catalog(catalog: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var ids: Array[String] = []
	for raw_id in catalog.keys():
		var collectible_id := str(raw_id)
		ids.append(collectible_id)
		if collectible_id.is_empty():
			errors.append("catalogue contains an empty collectible id")
		if not catalog[raw_id] is Dictionary:
			errors.append("%s: catalogue entry must be a Dictionary" % collectible_id)
			continue
		var entry: Dictionary = catalog[raw_id]
		if str(entry.get("name", "")).is_empty():
			errors.append("%s: missing player-facing name" % collectible_id)
		if str(entry.get("rarity", "")).is_empty():
			errors.append("%s: missing rarity" % collectible_id)
		var effect_value = entry.get("effect", {})
		if not effect_value is Dictionary:
			errors.append("%s: effect definition must be a Dictionary" % collectible_id)
			continue
		var effect: Dictionary = effect_value
		if effect.is_empty():
			errors.append("%s: missing effect definition" % collectible_id)
			continue
		var kind := str(effect.get("kind", ""))
		if not SUPPORTED_EFFECT_KINDS.has(kind):
			errors.append("%s: unsupported effect kind '%s'" % [collectible_id, kind])
		if kind == "stat":
			if str(effect.get("stat", "")).is_empty():
				errors.append("%s: stat effect has no stat key" % collectible_id)
			if int(effect.get("amount", 0)) == 0:
				warnings.append("%s: stat effect has zero amount" % collectible_id)
		elif kind in ["coins", "supplies", "pages", "heal", "dew", "max_health"]:
			if int(effect.get("amount", 0)) <= 0:
				errors.append("%s: %s amount must be positive" % [collectible_id, kind])
		if kind == "dew" and str(effect.get("dew_kind", "")).is_empty():
			errors.append("%s: dew effect has no dew_kind" % collectible_id)
		if effect.has("bonus_coins") and int(effect.get("bonus_coins", 0)) <= 0:
			errors.append("%s: bonus_coins must be positive when declared" % collectible_id)
		if effect.has("fallback_coins") and int(effect.get("fallback_coins", 0)) <= 0:
			errors.append("%s: fallback_coins must be positive when declared" % collectible_id)
		if entry.has("interaction"):
			if not entry["interaction"] is Dictionary:
				errors.append("%s: interaction contract must be a Dictionary" % collectible_id)
				continue
			var contract: Dictionary = entry["interaction"]
			var reactive := not _string_array(contract.get("triggers", [])).is_empty() or not _string_array(contract.get("emits", [])).is_empty()
			if reactive:
				if not contract.has("max_triggers") or int(contract.get("max_triggers", 0)) <= 0:
					errors.append("%s: reactive interaction needs a positive max_triggers" % collectible_id)
				if not TRIGGER_SCOPES.has(str(contract.get("trigger_scope", ""))):
					errors.append("%s: reactive interaction needs trigger_scope per_action, per_turn or per_battle" % collectible_id)
			if bool(contract.get("recursive", false)):
				errors.append("%s: recursive event generation is forbidden" % collectible_id)
	return _report(errors, warnings, [], [])


static func analyze(definitions: Array) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var compatible_pairs: Array[String] = []
	var cycles: Array[String] = []
	var analyzed_pair_count := 0
	var by_id: Dictionary = {}
	var graph: Dictionary = {}

	for raw_definition in definitions:
		if not raw_definition is Dictionary:
			errors.append("definition is not a Dictionary")
			continue
		var definition: Dictionary = raw_definition
		var collectible_id := str(definition.get("id", ""))
		if collectible_id.is_empty():
			errors.append("definition is missing id")
			continue
		if by_id.has(collectible_id):
			errors.append("duplicate collectible id: %s" % collectible_id)
			continue
		by_id[collectible_id] = definition
		graph[collectible_id] = []

		for field in REACTIVE_FIELDS:
			if definition.has(field) and not definition[field] is Array:
				errors.append("%s: %s must be an Array" % [collectible_id, field])
		var writes := _string_array(definition.get("writes", []))
		var stack_policy := str(definition.get("stack_policy", ""))
		var write_policies_value = definition.get("write_policies", {})
		if not write_policies_value is Dictionary:
			errors.append("%s: write_policies must be a Dictionary" % collectible_id)
		else:
			for resource in write_policies_value:
				if not writes.has(str(resource)):
					errors.append("%s: write_policies references unwritten resource '%s'" % [collectible_id, str(resource)])
				if not STACK_POLICIES.has(str(write_policies_value[resource])):
					errors.append("%s: unsupported write policy '%s' for %s" % [collectible_id, str(write_policies_value[resource]), str(resource)])
		if not writes.is_empty() and not STACK_POLICIES.has(stack_policy):
			errors.append("%s: unknown or missing stack_policy '%s'" % [collectible_id, stack_policy])
		var reactive := not _string_array(definition.get("triggers", [])).is_empty() or not _string_array(definition.get("emits", [])).is_empty()
		if reactive:
			if not definition.has("max_triggers") or int(definition.get("max_triggers", 0)) <= 0:
				errors.append("%s: reactive effect needs a positive max_triggers" % collectible_id)
			if not TRIGGER_SCOPES.has(str(definition.get("trigger_scope", ""))):
				errors.append("%s: reactive effect needs trigger_scope per_action, per_turn or per_battle" % collectible_id)
			if bool(definition.get("recursive", false)):
				errors.append("%s: recursive event generation is forbidden" % collectible_id)

	for collectible_id in by_id.keys():
		var definition: Dictionary = by_id[collectible_id]
		for excluded_id in _string_array(definition.get("exclusive_with", [])):
			if not by_id.has(excluded_id):
				errors.append("%s: exclusive_with references unknown id '%s'" % [collectible_id, excluded_id])

	for left_id in by_id.keys():
		var left: Dictionary = by_id[left_id]
		for right_id in by_id.keys():
			if left_id == right_id:
				continue
			var right: Dictionary = by_id[right_id]
			var left_emits := _string_array(left.get("emits", []))
			var right_triggers := _string_array(right.get("triggers", []))
			if _intersects(left_emits, right_triggers):
				graph[left_id].append(right_id)
			if left_id < right_id:
				analyzed_pair_count += 1
				var pair := "%s + %s" % [left_id, right_id]
				var left_excludes := _string_array(left.get("exclusive_with", []))
				var right_excludes := _string_array(right.get("exclusive_with", []))
				if left_excludes.has(right_id) or right_excludes.has(left_id):
					errors.append("%s: explicitly incompatible pair" % pair)
					continue
				var shared_writes := _intersection(_string_array(left.get("writes", [])), _string_array(right.get("writes", [])))
				if not shared_writes.is_empty():
					var compatible_resources: Array[String] = []
					var conflicts: Array[String] = []
					var left_policies: Dictionary = left.get("write_policies", {})
					var right_policies: Dictionary = right.get("write_policies", {})
					for resource in shared_writes:
						var left_policy := str(left_policies.get(resource, left.get("stack_policy", "unspecified")))
						var right_policy := str(right_policies.get(resource, right.get("stack_policy", "unspecified")))
						if left_policy == right_policy and STACK_POLICIES.has(left_policy):
							compatible_resources.append("%s (%s)" % [resource, left_policy])
							if resource.begins_with("run.dew.") and resource != "run.dew_total":
								warnings.append("%s: both collectibles target the one-per-kind slot %s; the later grant is expected to be refused safely" % [pair, resource])
						else:
							conflicts.append("%s (%s vs %s)" % [resource, left_policy, right_policy])
					if not compatible_resources.is_empty():
						compatible_pairs.append("%s: shared writes %s" % [pair, _join_strings(compatible_resources, ", ")])
					if not conflicts.is_empty():
						errors.append("%s: conflicting write policies for %s" % [pair, _join_strings(conflicts, ", ")])
				var write_read := _intersection(
					_string_array(left.get("writes", [])),
					_string_array(right.get("reads", []))
				)
				write_read.append_array(_intersection(
					_string_array(right.get("writes", [])),
					_string_array(left.get("reads", []))
				))
				if not write_read.is_empty() and int(left.get("phase", -1)) == int(right.get("phase", -1)):
					warnings.append("%s: shared read/write %s needs explicit ordered phases" % [pair, _join_strings(write_read, ", ")])

	var cycle_nodes := _find_cycle_nodes(graph)
	if not cycle_nodes.is_empty():
		var cycle_text := _join_strings(cycle_nodes, " -> ")
		cycles.append(cycle_text)
		errors.append("event dependency cycle detected: %s" % cycle_text)

	var report := _report(errors, warnings, compatible_pairs, cycles)
	report["pair_count"] = analyzed_pair_count
	return report


static func _find_cycle_nodes(graph: Dictionary) -> Array[String]:
	var visiting: Array[String] = []
	var visited: Dictionary = {}
	var cycle: Array[String] = []
	for node in graph.keys():
		if _visit(str(node), graph, visiting, visited, cycle):
			return cycle
	return cycle


static func _visit(node: String, graph: Dictionary, visiting: Array[String], visited: Dictionary, cycle: Array[String]) -> bool:
	if visiting.has(node):
		var start := visiting.find(node)
		for index in range(start, visiting.size()):
			cycle.append(visiting[index])
		cycle.append(node)
		return true
	if visited.has(node):
		return false
	visiting.append(node)
	for next_node in graph.get(node, []):
		if _visit(str(next_node), graph, visiting, visited, cycle):
			return true
	visiting.pop_back()
	visited[node] = true
	return false


static func _string_array(value) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for item in value:
			result.append(str(item))
	return result


static func _intersects(left: Array[String], right: Array[String]) -> bool:
	return not _intersection(left, right).is_empty()


static func _intersection(left: Array[String], right: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for item in left:
		if right.has(item) and not result.has(item):
			result.append(item)
	return result


static func _report(errors: Array[String], warnings: Array[String], compatible_pairs: Array, cycles: Array) -> Dictionary:
	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
		"compatible_pairs": compatible_pairs,
		"cycles": cycles,
	}


static func _join_strings(items: Array[String], separator: String) -> String:
	var parts := PackedStringArray()
	for item in items:
		parts.append(item)
	return separator.join(parts)
