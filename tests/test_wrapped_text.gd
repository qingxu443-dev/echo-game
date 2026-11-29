extends "res://tests/framework/test_case.gd"

## WrappedText replaced two copies of the same loop that had already drifted: one
## appended "…" when truncating, the other cut the text off silently. These pins
## lock the shared behaviour so the drift cannot come back.

const SAMPLE: String = "裁决印记消耗一点行动点，对直线上的敌人造成防御力伤害并挂上易伤印记"


func _run() -> void:
	var font: Font = ThemeDB.fallback_font
	_test_short_text_stays_on_one_line(font)
	_test_every_line_fits_the_width(font)
	_test_truncation_marks_the_last_line(font)
	_test_truncation_marker_can_be_disabled(font)
	_test_empty_text_produces_no_lines(font)
	_report()


func _test_short_text_stays_on_one_line(font: Font) -> void:
	var lines: Array[String] = WrappedText.split(font, "短文本", 400.0, 14, 3)
	_check(lines.size() == 1, "text that fits stays on one line")
	_check(lines[0] == "短文本", "the single line keeps the original text")


func _test_every_line_fits_the_width(font: Font) -> void:
	var max_width: float = 120.0
	var lines: Array[String] = WrappedText.split(font, SAMPLE, max_width, 14, 10)
	_check(lines.size() > 1, "a long paragraph wraps into several lines")
	var widest: float = 0.0
	for line in lines:
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
	_check(widest <= max_width, "no wrapped line is wider than the limit", "widest=%.1f limit=%.1f" % [widest, max_width])


func _test_truncation_marks_the_last_line(font: Font) -> void:
	var lines: Array[String] = WrappedText.split(font, SAMPLE, 120.0, 14, 2)
	_check(lines.size() == 2, "the line budget is respected")
	_check(str(lines[1]).ends_with("…"), "a truncated line ends with an ellipsis instead of being cut silently")


func _test_truncation_marker_can_be_disabled(font: Font) -> void:
	var lines: Array[String] = WrappedText.split(font, SAMPLE, 120.0, 14, 2, false)
	_check(lines.size() == 2, "the line budget still applies without the marker")
	_check(not str(lines[1]).ends_with("…"), "the ellipsis is omitted when the caller asks for it")


func _test_empty_text_produces_no_lines(font: Font) -> void:
	var lines: Array[String] = WrappedText.split(font, "", 200.0, 14, 3)
	_check(lines.is_empty(), "empty text produces no lines to draw")
