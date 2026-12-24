@tool
class_name ReachMark
extends Node2D

## Where a volley's reach will land, drawn on the board while the volley is on
## its way: a Fire reach's ring at the target, or a small ring on every hostile
## node of a Lightning reach's hop ball. The reach alone, as the tray's ring
## draws it, never its sum with a primed target.
##
## Presentation only. Everything is read once, in [method setup]: a kill or a
## capture mid-flight does not redraw what was announced, and nobody has to keep
## the plan's target. No seen filter: like the blast it announces, it draws over
## the fog. Knobs are tentative defaults, easy to change.

const _SEGMENTS := 96
## Radius of the stand-in ring an opened scene shows, so the knobs have
## something to act on.
const _PREVIEW_RADIUS := 120.0

## The glow tier of the mark; below the blast's, so the strike reads as the event.
@export var emissive_tier: Emissive.Tier = Emissive.Tier.LABEL:
	set(value):
		emissive_tier = value
		queue_redraw()
## Stroke width in world px.
@export_range(0.5, 8.0, 0.1) var thickness: float = 1.5:
	set(value):
		thickness = value
		queue_redraw()
## A marked node's ring, as a multiple of the node's radius.
@export_range(1.0, 2.0, 0.05) var node_ring_scale: float = 1.25:
	set(value):
		node_ring_scale = value
		queue_redraw()
## Seconds the mark takes to fade in; 0 shows it at once.
@export_range(0.0, 1.0, 0.05) var fade_in: float = 0.2:
	set(value):
		fade_in = value
		queue_redraw()

## The reach's one ring (Fire), or null.
var ring: RangeVisual.Ring = null
## The nodes that wear a ring each (Lightning); empty for a reach with a [member ring].
var marked_nodes: Array[SkillNode] = []

var _tint := Color.WHITE
var _is_set_up := false


## Mark [param reach] in [param tint]: its ring, or its nodes hostile to
## [param attacker]. Call it in the tree, once.
func setup(reach: ShapeReach, tint: Color, attacker: Entity) -> void:
	_is_set_up = true
	_tint = tint
	ring = reach.ring
	marked_nodes.clear()
	# A ring reach fills `nodes` too; its ring already says it all.
	if ring == null:
		for node in reach.nodes:
			if node.ownership_bit(attacker) == SkillNode.Ownership.HOSTILE:
				marked_nodes.append(node)
	queue_redraw()
	if fade_in > 0.0:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, fade_in)


func _draw() -> void:
	# `at`, as the tray's shape ring: the two are the same ring before and
	# after the launch.
	var color := Emissive.at(_tint, Emissive.stops(emissive_tier))
	if ring != null:
		_draw_ring(to_local(ring.position), ring.radius, color)
	for node in marked_nodes:
		if is_instance_valid(node):
			_draw_ring(to_local(node.global_position), node.radius * node_ring_scale, color)
	if not _is_set_up and Engine.is_editor_hint():
		_draw_ring(Vector2.ZERO, _PREVIEW_RADIUS, color)


func _draw_ring(centre: Vector2, radius: float, color: Color) -> void:
	draw_arc(centre, radius, 0.0, TAU, _SEGMENTS, color, thickness, true)
