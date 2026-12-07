@tool
class_name NodeLook
extends Resource
## What a [NodeVisualsComposite] draws: geometry, both identity tints and the
## stake dial, as ONE object. The composite reads it and never writes it.
##
## A composite has two slots: its own exported [member NodeVisualsComposite.look]
## (authored in its scene, or a bespoke look in a standalone scene) and an
## unsaved [member NodeVisualsComposite.driven_look] a host hands over once and
## then mutates field by field. The driven look wins whole — there is no
## per-field merge, so a host fills every field. A board node's look is
## authored on the [SkillNode] root, never on its embedded composite.
## See docs/domain/skillnode-visuals.md "Identity contract".
##
## Every setter returns early on an unchanged value and otherwise emits
## `changed`, which is how the composite re-syncs: a host sync that changes
## nothing costs nothing.

## The rim's outer radius — also the node radius every child part is configured with.
@export_range(0.0, 128.0, 0.5) var radius: float = 32.0:
	set(value):
		if radius == value:
			return
		radius = value
		emit_changed()

## Pit/disc edge — shared by InnerDisk.disk_radius (the carve glyph scales its
## own circumradius relative to this same radius) and RimRing.inner_radius.
@export_range(0.0, 128.0, 0.5) var inner_radius: float = 24.0:
	set(value):
		if inner_radius == value:
			return
		inner_radius = value
		emit_changed()

## Interior bevel control point of the rim (see rim_ring.gd). 0.0 standalone —
## NOT rim_ring.gd's own 28.0, because every rim judged so far rendered at 0.0;
## a [SkillNode] drives it to `radius - SkillNode.RIM_CREST_INSET`. What it
## should be is an open owner call (triage B9), so the value is untouched here.
@export_range(0.0, 128.0, 0.5) var crest_r: float = 0.0:
	set(value):
		if crest_r == value:
			return
		crest_r = value
		emit_changed()

## The allocating entity's colour ("this is MINE").
@export var entity_tint: Color = Color(0.291, 0.5892, 1.0):
	set(value):
		if entity_tint == value:
			return
		entity_tint = value
		emit_changed()

## The node's persistent type identity, legible whether or not it is owned.
@export var archetype_tint: Color = Color(0.65, 0.67, 0.72):
	set(value):
		if archetype_tint == value:
			return
		archetype_tint = value
		emit_changed()

## Max allocation slots — 1 for the common case, up to
## [constant NodeVisualsComposite.MAX_STAKE_CAP].
@export_range(1, 4, 1) var stake_level: int = 1:
	set(value):
		if stake_level == value:
			return
		stake_level = value
		emit_changed()

## Current fill count (0..stake_level); the composite derives `allocated` from it.
@export_range(0, 4, 1) var allocation_level: int = 0:
	set(value):
		if allocation_level == value:
			return
		allocation_level = value
		emit_changed()
