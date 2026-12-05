@tool
class_name RingCore
extends Node2D
## The inner ring's centre as [RingView] draws it: the hero's own core — their
## colour, their class [Sigil] (the mark on the portrait that opens the ring) —
## on a dark disc every spoke grows out of. [member active] breathes a halo
## while the hero has a point to spend; [member hovered] lifts the rim.
## Presentation only: plain values in, never an Entity.

## The centre node's authored radius; the core draws [member scale_up] larger.
@export var radius: float = 24.0:
	set(v):
		radius = v
		queue_redraw()
## How much larger than a cell the core draws. Tentative.
@export_range(1.0, 3.0, 0.05) var scale_up: float = 1.6:
	set(v):
		scale_up = v
		queue_redraw()
## The hero's identity colour, plain LDR; alpha 0 = nobody bound (neutral).
@export var tint: Color = Color(0, 0, 0, 0):
	set(v):
		tint = v
		queue_redraw()
## The hero's class mark; null draws a plain pip.
@export var sigil: Sigil = null:
	set(v):
		sigil = v
		queue_redraw()
## A point is waiting to be spent: the halo breathes.
@export var active: bool = false:
	set(v):
		active = v
		set_process(v)
		queue_redraw()
@export var hovered: bool = false:
	set(v):
		hovered = v
		queue_redraw()
## The disc behind the mark; hides the spokes' inner ends.
@export var disc_color: Color = Color(0.05, 0.06, 0.1):
	set(v):
		disc_color = v
		queue_redraw()
@export_range(0.5, 12.0, 0.5) var rim_width: float = 3.0:
	set(v):
		rim_width = v
		queue_redraw()
## Seconds per halo breath. Tentative.
@export_range(0.2, 6.0, 0.1) var breath_s: float = 1.8
## How far (in drawn radii) the halo swells at the top of a breath. Tentative.
@export_range(0.0, 1.0, 0.01) var breath_reach: float = 0.3

var _phase := 0.0


func _ready() -> void:
	set_process(active)


## The radius the core is actually drawn (and hit-tested) at.
func drawn_radius() -> float:
	return radius * scale_up


func _process(delta: float) -> void:
	_phase = fposmod(_phase + delta / maxf(breath_s, 0.01), 1.0)
	queue_redraw()


func _base() -> Color:
	return Color(tint.r, tint.g, tint.b) if tint.a > 0.0 else Emissive.NEUTRAL


func _draw() -> void:
	var r := drawn_radius()
	var base := _base()
	var lit := Emissive.tint(base, Emissive.ALERT if hovered else Emissive.VALUE)
	if active:
		# One ring swelling outward and fading — "something to do here".
		var t := _phase
		var halo := Color(lit, 1.0 - t)
		draw_arc(Vector2.ZERO, r * (1.0 + breath_reach * t) + rim_width, 0.0, TAU, 64,
				halo, rim_width * 0.75, true)
	draw_circle(Vector2.ZERO, r, disc_color)
	draw_circle(Vector2.ZERO, r, Color(base, 0.16))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, lit if (active or hovered) else base,
			rim_width, true)
	var mark := lit if active or hovered else base
	var pts := sigil.points(r * 0.55) if sigil != null else PackedVector2Array()
	if pts.is_empty():
		draw_circle(Vector2.ZERO, r * 0.22, mark)
		return
	if sigil.closed:
		draw_colored_polygon(pts, Color(mark, 0.2))
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, mark, rim_width * 0.75, true)
	else:
		draw_polyline(pts, mark, rim_width * 0.75, true)
