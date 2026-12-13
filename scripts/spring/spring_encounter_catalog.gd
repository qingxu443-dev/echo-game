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

## 冬之境：独立冬季普通敌人阵容（霜枪哨兵 / 雪鸮猎手 / 冰川重卫 / 寒灯灵），
## 围绕护盾阵线与冰棱地形展开 9 场常规编成（保留 W005 供雪里的钟事件调用）。
const WINTER_ENCOUNTERS := {
	"W001": {"title": "初雪", "difficulty": DIFFICULTY_EASY, "roster": ["winter_frost_lancer", "winter_glacier_guard"]},
	"W002": {"title": "冻土哨兵", "difficulty": DIFFICULTY_NORMAL, "roster": ["winter_glacier_guard", "winter_frost_lancer", "winter_snow_owl"]},
	"W003": {"title": "雪线伏击", "difficulty": DIFFICULTY_NORMAL, "roster": ["winter_snow_owl", "winter_snow_owl", "winter_frost_lancer"]},
	"W004": {"title": "寒刃突袭", "difficulty": DIFFICULTY_NORMAL, "roster": ["winter_frost_lancer", "winter_frost_lancer", "winter_rime_wisp"]},
	"W005": {"title": "长夜守望", "difficulty": DIFFICULTY_HARD, "roster": ["winter_glacier_guard", "winter_rime_wisp", "winter_snow_owl"]},
	"W006": {"title": "雪原寒影", "difficulty": DIFFICULTY_HARD, "roster": ["winter_frost_lancer", "winter_glacier_guard", "winter_rime_wisp"]},
	"W007": {"title": "霜夜围猎", "difficulty": DIFFICULTY_HARD, "roster": ["winter_frost_lancer", "winter_frost_lancer", "winter_snow_owl", "winter_rime_wisp"]},
	"W008": {"title": "尽头之墙", "difficulty": DIFFICULTY_HARD, "roster": ["winter_glacier_guard", "winter_glacier_guard", "winter_rime_wisp", "winter_snow_owl"]},
	"W009": {"title": "凛冬极夜", "difficulty": DIFFICULTY_HARD, "roster": ["winter_frost_lancer", "winter_snow_owl", "winter_glacier_guard", "winter_rime_wisp"]},
}

## 终焉之境：第五区域 6 层高密度遭遇池（残响哨卫 / 纪年织者与四季回响随行）。
const FINALE_ENCOUNTERS := {
	"F001": {"title": "终庭前哨", "difficulty": DIFFICULTY_NORMAL, "roster": ["finale_echo_sentinel", "finale_chronicle_weaver"]},
	"F002": {"title": "断时回廊", "difficulty": DIFFICULTY_NORMAL, "roster": ["finale_echo_sentinel", "finale_echo_sentinel", "finale_chronicle_weaver"]},
	"F003": {"title": "四时叠影", "difficulty": DIFFICULTY_HARD, "roster": ["finale_chronicle_weaver", "finale_chronicle_weaver", "finale_echo_sentinel"]},
	"F004": {"title": "驻春庭卫", "difficulty": DIFFICULTY_HARD, "roster": ["finale_echo_sentinel", "finale_chronicle_weaver", "winter_glacier_guard"]},
	"F005": {"title": "霜樱交响", "difficulty": DIFFICULTY_HARD, "roster": ["finale_echo_sentinel", "finale_chronicle_weaver", "autumn_frost_moth", "winter_snow_owl"]},
	"F006": {"title": "永昼终阶", "difficulty": DIFFICULTY_HARD, "roster": ["finale_echo_sentinel", "finale_echo_sentinel", "finale_chronicle_weaver", "finale_chronicle_weaver"]},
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
const SEASONAL_ENCOUNTERS: Array = [SUMMER_ENCOUNTERS, AUTUMN_ENCOUNTERS, WINTER_ENCOUNTERS, FINALE_ENCOUNTERS]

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

const WINTER_ELITES := {
	"E-W001": {
		"title": "冰关誓卫",
		"roster": ["winter_elite_glacier_knight", "winter_frost_lancer", "winter_snow_owl"],
		"hint": "冰原誓卫突进蓄刺可被打断；先避开正交冰枪与雪鸮交错线。",
	},
	"E-W002": {
		"title": "风雪圣咏",
		"roster": ["winter_elite_blizzard_cantor", "winter_glacier_guard", "winter_frost_lancer"],
		"hint": "暴雪咏者五格十字铺开冰棱并自套护盾，斜向对角格是安全空档。",
	},
	"E-W003": {
		"title": "极夜追猎",
		"roster": ["winter_elite_frost_hound", "winter_frost_lancer", "winter_snow_owl"],
		"hint": "霜脊猎犬三格高机动扑猎，注意用掩体与站位切断追击轴。",
	},
	"E-W004": {
		"title": "双盾冰墙",
		"roster": ["winter_elite_glacier_knight", "winter_glacier_guard", "winter_rime_wisp"],
		"hint": "冰川重卫会替普通同伴套盾，优先打断冰原誓卫再逐个破阵。",
	},
	"E-W005": {
		"title": "寒灯雪暴",
		"roster": ["winter_elite_blizzard_cantor", "winter_rime_wisp", "winter_snow_owl"],
		"hint": "远程冰棱覆盖密集，还可把敌人击退撞上冰棱触发碎冰破防。",
	},
	"E-W006": {
		"title": "霜脊围城",
		"roster": ["winter_elite_frost_hound", "winter_glacier_guard", "winter_frost_lancer"],
		"hint": "前排硬盾配合高速侧袭，集火清理猎犬可稳住后排空间。",
	},
}

const WINTER_BOSSES := {
	"boss_winter_glacier_warden": {
		"title": "永冻守门人",
		"roster": ["boss_winter_glacier_warden", "winter_glacier_guard", "winter_snow_owl"],
		"hint": "两座结界节点强化首领防御；永冻裁断沿正交长轴扫击且可被打断。",
		"ward_nodes": 2,
	},
	"boss_winter_white_eclipse": {
		"title": "白蚀雪主",
		"roster": ["boss_winter_white_eclipse", "winter_rime_wisp", "winter_snow_owl"],
		"hint": "二阶段起白蚀风暴扩张为 3x3 暴雪冰棱区，保留位移技能及时脱出。",
	},
	"boss_winter_silent_hearth": {
		"title": "寂炉守夜人",
		"roster": ["boss_winter_silent_hearth", "winter_frost_lancer", "winter_glacier_guard"],
		"hint": "寂炉寒焰沿对角线封锁且可被打断；转阶段会逐步封锁正交邻格。",
	},
}

const WINTER_BOSS_ROTATION: Array[String] = [
	"boss_winter_glacier_warden", "boss_winter_white_eclipse", "boss_winter_silent_hearth"
]

const FINALE_ELITES := {
	"E-F001": {
		"title": "四时法庭",
		"roster": ["finale_elite_season_arbiter", "finale_echo_sentinel", "finale_chronicle_weaver"],
		"hint": "四季裁断者五格十字蓄势可被打断；先打断裁断再清理织者。",
	},
	"E-F002": {
		"title": "回响双壁",
		"roster": ["finale_elite_season_arbiter", "winter_glacier_guard", "finale_chronicle_weaver"],
		"hint": "冰壁护盾与裁断护盾交叠，善用碎冰破防与打断拆解防线。",
	},
}

const FINALE_BOSSES := {
	"boss_finale_unending_spring": {
		"title": "未尽之春 · 时停之核",
		"roster": ["boss_finale_unending_spring", "finale_echo_sentinel", "finale_chronicle_weaver"],
		"hint": "两座结界节点守护核心；三阶段未尽回响依次演化残春、霜痕与冰棱且可被打断。",
		"ward_nodes": 2,
	},
}

const FINALE_BOSS_ROTATION: Array[String] = [
	"boss_finale_unending_spring"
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

const RANGED_ACTIONS: Array[String] = ["light_shot", "aimed_shot", "echo_bolt", "rot_curse", "mycelium_link", "rotbloom_mend", "thousand_gaze", "root_spread", "reversed_sun", "gale_feather", "frost_dust", "amber_toll", "wither_herding", "scale_verdict", "crimson_gale", "snow_bolt", "rime_lantern_burst", "blizzard_hymn", "whiteout_storm", "season_weave", "arbiter_decree", "unending_spring_chorus"]


static func has_encounter(encounter_id: StringName) -> bool:
	return not _entry(encounter_id).is_empty()


static func status_of(encounter_id: StringName) -> String:
	var key := String(encounter_id)
	if SPECIAL_ENCOUNTERS.has(key) or SUMMER_ELITES.has(key) or AUTUMN_ELITES.has(key) or WINTER_ELITES.has(key) or FINALE_ELITES.has(key):
		return "elite"
	if ENCOUNTERS.has(key) or not _seasonal_entry(key).is_empty():
		return "battle"
	if ELITES.has(key):
		return "elite"
	if BOSSES.has(key) or SUMMER_BOSSES.has(key) or AUTUMN_BOSSES.has(key) or WINTER_BOSSES.has(key) or FINALE_BOSSES.has(key):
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
	return ELITES.has(key) or BOSSES.has(key) or SUMMER_ELITES.has(key) or SUMMER_BOSSES.has(key) or AUTUMN_ELITES.has(key) or AUTUMN_BOSSES.has(key) or WINTER_ELITES.has(key) or WINTER_BOSSES.has(key) or FINALE_ELITES.has(key) or FINALE_BOSSES.has(key) or SPECIAL_ENCOUNTERS.has(key)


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
	if WINTER_ELITES.has(key):
		return WINTER_ELITES[key]
	if FINALE_ELITES.has(key):
		return FINALE_ELITES[key]
	if BOSSES.has(key):
		return BOSSES[key]
	if SUMMER_BOSSES.has(key):
		return SUMMER_BOSSES[key]
	if AUTUMN_BOSSES.has(key):
		return AUTUMN_BOSSES[key]
	if WINTER_BOSSES.has(key):
		return WINTER_BOSSES[key]
	if FINALE_BOSSES.has(key):
		return FINALE_BOSSES[key]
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
	elif SUMMER_BOSSES.has(String(encounter_id)) or AUTUMN_BOSSES.has(String(encounter_id)) or WINTER_BOSSES.has(String(encounter_id)) or FINALE_BOSSES.has(String(encounter_id)):
		# Seasonal 3x3 bosses anchor at (3, 3); two escorts hold the flanks.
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
	if SPECIAL_ENCOUNTERS.has(String(encounter_id)) or SUMMER_BOSSES.has(String(encounter_id)) or AUTUMN_BOSSES.has(String(encounter_id)) or WINTER_BOSSES.has(String(encounter_id)) or FINALE_BOSSES.has(String(encounter_id)):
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
	if AUTUMN_ENCOUNTERS.has(key):
		return "秋霜落野，善用打断与双刃霜痕反制敌阵。"
	if WINTER_ENCOUNTERS.has(key):
		return "凛冬压境，善用护盾与碎冰破防瓦解重甲阵线。"
	if FINALE_ENCOUNTERS.has(key):
		return "四时回响每回合轮转加持，读准时序直击终庭。"
	if ELITES.has(key) or SUMMER_ELITES.has(key) or AUTUMN_ELITES.has(key) or WINTER_ELITES.has(key) or FINALE_ELITES.has(key):
		return "精英带队：先拆掉随行的小兵，还是直接压精英，由你决定。"
	if BOSSES.has(key) or SUMMER_BOSSES.has(key) or AUTUMN_BOSSES.has(key) or WINTER_BOSSES.has(key) or FINALE_BOSSES.has(key):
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
	for key in AUTUMN_ENCOUNTERS.keys():
		ids.append(String(key))
	for key in AUTUMN_ELITES.keys():
		ids.append(String(key))
	for key in AUTUMN_BOSSES.keys():
		ids.append(String(key))
	for key in WINTER_ENCOUNTERS.keys():
		ids.append(String(key))
	for key in WINTER_ELITES.keys():
		ids.append(String(key))
	for key in WINTER_BOSSES.keys():
		ids.append(String(key))
	for key in FINALE_ENCOUNTERS.keys():
		ids.append(String(key))
	for key in FINALE_ELITES.keys():
		ids.append(String(key))
	for key in FINALE_BOSSES.keys():
		ids.append(String(key))
	for key in SPECIAL_ENCOUNTERS.keys():
		ids.append(String(key))
	return ids
