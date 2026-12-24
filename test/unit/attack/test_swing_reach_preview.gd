extends GutTest

## A swing's reach in the aim-time highlight: [MeleeAttackPlan] draws one shape
## around each node the completed prediction lands a contact on. Fire is a
## [RangeVisual.Ring] per contacted node plus PROPAGATION on what the discs take
## in; Lightning is PROPAGATION on the hop balls. Marks go to hostile, seen
## nodes only, and never to a contacted node, which keeps its own role.
##
## Board: a star blade of the attacker's (pivot Source; V1 on a short spoke, V2
## and V3 on long ones). V1 meets X; V2 and V3 both meet Y. X - Y are linked; X
## also links A and B, Y also C and D, then A - E - F lead away. Own, Ally and
## Neutral hang off X, where no swing can land on them.

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")

const _NONE := HighlightProvider.HighlightRole.NONE
const _PROPAGATION := HighlightProvider.HighlightRole.PROPAGATION
const _THREAT := HighlightProvider.HighlightRole.PREDICTED_THREAT
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _FIRE_POINTS := 5

var _world: TestWorld
var _bs: BattleSystem
var _attacker: Entity
var _n: Dictionary[String, SkillNode] = {}
## Where a swing that met nothing took V1 and V2 at its middle sample: every
## test's board is the same, so it is swung once.
var _spots: Array[Vector2] = []


## A fog stub: every node is visible but the [member hidden] ones.
class _Fog extends VisionSystem:
	var hidden: Array[SkillNode] = []

	func is_visible(node: SkillNode) -> bool:
		return not hidden.has(node)


func before_each() -> void:
	CombatWorld.reset_live()
	_world = TestWorld.create(self)
	_n = {}
	var at := {
		"Source": Vector2.ZERO, "V1": Vector2(150, 0),
		"V2": Vector2.from_angle(0.5) * 320.0, "V3": Vector2.from_angle(1.0) * 320.0,
		"X": Vector2(5000, 5000), "Y": Vector2(6000, 5000),
		"A": Vector2(5000, 7000), "B": Vector2(5000, 9000),
		"C": Vector2(7000, 7000), "D": Vector2(7000, 9000),
		"E": Vector2(4000, 7000), "F": Vector2(3000, 7000),
		"Own": Vector2(9000, 0), "Ally": Vector2(9000, 1000), "Neutral": Vector2(9000, 2000),
	}
	for id: String in at:
		_n[id] = _world.add_node(StringName(id), at[id])
	for pair: Array in [["Source", "V1"], ["Source", "V2"], ["Source", "V3"],
			["X", "Y"], ["X", "A"], ["X", "B"], ["Y", "C"], ["Y", "D"], ["A", "E"], ["E", "F"],
			["X", "Own"], ["X", "Ally"], ["X", "Neutral"]]:
		_world.link(_n[pair[0]], _n[pair[1]])
	var alloc := _world.allocator()
	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)
	_bs = autofree(BattleSystem.new())
	_bs.turn_manager = tm
	_bs.allocation_system = alloc
	_bs.graph = _world.graph
	add_child(_bs)
	_attacker = _world.add_entity("Attacker", _board(), _PLAYER_FACTION)
	var friend := _world.add_entity("Friend", _board(), _PLAYER_FACTION)
	var hostile := _world.add_entity("Hostile", _board())
	await get_tree().process_frame
	for id: String in ["Source", "V1", "V2", "V3", "Own"]:
		alloc.force_allocate(_attacker, _n[id])
	_attacker.core_location = _n["Source"]
	for id: String in ["V1", "V2", "V3"]:
		VolleyBoardFixture.set_stat(_n[id], &"blade_damage", 10.0)
	alloc.force_allocate(friend, _n["Ally"])
	friend.core_location = _n["Ally"]
	for id: String in ["X", "Y", "A", "B", "C", "D", "E", "F"]:
		alloc.force_allocate(hostile, _n[id])
		VolleyBoardFixture.set_stat(_n[id], &"node_health", 100000.0)
	hostile.core_location = _n["F"]
	assert_eq(_n["Ally"].ownership_bit(_attacker), SkillNode.Ownership.ALLY, "fixture: an ally")
	assert_eq(_n["X"].ownership_bit(_attacker), SkillNode.Ownership.HOSTILE, "fixture: a hostile")
	tm.start_turn(_attacker)
	TestPools.hold_all(self, _attacker, 9, 0, 9)
	await _place_targets()


func after_each() -> void:
	CombatWorld.reset_live()


# ── Fixture ─────────────────────────────────────────────────────────────────

func _board() -> EntityStatBoard:
	var board := TestBoards.flat_entity_board()
	board.get_stat(&"crit_chance").base_value = 0.0
	board.blade_size.base_value = 10.0
	return board


func _place_targets() -> void:
	if _spots.is_empty():
		await _physics()
		var free := _plan()
		free.refresh_prediction()
		assert_eq(free.prediction().hits.size(), 0, "fixture: the free swing meets nothing")
		var samples := free.prediction().trajectory.samples
		var mid: PackedVector2Array = samples[roundi(samples.size() * 0.5)]
		_spots = [mid[1], mid[2]]
		free.reset()
	_n["X"].global_position = _spots[0]
	_n["Y"].global_position = _spots[1]
	await _physics()


## The swing's sweep queries the physics space, which moves a tick later.
func _physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func _plan(element: StringName = &"", points := 0, fog: VisionSystem = null) -> MeleeAttackPlan:
	var plan := BattleSystem.mint_plan(
			BattleSystem.AttackMode.MELEE, _attacker, fog) as MeleeAttackPlan
	plan.set_pivot(_n["Source"])
	for id: String in ["V1", "V2", "V3"]:
		plan.toggle_member(_n[id])
	if points > 0:
		assert_true(plan.set_reach(element, points), "fixture: the reach is taken")
	return plan


## A plan whose prediction is complete, as the mounted preview leaves it.
func _predicted(element: StringName, points: int) -> MeleeAttackPlan:
	var plan := _plan(element, points)
	plan.refresh_prediction()
	assert_not_null(plan.prediction(), "fixture: predicted: %s" % str(plan.validate()))
	return plan


func _fog(plan: MeleeAttackPlan, hidden: Array[SkillNode]) -> void:
	var fog := _Fog.new()
	autofree(fog)
	fog.hidden = hidden
	plan.viewer_vision = fog


func _painted(plan: MeleeAttackPlan) -> Array[String]:
	var out: Array[String] = []
	for id in _n:
		if plan.get_node_role(_n[id]) == _PROPAGATION:
			out.append(id)
	out.sort()
	return out


func _rings(plan: MeleeAttackPlan) -> Array[RangeVisual.Ring]:
	var visual := plan.get_range_visual()
	if visual == null:
		return []
	return visual.rings


func _fire() -> Element:
	return ElementRoster.shared().by_id(&"fire")


func _fire_radius(of: SkillNode) -> float:
	var disc := _fire().bands[0].go_off as DiscGoOff
	return disc.shape_disc_radius(_fire().shape_power(_FIRE_POINTS), 0.0, of.radius)


# ── Lightning ───────────────────────────────────────────────────────────────

func test_a_lightning_reach_marks_the_hostiles_within_its_level_of_each_contact() -> void:
	var one: Array[String] = ["A", "B", "C", "D"]
	var two: Array[String] = ["A", "B", "C", "D", "E"]
	for points: int in [1, 3]:
		var plan := _predicted(&"lightning", points)
		assert_eq(EdgeGoOff.level_for_points(points), 1 if points == 1 else 2, "fixture: the level")
		assert_eq(_painted(plan), one if points == 1 else two, "%d points" % points)
		assert_eq(_rings(plan).size(), 0, "a Lightning reach draws no ring")
		plan.reset()


## X and Y each stand inside the other's reach.
func test_a_contacted_node_keeps_the_role_it_had() -> void:
	var plan := _predicted(&"lightning", 1)
	assert_eq(_painted(plan).size(), 4, "control: the reach paints")
	assert_eq(plan.get_node_role(_n["X"]), _NONE)
	assert_eq(plan.get_node_role(_n["Y"]), _NONE)
	plan.reset()
	# Y is met first, so no neighbour's spread has broken its ice by then.
	FrozenGround.freeze(_n["Y"])
	plan = _predicted(&"lightning", 1)
	assert_eq(plan.get_node_role(_n["Y"]), _THREAT, "a predicted threat stays one")
	assert_eq(plan.get_node_role(_n["V1"]), HighlightProvider.HighlightRole.MEMBER)
	plan.reset()


## The drawing against the resolve itself, not against the formula.
func test_what_is_painted_is_what_the_swing_spreads_onto() -> void:
	for reach: Array in [[&"lightning", 3], [&"fire", _FIRE_POINTS]]:
		_n["A"].global_position = _n["X"].global_position * 0.45
		await _physics()
		var plan := _predicted(reach[0], reach[1])
		var met: Dictionary[SkillNode, bool] = {}
		for hit in plan.prediction().hits:
			if hit is BladeDamageInstance:
				met[hit.target] = true
		var landed: Array[String] = []
		for hit in plan.prediction().hits:
			var id := String(hit.target.name)
			if hit is DamageInstance and hit.landed() and not met.has(hit.target) \
					and not landed.has(id):
				landed.append(id)
		landed.sort()
		assert_gt(landed.size(), 0, "fixture: the %s reach spreads" % reach[0])
		assert_eq(_painted(plan), landed, String(reach[0]))
		plan.reset()


# ── Fire ────────────────────────────────────────────────────────────────────

func test_a_fire_reach_rings_each_contacted_node_once() -> void:
	var plan := _predicted(&"fire", _FIRE_POINTS)
	var rings := _rings(plan)
	assert_eq(rings.size(), 2, "X, and Y once though two vertices meet it")
	for id: String in ["X", "Y"]:
		var here := rings.filter(func(r: RangeVisual.Ring) -> bool:
			return r.position == _n[id].global_position)
		assert_eq(here.size(), 1, "one ring on %s" % id)
		if here.size() == 1:
			assert_almost_eq(here[0].radius, _fire_radius(_n[id]), 0.001)
			assert_eq(here[0].identity, _fire().identity)
	plan.reset()


func test_past_the_knob_the_rings_drop_and_the_marks_stay() -> void:
	_n["A"].global_position = _n["X"].global_position * 0.45
	await _physics()
	var plan := _predicted(&"fire", _FIRE_POINTS)
	assert_eq(_painted(plan), ["A"] as Array[String], "fixture: A is in X's disc")
	plan.reach_preview_max_rings = 2
	assert_eq(_rings(plan).size(), 2, "at the knob they all draw")
	plan.reach_preview_max_rings = 1
	assert_eq(_rings(plan).size(), 0, "past it none do")
	assert_eq(_painted(plan), ["A"] as Array[String], "the mark stays")
	_fog(plan, [_n["Y"]])
	assert_eq(_rings(plan).size(), 1, "a contact in fog is not counted")
	plan.reset()


# ── Fog ─────────────────────────────────────────────────────────────────────

func test_fog_hides_a_node_and_a_contacts_whole_shape() -> void:
	var plan := _predicted(&"lightning", 1)
	_fog(plan, [_n["A"]])
	assert_eq(_painted(plan), ["B", "C", "D"] as Array[String], "an unseen node has no mark")
	_fog(plan, [_n["X"]])
	assert_eq(_painted(plan), ["C", "D"] as Array[String], "an unseen contact draws nothing")
	plan.reset()
	plan = _predicted(&"fire", _FIRE_POINTS)
	_fog(plan, [_n["X"]])
	var rings := _rings(plan)
	assert_eq(rings.size(), 1, "nor a ring")
	if rings.size() == 1:
		assert_eq(rings[0].position, _n["Y"].global_position)
	plan.reset()


## Minted as a seat's armed level mints it, never handed its fog by the test.
func test_a_plan_minted_for_a_seat_draws_through_that_seats_fog() -> void:
	var fog := _Fog.new()
	autofree(fog)
	fog.hidden = [_n["X"]]
	for reach: Array in [[&"lightning", 1], [&"fire", _FIRE_POINTS]]:
		var plan := _plan(reach[0], reach[1], fog)
		plan.refresh_prediction()
		assert_eq(plan.get_node_role(_n["X"]), _NONE, "%s: the fogged contact" % reach[0])
		if reach[0] == &"fire":
			assert_eq(_rings(plan).size(), 1, "only the seen contact has a ring")
		else:
			assert_eq(_painted(plan), ["C", "D"] as Array[String], "nor does its shape mark a node")
		plan.reset()


## A predicted threat too: any role would tell whose the node is.
func test_a_fogged_defender_is_no_predicted_threat() -> void:
	FrozenGround.freeze(_n["Y"])
	var plan := _predicted(&"", 0)
	assert_eq(plan.get_node_role(_n["Y"]), _THREAT, "control: seen")
	_fog(plan, [_n["Y"]])
	assert_eq(plan.get_node_role(_n["Y"]), _NONE)
	plan.reset()


# ── The repaint ─────────────────────────────────────────────────────────────

## The seat's real chain: the armed stack, the mounted preview slicing the
## prediction over frames, and the controller the overlays repaint off.
func test_a_finished_prediction_repaints_once_and_leaves_the_ghost_alone() -> void:
	var tm := _bs.turn_manager
	var ctl := _ArmingCtl.make(self, _world.graph, _bs.allocation_system, _bs, tm, _attacker)
	var preview := MeleePreview.new()
	preview.battle_system = _bs
	add_child_autofree(preview)
	preview.armed_stack = ctl.armed_stack
	var hc := HighlightController.new()
	hc.battle_system = _bs
	hc.armed_stack = ctl.armed_stack
	add_child_autofree(hc)
	assert_true(ctl.arm_attack(BattleSystem.AttackMode.MELEE), "fixture: melee is armed")
	var plan := ctl.armed_stack.attack_plan() as MeleeAttackPlan
	assert_eq(hc.provider, plan, "fixture: the controller shows the armed plan")
	plan.set_pivot(_n["Source"])
	for id: String in ["V1", "V2", "V3"]:
		plan.toggle_member(_n[id])
	plan.set_reach(&"fire", _FIRE_POINTS)
	assert_true(plan.is_predicting(), "fixture: the click bought one slice")
	var ghost := preview.current_blade()
	assert_not_null(ghost, "fixture: a ghost is up")
	var runs := plan.prediction_runs
	# What the overlays read, inside the repaint, as they read it.
	var drawn: Array[int] = []
	hc.provider_state_changed.connect(func() -> void:
		_painted(plan)
		drawn.append(_rings(plan).size()))
	watch_signals(plan)
	await wait_until(func() -> bool: return plan.prediction() != null, 5.0)
	var prediction := plan.prediction()
	await wait_physics_frames(5)
	assert_not_null(prediction, "fixture: the preview's pump finished it")
	assert_eq(drawn, [2] as Array[int], "one repaint, with both rings to draw")
	assert_signal_emit_count(plan, "state_changed", 0, "the plan's state never moved")
	assert_same(preview.current_blade(), ghost, "the ghost was not rebuilt")
	assert_same(plan.prediction(), prediction, "the repaint dropped no prediction")
	assert_eq(plan.prediction_runs, runs, "nor started one")
	plan.refresh_prediction()
	assert_eq(drawn.size(), 1, "a warm cache announces nothing")
	ctl.arm_attack(BattleSystem.AttackMode.NONE)


# ── Nothing to draw ─────────────────────────────────────────────────────────

func _assert_draws_nothing(plan: MeleeAttackPlan, why: String) -> void:
	assert_eq(_painted(plan), [] as Array[String], "%s: no mark" % why)
	assert_eq(_rings(plan).size(), 0, "%s: no ring" % why)


func test_no_reach_or_an_unfinished_prediction_draws_nothing() -> void:
	var plan := _predicted(&"", 0)
	_assert_draws_nothing(plan, "no reach")
	for reach: Array in [[&"lightning", 1], [&"fire", _FIRE_POINTS]]:
		plan.set_reach(reach[0], reach[1])
		_assert_draws_nothing(plan, "not predicted")
		var guard := 0
		while plan.prediction_partial() == null or plan.prediction_partial().hits.is_empty():
			assert_false(plan.advance_prediction(4), "fixture: contacts land before the end")
			guard += 1
			if guard > 100:
				break
		_assert_draws_nothing(plan, "half predicted")
	plan.reset()


func test_what_changes_the_swing_clears_the_drawing() -> void:
	var clears: Dictionary[String, Callable] = {
		"the reach cleared": func(p: MeleeAttackPlan) -> void: p.clear_reach(),
		"the pivot cleared": func(p: MeleeAttackPlan) -> void: p.clear_pivot(),
		"the direction flipped": func(p: MeleeAttackPlan) -> void: p.swing_cw = not p.swing_cw,
		"no blade left": func(p: MeleeAttackPlan) -> void:
			for id: String in ["V1", "V2", "V3"]:
				p.toggle_member(_n[id]),
	}
	for why in clears:
		var plan := _predicted(&"fire", _FIRE_POINTS)
		assert_eq(_rings(plan).size(), 2, "control: %s" % why)
		# Read inside the signal: the overlays repaint there.
		var seen: Array[int] = []
		plan.state_changed.connect(func() -> void: seen.append(_rings(plan).size()))
		clears[why].call(plan)
		assert_gt(seen.size(), 0, "%s is told" % why)
		if not seen.is_empty():
			assert_eq(seen[0], 0, "%s: gone on that repaint" % why)
		_assert_draws_nothing(plan, why)
		plan.reset()


func test_repaints_cost_no_resolve() -> void:
	var plan := _predicted(&"fire", _FIRE_POINTS)
	var runs := plan.prediction_runs
	for _i in 20:
		_painted(plan)
		_rings(plan)
	assert_eq(plan.prediction_runs, runs)
	plan.reset()
