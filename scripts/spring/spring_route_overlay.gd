class_name SpringRouteOverlay
extends RefCounted

## Hard-mode overlay for 春之境 (定轨一笔画).
##
## The 5x5 version drew a drag stroke across cells and marched it. The layered
## graph has no cells, and the chain picker that replaces it has not been built
## yet, so this module is deliberately inert: the map screen refuses the mode and
## tells the player why. Keeping the entry points (instead of deleting the file)
## means the view keeps one call site per hook and the picker can slot in without
## another round of view surgery.
##
## What is left is the mode badge, which still has to say something when a save
## carries `hard_mode = true` from before the redesign.

const BADGE_TEXT: String = "困难模式改版中 · 本局按普通模式进行"


## Hard mode is refused until the chain picker exists (§1.8).
static func is_available() -> bool:
	return false


static func tick_auto_march(_view, _run, _delta: float) -> void:
	pass


static func draw_mode_badge(view, run) -> void:
	if run == null or run.route_plan == null or not run.route_plan.hard_mode:
		return
	var font := ThemeDB.fallback_font
	view.draw_string(font, Vector2(36.0, 96.0), BADGE_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.72, 0.66, 0.55))


static func draw_route_on_grid(_view, _canvas, _run, _elapsed: float) -> void:
	pass


static func handle_gui_event(_view, _run, _event: InputEvent) -> bool:
	return false


static func draw_bottom_controls(_view, _run) -> bool:
	return false
