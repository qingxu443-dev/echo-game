class_name SpringSaveValidation
extends RefCounted

const SpringItemCatalog = preload("res://scripts/spring/spring_item_catalog.gd")

const SECTIONS := [
	"map", "resources", "hero", "battle_carry",
	"event_choices", "pending_event", "event_log", "price", "shop", "shops", "route_plan", "party_vitals", "pending_battle_settlement", "collectible_state",
]


static func invalid_field(data: Dictionary) -> String:
	for key in SECTIONS:
		if not data.get(key, {}) is Dictionary:
			return key
	for key in ["version", "seed", "battles_won"]:
		if not _whole_number(data.get(key, 0)):
			return key
	for key in ["collectibles", "reward_choices", "party_character_ids", "settled_battle_ids"]:
		if not _list_of(data.get(key, []), TYPE_STRING):
			return key
	var journey_id: Variant = data.get("journey_id", "")
	if not journey_id is String or (not journey_id.is_empty() and (journey_id.length() != 32 or not journey_id.is_valid_hex_number(false))):
		return "journey_id"
	# 区域 id 必须是已知区域。缺省当成春之境，这样 v8 及更早的档不用迁移。
	var region: Variant = data.get("region", String(SpringRun.DEFAULT_REGION))
	if not _is_text(region) or not SpringRegionProgression.has_region(StringName(region)):
		return "region"

	# 候选里既可能是真藏品，也可能是资源型「选择项」（灰烬车票二选一）。
	# 两者之外仍然是未知 id，一律拒绝。
	for choice in data.get("reward_choices", []):
		var choice_id := StringName(choice)
		if not SpringCollectibleCatalog.has_collectible(choice_id) and not SpringCollectibleCatalog.is_choice(choice_id):
			return "reward_choices"
	# §6.1 keeps passives as a set: one entry per collectible. A save that names an
	# id the catalog does not define would sit in the bag invisible to the overlay
	# while still being first in line for `consume_collectible`, and a repeat would
	# let one reward be spent twice, so both are rejected here the way a bad
	# `reward_choices` entry already is.
	var seen_collectibles := {}
	for owned in data.get("collectibles", []):
		if not SpringCollectibleCatalog.has_collectible(StringName(owned)) or seen_collectibles.has(owned):
			return "collectibles"
		seen_collectibles[owned] = true

	var map: Dictionary = data.get("map", {})
	for key in ["graph_version", "content_version", "layer"]:
		if not _whole_number(map.get(key, 0)):
			return "map." + key
	for key in ["current_node", "finish_reason"]:
		if not _is_text(map.get(key, "")):
			return "map." + key
	for key in ["visited", "completed"]:
		if not _list_of(map.get(key, []), TYPE_STRING):
			return "map." + key
	for key in ["hidden_revealed", "pending_hidden_reveal", "finished"]:
		if not map.get(key, false) is bool:
			return "map." + key
	var layer: int = int(map.get("layer", -1))
	if layer < -1 or layer >= SpringMapGenerator.LAYER_COUNT:
		return "map.layer"

	# v9 起商店按节点 id 存。键必须是当前地图上真实存在的节点，值必须是字典；
	# 空键只可能来自"还没迈出第一步"时打开的商店（入口预览/测试），没有节点
	# 可校验。图形版本不同的旧档保留原键，读档时会按层重放位置，不能拿新图
	# 的 id 去否定它。
	var shops: Dictionary = data.get("shops", {})
	var same_graph: bool = int(map.get("graph_version", SpringMapGenerator.GRAPH_VERSION)) == SpringMapGenerator.GRAPH_VERSION
	var rebuilt: SpringRunMap = null
	if same_graph and not shops.is_empty():
		rebuilt = SpringMapGenerator.generate(int(data.get("seed", 0)), StringName(str(region)))
	for raw_key in shops:
		if not _is_text(raw_key) or not shops[raw_key] is Dictionary:
			return "shops." + str(raw_key)
		var shop_err := _shop_error(shops[raw_key], "shops." + str(raw_key))
		if not shop_err.is_empty():
			return shop_err
		if str(raw_key).is_empty() or not same_graph:
			continue
		if rebuilt == null or rebuilt.node(StringName(str(raw_key))) == null:
			return "shops." + str(raw_key)

	var resources: Dictionary = data.get("resources", {})
	for key in ["coins", "supplies", "dew_cap", "memory_pages"]:
		var amount = resources.get(key, 0)
		if not _whole_number(amount) or amount < 0:
			return "resources." + key
	var dew = resources.get("dew", {})
	# `relics` 只在 v6 及更早的档里存在；v7 把它们并进了 collectibles。这里仍然
	# 接受它（迁移在之后才跑），并且算容量时一起计入，否则合法的 v6 档会被判超容。
	var saved_relics: Variant = resources.get("relics", [])
	if not dew is Dictionary or not _list_of(saved_relics, TYPE_STRING):
		return "resources.dew / relics"
	# 道具栏：v8 起是顶层数组、不堆叠、上限三件。
	var saved_items: Variant = resources.get("items", [])
	if not _list_of(saved_items, TYPE_STRING):
		return "resources.items"
	if saved_items.size() > SpringItemCatalog.MAX_CARRIED:
		return "resources.items"
	var seen_items := {}
	for raw_item in saved_items:
		if not SpringItemCatalog.has_item(StringName(raw_item)) or seen_items.has(raw_item):
			return "resources.items." + String(raw_item)
		seen_items[raw_item] = true
	var pending_item: Variant = resources.get("pending_item", "")
	if not pending_item is String:
		return "resources.pending_item"
	if not str(pending_item).is_empty() and not SpringItemCatalog.has_item(StringName(pending_item)):
		return "resources.pending_item"
	# v7 及更早把道具存成"id → 堆叠数"的字典；迁移在之后才跑，所以这里仍然
	# 接受这个键，但要求它至少是个合法字典，否则迁移会炸在半路。
	var legacy_consumables: Variant = resources.get("collectible_consumables", {})
	if not legacy_consumables is Dictionary:
		return "resources.collectible_consumables"
	for raw_id in legacy_consumables:
		var count: Variant = legacy_consumables[raw_id]
		if not _is_text(raw_id) or not _whole_number(count) or count < 0:
			return "resources.collectible_consumables"
	var dew_total := 0.0
	var clamped_dew_total := 0
	for key in ["spring", "summer", "autumn", "winter"]:
		var amount = dew.get(key, 0)
		if not _whole_number(amount) or amount < 0:
			return "resources.dew." + key
		dew_total += amount
		clamped_dew_total += mini(int(amount), 1)
	var dew_bonus: int = 0
	for owned in data.get("collectibles", []):
		dew_bonus += SpringCollectibleCatalog.stat_amount(StringName(owned), "dew_cap")
	for legacy_relic in saved_relics:
		dew_bonus += SpringCollectibleCatalog.stat_amount(StringName(legacy_relic), "dew_cap")
	var raw_dew_cap: int = int(resources.get("dew_cap", 0))
	var effective_cap: int = (raw_dew_cap if raw_dew_cap > 0 else SpringRun.DEW_BASE_CAP) + dew_bonus
	var legacy_dew_shape: bool = not resources.has("dew_cap") or raw_dew_cap <= 0 or int(data.get("version", SpringRun.SAVE_VERSION)) <= 8
	var checked_dew: float = float(clamped_dew_total) if legacy_dew_shape else dew_total
	if checked_dew > effective_cap:
		return "resources.dew_cap"

	var party_ids: Array = data.get("party_character_ids", [])
	if party_ids.size() > 3:
		return "party_character_ids"
	var seen_party := {}
	for character_id in party_ids:
		if seen_party.has(character_id) or not CharacterCatalog.has_definition(character_id): return "party_character_ids"
		seen_party[character_id] = true
	var party_vitals: Dictionary = data.get("party_vitals", {})
	for character_id in party_vitals:
		var vitals: Variant = party_vitals[character_id]
		if not vitals is Dictionary:
			return "party_vitals." + str(character_id)
		var hp = vitals.get("health", 0)
		var max_hp = vitals.get("max_health", 0)
		var base_hp = vitals.get("base_max_health", 0)
		if not _whole_number(hp) or not _whole_number(max_hp) or not _whole_number(base_hp):
			return "party_vitals." + str(character_id)
		if hp < 0 or max_hp <= 0 or base_hp < 0 or hp > max_hp:
			return "party_vitals." + str(character_id)
		if base_hp > 0 and max_hp < base_hp:
			return "party_vitals." + str(character_id)

	var hero: Dictionary = data.get("hero", {})
	if not _is_text(hero.get("character_id", "sakura")):
		return "hero.character_id"
	for key in ["health", "bonus_max_health", "carry_max_health", "base_max_health", "base_attack", "base_defense", "base_magic_resistance"]:
		if not _whole_number(hero.get(key, 0)) or hero.get(key, 0) < 0:
			return "hero." + key
	var carry: Dictionary = data.get("battle_carry", {})
	var party_error := PartyLoadout.carry_error(carry, true)
	if not party_error.is_empty(): return party_error
	var settlement: Dictionary = data.get("pending_battle_settlement", {})
	if settlement.has("result"):
		if not settlement.result is Dictionary: return "pending_battle_settlement.result"
		var pending_carry: Variant = settlement.result.get("carry", {})
		if not pending_carry is Dictionary: return "pending_battle_settlement.result.carry"
		party_error = PartyLoadout.carry_error(pending_carry, true)
		if not party_error.is_empty(): return "pending_battle_settlement.result." + party_error
	if not _list_of(carry.get("backpack", []), TYPE_DICTIONARY) or not _list_of(carry.get("mods", []), TYPE_STRING):
		return "battle_carry.backpack / mods"
	for key in ["equipped_weapon", "equipped_armor"]:
		if not carry.get(key, {}) is Dictionary:
			return "battle_carry." + key

	var pending: Dictionary = data.get("pending_event", {})
	if not pending.is_empty():
		if not _is_text(pending.get("place")) or not pending.get("result") is Dictionary:
			return "pending_event"
		var outcome: Dictionary = pending["result"]
		if not _list_of(outcome.get("log", []), TYPE_STRING) or not _is_text(outcome.get("battle", "")):
			return "pending_event.result"
		var encounter := StringName(outcome.get("battle", ""))
		if encounter != &"" and not SpringEncounterCatalog.has_encounter(encounter):
			return "pending_event.result.battle"

	var shop: Dictionary = data.get("shop", {})
	var legacy_shop_err := _shop_error(shop, "shop")
	if not legacy_shop_err.is_empty():
		return legacy_shop_err
	var price: Dictionary = data.get("price", {})
	if not _list_of(price.get("notes", []), TYPE_STRING):
		return "price.notes"
	if not _positive_number(price.get("multiplier", 1.0)):
		return "price.multiplier"

	# Waypoints are node ids now, not grid cells (§1.8): the chain is a list of
	# ids the run walks, so the only thing to check is that they are text.
	var route: Dictionary = data.get("route_plan", {})
	var waypoints = route.get("waypoints", [])
	var cursor = route.get("cursor", 0)
	if not waypoints is Array or not _whole_number(cursor) or cursor < 0 or cursor > waypoints.size():
		return "route_plan"
	for waypoint in waypoints:
		if not _is_text(waypoint):
			return "route_plan.waypoints"
	return ""


static func _whole_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and absf(value) < 9.223372036854775e18 and value == floorf(value))


static func _positive_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value > 0


static func _list_of(value: Variant, element_type: int) -> bool:
	if not value is Array:
		return false
	for element in value:
		if element_type == TYPE_STRING and _is_text(element):
			continue
		if typeof(element) != element_type:
			return false
	return true


static func _shop_error(shop: Dictionary, prefix: String) -> String:
	for key in ["stock", "sales", "purchases"]:
		if not _list_of(shop.get(key, []), TYPE_DICTIONARY):
			return prefix + "." + key
	for key in ["sold_out", "services_done", "roster", "price_notes"]:
		if not _list_of(shop.get(key, []), TYPE_STRING):
			return prefix + "." + key
	if not _positive_number(shop.get("price_multiplier", 1.0)):
		return prefix + ".price_multiplier"
	for key in ["seed", "refresh_count"]:
		var val = shop.get(key, 0)
		if not _whole_number(val) or (key == "refresh_count" and val < 0):
			return prefix + "." + key
	return ""


static func _is_text(value: Variant) -> bool:
	return value is String or value is StringName
