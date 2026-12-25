class_name HighlightProvider
extends RefCounted

## Base contract for anything that drives the highlight overlays — attack plans,
## core-move targeting, future hover/inspect modes. Only ONE provider is active
## at a time (see [HighlightController]); the overlays paint whatever the active
## provider describes. A provider tags nodes with a [enum HighlightRole] and
## optionally hands back a [RangeVisual] of rings + edges.
##
## [AttackPlan] extends this (its plan state IS its highlight state). Lighter
## providers (core-move) are pure view-state snapshots the controller rebuilds.

## Semantic roles for visualizing graph elements participating in the active
## provider. Overlays read these per node/edge and render accordingly — they
## don't care whether a role came from a melee right-click, a derived ranged
## firing position, or a core-move reachability sweep.
enum HighlightRole {
	NONE,
	ORIGIN,           ## Melee pivot / magic source / ranged firing position / core start.
	MEMBER,           ## Secondary participant (melee blade member).
	HOSTILE_TARGET,   ## Committed enemy target / active core-move landing.
	FRIENDLY_TARGET,  ## Committed allied target (heals / buffs).
	IN_RANGE,         ## Valid candidate the provider would accept.
	CASTER,           ## Owned node eligible to originate the armed attack (cast a spell, fire a shot).
	INVALID,          ## A candidate that can take no more: still pickable, refused at the launch (ranged: a target that has taken all its volleys this turn).
	REACHABLE,        ## Core-move: an owned node reachable within the MP budget.
	PATH,             ## Edge role: a reachable / on-route edge (core-move).
	PROPAGATION,      ## Aim-time propagation preview (#679), driven by [MagicAttackPlan].
	ALLOCATABLE,      ## Manage mode: unowned node the player can allocate (adjacent + SP gated).
	PENDING_REMAINDER, ## Mass-allocate confirm: on the route but past the SP-affordable prefix.
	PREDICTED_THREAT, ## Melee aim-time prediction (#782): this defender pops a vertex or shatters an edge.
	FORFEIT,          ## Node the pending action removes from its owner: a deallocate cascade, a gate flip's stranded set.
}

## Fires whenever the provider's internal state shifts (pivot picked, blade
## toggled, target set, drag preview moved, …). [HighlightController] rebinds
## this across provider swaps and re-emits as [signal HighlightController.provider_state_changed]
## so the overlays subscribe once to the controller, not to every provider.
signal state_changed
## What this provider answers changed while its state did not: a result it works
## out over several frames came in ([method MeleeAttackPlan.advance_prediction]).
## A repaint is all it asks for, so only [HighlightController] listens, and
## re-emits it as [signal HighlightController.provider_state_changed]. Whoever
## rebuilds off the state listens to [signal state_changed] alone.
signal answers_changed


## Visualization role for [param node] under this provider's current state.
## Default NONE; concrete providers override for the nodes they care about.
func get_node_role(_node: SkillNode) -> HighlightRole:
	return HighlightRole.NONE


## Optional plain range circle radius around [param node] (e.g. ranged
## firing-position reach). Default 0 = no circle.
func get_node_range(_node: SkillNode) -> float:
	return 0.0


## Fraction (0..1) of the [method get_node_range] circle to draw lit, dashed
## in proportion — ranged: shots left / max shots, so a spent leaf draws none.
## Default 1.0 = solid. Never shrinks the reach itself.
func get_node_range_fill(_node: SkillNode) -> float:
	return 1.0


## Which [IndicatorTheme] the overlay dresses this provider's roles in — a key
## into [member NodeHighlightOverlay.themes]. An unmapped key (or role) falls
## back to the overlay's default theme, then to the plain ring.
func get_theme_key() -> StringName:
	return &"default"


## World-space direction an indicator on [param node] points along (a swing's
## sweep, a shot's line). [code]Vector2.ZERO[/code] = no facing.
func get_node_facing(_node: SkillNode) -> Vector2:
	return Vector2.ZERO


## [param node]'s position in a sequence along the provider's shape (blade
## member, volley shot). -1 = not part of a sequence.
func get_node_order(_node: SkillNode) -> int:
	return -1


## The "+N" overclock pip on [param node]: points its best caster carries above
## the spell's base cap (ADR 0089 §2). 0 = no pip.
func get_node_pip(_node: SkillNode) -> int:
	return 0


## The pip on [param node] reads red: the loadout is above what any caster
## reaching it carries, so picking it would trim. Meaningless without a pip.
func is_node_pip_red(_node: SkillNode) -> bool:
	return false


## A small count on [param node]: lit marks in [code]x[/code] of the total in
## [code]y[/code] (ranged: volleys taken of volleys allowed this turn).
## [code]Vector2i.ZERO[/code] = no marks.
func get_node_marks(_node: SkillNode) -> Vector2i:
	return Vector2i.ZERO


## [param node] is a committed pick that is "not using your full spec" — its
## pick trimmed the loadout (ADR 0089 §4). The indicator mounts its muted look.
func is_node_muted(_node: SkillNode) -> bool:
	return false


## Optional richer reach description — rings + edges. Returned [code]null[/code]
## (or empty) = nothing to paint. Magic plans hand back the active spell's
## range_finder visual; core-move hands back its reachable/route edges.
func get_range_visual() -> RangeVisual:
	return null
