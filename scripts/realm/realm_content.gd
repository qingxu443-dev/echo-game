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


static func implemented_regions() -> Array[StringName]:
	return [SPRING]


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
