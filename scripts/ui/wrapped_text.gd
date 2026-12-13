class_name WrappedText
extends RefCounted

static var _value_token := RegEx.create_from_string(r"(?:[+-]?\d+(?:\.\d+)?(?:[×/]\d+)?[%％]?|[a-zA-Z]+|.)[。，、；：！？）】」]*")


## Short item text needs intact percentages and amounts even at narrow widths.
static func value_lines(font: Font, text: String, width: float, size: int) -> Array[String]:
	var lines: Array[String] = []
	for paragraph in text.split("\n"):
		var current := ""
		for token in _value_token.search_all(paragraph):
			var part := token.get_string()
			if not current.is_empty() and font.get_string_size(current + part, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
				lines.append(current)
				current = ""
			current += part
		lines.append(current)
	return lines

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
	if text.is_empty() or max_lines <= 0:
		return lines
	for paragraph in text.split("\n"):
		if paragraph.is_empty():
			lines.append("")
			continue
		var current := ""
		for i in range(paragraph.length()):
			var ch := paragraph.substr(i, 1)
			var trial := current + ch
			if current != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
				lines.append(current)
				current = ch
			else:
				current = trial
		if current != "":
			lines.append(current)
	if lines.size() > max_lines:
		lines.resize(max_lines)
		if ellipsis and not lines.is_empty():
			var last: String = str(lines[lines.size() - 1])
			while last.length() > 1 and font.get_string_size(last + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
				last = last.substr(0, last.length() - 1)
			lines[lines.size() - 1] = last + "…"
	return lines


static func draw(canvas: CanvasItem, font: Font, text: String, pos: Vector2, max_width: float, size: int, color: Color, max_lines: int, ellipsis: bool = true) -> void:
	var lines := split(font, text, max_width, size, max_lines, ellipsis)
	var y := pos.y
	for line in lines:
		canvas.draw_string(font, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		y += float(size) + 6.0
