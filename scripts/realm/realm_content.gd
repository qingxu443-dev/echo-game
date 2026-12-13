class_name RealmContent
extends RefCounted

## Per-region content profile. A region owns its layer skeleton, its difficulty
## bands and the pools its encounters and events are drawn from. Everything else -
## the graph rules in `SpringMapGenerator`, the run loop, the battle layer - is
## region-agnostic and reads the profile instead of hardcoded tables.
##
## 四季各有一份档案，每份都带自己的层表、难度带、遭遇池、事件池与 Boss 池。
## 没有档案的区域解析出空 Dictionary——调用方必须当成"不能玩"，绝不能拿春之境
## 的骨架冒充（`is_implemented()` 就是这道门）。
##
## The tables below were lifted out of `spring_map_generator.gd` and
## `spring_map_content.gd` unchanged, including the sort order of every pool:
## the RNG draws from these arrays position by position, so reordering a pool
## would silently rebuild every existing seed's map.

const SPRING: StringName = &"spring"
const SUMMER: StringName = &"summer"
const SUMMER_GUARANTEED_EVENT: String = "mushroom_secret_realm"
const SUMMER_EXCHANGE_EVENT: String = "summer_exchange"
const AUTUMN: StringName = &"autumn"
const AUTUMN_GUARANTEED_EVENT: String = "autumn_frost_granary"
const AUTUMN_EXCHANGE_EVENT: String = "autumn_scale_exchange"
const WINTER: StringName = &"winter"
const WINTER_GUARANTEED_EVENT: String = "winter_glacier_sanctuary"
const WINTER_EXCHANGE_EVENT: String = "winter_hearth_exchange"
## 冬之后的第五区域「终焉之境」。进它需要集齐四时花露，采用 6 层紧凑短地图。
const FINALE: StringName = &"finale"
const FINALE_GUARANTEED_EVENT: String = "finale_season_altar"
const FINALE_EXCHANGE_EVENT: String = "finale_echo_forge"

## 每个区域产自己那一味的露。四时花露因此天然是"走完四季"的凭证，
## 而不是散落在各处的收集品。
const REGION_DEW := {
	"spring": "spring",
	"summer": "summer",
	"autumn": "autumn",
	"winter": "winter",
}
## 露的名字，界面直接用。
const DEW_NAMES := {
	"spring": "春露",
	"summer": "夏辉",
	"autumn": "秋实",
	"winter": "冬霜",
}

const PlaceScript = preload("res://scripts/spring/spring_place.gd")
const EncounterScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EventScript = preload("res://scripts/spring/spring_event_catalog.gd")

const SPRING_LAYER_COUNT: int = 10
const SPRING_HIDDEN_LAYERS: Array = [2, 3, 5, 6]

## Layer skeleton (§2.2 + §2.3): node-count range, mandatory kinds, optional pool.
const SPRING_LAYER_SPEC: Array = [
	{"min": 2, "max": 2, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": []},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.SHOP], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.REST, PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.BATTLE]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.ELITE], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.SHOP], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.ELITE]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.REST], "may": [PlaceScript.Kind.EVENT, PlaceScript.Kind.BATTLE]},
	{"min": 1, "max": 1, "must": [PlaceScript.Kind.BOSS], "may": []},
]

## 夏之境：四季里最长的一程（十日），所以层数不减反增；形状也换了——两家商店
## 换成一家，多出一个精英层。夏天不缺补给点，缺的是能喘气的地方。
const SUMMER_LAYER_COUNT: int = 10
const SUMMER_HIDDEN_LAYERS: Array = [2, 4, 5]
const SUMMER_LAYER_SPEC: Array = [
	{"min": 2, "max": 2, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": []},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.SHOP], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.ELITE], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.REST, PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.ELITE]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.ELITE], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.REST], "may": [PlaceScript.Kind.EVENT, PlaceScript.Kind.BATTLE]},
	{"min": 1, "max": 1, "must": [PlaceScript.Kind.BOSS], "may": []},
]
const SUMMER_BANDS: Array = [
	["简单", "普通"], ["普通"], ["普通"], ["普通", "较高"], ["较高"],
	["普通", "较高"], ["较高"], ["较高"], ["较高"], [],
]

## 秋之境：比春之境短一层（去掉第二家商店），难度带整体上移。
## 骨架仍取自春之境——秋之境自己的事件与遭遇还没写，所以池子复用；但层数、
## 隐藏层、难度带和 Boss 都是它自己的。
const AUTUMN_LAYER_COUNT: int = 9
const AUTUMN_HIDDEN_LAYERS: Array = [2, 3, 5]
const AUTUMN_LAYER_SPEC: Array = [
	{"min": 2, "max": 2, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": []},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.SHOP], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.REST, PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.BATTLE]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.ELITE], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.ELITE]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.REST], "may": [PlaceScript.Kind.EVENT, PlaceScript.Kind.BATTLE]},
	{"min": 1, "max": 1, "must": [PlaceScript.Kind.BOSS], "may": []},
]
const AUTUMN_BANDS: Array = [
	["简单", "普通"], ["普通"], ["普通"], ["普通", "较高"], ["普通", "较高"],
	["较高"], ["较高"], ["较高"], [],
]

## 冬之境：再短一层（也去掉一层战斗），是四季里最紧的一程。
const WINTER_LAYER_COUNT: int = 8
const WINTER_HIDDEN_LAYERS: Array = [1, 3, 4]
const WINTER_LAYER_SPEC: Array = [
	{"min": 2, "max": 2, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": []},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.SHOP], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.REST, PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.ELITE], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.ELITE]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.REST], "may": [PlaceScript.Kind.EVENT, PlaceScript.Kind.BATTLE]},
	{"min": 1, "max": 1, "must": [PlaceScript.Kind.BOSS], "may": []},
]
const WINTER_BANDS: Array = [
	["普通"], ["普通", "较高"], ["普通", "较高"], ["较高"], ["较高"],
	["较高"], ["较高"], [],
]

## 终焉之境：6 层高密度终章短地图（1 商店、1 精英、1 休整、双保底共鸣/熔炉事件、1 最终首领）。
const FINALE_LAYER_COUNT: int = 6
const FINALE_MIN_PATHS: int = 8
const FINALE_HIDDEN_LAYERS: Array = [1, 2, 3]
const FINALE_LAYER_SPEC: Array = [
	{"min": 2, "max": 2, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": []},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.SHOP], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.ELITE], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.REST, PlaceScript.Kind.EVENT], "may": [PlaceScript.Kind.BATTLE]},
	{"min": 1, "max": 1, "must": [PlaceScript.Kind.BOSS], "may": []},
]
const FINALE_BANDS: Array = [
	["普通", "较高"], ["较高"], ["较高"], ["较高"], ["较高"], [],
]

## Difficulty band per layer, read by `spring_map_content.fill`.
const SPRING_BANDS: Array = [
	["简单"], ["简单", "普通"], ["简单", "普通"], ["普通"], ["普通"],
	["普通", "较高"], ["普通", "较高"], ["较高"], ["较高"], [],
]

## The story anchor. Every spring run must contain it (§2.7).
const SPRING_ANCHOR_EVENT: String = "unsent_letter"
## Only reachable through a hidden-place reveal, so never assigned to a node.
const SPRING_REVEAL_ONLY_EVENT: String = "hidden_hoard"

static var _cache: Dictionary = {}


## 这个区域产哪一味露；终章与未知区域返回空串。
static func dew_kind_of(region: StringName) -> String:
	return str(REGION_DEW.get(String(region), ""))


static func dew_name_of(kind: String) -> String:
	return str(DEW_NAMES.get(kind, kind))


## 只有真做了内容的区域才在这里。秋/冬虽然已经在季节链上（`NEXT_REGION`），
## 但还没有自己的地图与事件表——让它们"可游玩"等于拿春之境的骨架冒充，
## 交接会一路走到一张标着秋之境的春之境地图。等各自的表到位再加进来。
## 终章同样不在表里：它不是普通区域，入口由四时花露判定。
## 秋之境：层数与难度带是自己的，池子仍复用春之境的遭遇与事件（内容未写），
## Boss 轮换到「千枝」。
static func _autumn_profile() -> Dictionary:
	return {
		"region": AUTUMN,
		"layer_count": AUTUMN_LAYER_COUNT,
		"hidden_layers": AUTUMN_HIDDEN_LAYERS,
		"layer_spec": AUTUMN_LAYER_SPEC,
		"bands": AUTUMN_BANDS,
		# 秋之境没有"没有寄出的信"——那是春之境的锚点，塞进别的季节就是错的故事。
		"anchor_event": "",
		"reveal_only_event": "",
		"guaranteed_event": AUTUMN_GUARANTEED_EVENT,
		"guaranteed_exchange_event": AUTUMN_EXCHANGE_EVENT,
		"battle_pool": _sorted(EncounterScript.AUTUMN_ENCOUNTERS.keys()),
		"elite_pool": _sorted(EncounterScript.AUTUMN_ELITES.keys()),
		"boss_pool": EncounterScript.AUTUMN_BOSS_ROTATION.duplicate(),
		"event_pool": _event_pool(EventScript.seasonal_events("autumn")),
	}


## 冬之境：四季里最短最紧，Boss 轮换到「春之回声」。
static func _winter_profile() -> Dictionary:
	return {
		"region": WINTER,
		"layer_count": WINTER_LAYER_COUNT,
		"hidden_layers": WINTER_HIDDEN_LAYERS,
		"layer_spec": WINTER_LAYER_SPEC,
		"bands": WINTER_BANDS,
		"anchor_event": "",
		"reveal_only_event": "",
		"guaranteed_event": WINTER_GUARANTEED_EVENT,
		"guaranteed_exchange_event": WINTER_EXCHANGE_EVENT,
		"battle_pool": _sorted(EncounterScript.WINTER_ENCOUNTERS.keys()),
		"elite_pool": _sorted(EncounterScript.WINTER_ELITES.keys()),
		"boss_pool": EncounterScript.WINTER_BOSS_ROTATION.duplicate(),
		"event_pool": _event_pool(EventScript.seasonal_events("winter")),
	}


static func _finale_profile() -> Dictionary:
	return {
		"region": FINALE,
		"layer_count": FINALE_LAYER_COUNT,
		"min_paths": FINALE_MIN_PATHS,
		"hidden_layers": FINALE_HIDDEN_LAYERS,
		"layer_spec": FINALE_LAYER_SPEC,
		"bands": FINALE_BANDS,
		"anchor_event": "",
		"reveal_only_event": "",
		"guaranteed_event": FINALE_GUARANTEED_EVENT,
		"guaranteed_exchange_event": FINALE_EXCHANGE_EVENT,
		"battle_pool": _sorted(EncounterScript.FINALE_ENCOUNTERS.keys()),
		"elite_pool": _sorted(EncounterScript.FINALE_ELITES.keys()),
		"boss_pool": EncounterScript.FINALE_BOSS_ROTATION.duplicate(),
		"event_pool": _event_pool(EventScript.seasonal_events("finale")),
	}


## 可游玩的五个区域（春、夏、秋、冬与集齐四时花露后开启的第五区域「终焉之境」）。
static func implemented_regions() -> Array[StringName]:
	return [SPRING, SUMMER, AUTUMN, WINTER, FINALE]


static func is_implemented(region: StringName) -> bool:
	return implemented_regions().has(region)


## The full profile for `region`, or an empty Dictionary when the region has no
## content yet. Callers must treat empty as "not playable", never as "use defaults".
static func profile(region: StringName) -> Dictionary:
	if _cache.has(region):
		return _cache[region]
	var built: Dictionary = {}
	if region == SPRING:
		built = _spring_profile()
	elif region == SUMMER:
		built = _summer_profile()
	elif region == AUTUMN:
		built = _autumn_profile()
	elif region == WINTER:
		built = _winter_profile()
	elif region == FINALE:
		built = _finale_profile()
	_cache[region] = built
	return built


static func _spring_profile() -> Dictionary:
	return {
		"region": SPRING,
		"layer_count": SPRING_LAYER_COUNT,
		"hidden_layers": SPRING_HIDDEN_LAYERS,
		"layer_spec": SPRING_LAYER_SPEC,
		"bands": SPRING_BANDS,
		"anchor_event": SPRING_ANCHOR_EVENT,
		"reveal_only_event": SPRING_REVEAL_ONLY_EVENT,
		"battle_pool": _sorted(EncounterScript.ENCOUNTERS.keys()),
		"elite_pool": _sorted(EncounterScript.ELITES.keys()),
		"boss_pool": _sorted(EncounterScript.BOSS_ROTATION),
		"event_pool": _event_pool(EventScript.EVENTS),
	}


## 夏之境：十日最长，所以层数不减、形状换了——一家商店、两个精英。遭遇与事件
## 各有自己的一张表（`SUMMER_ENCOUNTERS` / `SUMMER_EVENTS`），Boss 三候轮换，
## 所以同一个夏之境的种子不会每局都以同一场终局战收尾。
static func _summer_profile() -> Dictionary:
	return {
		"region": SUMMER,
		"layer_count": SUMMER_LAYER_COUNT,
		"hidden_layers": SUMMER_HIDDEN_LAYERS,
		"layer_spec": SUMMER_LAYER_SPEC,
		"bands": SUMMER_BANDS,
		# 夏之境没有"没有寄出的信"——那是春之境的锚点，塞进别的季节就是错的故事。
		"anchor_event": "",
		"reveal_only_event": "",
		"guaranteed_event": SUMMER_GUARANTEED_EVENT,
		"guaranteed_exchange_event": SUMMER_EXCHANGE_EVENT,
		"battle_pool": _sorted(EncounterScript.SUMMER_ENCOUNTERS.keys()),
		"elite_pool": _sorted(EncounterScript.SUMMER_ELITES.keys()),
		"boss_pool": EncounterScript.SUMMER_BOSS_ROTATION.duplicate(),
		"event_pool": _event_pool(EventScript.seasonal_events("summer")),
	}


## Anchors and reveal-only events are placed by the map rules, not drawn at random.
static func _event_pool(table: Dictionary) -> Array:
	var pool: Array = []
	for event_id in _sorted(table.keys()):
		if event_id == SPRING_REVEAL_ONLY_EVENT or event_id == SPRING_ANCHOR_EVENT or event_id == SUMMER_GUARANTEED_EVENT or event_id == SUMMER_EXCHANGE_EVENT or event_id == AUTUMN_GUARANTEED_EVENT or event_id == AUTUMN_EXCHANGE_EVENT or event_id == WINTER_GUARANTEED_EVENT or event_id == WINTER_EXCHANGE_EVENT or event_id == FINALE_GUARANTEED_EVENT or event_id == FINALE_EXCHANGE_EVENT:
			continue
		pool.append(event_id)
	return pool


static func _sorted(keys: Array) -> Array:
	var ids: Array = []
	for key in keys:
		ids.append(String(key))
	ids.sort()
	return ids
