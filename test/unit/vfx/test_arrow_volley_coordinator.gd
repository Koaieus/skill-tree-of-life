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


## A go-off's copies (each carrying its [BlastMark]) are the blast's landings,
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
		outcome.hits.append(copy)
	coord.play(outcome)
	var projectiles := coord.get_children().filter(func(c): return c is Projectile)
	assert_eq(projectiles.size(), 1, "the arrow flies; its blast's copies are the ring's, not arrows")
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


# -- the stacks' look ---------------------------------------------------------


const _BASE_LOOK := "res://ui/vfx/projectile/visual/light_arrow.tscn"


## A plan whose firing schedule is one base arrow and one poison arrow.
class _ScheduledPlan extends RangedAttackPlan:
	var shots: Array[FiringShot] = []
	func get_firing_schedule() -> Array[FiringShot]:
		return shots


class _ScoutShotPlan extends RangedAttackPlan:
	func is_scout_shot() -> bool:
		return true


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


## Every arrow drawn by [param coord] flies [param element]'s look in its
## stack's tint: a transparent tint would hide every part of the look.
func _assert_flies_in(coord: ArrowVolleyCoordinator, element: Element, label: String) -> void:
	var drawn := _projectiles(coord)
	assert_eq(drawn.size(), 2, "%s: both arrows drawn" % label)
	assert_not_null(element.arrow_look, "%s: the element has a look" % label)
	if element.arrow_look == null:
		return
	for i in drawn.size():
		var visual := drawn[i].get_child(0)
		assert_eq(visual.scene_file_path, element.arrow_look.resource_path, "%s: arrow %d's look" % [label, i])
		assert_eq(visual.get(&"status_tint"), element.terrain.tint, "%s: arrow %d's tint" % [label, i])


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


func test_a_volley_with_stacks_flies_every_arrow_in_the_elements_look() -> void:
	for element in ElementRoster.shared().elements:
		var plan := RangedAttackPlan.new()
		assert_true(plan.set_stacks(element.id(), 1), "fixture: %s stacks set" % element.id())
		var coord := _look_coord()
		coord.outcome = _mixed_outcome()
		coord.begin_windup(plan, _windup_tempo())
		_assert_flies_in(coord, element, "%s, from the outcome" % element.id())


func test_the_firing_schedule_flies_the_elements_look_too() -> void:
	for element in ElementRoster.shared().elements:
		var plan := _ScheduledPlan.new()
		for type: AmmoType in [null, _poison()]:
			var shot := RangedAttackPlan.FiringShot.new(_origin, _target)
			shot.ammo_type = type
			plan.shots.append(shot)
		plan.set_stacks(element.id(), 1)
		var coord := _look_coord()
		coord.begin_windup(plan, _windup_tempo())
		_assert_flies_in(coord, element, "%s, from the schedule" % element.id())


## A zero draw parks nothing, so [method ArrowVolleyCoordinator.play] spawns
## the arrows itself, with no plan in hand.
func test_a_zero_draw_volley_flies_the_elements_look() -> void:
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
	_assert_flies_in(coord, element, "zero draw")


func test_no_stacks_a_reach_alone_and_a_scout_shot_fly_the_types_looks() -> void:
	var bare := RangedAttackPlan.new()
	var reach := RangedAttackPlan.new()
	assert_true(reach.set_reach(&"fire", 1), "fixture: a reach set")
	var scout := _ScoutShotPlan.new()
	assert_true(scout.set_stacks(&"fire", 1), "fixture: a scout shot holds stacks")
	var plans: Dictionary[String, RangedAttackPlan] = {
		"no stacks": bare, "a reach alone": reach, "a scout shot": scout}
	for label in plans:
		var coord := _look_coord()
		coord.outcome = _mixed_outcome()
		coord.begin_windup(plans[label], _windup_tempo())
		_assert_flies_by_type(coord, label)


# -- the reach's mark ---------------------------------------------------------


func _marks(coord: Node) -> Array[ReachMark]:
	var out: Array[ReachMark] = []
	for child in coord.get_children():
		if child is ReachMark and not child.is_queued_for_deletion():
			out.append(child)
	return out


func _reach_plan(id: StringName, points: int, target: SkillNode = _target) -> RangedAttackPlan:
	var plan := RangedAttackPlan.new()
	plan.target = target
	assert_true(plan.set_reach(id, points), "fixture: a %s reach set" % id)
	return plan


## The one mark [param coord] holds, or null (failing) when it holds another number.
func _only_mark(coord: Node, label: String) -> ReachMark:
	var marks := _marks(coord)
	assert_eq(marks.size(), 1, "%s: one mark" % label)
	return marks[0] if marks.size() == 1 else null


func test_a_fire_reach_is_marked_by_its_ring_on_the_target() -> void:
	var fire := ElementRoster.shared().by_id(&"fire")
	for points: int in [1, 4]:
		var coord := _mount_scene_coord()
		coord.outcome = _volley_outcome()
		coord.begin_windup(_reach_plan(&"fire", points), _windup_tempo())
		var mark := _only_mark(coord, "%d points" % points)
		if mark == null:
			continue
		assert_not_null(mark.ring, "%d points: a ring" % points)
		if mark.ring == null:
			continue
		assert_eq(mark.ring.position, _target.global_position, "%d points: on the target" % points)
		assert_almost_eq(mark.ring.radius, ShapeReach.of(fire, points, _target).ring.radius, 0.001,
				"%d points: the reach's own radius" % points)
		assert_eq(mark.marked_nodes.size(), 0, "%d points: a ring marks no node" % points)


func test_a_lightning_reach_marks_the_hostile_nodes_of_its_hop_ball() -> void:
	var f: VolleyBoardFixture = await VolleyBoardFixture.build(self, true)
	f.add_node(&"mine", Vector2(300, 3000), f.attacker, [f.hub, f.leaves[0], f.target])
	f.add_node(&"neutral", Vector2(0, 3000), null, [f.target])
	var ball := ShapeReach.of(ElementRoster.shared().by_id(&"lightning"), 3, f.target).nodes
	var hostile: Array[SkillNode] = []
	for n in ball:
		if n.ownership_bit(f.attacker) == SkillNode.Ownership.HOSTILE:
			hostile.append(n)
	assert_gt(hostile.size(), 0, "fixture: the ball holds a hostile node")
	assert_gt(ball.size(), hostile.size(), "fixture: …and one that is not")
	var plan := _reach_plan(&"lightning", 3, f.target)
	plan.attacker = f.attacker
	var coord := _mount_scene_coord()
	coord.begin_windup(plan, _windup_tempo())
	var mark := _only_mark(coord, "lightning")
	if mark == null:
		return
	assert_null(mark.ring, "no ring of its own")
	assert_eq(mark.marked_nodes.size(), hostile.size(), "every hostile node once, no other")
	for n in hostile:
		assert_has(mark.marked_nodes, n, "%s is marked" % f.nodes.find_key(n))


func test_no_reach_stacks_alone_and_a_scout_shot_have_no_mark() -> void:
	var bare := RangedAttackPlan.new()
	bare.target = _target
	var stacks := RangedAttackPlan.new()
	stacks.target = _target
	assert_true(stacks.set_stacks(&"fire", 1), "fixture: stacks set")
	var scout := _ScoutShotPlan.new()
	scout.target = _target
	assert_true(scout.set_reach(&"fire", 1), "fixture: a scout shot holds a reach")
	var plans: Dictionary[String, RangedAttackPlan] = {
		"no reach": bare, "stacks alone": stacks, "a scout shot": scout}
	for label in plans:
		var coord := _mount_scene_coord()
		coord.outcome = _volley_outcome()
		coord.begin_windup(plans[label], _windup_tempo())
		assert_eq(_marks(coord).size(), 0, "%s: no mark" % label)


func test_a_zero_draw_volley_is_marked_too() -> void:
	var tempo := _windup_tempo()
	tempo.volley_draw_time = 0.0
	var coord := _mount_scene_coord()
	coord.outcome = _volley_outcome()
	coord.begin_windup(_reach_plan(&"fire", 2), tempo)
	_only_mark(coord, "zero draw")


## Gone on the last touch-down, not when the last stuck arrow has faded.
func test_the_mark_stands_until_the_last_arrow_arrives() -> void:
	var coord := _mount_scene_coord()
	var outcome := _volley_outcome()
	coord.outcome = outcome
	coord.begin_windup(_reach_plan(&"fire", 2), _windup_tempo())
	var mark := _only_mark(coord, "wind-up")
	if mark == null:
		return
	var arrived: Array[bool] = []
	for proj in _projectiles(coord):
		proj.arrived.connect(func() -> void: arrived.append(true))
	var at_exit: Array[int] = []
	mark.tree_exited.connect(func() -> void:
		at_exit.append(arrived.size())
		at_exit.append(_projectiles(coord).size()))
	await coord.play(outcome)
	assert_eq(_marks(coord).size(), 0, "none left after play")
	assert_eq(at_exit.size(), 2, "the mark left once")
	if at_exit.size() == 2:
		assert_eq(at_exit[0], 3, "…after the last arrival")
		assert_gt(at_exit[1], 0, "…while an arrow still stands in the target")


func test_an_empty_volley_leaves_no_mark() -> void:
	var coord := _mount_scene_coord()
	coord.begin_windup(_reach_plan(&"fire", 2), _windup_tempo())
	_only_mark(coord, "wind-up")
	await coord.play(AttackOutcome.new())
	assert_eq(_marks(coord).size(), 0, "none left after play")


func test_freeing_the_coordinator_mid_windup_frees_the_mark() -> void:
	var coord := _mount_scene_coord()
	coord.outcome = _volley_outcome()
	coord.begin_windup(_reach_plan(&"fire", 2), _windup_tempo())
	var mark := _only_mark(coord, "wind-up")
	coord.queue_free()
	await wait_frames(2)
	assert_false(is_instance_valid(mark), "the mark went with it")


func test_a_bare_play_draws_no_mark() -> void:
	var coord := _mount_scene_coord()
	var outcome := _volley_outcome()
	coord.play(outcome)
	assert_eq(_marks(coord).size(), 0, "no wind-up, no mark")
	await wait_until(func() -> bool: return _projectiles(coord).is_empty(), 3.0)
