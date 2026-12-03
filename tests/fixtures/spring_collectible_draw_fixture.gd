extends Control

## Real CanvasItem fixture for the spring collectible catalogue draw path.
const Overlay = preload("res://scripts/spring/spring_collectible_overlay_view.gd")
const SpringRunScript = preload("res://scripts/spring/spring_run.gd")

const VIEW := Vector2(1280.0, 720.0)
const COLLECTIBLE_PANEL := Rect2(300.0, 100.0, 680.0, 520.0)
const COLLECTIBLES_CLOSE := Rect2(884.0, 126.0, 76.0, 34.0)

var run = SpringRunScript.new()
var collectible_page: int = 0

func _draw() -> void:
	Overlay.draw_collectibles(self)
