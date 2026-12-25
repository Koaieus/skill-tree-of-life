extends GutTest

## The arrow-look kit (#1474): a [StatusArrow] drives every [ArrowPart] child
## through one lifecycle — launch, stop at arrival, the impact with its
## [ArrowImpactContext], the dud and absorb beats — and [ArrowVolleyCoordinator]
## builds that context from the landing's own hits.

const _STATUS_ARROW := preload("res://ui/vfx/projectile/visual/status_arrow.tscn")
const _TINT := Color(0.3, 0.9, 0.2, 1.0)
const _STUB_DRAIN := 7.5


class StubPart extends ArrowPart:
	var launched := 0
	var stopped := 0
	var arrivals: Array[ArrowImpactContext] = []
	var last_dud := false
	var last_absorbed := false
	var last_tint := Color(0, 0, 0, 0)
	var ridden: Array[int] = []

	func ride(points: int) -> void:
		ridden.append(points)

	func paint(tint: Color, dud: bool, absorbed: bool) -> void:
		super.paint(tint, dud, absorbed)
		last_tint = tint
		last_dud = dud
		last_absorbed = absorbed

	func launch() -> void:
		launched += 1

	func arrive(ctx: ArrowImpactContext) -> void:
		arrivals.append(ctx)

	func stop() -> void:
		stopped += 1

	func drain_seconds() -> float:
		return _STUB_DRAIN


func _arrow(tint: Color = _TINT) -> Array:
	var arrow: StatusArrow = _STATUS_ARROW.instantiate()
	var stub := StubPart.new()
	arrow.add_child(stub)
	add_child_autofree(arrow)
	arrow.status_tint = tint
	return [arrow, stub]


func test_launch_arrival_and_impact_are_forwarded_with_the_context() -> void:
	var pair := _arrow()
	var arrow: StatusArrow = pair[0]
	var stub: StubPart = pair[1]
	arrow._on_launch()
	assert_eq(stub.launched, 1, "launch reaches the part")
	arrow._on_arrival()
	assert_eq(stub.stopped, 1, "arrival stops the part")
	var ctx := ArrowImpactContext.new()
	arrow._on_impact(ctx)
	assert_eq(stub.arrivals.size(), 1, "the impact reaches the part")
	assert_same(stub.arrivals[0] if not stub.arrivals.is_empty() else null, ctx,
			"with the coordinator's own context")


func test_drain_is_the_longest_parts() -> void:
	var arrow: StatusArrow = _arrow()[0]
	assert_almost_eq(arrow.drain_seconds(), _STUB_DRAIN, 0.0001, "the longest-lived part sets the drain")


func test_a_dud_is_forwarded_and_never_plays_an_impact() -> void:
	var pair := _arrow()
	var arrow: StatusArrow = pair[0]
	var stub: StubPart = pair[1]
	arrow._on_launch()
	arrow._on_arrival()
	arrow._on_dud()
	assert_true(stub.last_dud, "the part repaints as a dud")
	assert_gt(stub.stopped, 0, "a dud stops the part")
	arrow._on_impact(ArrowImpactContext.new())
	assert_eq(stub.arrivals.size(), 0, "a dud never plays an impact")


func test_an_absorbed_shot_hides_the_status_parts_and_plays_no_impact() -> void:
	var pair := _arrow()
	var arrow: StatusArrow = pair[0]
	var stub: StubPart = pair[1]
	arrow._on_launch()
	arrow._on_arrival()
	assert_true(stub.visible, "precondition: a status part shows")
	arrow._on_absorbed(false)
	assert_true(stub.last_absorbed, "the part repaints as absorbed")
	assert_false(stub.visible, "an absorbed shot hides the status parts")
	arrow._on_impact(ArrowImpactContext.new())
	assert_eq(stub.arrivals.size(), 0, "and plays no status impact")


func test_no_status_hides_and_never_launches_the_parts() -> void:
	var pair := _arrow(Color(0, 0, 0, 0))
	var arrow: StatusArrow = pair[0]
	var stub: StubPart = pair[1]
	assert_false(stub.visible, "a plain arrow shows no status part")
	arrow._on_launch()
	assert_eq(stub.launched, 0, "and launches none")


const _ELEMENT_TINT := Color(1.0, 0.4, 0.1, 1.0)
const _NO_TINT := Color(0, 0, 0, 0)


## [method _arrow] with its stub flagged as the element's part.
func _element_arrow(status: Color, element: Color, points: int) -> Array:
	var pair := _arrow(status)
	(pair[1] as StubPart).element_part = true
	(pair[0] as StatusArrow).element_points = points
	(pair[0] as StatusArrow).element_tint = element
	return pair


func test_an_element_part_wears_the_element_tint_and_is_handed_the_points() -> void:
	var stub: StubPart = _element_arrow(_TINT, _ELEMENT_TINT, 4)[1]
	assert_eq(stub.last_tint, _ELEMENT_TINT, "painted in the element's tint, not the status's")
	assert_eq(stub.ridden.back() if not stub.ridden.is_empty() else -1, 4, "handed the points")


func test_an_element_part_without_an_element_tint_never_shows_launches_or_drains() -> void:
	var pair := _element_arrow(_TINT, _NO_TINT, 4)
	var arrow: StatusArrow = pair[0]
	var stub: StubPart = pair[1]
	assert_false(stub.visible, "hidden, whatever the status tint")
	arrow._on_launch()
	assert_eq(stub.launched, 0, "never launched")
	assert_lt(arrow.drain_seconds(), _STUB_DRAIN, "and never waited for")
	arrow._on_arrival()
	arrow._on_impact(ArrowImpactContext.new())
	assert_eq(stub.arrivals.size(), 0, "and plays no impact")


func test_an_element_part_flies_on_an_arrow_with_no_status() -> void:
	var pair := _element_arrow(_NO_TINT, _ELEMENT_TINT, 1)
	var arrow: StatusArrow = pair[0]
	var stub: StubPart = pair[1]
	assert_true(stub.visible, "shown")
	arrow._on_launch()
	assert_eq(stub.launched, 1, "launched")
	assert_eq(arrow.drain_seconds(), _STUB_DRAIN, "waited for")
	assert_false((arrow.get_node(^"Trail") as ArrowPart).visible, "the status parts stay hidden")
	assert_false((arrow.get_node(^"Trail") as ArrowShedEmitter).particles().emitting, "and unlaunched")


func test_an_unflagged_part_ignores_the_element() -> void:
	var pair := _arrow()
	var arrow: StatusArrow = pair[0]
	var stub: StubPart = pair[1]
	arrow.element_points = 7
	arrow.element_tint = _ELEMENT_TINT
	assert_eq(stub.last_tint, _TINT, "painted in the status tint")
	assert_eq(stub.ridden, [] as Array[int], "handed no points")
	var plain: StubPart = _arrow(_NO_TINT)[1]
	(plain.get_parent() as StatusArrow).element_tint = _ELEMENT_TINT
	assert_false(plain.visible, "an element tint never shows a status part")


func test_shed_density_grows_a_point_at_a_time_until_full() -> void:
	var at := func(points: int) -> float: return ArrowShedEmitter.density_at(points, 0.2, 0.05, 10)
	assert_almost_eq(at.call(0) as float, 0.2, 0.0001, "no points: the authored density")
	assert_almost_eq(at.call(1) as float, 0.2, 0.0001, "one point: the authored density")
	assert_almost_eq(at.call(2) as float, 0.25, 0.0001, "the second point adds the knob once")
	assert_gt(at.call(10) as float, at.call(1) as float, "full sheds more than one point")
	assert_eq(at.call(30), at.call(10), "nothing past full")
	for points in 30:
		assert_true((at.call(points + 1) as float) >= (at.call(points) as float), "never less at %d" % (points + 1))
	assert_almost_eq(ArrowShedEmitter.density_at(10, 0.5, 0.5, 10), 1.0, 0.0001, "never above 1")


func test_the_coordinator_hands_only_this_arrows_non_dud_rider_targets() -> void:
	var w := TestWorld.create(self)
	var nodes: Array[SkillNode] = []
	for p in [Vector2(0, 0), Vector2(300, 0), Vector2(300, 200), Vector2(600, 0)]:
		nodes.append(w.add_node(&"N%d" % nodes.size(), p))
	var origin := nodes[0]
	var target := nodes[1]
	var arrow := DamageInstance.new()
	arrow.origin = origin
	arrow.target = target
	var landed := StatusInstance.new()
	landed.target = nodes[2]
	var dud := StatusInstance.new()
	dud.target = nodes[3]
	dud.gated = true
	var next_arrow := DamageInstance.new()
	next_arrow.origin = origin
	next_arrow.target = target
	var next_rider := StatusInstance.new()
	next_rider.target = nodes[3]
	# One landing key per arrow: riders are the later hits sharing it.
	var key := HitLanding.new().hit_key
	for h in [arrow, landed, dud]:
		h.hit_key = key
	var next_key := HitLanding.new().hit_key
	for h in [next_arrow, next_rider]:
		h.hit_key = next_key
	var hits: Array[HitInstance] = [arrow, landed, dud, next_arrow, next_rider]
	var coord := ArrowVolleyCoordinator.new()
	add_child_autofree(coord)
	var ctx := coord.impact_context_for(hits, 0)
	assert_not_null(ctx, "the coordinator builds a context")
	if ctx == null:
		return
	assert_eq(ctx.position, target.global_position, "the impact is at the target")
	assert_almost_eq(ctx.radius, target.radius, 0.0001, "with the target's radius")
	assert_eq(ctx.rider_positions, PackedVector2Array([nodes[2].global_position]),
			"exactly this arrow's non-dud riders' targets")
	var bare := coord.impact_context_for(hits, 3)
	assert_eq(bare.rider_positions, PackedVector2Array([nodes[3].global_position]),
			"the next arrow's riders are its own")


func test_impact_emitter_delay_holds_the_burst_and_grows_the_drain() -> void:
	var burst: ArrowImpactEmitter = autofree(load("res://ui/vfx/projectile/visual/arrow_parts/arrow_impact_emitter.tscn").instantiate())
	add_child(burst)
	var base := burst.drain_seconds()
	burst.set("delay", 0.2)
	assert_almost_eq(burst.drain_seconds(), base + 0.2, 0.001, "drain grows by the delay")
	burst.arrive(ArrowImpactContext.new())
	assert_false(burst.particles().emitting, "held until the delay elapses")
	await wait_until(func() -> bool: return burst.particles().emitting, 0.5)
	assert_true(burst.particles().emitting, "bursts once the delay elapsed")


func test_impact_emitter_stop_cancels_a_pending_burst() -> void:
	var burst: ArrowImpactEmitter = autofree(load("res://ui/vfx/projectile/visual/arrow_parts/arrow_impact_emitter.tscn").instantiate())
	add_child(burst)
	burst.set("delay", 0.2)
	burst.arrive(ArrowImpactContext.new())
	burst.stop()
	await get_tree().create_timer(0.5).timeout
	assert_false(burst.particles().emitting, "stop cancelled the pending burst")


func test_impact_sprite_shape_defaults_to_ring_and_mark_flies_an_eye() -> void:
	var sprite: ArrowImpactSprite = autofree(load("res://ui/vfx/projectile/visual/arrow_parts/arrow_impact_sprite.tscn").instantiate())
	assert_eq(sprite.get("shape"), 0, "a sprite draws a ring unless told otherwise")
	var mark: Node = autofree(load("res://ui/vfx/projectile/visual/arrows/mark_arrow.tscn").instantiate())
	assert_eq(mark.get_node("EyeSigil").get("shape"), 1, "the mark is the eye shape")
