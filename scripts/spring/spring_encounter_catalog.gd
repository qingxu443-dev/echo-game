class_name SpringEncounterCatalog
extends RefCounted

## The twenty 春之境 fights (设计汇总 2026-11-26 §13, §14, §15) and the
## turnkey conversion from "a place on the map" to a battle the existing
## controller can start.
##
## Rosters, ids, names and difficulty labels are the document's data. What the
## document does not give is a battlefield for each fight - §13 only says the
## config is drawn from a pool and dropped onto "地图合法预设位置". So the board
## is built here from one shared geometric rule (hero at the south edge, ranged
## enemies on the back rank, melee in front, two obstacles on the flanks) and is
## deterministic per encounter id: the same fight always looks the same, which is
## what lets a save resume mid-run without re-rolling anything.
##
## Deliberately NOT here: the battlefield *shapes* of the elites' signature
## skills (§14) - the interruptible wind-up, the delayed mark, the 3-step dash,
## the defense debuff. Those are four mechanics the battle layer still lacks, so
## those four sheets borrow charged_strike or a straight shot and their numbers
## are pinned in `skill_damage`. Everything the battle layer CAN express is
## wired: every elite and boss carries `pursuit`, 古木壁垒 wards, 樱庭震荡 is the
## document's three tiles, and all three bosses carry their own signature
## (樱落领域 + 凋零, 春之结界 + 结界守护, 春痕绽放 + 残春). The rest is recorded as
## debt in PROJECT_STATUS.md rather than faked with numbers that do nothing.

const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")

const DIFFICULTY_EASY: String = "简单"
const DIFFICULTY_NORMAL: String = "普通"
const DIFFICULTY_HARD: String = "较高"

const MUSHROOM_SECRET_ENCOUNTER: StringName = &"MUSHROOM_SECRET"
const SPECIAL_ENCOUNTERS := {
	"MUSHROOM_SECRET": {
		"title": "蘑林秘境 · 天才少蘑",
		"difficulty": DIFFICULTY_HARD,
		"roster": ["mushroom_boss", "mushroom_spore"],
		"hint": "天才少蘑固定占据中央 3×3 区域。先处理孢子，或趁它成长前集中火力击倒它。",
	},
}

## §13 table. `roster` lists archetype ids, one entry per enemy on the board.
const ENCOUNTERS := {
	"B001": {"title": "林间巡逻", "difficulty": DIFFICULTY_EASY, "roster": ["petal_warrior", "petal_warrior"]},
	"B002": {"title": "花径伏击", "difficulty": DIFFICULTY_EASY, "roster": ["petal_archer", "petal_archer", "petal_warrior"]},
	"B003": {"title": "古道守卫", "difficulty": DIFFICULTY_EASY, "roster": ["withered_guard", "petal_warrior", "petal_warrior"]},
	"B004": {"title": "花影追猎", "difficulty": DIFFICULTY_NORMAL, "roster": ["wind_ranger", "wind_ranger", "petal_warrior"]},
	"B005": {"title": "春蚀低语", "difficulty": DIFFICULTY_NORMAL, "roster": ["spring_blight", "petal_warrior", "petal_warrior"]},
	"B006": {"title": "枯木阵线", "difficulty": DIFFICULTY_NORMAL, "roster": ["withered_guard", "withered_guard", "petal_archer"]},
	"B007": {"title": "逐风围猎", "difficulty": DIFFICULTY_NORMAL, "roster": ["wind_ranger", "petal_archer", "petal_archer", "petal_warrior"]},
	"B008": {"title": "无声花阵", "difficulty": DIFFICULTY_NORMAL, "roster": ["spring_blight", "withered_guard", "petal_archer", "petal_warrior"]},
	"B009": {"title": "樱落之前", "difficulty": DIFFICULTY_HARD, "roster": ["petal_warrior", "petal_warrior", "petal_archer", "wind_ranger"]},
	"B010": {"title": "永春守望", "difficulty": DIFFICULTY_HARD, "roster": ["spring_blight", "withered_guard", "petal_warrior", "petal_archer", "wind_ranger"]},
	"B011": {"title": "双翼夹击", "difficulty": DIFFICULTY_NORMAL, "roster": ["petal_archer", "petal_archer", "wind_ranger", "petal_warrior"]},
	"B012": {"title": "守望者的阵地", "difficulty": DIFFICULTY_NORMAL, "roster": ["withered_guard", "spring_blight", "petal_warrior", "petal_warrior", "petal_archer"]},
}

## 夏之境：日头、蝉声与骤雨。比春之境更密（十日最长），前排多是快单位，
## 后排点射成对出现——夏天不缺人，缺的是喘气的空档。
const SUMMER_ENCOUNTERS := {
	"S001": {"title": "蝉声初起", "difficulty": DIFFICULTY_EASY, "roster": ["summer_cicada", "summer_mantis"]},
	"S002": {"title": "旱地行者", "difficulty": DIFFICULTY_NORMAL, "roster": ["summer_mantis", "summer_mantis", "summer_shellback"]},
	"S003": {"title": "烈日哨岗", "difficulty": DIFFICULTY_NORMAL, "roster": ["summer_sunbee", "summer_mantis", "summer_mantis"]},
	"S004": {"title": "雷雨低鸣", "difficulty": DIFFICULTY_NORMAL, "roster": ["summer_cicada", "summer_cicada", "summer_sunbee"]},
	"S005": {"title": "热风猎队", "difficulty": DIFFICULTY_NORMAL, "roster": ["summer_mantis", "summer_sunbee", "summer_sunbee"]},
	"S006": {"title": "焦土守卫", "difficulty": DIFFICULTY_HARD, "roster": ["summer_shellback", "summer_cicada", "summer_mantis"]},
	"S007": {"title": "正午围猎", "difficulty": DIFFICULTY_HARD, "roster": ["summer_sunbee", "summer_mantis", "summer_mantis", "summer_cicada"]},
	"S008": {"title": "蝉蜕之阵", "difficulty": DIFFICULTY_HARD, "roster": ["summer_shellback", "summer_cicada", "summer_cicada"]},
	"S009": {"title": "长夏无尽", "difficulty": DIFFICULTY_HARD, "roster": ["summer_mantis", "summer_cicada", "summer_shellback", "summer_sunbee"]},
}

## 秋之境（Phase 1）：独立秋季普通敌人阵容（霜镰收割者 / 落风鸮 / 枯壳守卫 / 霜尘蛾），
## 不复用春/夏敌人；保持三档难度带与 9 场常规编成。
const AUTUMN_ENCOUNTERS := {
	"A001": {"title": "初霜", "difficulty": DIFFICULTY_EASY, "roster": ["autumn_reaper", "autumn_husk_warden"]},
	"A002": {"title": "霜叶行者", "difficulty": DIFFICULTY_NORMAL, "roster": ["autumn_reaper", "autumn_reaper", "autumn_gale_owl"]},
	"A003": {"title": "枯枝哨卫", "difficulty": DIFFICULTY_NORMAL, "roster": ["autumn_husk_warden", "autumn_gale_owl", "autumn_frost_moth"]},
	"A004": {"title": "落果之阵", "difficulty": DIFFICULTY_NORMAL, "roster": ["autumn_frost_moth", "autumn_reaper", "autumn_husk_warden"]},
	"A005": {"title": "晚照猎队", "difficulty": DIFFICULTY_NORMAL, "roster": ["autumn_gale_owl", "autumn_gale_owl", "autumn_reaper"]},
	"A006": {"title": "秋实守卫", "difficulty": DIFFICULTY_HARD, "roster": ["autumn_husk_warden", "autumn_husk_warden", "autumn_frost_moth"]},
	"A007": {"title": "霜刃巡行", "difficulty": DIFFICULTY_HARD, "roster": ["autumn_reaper", "autumn_reaper", "autumn_gale_owl", "autumn_frost_moth"]},
	"A008": {"title": "霜尘低语", "difficulty": DIFFICULTY_HARD, "roster": ["autumn_frost_moth", "autumn_frost_moth", "autumn_husk_warden", "autumn_gale_owl"]},
	"A009": {"title": "满山红叶", "difficulty": DIFFICULTY_HARD, "roster": ["autumn_reaper", "autumn_gale_owl", "autumn_husk_warden", "autumn_frost_moth"]},
}

## 冬之境：四季里最硬的一池，古木壁垒与风刃开始成群出现。
const WINTER_ENCOUNTERS := {
	"W001": {"title": "初雪", "difficulty": DIFFICULTY_EASY, "roster": ["petal_archer", "petal_warrior", "withered_guard"]},
	"W002": {"title": "冻土哨兵", "difficulty": DIFFICULTY_NORMAL, "roster": ["ancient_bulwark", "petal_warrior", "petal_archer"]},
	"W003": {"title": "雪线伏击", "difficulty": DIFFICULTY_NORMAL, "roster": ["hundred_bloom_sniper", "wind_ranger", "petal_warrior"]},
	"W004": {"title": "寒刃突袭", "difficulty": DIFFICULTY_NORMAL, "roster": ["crimson_sword_guard", "gale_blade", "petal_archer"]},
	"W005": {"title": "长夜守望", "difficulty": DIFFICULTY_HARD, "roster": ["ancient_bulwark", "withered_guard", "spring_blight"]},
	"W006": {"title": "雪原兽影", "difficulty": DIFFICULTY_HARD, "roster": ["sakura_beast", "sakura_beast", "petal_warrior"]},
	"W007": {"title": "霜夜围猎", "difficulty": DIFFICULTY_HARD, "roster": ["gale_blade", "hundred_bloom_sniper", "crimson_sword_guard", "petal_archer"]},
	"W008": {"title": "尽头之墙", "difficulty": DIFFICULTY_HARD, "roster": ["ancient_bulwark", "ancient_bulwark", "rotten_blossom_witch", "petal_warrior"]},
}

const ELITES := {
	"E-B001": {"title": "绯樱巡狩", "roster": ["crimson_sword_guard", "petal_warrior", "petal_warrior", "petal_archer"]},
	"E-B002": {"title": "百花围猎", "roster": ["hundred_bloom_sniper", "wind_ranger", "petal_warrior", "petal_archer"]},
	"E-B003": {"title": "古木壁垒", "roster": ["ancient_bulwark", "rotten_blossom_witch", "withered_guard", "petal_warrior"]},
	"E-B004": {"title": "风樱急袭", "roster": ["gale_blade", "crimson_sword_guard", "petal_archer", "spring_blight"]},
	"E-B005": {"title": "永春镇守", "roster": ["sakura_beast", "rotten_blossom_witch", "withered_guard", "wind_ranger", "petal_archer"]},
}

const SUMMER_ELITES := {
	"E-S001": {"title": "百枝鹿王·根庭", "difficulty": DIFFICULTY_HARD, "roster": ["summer_elite_branch_king", "summer_mantis", "summer_cicada"]},
	"E-S002": {"title": "百枝鹿王·烈冠", "difficulty": DIFFICULTY_HARD, "roster": ["summer_elite_branch_king", "summer_shellback", "summer_sunbee"]},
	"E-S003": {"title": "腐花母株·菌环", "difficulty": DIFFICULTY_HARD, "roster": ["summer_elite_rotbloom_matriarch", "summer_shellback", "summer_cicada"]},
	"E-S004": {"title": "腐花母株·盛腐", "difficulty": DIFFICULTY_HARD, "roster": ["summer_elite_rotbloom_matriarch", "summer_sunbee", "summer_mantis"]},
	"E-S005": {"title": "空蜕之主·蜕影", "difficulty": DIFFICULTY_HARD, "roster": ["summer_elite_hollow_molt", "summer_mantis", "summer_sunbee"]},
	"E-S006": {"title": "空蜕之主·空庭", "difficulty": DIFFICULTY_HARD, "roster": ["summer_elite_hollow_molt", "summer_cicada", "summer_shellback"]},
}

## §15 boss table. Each fight has one boss plus its approved elite/ordinary escort.
## The four core enemy stats are increased by 20% in these encounters only.
const BOSSES := {
	"boss_petalfall": {
		"title": "凋樱剑主",
		"roster": ["boss_petalfall", "crimson_sword_guard", "petal_warrior", "petal_archer", "wind_ranger"],
		"hint": "高机动近战：相邻即斩，别让它贴上来。",
		"enemy_stat_multiplier": 1.2,
	},
	"boss_thousand_boughs": {
		"title": "千枝神将",
		"roster": ["boss_thousand_boughs", "ancient_bulwark", "rotten_blossom_witch", "withered_guard", "spring_blight"],
		"hint": "高防御守阵：两个结界节点各加 80 防御，先拆还是硬打？",
		"ward_nodes": 2,
		"enemy_stat_multiplier": 1.2,
	},
	"boss_spring_echo": {
		"title": "春痕回响",
		"roster": ["boss_spring_echo", "hundred_bloom_sniper", "sakura_beast", "petal_archer", "wind_ranger", "spring_blight"],
		"hint": "远程法术：直线与视线之外才是安全区。",
		"enemy_stat_multiplier": 1.2,
	},
}


## 每个区域自己的普通遭遇表。查询必须遍历全部——`has_encounter()` 曾经只查
## 春之境那一张，于是秋/冬的节点能生成、`prepare()` 却一律返回 false，
## 战斗根本开不了（`_entry()` 同样漏了这两张表）。
const SEASONAL_ENCOUNTERS: Array = [SUMMER_ENCOUNTERS, AUTUMN_ENCOUNTERS, WINTER_ENCOUNTERS]

## 四季轮换的 Boss 名册。新 Boss 要先进 `assets/actors/`（正面、背面、肖像三张），
## 再单独成池——`test_art_assets` 会拒绝没有立绘的敌人，所以这里先只有春之境那三个。
## 夏之境从名册里轮换，秋固定千枝、冬固定春之回声（见各自的档案）。
const BOSS_ROTATION: Array[String] = ["boss_petalfall", "boss_thousand_boughs", "boss_spring_echo"]

const SUMMER_BOSSES := {
	"boss_thousand_eyes_crown": {
		"title": "万目花冠",
		"roster": ["boss_thousand_eyes_crown", "summer_cicada", "summer_sunbee"],
		"hint": "凝视射线会覆盖预告中的整条路径；摧毁眼花节点可削弱后续阶段。",
	},
	"boss_return_to_root": {
		"title": "万物归根",
		"roster": ["boss_return_to_root", "summer_shellback", "summer_cicada"],
		"hint": "生态节点分别强化攻击、防御与恢复；优先决定要切断哪一条循环。",
	},
	"boss_reversed_sun": {
		"title": "逆生之日",
		"roster": ["boss_reversed_sun", "summer_mantis", "summer_sunbee"],
		"hint": "观察逆生层数与蜕变预告，在核心暴露时打断它的循环。",
	},
}
const SUMMER_BOSS_ROTATION: Array[String] = [
	"boss_reversed_sun", "boss_return_to_root", "boss_thousand_eyes_crown"
]

const AUTUMN_ELITES := {
	"E-A001": {
		"title": "霜降巡猎",
		"roster": ["autumn_elite_frost_harvester", "autumn_gale_owl", "autumn_frost_moth"],
		"hint": "霜降收割长蓄势可被打断；先躲开横刈与风矢交错线。",
	},
	"E-A002": {
		"title": "琥珀钟阵",
		"roster": ["autumn_elite_amber_bell", "autumn_husk_warden", "autumn_reaper"],
		"hint": "琥珀晚钟覆盖五格十字并留霜痕，对角格是安全空档。",
	},
	"E-A003": {
		"title": "枯野牧群",
		"roster": ["autumn_elite_wither_shepherd", "autumn_reaper", "autumn_gale_owl"],
		"hint": "凋牧行者直线风道结算后会获护盾，别让收割者趁机贴身。",
	},
	"E-A004": {
		"title": "霜镰合围",
		"roster": ["autumn_elite_frost_harvester", "autumn_husk_warden", "autumn_frost_moth"],
		"hint": "枯壳守卫会替普通同伴上盾，优先打断收割长再逐个拆阵。",
	},
	"E-A005": {
		"title": "晚钟霜雾",
		"roster": ["autumn_elite_amber_bell", "autumn_frost_moth", "autumn_gale_owl"],
		"hint": "远程压迫极强且满地霜痕，多用位移绕开连续霜痕地格。",
	},
	"E-A006": {
		"title": "落风重盾",
		"roster": ["autumn_elite_wither_shepherd", "autumn_husk_warden", "autumn_reaper"],
		"hint": "前后排护盾叠加，优先集火击破护盾薄弱目标。",
	},
}

const AUTUMN_BOSSES := {
	"boss_autumn_reaping_scale": {
		"title": "秋秤裁决者",
		"roster": ["boss_autumn_reaping_scale", "autumn_reaper", "autumn_gale_owl"],
		"hint": "双盘裁决沿正交长轴扫击且可被打断；转阶段会升盾并拉长轴线。",
	},
	"boss_autumn_crimson_canopy": {
		"title": "赤枫穹冠",
		"roster": ["boss_autumn_crimson_canopy", "autumn_frost_moth", "autumn_gale_owl"],
		"hint": "二阶段起赤枫乱流扩张为 3x3 风暴并铺霜痕，留好位移避开中心。",
	},
	"boss_autumn_hollow_granary": {
		"title": "空仓守墓",
		"roster": ["boss_autumn_hollow_granary", "autumn_husk_warden", "autumn_reaper"],
		"hint": "两座结界节点强化防御与盾量；先拆节点再压本体更稳妥。",
		"ward_nodes": 2,
	},
}

const AUTUMN_BOSS_ROTATION: Array[String] = [
	"boss_autumn_reaping_scale", "boss_autumn_crimson_canopy", "boss_autumn_hollow_granary"
]

## Board geometry (§13 leaves it open; one rule serves all twenty fights).
const BOARD_SIZE: Vector2i = Vector2i(8, 8)
const HERO_CELL: Vector2i = Vector2i(3, 6)
## Back rank first: ranged archetypes take these before any melee does.
const BACK_SLOTS: Array[Vector2i] = [
	Vector2i(3, 0), Vector2i(2, 0), Vector2i(4, 0), Vector2i(1, 0), Vector2i(5, 0),
]
const FRONT_SLOTS: Array[Vector2i] = [
	Vector2i(3, 2), Vector2i(2, 2), Vector2i(4, 2), Vector2i(1, 1), Vector2i(5, 1),
]
## Two of these become obstacles, picked by encounter id so a fight is stable.
const OBSTACLE_SLOTS: Array[Vector2i] = [
	Vector2i(0, 4), Vector2i(7, 4), Vector2i(0, 2), Vector2i(7, 2), Vector2i(3, 4), Vector2i(4, 5),
]

const RANGED_ACTIONS: Array[String] = ["light_shot", "aimed_shot", "echo_bolt", "rot_curse", "mycelium_link", "rotbloom_mend", "thousand_gaze", "root_spread", "reversed_sun", "gale_feather", "frost_dust", "amber_toll", "wither_herding", "scale_verdict", "crimson_gale"]


static func has_encounter(encounter_id: StringName) -> bool:
	return not _entry(encounter_id).is_empty()


static func status_of(encounter_id: StringName) -> String:
	var key := String(encounter_id)
	if SPECIAL_ENCOUNTERS.has(key) or SUMMER_ELITES.has(key) or AUTUMN_ELITES.has(key):
		return "elite"
	if ENCOUNTERS.has(key) or not _seasonal_entry(key).is_empty():
		return "battle"
	if ELITES.has(key):
		return "elite"
	if BOSSES.has(key) or SUMMER_BOSSES.has(key) or AUTUMN_BOSSES.has(key):
		return "boss"
	return ""


static func title_of(encounter_id: StringName) -> String:
	var entry: Dictionary = _entry(encounter_id)
	return str(entry.get("title", ""))


static func roster_of(encounter_id: StringName) -> Array[String]:
	var roster: Array[String] = []
	var entry: Dictionary = _entry(encounter_id)
	for archetype in entry.get("roster", []):
		roster.append(str(archetype))
	return roster


static func difficulty_of(encounter_id: StringName) -> String:
	var entry: Dictionary = _entry(encounter_id)
	return str(entry.get("difficulty", ""))


static func is_elite_or_boss(encounter_id: StringName) -> bool:
	var key := String(encounter_id)
	return ELITES.has(key) or BOSSES.has(key) or SUMMER_ELITES.has(key) or SUMMER_BOSSES.has(key) or AUTUMN_ELITES.has(key) or AUTUMN_BOSSES.has(key) or SPECIAL_ENCOUNTERS.has(key)


static func _seasonal_entry(key: String) -> Dictionary:
	for table in SEASONAL_ENCOUNTERS:
		if table.has(key):
			return table[key]
	return {}


static func _entry(encounter_id: StringName) -> Dictionary:
	var key := String(encounter_id)
	if SPECIAL_ENCOUNTERS.has(key):
		return SPECIAL_ENCOUNTERS[key]
	if ENCOUNTERS.has(key):
		return ENCOUNTERS[key]
	var seasonal: Dictionary = _seasonal_entry(key)
	if not seasonal.is_empty():
		return seasonal
	if ELITES.has(key):
		return ELITES[key]
	if SUMMER_ELITES.has(key):
		return SUMMER_ELITES[key]
	if AUTUMN_ELITES.has(key):
		return AUTUMN_ELITES[key]
	if BOSSES.has(key):
		return BOSSES[key]
	if SUMMER_BOSSES.has(key):
		return SUMMER_BOSSES[key]
	if AUTUMN_BOSSES.has(key):
		return AUTUMN_BOSSES[key]
	return {}


## Whether an archetype prefers the back rank. Read from the data, not from a
## hand-kept second list: an archetype whose first action is a ranged one stands
## back, everything else walks forward.
static func prefers_back_rank(archetype_id: String) -> bool:
	var definition: EnemyDefinition = EnemyCatalogScript.get_definition(archetype_id)
	if definition == null:
		return false
	for action in definition.actions:
		if RANGED_ACTIONS.has(String(action)):
			return true
	return false


## Builds the battle the controller will accept. `character_ids` is passed in
## rather than hard-coded so the same fight can be replayed by whichever hero the
## mode currently deploys.
static func build(encounter_id: StringName, character_ids: Array[String] = []) -> EncounterDefinition:
	var entry: Dictionary = _entry(encounter_id)
	if entry.is_empty():
		return null
	var party: Array[String] = character_ids.duplicate()
	if party.size() > 3:
		return null
	var seen_party: Dictionary = {}
	for character_id in party:
		if seen_party.has(character_id) or not CharacterCatalogScript.has_definition(character_id):
			return null
		seen_party[character_id] = true
	var roster: Array[String] = roster_of(encounter_id)
	if roster.is_empty():
		return null

	var slots := _enemy_slots(roster)
	if String(encounter_id) == "S004" and slots.size() >= 2:
		# The second cicada approaches on the left flank and reaches echo-bolt
		# range on turn two without crossing the lead cicada's center route.
		slots[1] = Vector2i(2, 1)
	if String(encounter_id) == "S005":
		# Keep the lead sunbee's vertical mark lane open and give the second bee
		# a two-step approach lane; allied units and cover block real line of sight.
		slots[0] = Vector2i(2, 2)
		slots[2] = Vector2i(4, 0)
	if SPECIAL_ENCOUNTERS.has(String(encounter_id)):
		# The mushroom encounter has a 3x3 boss and one special escort.
		slots.clear()
		slots.append(Vector2i(3, 3))
		slots.append(Vector2i(1, 1))
	elif SUMMER_BOSSES.has(String(encounter_id)):
		# Summer bosses use a 3x3 footprint; two escorts hold the flanks.
		slots.clear()
		slots.append(Vector2i(3, 3))
		slots.append(Vector2i(1, 2))
		slots.append(Vector2i(5, 2))
	if slots.size() != roster.size():
		return null

	var definition := EncounterDefinition.new()
	definition.level_id = encounter_id
	definition.display_name_zh = str(entry["title"])
	definition.tactical_hint_zh = str(entry.get("hint", _default_hint(encounter_id)))
	definition.player_cell = HERO_CELL
	definition.character_ids = party
	definition.ally_cells.clear()
	if party.size() >= 2:
		definition.ally_cells.append(Vector2i(2, 6))
	if party.size() >= 3:
		definition.ally_cells.append(Vector2i(4, 6))
	definition.enemy_archetypes = roster
	for cell in slots:
		definition.enemy_cells.append(cell)
	if SPECIAL_ENCOUNTERS.has(String(encounter_id)) or SUMMER_BOSSES.has(String(encounter_id)):
		definition.obstacles.clear()
	else:
		definition.obstacles = _obstacles_for(encounter_id, slots)
	# Empty chest_items keeps the existing random-loot behaviour. §12 makes the
	# chest's presence probabilistic and leaves the probability open, so nothing
	# here pins a chest count.
	definition.chest_items.clear()
	# §15.2: only 千枝神将 brings the 春之结界 nodes with it.
	definition.ward_nodes = int(entry.get("ward_nodes", 0))
	definition.enemy_stat_multiplier = float(entry.get("enemy_stat_multiplier", 1.0))
	return definition


## Ranged archetypes fill the back rank in roster order, then melee fills the
## front. Deterministic: same roster, same cells, every run.
static func _enemy_slots(roster: Array[String]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var back_cursor: int = 0
	var front_cursor: int = 0
	for archetype in roster:
		if prefers_back_rank(archetype):
			if back_cursor >= BACK_SLOTS.size():
				return result
			result.append(BACK_SLOTS[back_cursor])
			back_cursor += 1
		else:
			if front_cursor >= FRONT_SLOTS.size():
				return []
			result.append(FRONT_SLOTS[front_cursor])
			front_cursor += 1
	return result


## Two obstacles, chosen by the encounter's own id so a resumed fight has the
## same cover, and never on a cell an enemy or the hero occupies.
static func _obstacles_for(encounter_id: StringName, enemy_cells: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if String(encounter_id) in ["S004", "S005"]:
		# S004 teaches a paired cicada pulse and S005 a mark-then-advance pattern.
		# Both need the center firing lane to remain open after the first approach.
		result.append(Vector2i(0, 4))
		result.append(Vector2i(7, 4))
		return result
	var taken: Dictionary = {HERO_CELL: true}
	for cell in enemy_cells:
		taken[cell] = true
	var offset: int = posmod(String(encounter_id).hash(), OBSTACLE_SLOTS.size())
	for step in range(OBSTACLE_SLOTS.size()):
		if result.size() >= 2:
			break
		var cell: Vector2i = OBSTACLE_SLOTS[(offset + step) % OBSTACLE_SLOTS.size()]
		if taken.has(cell):
			continue
		result.append(cell)
		taken[cell] = true
	return result


static func _default_hint(encounter_id: StringName) -> String:
	var key := String(encounter_id)
	if ENCOUNTERS.has(key):
		return "敌人从上风处压来，读准预告再落子。"
	if SUMMER_ENCOUNTERS.has(key):
		return "夏日热浪与骤雨交替来袭，留意敌人的专属行动预告。"
	if ELITES.has(key) or SUMMER_ELITES.has(key):
		return "精英带队：先拆掉随行的小兵，还是直接压精英，由你决定。"
	if BOSSES.has(key) or SUMMER_BOSSES.has(key):
		return "首领在前，这一战决定本局能走多远。"
	return ""


## Every id this catalog knows, in document order. Used by the tests to assert
## the pool is complete and by the map to check a place actually has content.
static func all_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in ENCOUNTERS.keys():
		ids.append(String(key))
	for key in ELITES.keys():
		ids.append(String(key))
	for key in BOSSES.keys():
		ids.append(String(key))
	for key in SUMMER_ENCOUNTERS.keys():
		ids.append(String(key))
	for key in SUMMER_ELITES.keys():
		ids.append(String(key))
	for key in SUMMER_BOSSES.keys():
		ids.append(String(key))
	for key in SPECIAL_ENCOUNTERS.keys():
		ids.append(String(key))
	return ids
