@tool
class_name EmblemHalo
extends Control
## The hero portrait's "this is a button" ring: a lit circle just outside the
## emblem rim that swells in as [member strength] rises. [HeroSigilCard] tweens
## it on hover. Chrome gold like the card's badge and level tab, so it reads as
## the card's affordance, not as the hero's colour or a build segment.

## Authored LDR hue; lifted to the VALUE tier in [method _draw].
@export var halo_color: Color = Color(0.9, 0.75, 0.4):
	set(v):
		halo_color = v
		queue_redraw()
## 0 = invisible, 1 = fully out.
@export_range(0.0, 1.0, 0.01) var strength: float = 0.0:
	set(v):
		strength = v
		queue_redraw()
## Gap (px) between the control's edge and the halo at full strength. Tentative.
@export_range(0.0, 16.0, 0.5) var reach_px: float = 5.0:
	set(v):
		reach_px = v
		queue_redraw()
@export_range(0.5, 8.0, 0.5) var width: float = 2.0:
	set(v):
		width = v
		queue_redraw()


func _draw() -> void:
	if strength <= 0.0:
		return
	var lit := Emissive.at(halo_color, Emissive.VALUE)
	var radius := minf(size.x, size.y) * 0.5 + reach_px * strength
	draw_arc(size * 0.5, radius, 0.0, TAU, 64, Color(lit, strength), width, true)
	# A faint inner wash so the whole portrait lifts, not just its outline.
	draw_circle(size * 0.5, radius, Color(halo_color, 0.08 * strength))
