@tool
class_name EdgeHighlightOverlay
extends Node2D

## World-space overlay that paints edge highlights for the [b]active highlight
## provider[/b] (see [HighlightController]) — the [RangeVisual] (rings + edges)
## a provider hands back from [method HighlightProvider.get_range_visual].
## Magic plans populate it from a [RangeFinder]; core-move populates it with its
## reachable / on-route edges. One overlay, many providers.
##
## A ring that carries an [member RangeVisual.Ring.identity] is an element's
## shape (a Fire reach), not a range circle: it is drawn with the stock ring in
## that identity's tint at the [code]shape_ring_*[/code] knobs, over a faint
## wash of the tint this overlay draws itself. Any other ring is the
## provider's range circle, untouched.
##
## Per-edge colour comes from [member RangeVisual.EdgeEntry.role]: NONE keeps
## the finder scene's stock golden look (attack ranges unchanged); other roles
## map through [member ROLE_COLORS]. Mounted as a child of [Graph] below
## [NodeHighlightOverlay] so node status rings keep painting on top.

const _DEFAULT_EDGE_SCENE: PackedScene = preload("res://attack/range_finder/visuals/range_edge.tscn")
const _DEFAULT_RING_SCENE: PackedScene = preload("res://attack/range_finder/visuals/range_ring.tscn")
const _AIM_SHAPE_SCENE: PackedScene = preload("res://attack/range_finder/visuals/aim_shape.tscn")

## Role → edge colour. Absent role (incl. NONE) → leave the edge scene's own
## default colour untouched (the finder's golden range tint).
const ROLE_COLORS: Dictionary[int, Color] = {
	HighlightProvider.HighlightRole.PATH:        Color(0.3, 0.9, 0.85, 0.65),
	HighlightProvider.HighlightRole.REACHABLE:   Color(0.3, 0.9, 0.85, 0.65),
	HighlightProvider.HighlightRole.PROPAGATION: Color(1.0, 0.25, 0.2, 0.8),
}

@export var highlight_controller: HighlightController
@export var graph: Graph

## Drives the scaling behaviour of every instantiated [RangeEdgeVisual] —
## edge scenes pick this up via [member RangeEdgeVisual.scaling_mode].
@export var edge_scaling_mode: RangeEdgeVisual.ScalingMode = RangeEdgeVisual.ScalingMode.DIM_BY_REMAINING

@export_group("Shape ring")
## Stroke of an element's shape ring, in px; a range circle's is 1.5.
## Tentative, easy to change.
@export_range(0.5, 12.0, 0.1) var shape_ring_width: float = 3.0:
	set(value):
		shape_ring_width = value
		_repaint_shapes()
## How lit the shape ring's tint reads. Tentative, easy to change.
@export var shape_ring_tier: Emissive.Tier = Emissive.Tier.LABEL:
	set(value):
		shape_ring_tier = value
		_repaint_shapes()
## Alpha of the wash of the tint inside the disc; 0 draws none. Tentative,
## easy to change.
@export_range(0.0, 0.5, 0.01) var shape_ring_fill_alpha: float = 0.06:
	set(value):
		shape_ring_fill_alpha = value
		queue_redraw()

## The shape discs of the last rebuild, for [method _draw]'s wash: each
## [code][centre (local), radius, tint][/code].
var _shape_discs: Array[Array] = []


func _ready() -> void:
	if highlight_controller == null:
		push_warning("EdgeHighlightOverlay missing highlight_controller; nothing to paint")
		return
	highlight_controller.provider_changed.connect(_on_repaint_needed.unbind(1))
	highlight_controller.provider_state_changed.connect(_on_repaint_needed)


func _on_repaint_needed() -> void:
	_rebuild()


## A shape-ring knob moved: the rings are children, so they are rebuilt.
func _repaint_shapes() -> void:
	if is_inside_tree():
		_rebuild()


func _draw() -> void:
	if shape_ring_fill_alpha <= 0.0:
		return
	for disc in _shape_discs:
		var wash: Color = disc[2]
		wash.a = shape_ring_fill_alpha
		draw_circle(disc[0], disc[1], wash)


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_shape_discs.clear()
	queue_redraw()
	if highlight_controller == null:
		return
	var provider := highlight_controller.provider
	if provider == null:
		return
	var visual := provider.get_range_visual()
	if visual == null or visual.is_empty():
		return
	var ring_scene: PackedScene = _provider_scene(provider, true)
	var edge_scene: PackedScene = _provider_scene(provider, false)
	for ring_data in visual.rings:
		# A shape is not the finder's reach: it takes the stock ring whatever
		# scene the provider's finder carries.
		var is_shape := ring_data.identity != null
		var scene := _DEFAULT_RING_SCENE if is_shape else ring_scene
		if scene == null:
			continue
		var ring: RangeRing = scene.instantiate() as RangeRing
		if ring == null:
			continue
		add_child(ring)
		# `to_local` for the same reason [NodeHighlightOverlay] uses it: a
		# difference of global points is a screen-space delta, and the ring is
		# positioned in this overlay's local space.
		var centre := to_local(ring_data.position)
		ring.configure(centre, ring_data.radius)
		if is_shape:
			# On the instance's draw colour, never a material of its own.
			ring.color = Emissive.at(ring_data.identity.tint, Emissive.stops(shape_ring_tier))
			ring.line_width = shape_ring_width
			_shape_discs.append([centre, ring_data.radius, ring_data.identity.tint])
	for shape_data in visual.shapes:
		var sv := _AIM_SHAPE_SCENE.instantiate() as AimShapeVisual
		add_child(sv)
		sv.configure(to_local(shape_data.origin), shape_data.angle, shape_data.length, shape_data.shape)
	for edge_data in visual.edges:
		if edge_scene == null:
			continue
		var ev: RangeEdgeVisual = edge_scene.instantiate() as RangeEdgeVisual
		if ev == null:
			continue
		ev.scaling_mode = edge_scaling_mode
		add_child(ev)
		ev.configure(edge_data.edge, edge_data.hops_remaining, edge_data.max_hops)
		if ROLE_COLORS.has(edge_data.role):
			ev.color = ROLE_COLORS[edge_data.role]


## Scene to instantiate for this provider's rings / edges. Magic plans carry
## bespoke finder scenes; everything else (core-move) uses the stock defaults.
func _provider_scene(provider: HighlightProvider, want_ring: bool) -> PackedScene:
	if provider is MagicAttackPlan:
		var mp := provider as MagicAttackPlan
		# Through the virtual, never the `NodeTargeting` property: this field
		# is typed [Targeting], so a bare `.range_finder` read is a crash the
		# day a second subclass ships.
		var f: RangeFinder = mp.spell.targeting.get_range_finder() \
				if mp.spell != null and mp.spell.targeting != null else null
		if f != null:
			return f.ring_scene if want_ring else f.edge_scene
	return _DEFAULT_RING_SCENE if want_ring else _DEFAULT_EDGE_SCENE
