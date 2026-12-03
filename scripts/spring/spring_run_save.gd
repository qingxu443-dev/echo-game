class_name SpringRunSave
extends RefCounted

## Reads and writes a 春之境 run image (设计汇总 2026-11-26 §16.2, 分层图重设计 §1.9).
##
## Split out of SpringRun when that file crossed the module line budget. The
## split is along a real seam: SpringRun is the run's behaviour, this is the one
## place that knows the on-disk shape, and keeping the two apart is what lets the
## save format change without touching how a run is played.
##
## The map itself is never written down. The image carries the seed plus the two
## generator versions, and `restore` regenerates the graph - which is why a
## version bump is the only way the board can change under a saved run.

const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")
const SpringItemCatalog = preload("res://scripts/spring/spring_item_catalog.gd")
const DewScript = preload("res://scripts/spring/spring_run_dew.gd")


static func image(run: SpringRun) -> Dictionary:
	return {
		"version": SpringRun.SAVE_VERSION,
		"seed": run.seed_value,
		"journey_id": run.journey_id,
		# 区域随局走：夏之境接进来时不必再复制一份 SpringRun 或另写一个存档结构。
		"region": String(run.region_id),
		"map": {
			"graph_version": GeneratorScript.GRAPH_VERSION,
			"content_version": ContentScript.CONTENT_VERSION,
			"current_node": String(run.current_node),
			"layer": run.layer_here(),
			"visited": names_to_strings(run.visited),
			"completed": names_to_strings(run.completed.keys()),
			"hidden_revealed": run.hidden_revealed,
			"pending_hidden_reveal": run.pending_hidden_reveal,
			"finished": run.finished,
			"finish_reason": run.finish_reason,
		},
		"event_choices": run.event_choices.duplicate(true),
		"resources": {
			"coins": run.coins,
			"supplies": run.supplies,
			"dew": run.dew.duplicate(true),
			"dew_cap": run.dew_cap,
			"memory_pages": run.memory_pages,
			"items": names_to_strings(run.items),
			# 满栏拾取时被挡下的道具。必须持久化：它可能夹在一场战斗的两侧
			# （事件给道具 → 事件触发战斗 → 战斗回来），也可能玩家直接退游戏。
			"pending_item": String(run.pending_item_pickup),
		},
		"hero": {
			"health": run.hero_health,
			"bonus_max_health": run.bonus_max_health,
			"carry_max_health": run.carry_max_health,
			"character_id": run.hero_character_id,
			"base_max_health": run.hero_base_max_health,
			"base_attack": run.hero_base_attack,
			"base_defense": run.hero_base_defense,
			"base_magic_resistance": run.hero_base_magic_resistance,
		},
		"collectibles": names_to_strings(run.collectibles),
		"collectible_state": run.collectible_state.duplicate(true),
		"battle_carry": run.battle_carry.duplicate(true),
		"battles_won": run.battles_won,
		"pending_event": run.pending_event.duplicate(true),
		"reward_choices": names_to_strings(run.reward_choices),
		"revive_prompt": run.revive_prompt,
		"revive_used": run.revive_used,
		"event_log": run.event_log.duplicate(true),
		"price": {
			"multiplier": run.shop_price_multiplier,
			"notes": run.shop_price_notes.duplicate(),
		},
		# §16.2: stock, remaining counts, purchase records and used services all
		# travel with the save.
		"shop": {} if run.shop == null else run.shop.to_dict(),
		"route_plan": {} if run.route_plan == null else run.route_plan.to_dict(),
		"party_character_ids": run.party_character_ids.duplicate(),
		"party_vitals": run.party_vitals.duplicate(true),
		"pending_battle_settlement": run.pending_battle_settlement.duplicate(true),
		"settled_battle_ids": run.settled_battle_ids.duplicate(),
	}


static func restore(data: Dictionary) -> SpringRun:
	var invalid := SpringSaveValidation.invalid_field(data)
	if not invalid.is_empty():
		SpringRun.last_load_error = "存档字段无效：%s" % invalid
		push_warning("SpringRun.from_dict: invalid field %s" % invalid)
		return null
	data = data.duplicate(true)
	if data.has("battle_carry"): data.battle_carry = PartyLoadout.canonical_json_carry(data.battle_carry)
	var settlement: Dictionary = data.get("pending_battle_settlement", {})
	if settlement.get("result", {}).has("carry"):
		settlement.result.carry = PartyLoadout.canonical_json_carry(settlement.result.carry)
	# 先把旧档推到当前版本，再读任何字段。迁移表放在 spring_run_migration.gd，
	# 加版本时只加一行；以前是一串 `if version < N` 散在读字段的逻辑中间，第三个
	# 版本进来时已经很难看出「哪一段属于哪一次升级」。
	var migration_defaults := {
		"hero_character_id": SpringRun.HERO_CHARACTER_ID,
		"base_max_health": SpringRun.HERO_BASE_MAX_HEALTH,
		"base_attack": SpringRun.HERO_BASE_ATTACK,
		"base_defense": SpringRun.HERO_BASE_DEFENSE,
		"base_magic_resistance": SpringRun.HERO_BASE_MAGIC_RESISTANCE,
	}
	var version_problem: String = SpringRunMigration.migrate_to_current(data, SpringRun.SAVE_VERSION, migration_defaults)
	if not version_problem.is_empty():
		SpringRun.last_load_error = "春之境地图已重做，旧的探索记录无法继续。" if int(data.get("version", 0)) == 5 else "存档版本无法读取。"
		push_warning("SpringRun.from_dict: %s" % version_problem)
		return null

	var run := SpringRun.new()
	run.seed_value = int(data.get("seed", 0))
	run.journey_id = data.get("journey_id", "")
	var saved_region := StringName(str(data.get("region", String(SpringRun.DEFAULT_REGION))))
	run.region_id = saved_region if SpringRegionProgression.has_region(saved_region) else SpringRun.DEFAULT_REGION
	run._build_map()

	# Restored, never redrawn: §16.2 forbids re-rolling the map, the events or the
	# shop stock when a run is resumed.
	run.event_choices = data.get("event_choices", {}).duplicate(true)
	_restore_progress(run, data.get("map", {}))

	var resources: Dictionary = data.get("resources", {})
	run.coins = int(resources.get("coins", 0))
	run.supplies = int(resources.get("supplies", 0))
	# 四时花露是 v8 之后加的字段，但 `SAVE_VERSION` 没跟着跳：旧 v8 档没有这个键，
	# 读成 0 会让容量恒为 0——取不到露、商店也买不了，终章永远开不了。缺键按基础
	# 容量补，读到 0/负数同样补。
	run.dew_cap = int(resources.get("dew_cap", SpringRun.DEW_BASE_CAP))
	if run.dew_cap <= 0:
		run.dew_cap = SpringRun.DEW_BASE_CAP
	var saved_dew: Dictionary = resources.get("dew", {})
	for key in run.dew:
		# 单味封顶 1。旧档可能存了 5-6 滴同一种露（那时容量是 6 且没有单味限制），
		# 不夹回去就会一直超容，`add_dew` 从此永远失败——这是这个字段最容易造成的锁死。
		run.dew[key] = clampi(int(saved_dew.get(key, 0)), 0, DewScript.PER_KIND_CAP)
	run.memory_pages = int(resources.get("memory_pages", 0))
	# 道具栏有上限，所以读档时也要截断：迁移过的旧档可能塞了超过 3 件。
	run.items = []
	for raw_item in resources.get("items", []):
		var item_key := StringName(raw_item)
		if run.items.size() >= SpringItemCatalog.MAX_CARRIED:
			break
		if SpringItemCatalog.has_item(item_key) and not run.items.has(item_key):
			run.items.append(item_key)
	var pending := StringName(str(resources.get("pending_item", "")))
	run.pending_item_pickup = pending if SpringItemCatalog.has_item(pending) else &""

	var hero: Dictionary = data.get("hero", {})
	run.hero_character_id = str(hero.get("character_id", SpringRun.HERO_CHARACTER_ID))
	run.hero_base_max_health = maxi(1, int(hero.get("base_max_health", SpringRun.HERO_BASE_MAX_HEALTH)))
	run.hero_base_attack = maxi(0, int(hero.get("base_attack", SpringRun.HERO_BASE_ATTACK)))
	run.hero_base_defense = maxi(0, int(hero.get("base_defense", SpringRun.HERO_BASE_DEFENSE)))
	run.hero_base_magic_resistance = maxi(0, int(hero.get("base_magic_resistance", SpringRun.HERO_BASE_MAGIC_RESISTANCE)))
	run.bonus_max_health = maxi(0, int(hero.get("bonus_max_health", 0)))
	run.carry_max_health = maxi(0, int(hero.get("carry_max_health", 0)))
	var saved_max := int(data.get("party_vitals", {}).get(run.hero_character_id, {}).get("max_health", run.effective_max_health()))
	run.hero_health = clampi(int(hero.get("health", run.effective_max_health())), 1, maxi(saved_max, run.effective_max_health()))
	run.hero_max_health = run.effective_max_health()
	for collectible_id in data.get("collectibles", []):
		run.collectibles.append(StringName(collectible_id))
	run.collectible_state = data.get("collectible_state", {}).duplicate(true)
	var carry: Dictionary = data.get("battle_carry", {})
	if not carry.is_empty():
		run.battle_carry = carry.duplicate(true)
	run.battles_won = int(data.get("battles_won", 0))
	run.pending_event = data.get("pending_event", {}).duplicate(true)
	if not run.pending_event.is_empty() and run.map.node(StringName(run.pending_event["place"])) == null:
		SpringRun.last_load_error = "待结算事件指向的节点已不存在。"
		push_warning("SpringRun.from_dict: invalid field pending_event.place")
		return null
	for choice in data.get("reward_choices", []):
		run.reward_choices.append(StringName(choice))
	run.revive_prompt = bool(data.get("revive_prompt", false))
	run.revive_used = bool(data.get("revive_used", false))
	run.event_log = data.get("event_log", {}).duplicate(true)
	var price: Dictionary = data.get("price", {})
	run.shop_price_multiplier = float(price.get("multiplier", 1.0))
	for note in price.get("notes", []):
		run.shop_price_notes.append(str(note))
	var shop_data: Dictionary = data.get("shop", {})
	if not shop_data.is_empty():
		run.shop = SpringShop.from_dict(shop_data)
	run.route_plan = SpringRoutePlan.from_dict(data.get("route_plan", {}))
	# 地图重建过（版本跳了）时，链里的节点 id 在新图上不存在：`can_enter()` 要求
	# 下一站出现在 `available_next()` 里，旧 id 永远不在，困难模式会一步也走不动。
	# 这一局退回普通移动——不替玩家编一条他没选过的路线。
	if int(data.get("map", {}).get("graph_version", GeneratorScript.GRAPH_VERSION)) != GeneratorScript.GRAPH_VERSION:
		run.route_plan = SpringRoutePlan.create(false)
	for character_id in data.get("party_character_ids", []):
		run.party_character_ids.append(str(character_id))
	run.party_vitals = data.get("party_vitals", {}).duplicate(true)
	run.pending_battle_settlement = data.get("pending_battle_settlement", {}).duplicate(true)
	for battle_id in data.get("settled_battle_ids", []):
		run.settled_battle_ids.append(str(battle_id))
	# 残页上限依赖藏品（归乡铃/拾花篮），所以夹在藏品恢复之后。
	run.memory_pages = clampi(run.memory_pages, 0, run.effective_page_cap())
	run.sync_lead_vitals()
	return run


## Replays the saved position onto the freshly generated map.
##
## A graph version bump changes node ids wholesale, so an old position cannot be
## translated one to one. Instead the run keeps how *far* it got: the player is
## placed on the first node of the saved layer and everything before it counts as
## walked. That is the §1.9 rule, and it is why `current_node` is validated
## against the rebuilt map rather than trusted.
static func _restore_progress(run: SpringRun, data: Dictionary) -> void:
	var same_graph: bool = int(data.get("graph_version", GeneratorScript.GRAPH_VERSION)) == GeneratorScript.GRAPH_VERSION
	run.hidden_revealed = bool(data.get("hidden_revealed", false))
	run.pending_hidden_reveal = bool(data.get("pending_hidden_reveal", false))
	run.finished = bool(data.get("finished", false))
	run.finish_reason = str(data.get("finish_reason", ""))
	# Completed nodes are restored even when the party has not stepped anywhere
	# yet. That combination cannot happen in play, but a save written between a
	# node resolving and the next move exists, and dropping its ledger would
	# silently make a finished node replayable.
	for node_id in data.get("completed", []):
		var key := StringName(node_id)
		if run.map.node(key) != null:
			run.completed[key] = true
	var current := StringName(str(data.get("current_node", "")))
	if current == &"":
		return
	# `content_seed` folds CONTENT_VERSION in, so bumping it reassigns events and
	# encounters to different nodes. The ids survive; what they *mean* does not -
	# a node recorded as "cleared" may now hold a different event, or a fight the
	# player never had. Until now this version was written and never compared.
	var same_content: bool = int(data.get("content_version", ContentScript.CONTENT_VERSION)) == ContentScript.CONTENT_VERSION
	if same_graph and not same_content:
		# Graph intact, meaning changed: the ids still resolve, so the usual
		# existence filter below would keep a completion record that no longer
		# describes anything. Drop it rather than skip content the player never saw.
		run.completed.clear()
	if same_graph and same_content and run.map.node(current) != null:
		run.current_node = current
		for node_id in data.get("visited", []):
			var key := StringName(node_id)
			if run.map.node(key) != null and not run.visited.has(key):
				run.visited.append(key)
		return
	# Version drift: keep the distance travelled, not the identity of the nodes.
	var layer: int = clampi(int(data.get("layer", 0)), 0, run.map.layer_count() - 1)
	var row: Array = run.map.nodes_in(layer)
	if row.is_empty():
		return
	var landing: SpringPlace = row[0]
	run.current_node = landing.id
	run.visited = [landing.id]


static func names_to_strings(values: Array) -> Array[String]:
	var result: Array[String] = []
	for value in values:
		result.append(String(value))
	return result


## 写盘入口：由 SpringRun 转发，避免玩法模块继续承担 I/O 细节。
static func save_to_file(run, path: String) -> bool:
	var image: Dictionary = run.to_dict()
	var error: String = SpringSaveValidation.invalid_field(image)
	if not error.is_empty():
		push_warning("SpringRun.save_to_file: invalid field " + error)
		return false
	return SaveFile.write_json(path, image)
