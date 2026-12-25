extends GutTest

## ArrowVolleyCoordinator as a PURE OBSERVER (#474/#504).
##
## This file used to pin the coordinator's own reveal schedule: `damage_shown`
## firing per shot at its `arrival_time`. #504 deleted that clock — the world
## now mutates at `arrival_time` in [OutcomeApplier], and every painter reads
## the model, so the coordinator draws arrows and announces nothing. Those
## timing assertions moved to where the timing lives:
## `test_outcome_applier_beat_clock.gd`.
##
## What remains testable here is the observer contract itself: the coordinator
## renders a volley without ever touching the world, and does not return (and
## so get freed by [AttackVFX]) while arrows are still in flight.

## The scene AttackVFX actually instantiates — the only version of this
## coordinator whose exports are the shipped ones.
const _COORD_SCENE := preload("res://ui/vfx/coordinator/arrow_volley_coordinator.tscn")

var _w: TestWorld
var _graph: Graph
var _origin: SkillNode
var _target: SkillNode


func before_each() -> void:
	_w = TestWorld.create(self)
	_graph = _w.graph
	_origin = _w.add_node(&"Origin", Vector2(0, 0))
	_target = _w.add_node(&"Target", Vector2(500, 0))


func _mount_coord() -> ArrowVolleyCoordinator:
	var coord := ArrowVolleyCoordinator.new()
	# Visual timing is irrelevant to the reveal schedule — keep it short so
	# the projectile drain doesn't stretch the test.
	coord.flight_time = 0.02
	# `flight_time` isn't where the real wait was: `_flight_for` reads each
	# shot's actual airtime off its ScheduleEntry (a few ms here), so what
	# dominated was Projectile's post-arrival wait on LightArrow's `finished`
	# signal — LightArrow's own `hold_seconds` (0.35) + `fade_seconds` (0.4),
	# a purely cosmetic dwell nothing here asserts on. `visual_scene = null`
	# skips instantiating a visual at all (Projectile._instantiate_visual's
	# own null guard), which drops `_wait_for_visual_done` to Projectile's
	# `linger_seconds` fallback (0.1) instead — this is the same
	# "swap a lighter double" pattern as the AIController.turn_delay override
	# in 8917a81, expressed through an export already meant for exactly this.
	coord.visual_scene = null
	add_child_autofree(coord)
	return coord


## #543: a hit records its STRUCTURAL key, never seconds. These outcomes are
## hand-built and so carry the default [constant ScheduleEntry.Cadence.LITERAL],
## where the key IS the second — which is exactly what these drain tests want
## and what `arrival_time` used to mean here.
func _hit(structural_key: float, amount: float = 5.0) -> DamageInstance:
	var hit := DamageInstance.new()
	hit.origin = _origin
	hit.target = _target
	hit.amount = amount
	hit.effective_amount = amount
	hit.structural_key = structural_key
	return hit


func test_coordinator_never_mutates_hp() -> void:
	var hp_before := _target.get_current_hp()
	var outcome := AttackOutcome.new()
	outcome.hits.append(_hit(0.02))
	var coord := _mount_coord()
	await coord.play(outcome)
	assert_eq(_target.get_current_hp(), hp_before,
			"the coordinator must not apply the hit's damage itself")


func test_one_projectile_per_shot() -> void:
	var outcome := AttackOutcome.new()
	outcome.hits.append(_hit(0.02))
	outcome.hits.append(_hit(0.04))
	outcome.hits.append(_hit(0.06))
	var coord := _mount_coord()
	coord.play(outcome)
	var projectiles := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(projectiles.size(), 3, "one arrow per scheduled shot")
	await coord.play(outcome)


## A landing whose net `min_damage_taken` went negative is reclassified to
## [constant HitInstance.Kind.HEAL] by [method NodeCombat.take_damage] — the
## intended bunker/Bulwark tanking path, not an underflow. The coordinator
## must still draw its arrow.
func _heal_flipped_hit(structural_key: float) -> DamageInstance:
	var hit := _hit(structural_key)
	hit.kind = HitInstance.Kind.HEAL
	return hit


## Regression: the whole volley flipped to heals and NOTHING was drawn.
## `play()` filtered through `AttackOutcome.damage_hits()`, which keeps only
## `Kind.DAMAGE`, so the array came back empty and it returned before spawning
## a single Projectile — while `_commit` had already deducted the AP. Owner
## call 2026-09-04: "render. every. arrow. damage? render. 0? render. heal?
## render." See docs/domain/attack-timeline.md.
func test_heal_flipped_volley_still_draws_every_arrow() -> void:
	var outcome := AttackOutcome.new()
	outcome.hits.append(_heal_flipped_hit(0.02))
	outcome.hits.append(_heal_flipped_hit(0.04))
	var coord := _mount_coord()
	coord.play(outcome)
	var projectiles := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(projectiles.size(), 2,
			"a volley that mitigated below zero still fires every arrow")
	await coord.play(outcome)


## The mixed case, which is what a crit inside a heal-flipped volley produces:
## one arrow cleared the armour, the rest flipped. Every one of them draws —
## the surviving damage hit must not be the only thing the player sees leave
## the bow.
func test_mixed_damage_and_heal_volley_draws_both() -> void:
	var outcome := AttackOutcome.new()
	outcome.hits.append(_heal_flipped_hit(0.02))
	outcome.hits.append(_hit(0.04))
	var coord := _mount_coord()
	coord.play(outcome)
	var projectiles := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(projectiles.size(), 2, "one arrow per landing, whatever it did")
	await coord.play(outcome)


## A genuine [HealInstance] (not a flipped DamageInstance) is what
## [method AttackRecord.rebuild] constructs for a recorded `Kind.HEAL` — and
## the record round trip is on the SINGLE-PLAYER path too
## (`battle_system.gd`'s `_replay_launch`). So the coordinator must survive a
## hit that is not a DamageInstance at all: it used to type its loop variable
## `DamageInstance`, which would fail the cast at runtime while `mise run
## check` stayed green.
func test_rebuilt_heal_instance_does_not_break_the_loop() -> void:
	var heal := HealInstance.new()
	heal.origin = _origin
	heal.target = _target
	heal.amount = 5.0
	heal.effective_amount = 5.0
	heal.structural_key = 0.02
	var outcome := AttackOutcome.new()
	outcome.hits.append(heal)
	var coord := _mount_coord()
	coord.play(outcome)
	var projectiles := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(projectiles.size(), 1, "a HealInstance landing still draws an arrow")
	await coord.play(outcome)


func test_play_does_not_return_before_arrows_drain() -> void:
	# AttackVFX frees the coordinator the instant play() resolves, so an early
	# return would cut the volley off mid-flight. The drain is a teardown
	# guard, NOT a gameplay gate: BattleSystem starts play() un-awaited and the
	# mutation loop never waits on it (see BeatClock).
	var outcome := AttackOutcome.new()
	outcome.hits.append(_hit(0.03))
	var coord := _mount_coord()
	await coord.play(outcome)
	var still_flying := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(still_flying.size(), 0, "play() only resolved once every arrow was done")


## docs/domain/attack-timeline.md flags `_flight_for` as the drift class
## #479/#481 cost five rounds of latches, and #504 RAISES the stakes: the
## arrow's flight is the only thing keeping the visual in step with a mutation
## that happens at the schedule's `arrive_at`. Miss, and the arrow lands out of
## sync with its own damage number — visibly.
##
## [b]#543 removed the drift class rather than re-testing it.[/b] The old
## version subtracted a `shot_flight_time` export from `arrival_time` to
## recover a launch delay, and a mistuned export desynced every arrow. The
## compiler now assigns BOTH ends of the window, so the identity below is
## structural, not arithmetic — there is no second number left to keep equal.
##
## [b]This instantiates the SCENE, not `ArrowVolleyCoordinator.new()`.[/b] The
## exports are what drift, and exports are serialized per-scene: the old
## version of this test built the coordinator in code, read the code default
## for `flight_time` (0.45) instead of the scene's authored 2.0, and so
## certified a floor of 0.18s while the game ran one of 0.8s — green here
## while every shipped arrow landed 0.45s after its own damage. A test that
## constructs its subject cannot see a mistuned `.tscn`.
func test_every_arrow_touches_down_exactly_when_its_damage_lands() -> void:
	var coord := _COORD_SCENE.instantiate() as ArrowVolleyCoordinator
	add_child_autofree(coord)
	assert_null(coord.tempo,
			"the scene must not override the shared default tempo")

	# A real RAMP outcome: nearest leaf (key 0.0) and furthest (key 1.0).
	var outcome := AttackOutcome.new()
	outcome.cadence = ScheduleEntry.Cadence.RAMP
	outcome.hits.append(_hit(0.0))
	outcome.hits.append(_hit(1.0))
	var schedule := OutcomeSchedule.compile(outcome, null, 1.0)
	var tempo := PresentationTempo.shared_default()

	for entry in schedule.entries:
		assert_almost_eq(coord._flight_for(entry), tempo.volley_flight_time, 0.0001,
				"arrow airtime must equal the authored flight time at key %.2f"
						% entry.structural_key)
		assert_almost_eq(entry.launch_at + coord._flight_for(entry),
				entry.arrive_at, 0.0001,
				"the arrow must touch down exactly when its damage lands")


## #950: every arrow used to land dead-centre on the target — visually a
## single THWACK painted N times. Landing points now spread across the
## target's disc, seeded from `outcome.resolve_seed` + hit index so a mirror
## replaying the same `AttackRecord` draws the identical picture (never the
## gameplay RNG, per `docs/domain/multiplayer-sync-model.md`). The offset is
## presentation only — flight target moves, the hit/damage/land beat do not.
func _collect_target_offsets(coord: ArrowVolleyCoordinator) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	for c in coord.get_children():
		if c is Projectile:
			offsets.append(c._target_pos - _target.global_position)
	return offsets


func test_landing_offsets_are_deterministic_across_replays() -> void:
	var outcome := AttackOutcome.new()
	outcome.resolve_seed = 42
	outcome.hits.append(_hit(0.02))
	outcome.hits.append(_hit(0.04))

	var coord_a := _mount_coord()
	coord_a.play(outcome)
	var offsets_a := _collect_target_offsets(coord_a)
	await coord_a.play(outcome)

	var coord_b := _mount_coord()
	coord_b.play(outcome)
	var offsets_b := _collect_target_offsets(coord_b)
	await coord_b.play(outcome)

	assert_eq(offsets_a.size(), 2, "one offset per hit")
	assert_eq(offsets_b.size(), 2, "one offset per hit")
	for i in offsets_a.size():
		assert_almost_eq(offsets_a[i].x, offsets_b[i].x, 0.0001,
				"same outcome replayed must land the same arrow %d at the same spot" % i)
		assert_almost_eq(offsets_a[i].y, offsets_b[i].y, 0.0001,
				"same outcome replayed must land the same arrow %d at the same spot" % i)


func test_landing_offsets_differ_by_hit_index() -> void:
	var outcome := AttackOutcome.new()
	outcome.resolve_seed = 7
	outcome.hits.append(_hit(0.02))
	outcome.hits.append(_hit(0.04))

	var coord := _mount_coord()
	coord.play(outcome)
	var offsets := _collect_target_offsets(coord)
	await coord.play(outcome)

	assert_eq(offsets.size(), 2)
	assert_true(offsets[0].distance_to(offsets[1]) > 0.01,
			"two different hit indices in the same outcome must draw different offsets")


func test_landing_offsets_stay_within_the_target_disc() -> void:
	var outcome := AttackOutcome.new()
	outcome.resolve_seed = 99
	for i in 20:
		outcome.hits.append(_hit(0.01 * float(i)))

	var coord := _mount_coord()
	coord.play(outcome)
	var offsets := _collect_target_offsets(coord)
	await coord.play(outcome)

	var r_max: float = 0.9 * _target.radius
	assert_eq(offsets.size(), 20)
	for offset in offsets:
		assert_true(offset.length() <= r_max + 0.01,
				"landing offset %s exceeds 0.9 * radius (%.2f)" % [offset, r_max])


## #495: a typed arrow's status rides as a second hit for the SAME landing,
## sharing the arrow's origin and target. It is not an arrow — one projectile
## per arrow, skipped by CLASS (a status never was an arrow), never by `kind`
## (a heal-flipped arrow still is one; see the two tests above).
func test_a_typed_arrows_status_hit_draws_no_second_arrow() -> void:
	var coord := _mount_coord()
	var outcome := AttackOutcome.new()
	var arrow := _hit(0.02)
	var status := StatusInstance.new()
	status.origin = _origin
	status.target = _target
	status.structural_key = 0.02
	status.paired = arrow
	outcome.hits.append(arrow)
	outcome.hits.append(status)
	coord.play(outcome)
	var projectiles := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(projectiles.size(), 1, "one arrow, one projectile — the status half is not a second arrow")
	await coord.play(outcome)


## A go-off's copies ([member HitInstance.is_copy]) are the blast's landings,
## drawn by [BlastVFX]'s ring — never arrows from the bow to each neighbour.
func test_a_blasts_copies_draw_no_arrows() -> void:
	var coord := _mount_coord()
	var outcome := AttackOutcome.new()
	outcome.hits.append(_hit(0.02))
	var mark := BlastMark.new()
	mark.centre = _target
	for at: Vector2 in [Vector2(560, 0), Vector2(500, 60)]:
		var copy := _hit(0.02)
		copy.target = _w.add_node(StringName("N%d" % int(at.y)), at)
		copy.blast_mark = mark
		copy.is_copy = true
		outcome.hits.append(copy)
	coord.play(outcome)
	var projectiles := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(projectiles.size(), 1, "the arrow flies; its blast's copies are the ring's, not arrows")
	await coord.play(outcome)



## A break's extra landing is on the arrow's own target, from its leaf, with no
## mark and, under a bare arrow, no key: the wind-up parks and the release looses
## the fired arrow only.
func test_a_breaks_extra_landings_draw_no_arrows() -> void:
	var coord := _mount_coord()
	var outcome := AttackOutcome.new()
	outcome.hits.append(_hit(0.02))
	for n in 2:
		var extra := _hit(0.02)
		extra.is_copy = true
		outcome.hits.append(extra)
	coord.outcome = outcome
	assert_eq(coord._shots(null).size(), 1, "one arrow is parked")
	coord.play(outcome)
	var projectiles := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(projectiles.size(), 1, "one arrow flies; the break's extra landings are none")
	await coord.play(outcome)


## A status rider lands BEFORE its arrow (ADR 0067): the arrow's riders are
## the key-sharing hits on either side, and a status rider has none of its own.
func test_an_arrows_riders_include_the_status_riders_placed_before_it() -> void:
	var key := 9001
	var arrow := _hit(0.02)
	arrow.hit_key = key
	var splashed := StatusInstance.new()
	splashed.origin = _origin
	splashed.target = autofree(SkillNode.new())
	splashed.hit_key = key
	splashed.paired = arrow
	var own := StatusInstance.new()
	own.origin = _origin
	own.target = _target
	own.hit_key = key
	own.paired = arrow
	var hits: Array[HitInstance] = [splashed, own, arrow]
	assert_eq(ArrowVolleyCoordinator.riders_of(hits, 2, false), [splashed, own] as Array[HitInstance],
			"both leading status riders, in list order")
	assert_eq(ArrowVolleyCoordinator.riders_of(hits, 2, true), [own] as Array[HitInstance],
			"only the leading rider on the arrow's own target")
	assert_true(ArrowVolleyCoordinator.riders_of(hits, 0, false).is_empty(), "a status rides; it is never ridden")
	assert_true(ArrowVolleyCoordinator.riders_of(hits, 1, false).is_empty(), "a status rides; it is never ridden")

# -- the wind-up (#1042, acceptance 2) ----------------------------------------


var _leaf_b: SkillNode


## The shipped scene, so `%FocusMarker` exists; visual timing shortened like
## [method _mount_coord].
func _mount_scene_coord() -> ArrowVolleyCoordinator:
	var coord: ArrowVolleyCoordinator = _COORD_SCENE.instantiate()
	coord.flight_time = 0.02
	coord.visual_scene = null
	# The compiled schedule rides this tempo; the shared default would fly the
	# RAMP volley on its slow cadence and nothing here asserts on that.
	coord.tempo = _windup_tempo()
	add_child_autofree(coord)
	return coord


func _windup_tempo() -> PresentationTempo:
	var tempo := PresentationTempo.new()
	tempo.volley_draw_time = 0.5
	tempo.volley_place_stagger = 0.0
	tempo.volley_stagger_span = 0.03
	tempo.volley_flight_time = 0.02
	return tempo


## Three arrows from two leaves, RAMP cadence; the middle one from a second
## leaf so the inner-disk assert is per leaf, not "near the origin".
func _volley_outcome() -> AttackOutcome:
	_leaf_b = _w.add_node(&"LeafB", Vector2(0, 300))
	var outcome := AttackOutcome.new()
	outcome.cadence = ScheduleEntry.Cadence.RAMP
	for i in 3:
		var hit := _hit(float(i) * 0.5, 4.0)
		if i == 1:
			hit.origin = _leaf_b
		outcome.hits.append(hit)
	return outcome


func _projectiles(coord: Node) -> Array[Projectile]:
	var out: Array[Projectile] = []
	for child in coord.get_children():
		if child is Projectile:
			out.append(child)
	return out


func test_windup_parks_every_arrow_inside_its_leaf_and_play_launches_those_instances() -> void:
	var coord := _mount_scene_coord()
	var outcome := _volley_outcome()
	coord.outcome = outcome
	var placed: Array = []
	var released: Array = []
	var on_placed := func(i: int, n: int) -> void: placed.append([i, n])
	var on_released := func(i: int, n: int) -> void: released.append([i, n])
	Events.volley_arrow_placed.connect(on_placed)
	Events.volley_arrow_released.connect(on_released)

	var staged := coord.begin_windup(RangedAttackPlan.new(), _windup_tempo())
	assert_almost_eq(staged, 0.5, 0.0001, "the wind-up is the draw time")
	var parked := _projectiles(coord)
	assert_eq(parked.size(), 3, "one parked projectile per arrow hit")
	for proj in parked:
		assert_false(proj.is_in_flight(), "parked, not launched")
	for i in parked.size():
		var leaf: SkillNode = outcome.hits[i].origin
		assert_lte(parked[i].global_position.distance_to(leaf.global_position), leaf.radius,
				"arrow %d sits inside its leaf's disc" % i)
	assert_null(coord.focus_marker(),
			"nothing moves during the draw, so nothing is handed over to follow (#1048)")
	var marker := coord.get_node(^"%FocusMarker") as Node2D
	assert_almost_eq(marker.global_position, Vector2(0, 150), Vector2(0.01, 0.01),
			"during the wind-up the marker is the firing-NODES centroid (two leaves, not three arrows)")
	await wait_frames(3)
	assert_eq(placed, [[0, 3], [1, 3], [2, 3]], "placed once per arrow, in placement order")

	var ids: Array[int] = []
	for proj in parked:
		ids.append(proj.get_instance_id())
	var landings: Array = []
	var released_at_landing: Array[int] = []
	coord.wave_landing.connect(func(points: PackedVector2Array) -> void:
		landings.append(points)
		released_at_landing.append(released.size()))
	var markers: Array = []
	coord.focus_marker_changed.connect(func(m: Node2D) -> void: markers.append(m))
	coord.play(outcome)
	var launched := _projectiles(coord)
	assert_eq(launched.size(), 3, "play spawns nothing new")
	for i in launched.size():
		assert_eq(launched[i].get_instance_id(), ids[i], "…it launches the parked instance")
	assert_eq(markers, [marker], "the first release hands the swarm marker over — the follow opens here")
	assert_eq(coord.focus_marker(), marker, "…and the contract answers it from now on")
	assert_eq(landings.size(), 0, "wave_landing waits for the LAST launch, not play() entry")
	await wait_until(func() -> bool: return landings.size() > 0, 1.0)
	assert_eq(landings.size(), 1, "wave_landing fires once")
	assert_eq(released_at_landing, [3], "…on the beat the last arrow leaves the string")
	assert_eq(markers.size(), 2, "the marker changes once more at that beat")
	if markers.size() == 2:
		assert_eq(markers[1], _target, "…onto the target node")
	assert_eq(landings[0].size(), 3, "…with every arrow's landing point")
	for p in landings[0]:
		assert_lte(p.distance_to(_target.global_position), _target.radius, "…on the target's disc")
	await wait_until(func() -> bool: return _projectiles(coord).is_empty(), 3.0)
	assert_eq(released, [[0, 3], [1, 3], [2, 3]], "released once per arrow, in launch_at order")
	Events.volley_arrow_placed.disconnect(on_placed)
	Events.volley_arrow_released.disconnect(on_released)


func test_a_zero_draw_time_stages_nothing_and_play_spawns_as_today() -> void:
	var coord := _mount_scene_coord()
	var outcome := _volley_outcome()
	coord.outcome = outcome
	var tempo := _windup_tempo()
	tempo.volley_draw_time = 0.0
	assert_eq(coord.begin_windup(RangedAttackPlan.new(), tempo), 0.0)
	assert_eq(_projectiles(coord).size(), 0, "the escape hatch parks nothing")
	var landings: Array = []
	coord.wave_landing.connect(func(points: PackedVector2Array) -> void: landings.append(points))
	coord.play(outcome)
	assert_eq(_projectiles(coord).size(), 3, "play spawns and launches as before")
	await wait_until(func() -> bool: return _projectiles(coord).is_empty(), 3.0)
	assert_eq(landings.size(), 1, "the landing beat still fires once without a wind-up")


func test_focus_weight_is_the_arrows_summed_amount() -> void:
	var coord := _mount_scene_coord()
	var outcome := _volley_outcome()
	coord.outcome = outcome
	coord.begin_windup(RangedAttackPlan.new(), _windup_tempo())
	coord.play(outcome)
	for proj in _projectiles(coord):
		assert_almost_eq(proj.focus_weight, 4.0, 0.0001, "Σ|amount| of the arrow's hits")
	await wait_until(func() -> bool: return _projectiles(coord).is_empty(), 3.0)


## #753 — the arrival beat is read off the landed [HitInstance], and the
## visual owns what each beat looks like. A spy visual records which duck
## hooks the coordinator dispatched; it implements both, so "not called"
## means the coordinator chose not to, never that the hook was missing.
class _BeatSpy extends Node2D:
	var calls: Array = []
	func _on_dud() -> void:
		calls.append(&"dud")
	func _on_absorbed(gained: bool) -> void:
		calls.append([&"absorbed", gained])


func _arrive(kind: HitInstance.Kind, effective: float, gated: bool) -> Array:
	var coord := _mount_coord()
	var proj: Projectile = autofree(Projectile.new())
	var spy := _BeatSpy.new()
	proj.add_child(spy)
	var hit := _hit(0.0)
	hit.kind = kind
	hit.effective_amount = effective
	hit.gated = gated
	coord._on_arrow_arrived(proj, [hit] as Array[HitInstance], 0)
	return spy.calls


func test_a_heal_landing_plays_the_gained_absorb_beat() -> void:
	assert_eq(_arrive(HitInstance.Kind.HEAL, -2.0, false), [[&"absorbed", true]],
			"a shot that healed the defender reads as a gain for it")


func test_a_zero_landing_plays_the_neutral_absorb_beat() -> void:
	assert_eq(_arrive(HitInstance.Kind.DAMAGE, 0.0, false), [[&"absorbed", false]],
			"a shot the armour fully held reads as a neutral glint, not a gain")


func test_a_gated_landing_plays_only_the_dud_beat() -> void:
	assert_eq(_arrive(HitInstance.Kind.DAMAGE, 0.0, true), [&"dud"],
			"the gate outranks a coincident zero — a vetoed shot never reached mitigation")


func test_a_live_damage_landing_plays_no_extra_beat() -> void:
	assert_eq(_arrive(HitInstance.Kind.DAMAGE, 5.0, false), [],
			"a live hit keeps the plain stick-and-fade")


## A part that records the impacts its arrow plays.
class _ImpactPart extends ArrowPart:
	var impacts := 0
	func arrive(_ctx: ArrowImpactContext) -> void:
		impacts += 1


## Land a [param id] arrow in its own look for [param effective] damage:
## `[reads as held, impacts played]`.
func _land_look(id: StringName, effective: float) -> Array:
	var coord := _mount_coord()
	var proj: Projectile = autofree(Projectile.new())
	var visual := ArrowVolleyCoordinator._ROSTER.by_id(id).visual_scene.instantiate() as StatusArrow
	var part := _ImpactPart.new()
	visual.add_child(part)
	proj.add_child(visual)
	add_child(proj)
	visual.status_tint = Color.RED
	var hit := _hit(0.0, effective)
	hit.ammo_type_id = id
	coord._on_arrow_arrived(proj, [hit] as Array[HitInstance], 0)
	return [visual._absorbed, part.impacts]


## Scout and blindness deal no damage by type: a zero landing is their whole
## landing, no verdict of the armour's.
func test_an_arrow_that_carries_no_damage_plays_its_impact_and_never_reads_as_held() -> void:
	for id: StringName in [&"scout", &"blindness"]:
		assert_eq(_land_look(id, 0.0), [false, 1], "%s: not held, and its impact plays" % id)


func test_a_damage_arrow_stopped_by_armour_still_reads_as_held() -> void:
	assert_eq(_land_look(&"poison", 0.0), [true, 0], "stopped at zero: held, no impact")
	assert_eq(_land_look(&"poison", 2.0), [false, 1], "through: its impact plays")


# -- the stacks' look ---------------------------------------------------------


const _BASE_LOOK := "res://ui/vfx/projectile/visual/light_arrow.tscn"


## A plan whose firing schedule is one base arrow and one poison arrow.
class _ScheduledPlan extends RangedAttackPlan:
	var shots: Array[FiringShot] = []
	func get_firing_schedule() -> Array[FiringShot]:
		return shots


func _look_coord() -> ArrowVolleyCoordinator:
	var coord: ArrowVolleyCoordinator = _COORD_SCENE.instantiate()
	coord.tempo = _windup_tempo()
	add_child_autofree(coord)
	return coord


## A base arrow, then a poison arrow.
func _mixed_outcome() -> AttackOutcome:
	var outcome := AttackOutcome.new()
	outcome.cadence = ScheduleEntry.Cadence.RAMP
	for id: StringName in [AmmoTypeRoster.BASE_ID, &"poison"]:
		var hit := _hit(float(outcome.hits.size()) * 0.5)
		hit.ammo_type_id = id
		outcome.hits.append(hit)
	return outcome


func _poison() -> AmmoType:
	return ArrowVolleyCoordinator._ROSTER.by_id(&"poison")


## The parts of [param visual] that speak for the volley's element.
func _element_parts(visual: Node) -> Array[ArrowPart]:
	var out: Array[ArrowPart] = []
	for child in visual.get_children():
		if child is ArrowPart and (child as ArrowPart).element_part:
			out.append(child)
	return out


func _part_count(visual: Node) -> int:
	return visual.get_children().filter(func(c: Node) -> bool: return c is ArrowPart).size()


## The base arrow, with no look of its own, flies [param element]'s look in its
## stack's tint; the poison arrow keeps its own look and tint and gains exactly
## one part, the element's, in the stack's tint.
func _assert_flies_under(coord: ArrowVolleyCoordinator, element: Element, label: String) -> void:
	var drawn := _projectiles(coord)
	assert_eq(drawn.size(), 2, "%s: both arrows drawn" % label)
	assert_not_null(element.arrow_look, "%s: the element has a look" % label)
	assert_not_null(element.arrow_part, "%s: the element has a part" % label)
	if drawn.size() != 2 or element.arrow_look == null:
		return
	var base := drawn[0].get_child(0)
	assert_eq(base.scene_file_path, element.arrow_look.resource_path, "%s: the base arrow's look" % label)
	assert_eq(base.get(&"status_tint"), element.terrain.tint, "%s: the base arrow's tint" % label)
	assert_eq(base.get(&"element_tint"), element.terrain.tint, "%s: the base arrow's element tint" % label)
	assert_eq(_element_parts(base).size(), 1, "%s: the full look holds the part once" % label)
	var typed := drawn[1].get_child(0)
	assert_eq(typed.scene_file_path, _poison().visual_scene.resource_path, "%s: the poison arrow's own look" % label)
	assert_eq(typed.get(&"status_tint"), _poison().first_status_def().tint, "%s: the poison arrow's own tint" % label)
	var own: Node = autofree(_poison().visual_scene.instantiate())
	assert_eq(_part_count(typed), _part_count(own) + 1, "%s: one part more than its own look" % label)
	var overlay := _element_parts(typed)
	assert_eq(overlay.size(), 1, "%s: one element part" % label)
	if overlay.size() != 1 or element.arrow_part == null:
		return
	assert_eq(overlay[0].scene_file_path, element.arrow_part.resource_path, "%s: it is the element's" % label)
	assert_true(overlay[0].visible, "%s: it shows" % label)
	var emitter := overlay[0] as ArrowShedEmitter
	assert_eq(emitter.particles().modulate, ArrowPart.lit(element.terrain.tint, emitter.tier),
			"%s: painted in the stack's tint" % label)


## The base arrow flies the default and the poison arrow its own look.
func _assert_flies_by_type(coord: ArrowVolleyCoordinator, label: String) -> void:
	var drawn := _projectiles(coord)
	assert_eq(drawn.size(), 2, "%s: both arrows drawn" % label)
	if drawn.size() != 2:
		return
	assert_eq(drawn[0].get_child(0).scene_file_path, _BASE_LOOK, "%s: the base arrow's look" % label)
	var typed := drawn[1].get_child(0)
	assert_eq(typed.scene_file_path, _poison().visual_scene.resource_path, "%s: the poison arrow's look" % label)
	assert_eq(typed.get(&"status_tint"), _poison().first_status_def().tint, "%s: the poison arrow's tint" % label)
	for arrow in drawn:
		assert_eq(_element_parts(arrow.get_child(0)).size(), 0, "%s: no element part" % label)


func test_under_stacks_an_arrow_with_its_own_look_keeps_it_and_gains_the_elements_part() -> void:
	for element in ElementRoster.shared().elements:
		var plan := RangedAttackPlan.new()
		assert_true(plan.set_stacks(element.id(), 1), "fixture: %s stacks set" % element.id())
		var coord := _look_coord()
		coord.outcome = _mixed_outcome()
		coord.begin_windup(plan, _windup_tempo())
		_assert_flies_under(coord, element, "%s, from the outcome" % element.id())


func test_the_firing_schedule_flies_the_same_looks() -> void:
	for element in ElementRoster.shared().elements:
		var plan := _ScheduledPlan.new()
		for type: AmmoType in [null, _poison()]:
			var shot := RangedAttackPlan.FiringShot.new(_origin, _target)
			shot.ammo_type = type
			plan.shots.append(shot)
		plan.set_stacks(element.id(), 1)
		var coord := _look_coord()
		coord.begin_windup(plan, _windup_tempo())
		_assert_flies_under(coord, element, "%s, from the schedule" % element.id())


## A zero draw parks nothing, so [method ArrowVolleyCoordinator.play] spawns
## the arrows itself, with no plan in hand.
func test_a_zero_draw_volley_flies_the_same_looks() -> void:
	var element := ElementRoster.shared().by_id(&"fire")
	var plan := RangedAttackPlan.new()
	plan.set_stacks(&"fire", 1)
	var tempo := _windup_tempo()
	tempo.volley_draw_time = 0.0
	var coord := _look_coord()
	var outcome := _mixed_outcome()
	coord.outcome = outcome
	coord.begin_windup(plan, tempo)
	coord.play(outcome)
	_assert_flies_under(coord, element, "zero draw")


func test_a_parked_arrow_launched_by_play_holds_one_element_part() -> void:
	var element := ElementRoster.shared().by_id(&"fire")
	var plan := RangedAttackPlan.new()
	plan.set_stacks(&"fire", 1)
	var coord := _look_coord()
	var outcome := _mixed_outcome()
	coord.outcome = outcome
	coord.begin_windup(plan, _windup_tempo())
	var parked := _projectiles(coord)
	coord.play(outcome)
	assert_eq(_projectiles(coord), parked, "fixture: play launches the parked arrows")
	_assert_flies_under(coord, element, "parked, then launched")


## The emission of the element part on the poison arrow of a volley loaded with
## [param points] of [param element]; [param parked] false draws without a wind-up.
func _overlay_ratio(element: Element, points: int, parked: bool) -> float:
	var plan := RangedAttackPlan.new()
	assert_true(plan.set_stacks(element.id(), points), "fixture: %d %s points set" % [points, element.id()])
	var tempo := _windup_tempo()
	if not parked:
		tempo.volley_draw_time = 0.0
	var coord := _look_coord()
	var outcome := _mixed_outcome()
	coord.outcome = outcome
	coord.begin_windup(plan, tempo)
	if not parked:
		coord.play(outcome)
	var overlay := _element_parts(_projectiles(coord)[1].get_child(0))
	return (overlay[0] as ArrowShedEmitter).particles().amount_ratio if overlay.size() == 1 else -1.0


func test_the_element_part_grows_with_the_load_until_it_is_full() -> void:
	for element in ElementRoster.shared().elements:
		for parked: bool in [true, false]:
			var label := "%s, %s" % [element.id(), "parked" if parked else "no draw"]
			var one := _overlay_ratio(element, 1, parked)
			var ten := _overlay_ratio(element, 10, parked)
			assert_gt(ten, one, "%s: ten points shed more than one" % label)
			assert_eq(_overlay_ratio(element, 30, parked), ten, "%s: thirty draw as ten" % label)


func test_no_stacks_fly_the_types_looks() -> void:
	var coord := _look_coord()
	coord.outcome = _mixed_outcome()
	coord.begin_windup(RangedAttackPlan.new(), _windup_tempo())
	_assert_flies_by_type(coord, "no stacks")
