@tool
extends SkillNodeVisual
## Orchestration scene composing all SkillNode-visual components (children are
## scene-composed in node_visuals_composite.tscn). Forwards the knobs that must
## stay in sync across children — all read off one [NodeLook] (identity tints,
## allocation, rim radii, stake) and is the sole authority on the node's identity. The shelved
## RuneRing encoder is not instanced here.
## See docs/domain/skillnode-visuals.md "Identity contract".

const MAX_STAKE_CAP := 4

## The disk is sized this many px LARGER than the look's inner_radius so its faded outer
## edge tucks UNDER the rim (drawn above it), instead of leaving a ~1px
## transparent seam where the disk has faded out but the rim's inner AA hasn't
## filled in yet — the dark background was peeking through that ring. The rim
## hides the overlap, so the disk still reads as ending at inner_radius.
const DISK_RIM_OVERLAP := 1.5

## Rim [member RimRing.tint_mix] by allocation: an allocated node's rim reads as
## fully the archetype identity; an unallocated one mostly as the rim's own
## bronze/gold metal with only a hint of tint (never flat gray — the design doc
## is explicit). The disk carries entity color, the rim carries archetype — so
## the rim "activating" toward its archetype hue on allocation is a second,
## independent allocation read alongside the disk lighting up.
##
## The swing WAS 0.3 → 1.0. It is now 0.8 → 0.9: both states are deliberately
## far more colourful, because the tinted rim is what makes a node legible at
## board zoom — bronze-dominant at 0.3 did not read. Confirmed as intended by
## the owner 2026-08-14; the paragraph that used to sit here claimed #341 "kept
## these two ratios as-is" and pointed at a test pinning 0.3, both of which had
## been false since whoever retuned them for visibility.
##
## So allocation is now a NARROW tint step (0.8 → 0.9) carried mostly by other
## channels — the disk lighting up, RimRing._effective_tint's saturate/brighten,
## and the additive fill glow. Don't widen it back for contrast without checking
## legibility at 500-2500 nodes first; the unallocated end is the constraint.
const FILLED_TINT_MIX := 0.9
const UNFILLED_TINT_MIX := 0.8

## The composite's OWN look — authored in node_visuals_composite.tscn, or a
## bespoke look in a standalone scene (the visuals panel). Null draws with
## [NodeLook]'s defaults. Ignored whole while [member driven_look] is set.
## Never mutated here: the scene's look is one object shared by every instance.
@export var look: NodeLook:
	set(value):
		if look == value:
			return
		look = value
		_rebind_look()

## A host's live look (SkillNode, MenuNodeView), handed over once and then
## mutated field by field; its `changed` re-syncs every child. Unsaved by
## construction — a plain var — so no host scene stores what it pushes. It wins
## whole over [member look]: no per-field merge.
var driven_look: NodeLook:
	set(value):
		if driven_look == value:
			return
		driven_look = value
		_rebind_look()

## Drawn when both slots are null; private, never written into [member look].
var _fallback_look := NodeLook.new()
## The look whose `changed` is connected right now.
var _bound_look: NodeLook = null
## True while the fan-out writes the inherited identity fields, whose base
## setters re-enter [method _on_identity_changed].
var _writing_look: bool = false

## On the composite the inherited part fields carry the effective look's value:
## written by the fan-out, never stored nor shown in the inspector.
const _LOOK_DRIVEN_PROPS: Array[StringName] = [
	&"radius", &"entity_tint", &"archetype_tint", &"allocated",
]


## The central-emblem shape this composite carves — the ONE knob for previewing
## a shape, on the node you'd expect to find it on. Authoring this in
## skill_node.tscn or the node-visuals panel gives live in-editor feedback.
## The composite composes and ROUTES it down to the leaf [InnerDisk]'s own
## authored [member InnerDisk.carve_shape] — it doesn't interpret it, same as it
## doesn't interpret entity_tint for its children. Before this export existed
## the only shape control was [InnerDisk]'s scalar carve knobs, which are
## documented as standalone-preview fallbacks that [method set_carve]
## overwrites — so a designer's inspector edit silently reverted the moment
## anything resynced.
##
## RUNTIME PRECEDENCE: [SkillNode] pushes a fully RESOLVED carve through
## [method set_carve] on every `_sync_visuals()`, and that resolution (archetype
## vs. keystone vs. spell, by priority — see [EmblemResolver]) wins. This export
## is the authored default that stands in when nothing has resolved a carve yet,
## which is exactly the in-editor and standalone-panel case.
@export var carve_shape: CarveShape = null:
	set(value):
		if carve_shape == value:
			return
		carve_shape = value
		_apply_carve_shape()

## Whether [method _apply_carve_shape] has pushed a shape down to InnerDisk.
## Distinguishes "never authored a shape" (leave the disk's own authored
## [member InnerDisk.carve_shape] alone) from "authored one, then cleared it"
## (actually clear the carve).
var _applied_a_shape: bool = false

# Cached child refs — `%Name` compiles to a scene-tree lookup, and the _sync_*
# paths below run on every radius / owner / allocation change, so resolve once.
# NOTE: these are `@onready` (null until in-tree) and so must NOT be used by
# `_apply_sensed`, which runs pre-tree — it resolves by direct child path, see
# there.
@onready var _inner_disk := %InnerDisk
@onready var _rim_ring := %RimRing
# CorePresence is its own reusable scene (shared with the core-move drag
# ghost), so its CoreSigilBloom is resolved by direct child path off it, never
# `%Name`. CorePresence is itself a child of the identity fan-out and re-pushes
# into whatever look its slot wears.
@onready var _core_presence := %CorePresence
@onready var _core_sigil_bloom := _core_presence.get_node(^"CoreSigilBloom")

@onready var _children: Array[SkillNodeVisual] = [
	%InnerDisk, %RimRing, _core_presence, _core_sigil_bloom, %SensedOutline,
]

## Channel cue: the rim breathes while the node channels — brightening
## toward [member channel_pulse_tier] when staking, draining toward
## [member channel_drain_tint] when extracting, deeper as the step nears.
## Rides RimRing's `ring_tint` instance uniform via its `tint_scale` — the rim
## shader overwrites `COLOR`, so a `modulate` never reaches it. Pushed by whoever holds the
## [AllocationSystem]: `SkillNode.channel_direction()` here, never re-derived.
## Set it in the inspector to preview. 0 = idle, no per-frame cost.
@export_range(-1, 1, 1) var channel_direction: int = 0:
	set(value):
		channel_direction = clampi(value, -1, 1)
		_update_channel_processing()

## [method AllocationSystem.channel_fraction] — progress toward the next step,
## scaling the pulse depth from [member channel_pulse_floor] up to full.
@export_range(0.0, 1.0, 0.01) var channel_fraction: float = 0.0:
	set(value):
		channel_fraction = clampf(value, 0.0, 1.0)

## Seconds per breath. Tentative.
@export_range(0.2, 5.0, 0.05) var channel_pulse_period: float = 1.4
## Pulse depth at fraction 0 (a fresh channel still reads). Tentative.
@export_range(0.0, 1.0, 0.01) var channel_pulse_floor: float = 0.35
## How bright a staking rim breathes at full depth (named HDR tier).
@export var channel_pulse_tier: Emissive.Tier = Emissive.Tier.VALUE
## What an extracting rim drains toward at full depth. Tentative.
@export var channel_drain_tint: Color = Color(0.45, 0.45, 0.5)
## The one-shot flash a landed step fires ([method flash_channel_step]).
@export var channel_step_tier: Emissive.Tier = Emissive.Tier.ALERT
## Seconds the step flash takes to decay. Tentative.
@export_range(0.05, 2.0, 0.01) var channel_step_flash_s: float = 0.4
## The terrain band glow's tier while a node's terrain is primed — a band at a
## multiple of T (Burning, Frozen, Shocked), #1796. Named, never a float
## (`docs/domain/hdr-color.md`). Tentative; the setter re-applies.
@export var terrain_primed_tier: Emissive.Tier = Emissive.Tier.VALUE:
	set(value):
		terrain_primed_tier = value
		_apply_modulate()
## The band glow's tier at the cap — an `at_cap` band (Fire's and Lightning's
## overflow bands, Deep freeze), #1796. Tentative; the setter re-applies.
@export var terrain_overflow_tier: Emissive.Tier = Emissive.Tier.ALERT:
	set(value):
		terrain_overflow_tier = value
		_apply_modulate()

var _channel_flash: float = 0.0


## A channel step just landed: flash the rim once. Composes with the pulse.
func flash_channel_step() -> void:
	_channel_flash = 1.0
	_update_channel_processing()


func _update_channel_processing() -> void:
	var active := channel_direction != 0 or _channel_flash > 0.0
	if active == _animating:
		return
	set_animating(active)
	if not active:
		anim_time = 0.0
		if _rim_ring != null:
			_rim_ring.tint_scale = Color.WHITE


## One tick of the shared [member anim_time] clock: the rim's modulate, no
## redraw (the composite draws nothing itself).
func _on_anim_tick() -> void:
	var delta := get_process_delta_time()
	_channel_flash = maxf(_channel_flash - delta / maxf(channel_step_flash_s, 0.01), 0.0)
	if _rim_ring == null:
		return
	var tint := Color.WHITE
	if channel_direction != 0:
		var wave := 0.5 - 0.5 * cos(TAU * anim_time / maxf(channel_pulse_period, 0.01))
		var depth := lerpf(channel_pulse_floor, 1.0, channel_fraction) * wave
		var peak := Emissive.at(Color.WHITE, Emissive.stops(channel_pulse_tier)) \
				if channel_direction > 0 else channel_drain_tint
		tint = Color.WHITE.lerp(peak, depth)
	if _channel_flash > 0.0:
		tint = tint.lerp(Emissive.at(Color.WHITE, Emissive.stops(channel_step_tier)), _channel_flash)
	_rim_ring.tint_scale = tint
	if channel_direction == 0 and _channel_flash <= 0.0:
		_update_channel_processing()


## Sensed-but-not-visible: the node reads as an archetype-only outline
## ([SensedOutline]) with the full shader stack hidden — a real display state on
## the composite, not "hide everything and let a legacy renderer stand in" (the
## #141 bug this fixes). The archetype-only guarantee is structural: SensedOutline
## can only draw `archetype_tint`, so no owner info can leak through the fog.
var sensed: bool = false:
	set(value):
		sensed = value
		_apply_sensed()

## Transient feedback tint (hit-flash on damage, dealloc-denied blink/shake,
## #304) — applied as THIS node's own `modulate` rather than a shared child's,
## so [SkillNodeVisual]'s HoverRing sibling (a child of Visuals, not of this
## composite) is never touched: a `visuals.modulate` tint would multiply the
## hover glow down to near-black and read as "the glow vanished" (see
## skill_node.gd's denial-feedback section). Driven by SkillNode the same way
## `sensed` / `core_active` are, rather than SkillNode tweening a grandchild's
## modulate directly (the old target, `_base_circle`, is what BaseCircle
## retired). Composes with [member status_tint] through [method _apply_modulate]
## rather than writing `modulate` directly — neither channel can erase the other.
var feedback_tint: Color = Color.WHITE:
	set(value):
		feedback_tint = value
		_apply_modulate()

## Status-effect tint (#880) — the strongest status's [member StatusDef.tint]
## blended toward WHITE by its normalised power, pushed by SkillNode via
## [method set_status_tint]. Never written directly; go through that setter so
## the WHITE.lerp blend stays in one place.
var status_tint: Color = Color.WHITE:
	set(value):
		status_tint = value
		_apply_modulate()

## Subtype-identity tint (#1057) — [member NodeSubtype.tint] raised through
## [method Emissive.at] at the subtype's [member NodeSubtype.emissive_tier],
## pushed by SkillNode via its `subtype` setter (mirrors the `sensed` /
## `core_active` push-down idiom). WHITE for `regular` (and for no subtype
## stamped at all), so it is the identity element on an unsubtyped node — zero
## new instance-uniform slots, this rides the existing modulate chain.
var subtype_tint: Color = Color.WHITE:
	set(value):
		subtype_tint = value
		_apply_modulate()

## The terrain band glow (#1796), one slot per terrain int — 0 heat/cold, 1
## Charge: the element's tint and the band it is in (null: below T, no glow).
## The lifted colour is derived at read ([method terrain_glow]) from the tier
## exports, so a tier edit re-applies. Pushed only via [method set_terrain_glow].
var _terrain_tint: Array[Color] = [Color.WHITE, Color.WHITE]
var _terrain_band: Array[ElementBand] = [null, null]


## Whether this node currently hosts its owner's core. Gates the core-only
## presence visuals — the slot look and CoreSigilBloom — so they draw
## on the ONE core node, not every node (the gimbal pass dropped this gate, which
## put a halo on all nodes and tanked fps: each gimbal is hundreds of draw calls).
## Fed by SkillNode. Nested under ShaderStack, so `sensed` still hides it for free.
var core_active: bool = false:
	set(value):
		core_active = value
		if is_node_ready():
			_apply_core_active()

## The ONE shared light handed to every lit child (InnerDisk — whose carve glyph
## is folded into its own shader, so it rides the same uniforms, not a second
## object — and the RimRing). See [LightingStyle]. Seeded from InnerDisk's
## scene-authored highlight_* until a global light framework owns them.
var _lighting := LightingStyle.new()


## The composite's own identity inputs fan out to its children rather than
## being drawn with.
func _on_identity_changed() -> void:
	if _writing_look:
		return
	_sync_shared()


func _validate_property(property: Dictionary) -> void:
	super._validate_property(property)
	if StringName(property.name) in _LOOK_DRIVEN_PROPS:
		property.usage = PROPERTY_USAGE_NONE


## The look this composite draws: the driven one, else its own, else defaults.
func effective_look() -> NodeLook:
	if driven_look != null:
		return driven_look
	return look if look != null else _fallback_look


func _rebind_look() -> void:
	var next := effective_look()
	if _bound_look != next:
		if _bound_look != null and _bound_look.changed.is_connected(_apply_look):
			_bound_look.changed.disconnect(_apply_look)
		_bound_look = next
		_bound_look.changed.connect(_apply_look)
	_apply_look()


## The one fan-out of the effective look: the inherited identity fields, every
## child's radius, then the shared identity and the rim/disk geometry.
func _apply_look() -> void:
	var l := effective_look()
	_writing_look = true
	radius = l.radius
	entity_tint = l.entity_tint
	archetype_tint = l.archetype_tint
	allocated = l.allocation_level > 0
	_writing_look = false
	if not is_node_ready():
		return
	for child in _children:
		if child != null:
			child.configure(l.radius)
	_sync_shared()
	_sync_stake()


## The single writer of `modulate` — [member feedback_tint] (hit-flash /
## denial pulse), [member status_tint] (#880) and [member subtype_tint]
## (#1057) compose multiplicatively (Godot [Color] `*` is componentwise) so no
## channel can erase another: WHITE on one channel is the identity element, so
## an idle channel contributes nothing to the product.
func _apply_modulate() -> void:
	modulate = feedback_tint * status_tint * subtype_tint \
			* terrain_glow(false) * terrain_glow(true)


## The band glow [param charge]'s slot shows: WHITE when its band is null, else
## the element tint lifted to [member terrain_primed_tier], or to
## [member terrain_overflow_tier] for an `at_cap` band. Both slots multiply into
## [method _apply_modulate], so a node in two bands holds both glows and the
## status tint survives either.
func terrain_glow(charge: bool) -> Color:
	var i := 1 if charge else 0
	var band := _terrain_band[i]
	if band == null:
		return Color.WHITE
	var tier := terrain_overflow_tier if band.at_cap else terrain_primed_tier
	return Emissive.at(_terrain_tint[i], Emissive.stops(tier))


## SkillNode's band-glow push (#1796), sibling of [method set_status_tint]:
## [param tint] is the element's colour, [param band] the band it is now in
## (null clears the slot). [param charge] picks Charge's slot over heat/cold's.
func set_terrain_glow(charge: bool, tint: Color, band: ElementBand) -> void:
	var i := 1 if charge else 0
	_terrain_tint[i] = tint
	_terrain_band[i] = band
	_apply_modulate()
	if not charge:
		_apply_frost(band)


## The Frozen crust ([FrostCrust]): shown while the heat/cold slot's band is
## answered by Ice's [FrozenAdmits], grown at Deep freeze (`at_cap`).
func _apply_frost(band: ElementBand) -> void:
	var crust := get_node_or_null(^"%FrostCrust") as FrostCrust
	if crust == null:
		return
	if band == null or not band.admits is FrozenAdmits:
		crust.level = 0
	else:
		crust.level = 2 if band.at_cap else 1


## Blends [param tint] toward WHITE by [param normalised_power] (#880,
## `power / def.power_max` from [method NodeStatus.normalised]) and stores the
## result as [member status_tint] — 0.0 restores WHITE (no status), 1.0 is a
## full blend. Driven by SkillNode's `_sync_status_tint`, same idiom as
## `sensed` / `core_active`.
func set_status_tint(tint: Color, normalised_power: float) -> void:
	status_tint = Color.WHITE.lerp(tint, clampf(normalised_power, 0.0, 1.0))


func _ready() -> void:
	_rebind_look()
	_apply_carve_shape()
	_apply_sensed()
	_apply_core_active()


## Gate the core-only presence visuals ([CorePresence]: halos + bloom) on
## `core_active`. Nested inside ShaderStack, so `sensed` (which hides the whole
## stack) still wins — a fogged core shows no halo/bloom.
##
## ALSO gates processing, not just drawing — a hidden [Node2D] still runs
## `_process` every frame in Godot; only `_draw` is skipped by `visible`. Every
## non-core node (the overwhelming majority at 500-2500/level) would otherwise
## pay for a live-but-invisible look clock for nothing. `PROCESS_MODE_DISABLED`
## freezes the whole [CorePresence] subtree (a 2D look's `_process`; a 3D
## look's rig lives in the GimbalWorld, outside this subtree — its gate is the
## `visible` half, not this one); `INHERIT`
## un-freezes it on reactivation. `glide_from`'s travel tweens (core_presence.gd)
## are unaffected either way — a `Tween` isn't a child of this subtree and isn't
## gated by its `process_mode`.
func _apply_core_active() -> void:
	_core_presence.visible = core_active
	_core_presence.process_mode = (
			Node.PROCESS_MODE_INHERIT if core_active else Node.PROCESS_MODE_DISABLED)


## Swaps between the full shader stack and the archetype-only outline. Resolves
## the two nodes by DIRECT child path (not a `%`-unique-name `@onready`) so the
## `sensed` setter works before this node is in the tree: a caller can
## `instantiate()` then set `sensed = true` and have ShaderStack already hidden
## when the shader children's `_ready` runs — so they never bind a material and
## a start-sensed node claims ZERO instance-uniform slots (#172), the same gate
## as a fog-hidden `visible = false` node. A `%`-name would return null until the
## node enters the tree, leaving the stack visible through the children's `_ready`.
func _apply_sensed() -> void:
	var stack := get_node_or_null(^"ShaderStack") as Node2D
	var outline := get_node_or_null(^"SensedOutline") as Node2D
	if stack == null or outline == null:
		return
	stack.visible = not sensed
	outline.visible = sensed


## Forwards a resolved central-emblem CARVE, plus its resolver ties (see
## [method SkillNode.get_emblem_contributions], [EmblemResolver],
## docs/domain/skillnode-emblem.md) to [InnerDisk] — the composite doesn't
## interpret either, same as it doesn't interpret entity_tint for its
## children; it just routes to the one child that renders the dome. `ties`
## lets InnerDisk alternate a second carve when two SPELL-priority grants
## collide on one node (#206's widened distribution can stack them).
func set_carve(carve: Variant, ties: Array = []) -> void:
	_inner_disk.set_carve(carve, ties)


## The carve the leaf [InnerDisk] renders, as one value (see
## [method InnerDisk.carve_params]). Routed here because this is the only
## layer that knows InnerDisk exists.
func carve_params() -> CarveParams:
	return _inner_disk.carve_params() if _inner_disk != null else CarveParams.none()


## Routes [member carve_shape] down to the leaf [InnerDisk]'s own authored
## [member InnerDisk.carve_shape] — the composite composes and routes, it
## doesn't interpret (see the export's doc). Kept separate from
## [method set_carve] so the resolved-runtime path and the authored-default
## path stay distinguishable; the disk's own [member InnerDisk._has_carve] is
## what lets a runtime resolution outrank this authored value.
func _apply_carve_shape() -> void:
	if not is_node_ready():
		return
	if carve_shape == null:
		# Null means "nothing authored HERE", NOT "carve nothing" — leave the
		# disk's own authored carve_shape alone. Pushing null unconditionally
		# would flatten the dome on every composite at _ready and silently
		# override the panel's authored preview shape. But once we HAVE applied
		# a shape, clearing the export back to null must actually clear it, or
		# the stale carve sticks.
		if _applied_a_shape:
			_applied_a_shape = false
			_inner_disk.carve_shape = null
		return
	_applied_a_shape = true
	_inner_disk.carve_shape = carve_shape


## The core-class [Sigil] to BLOOM on [CoreSigilBloom] (Register 3, #128) —
## null when this node isn't the owner's core. Fed by SkillNode alongside
## `core_active`.
func set_core_sigil(sigil: Sigil) -> void:
	_core_sigil_bloom.sigil = sigil


## The owner's [member CoreClass.core_look] for this core (null when not a
## core) — [CorePresence] wears it in its slot. Fed by SkillNode alongside
## `core_active` and the sigil.
func set_core_look(scene: PackedScene) -> void:
	_core_presence.set_look(scene)


## Forwards [member SkillNode.revealed] to the look's gate (#802) through
## [CorePresence], which owns what sits in its slot.
func set_core_revealed(value: bool) -> void:
	_core_presence.set_revealed(value)


## Retargets the old CoreMarker glide-in tween onto [CorePresence]: slides the
## halo in from `local_offset` while the bloom extinguishes/reignites in
## lockstep (see core_presence.gd). Called by SkillNode.play_core_slide_from.
func glide_core_presence(local_offset: Vector2, duration: float) -> void:
	_core_presence.glide_from(local_offset, duration)


## Pushes the node's identity — both tints and `allocated` — into EVERY child
## uniformly, then hands the shaded ones the one shared light. Which of the two
## tints a child actually reads is the child's own business (see
## [SkillNodeVisual]'s identity contract); this loop only guarantees both are
## reachable and in sync, so no component can be added and then silently left
## out of a hand-written fan-out.
func _sync_shared() -> void:
	if not is_node_ready():
		return
	for child in _children:
		child.entity_tint = entity_tint
		child.archetype_tint = archetype_tint
		child.allocated = allocated
		child.owner_level = owner_level
		child.node_seed = node_seed
	# InnerDisk is the source of truth for the faked light; ONE object carries
	# it to every surface lit by it, so disk and rim can't drift apart.
	_lighting.highlight_position = _inner_disk.highlight_position
	_lighting.highlight_intensity = _inner_disk.highlight_intensity
	_inner_disk.lighting = _lighting
	_rim_ring.lighting = _lighting


## Lines the base rim up with the disk edge, activates its tint on allocation,
## and drives its current/max dial fill: RimRing's own `fill_current`/`fill_max`,
## forwarded straight from the effective look's `allocation_level`/`stake_level`.
func _sync_stake() -> void:
	if not is_node_ready():
		return
	var l := effective_look()
	# Disk tucks under the rim (see DISK_RIM_OVERLAP).
	_inner_disk.disk_radius = l.inner_radius + DISK_RIM_OVERLAP
	_rim_ring.inner_radius = l.inner_radius
	_rim_ring.crest_r = l.crest_r
	_rim_ring.outer_radius = l.radius
	var crust := get_node_or_null(^"%FrostCrust") as FrostCrust
	if crust != null:
		crust.radius = l.radius
	_rim_ring.tint_mix = FILLED_TINT_MIX if l.allocation_level > 0 else UNFILLED_TINT_MIX
	_rim_ring.fill_max = l.stake_level
	_rim_ring.fill_current = l.allocation_level
