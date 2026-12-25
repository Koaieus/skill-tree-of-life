class_name RangedDamageFormula

## Pure-function damage formula for a single ranged shot. One hit per firing
## position; RangedAttackPlan.resolve() loops the authored firing schedule
## and accumulates DamageInstances.
##
## Per-shot model deliberately: lets future flat armour reduce each impact
## instead of one big number, and supports staggered VFX hits.
##
## Reads `ranged_damage` from the firing node's local stat board — the
## entity board intrinsic formula (`floor(DEX / 10.0)`) plus any node-local
## addons contribute to the value, so the UI and resolver stay dumb.
##
## Timing is NOT this function's job — see docs/domain/attack-timeline.md
## "The ranged volley ramp". `arrival_time` used to be `distance /
## PROJECTILE_SPEED`, which let allocation order leak into combat outcome
## (a near leaf firing third could still land before a far leaf firing
## first). The ramp is authored against the volley's own distance span
## instead: RangedAttackPlan.resolve_against() normalizes each reaching
## leaf's distance to target into 0..1 across [d_min, d_max] and stamps it
## onto `HitInstance.structural_key` — seconds are assigned later, by
## `OutcomeSchedule.compile()`'s `Cadence.RAMP` branch, off
## `PresentationTempo.volley_stagger_span` /
## `volley_flight_time` (#543). `compute()` itself leaves `arrival_time` at
## the HitInstance default (0.0) — it never had seconds to stamp.

## [param ammo_type] is the arrow this shot spends (#957) — stamped onto the
## hit so the landing knows what it was, and (#495) scaling the loosed amount
## by [member AmmoType.damage_scale] BEFORE mitigation (owner 2026-09-18:
## "reduced raw damage + added poison status stacks"). Null is a plain base
## shot. The type's riders, if any, are further hits — see [method riders_for].
## [param pierce_cache] is one volley's: arrows from one firing node and ammo
## type share a single [FoldTerms], resolved once.
static func compute(attacker: Entity, firing_node: SkillNode, target: SkillNode,
		ammo_type: AmmoType = null, pierce_cache: Dictionary = {}) -> DamageInstance:
	var hit := RangedHitInstance.new()
	hit.attacker = attacker
	hit.ammo_type = ammo_type
	hit.ammo_type_id = ammo_type.id if ammo_type != null else &""
	hit.type = DamageInstance.Type.PHYSICAL
	hit.target = target
	hit.origin = firing_node
	hit.read_node = firing_node
	hit.amount = _read_offense(firing_node.get_combat() if firing_node != null else null)
	if ammo_type != null:
		hit.amount *= ammo_type.damage_scale
	var pierce_key := [firing_node.get_instance_id() if firing_node != null else 0, ammo_type]
	if not pierce_cache.has(pierce_key):
		pierce_cache[pierce_key] = _read_pierce(firing_node.get_combat() if firing_node != null else null, ammo_type)
	hit.armor_pierce = pierce_cache[pierce_key]
	return hit


## The shot's pierce: the firing node's local `armor_pierce` under the arrow
## type's own authoring ([member AmmoType.uses_board_pierce] /
## [member AmmoType.armor_pierce_modifiers]); a plain shot takes the board's.
static func _read_pierce(firing_slice: NodeCombat, ammo_type: AmmoType) -> FoldTerms:
	if ammo_type == null:
		var none: Array[StatModifier] = []
		return Mitigation.pierce_terms(firing_slice, true, none)
	return Mitigation.pierce_terms(firing_slice, ammo_type.uses_board_pierce, ammo_type.armor_pierce_modifiers)


## The riders pass of a typed arrow's landing: every one of the arrow's
## [member AmmoType.on_hit_effects], in authored order, run against ONE
## [HitLanding] anchored at [param hit]'s slot in [param hits] (where the
## caller has already put it). An untyped or
## riderless arrow still sets off a primed node it lands on. The landing is paired to the arrow, so each emitted rider is
## a dud iff the arrow is ([member HitInstance.paired]); each rider is stamped
## with the arrow's [member HitInstance.ammo_type_id], and the arrow takes the
## landing's [member HitInstance.hit_key] — its riders are the hits sharing
## it. An arrow with no riders and no stacks emits nothing and stays keyless
## (`0`).
## The landing then [method HitLanding.place]s its span: the arrow first, its
## riders after it (ADR 0092); the copied
## [member HitInstance.structural_key] puts them all on the arrow's beat, where
## list order is the tiebreak ([method OutcomeSchedule.compile]). A volley's
## many arrows on one node therefore re-apply under each def's
## [member StatusDef.reapply] rule — `ACCUMULATE` on poison is what makes
## ranged the poison specialist.
##
## [param gather_cache] becomes the landing's [member HitLanding.gather_cache]:
## a volley passes one dict to every arrow so splashes on one node sweep once;
## the default is a fresh dict per call — no sharing.
##
## [param stacks] is the volley's stacks rider ([method stacks_rider]), one
## instance for every arrow; null = none. It runs on the landing after the
## type's own effects and is never added to them: that array is shared by every
## arrow of the type.
##
## Rides the wire for free: [AttackRecord] serialises any `Kind.STATUS` hit by
## its def's `resource_path`, and a gated dud replays as power 0, which
## [method NodeCombat.apply_status] ignores.
static func ride(hit: DamageInstance, hits: Array[HitInstance], gather_cache: Dictionary = {},
		stacks: OnHitEffect = null) -> void:
	var arrow := hit as RangedHitInstance
	if arrow == null:
		return
	var effects: Array[OnHitEffect] = []
	if arrow.ammo_type != null:
		effects = arrow.ammo_type.on_hit_effects
	var landing := HitLanding.riding(arrow, hits, gather_cache)
	landing.target_mask = SkillNode.Ownership.HOSTILE
	# Every rider carries its arrow's ammo id; `place()` runs this over the span.
	landing.stamper = func(h: HitInstance) -> void:
		if h != arrow:
			h.ammo_type_id = arrow.ammo_type_id
	OnHitEffect.run_all(effects, landing)
	if stacks != null:
		stacks.apply(landing)
	landing.place()
	if hits.size() - landing.anchor <= 1 and effects.is_empty():
		arrow.hit_key = 0


## The rider a volley whose arrows each plant [param stacks] of [param element]
## ([method RangedAttackPlan.stacks_per_arrow]) puts on every arrow
## ([method ride]): the element's own [member Element.terrain] at that power.
## The gather lands it as terrain on the arrow's own node only; a go-off's
## copies carry none of it. Null when there are no stacks to plant.
static func stacks_rider(element: Element, stacks: int) -> ApplyStatusEffect:
	if element == null or element.terrain == null or stacks <= 0:
		return null
	var rider := ApplyStatusEffect.new()
	rider.def = element.terrain
	rider.power = float(stacks)
	return rider


## [param hit]'s type's riders alone, a volley's stacks not among them, in the
## order [method ride] places them after it — built on a list holding just the arrow, which is then dropped.
static func riders_for(hit: DamageInstance, gather_cache: Dictionary = {}) -> Array[HitInstance]:
	if not hit is RangedHitInstance:
		return []
	var hits: Array[HitInstance] = [hit]
	ride(hit, hits, gather_cache)
	hits.erase(hit)
	return hits


## Ranged's GATE — the arrow's; its riders follow it through
## [member HitInstance.paired], so the two never disagree on whether an
## arrival is a dud. Decided once, by its first asker
## ([method RangedHitInstance.resolve_gate]): on a fresh resolve, as the
## arrow's beat opens. False if the target is no longer allocated/hostile to
## [param attacker], or the firing node's slice ([param origin_slice], looked up in the landing world) is
## gone. A veto is a veto, not a re-plan — callers mark
## [member HitInstance.gated] and mutate nothing.
static func passes_gate(attacker: Entity, node: NodeCombat, origin_slice: NodeCombat) -> bool:
	if origin_slice == null or not origin_slice.is_allocated():
		return false
	if node == null or not node.is_allocated():
		return false
	return node.ownership_bit(attacker) == SkillNode.Ownership.HOSTILE


## A Scout action's arrow ([ScoutShotPlan]): a carrier that deals nothing
## whatever its type's [member AmmoType.damage_scale], never crits and lands on
## any node. Its riders go on with [method ride_scout].
static func scout_arrow(attacker: Entity, firing_node: SkillNode, target: SkillNode,
		ammo_type: AmmoType) -> DamageInstance:
	var hit := ScoutCarrier.new()
	hit.attacker = attacker
	hit.ammo_type = ammo_type
	hit.ammo_type_id = ammo_type.id if ammo_type != null else &""
	hit.type = DamageInstance.Type.PHYSICAL
	hit.target = target
	hit.origin = firing_node
	hit.read_node = firing_node
	hit.amount = 0.0
	return hit


## The riders pass of a Scout action's arrow, the sibling of [method ride]:
## the arrow type's own [member AmmoType.on_hit_effects] and nothing else, each
## paired to [param hit] (a dud iff the carrier is) and stamped with its ammo
## id, listed after it on its beat. [param hit] is already stamped and in
## [param hits]. Unlike [method ride] the landing has no ownership mask and is
## never placed, so the carrier heads no gather: a primed node it lands on does
## not go off.
static func ride_scout(hit: DamageInstance, hits: Array[HitInstance]) -> void:
	var arrow := hit as ScoutCarrier
	if arrow == null or arrow.ammo_type == null:
		return
	var landing := HitLanding.riding(arrow, hits)
	var first := hits.size()
	OnHitEffect.run_all(arrow.ammo_type.on_hit_effects, landing)
	for i in range(first, hits.size()):
		hits[i].ammo_type_id = arrow.ammo_type_id
	if hits.size() == first:
		arrow.hit_key = 0


## The Scout action's GATE: only the firing node's slice
## ([param origin_slice], looked up in the landing world) must still be
## allocated when its arrow leaves. The target is never asked: owned or not,
## hostile or not, the arrow lands.
static func passes_scout_gate(origin_slice: NodeCombat) -> bool:
	return origin_slice != null and origin_slice.is_allocated()


## The firing node's slice in the world this hit is landing in — the gate's
## allocation check must come from THAT world, or a shadow would ask the real
## board whether a node this volley already cost the firer is still theirs.
static func _origin_slice_of(hit: HitInstance, world: CombatWorld) -> NodeCombat:
	if hit.origin != null and is_instance_valid(hit.origin):
		return world.combat_for(hit.origin)
	return null


## The one read of "what does this firing node's shot deal", called by
## [method compute] as each shot is scheduled — i.e. at LAUNCH, before any
## arrow in the volley has landed.
##
## [b]There is no land-time re-read any more (owner call 2026-08-23).[/b] #503
## added one here; it is gone. An arrow is loosed with the damage it was loosed
## with, and a shot already in flight does not consult the archer again:
##
## [i]"recalculating while arrows are mid-flight makes no sense... if the first
## 2 arrows kill the target, it'd be for the remaining 3 arrows, which do
## nothing"[/i]
##
## That last clause is why nothing is lost: a volley that overkills its target
## does not need stale damage corrected, because [method
## RangedHitInstance._passes_gate] vetoes those arrows outright. The GATE stays
## live; only the arithmetic froze. See docs/domain/attack-timeline.md, "Offense
## is snapshotted at commit time".
##
## Takes the firing node's [NodeCombat] rather than the [SkillNode] (#498 step
## 3) because [method NodeCombat.get_local_value] is the same merge
## [method SkillNode.get_local_value] delegates to — same value, one spelling.
static func _read_offense(firing_slice: NodeCombat) -> float:
	if firing_slice == null:
		return 0.0
	return float(firing_slice.get_local_value(&"ranged_damage"))


## Ranged's gated hit — the ranged sibling of [BladeDamageInstance]
## (`attack/melee/sim/blade_damage_instance.gd`). Its gate is decided once, by
## its first asker ([method resolve_gate]): on a fresh resolve, as its beat
## opens. [method land_on] is called once per
## hit by [OutcomeApplier] in [member HitInstance.arrival_time] order
## (docs/domain/attack-timeline.md).
##
## The gate is the ONLY live read here. The `amount` [method compute] stamped at
## launch is the amount that lands — see [method RangedDamageFormula._read_offense]
## for the owner call that removed the land-time re-read.
class RangedHitInstance extends DamageInstance:
	## The [AmmoType] this arrow was (#957); null for a plain base shot.
	var ammo_type: AmmoType = null
	## The attacker this shot was fired for is [member HitInstance.attacker] —
	## promoted to the base class in #507 so the shared [CritRoll] can read its
	## board. The gate needs it to check the target is still HOSTILE to them,
	## not just still allocated (a node can be captured by a third party
	## mid-volley).

	## Lands nothing when [method resolve_gate] vetoes — no mutation at all:
	## the gate is a veto, not a re-plan. By the time this runs the gate is
	## normally already decided (see there); asking again is a no-op.
	func land_on(node: NodeCombat, world: CombatWorld) -> void:
		resolve_gate(world)
		if gated:
			return
		super.land_on(node, world)

	## The veto, decided once against this arrow's own target slice, by its
	## first asker: [method HitGather.stage_one] as a fresh arrow's beat opens
	## (the arrow heads its own span: its paired riders land after it), else a rider landing ahead of it
	## ([method HitInstance.rider_gated]), else [method land_on]. Vetoed if the
	## target is no longer allocated/hostile, or the firing node
	## ([member HitInstance.origin]) is no longer allocated — an earlier beat's cascade can deallocate either: the target (this
	## volley's own overkill) or the origin (a DIFFERENT attack, or this
	## volley's own forced-dealloc cascade, islanding the firing leaf). A veto
	## marks [member HitInstance.gated] so VFX can render the dud beat
	## distinctly from a hit that landed and fully mitigated to zero. A
	## hand-set [member HitInstance.gated] stands.
	func resolve_gate(world: CombatWorld) -> void:
		if _gate_resolved:
			return
		_gate_resolved = true
		if gated:
			return
		var node: NodeCombat = world.combat_for(target) if target != null and is_instance_valid(target) else null
		gated = not RangedDamageFormula.passes_gate(attacker, node,
				RangedDamageFormula._origin_slice_of(self, world))

	var _gate_resolved: bool = false


## A Scout action's arrow: gated on its firing node alone
## ([method RangedDamageFormula.passes_scout_gate]) and never rolling a crit,
## so its paired riders copy "no crit" from it. Zero amount, so its landing
## moves nothing; rebuilt from a record it is a plain zero-amount hit.
class ScoutCarrier extends RangedHitInstance:
	func resolve_gate(world: CombatWorld) -> void:
		if _gate_resolved:
			return
		_gate_resolved = true
		if gated:
			return
		gated = not RangedDamageFormula.passes_scout_gate(
				RangedDamageFormula._origin_slice_of(self, world))

	func draws_own_crit() -> bool:
		return false
