@tool
class_name PoolStatDef
extends StatDef

## Abstract base for pool stats. A PoolStat IS the cap — modifiers target the
## pool stat id directly and the pipeline computes the maximum. `.current` is
## the separate ephemeral game state.
##
## Concrete subclasses:
##   - StandardPoolStatDef — fixed-cap pool (HP, AP, DP, …), optional
##     heal-on-cap-rise.
##   - GrowablePoolStatDef — gauge that grows when filled (XP), with a
##     post-grow mode (keep / reset / overflow).
##
## Subclasses customise behaviour by overriding the two virtuals below.
## PoolStat itself stays agnostic to which subclass it holds.

@export var min_value: int = 0

## How this pool replenishes at its owner's turn start. Read by
## StatBoard.apply_per_turn_upkeep(), which delegates to PoolStat.run_turn_upkeep()
## per pool — no hand-wired line in Entity._on_turn_started. See
## docs/domain/stat-upkeep-and-combat.md "Turn-start upkeep" for the verb model.
##   NONE   — no automatic upkeep (default).
##   REFILL — current restored to the cap. For reset-each-turn budgets (AP, DP, movement).
##   ADD    — current += the value of the stat
##            [method resolved_per_turn_stat_id] answers: the concept's gain
##            facet (xp ← `xp_per_turn`, `fire_pool` ← `fire_element`).
##   CUSTOM — dispatches to PoolStat._custom_turn_upkeep(board), a virtual the
##            *stat* subclass overrides. For upkeep that touches the stat's own
##            extra state (skill_points' wound-heal moves the `wounded` bin).
##            (The other two PoolStatDef virtuals live on the *def* because they
##            vary by cap-shape; this one's on the stat because it varies by the
##            stat's bins — behaviour lives where its data lives.)
##   HOST_ADD — ADD's companion read, but the amount enters through the pool's
##            HOST door instead of the pool replenishing itself (#997):
##            `health` ← `core_healing` goes through [method EntityCombat.heal]
##            so `healing_received` is consulted exactly once, like every other
##            heal. [method PoolStat.run_turn_upkeep] does nothing for this
##            mode; `Entity._apply_turn_upkeep` reads
##            [method PoolStat.host_upkeep_amount] and calls the door. The def
##            stays declarative — it names the rate and the route, never a
##            line of upkeep code.
enum PerTurnMode { NONE, REFILL, ADD, CUSTOM, HOST_ADD }
@export var per_turn_mode: PerTurnMode = PerTurnMode.NONE

## ADD / HOST_ADD override: the id of the scalar carrying the per-turn amount.
## Wins over [member per_turn_role]. Set this only when the rate stat is no
## facet of the pool's concept: `health` replenishes by `core_healing` (D-25),
## which is named for the mechanic rather than for the pool it fills.
@export var per_turn_stat_id: StringName = &""

## ADD / HOST_ADD: the role of the facet, of this pool's own concept
## ([member StatDef.identity]), that carries its per-turn amount. An element's
## pool names [code]COUNT[/code], `xp` names [code]GAIN[/code].
@export var per_turn_role: StatDef.Role = StatDef.Role.NONE

## Whether this pool's upkeep also runs on its owner's FIRST turn, which every
## other pool skips (an entity opens in the state it spawned in). True for a
## pool that starts empty and must open holding one turn's income (the
## element pools). Read by [method StatBoard.apply_first_turn_upkeep].
@export var fills_on_first_turn: bool = false


## The stat id this pool's ADD / HOST_ADD upkeep reads: a written
## [member per_turn_stat_id], else the [member per_turn_role] facet of this
## pool's own concept, else empty. Nothing ties a pool to its gain by how the
## two ids are spelt.
func resolved_per_turn_stat_id() -> StringName:
	if per_turn_stat_id != &"":
		return per_turn_stat_id
	if identity == null or per_turn_role == StatDef.Role.NONE:
		return &""
	var gain := StatRegistry.facet_def(identity.id, per_turn_role)
	return gain.id if gain != null else &""


## Called by PoolStat when `current` crosses *up* to the cap (replenish event).
## `excess` is the amount of the inbound replenish that was clipped by the
## cap-clamp — defs may use it (e.g. OVERFLOW growth carries it forward) or
## ignore it. Default: no-op.
func on_pool_filled(_stat: PoolStat, _excess: float) -> void:
	pass


## How `current` responds when this pool's cap MOVES UP.
##   PIN    — cap rises, `current` sits where it is (the bar looks emptier).
##   FOLLOW — `current` rises by the same delta, so the relative fill holds.
##            This is the D-21 ratchet on `health`; see PoolStat._follow_cap_delta.
enum CapRise { PIN, FOLLOW }

## How `current` responds when this pool's cap MOVES DOWN.
##   CLAMP  — `current` only moves if it would exceed the new cap.
##   FOLLOW — `current` drops by the same delta even when it had headroom
##            ("shrink with"), then the clamp invariant still applies.
enum CapFall { CLAMP, FOLLOW }

## [b]The clamp is an INVARIANT, not one of these modes.[/b] `current` is bounded
## by the cap after either policy runs, and no mode can switch that off. Budget
## that legitimately exceeds the maximum is a *separate bin* — see
## [SurplusPoolStat], whose `surplus` sits outside the cap and which the
## cap-change policy must never touch (deallocation_points / movement_points).
##
## Replaces `StandardPoolStatDef.heal_on_max_increase` (#555): that bool was a
## degenerate two-value CapRise living on one subclass, while the fall half was
## hardcoded and the whole thing was skippable by writing `base_value` directly.
@export var on_cap_rise: CapRise = CapRise.PIN
@export var on_cap_fall: CapFall = CapFall.CLAMP


func _validate_property(prop: Dictionary) -> void:
	if prop.name == "value_type":
		# BOOL is meaningless for a pool cap; hide it from the inspector.
		prop.hint_string = "INT,FLOAT"
