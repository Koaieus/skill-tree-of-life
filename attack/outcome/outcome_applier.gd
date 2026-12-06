class_name OutcomeApplier

## The one place an [AttackOutcome] is applied to the world — the double-
## dispatch counterpart to [method HitInstance.land_on] (#381). A static
## utility rather than a Node/system: [method BattleSystem._apply_outcome]
## is its only caller today (#474 made VFX a pure observer, so the
## original two-caller design this issue started from no longer applies —
## see the plan/issue history), but it's named and isolated deliberately as
## the deterministic "apply this outcome" boundary #458's command-replay
## model will want.


## Land every hit in SCHEDULE order (structure, not append order), a beat's
## aspect riders after the rest of it ([method drain]), waiting out
## each hit's `arrival_time` on [param clock]: its [method drain] is the clock. The
## required [param world] picks live vs shadow, with no preview flag below;
## [param alloc] is read only by a live [GateFlipInstance] landing.
## See docs/domain/hit-resolution.md "OutcomeApplier.apply: the parameters".
static func apply(outcome: AttackOutcome, world: CombatWorld,
		clock: BeatClock = null, alloc: AllocationSystem = null) -> void:
	var beat: BeatClock = clock if clock != null else BeatClock.instant_clock()
	if outcome.schedule == null:
		outcome.schedule = OutcomeSchedule.compile(outcome)
	# Marks already announced this apply: a blast's cue fires on its first
	# landed hit and never again.
	var announced: Dictionary = {}
	await drain(HitQueue.over(outcome.hits), world, beat, alloc,
			outcome.crit_stream, announced)


## The landing loop — [method apply]'s, and a spell wave's mid-walk
## ([method SpellResolver.resolve_against]), one implementation for both. Lands
## [param queue] to empty, in its order within the beat order (a beat's aspect
## riders after all of its other hits, ADR 0092), a hit [method land_one]
## pushes included: one [method land_one] per hit, waiting out each hit's
## `arrival_time` on [param beat]. An instant clock never parks, so a caller
## that must not wait (the wave) calls this un-awaited and it runs to the end
## synchronously. [param announced] is [method apply]'s once-per-mark blast
## set; null = announce nothing (the wave's cast world has no audience).
static func drain(queue: HitQueue, world: CombatWorld, beat: BeatClock,
		alloc: AllocationSystem = null, crit_rng: RandomNumberGenerator = null,
		announced: Variant = null) -> void:
	# One `schedule_index` group is one beat for the removal collector: every
	# node stripped by the group's landings spills over their union, flushed
	# before the next group lands (CombatWorld.flush_removals).
	var group := -1
	var opened := false
	# The beat order (ADR 0092). A beat is a run of equal `structural_key`;
	# within it every hit lands in queue order except an aspect rider
	# ([method HitInstance.is_aspect_rider]), which is held and lands, in queue
	# order, once the queue yields a hit of another key or runs dry. A same-key
	# hit pulled meanwhile (a pushed one included) lands ahead of the held
	# riders: all of a beat's damage, then all of its aspect riders.
	#
	# A held rider on a node its beat's landed hits stripped (the
	# [DeallocEntry]s a kill writes onto its hit, a replay's recorded ones
	# alike; a cracked core is none) lands as a dud: a node the beat's damage
	# depletes takes none of its aspect riders (ADR 0092 §3). Kept here, not on
	# the world: the removal collector flushes per `schedule_index`, which
	# splits an arrow from its own riders.
	#
	# Held riders release as PAYLOADS, one per landing entry ([_RiderPayload]):
	# the first held rider opens one, and the release then takes that entry's
	# held riders, in queue order, before any other entry's. Each still lands
	# alone; the entry's reaction lands after its last one.
	var held: Array[HitInstance] = []
	var payload: _RiderPayload = null
	var incoming: HitInstance = null
	var depleted := {}
	var beat_key := NAN
	var gathered := {}
	while true:
		if incoming == null and queue.has_next():
			incoming = queue.next()
		var hit: HitInstance
		var released := false
		if not held.is_empty() and (incoming == null
				or incoming.structural_key != held[0].structural_key):
			var at := payload.index_in(held) if payload != null else -1
			if at < 0:
				payload = _RiderPayload.open(held[0], world)
				at = 0
			hit = held[at]
			held.remove_at(at)
			released = true
		elif incoming != null:
			hit = incoming
			incoming = null
			if hit.target != null and hit.is_aspect_rider():
				held.append(hit)
				continue
		else:
			break
		if hit.target == null:
			continue
		# The first hit always opens a group: a cast's walk drains its waves
		# before `OutcomeSchedule.compile`, while every index is still -1.
		if not opened or hit.schedule_index != group:
			opened = true
			world.flush_removals()
			group = hit.schedule_index
			# Stage one (#1798): the beat's gather, over the whole group, before
			# any of it lands; a group the drain re-enters is never gathered
			# twice.
			if not gathered.has(group):
				gathered[group] = true
				HitGather.stage_one(queue.group(group), world, queue, crit_rng)
		# `advance_to` is declared `-> void`, so the analyzer calls this await
		# redundant — it is a runtime coroutine (it parks on a timer) and
		# dropping the await would land the whole volley on frame one.
		@warning_ignore("redundant_await")
		await beat.advance_to(hit.arrival_time)
		# Any hit of a new key opens a beat, a rider-only one included: a
		# released rider of this beat still reads the set its damage filled.
		if hit.structural_key != beat_key:
			beat_key = hit.structural_key
			depleted.clear()
		elif hit.is_aspect_rider() and not hit.gated and depleted.has(hit.target):
			hit.gated = true
		land_one(hit, world, alloc, crit_rng, queue)
		for e: DeallocEntry in hit.deallocations:
			if e != null and e.node != null and not e.was_core:
				depleted[e.node] = true
		if released:
			payload.collect(hit)
			if payload.index_in(held) < 0:
				payload.close()
				payload = null
		if announced != null:
			_announce_blast(hit, world, announced)
	world.flush_removals()


## [signal Events.blast_landed] for [param hit]'s [member HitInstance.blast_mark],
## the first time that mark lands this apply — live only, the same shadow guard
## as the pop cue in [method land_one]. Lives in [method apply] rather than
## [method land_one]: the once-per-mark set is per apply, and a mid-walk
## caller lands on a cast world that has no audience anyway.
static func _announce_blast(hit: HitInstance, world: CombatWorld, announced: Dictionary) -> void:
	var mark := hit.blast_mark
	if mark == null or hit.gated or world.is_shadow() or announced.has(mark):
		return
	announced[mark] = true
	if is_instance_valid(mark.centre):
		Events.blast_landed.emit(mark)


## One landing, gate and cue included — the body of [method apply]'s loop, and
## the only place a [method HitInstance.land_on] is reached from.
##
## Extracted (#536) because magic cannot wait for that loop: its candidate
## filter reads ownership, so wave N's kill has to be IN the world before wave
## N+1's filter runs, and [method SpellResolver.resolve_against] therefore lands
## each wave mid-walk. Calling this rather than re-deriving the same four lines
## there is what keeps "the sim and the real path agree" a structural fact —
## there is one landing implementation, and the world it lands in is an
## argument.
##
## Never [code]await[/code]s, deliberately: the clock is [method apply]'s
## concern, so a mid-walk caller pays no coroutine and cannot accidentally
## stagger a wave it meant to land at once.
##
## [b]The crit is a fact of the hit, fixed before its riders land.[/b] Given
## [param crit_rng] — a fresh resolve's [member AttackOutcome.crit_stream] —
## a gather head has already drawn its crit as its beat opened
## ([method HitGather.stage_one], handed the same stream by [method drain]), and
## its span and copies carry it, so here [method CritRoll.decide] is a no-op for
## them. A lead that is no gather head draws here, right before it lands,
## reading [param world] as the landings before it left it. A rider draws its
## LEAD's crit (once) and copies it. Null on a replay (a rebuilt record carries
## no stream): the recorded crit lands as-is. Never key that off a per-hit field
## — a recorded hit with no dealloc would read as fresh and re-draw. A hit that
## does not reach its landing (freed target or origin) draws nothing here; a
## gather head drew at beat open regardless.
##
## [param _queue] is the worklist this landing drains from ([method drain]);
## null = a standalone landing. Unread here: the gather (#1798) pushes a beat's
## copies from [method drain], once per beat, not one hit at a time.
static func land_one(hit: HitInstance, world: CombatWorld,
		alloc: AllocationSystem = null, crit_rng: RandomNumberGenerator = null,
		_queue: HitQueue = null) -> void:
	if hit == null:
		return
	if not hit.ice_cues.is_empty() and not world.is_shadow():
		_announce_ice(hit)
	# The beat's terrain telemetry: counted on the live world only, here where
	# the head lands whatever its target.
	if not hit.terrain_sums.is_empty():
		world.book_terrain(hit.terrain_sums)
	if hit.target == null:
		return
	# A rebuilt record arrives with its deallocations pre-populated (the
	# record's contract, see DeallocEntry); a fresh resolve never does. So
	# this is the replay signal: a record feeds the beat its recorded spill, a
	# fresh landing has the spill the flush computes written onto the entries
	# it just produced.
	var recorded := not hit.deallocations.is_empty() or not hit.settle.is_empty()
	if recorded:
		world.feed_recorded(hit.deallocations)
		world.feed_settle(hit.settle)
	else:
		world.track_hit(hit)
	# A bunker knock-off lands on the node's addons, not on a slice.
	if hit.kind == HitInstance.Kind.ADDON_DESTROY:
		(hit as AddonDestroyInstance).land_destroy(world)
		return
	# A fuse's gate flip (#1209) lands on the TOPOLOGY, not on a slice — and
	# live it needs [param alloc], the one flip-and-cascade implementation.
	if hit.kind == HitInstance.Kind.GATE_FLIP:
		(hit as GateFlipInstance).land_flip(world, alloc)
		if not recorded:
			world.track_entries(hit.deallocations)
		return
	# Re-checked here rather than hoisted: an earlier beat's cascade can
	# free a target between landings. `origin` is checked too — a
	# mid-volley cascade can just as easily free the FIRING node (e.g. a
	# ranged leaf islanded by this same volley's overkill), and no hit's
	# `land_on` is handed a freed one. This is instance-validity only, the
	# coarse net in front of the landing; the meaningful allocated/hostile
	# gate is each mode's own `HitInstance.resolve_gate` (RangedHitInstance,
	# BladeDamageInstance), which guards its own reads and is decided once —
	# on a fresh resolve by `HitGather.stage_one` as a head's beat opens,
	# before this net; else by the first rider or `land_on` to ask.
	if not is_instance_valid(hit.target):
		return
	if hit.origin != null and not is_instance_valid(hit.origin):
		return
	# The identity -> state translation, in the one place that performs it.
	# `hit.target` stays the real node throughout; what varies is the slice it
	# resolves to.
	var slice := world.combat_for(hit.target)
	if slice == null:
		return
	if crit_rng != null:
		CritRoll.decide(hit, crit_rng, world)
	# An element rider stage one already landed ([HitGather]): it took its
	# head's crit there, so its landing does not run twice.
	if hit.staged:
		return
	var was := [slice.terrain_t(), slice.charge()] \
			if hit is StatusInstance and slice is NodeCombat and not world.is_shadow() else []
	hit.land_on(slice, world)
	# A terrain stack landing outside the gather (an unstaged rider) is booked
	# here, on the live world, as what it changed.
	if not was.is_empty():
		var landed := slice as NodeCombat
		if landed.terrain_t() != int(was[0]) or landed.charge() != int(was[1]):
			var book := TerrainBook.new()
			book.book_landing(int(was[0]), int(was[1]), landed.terrain_t(), landed.charge())
			world.book_terrain(book.sums)
	if not recorded:
		world.track_entries(hit.deallocations)
	# A recorded PRESENTATION cue (#536; the Ice cues are the other), announced on the mutation clock
	# because this is the mutation clock. Guarded exactly like [NodeCombat]'s
	# `host != null` branch: a shadow world has no audience, so the authority's
	# compute pass stays silent and the cue fires on the live replay — see
	# [member HitInstance.popped_vertex].
	if hit.popped_vertex != null and not world.is_shadow():
		Events.blade_vertex_popped.emit(
				hit.popped_vertex, hit.attacker, hit.popped_vertex.global_position)


## [param hit]'s Ice cues ([member HitInstance.ice_cues]), announced on the
## mutation clock before any of its landing's early returns: the carrier is the
## beat's first head, whose own landing (staged, refused, retargeted) says
## nothing about the cues it carries. A freed node is skipped.
static func _announce_ice(hit: HitInstance) -> void:
	for cue: Array in hit.ice_cues:
		var node: SkillNode = cue[0] if is_instance_valid(cue[0]) else null
		if node == null:
			continue
		if int(cue[1]) == HitInstance.ICE_HELD:
			Events.ice_held.emit(node, hit.attacker)
		else:
			Events.ice_shattered.emit(node, int(cue[1]), hit.attacker)


## Decorate-sort-undecorate on `(schedule_index, original_index)`. This is
## also the order the crit stream is consumed in — [method land_one] draws as
## each hit lands — so a replayed seed reproduces the same crits only while
## this order is the one every peer agrees on.
##
## [b]The key is the structural entry index, never seconds[/b] (#543 D2, and
## the one decision on that issue whose violation produces a green suite and a
## desync). Land order is gameplay-observable — node-local armour reads at land
## time, forced-dealloc cascades run synchronously between landings, and
## [CritRoll] draws in exactly this sequence — while seconds became
## tempo-dependent the moment tempo became a per-peer setting. Two peers at
## different [member GameSettings.combat_time_scale] therefore hold different
## floats for the same landing and the SAME [member HitInstance.schedule_index],
## which is the only reason D4's "recompile per peer" is safe.
## [b]Never reintroduce a sort or compare on [member HitInstance.arrival_time].[/b]
##
## [method Array.sort_custom] is not documented stable in Godot 4.x, and
## all three modes still produce genuine ties (a whole magic wave shares one
## beat and therefore one entry; a melee sim substep can land two events at the
## same normalized `t`) — an unstable sort would permute their application
## order nondeterministically. Sorting on the original index as a tiebreak
## makes this a provable no-op for any outcome whose hits all tie, exactly as
## it did when the primary key was a float.
##
## [member SkillNode.stable_id] is NOT the tiebreak here — it's the ranged
## ramp's OWN rank tiebreak (see [method RangedAttackPlan.get_firing_schedule]).
## Applied globally it would reorder magic hits out of wave order.
static func in_arrival_order(hits: Array[HitInstance]) -> Array[HitInstance]:
	var decorated: Array = []
	for i in hits.size():
		decorated.append([hits[i].schedule_index, i, hits[i]])
	decorated.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] < b[0]
		return a[1] < b[1])
	var ordered: Array[HitInstance] = []
	for entry in decorated:
		ordered.append(entry[2])
	return ordered


## One landing entry's released riders — a hit's, on one target; a go-off copy
## carries its head's [member HitInstance.hit_key] yet is its own entry, keyed
## apart by its [member HitInstance.blast_mark] (ADR 0086), while two reaches of
## one go-off on one node share the mark and so the payload. Riders land one by
## one in queue order through their own `land_on` (a row-reading rider reads
## the row its predecessors left); the payload only COLLECTS each landed int.
## [method close] then decides the defender's reaction
## ([method StatusDef._on_payload_taken], asked of the landing host's rows as
## they stood when the payload opened) and applies it — or, rebuilt, applies the
## recorded [member StatusInstance.payload_deltas] and never asks. See
## docs/domain/status-effects.md § Greed.
class _RiderPayload:
	var hit_key: int
	var target: SkillNode
	var mark: BlastMark
	var world: CombatWorld
	## The entry's first rider in queue order: it carries the reaction's deltas.
	var first: StatusInstance
	var replay := false
	## `[NodeStatus, power]` per row on the landing host before the payload.
	var before: Array = []
	var host = null
	## `{StatusDef: int}` — each def's summed landed stacks.
	var landed := {}

	static func open(rider: HitInstance, p_world: CombatWorld) -> _RiderPayload:
		var p := _RiderPayload.new()
		p.hit_key = rider.hit_key
		p.target = rider.target
		p.mark = rider.blast_mark
		p.world = p_world
		p.first = rider as StatusInstance
		if p.first != null:
			p.replay = p.first.power_resolved
			if not p.replay:
				if is_instance_valid(p.target):
					p.host = p.first.landing_host(p_world.combat_for(p.target))
				if p.host != null:
					for row: NodeStatus in p.host.get_statuses():
						p.before.append([row, float(row.power)])
		return p

	func has(hit: HitInstance) -> bool:
		return hit.hit_key == hit_key and hit.target == target and hit.blast_mark == mark

	## The first rider of this entry still in [param held], or -1.
	func index_in(held: Array[HitInstance]) -> int:
		for i in held.size():
			if has(held[i]):
				return i
		return -1

	func collect(hit: HitInstance) -> void:
		var si := hit as StatusInstance
		if si == null or si.gated or not si.power_resolved or si.def == null or si.power <= 0.0:
			return
		landed[si.def] = int(landed.get(si.def, 0)) + int(si.power)
		# A replay's host: the first rider that landed names it (a gated one
		# never decided its host kind).
		if replay and host == null and is_instance_valid(target):
			host = si.landing_host(world.combat_for(target))

	func close() -> void:
		if first == null:
			return
		if not replay:
			first.payload_deltas = []
			if landed.is_empty() or host == null:
				return
			for pair: Array in before:
				var row: NodeStatus = pair[0]
				if row.def == null:
					continue
				for delta: Array in row.def._on_payload_taken(host, pair[1], landed):
					var d: StatusDef = delta[0]
					if d != null and float(delta[1]) != 0.0:
						first.payload_deltas.append([d, float(delta[1]), first.payload_key(d, row)])
		elif host == null and is_instance_valid(target):
			host = first.landing_host(world.combat_for(target))
		first.land_payload_deltas(host)
