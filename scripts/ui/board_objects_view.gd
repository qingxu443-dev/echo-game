class_name BoardObjectsView
extends RefCounted

## The world-object layer of the 2.5D board: everything that stands on the
## slabs and must sort by isometric depth - ruin pillars, relic chests,
## standee actors with procedural idle/hit animation, dropped loot beams and
## the per-actor status rings / HP bars / badges.
##
## Depends only on the palette (projection + shared draw primitives) and the
## threat layer's danger query; nothing here draws telegraphs.

const IntentScript = preload("res://scripts/battle/battle_intent.gd")
const P = preload("res://scripts/ui/theme_palette.gd")
const BoardThreatViewScript = preload("res://scripts/ui/board_threat_view.gd")

const ACTOR_SPRITE_DIR: String = "res://assets/actors/"



# --- composition ----------------------------------------------------------------

## One entry pass per frame: collect every depth participant, sort, draw.
static func draw_depth_sorted_objects(canvas: CanvasItem, controller, fx_state: Dictionary) -> void:
	var items: Array = []

	# Visible mycelium tethers make linked allies readable before the enemy phase.
	var mycelium_links: Dictionary = controller.summer_content_state.get("mycelium_links", {})
	for source_id in mycelium_links:
		var source = controller.actors.get(String(source_id))
		if source == null or not source.is_alive():
			continue
		var link_entry = mycelium_links[source_id]
		var linked_ids: Array = link_entry.get("actor_ids", []) if link_entry is Dictionary else link_entry
		for target_id in linked_ids:
			var target = controller.actors.get(String(target_id))
			if target == null or not target.is_alive():
				continue
			var start_pos: Vector2 = P.cell_center(source.cell) + Vector2(0.0, -20.0)
			var end_pos: Vector2 = P.cell_center(target.cell) + Vector2(0.0, -20.0)
			canvas.draw_line(start_pos, end_pos, Color("#9bdc8a", 0.78), 3.0, true)
			canvas.draw_circle(start_pos.lerp(end_pos, 0.5), 4.0, Color("#d6f0a5", 0.95))

	for cell in controller.blocked_cells:
		if not P.is_inside_board(cell, controller.grid_size):
			continue
		var vc := P.to_view_cell(cell)
		items.append({
			"kind": "obstacle",
			"cell": cell,
			"depth": float(vc.x + vc.y) - 0.1,
		})

	for b_cell in controller.beacons:
		var b: Dictionary = controller.beacons[b_cell]
		if int(b.get("health", 0)) <= 0:
			continue
		var vc := P.to_view_cell(b_cell)
		items.append({
			"kind": "beacon",
			"cell": b_cell,
			"beacon": b,
			"depth": float(vc.x + vc.y) - 0.05,
		})

	var actor_positions: Dictionary = fx_state.get("actor_pos", {})
	for actor_id in controller.actors:
		var actor = controller.actors[actor_id]
		if not is_actor_visible(controller, actor):
			continue
		var screen_pos: Vector2 = actor_positions.get(actor_id, P.cell_center(actor.cell))
		# Depth sort by visual ground Y so mid-hop actors sort cleanly too
		var depth_val: float = (screen_pos.y - P.ISO_ORIGIN.y) / (P.ISO_TILE_H * 0.5)
		items.append({
			"kind": "actor",
			"actor_id": String(actor_id),
			"actor": actor,
			"pos": screen_pos,
			"depth": depth_val,
		})

	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["depth"]) < float(b["depth"])
	)

	for item in items:
		if item["kind"] == "obstacle":
			_draw_obstacle_pillar(canvas, item["cell"])
		elif item["kind"] == "beacon":
			var beacon_kind: String = str(item["beacon"].get("kind", ""))
			if beacon_kind == "ward_node":
				_draw_ward_node(canvas, controller, item["cell"], item["beacon"], fx_state)
			elif beacon_kind.begins_with("summer_"):
				_draw_summer_object(canvas, controller, item["cell"], item["beacon"], fx_state)
			else:
				_draw_relic_beacon(canvas, controller, item["cell"], item["beacon"], fx_state)
		else:
			_draw_single_actor(canvas, controller, item["actor_id"], item["actor"], item["pos"], fx_state)


static func is_actor_visible(controller, actor) -> bool:
	if controller.phase == controller.BattlePhase.DEPLOY and actor.team == "player":
		return false
	return actor.is_alive() or actor.is_downed()


## Ground-level loot beams for items dropped on the field; drawn before the
## standees so loot never hides a body.
static func draw_dropped_loot(canvas: CanvasItem, controller, fx_state: Dictionary) -> void:
	if controller.dropped_loot.is_empty():
		return
	var t: float = float(fx_state.get("time", 0.0))
	var bob: float = sin(t * 4.2) * 3.0
	var font := ThemeDB.fallback_font
	for cell in controller.dropped_loot:
		var items: Array = controller.dropped_loot[cell]
		if items.is_empty():
			continue
		var c := P.cell_center(cell)
		# Golden beacon beam + floating equipment diamond on the ground
		var pts := P.cell_diamond(cell, 10.0)
		canvas.draw_colored_polygon(pts, Color(0.95, 0.80, 0.38, 0.28))
		P.draw_polyline_closed(canvas, pts, P.GOLD_PALE, 2.0)
		var gem_c := c + Vector2(0.0, -14.0 + bob)
		var gem := PackedVector2Array([
			gem_c + Vector2(0.0, -9.0),
			gem_c + Vector2(8.0, 0.0),
			gem_c + Vector2(0.0, 9.0),
			gem_c + Vector2(-8.0, 0.0),
		])
		canvas.draw_colored_polygon(gem, P.GOLD_LIGHT)
		P.draw_polyline_closed(canvas, gem, Color.WHITE, 1.4)
		var label: String = "掉落: " + str(items[0].get("name", "装备"))
		var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		var lpos := Vector2(c.x - sz.x * 0.5, c.y - 28.0 + bob)
		canvas.draw_rect(Rect2(lpos.x - 4.0, lpos.y - 10.0, sz.x + 8.0, 14.0), Color(0.06, 0.07, 0.09, 0.85), true)
		canvas.draw_string(font, lpos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, P.GOLD_PALE)


# --- static scenery --------------------------------------------------------------

static func _draw_obstacle_pillar(canvas: CanvasItem, cell: Vector2i) -> void:
	var base := P.cell_diamond(cell, 5.0)
	var top := P.cell_diamond(cell, 5.0, -P.ISO_OBSTACLE_H)

	# Left face
	var left_face := PackedVector2Array([base[3], base[2], top[2], top[3]])
	canvas.draw_colored_polygon(left_face, P.BLOCKED_LEFT)
	P.draw_polyline_closed(canvas, left_face, Color(0.11, 0.11, 0.12, 0.9), 1.0)

	# Right face
	var right_face := PackedVector2Array([base[2], base[1], top[1], top[2]])
	canvas.draw_colored_polygon(right_face, P.BLOCKED_RIGHT)
	P.draw_polyline_closed(canvas, right_face, Color(0.08, 0.08, 0.09, 0.9), 1.0)

	# Top cap with subtle inner stone bevel
	canvas.draw_colored_polygon(top, P.BLOCKED_FILL)
	P.draw_polyline_closed(canvas, top, P.BLOCKED_LINE, 1.5)
	var inner_top := P.cell_diamond(cell, 11.0, -P.ISO_OBSTACLE_H)
	P.draw_polyline_closed(canvas, inner_top, Color(0.55, 0.52, 0.46, 0.35), 1.0)


static func _draw_relic_beacon(canvas: CanvasItem, controller, cell: Vector2i, beacon: Dictionary, fx_state: Dictionary) -> void:
	var t: float = float(fx_state.get("time", 0.0))
	var in_danger: bool = BoardThreatViewScript.is_cell_in_danger(controller, cell)
	var base := P.cell_diamond(cell, 10.0)
	var mid := P.cell_diamond(cell, 10.0, -18.0)
	var lid := P.cell_diamond(cell, 11.5, -26.0)

	# 2.5D Relic Chest body (dark iron-bound ancient timber + gold trim)
	var wood_left := Color("#4f3825")
	var wood_right := Color("#382618")
	var lid_top := Color("#6b4d31")
	var trim := P.TELEGRAPH_CHARGE_LINE if in_danger else P.GOLD_LIGHT

	# Left & right lower chest walls
	canvas.draw_colored_polygon(PackedVector2Array([base[3], base[2], mid[2], mid[3]]), wood_left)
	canvas.draw_colored_polygon(PackedVector2Array([base[2], base[1], mid[1], mid[2]]), wood_right)
	# Upper arched lid sides & top
	canvas.draw_colored_polygon(PackedVector2Array([mid[3], mid[2], lid[2], lid[3]]), Color("#5c412a"))
	canvas.draw_colored_polygon(PackedVector2Array([mid[2], mid[1], lid[1], lid[2]]), Color("#432e1d"))
	canvas.draw_colored_polygon(lid, lid_top)

	# Gold metal bands & clasp
	P.draw_polyline_closed(canvas, mid, trim, 1.8)
	P.draw_polyline_closed(canvas, lid, trim, 1.6)
	var clasp := mid[2] + Vector2(0.0, 2.0)
	canvas.draw_rect(Rect2(clasp - Vector2(4.0, 4.0), Vector2(8.0, 9.0)), P.GOLD_PALE, true)
	canvas.draw_rect(Rect2(clasp - Vector2(4.0, 4.0), Vector2(8.0, 9.0)), Color("#2b1f14"), false, 1.0)

	# Subtle warm golden treasure shimmer above the chest
	var glow_alpha: float = 0.25 + 0.20 * sin(t * 3.8)
	var glow_col := Color(1.0, 0.35, 0.30, glow_alpha + 0.15) if in_danger else Color(0.98, 0.84, 0.45, glow_alpha)
	canvas.draw_circle(P.cell_center(cell) + Vector2(0.0, -32.0), 8.0, glow_col)

	# Chest hit-count pips underneath (2 hits to break)
	var pos := P.cell_center(cell) + Vector2(0.0, 13.0)
	var max_hits: int = maxi(1, int(beacon["max_health"]))
	var cur_hits: int = clampi(int(beacon["health"]), 0, max_hits)
	var bar_w: float = 42.0
	var bar_h: float = 6.0
	var gap: float = 4.0
	var seg_w: float = (bar_w - gap * float(max_hits - 1)) / float(max_hits)
	var start_x: float = pos.x - bar_w * 0.5
	canvas.draw_rect(Rect2(start_x - 1.5, pos.y - 1.5, bar_w + 3.0, bar_h + 3.0), P.HP_BG, true)
	for i in range(max_hits):
		var seg := Rect2(start_x + float(i) * (seg_w + gap), pos.y, seg_w, bar_h)
		canvas.draw_rect(seg, P.GOLD_LIGHT if i < cur_hits else Color(0.24, 0.22, 0.19, 0.85), true)


## 春之结界 node (§15.2). Deliberately not a chest: the player has to read
## "this is the thing feeding the boss defense" at a glance, and a wooden crate
## would promise loot that breaks the wrong way.
static func _draw_ward_node(canvas: CanvasItem, controller, cell: Vector2i, node: Dictionary, fx_state: Dictionary) -> void:
	var t: float = float(fx_state.get("time", 0.0))
	var in_danger: bool = BoardThreatViewScript.is_cell_in_danger(controller, cell)
	var plate := P.cell_diamond(cell, 10.0)
	var center := P.cell_center(cell)
	var pulse: float = 0.5 + 0.5 * sin(t * 2.6)
	var glow := P.TELEGRAPH_CHARGE_LINE if in_danger else Color("#5fd8b0")

	# Root plate: a dark socket in the floor, so the crystal reads as anchored.
	canvas.draw_colored_polygon(plate, Color("#1d3a31"))
	P.draw_polyline_closed(canvas, plate, Color("#2f6b58"), 1.2)

	# Breathing halo, then the crystal itself (two halves for a faceted look).
	var halo_center := center + Vector2(0.0, -22.0)
	canvas.draw_circle(halo_center, 14.0 + pulse * 2.5, Color(glow.r, glow.g, glow.b, 0.14))
	canvas.draw_circle(halo_center, 8.5, Color(glow.r, glow.g, glow.b, 0.30))
	var top := center + Vector2(0.0, -42.0)
	var waist := center + Vector2(0.0, -22.0)
	var bottom := center + Vector2(0.0, -12.0)
	var left := center + Vector2(-8.0, -31.0)
	var right := center + Vector2(8.0, -31.0)
	canvas.draw_colored_polygon(PackedVector2Array([top, right, waist, left]), Color("#8ef0cf"))
	canvas.draw_colored_polygon(PackedVector2Array([left, waist, right, bottom]), Color("#3f9c86"))
	P.draw_polyline_closed(canvas, PackedVector2Array([top, right, bottom, left]), Color("#d8fff2"), 1.3)

	# Durability, same bar geometry as the chest so the two read as one family.
	var pos := P.cell_center(cell) + Vector2(0.0, 13.0)
	var bar_w: float = 42.0
	var bar_h: float = 5.0
	var rect := Rect2(pos.x - bar_w * 0.5, pos.y, bar_w, bar_h)
	canvas.draw_rect(rect.grow(1.0), P.HP_BG, true)
	var ratio: float = clampf(float(node.get("health", 0)) / float(maxi(1, int(node.get("max_health", 1)))), 0.0, 1.0)
	if ratio > 0.0:
		canvas.draw_rect(Rect2(rect.position, Vector2(bar_w * ratio, bar_h)), Color("#5fd8b0"), true)
	# Clear overhead nameplate so the player instantly knows why to break it.
	var font := ThemeDB.fallback_font
	var def_bonus: int = int(node.get("ward_defense", 80))
	var tag: String = "击破削防!" if in_danger else ("结界 +%d防" % def_bonus)
	var tag_col := P.GOLD_PALE if in_danger else Color("#b8ffea")
	var tag_box := Rect2(center.x - 38.0, center.y - 62.0, 76.0, 17.0)
	canvas.draw_rect(tag_box, Color(0.06, 0.14, 0.12, 0.86), true)
	canvas.draw_rect(tag_box, glow, false, 1.1)
	canvas.draw_string(font, tag_box.position + Vector2(0.0, 12.5), tag, HORIZONTAL_ALIGNMENT_CENTER, tag_box.size.x, 10, tag_col)


## Seasonal battlefield objects have their own silhouette and label; they are
## never drawn as treasure chests or spring ward crystals.
static func _draw_summer_object(canvas: CanvasItem, controller, cell: Vector2i, beacon: Dictionary, fx_state: Dictionary) -> void:
	var kind: String = str(beacon.get("kind", ""))
	var center: Vector2 = P.cell_center(cell)
	var t: float = float(fx_state.get("time", 0.0))
	var pulse: float = 0.5 + 0.5 * sin(t * 3.0)
	var fill := Color("#648d4f")
	var edge := Color("#c7e18a")
	var glyph := "根"
	match kind:
		"summer_root":
			fill = Color("#526b3e")
			edge = Color("#b7d17b")
			glyph = "根"
		"summer_decoy":
			fill = Color("#9a693d")
			edge = Color("#f0cb7b")
			glyph = "壳"
		"summer_eye_node":
			fill = Color("#397b76")
			edge = Color("#a8f0df")
			glyph = "目"
		"summer_flower_node":
			fill = Color("#a85f73")
			edge = Color("#ffd0a4")
			glyph = "花"
		"summer_rot_node":
			fill = Color("#776044")
			edge = Color("#d9b57a")
			glyph = "腐"
		"summer_mycelium_node":
			fill = Color("#567c61")
			edge = Color("#b6edbd")
			glyph = "菌"
		"summer_molt_core":
			fill = Color("#9b4d35")
			edge = Color("#ffce77")
			glyph = "核"
	if kind == "summer_decoy":
		# The empty shell bursts when destroyed or when its timer expires.
		# Mark all four orthogonal blast cells before the player attacks it.
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var danger_cell: Vector2i = cell + direction
			if P.is_inside_board(danger_cell, controller.grid_size):
				var danger_diamond := P.cell_diamond(danger_cell, 10.0)
				canvas.draw_colored_polygon(danger_diamond, Color("#d86b42", 0.22))
				P.draw_polyline_closed(canvas, danger_diamond, Color("#f0a16e", 0.78), 1.2)
	var base := P.cell_diamond(cell, 11.0)
	canvas.draw_colored_polygon(base, Color(fill.r, fill.g, fill.b, 0.72))
	P.draw_polyline_closed(canvas, base, edge, 2.0)
	canvas.draw_circle(center + Vector2(0.0, -25.0), 13.0 + pulse * 2.0, Color(edge.r, edge.g, edge.b, 0.16 + pulse * 0.12))
	var font := ThemeDB.fallback_font
	canvas.draw_string(font, center + Vector2(-7.0, -20.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, edge)
	var max_health: int = maxi(1, int(beacon.get("max_health", 1)))
	var health: int = clampi(int(beacon.get("health", 0)), 0, max_health)
	var bar := Rect2(center.x - 19.0, center.y + 10.0, 38.0, 5.0)
	canvas.draw_rect(bar, P.HP_BG, true)
	if health > 0:
		canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(health) / float(max_health), bar.size.y)), edge, true)
	var label: String = str(beacon.get("label", glyph))
	var width: float = 66.0
	var tag := Rect2(center.x - width * 0.5, center.y - 53.0, width, 15.0)
	canvas.draw_rect(tag, Color("#101914", 0.88), true)
	canvas.draw_string(font, tag.position + Vector2(0.0, 11.0), label, HORIZONTAL_ALIGNMENT_CENTER, width, 9, edge)
	if kind == "summer_decoy":
		var warning := Rect2(center.x - 54.0, center.y - 69.0, 108.0, 13.0)
		canvas.draw_rect(warning, Color("#381c17", 0.88), true)
		canvas.draw_string(font, warning.position + Vector2(0.0, 10.0), "摧毁/到期：四向震裂", HORIZONTAL_ALIGNMENT_CENTER, warning.size.x, 8, Color("#ffd0a4"))
	var expires_turn: int = int(beacon.get("expires_turn", -1))
	if expires_turn > 0:
		var remaining: int = maxi(0, expires_turn - controller.turn_number)
		var timer_text: String = "%d回合" % remaining
		canvas.draw_string(font, center + Vector2(-14.0, 25.0), timer_text, HORIZONTAL_ALIGNMENT_CENTER, 28.0, 8, edge)


# --- standee actors ----------------------------------------------------------------

static func _draw_single_actor(canvas: CanvasItem, controller, actor_id: String, actor, base_pos: Vector2, fx_state: Dictionary) -> void:
	if String(actor.archetype) == "mushroom_boss":
		_draw_mushroom_boss(canvas, actor, base_pos, float(fx_state.get("time", 0.0)), float(fx_state.get("hit_flash", {}).get(actor_id, 0.0)))
		_draw_mushroom_boss_hp(canvas, controller, actor, base_pos)
		_draw_overhead_badges(canvas, controller, actor_id, base_pos + Vector2(0.0, -112.0), float(fx_state.get("time", 0.0)))
		return
	if actor.is_downed():
		_draw_downed_actor(canvas, actor, base_pos)
		return

	var t: float = float(fx_state.get("time", 0.0))
	var hit_flashes: Dictionary = fx_state.get("hit_flash", {})
	var lunges: Dictionary = fx_state.get("lunge", {})
	var flash: float = clampf(float(hit_flashes.get(actor_id, 0.0)), 0.0, 1.0)
	var lunge_offset: Vector2 = lunges.get(actor_id, Vector2.ZERO)

	# Hit shake + lunge offset
	var shake_x: float = sin(t * 65.0) * 5.0 * flash if flash > 0.01 else 0.0
	var foot_pos: Vector2 = base_pos + lunge_offset + Vector2(shake_x, 0.0)

	# Ground contact shadow (ellipse approximated as stretched polygon)
	P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 2.0), 22.0, 11.0, P.SHADOW_COLOR, true)

	# Breathing red danger-pressure filter when standing inside an enemy attack tile
	var in_danger: bool = BoardThreatViewScript.is_cell_in_danger(controller, actor.cell)
	var danger_breath: float = (0.5 + 0.5 * sin(t * 4.4)) if in_danger else 0.0

	# Base status rings on the floor beneath the standee
	if in_danger:
		var dr_col := Color(0.98, 0.26, 0.24, 0.35 + 0.45 * danger_breath)
		P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 30.0 + 3.0 * danger_breath, 16.0 + 1.5 * danger_breath, dr_col, false, 2.8)
	if actor.team == "enemy":
		if str(fx_state.get("acting_enemy", "")) == actor_id:
			var act_p: float = 0.65 + 0.35 * sin(t * 9.0)
			P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 32.0 + 4.0 * act_p, 17.5 + 2.0 * act_p, Color(1.0, 0.45, 0.28, 0.92), false, 3.2)
			P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 25.0, 13.5, Color(1.0, 0.88, 0.50, 0.88), false, 2.0)
		elif BoardThreatViewScript.is_actor_focused(controller, fx_state, actor_id):
			P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 29.0, 15.5, P.GOLD_PALE, false, 2.6)
	if actor.team == "player" and actor_id == controller.active_character_id:
		P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 26.0, 14.0, P.RING_ACTIVE, false, 2.2)
	_draw_floor_status_rings(canvas, controller, actor_id, actor, base_pos)

	var switch_alpha := 1.0
	if str(fx_state.get("party_switch_id", "")) == actor_id and float(fx_state.get("party_switch_left", 0.0)) > 0.0:
		var progress := 1.0 - float(fx_state.party_switch_left) / BattleFxState.PARTY_SWITCH_DURATION
		switch_alpha = clampf(progress * 2.0, 0.12, 1.0)
		foot_pos.y -= (1.0 - progress) * 22.0
		P.draw_iso_ellipse(canvas, base_pos, 24.0 + progress * 32.0, 12.0 + progress * 16.0, Color(P.GOLD_LIGHT, 1.0 - progress), false, 3.0)

	# Standee sprite with 4-way isometric facing (front/back + horizontal flip)
	var facing: Dictionary = _compute_facing(controller, actor_id, actor, base_pos, fx_state)
	var use_back: bool = bool(facing["use_back"])
	var flip_h: bool = bool(facing["flip_h"])
	var tex: Texture2D = _resolve_actor_texture(actor, use_back)
	var standee_height := P.STANDEE_HEIGHT
	if tex != null:
		var phase: float = float(abs(actor_id.hash() % 100)) * 0.06
		var breathe: float = 1.0 + 0.022 * sin(t * 2.6 + phase)
		var tex_size: Vector2 = tex.get_size()
		var drawn := ActorArtLayout.standee_size(actor, tex_size, breathe)
		var draw_h: float = drawn.y
		var draw_w: float = drawn.x
		standee_height = draw_h
		var top_y: float = foot_pos.y - draw_h + 7.0
		var base_tint := Color.WHITE
		if in_danger:
			# Soft pulsing red oppressive tint on the character inside hazard tiles
			base_tint = Color.WHITE.lerp(Color(1.26, 0.72, 0.70, 1.0), 0.35 + 0.55 * danger_breath)
		var modulate := base_tint.lerp(Color(1.8, 1.75, 1.65, 1.0), flash)
		modulate.a = switch_alpha
		# Mirror cleanly around the standee's foot center so shadow, feet and HP bar stay aligned
		if flip_h:
			canvas.draw_set_transform(Vector2(foot_pos.x, 0.0), 0.0, Vector2(-1.0, 1.0))
			canvas.draw_texture_rect(tex, Rect2(Vector2(-draw_w * 0.5, top_y), Vector2(draw_w, draw_h)), false, modulate)
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			canvas.draw_texture_rect(tex, Rect2(Vector2(foot_pos.x - draw_w * 0.5, top_y), Vector2(draw_w, draw_h)), false, modulate)
	else:
		_draw_fallback_token(canvas, actor, foot_pos + Vector2(0.0, -24.0), flash)

	# Compact HP + shield bar under feet & overhead mark badges (aligned to token vs standee height)
	_draw_compact_hp_bar(canvas, actor, base_pos + Vector2(0.0, 13.0))
	var badge_y: float = (-standee_height + 2.0) if tex != null else -48.0
	_draw_overhead_badges(canvas, controller, actor_id, foot_pos + Vector2(0.0, badge_y), t)


static func _draw_mushroom_boss(canvas: CanvasItem, actor, base_pos: Vector2, t: float, flash: float) -> void:
	var pulse: float = 0.5 + 0.5 * sin(t * 2.2)
	P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 4.0), 72.0, 38.0, P.SHADOW_COLOR, true)
	# Broad ivory stem, visibly larger than an ordinary tactical standee.
	var stem := PackedVector2Array([
		base_pos + Vector2(-24.0, -6.0), base_pos + Vector2(24.0, -6.0),
		base_pos + Vector2(18.0, -86.0), base_pos + Vector2(-18.0, -86.0),
	])
	canvas.draw_colored_polygon(stem, Color("#d7c7a3").lerp(Color.WHITE, flash * 0.35))
	P.draw_polyline_closed(canvas, stem, Color("#65543f"), 2.0)
	# Oversized red cap, drawn as a smooth polygon so no external art is required.
	var cap_center: Vector2 = base_pos + Vector2(0.0, -91.0 - pulse * 2.0)
	var cap := PackedVector2Array()
	for i in range(40):
		var angle: float = TAU * float(i) / 40.0
		cap.append(cap_center + Vector2(cos(angle) * 78.0, sin(angle) * 38.0))
	var cap_color := Color("#a83232").lerp(Color("#f3a05a"), flash * 0.55)
	canvas.draw_colored_polygon(cap, cap_color)
	P.draw_polyline_closed(canvas, cap, Color("#542323"), 2.4)
	for spot in [Vector2(-42.0, -103.0), Vector2(0.0, -116.0), Vector2(43.0, -100.0), Vector2(-18.0, -80.0), Vector2(28.0, -78.0)]:
		canvas.draw_circle(base_pos + spot, 6.0, Color("#f3dfbd"))
	# Small eyes make the cap read as the boss rather than a terrain prop.
	canvas.draw_circle(base_pos + Vector2(-16.0, -62.0), 4.0, Color("#241b18"))
	canvas.draw_circle(base_pos + Vector2(16.0, -62.0), 4.0, Color("#241b18"))


static func _draw_mushroom_boss_hp(canvas: CanvasItem, controller, actor, base_pos: Vector2) -> void:
	var width: float = 148.0
	var rect := Rect2(base_pos.x - width * 0.5, base_pos.y + 18.0, width, 7.0)
	canvas.draw_rect(rect.grow(1.5), P.HP_BG, true)
	var ratio: float = clampf(float(actor.health) / float(maxi(1, actor.max_health)), 0.0, 1.0)
	if ratio > 0.0:
		canvas.draw_rect(Rect2(rect.position, Vector2(width * ratio, rect.size.y)), P.HP_ENEMY, true)
	var state: Dictionary = controller.mushroom_boss_state
	var title: String = "天才少蘑  %d/%d" % [actor.health, actor.max_health]
	var progress: String = "最终阶段"
	if int(state.get("stage", 1)) < 2:
		progress = "召唤 %d/5  ·  结算 %d/5  ·  击败 %d" % [int(state.get("spawned", 0)), int(state.get("resolved", 0)), int(state.get("defeated", 0))]
	canvas.draw_string(ThemeDB.fallback_font, Vector2(base_pos.x - 88.0, base_pos.y + 39.0), title, HORIZONTAL_ALIGNMENT_CENTER, 176.0, 10, P.TEXT_ON_DARK)
	canvas.draw_string(ThemeDB.fallback_font, Vector2(base_pos.x - 96.0, base_pos.y + 52.0), progress, HORIZONTAL_ALIGNMENT_CENTER, 192.0, 9, P.TEXT_ON_DARK)
	var stats: String = "攻 %d  ·  防 %d  ·  法抗 %d" % [actor.attack, actor.defense, actor.magic_resistance]
	canvas.draw_string(ThemeDB.fallback_font, Vector2(base_pos.x - 96.0, base_pos.y + 64.0), stats, HORIZONTAL_ALIGNMENT_CENTER, 192.0, 9, P.TEXT_ON_DARK)


static func _draw_fallback_token(canvas: CanvasItem, actor, center: Vector2, flash: float) -> void:
	var body_color := P.PLAYER_BODY if actor.team == "player" else P.ENEMY_BODY
	var outline := P.PLAYER_OUTLINE if actor.team == "player" else P.ENEMY_OUTLINE
	body_color = body_color.lerp(Color.WHITE, flash * 0.7)
	canvas.draw_circle(center, 18.0, body_color)
	canvas.draw_arc(center, 18.0, 0.0, TAU, 36, outline, 2.5)
	var glyph: String = actor.glyph
	if glyph.is_empty():
		glyph = "锋" if actor.team == "enemy" else "守"
	canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-7.0, 6.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, P.TEXT_ON_DARK)


static func _draw_downed_actor(canvas: CanvasItem, actor, base_pos: Vector2) -> void:
	P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 2.0), 22.0, 11.0, P.SHADOW_COLOR, true)
	var center := base_pos + Vector2(0.0, -10.0)
	canvas.draw_circle(center, 16.0, P.PLAYER_BODY_DOWNED)
	canvas.draw_arc(center, 16.0, 0.0, TAU, 32, P.PLAYER_OUTLINE_DOWNED, 2.0)
	var glyph: String = actor.glyph if not actor.glyph.is_empty() else "守"
	canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-6.0, 6.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, P.TEXT_DISABLED)
	canvas.draw_line(center + Vector2(-10.0, -10.0), center + Vector2(10.0, 10.0), P.DOWNED_MARK, 2.0)
	canvas.draw_line(center + Vector2(10.0, -10.0), center + Vector2(-10.0, 10.0), P.DOWNED_MARK, 2.0)


static func _draw_floor_status_rings(canvas: CanvasItem, controller, actor_id: String, actor, base_pos: Vector2) -> void:
	if actor.team == "player":
		if actor.shield > 0:
			P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 23.0, 12.0, P.RING_SHIELD, false, 2.5)
		if controller.statuses.has_status(actor_id, &"absolute_guard"):
			P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 30.0, 16.0, P.RING_GUARD, false, 2.8)
		return
	if controller.statuses.has_status(actor_id, &"sakura_petal_mark"):
		P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 27.0, 14.5, P.RING_PETAL, false, 2.5)
	if controller.statuses.has_status(actor_id, &"oathkeeper_mark"):
		P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 23.0, 12.0, P.RING_MARK, false, 2.5)
	if controller.statuses.has_status(actor_id, &"dest_lee_ignition"):
		P.draw_iso_ellipse(canvas, base_pos + Vector2(0.0, 1.0), 25.0, 13.5, Color("#ff7b3b"), false, 2.5)


static func _draw_overhead_badges(canvas: CanvasItem, controller, actor_id: String, top_pos: Vector2, t: float = 0.0) -> void:
	var tags: Array[Dictionary] = []
	var actor = controller.get_actor(actor_id)
	if controller.statuses.has_status(actor_id, &"absolute_guard"):
		tags.append({"text": "守", "color": P.RING_GUARD})
	if actor != null and actor.mushroom_slowed_until_turn >= controller.turn_number:
		tags.append({"text": "缓", "color": Color("#a7c9ee")})
	if controller.statuses.has_status(actor_id, &"oathkeeper_mark"):
		tags.append({"text": "印", "color": P.MARK_LABEL})
	if controller.statuses.has_status(actor_id, &"sakura_petal_mark"):
		tags.append({"text": "香", "color": P.PETAL_LABEL})
	var ign = controller.statuses.get_status(actor_id, &"dest_lee_ignition")
	if ign != null and ign.stacks > 0:
		tags.append({"text": "燃%d" % ign.stacks, "color": Color("#ff8a4c")})
	if actor != null and actor.team == "player":
		var mushroom_state: Dictionary = controller.mushroom_boss_state
		var base_maxima: Dictionary = mushroom_state.get("base_max_health", {})
		var base_max: int = int(base_maxima.get(actor_id, actor.max_health))
		if base_max > actor.max_health:
			tags.append({"text": "蚀", "color": Color("#d5a7ee")})
	if actor != null and String(actor.archetype) == "mushroom_spore":
		tags.append({"text": "孢%d" % int(actor.mushroom_spore_index), "color": Color("#b5f2bd")})
	if actor != null and String(actor.archetype) == "mushroom_boss":
		var mushroom_state: Dictionary = controller.mushroom_boss_state
		var stage_text: String = "最终阶段" if int(mushroom_state.get("stage", 1)) >= 2 else "孢子 %d/5" % int(mushroom_state.get("spawned", 0))
		tags.append({"text": stage_text, "color": Color("#ffbd75")})
	var counter_imminent := false
	if actor != null and actor.team == "enemy":
		var ord_txt: String = BoardThreatViewScript.intent_order_badge(controller, actor_id)
		if not ord_txt.is_empty():
			tags.append({"text": ord_txt, "color": Color("#ffe29a")})
		if actor.armor_layers > 0:
			tags.append({"text": "甲%d" % actor.armor_layers, "color": P.GOLD_PALE})
		elif actor.armor_max > 0 and actor.armor_broken_until_turn >= controller.turn_number:
			tags.append({"text": "破", "color": P.TELEGRAPH_CHARGE_LINE})
		if actor.boss_phase >= 2:
			tags.append({"text": "狂", "color": Color("#ff6b7a")})
		if actor.melee_tolerance > 0:
			counter_imminent = actor.melee_tolerance_max > 0 and actor.melee_tolerance >= actor.melee_tolerance_max - 1
			if not counter_imminent:
				tags.append({"text": "怒%d" % actor.melee_tolerance, "color": Color("#ffb347")})
	if counter_imminent:
		var pulse: float = 0.72 + 0.28 * sin(t * 7.0)
		var pill := Rect2(top_pos.x - 42.0, top_pos.y - 30.0, 84.0, 17.0)
		canvas.draw_rect(pill, Color(0.54, 0.14, 0.08, 0.92 * pulse), true)
		canvas.draw_rect(pill, Color(1.0, 0.68, 0.28, 0.95), false, 1.3)
		canvas.draw_string(ThemeDB.fallback_font, pill.position + Vector2(0.0, 12.5), "⚠ 再近战反击", HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 10, Color("#fff2dc"))
	if tags.is_empty():
		return
	var start_x := top_pos.x - float(tags.size() - 1) * 11.0
	for i in range(tags.size()):
		var p := Vector2(start_x + float(i) * 22.0, top_pos.y)
		canvas.draw_circle(p + Vector2(0.0, -4.0), 9.5, Color(0.08, 0.09, 0.12, 0.88))
		canvas.draw_string(ThemeDB.fallback_font, p + Vector2(-6.5, 1.0), str(tags[i]["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tags[i]["color"])


static func _draw_compact_hp_bar(canvas: CanvasItem, actor, pos: Vector2) -> void:
	var bar_w: float = 42.0
	var bar_h: float = 5.0
	var rect := Rect2(pos.x - bar_w * 0.5, pos.y, bar_w, bar_h)
	canvas.draw_rect(rect.grow(1.0), P.HP_BG, true)
	var ratio: float = clampf(float(actor.health) / float(maxi(1, actor.max_health)), 0.0, 1.0)
	var fill_color := P.HP_PLAYER if actor.team == "player" else P.HP_ENEMY
	if ratio > 0.0:
		canvas.draw_rect(Rect2(rect.position, Vector2(bar_w * ratio, bar_h)), fill_color, true)
	if actor.shield > 0:
		var shield_ratio: float = clampf(float(actor.shield) / float(maxi(1, actor.max_health)), 0.0, 1.0)
		var sh_rect := Rect2(rect.position.x, rect.position.y - 3.0, bar_w * minf(1.0, shield_ratio * 2.5), 2.5)
		canvas.draw_rect(sh_rect, P.HP_SHIELD, true)
	# Enemy AP-driven signature skill charge bar right beneath the HP bar
	if actor.team == "enemy" and actor.skill_charge_max > 0:
		var segs: int = actor.skill_charge_max
		var gap: float = 2.0
		var seg_w: float = (bar_w - gap * float(segs - 1)) / float(segs)
		var full: bool = actor.skill_charge >= segs
		var lit_col := P.TELEGRAPH_CHARGE_LINE if full else P.GOLD_LIGHT
		for i in range(segs):
			var sr := Rect2(rect.position.x + float(i) * (seg_w + gap), rect.end.y + 3.0, seg_w, 3.5)
			canvas.draw_rect(sr, lit_col if i < actor.skill_charge else Color(0.16, 0.18, 0.22, 0.9), true)
	# Melee tolerance bar (2 pips beneath charge bar: glows amber at 1/2 to warn
	# that one more melee hit this turn triggers an immediate counterattack).
	if actor.team == "enemy" and actor.melee_tolerance_max > 0:
		var t_segs: int = actor.melee_tolerance_max
		var t_gap: float = 3.0
		var t_w: float = (bar_w - t_gap * float(t_segs - 1)) / float(t_segs)
		var t_y: float = rect.end.y + 8.5
		for j in range(t_segs):
			var tr := Rect2(rect.position.x + float(j) * (t_w + t_gap), t_y, t_w, 2.8)
			var t_col := Color("#ff9f38") if j < actor.melee_tolerance else Color(0.22, 0.20, 0.18, 0.65)
			canvas.draw_rect(tr, t_col, true)


# --- 4-way facing & sprite loading helpers ---------------------------------------

## Computes whether this standee should use its rear 3/4 sprite and/or mirror
## horizontally so units always face their active target on the isometric board.
static func _compute_facing(controller, actor_id: String, actor, self_pos: Vector2, fx_state: Dictionary) -> Dictionary:
	var target_pos: Vector2 = _find_look_target_pos(controller, actor_id, actor, fx_state)
	var delta: Vector2 = target_pos - self_pos

	if delta.length_squared() < 4.0:
		return {"use_back": false, "flip_h": false}

	var want_back: bool = delta.y < -6.0
	var default_faces_right := ActorArtLayout.source_faces_right(actor, want_back)
	var want_right: bool = delta.x >= 0.0
	var flip_h: bool = (want_right != default_faces_right)
	return {"use_back": want_back, "flip_h": flip_h}


static func _find_look_target_pos(controller, actor_id: String, actor, fx_state: Dictionary) -> Vector2:
	if actor.team == "player":
		# Face hovered enemy first if the player is inspecting/aiming at one
		if fx_state.has("hover_cell"):
			var hcell: Vector2i = fx_state["hover_cell"]
			for other_id in controller.actors:
				var other = controller.actors[other_id]
				if other.team == "enemy" and other.is_alive() and other.occupied_cells().has(hcell):
					return P.cell_center(other.cell)
		# Otherwise face the nearest living enemy
		var best_dist: int = 999
		var best_pos: Vector2 = P.cell_center(actor.cell) + Vector2(40.0, 20.0)
		for other_id in controller.actors:
			var other = controller.actors[other_id]
			if other.team == "enemy" and other.is_alive():
				var d: int = absi(other.cell.x - actor.cell.x) + absi(other.cell.y - actor.cell.y)
				if d < best_dist:
					best_dist = d
					best_pos = P.cell_center(other.cell)
		return best_pos

	# Enemy: face its active telegraph target cell/actor first
	for intent in controller.intents:
		if intent.source_actor_id == actor_id and intent.state == IntentScript.IntentState.ACTIVE:
			if not intent.target_actor_id.is_empty():
				var t_actor = controller.get_actor(intent.target_actor_id)
				if t_actor != null and t_actor.is_alive():
					return P.cell_center(t_actor.cell)
			if intent.action_id != &"wait" and P.is_inside_board(intent.target_cell, controller.grid_size):
				return P.cell_center(intent.target_cell)

	# Fallback: face nearest living player
	var p_best_dist: int = 999
	var p_best_pos: Vector2 = P.cell_center(actor.cell) + Vector2(-40.0, 20.0)
	for other_id in controller.actors:
		var other = controller.actors[other_id]
		if other.team == "player" and other.is_alive():
			var d: int = absi(other.cell.x - actor.cell.x) + absi(other.cell.y - actor.cell.y)
			if d < p_best_dist:
				p_best_dist = d
				p_best_pos = P.cell_center(other.cell)
	return p_best_pos


static func _resolve_actor_texture(actor, prefer_back: bool = false) -> Texture2D:
	if actor.team == "player":
		var explicit_path: String = actor.battlefield_sprite_back_path if prefer_back else actor.battlefield_sprite_path
		if not explicit_path.is_empty():
			var explicit_texture := TextureCache.get_texture(explicit_path)
			if explicit_texture != null:
				return explicit_texture
	var keys: Array[String] = []
	if actor.team == "player":
		if actor.character_id != &"":
			keys.append(String(actor.character_id))
		keys.append(String(actor.actor_id))
	else:
		keys.append(String(actor.archetype))

	var lookup_keys: Array[String] = []
	if prefer_back:
		for k in keys:
			if not k.is_empty():
				lookup_keys.append(k + "_back")
	for k in keys:
		if not k.is_empty():
			lookup_keys.append(k)

	for key in lookup_keys:
		var tex := TextureCache.get_illustration(ACTOR_SPRITE_DIR + key)
		if tex != null:
			return tex
	return null
