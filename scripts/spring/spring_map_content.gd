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
## 层难度带、锚点事件与仅隐藏可达事件都由 `RealmContent` 按区域持有；
## 本文件只负责把它们落到地图节点上。

const CONTENT_VERSION: int = 1


## Separate stream from the generator's: `graph_seed` already owns the shape,
## and a shared stream would make every content tweak move the edges.
static func content_seed(run_seed: int) -> int:
	var value: int = (run_seed * 0x27220A95 + CONTENT_VERSION * 0x165667B1) & 0x7FFFFFFFFFFFFFFF
	value = value ^ (value >> 17)
	value = (value * 0x9E3779B1) & 0x7FFFFFFFFFFFFFFF
	return value ^ (value >> 11)


static func fill(map: SpringRunMap, run_seed: int, region: StringName = RealmContent.SPRING) -> void:
	var profile := RealmContent.profile(region)
	# 池子必须复制：`_shuffle` 是原地打乱的，直接用档案里的共享数组会把缓存搞乱，
	# 下一局就会抽到不同的顺序。
	var bands: Array = profile.get("bands", [])
	var anchor_event: String = str(profile.get("anchor_event", ""))
	if map == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = content_seed(run_seed)

	var battles: Array = (profile.get("battle_pool", []) as Array).duplicate()
	var used_battles: Dictionary = {}
	var elites: Array = (profile.get("elite_pool", []) as Array).duplicate()
	_shuffle(rng, elites)
	var used_elites: Dictionary = {}
	var bosses: Array = (profile.get("boss_pool", []) as Array).duplicate()
	_shuffle(rng, bosses)
	var boss_index: int = 0

	var events: Array = (profile.get("event_pool", []) as Array).duplicate()
	var used_events: Dictionary = {}
	var anchor_placed: bool = false

	# 夏之境的蘑林秘境是每局必遇的区域特殊事件，但不能钉死在某一层。
	# 用独立 RNG 从本局所有普通事件节点中抽一个，既覆盖前/中/后段，
	# 也不改变这张地图其余遭遇与事件的既有抽签序列。
	var guaranteed_event: String = str(profile.get("guaranteed_event", ""))
	var exchange_event: String = str(profile.get("guaranteed_exchange_event", ""))
	var guaranteed_place_id: StringName = &""
	var exchange_place_id: StringName = &""
	if not guaranteed_event.is_empty() or not exchange_event.is_empty():
		var candidates: Array = []
		for candidate in map.all_nodes():
			if candidate.kind == SpringPlace.Kind.EVENT:
				candidates.append(candidate)
		var position_rng := RandomNumberGenerator.new()
		position_rng.seed = content_seed(run_seed) ^ 0x4D555348
		if not guaranteed_event.is_empty() and not candidates.is_empty():
			var first_index: int = position_rng.randi_range(0, candidates.size() - 1)
			var first = candidates[first_index]
			guaranteed_place_id = first.id
			if not exchange_event.is_empty():
				var separate_layer_candidates: Array = []
				for candidate in candidates:
					if candidate.layer != first.layer:
						separate_layer_candidates.append(candidate)
				if not separate_layer_candidates.is_empty():
					var second = separate_layer_candidates[position_rng.randi_range(0, separate_layer_candidates.size() - 1)]
					exchange_place_id = second.id
				else:
					push_error("SpringMapContent: guaranteed exchange has no event node on a separate layer")
		elif not exchange_event.is_empty() and not candidates.is_empty():
			exchange_place_id = candidates[position_rng.randi_range(0, candidates.size() - 1)].id
		else:
			push_error("SpringMapContent: guaranteed summer events have no eligible event nodes")

	for layer in range(map.layer_count()):
		var band: Array = bands[layer] if layer < bands.size() else ["普通", "较高"]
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
					# 没有锚点的区域（秋/冬）必须走抽签：空锚点会被当成"已放置"，
					# 让第一个事件节点拿到空 id，变成一个点不动的死节点。
					var event_id: String = ""
					if place.id == guaranteed_place_id and not guaranteed_event.is_empty():
						event_id = guaranteed_event
					elif place.id == exchange_place_id and not exchange_event.is_empty():
						event_id = exchange_event
					elif not anchor_placed and not anchor_event.is_empty():
						event_id = anchor_event
						anchor_placed = true
					else:
						event_id = _draw_event(rng, events, used_events)
					used_events[event_id] = true
					place.payload = StringName(event_id)
					place.title_zh = EventScript.title_of(place.payload)
				_:
					pass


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


static func _shuffle(rng: RandomNumberGenerator, values: Array) -> void:
	for index in range(values.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var held = values[index]
		values[index] = values[other]
		values[other] = held
