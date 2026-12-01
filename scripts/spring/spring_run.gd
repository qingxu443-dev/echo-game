class_name SpringRun
extends RefCounted

const SaveMigrationScript = preload("res://scripts/spring/spring_run_migration.gd")
const MIGRATIONS = SaveMigrationScript.MIGRATIONS
const CollectibleRulesScript = preload("res://scripts/spring/spring_run_collectible_rules.gd")
const ItemRulesScript = preload("res://scripts/spring/spring_item_rules.gd")
const DewRulesScript = preload("res://scripts/spring/spring_run_dew.gd")
const PageScript = preload("res://scripts/spring/spring_run_pages.gd")
const CarryScript = preload("res://scripts/spring/spring_run_carry.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")

## One 春之境 expedition: the generated map, where the party stands on it, and
## the resources that survive from node to node (分层图重设计 2026-11-29 §1).
##
## Kept separate from run_state.gd on purpose. run_state holds what a single
## battle needs (gear, mods, the backpack); SpringRun holds what the map needs.
## §4 forbids the two modes from sharing their in-run resources, so sharing one
## state object would quietly break that rule.
##
## The map itself is NOT stored here as data - only the seed is. `map` is rebuilt
## from `seed_value` on load, which is what makes "same seed, same map" the
## persistence rule instead of a hope (§1.9).
##
## Resource amounts that the document leaves open - starting supplies, 四时花露
## capacity - are NOT invented here. They start at zero and are injected by
## content, which is what "尚未确定" means in practice.

const SAVE_PATH := "user://spring_run.json"
## 本局所属区域。春之境是唯一已交付的区域，但地图生成、存档和界面都已经按
## "一个区域一局" 来读它——夏之境接进来时只需要换这个值，而不是再复制一份
## SpringRun。区域名、场景路径和展示文案统一由 SpringRegionProgression 提供。
const DEFAULT_REGION := &"spring"
## v6 replaced the 5x5 template with the generated layered graph. A v5 file has
## no node ids to map its position onto, so it is discarded rather than guessed
## at - see spring_run_migration.gd.
const SAVE_VERSION: int = 8

## The hero's battle-side baseline, mirroring `data/characters/sakura.tres`.
## §2 makes 樱 the narrative lead of 春之境, and this mode now fights as her
## rather than borrowing 瑟弗林's sheet. The four numbers are duplicated here
## because SpringRun must not depend on the battle layer (§4); a suite asserts
## that they still match the sheet, so the copy cannot drift silently.
const HERO_BASE_MAX_HEALTH: int = 2100
const HERO_BASE_ATTACK: int = 600
const HERO_BASE_DEFENSE: int = 195
const HERO_BASE_MAGIC_RESISTANCE: int = 120
## The character sheet the spring battles deploy.
const HERO_CHARACTER_ID: String = "sakura"

## Why the last load returned nothing, in words the map screen can show. Empty
## when the load succeeded, or when there was simply no file to load.
static var last_load_error: String = ""

## The run lead follows the first character in its snapshotted squad. These
## values are captured from the character sheet so SpringRun stays battle-agnostic.
var hero_character_id: String = HERO_CHARACTER_ID
var hero_base_max_health: int = HERO_BASE_MAX_HEALTH
var hero_base_attack: int = HERO_BASE_ATTACK
var hero_base_defense: int = HERO_BASE_DEFENSE
var hero_base_magic_resistance: int = HERO_BASE_MAGIC_RESISTANCE

## §5.1: 补给 is shared by the whole party, not carried per character.
var seed_value: int = 0

## Which realm this expedition belongs to. Defaults to 春之境 so every existing
## save keeps loading; 夏之境 sets it at `begin()` and the map screen, the
## settlement screen and the ending copy read the name from it instead of
## hardcoding "春之境".
var region_id: StringName = DEFAULT_REGION

# --- the map and where the party stands on it (§1.2) -------------------------

## Rebuilt from `seed_value`; never serialised field by field.
var map: SpringRunMap
## Empty until the player picks one of the entry nodes.
var current_node: StringName = &""
## The path walked so far, oldest first. `current_node` is its last element.
var visited: Array[StringName] = []
## Node id -> true. One-shot nodes stay marked once finished (§1.2); shops are
## never added here, since they may be entered again.
var completed: Dictionary = {}
## The one hidden node this map carries (§1.7). Resolved from the map, not saved.
var hidden_node_id: StringName = &""
var hidden_revealed: bool = false
var finished: bool = false
var finish_reason: String = ""

var coins: int = 0
var supplies: int = 0
## spring / summer / autumn / winter, sharing one cap (§5.4).
var dew: Dictionary = {"spring": 0, "summer": 0, "autumn": 0, "winter": 0}
## 基础容量 = 四味各一滴，一格不多一格不少。露不是货币，是"走完四季"的凭证：
## 单一味道封顶 1（见 spring_run_dew.gd），所以 4 就是全部所需。多出来的容量
## 没有用途，留余量只会让玩家把格子浪费在同一种露上，然后进不了终章。
const DEW_BASE_CAP: int = 4

## 记忆残页的上限。残页原本不设上限（设计 §5.1），但两件容量藏品改挂到这里之后
## 必须有一个天花板，否则"提升上限"没有意义。
const PAGE_BASE_CAP: int = 10
var dew_cap: int = DEW_BASE_CAP
var memory_pages: int = 0
## 道具栏：一次性道具，按 id 存，**不堆叠**，最多 `SpringItemCatalog.MAX_CARRIED`
## 件。带满之后再捡必须先丢一件——"带什么进场"本身是一个决定，堆叠会取消它。
var items: Array[StringName] = []
## Durable battle settlement hand-off, retained until the player confirms the result.
var pending_battle_settlement: Dictionary = {}
## Idempotency ledger for battle reward transactions.
var settled_battle_ids: Array[String] = []

## §11.2: health carries from fight to fight and is never restored by winning.
## The bonus is what permanent stat collectibles add for the rest of the run.
var hero_max_health: int = HERO_BASE_MAX_HEALTH
var hero_health: int = HERO_BASE_MAX_HEALTH
var bonus_max_health: int = 0
## Ceiling the battle layer reported back (gear can raise it, §11.2 keeps gear
## effects between fights). 0 means "no fight has reported yet".
var carry_max_health: int = 0

## §6.1: collectibles are never duplicated, so this is a set with an order.
var collectibles: Array[StringName] = []
## Persistent, idempotent one-run state for map/shop collectible triggers.
var collectible_state: Dictionary = {}

## What the battle layer needs to hand back: gear, backpack and skill mods. Kept
## as an opaque snapshot on purpose - SpringRun must not start interpreting
## battle rules (§4), it only carries the box between fights.
var battle_carry: Dictionary = {"mods": [], "equipped_weapon": {}, "equipped_armor": {}, "backpack": []}
var battles_won: int = 0

## §7.3 / §10.4: an economic event prices the *next* shop only, applied on
## arrival, and expires when that shop is left.
var shop_price_multiplier: float = 1.0
var shop_price_notes: Array[String] = []
var shop: SpringShop

## Decisions that must survive closing the game before their overlay is resolved.
var pending_event: Dictionary = {}
var reward_choices: Array[StringName] = []
var revive_prompt: bool = false
## §11.3: one continuation per area. Spring's map is a single area today, so
## this flag lasts the whole run. There is no area concept in the code yet -
## nothing resets it after it is used - so a future area transition must reset
## it here, or the "one per area" promise becomes one per run.
var revive_used: bool = false
## Event id -> {"option": int, "log": [...]}. §16.2 asks for the choices.
var event_log: Dictionary = {}
## Set when a collectible promises a reveal; the map consumes it on the next
## redraw, because only the map knows whether the hidden node is still unseen.
var pending_hidden_reveal: bool = false

## Event id -> the option the player picked. Persisted per §16.2.
var event_choices: Dictionary = {}
## 满栏拾取时被挡下的道具 id。**不存档**：这是"界面还欠玩家一个决定"的临时
## 状态，读档时道具栏本来就是空的，没有待决事项。
var pending_item_pickup: StringName = &""
var route_plan: SpringRoutePlan = SpringRoutePlan.create(false)
## Party roster is snapshotted when an expedition first enters battle.
var party_character_ids: Array[String] = []
## Per-character HP carried between encounters; equipment carry remains separate.
var party_vitals: Dictionary = {}


## 新开一局。`region` 必须是已有地图与内容档案的区域——夏之境只能靠
## `travel_to_region()` 进入，不能凭空开局，否则会得到一张"标着夏之境的春之境"。
static func begin(p_seed: int, hard_mode: bool = false, region: StringName = DEFAULT_REGION) -> SpringRun:
	if not RealmContent.is_implemented(region):
		push_error("SpringRun.begin: region '%s' has no content profile" % String(region))
		return null
	var run := SpringRun.new()
	run.seed_value = p_seed
	run.region_id = region
	run._build_map()
	run.route_plan = SpringRoutePlan.create(hard_mode)
	return run


## 同一局接着走：地图按新区域重掷，区域内的进度清零，跨区域的东西留下。
##
## 返回 false 表示这个区域还没有地图与内容档案——本局保持原样，绝不拿春之境的
## 骨架冒充。夏之境接进来时这里不需要改，`RealmContent` 加一份档案即可。
func travel_to_region(next_region_id: StringName) -> bool:
	# 同一区域也放行：那等于把这张图重掷一次，调用方不必先判断自己在哪里。
	if not RealmContent.is_implemented(next_region_id):
		return false
	var previous := region_id
	region_id = next_region_id
	_build_map()
	if map == null:
		# 档案说实现、出图却失败：退回原区域，宁可让这一局停在原地。
		region_id = previous
		_build_map()
		return false
	# 下面这些要么引用旧图的节点，要么属于"这一季"而不是"这一局"：定轨链、待处理
	# 事件/结算、这家店的货架（`enter_shop()` 只在 shop 为 null 时开新店，留着它
	# 新区域就会沿用旧货架，连卖的还是旧区域那味露），以及 §1.6 的"每区域一次"续行。
	route_plan = SpringRoutePlan.create(route_plan != null and route_plan.hard_mode)
	pending_event = {}
	pending_battle_settlement = {}
	revive_prompt = false
	shop = null
	shop_price_multiplier = 1.0
	shop_price_notes.clear()
	revive_used = false
	return true


## 展示用的区域名。界面只读这个，不再各自写死 "春之境"。
func region_name() -> String:
	return SpringRegionProgression.display_name_for(region_id)


## Generates the graph and fills it. Split out because `from_dict` must rebuild
## exactly the same map without going through a fresh-run path.
func _build_map() -> void:
	map = GeneratorScript.generate(seed_value, region_id)
	if map == null:
		# 未实现的区域会走到这里；调用方本该先问 `RealmContent.is_implemented()`，
		# 这里再挡一次，避免留下一个"能开局但地图是空的"的局。
		push_error("SpringRun: no map for region '%s'" % String(region_id))
		return
	ContentScript.fill(map, seed_value, region_id)
	current_node = &""
	visited = []
	completed = {}
	finished = false
	finish_reason = ""
	hidden_revealed = false
	hidden_node_id = &""
	var hidden: Array = map.places_of(SpringPlace.Kind.HIDDEN)
	if not hidden.is_empty():
		hidden_node_id = hidden[0].id


# --- movement (§1.2) ---------------------------------------------------------

func node_here() -> SpringPlace:
	if current_node == &"" or map == null:
		return null
	return map.node(current_node)


func layer_here() -> int:
	if map == null or current_node == &"":
		return -1
	return map.layer_of(current_node)


## The nodes the player may step onto right now. Before the first move that is
## the entry layer; afterwards it is the next layer's neighbours. A hidden node
## stays out of the list until a reveal has been earned (§1.7).
func available_next() -> Array[StringName]:
	var found: Array[StringName] = []
	if map == null or finished:
		return found
	var candidates: Array = map.entry_nodes() if current_node == &"" else map.next_of(current_node)
	for entry in candidates:
		var node: SpringPlace = entry if entry is SpringPlace else map.node(entry)
		if node == null:
			continue
		if node.kind == SpringPlace.Kind.HIDDEN and not hidden_revealed:
			continue
		found.append(node.id)
	return found


## Legal steps. Hard mode overrides everything else here: a run that is still
## picking its route refuses every step (you commit first), and a locked run
## accepts only the next stop on the chain. Enforcing it in the model is what
## makes the lock real - a stale button, a stray click or a future auto-march
## rewrite cannot walk off the route.
func can_enter(node_id: StringName) -> bool:
	if route_plan != null:
		if route_plan.is_planning():
			return false
		if route_plan.is_locked_active():
			# The chain says where, `available_next()` says whether the step is
			# legal at all. Comparing ids alone let a chain name a node the graph
			# has no edge to, and walked an unrevealed hidden node if one ever got
			# into a chain - both are refused here instead of by the screen.
			return node_id == route_plan.next_waypoint() and available_next().has(node_id)
	return available_next().has(node_id)


## Moves one layer forward. Atomic: either the step happens or nothing changes.
## Deliberately does not require the previous node to be finished - leaving a
## shop or an unresolved overlay is the flow's business, not the map's.
func enter_node(node_id: StringName) -> bool:
	if not can_enter(node_id):
		return false
	current_node = node_id
	visited.append(node_id)
	return true


func is_completed(node_id: StringName) -> bool:
	return completed.has(node_id)


## Called after a one-shot node resolves. The boss ends the run (§1.2).
func complete_node(node_id: StringName) -> void:
	if node_id == &"":
		return
	completed[node_id] = true
	var node: SpringPlace = map.node(node_id) if map != null else null
	if node != null and has_collectible(&"col_route_ledger") and node.kind in [SpringPlace.Kind.EVENT, SpringPlace.Kind.HIDDEN, SpringPlace.Kind.REST]:
		var ledger_key: String = "route_ledger_%s_layer_%d" % [String(region_id), node.layer]
		if not bool(collectible_state.get(ledger_key, false)):
			collectible_state[ledger_key] = true
			add_coins(35)
	if node != null and node.kind == SpringPlace.Kind.BOSS:
		finish_run("cleared")


func complete_here() -> void:
	complete_node(current_node)


## §8.2: the remaining route is discarded, never carried forward.
##
## Deliberately not guarded on `finished`: the last reason wins, which is what
## the old exploration state did and what the end-panel tests expect. A defeat
## that arrives after a clear must be able to say "defeat" rather than silently
## keeping the earlier verdict.
func finish_run(reason: String) -> void:
	finished = true
	finish_reason = reason


## "第 3 / 10 层" for the HUD, or the entry label before the first move.
func progress_label() -> String:
	if map == null:
		return ""
	if current_node == &"":
		return "入口 · 共 %d 层" % map.layer_count()
	return "第 %d / %d 层" % [layer_here() + 1, map.layer_count()]


func title_of(place: SpringPlace) -> String:
	if place == null:
		return ""
	return place.title_zh


# --- hidden node (§1.7) ------------------------------------------------------

## Reveals the map's hidden node. Returns false when there is nothing left to
## reveal, which is what the caller turns into "地图上已经没有能藏东西的地方了".
func reveal_hidden() -> bool:
	if hidden_revealed or hidden_node_id == &"":
		return false
	hidden_revealed = true
	return true


# --- resources (§5) ----------------------------------------------------------

## 四时花露的规则在 spring_run_dew.gd：四种共享上限、集齐四味才能进终章。
func dew_total() -> int: return DewRulesScript.total(self)
func add_dew(kind: String, amount: int) -> bool:
	var had_kind: bool = int(dew.get(kind, 0)) > 0
	if not DewRulesScript.add(self, kind, amount):
		return false
	if not had_kind and has_collectible(&"col_four_season_thread"):
		var key: String = "four_season_thread_%s" % kind
		if not bool(collectible_state.get(key, false)):
			collectible_state[key] = true
			SpringVitality.heal_team_fraction_capped(self, 0.04, 90)
	return true
func has_all_four_dew() -> bool: return DewRulesScript.has_all_four(self)
func missing_dew_kinds() -> Array[String]: return DewRulesScript.missing_kinds(self)


## §5.4: when the storage is full the player must be told, never silently
## dropped. Returning false is that signal.
func effective_dew_cap() -> int:
	return CollectibleRulesScript.effective_dew_cap(self)


func add_coins(amount: int) -> void:
	coins = maxi(0, coins + amount)


func spend_coins(amount: int) -> bool:
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	return true


func add_supplies(amount: int) -> void:
	supplies = maxi(0, supplies + amount)


func spend_supplies(amount: int) -> bool:
	if amount < 0 or supplies < amount:
		return false
	supplies -= amount
	return true


## 残页的规则在 spring_run_pages.gd：基础上限 + 藏品加成，进包夹在上限内。
func effective_page_cap() -> int: return PageScript.effective_cap(self)
func add_memory_pages(amount: int) -> void: PageScript.add(self, amount)


## 花掉记忆残页。原子：不够就一分不动，调用方拿返回值决定要不要继续。
func spend_memory_pages(amount: int) -> bool: return PageScript.spend(self, amount)


## 永久属性加成的总和。原「遗物」并入藏品后，这里就是唯一的求和入口——
## 不再有独立的 relics 数组，也就不会出现"同一件东西记在两个地方"。
func stat_bonus(stat: String) -> int:
	var total: int = 0
	for collectible_id in collectibles:
		total += CollectibleCatalogScript.stat_amount(collectible_id, stat)
	return total


## 随机一件尚未拥有的永久强化藏品（原「随机遗物」）。
func grant_random_stat(rng: RandomNumberGenerator) -> StringName:
	return CollectibleRulesScript.grant_random_stat(self, rng)


# --- hero vitals (§11.2) -----------------------------------------------------

func effective_max_health() -> int:
	return SpringVitality.effective_maximum(self)


## Returns how much was actually restored, so the caller can say "回复 37 点"
## instead of promising a number the cap ate.
func heal_hero(amount: int) -> int:
	if amount <= 0:
		return 0
	sync_lead_vitals()
	var before: int = hero_health
	hero_health = mini(effective_max_health(), hero_health + amount)
	sync_lead_vitals(true)
	return hero_health - before


## §10.1: an event may hurt, but it may not end the run by itself - the floor is
## one point, and losing the last point stays a battle's job.
func damage_hero(amount: int) -> int:
	if amount <= 0:
		return 0
	sync_lead_vitals()
	var before: int = hero_health
	if before <= 0: return 0
	hero_health = maxi(1, hero_health - amount)
	sync_lead_vitals()
	return before - hero_health


## Heals the lead and every reserve. A rest node that only topped up the lead
## would quietly strand the rest of the party at the health they entered with.
func heal_fraction(fraction: float) -> int:
	if fraction <= 0.0:
		return 0
	sync_lead_vitals()
	var before: int = hero_health
	hero_health = mini(effective_max_health(), hero_health + int(round(float(effective_max_health()) * fraction)))
	sync_lead_vitals(true)
	return (hero_health - before) + SpringVitality.heal_reserves(self, 0, fraction)


func add_bonus_max_health(amount: int) -> void:
	SpringVitality.change_bonus(self, amount)


## CONTRACT: _test_map_vitals_enter_the_next_fight
func sync_lead_vitals(allow_revive: bool = false) -> void:
	SpringVitality.sync(self, allow_revive)


# --- collectibles (§6.1) -----------------------------------------------------

func has_collectible(collectible_id: StringName) -> bool:
	return CollectibleRulesScript.has_collectible(self, collectible_id)


func grant_collectible(collectible_id: StringName) -> bool:
	return CollectibleRulesScript.grant_collectible(self, collectible_id)


func grant_random_collectible(rng: RandomNumberGenerator, source: String = "event") -> StringName:
	return CollectibleRulesScript.grant_random_collectible(self, rng, source)


func consume_collectible() -> StringName:
	return CollectibleRulesScript.consume_collectible(self)


func collectible_name(collectible_id: StringName) -> String:
	return CollectibleRulesScript.collectible_name(collectible_id)


func apply_collectible_effect(collectible_id: StringName) -> Dictionary:
	return CollectibleRulesScript.apply_collectible_effect(self, collectible_id)


# --- 道具栏 ------------------------------------------------------------------

## 规则在 spring_item_rules.gd：有上限、不堆叠、满了由玩家决定丢哪件。这一组只碰
## `items`，留在这里会让本文件继续往 600 行上限上撞。
func item_count() -> int: return ItemRulesScript.item_count(self)
func can_carry_item() -> bool: return ItemRulesScript.can_carry_item(self)
func has_item(item_id: StringName) -> bool: return ItemRulesScript.has_item(self, item_id)
func add_item(item_id: StringName) -> bool: return ItemRulesScript.add_item(self, item_id)
func drop_item(item_id: StringName) -> bool: return ItemRulesScript.drop_item(self, item_id)
func replace_item(drop_id: StringName, gain_id: StringName) -> bool: return ItemRulesScript.replace_item(self, drop_id, gain_id)
func use_item(item_id: StringName) -> Dictionary: return ItemRulesScript.use_item(self, item_id)


## What to tell the player when a collectible arrives: the applied effect's own
## words for a passive, "kept in the bag" for an active. Lives in the rules
## module so the map, the shop and the battle bridge cannot describe the same
## acquisition three different ways.
func collectible_acquisition_note(collectible_id: StringName) -> String:
	return CollectibleRulesScript.collectible_acquisition_note(self, collectible_id)


# --- battle carry (§11.2) ----------------------------------------------------

## 逻辑在 spring_run_carry.gd：出发时的背包快照与回来时的写回规则，连那条
## "不要自己再造一个 payload" 的约束一起搬了过去。
func battle_backpack() -> Array: return CarryScript.backpack(self)
func add_battle_item(item: Dictionary) -> void: CarryScript.add_item(self, item)
func remove_battle_item(index: int) -> bool: return CarryScript.remove_item(self, index)
func apply_battle_payload(payload: Dictionary) -> void: CarryScript.apply_payload(self, payload)



# --- shop (§7.3) -------------------------------------------------------------

func apply_shop_price_modifier(multiplier: float, note: String = "") -> void:
	if multiplier <= 0.0:
		return
	shop_price_multiplier *= multiplier
	if not note.is_empty():
		shop_price_notes.append(note)


## Rolls stock on first arrival and reuses it afterwards (§7.2). The price
## modifier is consumed here - it prices this shop and no other.
##
## The seed folds in the node the party stands on, so two shops on one map do
## not stock the same shelf (4.2 asks for independent stock).
func enter_shop() -> SpringShop:
	if shop == null:
		shop = SpringShop.create(seed_value + _node_salt(), shop_price_multiplier,
			SpringVitality.active_roster(self), shop_price_notes, self)
		shop_price_multiplier = 1.0
		shop_price_notes.clear()
	return shop


## A stable small integer per node, so the same node always stocks the same
## shelf across a reload.
func _node_salt() -> int:
	if current_node == &"" or map == null:
		return 0
	return map.layer_of(current_node) * 131 + map.node(current_node).slot * 17


## Called when the player walks away: the shop object (and its stock, purchase
## records and used services) is kept for the next visit, only the pending price
## effect is dropped.
func leave_shop() -> void:
	shop_price_multiplier = 1.0
	shop_price_notes.clear()


# --- persistence (§16.2) -----------------------------------------------------
##
## The image itself lives in spring_run_save.gd; this file only forwards. The
## split keeps "how a run is played" and "how a run is stored" from growing into
## each other, and keeps both modules inside the line budget.

func to_dict() -> Dictionary:
	return SpringRunSave.image(self)


static func from_dict(data: Dictionary) -> SpringRun:
	return SpringRunSave.restore(data)


func save_to_file(path: String) -> bool:
	var image := to_dict()
	var error := SpringSaveValidation.invalid_field(image)
	if not error.is_empty():
		push_warning("SpringRun.save_to_file: invalid field " + error)
		return false
	return SaveFile.write_json(path, image)


static func load_from_file(path: String) -> SpringRun:
	last_load_error = ""
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		last_load_error = "存档无法解析。"
		return null
	return from_dict(parsed)
