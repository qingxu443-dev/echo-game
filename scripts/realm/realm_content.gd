class_name RealmContent
extends RefCounted

## Per-region content profile. A region owns its layer skeleton, its difficulty
## bands and the pools its encounters and events are drawn from. Everything else -
## the graph rules in `SpringMapGenerator`, the run loop, the battle layer - is
## region-agnostic and reads the profile instead of hardcoded tables.
##
## Only 春之境 is implemented. `summer` deliberately resolves to an empty profile:
## a missing implementation should fail loudly (no layers, no pools) instead of
## silently generating a spring map under a summer label. Adding 夏之境 means
## filling in one more branch here, not copying the generator.
##
## The tables below were lifted out of `spring_map_generator.gd` and
## `spring_map_content.gd` unchanged, including the sort order of every pool:
## the RNG draws from these arrays position by position, so reordering a pool
## would silently rebuild every existing seed's map.

const SPRING: StringName = &"spring"
const SUMMER: StringName = &"summer"
const AUTUMN: StringName = &"autumn"
const WINTER: StringName = &"winter"
## 冬之后的终章。进它需要集齐四时花露（用户 2026-11-29 定），所以它不是一个
## 普通区域，入口判定单独走。
const FINALE: StringName = &"finale"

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
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.REST], "may": [PlaceScript.Kind.EVENT, PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.BATTLE]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.ELITE], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 3, "max": 4, "must": [PlaceScript.Kind.SHOP], "may": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.EVENT, PlaceScript.Kind.EVENT]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.BATTLE, PlaceScript.Kind.BATTLE], "may": [PlaceScript.Kind.ELITE]},
	{"min": 2, "max": 3, "must": [PlaceScript.Kind.REST], "may": [PlaceScript.Kind.EVENT, PlaceScript.Kind.BATTLE]},
	{"min": 1, "max": 1, "must": [PlaceScript.Kind.BOSS], "may": []},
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
static func implemented_regions() -> Array[StringName]:
	return [SPRING, SUMMER]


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
		built = _placeholder_profile(region)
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
		"boss_pool": _sorted(EncounterScript.BOSSES.keys()),
		"event_pool": _event_pool(),
	}


## 夏之境的骨架还是**占位**：层数、层表、隐藏层与难度带都沿用春之境，池子也先复用
## 春之境的遭遇与事件，Boss 池只放一个。这样做的目的不是"夏之境做完了"，而是让
## `region` 这条链路（生成 → 装配 → 存档 → 恢复）能真的跑起来并被测试盯住：
## 在此之前 `SpringRun.region_id` 只用于显示，存档记了 region、恢复时却按春之境重建地图。
##
## 换真内容时只改这一个函数：换成夏之境自己的层表、难度带、遭遇/事件池与三个 Boss 候选。
## 夏/秋/冬目前共用春之境的表：它们各自的地图与事件还没做，但"走完四季"这条
## 主线需要它们先存在（每一季产自己那一味露）。等各自的表到位，这个函数就退回
## 成真正的 `_summer_profile()` / `_autumn_profile()` / `_winter_profile()`。
static func _placeholder_profile(region: StringName) -> Dictionary:
	return {
		"region": region,
		"layer_count": SPRING_LAYER_COUNT,
		"hidden_layers": SPRING_HIDDEN_LAYERS,
		"layer_spec": SPRING_LAYER_SPEC,
		"bands": SPRING_BANDS,
		"anchor_event": SPRING_ANCHOR_EVENT,
		"reveal_only_event": SPRING_REVEAL_ONLY_EVENT,
		"battle_pool": _sorted(EncounterScript.ENCOUNTERS.keys()),
		"elite_pool": _sorted(EncounterScript.ELITES.keys()),
		# 每局只刷一个 Boss（与春之境同构）；夏之境最终要有三个候选，这里先放一个。
		"boss_pool": ["boss_petalfall"],
		"event_pool": _event_pool(),
	}


## Anchors and reveal-only events are placed by the map rules, not drawn at random.
static func _event_pool() -> Array:
	var pool: Array = []
	for event_id in _sorted(EventScript.EVENTS.keys()):
		if event_id == SPRING_REVEAL_ONLY_EVENT or event_id == SPRING_ANCHOR_EVENT:
			continue
		pool.append(event_id)
	return pool


static func _sorted(keys: Array) -> Array:
	var ids: Array = []
	for key in keys:
		ids.append(String(key))
	ids.sort()
	return ids
