class_name SessionValidation
extends RefCounted

## Preflight only: no nodes, RNG changes, bridge updates or file writes.
static func battle_fields_error(data: Dictionary) -> String:
	for entry in [
		[BattleController, "controller", BattleSession.CONTROLLER_CONTAINERS], [RunState, "run_state", []],
		[APBudget, "ap", []], [BattleLedger, "ledger", []], [BattleFxState, "fx", []],
	]:
		var excluded: Array[String] = []
		excluded.assign(entry[2])
		var error := SessionCodec.fields_error(entry[0], data.get(entry[1], {}), excluded)
		if not error.is_empty(): return str(entry[1]) + "." + error
	if not BattleContribution.valid_snapshot(data.get("ledger", {})): return "ledger: invalid contribution counts"
	var party_error := PartyLoadout.carry_error(data.get("run_state", {}))
	if not party_error.is_empty(): return party_error
	var view_script: Script = load("res://scripts/ui/battle_view.gd")
	var error := SessionCodec.fields_error(view_script, _select(data.get("view", {}), BattleSession.VIEW_FIELDS))
	if not error.is_empty(): return "view." + error
	for entry in [["actors", BattleActor], ["intents", BattleIntent], ["statuses", BattleStatus]]:
		for row in data.get(entry[0], []):
			if not row is Dictionary: return str(entry[0]) + ": expected Dictionary rows"
			error = SessionCodec.fields_error(entry[1], row)
			if not error.is_empty(): return str(entry[0]) + "." + error
			if entry[0] == "actors":
				for stat in row.get("fragment_bonuses", {}):
					var amount: Variant = row.fragment_bonuses[stat]
					if not stat in FragmentCatalog.STAT_KEYS or not _number(amount) or amount < 0:
						return "fragment_bonuses: invalid captured stat"
	for key in ["level", "camera", "loot_seed", "loot_state", "pressure_sequence"]:
		if not data.get(key, 0) is int: return key + ": expected int"
	if not data.get("spring_mode", false) is bool: return "spring_mode: expected bool"
	if int(data.get("camera", 0)) not in [0, 1, 2, 3]: return "camera: out of range"
	var grid: Variant = data.controller.get("grid_size")
	if not grid is Vector2i: return "grid_size: expected Vector2i"
	for cell in data.controller.get("blocked_cells", {}):
		if not cell is Vector2i or not GridRules.is_inside_bounds(cell, grid): return "blocked_cells: invalid coordinate"
	for row in data.get("actors", []):
		var footprint: Variant = row.get("footprint_size", Vector2i.ONE)
		if not footprint is Vector2i or footprint.x < 1 or footprint.y < 1 or footprint.x > 5 or footprint.y > 5 or footprint.x % 2 == 0 or footprint.y % 2 == 0:
			return "actors.footprint_size: invalid centered footprint"
		var blocks: bool = not bool(row.get("is_benched", false)) and not bool(row.get("_is_defeated", false)) and (int(row.get("health", 0)) > 0 or bool(row.get("_is_downed", false)))
		if blocks:
			var center: Vector2i = row.get("cell", Vector2i(-1, -1))
			var left: int = floori(float(footprint.x - 1) / 2.0)
			var top: int = floori(float(footprint.y - 1) / 2.0)
			for fy in range(footprint.y):
				for fx in range(footprint.x):
					var occupied_cell: Vector2i = center + Vector2i(fx - left, fy - top)
					if not GridRules.is_inside_bounds(occupied_cell, grid):
						return "actors.footprint_size: occupied tile outside grid"
	var mushroom_error := _mushroom_state_error(data)
	if not mushroom_error.is_empty(): return mushroom_error
	return _fx_error(data.get("fx", {}))


static func _mushroom_state_error(data: Dictionary) -> String:
	var state: Variant = data.controller.get("mushroom_boss_state", {})
	if not state is Dictionary:
		return "mushroom_boss_state: expected Dictionary"
	if state.is_empty():
		return ""
	var actor_rows: Dictionary = {}
	for row in data.get("actors", []):
		actor_rows[String(row.get("actor_id", ""))] = row
	var boss_id: String = str(state.get("boss_id", ""))
	if boss_id.is_empty() or not actor_rows.has(boss_id):
		return "mushroom_boss_state.boss_id: unknown actor"
	var boss: Dictionary = actor_rows[boss_id]
	if String(boss.get("archetype", "")) != "mushroom_boss" or boss.get("footprint_size", Vector2i.ONE) != Vector2i(3, 3):
		return "mushroom_boss_state: boss actor mismatch"
	var spawned: int = int(state.get("spawned", -1))
	var resolved: int = int(state.get("resolved", -1))
	var defeated: int = int(state.get("defeated", -1))
	var stage: int = int(state.get("stage", -1))
	if spawned < 0 or spawned > 5 or resolved < 0 or resolved > spawned or defeated < 0 or defeated > resolved or (stage != 1 and stage != 2):
		return "mushroom_boss_state: invalid phase counters"
	var spore_ids: Variant = state.get("spore_ids", [])
	if not spore_ids is Array or spore_ids.size() != spawned:
		return "mushroom_boss_state.spore_ids: invalid list"
	var seen_spores: Dictionary = {}
	for spore_id in spore_ids:
		var id: String = str(spore_id)
		if seen_spores.has(id) or not actor_rows.has(id) or String(actor_rows[id].get("archetype", "")) != "mushroom_spore":
			return "mushroom_boss_state.spore_ids: invalid actor reference"
		seen_spores[id] = true
	if state.has("initial_spore_ids"):
		var init_spores: Variant = state.get("initial_spore_ids")
		if not init_spores is Array:
			return "mushroom_boss_state.initial_spore_ids: expected Array"
		for raw_spore in init_spores:
			var sid := str(raw_spore)
			if sid.is_empty() or not actor_rows.has(sid) or String(actor_rows[sid].get("archetype", "")) != "mushroom_spore":
				return "mushroom_boss_state.initial_spore_ids: invalid actor reference"
	if state.has("defense_growth"):
		var growth: Variant = state.get("defense_growth")
		if not growth is int or growth < 0:
			return "mushroom_boss_state.defense_growth: invalid integer"
	if stage == 2 and (spawned != 5 or resolved != 5):
		return "mushroom_boss_state: final stage before all spores resolved"
	if not state.get("canceled", false) is bool:
		return "mushroom_boss_state.canceled: expected bool"
	var base_maxima: Variant = state.get("base_max_health", {})
	if not base_maxima is Dictionary:
		return "mushroom_boss_state.base_max_health: expected Dictionary"
	for actor_id in base_maxima:
		if not actor_rows.has(String(actor_id)) or String(actor_rows[String(actor_id)].get("team", "")) != "player":
			return "mushroom_boss_state.base_max_health: unknown player"
		var maximum: Variant = base_maxima[actor_id]
		if not maximum is int or maximum <= 0:
			return "mushroom_boss_state.base_max_health: invalid maximum"
	return ""


static func map_ui_error(ui: Variant, run: SpringRun) -> String:
	if not ui is Dictionary: return "ui: expected Dictionary"
	var script: Script = load("res://scripts/spring/spring_map_view.gd")
	var error := SessionCodec.fields_error(script, _select(ui, PlaySession.MAP_UI))
	if not error.is_empty(): return error
	# The selection is a node id now (§1.2). An id the rebuilt map does not know
	# is the only thing that can be wrong with it - empty means "nothing picked".
	var node_id := StringName(str(ui.get("selected_node", "")))
	if node_id != &"" and (run == null or run.map == null or run.map.node(node_id) == null):
		return "selected_node: unknown node"
	# 页签数量跟着商店界面走：写死 [0,1,2] 时，加第四个页签会让玩家停在那个
	# 页签上存不了档，而且报错只说"out of range"。
	var shop_view: Script = load("res://scripts/spring/spring_shop_view.gd")
	var tab_count: int = shop_view.TAB_LABELS.size() if shop_view != null else 3
	var shop_tab: int = int(ui.get("shop_tab", 0))
	if shop_tab < 0 or shop_tab >= tab_count: return "shop_tab: out of range"
	if int(ui.get("shop_sell_page", 0)) < 0: return "shop_sell_page: negative"
	return ""


static func _select(values: Dictionary, keys: Array[String]) -> Dictionary:
	var selected := {}
	for key in keys:
		if values.has(key): selected[key] = values[key]
	return selected


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _vector(value: Variant) -> bool:
	return value is Vector2 and is_finite(value.x) and is_finite(value.y)


static func _fx_error(fx: Dictionary) -> String:
	if not _number(fx.get("party_switch_left", 0.0)) or float(fx.get("party_switch_left", 0.0)) < 0.0 or float(fx.get("party_switch_left", 0.0)) > BattleFxState.PARTY_SWITCH_DURATION: return "party_switch_left: invalid clock"
	for field in ["actor_visual_pos", "actor_lunge"]:
		for value in fx.get(field, {}).values():
			if not _vector(value): return field + ": expected finite Vector2 values"
	for value in fx.get("actor_hit_flash", {}).values():
		if not _number(value): return "actor_hit_flash: expected finite numbers"
	for hop in fx.get("actor_hop_state", {}).values():
		if not hop is Dictionary or not _vector(hop.get("from")): return "actor_hop_state: invalid origin"
		if not _number(hop.get("age")) or not _number(hop.get("duration")): return "actor_hop_state: invalid clock"
		if hop.age < 0 or hop.duration <= 0: return "actor_hop_state: invalid duration"
	for field in ["floating_popups", "impact_flashes"]:
		for item in fx.get(field, []):
			if not item is Dictionary: return field + ": expected Dictionary rows"
			if not _number(item.get("age")) or not _number(item.get("duration")): return field + ": invalid clock"
			if item.age < 0 or item.duration <= 0 or not item.get("color") is Color: return field + ": invalid effect"
			if field == "floating_popups":
				if not _vector(item.get("pos")) or not item.get("text") is String: return field + ": invalid popup"
			elif not item.get("cell") is Vector2i: return field + ": invalid tile"
	return ""
