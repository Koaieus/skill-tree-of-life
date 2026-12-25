@tool
class_name SkillNode
extends Area2D

const ZLayers = preload("res://ui/z_layers.gd")
# preload, not the bare class_name — parses before an editor class-cache
# refresh; see docs/domain/skillnode-emblem.md's "preload-not-class_name" note.
@warning_ignore("shadowed_global_identifier")
const EmblemSpec = preload("res://skill_node/visuals/emblem/emblem_spec.gd")
@warning_ignore("shadowed_global_identifier")
const EmblemResolver = preload("res://skill_node/visuals/emblem/emblem_resolver.gd")

## Collision layer bit (1-based, Godot's [method Area2D.set_collision_layer_value]
## convention) toggled on/off as this node's sparse DEFENDER stat comes and goes:
## the physics-queryable half of "does this node carry `deflection`", consumed
## by the obstacle-field build via `intersect_shape`. **Additive** to layer 1,
## the untouched Godot default this node's `Area2D` root has never set
## explicitly: layer 1 is "the gameplay hitbox", what blade sweeps and range
## gathers query. Layer 2 is unused (layers are never renumbered).
const DEFLECT_COLLISION_LAYER := 3
## The `PickArea` child's only layer: the padded mouse ring, which is larger
## than the hitbox and so must never answer a gameplay query. A query that
## masks "everything" excludes it via [constant GAMEPLAY_QUERY_MASK].
const PICK_COLLISION_LAYER := 4
const GAMEPLAY_QUERY_MASK := 0xFFFFFFFF & ~(1 << (PICK_COLLISION_LAYER - 1))

## Which physics layer number each sparse defender stat's presence toggles —
## the registry [method _sync_defender_bit] writes against, keyed on the
## STAT ID rather than on which addon (or bare granted [StatModifier]) put a
## nonzero value there. `deflection` is `ValueType.BOOL` (presence only) —
## `Stat._coerce` already collapses a bool stat's value to `0.0`/`1.0`.
const _DEFENDER_LAYER_BITS: Dictionary = {
	&"deflection": DEFLECT_COLLISION_LAYER,
}

signal radius_changed
signal owner_changed
signal archetype_changed
signal subtype_changed
## Emitted at the end of [method _apply_sensed_state], after `sensed` (or
## `revealed`) has already been mirrored onto the visual stack — lets a
## fog-reactive visual (e.g. [BlockerVisual]) re-sync off a signal
## instead of polling [member sensed] every frame. `_apply_sensed_state` fires
## for either flag changing, and early-returns before `is_node_ready()`, so a
## pre-ready sensed/revealed write never emits this.
signal sensed_changed
## Emitted after `_addons` gains or loses a member (never on a rejected
## duplicate-unique attach, which returns before mutating the ledger) — see
## `_attach_addon`/`_detach_addon`. Lets a listener (e.g. `Edge`, for
## ClampAddon's edge-width gradient) react without polling `get_addons()`.
signal addons_changed
signal left_clicked(skill_node: SkillNode)
## Emitted on every take_damage call (even at 0 effective). Local twin of
## [signal Events.skill_node_damaged]; subscribe locally for per-node reactions
## (hit-flash lives right here), globally on the bus for UI like floating numbers.
signal damaged(amount: float, source: HitInstance)
## Emitted on every heal_damage call (even at 0 effective). Local twin of
## [signal Events.skill_node_damaged]; subscribe locally for per-node reactions
## (heal-flash lives right here)
signal healed(amount: float, source: HitInstance)
## Emitted when a non-core node's [member current_hp] reaches 0. Local twin of
## [signal Events.skill_node_depleted]; BattleSystem listens on the bus for the
## cascade dealloc.
signal depleted
## Emitted by [method notify_statuses_changed] on every apply/tick/remove of
## this node's status slice — mirrors the `damaged`/`_on_damaged_flash`
## shape (see [method notify_damaged]) rather than a poll. `_sync_status_tint`
## is the sole subscriber today.
signal statuses_changed
## This node's terrain crossed a band of [param element] (#1794): [param from]
## → [param to], either null when inert. Emitted live only, by the one writer
## [method NodeCombat.add_terrain] via [method notify_terrain_band_changed]; a
## sign flip of the signed t emits twice (one band leaves, the other arrives).
signal terrain_band_changed(element: Element, from: ElementBand, to: ElementBand)
## Live only (#1796): one per [method NodeCombat.add_terrain] call that moved
## either terrain int, via [method notify_terrain_changed]; no arguments — read
## the counts off [method get_combat]. A shadow write never fires it. The
## terrain bars repaint on it.
signal terrain_changed
## Live only: this node's Catalyst row was spent into terrain (the land step's
## conversion or the settle seat's prime); [param converted] maps element id →
## the stacks it made (after the trade, not the Catalyst spent). Emitted where
## a recorded row change is applied to a LIVE world ([HitGather]) and by the
## world turn's take ([CombatWorld]), so the authority's replay and every peer
## announce it alike; a shadow never does. The node's Catalyst layer pulses on it.
signal catalyst_converted(converted: Dictionary)
## Emitted after every allocation_level change, once the local-scale mutator
## has retuned this node's modifiers — a listener re-reads level-dependent
## state (a [LevelGatedModifier]'s dormancy) already current. Rides the stake
## pool's edge, so a board-less node (never written) never emits.
signal allocation_level_changed
## Emitted when anything the M/N readout shows moves: the cap (a write or a
## local modifier, off the stake pool's value), the fill, or the channel's
## target or progress. A readout re-reads; game logic hooks the specific edge.
signal allocation_state_changed

## The node's authoritative, SILENT state — every field below that reads or
## writes it is a forwarder whose setter keeps the node's emits and visual
## syncs. Declared first so every later field initialiser (notably
## [member _combat]) finds it. Not exported: the forwarders carry the
## serialized surface, so the `.tscn` format and `duplicate(true)` are unchanged.
var state := NodeState.new()

# `owned_by` is the single source of truth for allocation:
# null  → unallocated
# !null → allocated
@export var owned_by: Entity = null:
	get:
		return state.owned_by
	set(value):
		if state.owned_by == value:
			return
		# Sampled BEFORE the owner leaves: an unowned node lends a scout disc
		# the sight it had while owned ([ScoutStatus]).
		if value == null and state.owned_by != null and state.board_ready:
			state.last_owned_vision = float(get_local_value(&"vision_range"))
		state.owned_by = value
		owner_changed.emit()

## The node-local `vision_range` this node had the moment it last lost its
## owner; `0` = never owned. Read by [ScoutStatus] as an unowned node's sight.
var last_owned_vision: float:
	get:
		return state.last_owned_vision
	set(value):
		state.last_owned_vision = value

## The modifier offerings an author or procgen wrote onto this node — the
## ONLY serialized modifier list. Composed into [member modifiers] at `_ready`
## by array copy (the same [StatModifier] instances, a distinct array), so a
## runtime grant appended to the runtime list can never land back here and
## compound on the next save. Assigning it on a ready node recomposes
## [member modifiers] in place.
@export var authored_modifiers: Array[StatModifier] = []:
	set(value):
		var previous := authored_modifiers
		authored_modifiers = value
		if is_node_ready():
			_recompose_authored_modifiers(previous)

## The modifiers this node carries at runtime — [member authored_modifiers]
## plus every addon / effect / loot grant that arrived through
## [method add_entity_modifier] — pushed onto an allocating entity's stat
## board by AllocationSystem. Derived and never serialized: a `.tscn` carries
## the authored list only. A code-built node may assign it before `_ready`;
## the authored list composes on top when the node enters the tree.
var modifiers: Array[StatModifier]:
	get:
		return state.modifiers
	set(value):
		state.modifiers = value

## [Effect]s this node grants to its owner: [AllocationSystem] grants each on
## allocate and revokes them (keyed by this node) on deallocate. This is the
## authoring surface for behavioural landmark content — a keystone is a
## hand-authored inherited scene of `skill_node/keystone/keystone_skill_node.tscn`;
## a pure stat grant goes in [member authored_modifiers] instead. Procgen's rolled
## [SpellGrant]s land here too via [method add_effect].
@export var effects: Array[Effect] = []:
	get:
		return state.effects
	set(value):
		state.effects = value

## Tooltip identity — a single line, PoE-keystone style. Empty means
## "no name to show"; callers render nothing. Opt-in authoring surface: a
## procgen node without an authored name stays unnamed on purpose (a generated
## name composer may later fill the empty branch — never key layout on this).
@export var display_name: String = ""

## This node's archetype identity — carries the primary stat, colour, and
## central-emblem [CarveShape] (see [Archetype]). Procgen stamps this from the
## node's [ArchetypePolicy.archetype]; null means no policy stamped one (e.g.
## dev_sandbox nodes not wired to an archetype), and the node's emblem
## contributes no archetype carve at all. See
## [method get_emblem_contributions] / docs/domain/skillnode-emblem.md.
@export var archetype: Archetype = null:
	set(value):
		if archetype == value:
			return
		archetype = value
		archetype_changed.emit()
		if is_node_ready():
			_sync_visuals()

## This node's second identity, orthogonal to [member archetype]:
## `regular` / `blight` / `bless`. Procgen stamps the resolved subtype on every
## archetype-bearing node; `null` means unset, as on a hand-authored sandbox
## node. Carries the tint and emissive tier the visuals read — see
## [NodeSubtype] and docs/domain/node-subtypes.md.
@export var subtype: NodeSubtype = null:
	set(value):
		if subtype == value:
			return
		subtype = value
		subtype_changed.emit()
		if is_node_ready():
			_sync_subtype_tint()

## Persistent base-type identity colour (e.g. procgen's archetype colour).
## Drives NodeVisualsComposite's `archetype_tint` (rim, sensed outline);
## survives allocation. Defaults to dim grey so a hand-placed node in
## dev_sandbox.tscn looks the same as before any procgen stamping.
@export var base_type_color: Color = Color.DIM_GRAY:
	set(value):
		base_type_color = value
		archetype_changed.emit()
		if is_node_ready():
			_sync_visuals()

@warning_ignore("unused_private_class_variable") # editor button: the inspector holds the Callable
@export_tool_button('Load color from Archetype', 'ColorPickerButton') var _color_load_button = _load_type_color_from_archetype

## Constant pixel inset from [member radius] to the rim's interior bevel
## control point ([member NodeLook.crest_r]). Kept small and constant so the rim width
## doesn't balloon when radius grows via stake.
const RIM_CREST_INSET := 4.0

## THE authored size knob — the node's outer radius at `stake_level == 1`.
## [member radius] is DERIVED from this plus stake growth and is read-only;
## anything that wants to resize a node writes here.
##
## Why the split: this class is `@tool`, so if stake growth wrote back into an
## exported `radius` the editor would serialize the GROWN value into the
## `.tscn` — and the next load would grow it again from there, compounding on
## every save. Keeping the authored value and the derived value in separate
## properties, with only the authored one exported, makes that impossible
## rather than merely unlikely.
@export var base_radius: float = 32.0:
	set(value):
		if is_equal_approx(base_radius, value):
			return
		base_radius = value
		_refresh_radius()

## Authored radius of the inner fill disk at `stake_level == 1` — what reads as
## "ownership" when allocated, and what VFX sizes effects against. Authored per
## node so future archetypes can run flush (inner == outer) or extra-recessed;
## pushed down as [member NodeLook.inner_radius] in _sync_visuals. Same
## authored/derived split as [member base_radius] → [member radius].
@export var base_inner_radius: float = 24.0:
	set(value):
		if is_equal_approx(base_inner_radius, value):
			return
		base_inner_radius = value
		_refresh_radius()

## Pixels of radius growth per additional stake level above 1.
## stake_level=1 → radius = base (no growth). stake_level=N → radius = base + (N-1) × delta.
@export var stake_radius_delta: float = 6.0:
	set(value):
		if is_equal_approx(stake_radius_delta, value):
			return
		stake_radius_delta = value
		_refresh_radius()

## Live outer radius, INCLUDING stake growth. Read-only and never serialized —
## a pure function of [member base_radius], [member stake_level] and
## [member stake_radius_delta]. Gameplay geometry (the collision shape, reach
## queries, VFX sizing) reads this; nothing writes it.
var radius: float:
	get: return base_radius + _stake_growth()

## Live inner-disk radius, including stake growth. Read-only, see [member radius].
var inner_radius: float:
	get: return base_inner_radius + _stake_growth()

## Back-index of the Edges whose `from == to == self`, maintained by
## [Edge] itself (registers on becoming a loop / entering the tree, unregisters
## on leaving either). Derived runtime state — deliberately NOT `@export`ed, so
## an editor save can never bake a stale or null entry into a scene.
var self_loops: Array[Edge] = []

## World px the mouse hover/click ring reaches past [member radius] — a
## mouse-only allowance; the gameplay hitbox stays at `radius`. Neighbours'
## rings may overlap: the nearest rim owns the hover (see [method _arbitrate_hover]).
## Tentative, easy to change.
@export_range(0.0, 64.0, 1.0, "or_greater") var pick_padding: float = 12.0:
	set(value):
		pick_padding = value
		if is_node_ready():
			_sync_collision()

@export_group("Bench")
## Presentation-only bench knob: `false` keeps this node's core presence
## (the class look + sigil bloom) off even while it IS its owner's core. The
## core is still a core for every gameplay rule; only the dressing is dropped.
@export var core_presence_visible: bool = true:
	set(value):
		core_presence_visible = value
		if is_node_ready():
			_refresh_core_presence()

@export_group("Lab")
@warning_ignore("unused_private_class_variable") # editor button: the inspector holds the Callable
@export_tool_button("Open Node Lab", "PackedScene") var _open_lab_button = _open_node_lab
@export_group("")

@onready var visuals: Node2D = $Visuals
@onready var hover_ring: Node2D = $Visuals/HoverRing
@onready var core_health_bar: CoreHealthBar = $Visuals/CoreHealthBar
@onready var _node_visuals: Node2D = $Visuals/NodeVisualsComposite
## The look this node's composite draws, written by [method _sync_visuals] from
## the root's authored `base_type_color` / `base_radius` / `base_inner_radius`.
## A plain var, never an export nor a scene sub-resource: one per instance.
var _look := NodeLook.new()
@onready var terrain_bars: TerrainBars = $Visuals/TerrainBars


## The body composite, for a presenter that drives its
## [member NodeVisualsComposite.feedback_tint] (the hit-flash channel) — never
## `visuals.modulate`, which would multiply the hover ring down.
func node_visuals() -> Node2D:
	return _node_visuals


## The carve this node's body renders — the public door for a consumer that
## must reproduce it (AllocationVFX's shatter), so nothing walks `$Visuals`.
## Valid on a fogged node too: it is resolved state, not a uniform readback.
func carve_params() -> CarveParams:
	return _node_visuals.carve_params() if _node_visuals != null else CarveParams.none()
@onready var _collision: CollisionShape2D = $CollisionShape2D
@onready var _pick_collision: CollisionShape2D = $PickArea/Shape
## The shots-left pip row — see `shots_pips.gd`. Typed via preload,
## not a `class_name`, for the same cache-refresh reason as line 6.
@onready var shot_pips: Sprite2D = $Visuals/ShotsPips

## Attached addons, in child order — the ledger that makes attach/detach
## idempotent. NOT merely a cache of a child scan: a SkillNode
## re-entering the tree re-fires `child_entered_tree` for every existing child,
## so membership here (not call ordering) is what decides whether an addon's
## modifiers still need transferring. See .claude/rules/skill-node-addons.md.
var _addons: Array[SkillNodeAddon] = []

# Owner subscription tracking — re-bound whenever `owned_by` changes so the
# CoreMarker reflects the *current* owner's core_location, not a stale one.
var _bound_owner: Entity = null

## Canonical ledger of node-LOCAL modifiers (addons, direct grants, effect
## node-grants) — the complement of [member modifiers] (entity-scoped). Kept
## as the PARENT instances (composites stay whole) so the local-scale mutator
## can walk the walk and consult each parent's override. Populated by
## [method add_local_modifier] / emptied by [method remove_local_modifier].
var _local_modifiers: Array[StatModifier] = []:
	get:
		return state.local_modifiers
	set(value):
		state.local_modifiers = value

## An addon's `local_modifiers` / `entity_modifiers` need no clone ledger: every
## addon `.tscn` carrying a `StatModifier` sub-resource sets
## `resource_local_to_scene = true` (docs/domain/godot-workflow.md), so
## each instantiation owns a private copy and `_attach_addon` / `_detach_addon`
## route `a.get_local_modifiers()` / `a.get_entity_modifiers()` straight through.
##
## The two ledgers below are composition bookkeeping for the local-scale
## mutator's Array-override path, independent of how a modifier binds to a board.
## Removing them needs the swap-the-active-leaf-set mechanism itself to change
## (always-live leaves plus a read-time scale factor).

## Composition-swap ledger: parent modifier -> the scaled
## leaf-set currently applied in its place on its contribution board. Only
## populated while an override returns an Array; the value path is drift-free
## by construction and keeps no state.
var _scaled_sets: Dictionary[StatModifier, Array] = {}:
	get:
		return state.scaled_sets
	set(value):
		state.scaled_sets = value

## Same ledger for the effect path: effect -> scaled leaf-set applied in
## place of the effect's granted modifiers on the entity board.
@warning_ignore("unused_private_class_variable") # read by name (test_shadow_revocation)
var _scaled_effect_sets: Dictionary[Effect, Array] = {}:
	get:
		return state.scaled_effect_sets
	set(value):
		state.scaled_effect_sets = value

## Old fill for the mutator's (old_al, new_al) pair — PoolStat.current_changed
## only carries the new value.
var _last_allocation_level: int = 0:
	get:
		return state.last_allocation_level
	set(value):
		state.last_allocation_level = value

## Sensed-but-not-visible flag, written by VisionSystem on every recompute.
## Drives NodeVisualsComposite's archetype-only outline (SensedOutline).
## Not a stat — purely a per-frame render hint, no signals, no persistence.
var sensed: bool = false:
	set(value):
		if sensed == value:
			return
		sensed = value
		_apply_sensed_state()

## Fully-visible flag, written by VisionSystem on every recompute (mirrors
## [member sensed], but for the "inside a vision radius" set rather than the
## "sensed-only blip" set). Fog gates readable detail — the core HP bar shows
## only when its node is actually revealed, not merely not-sensed (a fully-fogged
## node also has `sensed == false`, so `not sensed` would leak an enemy core's HP
## through darkness). Defaults `true` so fog-less scenes/tests still read
## the bar. Not a stat — a per-frame render hint.
var revealed: bool = true:
	set(value):
		if revealed == value:
			return
		revealed = value
		_apply_sensed_state()

## Lantern-lit flag, written by [LanternLayer] while a lantern disc of this
## machine's camp covers a node that is not [member revealed]. VIEW-ONLY: it
## gives the node its revealed look (addons, core) and touches nothing logical
## — not [member revealed], picking, targeting or the AI. With no fog system
## it stays false. See docs/domain/vision-system.md, "Lanterns".
var lantern_lit: bool = false:
	set(value):
		if lantern_lit == value:
			return
		lantern_lit = value
		_apply_sensed_state()

## Scouted flag, written by VisionSystem on every recompute: true
## while this MACHINE's vision group holds a live scouted mark on the node —
## never a hostile scout's, so it leaks nothing. The disc in the fog is the
## primary feedback; this drives the [ScoutMarker] ring beside it, whose
## `def` the scene authors to `scouted.tres` — the status' canonical tint
## everywhere. Not a stat — a per-frame render hint, like [member sensed].
## The scouted side's own mark is [member scouted_by_other].
var scouted: bool = false:
	set(value):
		if scouted == value:
			return
		scouted = value
		_apply_scouted_state()

## The scouted side's flag, written by VisionSystem on every recompute: true
## while the node's owner is in this MACHINE's camp and another camp holds a
## scouted row on it. It says only that — not which camp, not how many stacks,
## not what they see. Drives [ScoutMarker]'s second look; independent of
## [member scouted], and both can hold at once.
var scouted_by_other: bool = false:
	set(value):
		if scouted_by_other == value:
			return
		scouted_by_other = value
		_apply_scouted_state()

## The machine's local eyes, as [VisionSystem] pushes them on every recompute
## (one shared array for every node, built fresh each time). Every reader of
## this node's statuses gates a row's count through [StatusReadout] with it;
## a change re-syncs the tint, so a hot-seat handover re-tints through the
## same push. Not a stat — a render hint, like [member sensed].
var status_viewers: Array[Entity] = []:
	set(value):
		if status_viewers == value:
			return
		status_viewers = value
		_sync_status_tint()

## This node's [NodeStatBoard]. Authored here (the scene wires
## [constant DEFAULT_NODE_BOARD]) and DEEP-CLONED at init, exactly like
## [member Entity.stat_board] — so a level, cluster or single node may compose
## its own board, and a saved level serializes real per-node stat state rather
## than losing it.
##
## Node-only stats it OWNS (`stake_level`, `addon_slots`) arrive baked and
## authorable; every stat it BORROWS from its owner (`armor`, `node_healing`, …)
## stays sparse and is minted only when a node-local modifier targets it. See
## [NodeStatBoard] for why the split falls along that line.
##
## Writing the clone back into this `@export` is safe because `duplicate(true)`
## is IDEMPOTENT — the derived-value-writeback hazard needs a *transforming*
## function, and a deep copy round-trips to the same values. What is NOT safe is
## treating non-null as "already initialized": a scene-authored board would then
## skip [method StatBoard.apply_intrinsics] forever and `addon_slots` would
## silently stop tracking stake level. [member _node_board_ready] separates
## "authored" from "initialized"; Entity gets the same property for free by
## running its init exactly once in `_ready`.
const DEFAULT_NODE_BOARD: NodeStatBoard = preload("res://skill_node/default_node_board.tres")

## Assigning this ALWAYS resets [member _node_board_ready] — the property means
## "here is the authored board", so a fresh one (or `null`, which sandboxes use
## to make a board-less node) must be re-cloned and re-wired on next need
## instead of inheriting the previous board's initialization. The mint itself
## ([method NodeState.ensure_board]) writes [member state] directly, so it never
## passes through this reset.
@export var node_board: NodeStatBoard = null:
	get:
		return state.board
	set(value):
		state.board = value
		state.board_ready = false

## True once [method _init_node_board] has cloned + wired the board. NOT the
## same question as `node_board != null` — see the note above.
var _node_board_ready: bool = false:
	get:
		return state.board_ready
	set(value):
		state.board_ready = value

## Per-node allocation cap — the N in the M/N dial, and `.max` of the
## node-board `stake_level` PoolStat (the baked [member NodeStatBoard.stake_level]).
## `allocation_level` is that pool's `.current`: 0 = unowned, 1 = baseline,
## 2+ = staked (e.g. stake_level=3 + allocation_level=1 reads as a 1/3 node).
## The pool's clamp is the single guard that keeps fill ≤ cap.
##
## These two are PROXY properties over the node-board pool: authors stay at
## SkillNode scope, the pool is minted by [method _init_node_board], and each
## setter pushes its backing field into it. A setter can run pre-`_ready`
## (scene instantiation, in-editor authoring) when the board does not exist
## yet — the backing field holds the authored value until the board
## materializes and the mint pushes both through. Once the pool exists its
## GETTERS read it back, so the pool's clamp and any cap modifiers stay
## authoritative. `duplicate(true)` round-trips them the same way.
##
## Exported so it's authorable (and previewable) in the inspector — a staked
## node is content, not just runtime state. Safe to serialize precisely because
## [member radius] is derived rather than written back; see [member base_radius].
## Pure node-local — never registered with an entity StatBoard.
@export_range(1, 4, 1, "or_greater") var stake_level: int:
	get:
		return int(node_board.stake_level.value) if _node_board_ready else _stake_level_backing
	set(value):
		if stake_level == value:
			return
		_stake_level_backing = value
		_push_stake_level()
		_refresh_radius()
var _stake_level_backing: int = 1:
	get:
		return state.stake_level_backing
	set(value):
		state.stake_level_backing = value

## The most [member stake_level] a staking verb may raise this node to — the
## node-local `stake_ceiling` stat (baked on [member NodeStatBoard.stake_ceiling],
## default 3) plus any local modifiers. Read-only: raise it with a
## `stake_ceiling` local modifier, never a write. Procgen stake writes are not
## gated by it; they grant +1 modifiers instead so it never sits below the
## level procgen wrote.
var stake_ceiling: int:
	get:
		return int(get_local_value(&"stake_ceiling"))

## Per-node allocation fill — the M in M/N. 0 = unowned, 1 = baseline,
## 2+ = staked. Mirrors `stake_level` PoolStat.current; the pool's clamp
## keeps it ≤ the cap and is authoritative once minted. Exported like
## [member stake_level] so scene inheritance / `duplicate(true)` round-trips
## an authored fill (runtime state that IS worth authoring — a pre-staked
## node is content, same as a pre-staked cap).
@export var allocation_level: int:
	get:
		return int(node_board.stake_level.current) if _node_board_ready else _allocation_level_backing
	set(value):
		if allocation_level == value:
			return
		_allocation_level_backing = value
		_push_allocation_level()
		if is_node_ready():
			_sync_visuals()
var _allocation_level_backing: int = 0:
	get:
		return state.allocation_level_backing
	set(value):
		state.allocation_level_backing = value

## Consecutive turns this node has regenerated without taking damage, feeding
## `node_healing_ramp` (D-9). Runtime state, not a stat — same rationale as
## node HP itself: see docs/domain/node-hp.md. Reset to 0 on damage taken and
## on reaching full HP; incremented by [method apply_turn_regen] each time it
## grants a ramped heal.
var regen_stacks: int = 0:
	get:
		return state.regen_stacks
	set(value):
		state.regen_stacks = value

## Arrows fired from this leaf during the current turn. Runtime state,
## not a stat — the `regen_stacks` precedent: per-node combat bookkeeping
## nothing should be able to modify through the pipeline. Deliberately NOT
## touched by (de)allocation, so a same-turn dealloc → re-allocate keeps the
## count (owner: "on deallocation preserves shot count until end of turn");
## a fresh node starts full. Reset to 0 by the FIRER's
## [method Entity.finish_turn] over exactly the nodes it fired from
## ([member Entity._fired_nodes_this_turn]) — never a sweep, and regardless
## of who owns the node by then. Bumped only by [method mark_shot_fired],
## called from the command commit path so mirrors reproduce it.
var shots_fired_this_turn: int = 0:
	get:
		return state.shots_fired_this_turn
	set(value):
		state.shots_fired_this_turn = value
		# Both writers — mark_shot_fired's `+=` and the firer's turn-end
		# `= 0` in Entity.finish_turn — land here, so the pip row refreshes
		# off the write itself and never per frame.
		if is_node_ready():
			_sync_shot_pips()


## Arrows this leaf may still fire this turn: the node-local
## `max_shots_per_leaf` (entity baseline × stake-level intrinsic + addon
## bonuses) minus [member shots_fired_this_turn], floored at 0.
func shots_left() -> int:
	return maxi(0, int(get_local_value(&"max_shots_per_leaf")) - shots_fired_this_turn)


## Records [param n] arrows fired from this leaf this turn. The caller (the
## launch commit) is responsible for appending this node to the firer's
## [member Entity._fired_nodes_this_turn] so the turn-end reset finds it.
func mark_shot_fired(n: int = 1) -> void:
	shots_fired_this_turn += n

## The cap this node's staking channel steps toward, `0` when idle. Written
## only by [AllocationSystem]; backed by [member NodeState.channel_target].
var channel_target: int:
	get:
		return state.channel_target
	set(value):
		if state.channel_target == value:
			return
		state.channel_target = value
		allocation_state_changed.emit()

## Owner real-turn-starts counted toward the channel's next step. Written only
## by [AllocationSystem]; backed by [member NodeState.channel_progress].
var channel_progress: int:
	get:
		return state.channel_progress
	set(value):
		if state.channel_progress == value:
			return
		state.channel_progress = value
		allocation_state_changed.emit()


## True while a staking channel is open on this node.
func is_channelling() -> bool:
	return state.channel_target != 0


## +1 while channelling up (stake), −1 down (extract), 0 when idle.
func channel_direction() -> int:
	if state.channel_target == 0:
		return 0
	return signi(state.channel_target - stake_level)

## Set by [method take_damage] whenever a hit actually reduces this node's
## HP; cleared by [method apply_turn_regen]. Gates the D-9 base heal — a node
## hit since its last upkeep gets no base heal this turn and its ramp resets.
var _damaged_since_upkeep: bool = false:
	get:
		return state.damaged_since_upkeep
	set(value):
		state.damaged_since_upkeep = value

## Hit flash + denial shake/blink — see `node_feedback.gd`. Untyped for the
## same cache-refresh reason as line 6.
@onready var feedback: Node = $Feedback

## Live self-loops only: a freed or since-reassigned entry never counts.
var self_loop_count: int:
	get():
		var n := 0
		for e in self_loops:
			if is_instance_valid(e) and e.from == self and e.is_self_loop:
				n += 1
		return n

## Assigned once by [method Graph._ensure_topology] the first time this node
## is indexed — stable across a removal reshuffling the container's child
## order. 0 means unassigned. Plain var, not @export: it's Graph-assigned
## runtime identity, not authored content — see .claude/rules/gdscript-pitfalls.md
## on never writing a derived value back into an @export.
var stable_id: int = 0

## The live combat-state slice (docs/domain/attack-timeline.md).
## SkillNode COMPOSES this — it owns the live one, it does not copy one.
## Constructed here (a field initializer, not `_ready`) so it exists for a
## pre-`_ready` scene-authored write, same reasoning as [member _addons].
var _combat := NodeCombat.new(self)


## Public accessor for [member _combat] — [EntityCombat.snapshot]
## needs it to build a shadow's owned [NodeCombat] set from the real navigator
## mirror; a plain getter keeps `_combat` itself construction-assigned with no
## public setter. Mirrors [method Entity.get_combat].
func get_combat() -> NodeCombat:
	return _combat


func _ready() -> void:
	# Authored offerings compose into the runtime list first — before the
	# addon sweep below appends its grants after them. No board push here: a
	# pre-owned node's offerings reach its owner through AllocationSystem's
	# apply_entity_modifiers_to, exactly as a code-assigned list always did.
	for m in authored_modifiers:
		if m != null and not state.modifiers.has(m):
			state.modifiers.append(m)
	# No authored-radius capture here any more: `radius` is a getter over
	# `base_radius` + stake growth, so it's correct from construction onward —
	# including for a `stake_level` set before the node entered the tree, which
	# the old capture-then-apply scheme silently dropped.
	_sync_collision()
	# The node board (and with it the stake pool) materializes lazily — via
	# _refresh_hp_binding below when owned, or _ensure_local_stat /
	# add_local_modifier on first need. Authored pre-_ready stake_level /
	# allocation_level sit in their backing fields until then and are pushed
	# into the pool when the board clones (see _init_node_board).
	# owned_by may already be non-null here — set as a scene-baked @export
	# (dev_sandbox.tscn's pre-owned nodes), which assigns the property (and
	# emits owner_changed into the void) before any listener is connected.
	# Refresh the derived allocation_level explicitly so the first
	# _sync_visuals below doesn't push a stale 0 into NodeVisualsComposite.
	_refresh_alloc_count()
	_node_visuals.driven_look = _look
	_sync_visuals()
	_sync_subtype_tint()
	radius_changed.connect(_sync_visuals)
	# _refresh_alloc_count must run BEFORE _sync_visuals — the latter reads
	# allocation_level to push into NodeVisualsComposite, and connections fire
	# in connect() order.
	owner_changed.connect(_refresh_alloc_count)
	owner_changed.connect(_sync_visuals)
	owner_changed.connect(_refresh_core_presence)
	owner_changed.connect(_refresh_hp_binding)
	damaged.connect(_on_damaged_flash.unbind(2))
	statuses_changed.connect(_sync_status_tint)
	terrain_band_changed.connect(_on_terrain_band_changed)
	# Addons are plain direct children — no filing bin. Adopt the ones
	# already present (scene-authored, or parented before we entered the tree),
	# then listen for later arrivals. `child_entered_tree` fires for DIRECT
	# children only — verified empirically, a grandchild never fires it — which
	# is what makes the type filter a sufficient contract.
	for c in get_children():
		if c is SkillNodeAddon:
			_attach_addon(c)
	child_entered_tree.connect(_on_addon_added)
	child_exiting_tree.connect(_on_addon_removed)
	_refresh_core_presence()
	_refresh_hp_binding()
	_sync_visuals()


func _refresh_core_presence() -> void:
	if _bound_owner != owned_by:
		if _bound_owner != null and _bound_owner.core_location_changed.is_connected(_refresh_core_presence):
			_bound_owner.core_location_changed.disconnect(_refresh_core_presence)
			_bound_owner.leveled_up.disconnect(_on_owner_leveled_up)
		_bound_owner = owned_by
		if _bound_owner != null:
			_bound_owner.core_location_changed.connect(_refresh_core_presence)
			# The owner's level is visual identity (a look's ring count).
			_bound_owner.leveled_up.connect(_on_owner_leveled_up)
	var _is_core := owned_by != null and owned_by.core_location == self
	var dressed := _is_core and core_presence_visible
	# Gate the composite's core-only presence (CorePresence: the owner class's
	# look + CoreSigilBloom) to the one core node. The look is null
	# off-core, so a non-core node instances nothing. `sensed` hiding the whole
	# ShaderStack (CorePresence's parent) keeps a fogged core hidden.
	if _node_visuals != null:
		_node_visuals.core_active = dressed
		var sigil: Sigil = null
		var look: PackedScene = null
		if dressed and owned_by.core_class != null:
			sigil = owned_by.core_class.sigil
			look = owned_by.core_class.core_look
		_node_visuals.set_core_sigil(sigil)
		_node_visuals.set_core_look(look)
		_node_visuals.set_core_revealed(revealed)
	_refresh_core_health_bar(_is_core)
	_refresh_element_gain(_is_core)


func _on_owner_leveled_up(_new_level: int) -> void:
	_sync_visuals()


func _refresh_core_health_bar(_is_core: bool) -> void:
	var pool: PoolStat = null
	if _is_core and owned_by != null and owned_by.stat_board != null:
		pool = owned_by.stat_board.health
	core_health_bar.bind_health(pool)


## The mark of the owner's element gains on its core:
## `skill_node/readouts/element_gain_pips.tscn`, instanced lazily the first time
## this node is a core, so a node that never is one carries nothing (null).
## A path, never a `preload`: that closes a load cycle through the elements'
## own references back to `graph/edge.tscn`, and the edge scene fails to load.
const ELEMENT_GAIN_PIPS_PATH := "res://skill_node/readouts/element_gain_pips.tscn"
var element_gain_pips: ElementGainPips = null


func _refresh_element_gain(_is_core: bool) -> void:
	var board: StatBoard = owned_by.stat_board if _is_core else null
	if board != null and element_gain_pips == null:
		element_gain_pips = (load(ELEMENT_GAIN_PIPS_PATH) as PackedScene).instantiate() as ElementGainPips
		add_child(element_gain_pips)
		element_gain_pips.attach_node(self)
		element_gain_pips.node_radius = radius
	if element_gain_pips != null:
		element_gain_pips.bind_board(board)


## Whether this node wears its revealed look: [member revealed], or lit by a
## lantern ([member lantern_lit]). The fog rule for readable detail — the core
## bar, the Catalyst, every on-node readout ([ReadoutGate]) — reads this.
func is_look_revealed() -> bool:
	return revealed or lantern_lit


## Mirror the `sensed` flag onto the visual stack. Three things shift:
## NodeVisualsComposite switches to its archetype-only outline draw
## (SensedOutline), the SkillNode is promoted above the fog overlay's z
## so the outline isn't dimmed into nothing, and owner/mechanic detail (core
## marker, addons) is hidden so a sensed-only viewer reads archetype only. The
## hide is a global placeholder — proper per-viewer info gating is the next
## layer up (see docs/domain/vision-system.md).
func _apply_sensed_state() -> void:
	if not is_node_ready():
		return
	# A lantern-lit node wears its revealed look; the flags themselves stay put.
	var look_sensed := sensed and not lantern_lit
	var look_revealed := is_look_revealed()
	if _node_visuals != null:
		_node_visuals.sensed = look_sensed
		# Half of the core look's gate. `sensed` hides the whole
		# ShaderStack, but a FULLY fogged node is neither sensed nor revealed —
		# its halo stayed visible under the fog overlay and kept rebuilding.
		_node_visuals.set_core_revealed(look_revealed)
	z_as_relative = not look_sensed
	z_index = ZLayers.GRAPH_DEFAULT + ZLayers.SENSED if look_sensed else 0
	# CorePresence needs no explicit hide here — it's nested under ShaderStack,
	# which `_node_visuals.sensed` above already hid wholesale.
	for a in _addons:
		a.visible = not look_sensed
	sensed_changed.emit()


## Scouted face, both looks ([member scouted], [member scouted_by_other]):
## `skill_node/visuals/scout_marker.tscn`, instanced lazily on the first mark
## so an unscouted node — the common case — carries nothing.
const SCOUT_MARKER := preload("res://skill_node/visuals/scout_marker.tscn")
var _scout_marker: ScoutMarker = null


func _apply_scouted_state() -> void:
	if not is_node_ready():
		return
	var shown := scouted or scouted_by_other
	if shown and _scout_marker == null:
		_scout_marker = SCOUT_MARKER.instantiate() as ScoutMarker
		add_child(_scout_marker)
	if _scout_marker != null:
		_scout_marker.ring_radius = radius
		_scout_marker.own = scouted
		_scout_marker.watched = scouted_by_other
		_scout_marker.visible = shown


func _sync_collision() -> void:
	if _collision == null or _collision.shape == null:
		return
	(_collision.shape as CircleShape2D).radius = radius
	if _pick_collision != null and _pick_collision.shape != null:
		(_pick_collision.shape as CircleShape2D).radius = radius + pick_padding
	BladeDefenderZones.mark_broadphase_dirty()

func _load_type_color_from_archetype() -> void:
	if not archetype:
		push_warning('Cannot load color: No archetype!')
		return
	if not node_board:
		push_warning('Cannot load color: No stat board!')
		return
	var def: StatDef = StatRegistry.get_def(archetype.primary_stat)
	if def != null:
		base_type_color = def.tint_color
		notify_property_list_changed()
	else:
		push_warning('Stat not found: %s' % archetype.primary_stat)
	

func _on_damaged_flash() -> void:
	play_hit_flash()


func _sync_visuals() -> void:
	if not is_node_ready():
		return

	# NodeVisualsComposite (disk + rim + rune/halo dress) is the whole
	# disk/allocation render — InnerDisk and RimRing both draw opaquely
	# across their full band regardless of allocation (dark dome / dim silver
	# rim when unallocated), so an unallocated node already reads as a
	# footprint with no separate wash layer needed. The sensed-fog outline is
	# the composite's own SensedOutline.
	hover_ring.configure(radius)
	for a in _addons:
		a.configure_visual(radius)
	# The composite draws [member _look] — handed over once in _ready, unsaved
	# on its side — so every field below re-syncs it and none is stored in a
	# host scene. Fill every field: the driven look wins whole.
	_look.radius = radius
	_look.inner_radius = inner_radius
	_look.crest_r = radius - RIM_CREST_INSET
	# Entity tint / allocation fill are drawn off `owned_by` — the model.
	# There is no `shown_owner` to lag behind it: an attack's ownership loss now
	# happens at the landing's own `arrival_time` (see [BeatClock]), so the
	# repaint this triggers already IS the reveal.
	_look.entity_tint = owned_by.color if owned_by != null else Color.WHITE
	_look.archetype_tint = base_type_color
	_look.stake_level = stake_level
	_look.allocation_level = allocation_level if owned_by != null else 0
	_node_visuals.owner_level = owned_by.level if owned_by != null else 1
	_node_visuals.node_seed = stable_id
	_node_visuals.sensed = sensed
	var resolution := EmblemResolver.resolve(get_emblem_contributions())
	_node_visuals.set_carve(resolution.carve, resolution.carve_ties)
	shot_pips.configure(radius)
	_sync_shot_pips()


## The BattleSystem whose plan gates the pip row, once one has been found —
## also the guard against connecting to its signals twice.
var _pips_battle_system: BattleSystem = null
## The seat's [ArmedStack] whose armed plan gates the pip row, read off the
## same [HighlightController]; the same connect-once guard.
var _pips_armed_stack: ArmedStack = null


## Repaints ONLY the shots-left pip row: shown iff the local
## attacker's plan is RANGED, this node is that attacker's, and it is a leaf
## of their territory (`GraphMirror.get_degree == 1` — the mirror is the
## right accessor inside a territory, `.claude/rules/degree.md`). Deliberately
## narrow: it hangs off the armed plan's signals, which fire on every
## allocation while a plan is armed, and a full `_sync_visuals` x hundreds of
## nodes per drag would be a real regression.
##
## The node has no injected BattleSystem (skill_node.tscn is content, not a
## system consumer), so it discovers one the way PlayerInputController does:
## the HighlightController group. Lazy, per refresh — the controller is not
## in the tree yet when procgen builds the board.
func _sync_shot_pips() -> void:
	if shot_pips == null or Engine.is_editor_hint():
		return
	var plan := _ranged_plan_of_owner()
	if plan == null:
		# The unlit row: shown only when the board's policy forces it (ON).
		# Mid-allocation the board is not ready yet; the next sync reads it.
		var cap := int(get_local_value(&"max_shots_per_leaf")) if _node_board_ready else 0
		shot_pips.refresh(0, cap, false)
		return
	shot_pips.refresh(shots_left(), int(get_local_value(&"max_shots_per_leaf")), true,
			owned_by.color)


func _ranged_plan_of_owner() -> AttackPlan:
	if owned_by == null or not is_inside_tree():
		return null
	var ctl := get_tree().get_first_node_in_group(HighlightController.GROUP) as HighlightController
	if ctl == null or ctl.battle_system == null:
		return null
	if _pips_battle_system != ctl.battle_system:
		_pips_battle_system = ctl.battle_system
		_pips_battle_system.in_flight_plan_changed.connect(_sync_shot_pips.unbind(1))
	if _pips_armed_stack != ctl.armed_stack and ctl.armed_stack != null:
		_pips_armed_stack = ctl.armed_stack
		_pips_armed_stack.attack_plan_changed.connect(_sync_shot_pips.unbind(1))
		_pips_armed_stack.attack_plan_state_changed.connect(_sync_shot_pips)
	# The volley in flight first — an AI's or a mirror's is never armed here.
	var plan := _pips_battle_system.in_flight_plan
	if plan == null and _pips_armed_stack != null:
		plan = _pips_armed_stack.attack_plan()
	if plan == null or plan.mode != BattleSystem.AttackMode.RANGED or plan.attacker != owned_by:
		return null
	if owned_by.navigator == null or owned_by.navigator.get_degree(self) != 1:
		return null
	return plan


func is_allocated() -> bool:
	return _combat.is_allocated()


func is_core() -> bool:
	return owned_by != null and owned_by.core_location == self


## The four mutually exclusive ownership buckets, as `@export_flags`
## bit values — see [NodeTargeting.ownership_filter] for the composites.
enum Ownership { NEUTRAL = 1, MINE = 2, ALLY = 4, HOSTILE = 8 }


## Exactly one set bit describing this node's relation to [param viewer]. A
## node cannot cache "I am hostile" — hostile *to whom* — so this is a pure
## query, never stored state. Delegates to [method Entity.attitude_to] for the
## owned-by-someone-else case; that method is the single home for the
## player/enemy relation.
##
## A null [param viewer] can't be MINE or an ALLY (there's no one to be allied
## with), so an owned node reads HOSTILE to it.
##
## State half moved to [method NodeCombat.ownership_bit], so a
## landing gate asks the question the same way against a shadow world as against
## the real one.
func ownership_bit(viewer: Entity) -> int:
	return _combat.ownership_bit(viewer)


func get_owner_color() -> Color:
	if owned_by:
		return owned_by.color
	return Color.WHITE


## World-space point on this node's perimeter facing [param world_target],
## plus optional [param extra_pad] outward. Use for projectile spawns,
## directional badges, or any anchor that should sit on the visible boundary.
func edge_point(world_target: Vector2, extra_pad: float = 0.0) -> Vector2:
	var dir := (world_target - global_position).normalized()
	return global_position + dir * (radius + extra_pad)


## Ring band convention — the single source of truth for how every
## decorative ring around a node expresses its span. A ring is a stroke of
## [param width] whose INNER edge sits [param inner_offset] outward from the
## node's canonical [member radius] (negative `inner_offset` insets the ring,
## so it lies inside the boundary). Returns the stroke CENTERLINE — the radius
## `draw_arc` / `draw_circle(..., filled=false, width)` actually want.
##   inner edge  = radius + inner_offset
##   outer edge  = radius + inner_offset + width
##   centerline  = radius + inner_offset + width / 2   ← returned
## `radius` itself is never redefined by this — it stays the collision /
## edge_point / blade-sim boundary; rings are purely relative to it. Filled
## discs (wash, inner disk) are NOT rings and don't use this. See
## `docs/domain/skillnode-visuals.md` for the band table.
static func ring_centerline(node_radius: float, inner_offset: float, width: float) -> float:
	return node_radius + inner_offset + width / 2.0


## World-space pair `[start, end]` of a segment between [param a] and
## [param b], trimmed to each node's perimeter (plus [param pad] on each end).
## Returns an empty array when the nodes overlap so callers can early-out
## instead of drawing through each other. Static so it reads naturally at
## the call site: `SkillNode.segment_between(from, to)`.
static func segment_between(a: SkillNode, b: SkillNode, pad: float = 0.0) -> PackedVector2Array:
	if a == null or b == null:
		return PackedVector2Array()
	var pa := a.global_position
	var pb := b.global_position
	var delta := pb - pa
	var dist := delta.length()
	var trim_total: float = a.radius + b.radius + pad * 2.0
	if dist <= trim_total:
		return PackedVector2Array()
	var dir := delta / dist
	return PackedVector2Array([
		pa + dir * (a.radius + pad),
		pb - dir * (b.radius + pad),
	])


# ── Combat HP ──────────────────────────────────────────────────────────────

## Max combat HP for this node. State half moved to [method NodeCombat.get_max_hp]
## see it for why a shadow needs to compute this differently
## than a live node does. 0 if unallocated.
func get_max_hp() -> float:
	return _combat.get_max_hp()


## Current combat HP for this node (ephemeral, from the pool's [member PoolStat.current]).
## State half moved to [method NodeCombat.get_current_hp].
func get_current_hp() -> float:
	return _combat.get_current_hp()


## Wire-restore write half of [method get_current_hp] — for [GraphSnapshot]
## decode only. Writes straight into the `node_health` pool's `current`,
## bypassing [method NodeCombat.take_damage] / [method heal_damage] (no
## `damaged`/`healed` signal, no death check): a decode is reconstructing
## ACCUMULATED state that already happened elsewhere, not re-simulating a hit.
## Ensures the board exists first ([method _init_node_board]) so this works on
## a freshly-decoded node whose board has never been touched.
func restore_current_hp(value: float) -> void:
	_init_node_board()
	var hp := node_board.get_stat(&"node_health") as PoolStat
	if hp != null:
		hp.set_current(value)


## Non-allocating passthrough read: returns the combined value of a stat
## visible to this node (entity board if owned, or StatRegistry default if
## orphaned). Does NOT create a stat on [member node_board] — use
## [method _ensure_local_stat] when you need a modifier target. State half
## moved to [method NodeCombat.get_local_value] — that's what
## makes [Mitigation]'s armor/floor reads work on a shadow too.
func get_local_value(stat_id: StringName) -> Variant:
	return _combat.get_local_value(stat_id)


## Passthrough to [method NodeCombat.is_local_volatile]: is [param stat_id]
## volatile on what [method get_local_value] folds for this node.
func is_local_volatile(stat_id: StringName) -> bool:
	return _combat.is_local_volatile(stat_id)


## [method get_local_value] with caller overlays folded after the node bins —
## the passthrough to [method NodeCombat.get_local_value_with]; an id on
## neither board reads [code]null[/code] here, not the def default.
func get_local_value_with(stat_id: StringName, overlays: Array[ModifierBins]) -> Variant:
	return _combat.get_local_value_with(stat_id, overlays)


## Delegates to [method NodeCombat.get_local_terms].
func get_local_terms(stat_id: StringName, overlays: Array[ModifierBins] = []) -> FoldTerms:
	return _combat.get_local_terms(stat_id, overlays)


## Returns (creating if necessary) the [code]node_board[/code] stat for
## [param stat_id]. This IS the modifier target — callers that just need a
## value should use [method get_local_value] instead, which does not allocate.
##
## The `node_health`-is-a-PoolStat-here special case moved to
## [method NodeStatBoard._mint_stat], where it belongs — "which Stat class this
## id takes" is a fact about the board, not about the node holding it. That also
## retired this method's direct write into `node_board._extra_stats`.
func _ensure_local_stat(stat_id: StringName) -> Stat:
	_init_node_board()
	return node_board.ensure_facet(stat_id)


#region Modifier plumbing
## Add an [b]entity-scoped[/b] modifier to this node: it joins [member modifiers]
## and, if the node is currently allocated, is mirrored onto the owner's stat
## board immediately. Deallocating strips it; reallocating re-applies it.
##
## This is the single path for DERIVED entity-scoped node modifiers — addons,
## effects, and loot all route here rather than touching [member modifiers]
## plus the owner's board by hand; the only other writer is the authored
## recompose ([member authored_modifiers]'s setter), which applies the same
## board gate. [AllocationSystem] drives the ownership transitions via
## [method apply_entity_modifiers_to] / [method remove_entity_modifiers_from].
func add_entity_modifier(m: StatModifier) -> void:
	if m == null or _rejects_entity_grant(m):
		return
	modifiers.append(m)
	var board: StatBoard = owned_by.stat_board if owned_by != null else null
	if board != null:
		board.add_modifier(m)


## A post-ready write to [member authored_modifiers]: entries that left the
## authored list leave the runtime list (and the owner's board, when
## allocated); entries new to it join both. Identity is kept — the board
## strips by identity, so the authored instance must be the one it was given.
func _recompose_authored_modifiers(previous: Array[StatModifier]) -> void:
	var board: StatBoard = owned_by.stat_board if owned_by != null else null
	for m in previous:
		if m != null and not authored_modifiers.has(m) and state.modifiers.has(m):
			state.modifiers.erase(m)
			if board != null:
				board.remove_modifier(m)
	for m in authored_modifiers:
		if m != null and not state.modifiers.has(m):
			state.modifiers.append(m)
			# Same gate as add_entity_modifier: the list takes any authored
			# entry (a node-local stat included), the entity board only a
			# grantable one.
			if board != null and not _rejects_entity_grant(m):
				board.add_modifier(m)


## Remove an entity-scoped modifier added by [method add_entity_modifier],
## detaching it from the owner's board if allocated. Removal is by identity.
func remove_entity_modifier(m: StatModifier) -> void:
	if m == null:
		return
	modifiers.erase(m)
	var board: StatBoard = owned_by.stat_board if owned_by != null else null
	if board != null:
		board.remove_modifier(m)


## Mirror every entity-scoped modifier this node carries onto [param board].
## Called by [AllocationSystem] when the node becomes owned.
##
## No multi-board guard here (`StatModifier` holds no `_board`, which is what
## made one cheap): a `board.add_modifier` on an already-applied instance is
## idempotent by design. The local-scale mutator's single-owner assumption
## (decision 9) still holds structurally — this node's own [member modifiers]
## are authored per-node, not shared across SkillNodes — so the
## capability (one instance safely live on N boards) doesn't put THIS array's
## contents on two owners at once; it only makes doing so possible elsewhere,
## deliberately (that's the point of the issue).
func apply_entity_modifiers_to(board: StatBoard) -> void:
	if board == null:
		return
	# One allocation is ONE logical event, so it gets one notification wave.
	# Without the batch, a node granting two modifiers that feed the same
	# downstream stat (`constitution` and `node_health` both feed `node_health`)
	# cascades twice — and that cascade re-syncs every owned node's combat
	# health pool. See StatBoard.begin_batch for the measurement.
	board.begin_batch()
	for m in modifiers:
		if not _rejects_entity_grant(m):
			board.add_modifier(m)
	board.end_batch()


## A node may grant its owner only an [member StatDef.entity_grantable] stat
## (judged with its descendants): revoking anything else on a strip corrupts a
## ledger — a raised `skill_points` cap left `used` at -1 after a forced strip.
## Rejected loudly, the whole modifier (a bundle is all-or-nothing).
func _rejects_entity_grant(m: StatModifier) -> bool:
	var bad := StatRegistry.illegal_leaf(m, false)
	if bad == &"":
		return false
	push_error("%s: a node may not grant '%s' to its entity (StatDef.entity_grantable)" % [name, bad])
	return true


## A node-local grant must target a [member StatDef.local_grantable] stat —
## one production code folds per node; anything else would sit dead on the
## node board. Rejected loudly, the whole modifier.
func _rejects_local_grant(m: StatModifier) -> bool:
	var bad := StatRegistry.illegal_leaf(m, true)
	if bad == &"":
		return false
	push_error("%s: a node may not grant '%s' locally — nothing folds it per node (StatDef.local_grantable)" % [name, bad])
	return true


## The handles this node is currently contributing to its owner's board — what
## [method remove_entity_modifiers_from] would take off, [b]without taking
## anything off[/b].
##
## Pure by design, and that is the whole point: a shadow's cascade has to revoke
## this node's grants from ITS board, and the mutating helper below erases
## [member _scaled_sets] on the REAL node while it works. Splitting the question
## ("what is granted") from the verb ("un-grant it") is what lets both worlds
## share the answer and keeps the `erase` on the live path where it belongs.
##
## A composition swap ([member _scaled_sets] entry) means the parent's own
## leaves are NOT what landed — the scaled set is, so that is what this reports.
func granted_entity_modifiers() -> Array[StatModifier]:
	var out: Array[StatModifier] = []
	for m in modifiers:
		var swapped: Array = _scaled_sets.get(m, [])
		if swapped.is_empty():
			out.append(m)
		else:
			for leaf in swapped:
				out.append(leaf)
	return out


## Strip this node's entity-scoped modifiers from [param board]. Called by
## [AllocationSystem] when the node stops being owned — i.e. the LIVE path, and
## the only one, because of the [member _scaled_sets] erase at the end.
func remove_entity_modifiers_from(board: StatBoard) -> void:
	if board == null:
		return
	# Symmetric with apply_entity_modifiers_to — a dealloc is one event too, and
	# the same double-cascade applies on the way out.
	board.begin_batch()
	for handle in granted_entity_modifiers():
		board.remove_modifier(handle)
	board.end_batch()
	# A swapped set has now left the board, so the swap record is spent. Erased
	# after the removals, never inside the loop above — `granted_entity_modifiers`
	# reads the same dictionary.
	for m in modifiers:
		if _scaled_sets.has(m):
			_scaled_sets.erase(m)


## Apply [param m] to this node's [member node_board] — a node-scoped modifier,
## never reaching the owning entity's board. The public target for [Effect]
## grants (via [method EffectContext.grant]) and for addon `local_modifiers`.
##
## Node-local values are read back with [method get_local_value], which merges
## the node's bins with the owner's through one [method ModifierBins.compute]
## without allocating.
##
## Mirrors [method StatBoard.add_modifier]'s cycle-check -> bind -> resolve-target
## sequence (cross-referenced there too), but does NOT route through it:
## StatBoard.add_modifier resolves its target with plain get_stat, which returns
## null on a sparse node board (silently dropping the modifier), and making it
## ensuring instead would let a stray node-only stat id (stake_level,
## addon_slots) leak onto an entity board. So the three steps are done locally
## against node_board instead, using the legitimate write path
## ([method _ensure_local_stat]) for the target.
func add_local_modifier(m: StatModifier) -> void:
	if m == null or _rejects_local_grant(m):
		return
	_init_node_board()
	var cycle := node_board.cycle_from(m)
	if not cycle.is_empty():
		push_warning("SkillNode.add_local_modifier: rejected a modifier that would close a formula dependency cycle: %s" % cycle)
		return
	# flatten() so a CompositeStatModifier lands its children on node_board;
	# a plain modifier is its own singleton. Mirrors StatBoard.add_modifier —
	# the node-local channel is bundle-aware too.
	for leaf in m.flatten():
		node_board.bind_modifier(leaf)
		_ensure_local_stat(leaf.stat_id).add_modifier(leaf, node_board)
	# Canonical ledger for the local-scale mutator: the PARENT instance
	# (composites stay whole) so the walk can consult its override.
	if not _local_modifiers.has(m):
		_local_modifiers.append(m)
	# A freshly bound handle always arrives at its AUTHORED (al=1)
	# value — an aura re-grant included, since the aura scales by its
	# distance, never the node's allocation ladder. Bring it up to this
	# node's CURRENT allocation level right here, or it sits at baseline
	# until the next stake_level change happens to fire
	# _on_stake_level_changed. `LocalScaleMutator.scale_modifier` is the same
	# universal-law / override walk `apply` already runs per stake change, so a
	# composite's children and any `_local_scale_override` are honoured
	# identically; it needs a live board, which is exactly why this runs
	# after `node_board` is bound above.
	_mutator.scale_modifier(state, m, 1, _last_allocation_level)


## Remove a modifier previously applied by [method add_local_modifier]. Removal
## is by object identity, so callers must hand back the same instance.
func remove_local_modifier(m: StatModifier) -> void:
	if m == null or not _node_board_ready:
		return
	# A composition swap (m._scaled_sets entry) means the parent's own leaves
	# are NOT what's applied — remove the scaled set too, or it would strand
	# on the board.
	var leaves: Array = _scaled_sets.get(m, [])
	if not leaves.is_empty():
		for leaf in leaves:
			node_board.unbind_modifier(leaf)
			var s: Stat = node_board.get_stat(leaf.stat_id)
			if s != null:
				s.remove_modifier(leaf, node_board)
		_scaled_sets.erase(m)
	_local_modifiers.erase(m)
	# Symmetric with add_local_modifier: flatten() returns the same stable child
	# instances, so a composite added earlier is removed leaf-for-leaf.
	for leaf in m.flatten():
		var s: Stat = node_board.get_stat(leaf.stat_id)
		if s != null:
			node_board.unbind_modifier(leaf)
			s.remove_modifier(leaf, node_board)


## Appends [param effect] to [member effects] and re-resolves the central
## emblem so a carve added after this node's first `_sync_visuals()` (procgen's
## post-placement spell-grant roll; a loot-granted [SpellGrant] landing on an
## already-allocated core) actually shows up. Plain `effects.append()` misses
## this — [member archetype] has a setter that resyncs,
## but [member effects] is a bare array with no hook. If the node isn't ready
## yet, its own `_ready()` → `_sync_visuals()` will read the appended effect
## once it runs, so the guard is correct, not just defensive.
func add_effect(effect: Effect) -> void:
	effects.append(effect)
	if is_node_ready():
		_sync_visuals()


## Every [Effect] this node grants to an owner: its own and any carried by
## its addons. [AllocationSystem] grants these on allocate and revokes them
## (keyed by this node) on deallocate.
func get_node_effects() -> Array[Effect]:
	var out: Array[Effect] = effects.duplicate()
	for a in _addons:
		out.append_array(a.effects)
	return out
#endregion


## Tooltip identity — [member display_name] verbatim. Deliberately no
## fabricated id, no scene node name, no hash: an empty string means "no name
## to show", and callers render nothing (a name composer may later fill the
## empty branch). See Tooltip V2.
func get_display_name() -> String:
	return display_name


## The [Graph] this node belongs to — the nearest [Graph] ancestor, or null
## (as [method Gate.get_graph]). For [method get_graph_degree] when only the
## node is in hand (terrain's T, [method NodeCombat.terrain_threshold]).
func get_graph() -> Graph:
	var p := get_parent()
	while p != null and not (p is Graph):
		p = p.get_parent()
	return p as Graph


## True vertex degree in [param graph] — every node sharing an edge with this
## one, regardless of ownership. O(degree): reads [method Graph.get_neighbours]'s
## cached adjacency index. NEVER walk [method Graph.get_edges] per node — see
## `.claude/rules/graph.md`.
## Self-loops ARE counted (+2 each): they are real [Edge] children, and
## `Graph._adjacency` appends both endpoints — so this already agrees with
## [method GraphMirror.get_degree]'s explicit `+ 2 * self_loop_count`. The one
## place the two diverge is **parallel edges**: AStar dedupes them, this
## doesn't. Nothing emits parallel edges today.
func get_graph_degree(graph: Graph) -> int:
	if graph == null:
		return 0
	return graph.get_neighbours(self).size()  # lint: degree — this IS get_graph_degree


## Degree within the induced subgraph of [param entity]'s owned nodes: how many
## of this node's neighbours are also owned by [param entity]. Always
## `<= get_graph_degree(graph)`, and self-loops count +2 as in
## [method get_graph_degree].
##
## [param entity] defaults to this node's own [member owned_by] — that's the
## "degree inside its own territory" reading almost every caller wants, and an
## unallocated node correctly reads 0.
##
## Passing an [param entity] that does NOT own this node is meaningful only if
## you mean it: it counts this node's [param entity]-owned neighbours, so an
## unowned node wedged between two of red's nodes reads 2 for red.
##
## [b]Two things this body deliberately does NOT do[/b] — both were tried and
## both are wrong; see `docs/domain/degree.md` for the long form:
##
## 1. It does not add `2 * self_loop_count`. `Graph._adjacency` already appends
##    BOTH endpoints of a self-loop, so the loop below visits `self` twice and
##    the +2 falls out for free — adding it again double-counts.
## 2. It does not delegate to `entity.navigator.get_degree(self)`. The navigator
##    mirrors only nodes `entity` OWNS, so it answers `-1` for exactly the
##    unowned-node reading documented three lines up.
func get_entity_degree(graph: Graph, entity: Entity = null) -> int:
	if entity == null:
		entity = owned_by
	if graph == null or entity == null:
		return 0
	var count := 0
	for n in graph.get_neighbours(self):
		if n.owned_by == entity:
			count += 1
	return count


## Addons currently attached to this node, in child order. Reads the `_addons`
## ledger rather than scanning children, so it's O(addons) — it sits inside
## `_sync_visuals` and the tooltip/emblem aggregators, both of which run per
## node at graph scale (see .claude/rules/skill-node-scale.md).
##
## Returns a copy: callers may mutate the result (the accessor contract in
## .claude/rules/graph.md). Internal loops iterate `_addons` directly.
func get_addons() -> Array[SkillNodeAddon]:
	return _addons.duplicate()


## Whether this node currently carries an addon of exactly `script` (e.g.
## `has_addon(ClampAddon)`). Iterates `_addons` directly, not `get_addons()` —
## same reasoning as `can_attach_addon` above: the accessor duplicates the
## whole ledger just to check membership, and this is meant to be cheap enough
## to call from `Edge`'s render-state push. `get_script() == script`
## rather than an `is` check, so it generalizes to any addon script without a
## hardcoded type test. A script question, not a kind one — kind is
## [method SkillNodeAddon.get_kind], the scene.
func has_addon(script: Script) -> bool:
	for a in _addons:
		if a.get_script() == script:
			return true
	return false


## Defensive sharpness of this node — the spike magnitude an enemy melee blade
## vertex takes when it sweeps in (0 when unspiked). Sums every SpikeRingAddon's
## `blade_damage` local modifier (one quantity drives both the offensive
## blade_damage and this defensive pop — see docs/design/skill_node_addons.md
## "Spikes"). Sizes the pop burst.
## A temporary ring is blade-local: it never adds defensive power.
func get_spike_power() -> float:
	var total := 0.0
	for a in _addons:
		if a is SpikeRingAddon and not a.is_temporary:
			for mod in a.get_local_modifiers():
				if mod.stat_id == &"blade_damage":
					total += mod.get_effective_value(node_board)
	return total


## Tooltip sections contributed by attached addons. Each entry is
## `{ "title": String, "modifiers": Array[StatModifier], "description": String }`;
## The tooltip fan's AddonsPanel renders them per addon. Addons opt
## in by overriding [method SkillNodeAddon.get_tooltip_modifiers] (e.g. SkillDust
## lists its loot payload) or authoring [member SkillNodeAddon.description] for a
## behaviour-only addon with no modifiers (e.g. Clamp). Addons that contribute
## neither are skipped.
func get_addon_tooltip_sections() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in _addons:
		var mods := a.get_tooltip_modifiers()
		if mods.is_empty() and a.description.is_empty():
			continue
		out.append({"title": a.get_tooltip_title(), "modifiers": mods, "description": a.description})
	return out


## Aggregates this node's [EmblemSpec] candidates for the central-emblem
## resolver (see docs/domain/skillnode-emblem.md): the archetype fallback
## carve, a SPELL carve per granted [SpellGrant], and every
## addon's own [method SkillNodeAddon.get_emblem] contribution. SkillNode never
## interprets these — [EmblemResolver] picks the winning CARVE and collects the
## BLOOMs; this is purely aggregation, mirroring [method get_node_effects] /
## [method get_addon_tooltip_sections].
##
## A null [member archetype] contributes nothing — the honest empty dome —
## rather than silently falling back to a default shape.
##
## A spell grant with no `carve_shape` authored still contributes, with a
## null [member EmblemSpec.shape]. That's deliberate and NOT the same as
## contributing nothing: it claims its (higher) rung so the node reads as an
## empty dome, instead of the archetype fallback winning and dressing a
## landmark node up as a plain territory node. A landmark scene sets no
## archetype, so it contributes nothing here — the KEYSTONE rung stays
## on the ladder for a future bespoke carve.
func get_emblem_contributions() -> Array:
	var out: Array = []
	if archetype != null:
		out.append(archetype.carve_shape.carve(EmblemSpec.Priority.ARCHETYPE, &"archetype"))
	for effect in get_node_effects():
		if effect is SpellGrant and effect.spell_def != null:
			out.append(EmblemSpec.carve(effect.spell_def.carve_shape, EmblemSpec.Priority.SPELL, &"spell"))
	for a in _addons:
		var spec = a.get_emblem()
		if spec != null:
			out.append(spec)
	return out


## Reset node combat health to full. D-9 removed the turn-start refill sweep
## (see [method apply_turn_regen]) — this now fires only on allocation, from
## [method _refresh_hp_binding].
##
## Known and accepted interaction (D-9): because this still fires on
## allocation, a low-HP node can be deallocated and reallocated to come back
## full. That costs 1 DP (+2 MP if the core sits there) and requires topology
## that permits the dealloc without islanding — a real turn-budget price, not
## a bug. Do not "fix" this without a design decision first — see D-9 in
## docs/adr/legacy-mvp-decisions.md.
func refill(silent: bool = false) -> void:
	_combat.refill(silent)


## Notification half of [method refill]'s state change (see [NodeCombat]).
## The HP number itself needs no announcement here: [HealthBar] draws the
## `node_health` pool and hears its `current_changed` directly.
func notify_refilled(prev: float, after: float, silent: bool) -> void:
	if not silent:
		var delta := after - prev
		if delta > 0.0:
			healed.emit(delta, null)
			Events.skill_node_healed.emit(self, delta, null)


## Turn-start regen upkeep (D-9), called once per owned node from
## [method Entity.begin_turn]. Gated, ramping heal:
##
## - took damage since the last upkeep -> [member regen_stacks] resets to 0,
##   no base heal;
## - else if below max HP -> heal [code]node_healing + regen_stacks *
##   node_healing_ramp[/code], then bump the stack;
## - else (already full) -> reset the stack.
##
## Aura healing (D-10) is [i]not[/i] computed here — it ignores this gate and
## grants no ramp, so it lands separately via [HealAuraEffect]'s
## `_on_turn_start` hook, which calls [method heal_damage] on top of
## whatever this method does. Folding it in here would wrongly gate it on
## damage-this-turn.
func apply_turn_regen() -> void:
	var hp := node_board.get_stat(&"node_health") as PoolStat if _node_board_ready else null
	if hp == null:
		return
	var took_damage := _damaged_since_upkeep
	_damaged_since_upkeep = false
	if took_damage:
		regen_stacks = 0
		return
	if hp.current >= hp.value:
		regen_stacks = 0
		return
	var base_heal: float = get_local_value(&"node_healing")
	var ramp: float = get_local_value(&"node_healing_ramp")
	var amount: float = base_heal + float(regen_stacks) * ramp
	regen_stacks += 1
	if amount > 0.0:
		heal_damage(amount, null)


## Apply an incoming hit. Mitigation runs here so attackers don't need to know
## about defender stats; node soaks first, overflow eats core HP iff this is
## the owner's core node. Emits [signal damaged] (and re-emits on the global
## bus) so UI hooks fire even when 0 damage lands.
func take_damage(amount: float, source: HitInstance) -> void:
	_combat.take_damage(amount, source)


## Notification half of [method take_damage]'s state change (see
## [NodeCombat]): the local + global damage announcement and the post-
## mitigation defensive-effect dispatch. `amount`/`before`/`after` name the
## HP pool's values around the deplete; `effective` is the post-mitigation
## number (`damaged.emit` and the dispatch both carry it, matching the
## original contract).
func notify_damaged(_before: float, _after: float, effective: float, source: HitInstance) -> void:
	damaged.emit(effective, source)
	Events.skill_node_damaged.emit(self, effective, source)
	# Post-mitigation amount, so a defensive effect reacts to what actually landed.
	owned_by.dispatch(&"_on_node_damaged", [self, effective])


## Notification half of [method take_damage]'s state change for the "HP hit
## 0, non-core" branch (see [NodeCombat]). [param source] is the [HitInstance]
## that depleted this node, forwarded so [method BattleSystem._on_node_depleted]
## can record the cascade it runs back onto that hit — the emit is
## synchronous, so the record is in place before `take_damage` continues. The core-node branch never calls
## this — an overflowing core node returns before the depleted check, exactly
## as before extraction (core HP is bottomless in the death sense; see
## `.claude/rules/entity-death.md`).
func notify_depleted(source: HitInstance = null) -> void:
	depleted.emit()
	Events.skill_node_depleted.emit(self, source)


## Restore HP by [param amount], clamped at max. Emits [signal healed] (and
## re-emits on the global bus) with the effective delta actually restored.
func heal_damage(amount: float, source: HitInstance) -> void:
	_combat.heal_damage(amount, source)


## Notification half of [method heal_damage]'s state change (see [NodeCombat]).
func notify_healed(_prev: float, _after: float, effective: float, source: HitInstance) -> void:
	if effective > 0.0:
		healed.emit(effective, source)
		Events.skill_node_healed.emit(self, effective, source)


## Notification half of a status-slice mutation — [method
## NodeCombat.apply_status]/`tick_statuses`/`remove_status` call this on every
## apply/tick/remove, mirroring [method notify_damaged]'s host-hook-then-signal
## shape. Never fires for a shadow resolve (`host == null` there — see
## [NodeCombat]), so a preview/AI rollout never touches the live composite.
func notify_statuses_changed() -> void:
	statuses_changed.emit()


## Host contract, live only: [method NodeCombat.add_terrain] saw [param element]'s
## band move from [param from] to [param to].
func notify_terrain_band_changed(element: Element, from: ElementBand, to: ElementBand) -> void:
	terrain_band_changed.emit(element, from, to)


## Host contract, live only (#1796): [method NodeCombat.add_terrain] moved this
## node's heat/cold or Charge. Same host-hook shape as [method notify_statuses_changed].
func notify_terrain_changed() -> void:
	terrain_changed.emit()


## Live only: the conversion cue ([signal catalyst_converted]). The caller
## holds the live-only gate.
func announce_catalyst_converted(converted: Dictionary) -> void:
	catalyst_converted.emit(converted)


## [signal terrain_band_changed] handler (#1796): the band glow, pushed into
## the composite like [method _sync_status_tint] pushes the status tint — the
## element's colour into the slot of the int it counts on (Charge, or heat and
## cold), at the band it is now in (null clears). Drops arrive before rises, so
## a sign flip of t clears Fire's glow, then sets Ice's.
func _on_terrain_band_changed(element: Element, _from: ElementBand, to: ElementBand) -> void:
	if not is_node_ready() or _node_visuals == null:
		return
	var tint := element.identity.tint if element.identity != null else Color.WHITE
	_node_visuals.set_terrain_glow(Terrain.axis_of(element) == Terrain.Axis.CHARGE, tint, to)


## [signal statuses_changed] handler — blends the strongest live status's
## [member StatusDef.tint] into [member NodeVisualsComposite.status_tint] by
## its normalised power as [member status_viewers] may read it ("strongest" =
## highest [method StatusReadout.shown_normalised] — a foreign presence row
## counts as one stack;
## a tie keeps the first-applied row, i.e. [method NodeCombat.get_statuses]'s
## own application order). No statuses → WHITE (base modulate restored).
## Guarded like [method play_hit_flash] — a poison kill can re-enter this via
## the forced-dealloc cascade while the composite is mid-teardown.
func _sync_status_tint() -> void:
	if not is_node_ready() or _node_visuals == null:
		return
	var strongest: NodeStatus = null
	var strongest_power := 0.0
	for row in _combat.get_statuses():
		var p := StatusReadout.shown_normalised(row, status_viewers)
		if p > strongest_power:
			strongest = row
			strongest_power = p
	if strongest == null:
		_node_visuals.set_status_tint(Color.WHITE, 0.0)
	else:
		_node_visuals.set_status_tint(strongest.def.tint, strongest_power)


## [member subtype] setter's push-down, sibling of
## [method _sync_status_tint]. `null` (no subtype stamped, e.g. a
## hand-authored sandbox node) restores WHITE — same identity-element idiom as
## "no status". A stamped subtype composes its [member NodeSubtype.tint]
## through [method Emissive.at] at its [member NodeSubtype.emissive_tier]:
## `regular.tres` carries WHITE + INERT, which round-trips to WHITE, so a
## regular node's modulate does not shift from today's.
func _sync_subtype_tint() -> void:
	if not is_node_ready() or _node_visuals == null:
		return
	if subtype == null:
		_node_visuals.subtype_tint = Color.WHITE
	else:
		_node_visuals.subtype_tint = Emissive.at(subtype.tint, Emissive.stops(subtype.emissive_tier))

# ── Internals ──────────────────────────────────────────────────────────────


## Ownership changed: materialize the board and refill, or reset to empty.
##
## [b]There is no per-node subscription to the owner's `node_health`[/b] (one
## per owned node would be O(owned) full pipeline evaluations per allocation).
## The cap is DERIVED on read from that same baseline ([method NodeCombat._hp_pool]'s
## provider), and the pool stores damage taken rather than an absolute fill
## ([method PoolStat.stores_missing]), so there is no per-node copy to keep in
## step and nothing to invalidate. What is left is the ownership transition
## itself, which is genuinely per-node and genuinely rare.
func _refresh_hp_binding() -> void:
	if owned_by != null and owned_by.stat_board != null:
		_init_node_board()
		refill(true)
	else:
		_reset_combat_health()


func _reset_combat_health() -> void:
	var hp := node_board.get_stat(&"node_health") as PoolStat if _node_board_ready else null
	if hp != null:
		hp.set_current(0.0)


## Materialize [member node_board] from [constant DEFAULT_NODE_BOARD] — a deep
## clone, exactly like [method Entity._ready] does with the entity template.
## Deep because `duplicate(true)` is what gives this node its OWN `stake_level`
## pool and `addon_slots` stat; a shallow copy (or `resource_local_to_scene` on
## the template, the other candidate) would leave every SkillNode in the level
## sharing one set of Stat instances, and every local modifier would apply
## globally. `resource_local_to_scene` does NOT recurse into sub-resources —
## each Stat would need the flag individually — which is exactly the discipline
## the Entity pattern avoids having to remember.
##
## Lazy, and called from every write path (both proxy setters,
## [method _ensure_local_stat], [method add_local_modifier]): a node that never
## needs a board never pays for one.
func _init_node_board() -> void:
	if _node_board_ready:
		return
	# The authored board when a scene composed one, the shared template otherwise
	# — either way a deep clone, so this node owns its Stat instances outright.
	# Deep matters: `resource_local_to_scene` on the template would NOT recurse
	# into sub-resources, so every SkillNode in the level would share one set of
	# Stats and every local modifier would apply globally. Same reason
	# Entity._ready duplicates instead of relying on the flag.
	# The clone itself is state's: see NodeState.ensure_board. Everything from
	# here down is the node's wiring onto that fresh instance.
	state.ensure_board(DEFAULT_NODE_BOARD)
	# The reactive edge feeding the local-scale mutator, and the read side
	# of the `stake_level__current` accessor. Connected here rather than in the
	# template because a signal connection is not a resource property.
	node_board.stake_level.current_changed.connect(_on_stake_level_changed)
	node_board.stake_level.value_changed.connect(allocation_state_changed.emit)
	# `addon_slots = base(0) + stake_level` — authored on the template as an
	# intrinsic instead of built in code, so the formula is a one-file edit and
	# binds through the ordinary reactive path. Unconditional, mirroring
	# Entity._ready: an authored board needs its intrinsics applied just as much
	# as a cloned template does.
	node_board.apply_intrinsics()
	# Push the AUTHORED backings, not the proxy getters — the getters would read
	# the pool's just-cloned state and overwrite what the author set.
	node_board.stake_level.base_value = float(_stake_level_backing)
	node_board.stake_level.set_current(float(_allocation_level_backing))
	# The collision-bit registry. Connected here (once, guarded by
	# `_node_board_ready` above) rather than in the template, same reasoning as
	# `stake_level.current_changed` two lines up — a signal connection is not a
	# resource property, and `node_board` is a fresh instance from this point on.
	node_board.stat_created.connect(_on_node_stat_created)
	# Belt-and-braces for a `node_board` that arrived already carrying a minted
	# defender stat (an authored board assigned pre-ready, or a future decode
	# path) — `duplicate(true)` above would have carried it over, and its mint
	# (and `stat_created` emission) already happened before the connect just
	# above could see it. No such .tres is authored today.
	for id in _DEFENDER_LAYER_BITS:
		var existing := node_board.get_stat(id)
		if existing != null:
			_watch_defender_stat(id, existing)


## [signal StatBoard.stat_created] handler — fires once, the moment
## [method StatBoard._mint_stat] first mints a sparse stat on [member
## node_board]. Every mint on this board reaches here, including ids nothing
## below cares about (`armor`, `node_healing`, …); the dictionary lookup is
## the whole filter.
func _on_node_stat_created(id: StringName, stat: Stat) -> void:
	if _DEFENDER_LAYER_BITS.has(id):
		_watch_defender_stat(id, stat)


## Subscribe once to [param stat]'s [signal Stat.value_changed] and sync the
## collision bit immediately, covering both callers: the freshly-minted path
## ([method _on_node_stat_created]) and the already-minted defensive path in
## [method _init_node_board]. One connection for the stat's whole lifetime —
## [member StatBoard._extra_stats] never erases an entry once created
## (`stats_system/stat_board.gd:248`), so there is never a matching disconnect
## to write, and this must never be called twice for the same [param stat].
##
## Tolerates a DEFERRED emission fine: [method Stat._emit_value_changed] may
## coalesce inside [method StatBoard.begin_batch]/[method StatBoard.end_batch]
## (e.g. [method apply_entity_modifiers_to]'s batch, or a future node-board
## batch), and this handler only reads [method Stat.get_value] when it
## eventually fires — never assumes the toggle is synchronous with whatever
## `add_modifier`/`remove_modifier` call caused it.
func _watch_defender_stat(id: StringName, stat: Stat) -> void:
	stat.value_changed.connect(_sync_defender_bit.bind(id, stat))
	_sync_defender_bit(id, stat)


## The registry's single writer: keyed on [param stat]'s
## own LOCAL value, never on which addon — or bare granted [StatModifier],
## the temporary-upgrade path included — put a nonzero value there. A
## node that never has the stat never reaches this at all; that is correct,
## not a missed case.
func _sync_defender_bit(id: StringName, stat: Stat) -> void:
	# float(), not a bare `!= 0.0` — get_value() on a BOOL stat (`deflection`)
	# returns a real GDScript `bool` (Stat._coerce), and a cross-type
	# bool/float comparison is not the numeric coercion this wants. float()
	# converts bool -> 0.0/1.0 the same as it does an int or a float.
	set_collision_layer_value(_DEFENDER_LAYER_BITS[id], float(stat.get_value()) != 0.0)
	BladeDefenderZones.mark_broadphase_dirty()


## Push the authored [member stake_level] backing into the node-board pool's
## cap. Clones the board on demand (a written cap is its birth event for an
## unallocated node); the pool itself is baked, so it is never absent after.
func _push_stake_level() -> void:
	_init_node_board()
	node_board.stake_level.base_value = float(_stake_level_backing)


## Push the [member allocation_level] backing into the node-board pool's
## current — the pool's clamp is what keeps fill ≤ cap. Clones the board on
## demand like [method _push_stake_level].
func _push_allocation_level() -> void:
	_init_node_board()
	node_board.stake_level.set_current(float(_allocation_level_backing))


## Hooked to the stake pool's `current_changed` — the reactive edge that runs
## the local-scale mutator once per allocation_level change. Per-node
## cost, not per-read: the mutator retunes the canonical modifier instances
## in place, and `Resource.changed` propagation re-derives every board that
## holds a reference.
func _on_stake_level_changed(new_current: Variant) -> void:
	var new_al := int(new_current)
	var old_al := _last_allocation_level
	_last_allocation_level = new_al
	_mutator.apply(state, old_al, new_al, get_node_effects(), self)
	allocation_level_changed.emit()


## The local-scale law lives in [LocalScaleMutator] (docs/adr/0004);
## this node owns only the trigger above and the two forwarders below.
var _mutator := LocalScaleMutator.new()


## Every leaf currently applied through a scaled effect-set — the read half of
## [method clear_scaled_effect_sets], for the same reason
## [method granted_entity_modifiers] exists.
func scaled_effect_leaves() -> Array[StatModifier]:
	return _mutator.scaled_effect_leaves(state)


## Strip any scaled effect-sets applied to [param board] — called just before
## an ownership transition revokes the effect instances, because a swapped set
## is applied OUTSIDE the effect ledger and would strand on the board otherwise.
func clear_scaled_effect_sets(board: StatBoard) -> void:
	_mutator.clear_scaled_effect_sets(state, board)


## Ownership-transition fill writer: a node that stops being owned
## empties its fill. NO LONGER the fill authority — it never invents a 1 for
## newly-owned nodes; the allocate path (allocate / force_allocate /
## register_scene_authored_ownership) owns increments. The old `elif
## allocation_level == 0: allocation_level = 1` branch was the accident that
## kept fill writes working; it is gone on purpose.
func _refresh_alloc_count() -> void:
	if owned_by == null:
		allocation_level = 0


## Pixels of radius added by the current stake level. Level 1 (the ~99% case)
## adds nothing.
func _stake_growth() -> float:
	return (stake_level - 1) * stake_radius_delta


## Republishes the derived [member radius] / [member inner_radius] after any of
## their three inputs changed. There is no cached value to update — the point
## of the getters is that there can't be one to go stale — so this only has to
## notify and resync.
func _refresh_radius() -> void:
	radius_changed.emit()
	if not is_node_ready():
		return
	_sync_collision()
	if _scout_marker != null:
		_scout_marker.ring_radius = radius
	if element_gain_pips != null:
		element_gain_pips.node_radius = radius
	_sync_visuals()


# Addon plumbing. Carrier owns its `modifiers` array as the source-of-truth
# for AllocationSystem, so addons mutate it directly here (append/erase).
# While allocated we also push/pop live on the entity board so the effect
# is immediate — same StatModifier instance, no double-pop because
# AllocationSystem iterates the (now-updated) array on dealloc.
#
# Attaching is `add_child` — there is deliberately no `attach_addon()` wrapper.
# A second entry point would be the old AddonAnchor rebuilt with extra
# steps; future validation (slot caps, compatibility) belongs right here, in
# the `child_entered_tree` handler every path already flows through.

func _on_addon_added(c: Node) -> void:
	if c is SkillNodeAddon:
		_attach_addon(c)


func _on_addon_removed(c: Node) -> void:
	if c is SkillNodeAddon:
		_detach_addon(c)


## How many addons are attached. Prefer this to `get_addons().size()` — the
## accessor duplicates the whole ledger just to count it.
func get_addon_count() -> int:
	return _addons.size()


## Whether an addon of `kind` (a scene path — [method SkillNodeAddon.get_kind])
## would legally attach
## right now: an open slot AND no unique-collision. Read-only —
## `_attach_addon` itself is UNCHANGED and still enforces only `unique`,
## never slots (slot enforcement stays locally scoped to the temp-upgrade
## gate; this is not general enforcement). Callers that want slot enforcement call this instead of
## reimplementing it.
func can_attach_addon(kind: String) -> bool:
	if get_addon_count() >= int(get_local_value(&"addon_slots")):
		return false
	for a in _addons:
		if a.unique and a.get_kind() == kind:
			return false
	return true


## Idempotent against the `_addons` ledger, NOT against call ordering — see
## [member _addons]. Attaching twice is a no-op, so tree re-entry can't
## double-apply an addon's modifiers.
func _attach_addon(a: SkillNodeAddon) -> void:
	if _addons.has(a):
		return
	if a.unique:
		for existing in _addons:
			if existing.get_kind() == a.get_kind():
				push_error("Duplicate unique addon %s on %s; rejecting." % [a.get_kind(), name])
				# Refuse it, but never FREE it under the editor — scene
				# authoring is the blessed path, so freeing here would silently
				# delete an authored node out of the user's open scene on load.
				if not Engine.is_editor_hint():
					a.queue_free()
				return
	_addons.append(a)
	# Mint the addon_slots stat for addon carriers — must run after the
	# ledger append (the mint's sparse check reads it) and before any modifier
	# transfer below, so a formula-bound addon modifier can bind the pool.
	_init_node_board()
	# Draw order is the addon's own business — see SkillNodeAddon.BASE_Z. The
	# carrier deliberately doesn't write it.
	#
	# The transfer runs under the editor too: `modifiers` is derived and never
	# serialized (only `authored_modifiers` is), so an addon's stats showing on
	# an open scene cannot compound into the .tscn on save.
	# A temporary addon (a swing's temp upgrade) never transfers: the swing
	# folds its modifiers as overlays (MeleeAttackPlan.overlays_for).
	if not a.is_temporary:
		# No clone-and-track needed: every StatModifier sub-resource an
		# addon .tscn carries sets `resource_local_to_scene = true`, so Godot
		# already hands each `instantiate()` its own private copy — the modifier
		# a script-built addon builds in code was always private too. Either
		# way `a.get_local_modifiers()` / `a.get_entity_modifiers()` are already
		# this carrier's own instances; detach can just ask the addon again.
		for m in a.get_local_modifiers():
			add_local_modifier(m)
		for m in a.get_entity_modifiers():
			add_entity_modifier(m)
	a.visible = not sensed
	_sync_visuals()
	addons_changed.emit()


func _detach_addon(a: SkillNodeAddon) -> void:
	if not _addons.has(a):
		return
	_addons.erase(a)
	# Mirror `_attach_addon`'s `_sync_visuals()`: a departing addon stops
	# contributing its emblem, so the carve must be re-resolved — otherwise a
	# consumed SkillDustAddon (looted relic) leaves its LOOT gem dent behind.
	# Runs for a temporary addon too, same as attach.
	_sync_visuals()
	if a.is_temporary:
		addons_changed.emit()
		return
	# Reverse whatever attach added: identity never changed at attach
	# time, so `a` (still alive here — this fires from `child_exiting_tree`,
	# before it's freed) hands back the exact same instances to remove.
	for m in a.get_local_modifiers():
		remove_local_modifier(m)
	for m in a.get_entity_modifiers():
		remove_entity_modifier(m)
	a.on_detached()
	addons_changed.emit()


## The owner's turn start reaching this node's addons — see
## [method SkillNodeAddon.on_turn_start]. Iterates a copy: a hook may detach.
func run_addon_turn_start() -> void:
	for a in _addons.duplicate():
		if is_instance_valid(a) and not a.is_temporary:
			a.on_turn_start()


## How long a core's presence takes to glide between two nodes. Named because
## [CameraDirector] sizes a [MoveCoreCommand]'s camera hold off it and a
## bare literal there would silently drift out of step with this one. It sits
## slightly ABOVE [constant CommandApplier.CORE_HOP_SLIDE_DELAY] on purpose —
## the hops of a multi-hop walk overlap so the walk reads as a cascade.
const CORE_SLIDE_DURATION := 0.25

## Core-movement slide-in. Called on the *new* core slot after
## AllocationSystem.move_core commits; retargets the old CoreMarker glide onto
## [CorePresence] (the slot look + CoreSigilBloom) — the look offsets to the
## previous slot's world position and tweens back to local zero, while the
## bloom extinguishes for the travel and bursts back in on arrival (see
## core_presence.gd). The underlying `core_location` has already flipped (and
## `core_active`/the sigil were refreshed) — this is purely the visual
## catch-up. No-op if this isn't actually the core node, it's sensed (its
## whole ShaderStack — and CorePresence with it — is hidden), or the offset is
## degenerate (same node).
func play_core_slide_from(world_pos: Vector2, duration: float = CORE_SLIDE_DURATION) -> void:
	if not is_node_ready() or not is_core() or sensed:
		return
	var offset := world_pos - global_position
	if offset.is_zero_approx():
		return
	_node_visuals.glide_core_presence(offset, duration)


## Brief red pulse on the body. Auto-runs on the `damaged` signal; also
## callable externally (FloatingNumberLayer flashes the core with its floater).
func play_hit_flash() -> void:
	if is_node_ready() and feedback != null: feedback.play_hit_flash()


## Danger-red pulse — marks a node that a denied deallocation would island.
func blink_blocked() -> void:
	if is_node_ready() and feedback != null: feedback.blink_blocked()


## Short "bzzt — no" shake + red tint — the node the player tried but failed to
## deallocate.
func shake_denied() -> void:
	if is_node_ready() and feedback != null: feedback.shake_denied()


## Whether the cursor is inside this node's padded pick ring. Several nodes can
## be at once where rings overlap; [member _hover_owner_id] says which ONE of
## them is hovered — the only one that rings, reports to `Events`, and clicks.
var _mouse_hovering: bool = false
var _forced_hover: bool = false
## Instance id (never a reference: a freed owner must not latch) of the node
## that owns the mouse hover, or 0. Static: there is one mouse.
static var _hover_owner_id: int = 0

## This node's own hover changed — its pick ring won or lost the mouse.
signal hover_changed(hovered: bool)


static func _hover_owner() -> SkillNode:
	var o := instance_from_id(_hover_owner_id) if _hover_owner_id != 0 else null
	return o as SkillNode if is_instance_valid(o) else null


func is_mouse_hovered() -> bool:
	return _hover_owner_id == get_instance_id()


func _on_pick_mouse_entered() -> void:
	_mouse_hovering = true
	if _hover_owner() == null:
		set_pointer_hover(true)


func _on_pick_mouse_exited() -> void:
	_mouse_hovering = false
	set_pointer_hover(false)


## The one door to pointer hover: the game's pick area and a sandbox mount (whose
## viewport has physics picking off) both call it. `true` takes hover, handing
## over from the previous owner; `false` releases it if this node owns it.
func set_pointer_hover(hovered: bool) -> void:
	if hovered:
		if not is_mouse_hovered():
			_take_hover()
		return
	if not is_mouse_hovered():
		return
	_hover_owner_id = 0
	_sync_hover_ring()
	hover_changed.emit(false)
	if not Engine.is_editor_hint():
		Events.skill_node_unhovered.emit()


## Where pick rings overlap, the node whose rim is nearest the cursor owns the
## hover — re-asked on every motion, so it hands over mid-overlap and a
## still-covered node reclaims the hover once the owner's ring is left.
func _arbitrate_hover(event: InputEvent) -> void:
	var owner_node := _hover_owner()
	if owner_node == self:
		return
	if owner_node != null and owner_node._mouse_hovering \
			and owner_node._rim_distance(event) <= _rim_distance(event):
		return
	set_pointer_hover(true)


func _rim_distance(event: InputEvent) -> float:
	return (make_input_local(event) as InputEventMouse).position.length() - radius


func _take_hover() -> void:
	var previous := _hover_owner()
	_hover_owner_id = get_instance_id()
	# A handover keeps the unhovered-then-hovered order consumers were built
	# on (CombatReadout only clears on unhover).
	if previous != null and previous != self:
		previous._sync_hover_ring()
		previous.hover_changed.emit(false)
		if not Engine.is_editor_hint():
			Events.skill_node_unhovered.emit()
	_sync_hover_ring()
	hover_changed.emit(true)
	if not Engine.is_editor_hint():
		Events.skill_node_hovered.emit(self)


## Highlights this node from outside real mouse hover — e.g. the melee command
## tray's blade blips, where hovering a blip should light up
## the SkillNode it represents. A plain bool, not a ref-count: the one caller
## (MeleeBody) owns exactly one hovered node at a time and clears it explicitly
## on refresh/teardown, so there's nothing to double-count.
func set_forced_hover(active: bool) -> void:
	_forced_hover = active
	_sync_hover_ring()


func _sync_hover_ring() -> void:
	if hover_ring == null:
		return
	if is_mouse_hovered() or _forced_hover:
		hover_ring.show()
	else:
		hover_ring.hide()


func _on_pick_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseMotion:
		_arbitrate_hover(event)
		return
	if not is_mouse_hovered():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			left_clicked.emit(self)
		# Right-click is handled node-independently in
		# PlayerInputController._unhandled_input — see the comment there.


const NODE_LAB_SCENE := "res://skill_node/visuals/panel/skill_node_lab.tscn"


## Editor-only: opens the node visuals lab scene in the editor.
func _open_node_lab() -> void:
	if not Engine.is_editor_hint():
		return
	Engine.get_singleton(&"EditorInterface").open_scene_from_path(NODE_LAB_SCENE)
