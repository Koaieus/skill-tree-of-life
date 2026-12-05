@tool
class_name EmblemRing
extends Control
## Conic-gradient-look ring for the Hero Sigil Card's class emblem. No conic
## fill exists on [GradientTexture2D] in Godot 4, so this draws N arc wedges
## with alpha ramping around the sweep — cheaper than a shader and just as
## rotatable (the parent [HeroSigilCard] spins the whole node every frame).
##
## Given [member arcs] it is the hero's build instead: one solid segment per
## aspect bought into, in that aspect's hue, and hovering a segment names it.

## Authored fallback hue, in plain LDR sRGB. [method _draw] lifts it to the
## VALUE tier itself (#390 — a thin ring needs the full stop to read at all,
## `docs/domain/hdr-color.md`: coverage is half the effect). The lift lives in
## `_draw` and NOT in this default on purpose: a computed default is a derived
## value, and the editor bakes those back into the `.tscn` to be re-lifted on
## the next load (`.claude/rules/gdscript-pitfalls.md`).
@export var ring_color: Color = Color(0.9, 0.75, 0.4):
	set(v):
		ring_color = v
		queue_redraw()

## Identity colour of whoever is bound — the ring is the hero's emblem, so it
## carries ownership, exactly as [SkillNodeVisual]'s `entity_tint` does on the
## board. Written at runtime by [method HeroSigilCard.bind] from
## [member Entity.color]; a plain var rather than an `@export` because it is
## runtime identity, not authored content. Alpha 0 means "nobody bound" and
## the ring falls back to [member ring_color].
var entity_tint: Color = Color(0, 0, 0, 0):
	set(v):
		entity_tint = v
		queue_redraw()

@export_range(2.0, 20.0, 0.5) var ring_width: float = 4.0:
	set(v):
		ring_width = v
		queue_redraw()

@export_range(8, 128, 1) var segment_count: int = 48:
	set(v):
		segment_count = v
		queue_redraw()

## The build the rim wears, from [method RingSilhouette.arcs]; empty draws the
## plain identity ring.
var arcs: Array[RingArc] = []:
	set(v):
		arcs = v
		queue_redraw()

## Slack either side of the stroke that still counts as hovering it.
const _HOVER_SLOP_PX := 3.0
## Degrees of arc per polyline point of a segment.
const _DEG_PER_POINT := 4.0


func _ready() -> void:
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)

## The hue actually drawn: the bound identity when there is one, else the
## authored fallback — lifted to the VALUE tier here rather than stored.
##
## The two take DIFFERENT lifts on purpose. An identity colour is arbitrary, so
## it goes through [method Emissive.tint], whose whole job is making any hue
## read as equally lit at the same tier. The authored gold keeps [method
## Emissive.at]: that is the exact value it shipped at, and `tint` would run it
## ~1.3x hotter (its luminance is 0.55, so the rescale is a real lift, not a
## no-op). Neither uses `tint_peak` — a 4px stroke is the thin-mark case.
func _lit_color() -> Color:
	if entity_tint.a > 0.0:
		return Emissive.tint(entity_tint, Emissive.VALUE)
	return Emissive.at(ring_color, Emissive.VALUE)


func _draw() -> void:
	var center := size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - ring_width * 0.5
	if radius <= 0.0:
		return
	if not arcs.is_empty():
		for arc in arcs:
			var points := maxi(2, ceili(arc.sweep() / _DEG_PER_POINT) + 1)
			draw_arc(center, radius, _angle(arc.start_deg), _angle(arc.end_deg), points,
					Emissive.tint(arc.identity.tint, Emissive.VALUE), ring_width, true)
		return
	var lit := _lit_color()
	for i in segment_count:
		var t0 := float(i) / float(segment_count)
		var t1 := float(i + 1) / float(segment_count)
		var alpha := lit.a * t0
		var col := Color(lit.r, lit.g, lit.b, alpha)
		draw_arc(center, radius, t0 * TAU, t1 * TAU, 2, col, ring_width, true)


## Degrees clockwise from 12 o'clock to a `draw_arc` angle.
func _angle(deg: float) -> float:
	return deg_to_rad(deg) - PI / 2.0


## The segment whose stroke is under `local_pos`, or null.
func arc_at(local_pos: Vector2) -> RingArc:
	var offset := local_pos - size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - ring_width * 0.5
	if absf(offset.length() - radius) > ring_width * 0.5 + _HOVER_SLOP_PX:
		return null
	var deg := fposmod(rad_to_deg(offset.angle()) + 90.0, 360.0)
	for arc in arcs:
		if arc.contains(deg):
			return arc
	return null


func _get_tooltip(at_position: Vector2) -> String:
	var arc := arc_at(at_position)
	return "%s %d" % [arc.identity.noun, arc.value] if arc != null else ""
