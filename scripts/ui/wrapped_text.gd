class_name WrappedText
extends RefCounted

## Character-level wrapping for canvas-drawn text.
##
## HudView and SettlementView each carried their own copy of this loop, and the two
## had already drifted: one appended "…" when it truncated, the other cut the text
## off silently. Wrapping is presentation logic, not view-specific, so it lives here
## once and both views call it.

## Splits `text` into lines that fit `max_width` at `size`, keeping at most
## `max_lines`. When the text does not fit, the last kept line gains "…" unless
## `ellipsis` is false - truncation without a marker reads as a rendering bug.
static func split(font: Font, text: String, max_width: float, size: int, max_lines: int, ellipsis: bool = true) -> Array[String]:
	var lines: Array[String] = []
	var current := ""
	for i in range(text.length()):
		var ch := text.substr(i, 1)
		var trial := current + ch
		if current != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
			lines.append(current)
			current = ch
		else:
			current = trial
	if current != "":
		lines.append(current)
	if lines.size() > maxi(0, max_lines):
		var truncated := lines.size() > max_lines
		lines.resize(maxi(0, max_lines))
		if truncated and ellipsis and not lines.is_empty():
			lines[lines.size() - 1] = str(lines[lines.size() - 1]) + "…"
	return lines


static func draw(canvas: CanvasItem, font: Font, text: String, pos: Vector2, max_width: float, size: int, color: Color, max_lines: int, ellipsis: bool = true) -> void:
	var lines := split(font, text, max_width, size, max_lines, ellipsis)
	var y := pos.y
	for line in lines:
		canvas.draw_string(font, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		y += float(size) + 6.0
