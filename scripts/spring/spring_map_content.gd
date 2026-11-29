class_name SpringMapContent
extends RefCounted

## Fills a generated 春之境 graph with battles, elites, bosses and events
## (分层图重设计 2026-11-29 §2.7).
##
## The generator decides the *shape* of the map and nothing else. This file
## decides what is standing on each node, from a second RNG stream - so tuning
## the content pools never reshapes the map, and reshaping the map never
## re-rolls which battles a seed gets.
##
## Every draw is seeded from the run seed and the pools are sorted before
## shuffling, so the assignment is reproducible across processes and platforms.

const EncounterScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EventScript = preload("res://scripts/spring/spring_event_catalog.gd")

## Difficulty band per layer (§2.7). The boss layer holds no ordinary fight.
const BANDS: Array = [
	["简单"], ["简单", "普通"], ["简单", "普通"], ["普通"], ["普通"],
	["普通", "较高"], ["普通", "较高"], ["较高"], ["较高"], [],
]

## The story anchor. Every run must contain it (§2.7).
const ANCHOR_EVENT: String = "unsent_letter"
## Only reachable through a hidden-place reveal, so never assigned to a node.
const REVEAL_ONLY_EVENT: String = "hidden_hoard"

const CONTENT_VERSION: int = 1


## Separate stream from the generator's: `graph_seed` already owns the shape,
## and a shared stream would make every content tweak move the edges.
static func content_seed(run_seed: int) -> int:
	var value: int = (run_seed * 0x27220A95 + CONTENT_VERSION * 0x165667B1) & 0x7FFFFFFFFFFFFFFF
	value = value ^ (value >> 17)
	value = (value * 0x9E3779B1) & 0x7FFFFFFFFFFFFFFF
	return value ^ (value >> 11)


static func fill(map: SpringRunMap, run_seed: int) -> void:
	if map == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = content_seed(run_seed)

	var battles := _battle_pool()
	var used_battles: Dictionary = {}
	var elites := _sorted_ids(EncounterScript.ELITES.keys())
	_shuffle(rng, elites)
	var used_elites: Dictionary = {}
	var bosses := _sorted_ids(EncounterScript.BOSSES.keys())
	_shuffle(rng, bosses)
	var boss_index: int = 0

	var events := _event_pool()
	var used_events: Dictionary = {}
	var anchor_placed: bool = false

	for layer in range(map.layer_count()):
		var band: Array = BANDS[layer] if layer < BANDS.size() else ["普通", "较高"]
		for place in map.nodes_in(layer):
			match place.kind:
				SpringPlace.Kind.BATTLE:
					var encounter: String = _draw_battle(rng, battles, used_battles, band)
					place.payload = StringName(encounter)
					place.title_zh = EncounterScript.title_of(place.payload)
				SpringPlace.Kind.ELITE:
					var elite: String = _draw_from(rng, elites, used_elites)
					place.payload = StringName(elite)
					place.title_zh = EncounterScript.title_of(place.payload)
				SpringPlace.Kind.BOSS:
					var boss: String = String(bosses[boss_index % bosses.size()])
					boss_index += 1
					place.payload = StringName(boss)
					place.title_zh = EncounterScript.title_of(place.payload)
				SpringPlace.Kind.EVENT:
					# The story anchor takes the first event node on the map, so
					# it is always present and its layer is the shuffle's choice.
					var event_id: String = ANCHOR_EVENT if not anchor_placed else _draw_event(rng, events, used_events)
					anchor_placed = true
					used_events[event_id] = true
					place.payload = StringName(event_id)
					place.title_zh = EventScript.title_of(place.payload)
				_:
					pass


## Every normal battle id, sorted. The band filter lives in `_draw_battle`
## because the same list is the fallback once a band runs dry.
static func _battle_pool() -> Array:
	var pool: Array = []
	for encounter_id in _sorted_ids(EncounterScript.ENCOUNTERS.keys()):
		pool.append(encounter_id)
	return pool


## Twelve normal battles exist and a run can place up to thirteen of them, so
## "never repeat" is a goal, not a guarantee: once a band's pool is dry the least
## used battle is drawn again rather than leaving the node empty.
static func _draw_battle(rng: RandomNumberGenerator, pool: Array, used: Dictionary, band: Array) -> String:
	var preferred: Array = []
	for encounter_id in pool:
		if band.has(EncounterScript.difficulty_of(StringName(encounter_id))):
			preferred.append(encounter_id)
	var candidates: Array = []
	for encounter_id in preferred:
		if not used.has(encounter_id):
			candidates.append(encounter_id)
	if candidates.is_empty():
		for encounter_id in pool:
			if not used.has(encounter_id):
				candidates.append(encounter_id)
	if candidates.is_empty():
		candidates = preferred if not preferred.is_empty() else pool
	var pick: String = String(candidates[rng.randi_range(0, candidates.size() - 1)])
	used[pick] = int(used.get(pick, 0)) + 1
	return pick


static func _draw_from(rng: RandomNumberGenerator, pool: Array, used: Dictionary) -> String:
	var candidates: Array = []
	for entry in pool:
		if not used.has(entry):
			candidates.append(entry)
	if candidates.is_empty():
		candidates = pool
	var pick: String = String(candidates[rng.randi_range(0, candidates.size() - 1)])
	used[pick] = true
	return pick


## Events an ordinary event node may hold. Both the anchor and the reveal-only
## event are excluded: the anchor is placed explicitly, and the hoard belongs to
## the hidden node. Excluding them here is what stops the exhausted-pool fallback
## from handing the anchor out a second time.
static func _event_pool() -> Array:
	var pool: Array = []
	for event_id in _sorted_ids(EventScript.EVENTS.keys()):
		if event_id == REVEAL_ONLY_EVENT or event_id == ANCHOR_EVENT:
			continue
		pool.append(event_id)
	return pool


static func _draw_event(rng: RandomNumberGenerator, pool: Array, used: Dictionary) -> String:
	var candidates: Array = []
	for event_id in pool:
		if not used.has(event_id):
			candidates.append(event_id)
	if candidates.is_empty():
		candidates = pool
	var pick: String = String(candidates[rng.randi_range(0, candidates.size() - 1)])
	used[pick] = true
	return pick


## Sorted, so a dictionary's insertion order can never leak into the draw.
static func _sorted_ids(keys: Array) -> Array:
	var ids: Array = []
	for key in keys:
		ids.append(String(key))
	ids.sort()
	return ids


static func _shuffle(rng: RandomNumberGenerator, values: Array) -> void:
	for index in range(values.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var held = values[index]
		values[index] = values[other]
		values[other] = held
