class_name SeedChallengeCode
extends RefCounted

const PREFIX := "ECHO1."
const MAX_CODE_LENGTH := 8192
const ALPHABET := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"


static func export_opening(seed_value: int, hard_mode: bool, party: Array, store: FragmentStore) -> Dictionary:
	if party.is_empty() or not SquadLoadoutStore.valid_members(party):
		return {"error": "挑战队伍须由 1～3 名不同的已登记角色组成。"}
	if store == null or not store.validate_equipment():
		return {"error": "无法读取有效的残片构筑。"}
	var members := PackedStringArray(party)
	var builds := {}
	for id in members:
		var recipes := _equipped_recipes(store, id)
		if not recipes.is_empty(): builds[id] = recipes
	var document := {
		"graph_version": SpringMapGenerator.GRAPH_VERSION, "content_version": SpringMapContent.CONTENT_VERSION,
		"seed": str(seed_value), "hard_mode": hard_mode, "party": Array(members), "fragments": builds,
	}
	var reconstructed := _fragment_store(Array(members), builds)
	if reconstructed == null: return {"error": "残片组合无法重建。"}
	var snapshot := _opening(seed_value, hard_mode, Array(members), reconstructed)
	if snapshot.is_empty(): return {"error": "无法构建春之境地图。"}
	document["opening"] = JSON.stringify(snapshot).sha256_text()
	var payload := Marshalls.utf8_to_base64(JSON.stringify(document)).replace("+", "-").replace("/", "_").rstrip("=")
	return {"code": PREFIX + payload, "preview": snapshot}


static func preview(code: String) -> Dictionary:
	code = code.strip_edges()
	if not code.begins_with(PREFIX):
		return {"error": "挑战码格式或版本不兼容。"}
	var encoded := code.trim_prefix(PREFIX)
	if code.length() > MAX_CODE_LENGTH or encoded.is_empty() or encoded.length() % 4 == 1:
		return {"error": "挑战码内容不完整或过长。"}
	for character in encoded:
		if not ALPHABET.contains(character): return {"error": "挑战码包含无效字符。"}
	var padded := encoded.replace("-", "+").replace("_", "/") + "=".repeat((4 - encoded.length() % 4) % 4)
	var document: Variant = JSON.parse_string(Marshalls.base64_to_utf8(padded))
	if not document is Dictionary: return {"error": "挑战码内容无法读取。"}
	if document.get("graph_version") != SpringMapGenerator.GRAPH_VERSION or document.get("content_version") != SpringMapContent.CONTENT_VERSION:
		return {"error": "此挑战码的地图或内容版本与当前版本不同。"}
	var seed: Variant = document.get("seed")
	var hard_mode: Variant = document.get("hard_mode")
	var party: Variant = document.get("party")
	if not seed is String or not seed.is_valid_int() or str(int(seed)) != seed or not hard_mode is bool:
		return {"error": "种子或难度无效。"}
	if not party is Array or party.is_empty() or not SquadLoadoutStore.valid_members(party):
		return {"error": "挑战码含有无效队伍。"}
	var store := _fragment_store(party, document.get("fragments"))
	if store == null: return {"error": "挑战码含有无效的残片构筑。"}
	var snapshot := _opening(int(seed), hard_mode, party, store)
	if snapshot.is_empty(): return {"error": "无法构建春之境地图。"}
	if document.get("opening") != JSON.stringify(snapshot).sha256_text():
		return {"error": "开局条件与此挑战码不符。请检查代码是否完整或来自不同内容构建。"}
	return {"preview": snapshot}


static func _equipped_recipes(store: FragmentStore, character_id: String) -> Array[Dictionary]:
	var recipes: Array[Dictionary] = []
	for instance_id in store.equipped_ids(character_id):
		var module := store.module_by_id(instance_id)
		var size := str(module.size)
		var stats: Array = module.attributes.keys()
		if size == FragmentCatalog.SIZE_LARGE:
			stats = [str(module.main_stat), str(module.sub_stat)]
		else:
			stats.sort()
		recipes.append({"size": size, "stats": stats})
	return recipes


static func _fragment_store(party: Array, builds: Variant) -> FragmentStore:
	if not builds is Dictionary: return null
	var store := FragmentStore.new()
	for id in builds:
		var recipes: Variant = builds[id]
		if not party.has(id) or not recipes is Array or recipes.size() > FragmentStore.SLOT_COUNT: return null
		var installed: Array[String] = []
		for recipe in recipes:
			if not recipe is Dictionary or not recipe.get("size") is String or not recipe.get("stats") is Array:
				return null
			var instance_id := "%s_%d" % [id, installed.size()]
			var module := FragmentCatalog.module_from_recipe(recipe.size, recipe.stats, instance_id)
			if module.is_empty(): return null
			store.modules.append(module)
			installed.append(instance_id)
		store.equipped_by_character[id] = installed
	return store if store.validate_equipment() else null


static func _opening(seed_value: int, hard_mode: bool, party: Array, store: FragmentStore) -> Dictionary:
	var run := SpringRun.begin(seed_value, hard_mode)
	if run == null or run.map == null: return {}
	var team: Array[Dictionary] = []
	for id in party:
		var definition: CharacterDefinition = CharacterCatalog.get_definition(str(id))
		var bonuses := {}
		for stat in FragmentCatalog.STAT_KEYS:
			var amount := store.total_bonus(str(id), stat)
			if amount > 0.0: bonuses[stat] = amount
		team.append({
			"character": str(id), "base": { "health": definition.max_health, "attack": definition.attack,
				"defense": definition.defense, "magic_resistance": definition.magic_resistance },
			"skills": Array(definition.skill_ids, TYPE_STRING, &"", null),
			"fragments": _equipped_recipes(store, str(id)),
			"capacity": store.equipped_capacity(str(id)), "fragment_bonuses": bonuses,
		})
	return {
		"seed": str(seed_value), "region": String(run.region_id), "hard_mode": run.route_plan.hard_mode,
		"graph_version": SpringMapGenerator.GRAPH_VERSION, "content_version": SpringMapContent.CONTENT_VERSION,
		"party": team, "starting_coins": run.coins, "starting_supplies": run.supplies, "nodes": map_nodes(run.map),
	}


static func map_nodes(map: SpringRunMap) -> Array[Dictionary]:
	var nodes: Array[Dictionary] = []
	for node in map.all_nodes():
		nodes.append({
			"id": String(node.id), "layer": node.layer, "slot": node.slot,
			"kind": SpringPlace.Kind.keys()[node.kind], "content": String(node.payload),
			"next": PackedStringArray(map.next_of(node.id)),
		})
	return nodes
