@abstract
class_name AttackPlan
extends HighlightProvider
## Abstract parent class for a plan for an [Entity] preparing an attack.
##
## Holds shared state (attacker, mode) and the input + visualization contract:
## concrete plans are built through named domain verbs (melee
## `set_pivot` / `clear_pivot` / `toggle_member`, ranged and magic
## `set_target`) — the click grammar that drives them is the armed stack's
## ([MeleeMode], [BladeMode], [RangedMode], [MagicMode], [TargetMode]); they expose visualization roles via
## [method HighlightProvider.get_node_role], and emit
## [signal HighlightProvider.state_changed] whenever any of their internal state
## shifts (pivot picked, blade toggled, target set, spell selected, etc.).
## BattleSystem rebinds [signal HighlightProvider.state_changed] across plan
## swaps so UI subscribes once to the system, not every plan.
##
## The highlight contract (HighlightRole enum, get_node_role, get_node_range,
## get_range_visual, state_changed) lives on [HighlightProvider] — a plan is one
## kind of highlight provider among several (core-move is another).

var attacker: Entity
var mode: BattleSystem.AttackMode

## The RNG seed [method resolve] runs under — the one input that makes a
## stochastic resolution reproducible.
##
## [b]The authority mints this, not the plan.[/b] Under
## `docs/domain/multiplayer-sync-model.md` the host stamps a seed, resolves
## with it, and posts it alongside the outcome; any peer handed
## (intent + seed) can replay the attack and land on a bit-identical result.
## That is what makes a re-resolve-and-compare desync check EXACT: without
## the seed, a peer's crit draws differ and a mismatch cannot be told apart
## from a genuine divergence.
##
## Per-ATTACK rather than a session-global stream on purpose. A global stream
## makes every peer's result depend on having consumed prior draws in the
## same order — the ordering fragility that sank lockstep in #473. A seed
## carried by the action it resolves has no such coupling.
##
## All three modes read it (#507). Magic arms its propagation walk off it and
## derives a crit stream from it; melee and ranged consume it only for crits,
## via [method CritRoll.stream_for]. Nothing in an attack may draw from the
## global RNG — see `test/unit/attack/test_attack_determinism.gd`.
##
## 0 = "unstamped", which resolves under a FIXED stream. That is deliberate
## for previews and AI scoring: a tooltip that reshuffles its crits on every
## repaint is worse than one showing a stable representative roll. It is
## [b]not[/b] the same roll the real cast will make — the launch path stamps
## a fresh seed.
var resolve_seed: int = 0

## The viewing seat's fog, for caller-side vision filtering: set by whoever
## mints the plan for a seat; null (no fog) on an AI's or a decoded plan until it
## flies, when [HighlightController] gives it the seat's. The plan only reads it.
##
## The VIEWER's, not the attacker's: under [SeatPolicy] couch handover the
## acting entity is not the viewing seat. So a plan filters what it answers and
## never bakes one viewer's fog into a target set ([SpellTargetUnion]).
var viewer_vision: VisionSystem = null


## The plan's [member mode], lower-cased: [code]&"melee"[/code] /
## [code]&"ranged"[/code] / [code]&"magic"[/code]. Theming branches on mode
## here and nowhere else.
func get_theme_key() -> StringName:
	return StringName((BattleSystem.AttackMode.keys()[mode] as String).to_lower())


## The RNG [method resolve] should draw from, armed off [member resolve_seed].
## Concrete plans with a stochastic resolution call this; deterministic ones
## ignore it.
func seeded_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = resolve_seed
	return rng


## The plan's wire form (#511) — mode, attacker id, seed. Subclasses call
## `super(graph)` and add their own fields.
##
## [param graph] is required because node ids mint LAZILY: a subclass must
## read one through [method Graph.get_stable_id], never `node.stable_id`,
## or a hand-authored node serializes as 0 and resolves to nothing on the
## far side, silently (`.claude/rules/multiplayer-sync.md`).
##
## What crosses is INPUT only. Resolution residue —
## [member MeleeAttackPlan.last_events] and friends, the `_cached_*` target
## sets — is rebuildable from these fields on any peer and must not ride
## along.
func to_dict(_graph: Graph) -> Dictionary:
	return {
		"mode": int(mode),
		"attacker": attacker.entity_id if attacker != null else 0,
		"seed": resolve_seed,
	}


## How far this plan's spend runs past what its attacker can pay out of the
## plan's own budget — the host's launch-time affordability sum (ADR 0035), read
## by [method BattleSystem._can_afford]. 0 for a mode with no plan-level budget.
func budget_overrun() -> int:
	return 0


## How many per-swing purchases this plan carries past the attacker's
## `<concept>_aspect` caps — the host's launch-time aspect check (ADR 0035),
## read by [method BattleSystem._can_afford] beside [method budget_overrun].
## 0 for a mode with no per-swing aspect cap.
func aspect_overrun() -> int:
	return 0


## What this plan's launch takes from its attacker's element pools, element id
## to points — refused by [method BattleSystem._can_afford] when
## [method ElementPool.can_pay] says the pools are short, paid by
## [method BattleSystem._commit] on every machine. `{}` for a plan that forges
## no element.
func element_bill() -> Dictionary[StringName, int]:
	var none: Dictionary[StringName, int] = {}
	return none


## One error per [method element_bill] line [member attacker]'s pools cannot
## pay, in the bill's order; empty = payable. For a subclass's [method validate].
func _unpaid_lines() -> Array[String]:
	var errors: Array[String] = []
	var bill := element_bill()
	for element in bill:
		var line: Dictionary[StringName, int] = {element: bill[element]}
		if not ElementPool.can_pay(attacker, line):
			errors.append(&'Not enough %s points (%d < %d)' \
					% [element, ElementPool.held(attacker, element), bill[element]])
	return errors


## Visible through [member viewer_vision]; no vision system means no fog.
## Highlights ask it themselves: the overlays paint every graph node, while a
## click is separately gated by [code]input_pickable[/code].
func _is_seen(node: SkillNode) -> bool:
	return viewer_vision == null or viewer_vision.is_visible(node)


## The write behind a plan's `set_reach`: an [param element] that takes no
## shape changes nothing, whatever the points; 0 points then drop the reach;
## anything else sets it. Returns whether [param fields] changed; the plan
## announces it.
static func _write_reach(fields: ElementFields, element: StringName, points: int) -> bool:
	if not HitGather.takes_shape(element):
		return false
	if points <= 0:
		return _drop_reach(fields)
	if fields.shape_element == element and fields.shape_points == points:
		return false
	fields.set_shape(element, points)
	return true


## The write behind a plan's `clear_reach`. Returns whether there was a reach
## to drop; the plan announces it.
static func _drop_reach(fields: ElementFields) -> bool:
	if fields.shape_points <= 0:
		return false
	fields.set_shape(&"", 0)
	return true


## Whether this plan's launch is one of its attacker's volleys at its target:
## what [method BattleSystem._commit] counts toward `volleys_per_target`. Base:
## no. A ranged volley says yes; a Scout action says no.
func counts_as_volley() -> bool:
	return false


## Read the base fields back. Subclasses call this from their own
## `static from_dict` before filling in their mode-specific slots — see
## [AttackPlanCodec] for why the dispatch is not a static on this class.
func _read_base(d: Dictionary, graph: Graph) -> void:
	attacker = graph.get_by_entity_id(int(d.get("attacker", 0))) if graph != null else null
	resolve_seed = int(d.get("seed", 0))


## error messages, empty = valid
@abstract func validate() -> Array[String]


## The AP this plan's launch spends — what [method resolve_against] stamps
## on [member AttackOutcome.ap_cost] and what the UI asks BEFORE a launch
## exists (Launch buttons, `Enter`, reform). Melee and magic pay 1; ranged
## overrides to 0 (#957). Affordability is per verb, never a blanket "have
## any AP" — see [method PlayerInputController.can_afford].
func ap_cost() -> int:
	return 1


## Run this plan in [param world] and return what happened (#536, closing #498
## step 3). Called for BOTH preview (UI tooltips, AI scoring) and commit — the
## launch flow computes its record with this and then replays that record, so
## "the preview is the execution path" is a fact rather than a discipline.
##
## [b]The outcome is ALREADY LANDED in [param world] when this returns.[/b] That
## is the contract, and it is what every gate below depends on: magic's
## candidate filter reads ownership, so wave N's kill has to be in the world
## before wave N+1 selects, and the only honest way to put it there is to land
## it. Ranged and melee do not gate during selection, but they land here too —
## one contract, so a caller never has to know which mode it is holding, and so
## every mode's post-mitigation numbers, cascades and pops are settled by the
## same [OutcomeApplier] pass in every mode.
##
## [b]Which world is the caller's choice, and the real world is never it.[/b]
## Owner call 2026-08-23 — [i]"shadow always"[/i]. Resolution mutates a
## [method CombatWorld.shadow] and nothing else, which is what leaves
## [OutcomeApplier] the sole mutator of the real world with nothing to suppress.
## See [method BattleSystem.apply_launch_command] for the launch path and
## docs/domain/attack-timeline.md for the timeline this sits in.
@abstract func resolve_against(world: CombatWorld) -> AttackOutcome


## [method resolve_against] on a throwaway shadow — what a preview, a tooltip
## or an AI rollout wants, since none of them own a world and all of them must
## leave the real one untouched.
##
## The shadow is freed before this returns, which is safe because an
## [AttackOutcome] holds real [SkillNode]s throughout: a hit's target is its
## IDENTITY, and only the STATE it was resolved against lived in the shadow (see
## [CombatWorld]).
func resolve() -> AttackOutcome:
	var world := CombatWorld.shadow()
	var outcome := resolve_against(world)
	world.free_shadow()
	return outcome

## The [SkillNode]s this plan's wind-up hangs off — what the camera pivots on
## before the shot opens (the centroid of the visible ones) and the "from" end
## of the span it frames. The plan interprets [param outcome], the result its
## commit resolved: ranged answers the leaves that outcome's hits fire from;
## melee and magic ignore it and answer their source. A null [param outcome]
## is an aim-time read, answered off the plan alone. Empty means "nothing to
## pivot on": the span is then the targets alone.
func windup_anchors(_outcome: AttackOutcome) -> Array[SkillNode]:
	return []


## all required slots filled
func is_valid() -> bool:
	return validate().is_empty()


## Wipe plan-internal selection state back to its initial empty form. Keeps the
## plan instance (and any sticky mode-level preferences like melee swing_cw)
## alive — the UI's RESET button calls this so the player can re-target without
## re-picking the mode. Default is a no-op; subclasses override and emit
## state_changed when they've actually cleared something.
func reset() -> void:
	pass


func _to_string() -> String:
	var cls: String = str(get_script().get_global_name()) if get_script() else "AttackPlan"
	var mode_name: String = BattleSystem.AttackMode.keys()[mode]
	var atk: String = attacker.display_name if attacker != null else "?"
	return "<%s %s by %s>" % [cls, mode_name, atk]
