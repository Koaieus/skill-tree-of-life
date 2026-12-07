@tool
class_name HpNumbers
extends Control

## The [HealthBar]'s `current / max` child: paints the string itself, so there
## is no `Label` per bar, and is repainted only while the bar and its numbers
## are shown. Authored in `health_bar.tscn`; the bar pushes text and look.

var _text := ""
var _above := true
var _size := 9
var _shift := Vector2.ZERO


func set_text(t: String) -> void:
	if t == _text:
		return
	_text = t
	queue_redraw()


func text() -> String:
	return _text


func set_look(above: bool, font_size: int, shift: Vector2) -> void:
	_above = above
	_size = font_size
	_shift = shift
	queue_redraw()


func _draw() -> void:
	if _text.is_empty():
		return
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_CENTER, -1, _size)
	var y := -3.0 if _above else (size.y + font.get_ascent(_size) - font.get_descent(_size)) * 0.5
	var pos := Vector2((size.x - w.x) * 0.5, y) + _shift
	# Plain text, no HDR lift: a shadow keeps it legible over the bar.
	draw_string(font, pos + Vector2(1, 1), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, Color(0, 0, 0, 0.8))
	draw_string(font, pos, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, Color.WHITE)
