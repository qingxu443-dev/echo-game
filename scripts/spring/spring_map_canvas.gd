class_name SpringMapCanvas
extends RefCounted

## Geometry and painting for the 春之境 layered graph (分层图重设计 §2.8).
##
## Split out of the map screen when that file crossed the module line budget.
## Everything here is pure layout: given a run, where does each node sit on the
## 1280x720 canvas and what colour is it. Nothing reads input, nothing owns
## state - the screen keeps that, and calls in.
##
## Positions come from `layer`/`slot`, so the same seed always lays out
## identically and a screenshot is a valid bug report.

const P = preload("res://scripts/ui/theme_palette.gd")

## Ten columns from 96 to 1184, rows centred on 384.
const LAYER_X0: float = 96.0
const LAYER_DX: float = 120.9
const ROW_CENTER_Y: float = 384.0
const ROW_DY: float = 104.0
const NODE_W: float = 64.0
const NODE_H: float = 64.0
## Click tolerance: a 64px tile is small on a 1280 screen, so the hit box is
## grown rather than asking the player to aim.
const NODE_HIT_PAD: float = 6.0


## Centre of a node. Rows are centred on ROW_CENTER_Y, so a layer with two nodes
## straddles the middle instead of hanging off the top.
static func node_center(run: SpringRun, place: SpringPlace) -> Vector2:
	var count: int = run.map.nodes_in(place.layer).size()
	var total: float = float(maxi(count - 1, 0)) * ROW_DY
	return Vector2(
		LAYER_X0 + float(place.layer) * LAYER_DX,
		ROW_CENTER_Y - total * 0.5 + float(place.slot) * ROW_DY
	)


static func node_rect(run: SpringRun, place: SpringPlace) -> Rect2:
	return Rect2(node_center(run, place) - Vector2(NODE_W, NODE_H) * 0.5, Vector2(NODE_W, NODE_H))


## The node under a screen point, or null. Hidden nodes are not clickable until
## they have been revealed - they are not drawn either.
static func node_at(run: SpringRun, point: Vector2) -> SpringPlace:
	if run == null or run.map == null:
		return null
	for layer in range(run.map.layer_count()):
		for place in run.map.nodes_in(layer):
			if place.kind == SpringPlace.Kind.HIDDEN and not run.hidden_revealed:
				continue
			if node_rect(run, place).grow(NODE_HIT_PAD).has_point(point):
				return place
	return null


## Edges first, so the node tiles sit on top of their own lines. A walked edge is
## bright and thick; a reachable one is mid; everything else is a faint hint that
## the branch exists - visible, but clearly not taken.
static func draw_edges(view, run: SpringRun) -> void:
	var reachable: Array[StringName] = run.available_next()
	for layer in range(run.map.layer_count() - 1):
		for source in run.map.nodes_in(layer):
			if source.kind == SpringPlace.Kind.HIDDEN and not run.hidden_revealed:
				continue
			for target_id in run.map.next_of(source.id):
				var target: SpringPlace = run.map.node(target_id)
				if target == null:
					continue
				if target.kind == SpringPlace.Kind.HIDDEN and not run.hidden_revealed:
					continue
				var walked: bool = run.visited.has(source.id) and run.visited.has(target.id)
				var open: bool = source.id == run.current_node and reachable.has(target.id)
				var color: Color = P.GOLD * Color(1, 1, 1, 0.75) if walked else (P.CYAN * Color(1, 1, 1, 0.55) if open else Color(0.30, 0.34, 0.35, 0.55))
				view.draw_line(node_center(run, source), node_center(run, target), color, 2.4 if walked else 1.4)


static func draw_nodes(view, run: SpringRun) -> void:
	var font := ThemeDB.fallback_font
	var reachable: Array[StringName] = run.available_next()
	for layer in range(run.map.layer_count()):
		for place in run.map.nodes_in(layer):
			if place.kind == SpringPlace.Kind.HIDDEN and not run.hidden_revealed:
				continue
			var rect := node_rect(run, place)
			var here: bool = place.id == run.current_node
			var selectable: bool = reachable.has(place.id)
			var done: bool = place.one_shot and run.completed.has(place.id)
			view.draw_rect(rect, node_fill(place, here, selectable), true)
			view.draw_rect(rect, node_border(place, here, selectable), false, 2.2 if here else 1.4)
			var glyph_color: Color = P.TEXT_DISABLED if done else glyph_color_of(place.kind)
			if not selectable and not here and not done:
				glyph_color = glyph_color * Color(1, 1, 1, 0.45)
			view.draw_string(font, rect.position + Vector2(rect.size.x * 0.5 - 13.0, 38.0), place.glyph(), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, glyph_color)
			var label: String = run.title_of(place)
			view.draw_string(font, rect.position + Vector2(-14.0, rect.size.y + 14.0), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x + 28.0, 10, P.TEXT_DISABLED if done else P.TEXT_BODY)
			if done:
				view.draw_string(font, rect.position + Vector2(rect.size.x - 18.0, 18.0), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_MUTED)
			if here:
				view.draw_arc(rect.get_center(), NODE_W * 0.75, 0.0, TAU, 28, P.GOLD * Color(1, 1, 1, 0.35), 2.0)


static func node_fill(place: SpringPlace, here: bool, selectable: bool) -> Color:
	var base: Color
	match place.kind:
		SpringPlace.Kind.BOSS:
			base = Color(0.26, 0.18, 0.16, 0.95)
		SpringPlace.Kind.ELITE:
			base = Color(0.22, 0.17, 0.24, 0.95)
		SpringPlace.Kind.BATTLE:
			base = Color(0.19, 0.16, 0.15, 0.95)
		SpringPlace.Kind.EVENT:
			base = Color(0.15, 0.19, 0.20, 0.95)
		SpringPlace.Kind.SHOP:
			base = Color(0.16, 0.19, 0.16, 0.95)
		SpringPlace.Kind.REST:
			base = Color(0.18, 0.18, 0.14, 0.95)
		_:
			base = Color(0.17, 0.17, 0.17, 0.95)
	if here:
		return base.lightened(0.12)
	if selectable:
		return base
	return base.darkened(0.25)


static func node_border(place: SpringPlace, here: bool, selectable: bool) -> Color:
	if here:
		return P.GOLD
	if selectable:
		return glyph_color_of(place.kind) * Color(1, 1, 1, 0.85)
	return Color(0.24, 0.26, 0.26)


static func glyph_color_of(kind: int) -> Color:
	match kind:
		SpringPlace.Kind.BOSS:
			return P.GOLD_LIGHT
		SpringPlace.Kind.ELITE:
			return Color("#c8a0d8")
		SpringPlace.Kind.BATTLE:
			return Color("#d8a08a")
		SpringPlace.Kind.EVENT:
			return P.CYAN
		SpringPlace.Kind.SHOP:
			return Color("#a8c89a")
		SpringPlace.Kind.REST:
			return Color("#c8c090")
		SpringPlace.Kind.HIDDEN:
			return P.TEXT_FAINT
	return P.TEXT_BODY
