extends RefCounted

## 夏之境场地对象渲染：菌丝连线与可破坏目标/诱饵。

const P = preload("res://scripts/ui/theme_palette.gd")


static func draw_mycelium_tethers(canvas: CanvasItem, controller) -> void:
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


static func draw_summer_object(canvas: CanvasItem, controller, cell: Vector2i, beacon: Dictionary, fx_state: Dictionary) -> void:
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

