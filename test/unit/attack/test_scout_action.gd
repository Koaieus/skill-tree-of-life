extends GutTest

## The Scout action ([ScoutShotPlan]): a ranged launch whose kind rides the
## wire, never a fog read. It costs arrows and leaf shots and no AP, reaches
## `range` × [member ScoutStatus.shot_range_factor], takes any node its seat
## sees or senses (the host skips that check: it has no viewer fog), counts no
## volley at its target, and lands Scouted stacks and nothing else.
##
## Board: the attacker owns core – mid – leaf; only `leaf` fires (range 100,
## so a scout shot reaches 200; it sees 50 px and senses one hop). Off the
## leaf: `near` (hostile, visible), `target` (hostile, sensed only), `fog`
## (never owned, sensed only) and `ally` (an allied entity's). `dark` hangs
## off `target`: in reach, neither seen nor sensed.

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _BOARD := preload("res://entity/default_entity_board.tres")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")
const _SCOUTED: ScoutStatus = preload("res://effects/status/scouted.tres")

const _LEAF_RANGE := 100.0

var _authored_factor: float = 0.0


func before_each() -> void:
	_authored_factor = _SCOUTED.shot_range_factor


## The def is one shared, cached resource: a test that turns the knob hands it
## back as authored.
func after_each() -> void:
	_def().shot_range_factor = _authored_factor
	CombatWorld.reset_live()


## The def as a writable reference: a property of a `const` cannot be assigned.
func _def() -> ScoutStatus:
	return _SCOUTED


func _set_local(node: SkillNode, stat_id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = stat_id
	m.operation = StatModifier.Operation.SET
	m.value = value
	var key := StringName("_fixture_set_" + str(stat_id))
	if node.has_meta(key):
		node.remove_local_modifier(node.get_meta(key))
	node.add_local_modifier(m)
	node.set_meta(key, m)


func _entity(graph: Graph, label: String, faction: Faction) -> Entity:
	var e := Entity.new()
	e.display_name = label
	e.faction = faction
	e.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	graph.entities_container.add_child(e)
	return e


func _build(scout_stock: int = 4) -> Dictionary:
	CombatWorld.reset_live()
	var graph: Graph = TestWorld.create(self).graph
	var nodes: Dictionary = {}
	for entry in [["core", Vector2(-100, 0)], ["mid", Vector2(0, 0)], ["leaf", Vector2(100, 0)],
			["near", Vector2(130, 0)], ["target", Vector2(250, 0)],
			["fog", Vector2(100, 150)], ["ally", Vector2(100, -150)],
			["dark", Vector2(240, 100)], ["dcore", Vector2(450, 0)],
			["inside", Vector2(299, 0)], ["outside", Vector2(301, 0)]]:
		var node := _SKILL_NODE_SCENE.instantiate() as SkillNode
		node.name = str(entry[0])
		graph.add_skill_node(node)
		node.global_position = entry[1] as Vector2
		nodes[entry[0]] = node
	graph.add_edge(nodes.core, nodes.mid)
	graph.add_edge(nodes.mid, nodes.leaf)
	graph.add_edge(nodes.leaf, nodes.near)
	graph.add_edge(nodes.leaf, nodes.target)
	graph.add_edge(nodes.leaf, nodes.fog)
	graph.add_edge(nodes.leaf, nodes.ally)
	graph.add_edge(nodes.target, nodes.dark)
	graph.add_edge(nodes.target, nodes.dcore)

	var attacker := _entity(graph, "Attacker", _PLAYER_FACTION)
	if scout_stock > 0:
		assert_eq(attacker.stat_board.arrows.add(&"scout", scout_stock), scout_stock, "fixture quiver must hold the scouts")
	attacker.stat_board.arrows.add(AmmoTypeRoster.BASE_ID, 8)
	attacker.stat_board.action_points.base_value = 4.0
	attacker.stat_board.action_points.current = 4.0
	var defender := _entity(graph, "Defender", _NPC_FACTION)
	var friend := _entity(graph, "Friend", _PLAYER_FACTION)

	await get_tree().process_frame

	var alloc := TestWorld.allocator_for(graph)
	alloc.force_allocate(attacker, nodes.core)
	alloc.force_allocate(attacker, nodes.mid)
	alloc.force_allocate(attacker, nodes.leaf)
	attacker.core_location = nodes.core
	alloc.force_allocate(defender, nodes.dcore)
	alloc.force_allocate(defender, nodes.target)
	alloc.force_allocate(defender, nodes.near)
	defender.core_location = nodes.dcore
	alloc.force_allocate(friend, nodes.ally)
	friend.core_location = nodes.ally

	for own in [nodes.core, nodes.mid, nodes.leaf]:
		_set_local(own, &"range", 0.0)
		_set_local(own, &"vision_range", 50.0)
		_set_local(own, &"sensor_range", 0.0)
		_set_local(own, &"max_shots_per_leaf", 0.0)
	_set_local(nodes.leaf, &"range", _LEAF_RANGE)
	_set_local(nodes.leaf, &"sensor_range", 1.0)
	_set_local(nodes.leaf, &"ranged_damage", 2.0)
	_set_local(nodes.leaf, &"max_shots_per_leaf", 5.0)

	var vision := VisionSystem.new()
	vision.graph = graph
	vision.allocation_system = alloc
	vision.viewers = [attacker]
	add_child_autofree(vision)

	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(attacker)

	var bs := BattleSystem.new()
	bs.turn_manager = tm
	bs.allocation_system = alloc
	bs.graph = graph
	bs.instant_mutation = true
	add_child_autofree(bs)

	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	vision._recompute()
	assert_true(vision.is_visible(nodes.near), "fixture: near is inside the leaf's sight")
	for id in ["target", "fog"]:
		assert_true(vision.is_sensed(nodes[id]) and not vision.is_visible(nodes[id]), "fixture: %s is sensed-only" % id)
	assert_true(vision.is_sensed(nodes.ally) or vision.is_visible(nodes.ally), "fixture: the ally's node is seen or sensed")
	assert_false(vision.is_sensed(nodes.dark) or vision.is_visible(nodes.dark), "fixture: dark is dark")
	assert_null((nodes.fog as SkillNode).owned_by, "fixture: nobody owns fog")
	assert_eq((nodes.ally as SkillNode).ownership_bit(attacker), SkillNode.Ownership.ALLY, "fixture: ally is allied")

	return {"graph": graph, "bs": bs, "vision": vision, "tm": tm, "attacker": attacker,
			"defender": defender, "friend": friend, "nodes": nodes}


## A seat's Scout action: minted under the seat's fog, aimed, composed.
func _seat_plan(ctx: Dictionary, target: SkillNode, counts: Dictionary) -> ScoutShotPlan:
	return _aimed(BattleSystem.mint_scout_plan(ctx.attacker, ctx.vision), target, counts)


## The host's view of one: no viewer fog.
func _host_plan(ctx: Dictionary, target: SkillNode, counts: Dictionary) -> ScoutShotPlan:
	return _aimed(BattleSystem.mint_scout_plan(ctx.attacker, null), target, counts)


func _aimed(plan: ScoutShotPlan, target: SkillNode, counts: Dictionary) -> ScoutShotPlan:
	plan.set_target(target)
	for id in counts:
		plan.ammo.append({"type": StringName(id), "count": int(counts[id])})
	return plan


func _volley(ctx: Dictionary, target: SkillNode, counts: Dictionary) -> RangedAttackPlan:
	var plan := BattleSystem.mint_plan(BattleSystem.AttackMode.RANGED, ctx.attacker, ctx.vision) as RangedAttackPlan
	plan.set_target(target)
	for id in counts:
		plan.ammo.append({"type": StringName(id), "count": int(counts[id])})
	return plan


func _resolve(plan: AttackPlan) -> AttackOutcome:
	var w := CombatWorld.shadow()
	var outcome := plan.resolve_against(w)
	w.free_shadow()
	return outcome


## Launch [param plan] through the command path. [param as_host] drops the
## local plan first, so the launch is decoded from its wire form.
func _launch(ctx: Dictionary, plan: AttackPlan, as_host: bool = false) -> LaunchAttackCommand:
	var bs: BattleSystem = ctx.bs
	var command := bs.build_launch_command(plan)
	assert_not_null(command, "the fixture plan must be launchable: %s" % [plan.validate()])
	if command == null:
		return null
	if as_host:
		command.local_plan = null
	assert_true(bs.prepare_launch_command(command), "the launch is accepted")
	if command.record.is_empty():
		return command
	@warning_ignore("redundant_await")
	await bs.apply_launch_command(command)
	return command


## The stacks of the Scouted row [param by]'s camp holds on [param node].
func _scouted(node: SkillNode, by: Entity) -> float:
	for row in node.get_combat().get_statuses():
		if row.def == _SCOUTED and row.key == _SCOUTED.group_key(by.faction.id, by.entity_id):
			return row.power
	return 0.0


func _exerts(outcome: AttackOutcome) -> Array:
	return outcome.hits.filter(func(h: HitInstance) -> bool: return h is ExertInstance)


func _statuses(outcome: AttackOutcome) -> Array:
	return outcome.hits.filter(func(h: HitInstance) -> bool: return h is StatusInstance)


## [param node]'s Heat set to its T + [param excess]: Burning, primed.
func _prime(node: SkillNode, excess: int) -> void:
	var c := node.get_combat()
	assert_gt(c.terrain_threshold(), 0, "fixture: %s has a T" % node.name)
	c.add_terrain(ElementRoster.shared().by_id(&"fire"), c.terrain_threshold() + excess - c.terrain_t())


# ── The host's view ─────────────────────────────────────────────────────────

func test_the_host_decodes_and_lands_a_scout_action_at_a_never_owned_node() -> void:
	var ctx: Dictionary = await _build()
	var fog: SkillNode = ctx.nodes.fog
	var leaf: SkillNode = ctx.nodes.leaf
	var attacker: Entity = ctx.attacker
	var quiver: Quiver = attacker.stat_board.arrows
	var ap: Stat = attacker.stat_board.action_points
	var plan := _seat_plan(ctx, fog, {&"scout": 2})
	var scouts_before := quiver.stock_of(&"scout")
	var base_before := quiver.stock_of(AmmoTypeRoster.BASE_ID)
	var shots_before := leaf.shots_left()
	var ap_before: float = ap.current
	var bs: BattleSystem = ctx.bs
	var command := bs.build_launch_command(plan)
	assert_not_null(command, "the seat's plan is launchable: %s" % [plan.validate()])
	if command == null:
		return
	command.local_plan = null
	assert_true(bs.prepare_launch_command(command), "the host accepts a Scout action it decoded, with no viewer fog")
	if command.record.is_empty():
		return
	assert_true(command.local_plan is ScoutShotPlan, "the decode rebuilt the Scout action, not a volley")
	assert_eq(int(command.record.get(AttackRecord.KEY_AP, -1)), 0, "arrows only: the record carries no AP")
	@warning_ignore("redundant_await")
	await bs.apply_launch_command(command)
	assert_eq(ap.current, ap_before, "and the entity pays none")
	assert_eq(attacker.volleys_at(fog), 0, "a Scout action is no volley at its target")
	assert_eq(quiver.stock_of(&"scout"), scouts_before - 2, "the quiver lost exactly the scouts fired")
	assert_eq(quiver.stock_of(AmmoTypeRoster.BASE_ID), base_before, "and no base arrow")
	assert_eq(leaf.shots_left(), shots_before - 2, "a shot is a shot: one per arrow off the firing leaf")
	var landed := _scouted(fog, attacker)
	assert_gt(landed, 0.0, "the never-owned node hosts the attacker's camp's Scouted row")
	# The yardstick: the same arrows on an ordinary volley at a visible hostile.
	await _launch(ctx, _volley(ctx, ctx.nodes.near, {&"scout": 2}))
	assert_eq(landed, _scouted(ctx.nodes.near, attacker), "as many stacks as the same arrows land on a visible hostile")


func test_the_seats_plan_and_the_decoded_one_give_the_same_record() -> void:
	var ctx: Dictionary = await _build()
	var bs: BattleSystem = ctx.bs
	var plan := _seat_plan(ctx, ctx.nodes.target, {&"scout": 3})
	var seat := bs.build_launch_command(plan)
	assert_not_null(seat, "the seat's plan is launchable: %s" % [plan.validate()])
	if seat == null:
		return
	var host := LaunchAttackCommand.new(ctx.attacker.entity_id, seat.plan.duplicate(true), seat.resolve_seed)
	assert_true(bs.prepare_launch_command(seat), "the seat's own plan prepares")
	assert_true(bs.prepare_launch_command(host), "the decoded plan prepares")
	assert_false(seat.record.is_empty() or host.record.is_empty(), "both produced a record")
	# A landing's key is minted off a process-wide counter, so two resolves of
	# one launch differ in it and in nothing else.
	var a := seat.record.duplicate(true)
	var b := host.record.duplicate(true)
	assert_eq((a.get(AttackRecord.KEY_HIT_STATUS_KEY, []) as Array).size(),
			(b.get(AttackRecord.KEY_HIT_STATUS_KEY, []) as Array).size(), "the same number of hits")
	a.erase(AttackRecord.KEY_HIT_STATUS_KEY)
	b.erase(AttackRecord.KEY_HIT_STATUS_KEY)
	assert_eq(a, b, "one launch, one record, whichever path prepared it")


# ── Reach ───────────────────────────────────────────────────────────────────

func test_reach_is_the_leafs_range_times_the_factor_and_follows_the_knob() -> void:
	var ctx: Dictionary = await _build()
	var leaf: SkillNode = ctx.nodes.leaf
	assert_eq(_SCOUTED.shot_range_factor, 2.0, "the authored factor")
	var inside := _host_plan(ctx, ctx.nodes.inside, {&"scout": 1})
	assert_eq(inside.get_reaching_firing_positions(), [leaf] as Array[SkillNode], "199 px: inside range × 2")
	assert_eq(inside.validate(), [] as Array[String], "and a valid Scout action")
	assert_almost_eq(inside.get_node_range(leaf), _LEAF_RANGE * 2.0, 0.001, "the range circle is the scout reach")
	var outside := _host_plan(ctx, ctx.nodes.outside, {&"scout": 1})
	assert_eq(outside.get_reaching_firing_positions().size(), 0, "201 px: outside it")
	assert_false(outside.is_valid(), "and refused")
	_def().shot_range_factor = 1.0
	assert_almost_eq(inside.get_node_range(leaf), _LEAF_RANGE, 0.001, "half the factor, half the reach")
	assert_eq(inside.get_reaching_firing_positions().size(), 0, "so 199 px is out of it")
	assert_false(inside.is_valid(), "and refused")
	var near := _host_plan(ctx, ctx.nodes.near, {&"scout": 1})
	assert_eq(near.get_reaching_firing_positions(), [leaf] as Array[SkillNode], "30 px still reaches")


# ── Refusals ────────────────────────────────────────────────────────────────

func test_no_scout_stock_is_refused() -> void:
	var ctx: Dictionary = await _build(0)
	var plan := _seat_plan(ctx, ctx.nodes.target, {&"scout": 1})
	assert_has(plan.validate(), String(ScoutShotPlan.ERR_NO_SCOUTS), "base arrows in the quiver do not count")


func test_an_arrow_that_is_no_scout_is_refused() -> void:
	var ctx: Dictionary = await _build()
	var plan := _seat_plan(ctx, ctx.nodes.target, {&"arrow": 1, &"scout": 1})
	assert_eq(plan.validate(), [String(ScoutShotPlan.ERR_NOT_SCOUTS)] as Array[String], "one refusal, naming the mix")


func test_an_empty_arrow_list_is_refused_like_no_stock_and_never_filled() -> void:
	var ctx: Dictionary = await _build()
	var plan := _seat_plan(ctx, ctx.nodes.target, {})
	assert_eq(plan.effective_ammo().size(), 0, "no base-arrow default on a Scout action")
	assert_eq(plan.n(), 0, "so it fires nothing")
	assert_has(plan.validate(), String(ScoutShotPlan.ERR_NO_SCOUTS), "the same refusal as no scout stock")
	var zero := _seat_plan(ctx, ctx.nodes.target, {&"scout": 0})
	assert_has(zero.validate(), String(ScoutShotPlan.ERR_NO_SCOUTS), "a zero count is an empty list")


func test_more_arrows_than_shots_left_is_refused() -> void:
	var ctx: Dictionary = await _build()
	_set_local(ctx.nodes.leaf, &"max_shots_per_leaf", 1.0)
	var plan := _seat_plan(ctx, ctx.nodes.target, {&"scout": 2})
	var errors := plan.validate()
	assert_eq(errors.size(), 1, "one refusal: %s" % [errors])
	assert_string_contains(errors[0] if errors.size() > 0 else "", "shots left", "naming the shots")
	var over := _seat_plan(ctx, ctx.nodes.target, {&"scout": 5})
	_set_local(ctx.nodes.leaf, &"max_shots_per_leaf", 5.0)
	assert_false(over.is_valid(), "nor more arrows than the scout stock (5 > 4)")


func test_a_repeated_scout_entry_cannot_spend_past_the_stock() -> void:
	var ctx: Dictionary = await _build(1)
	var plan := _host_plan(ctx, ctx.nodes.target, {})
	plan.ammo.append({"type": &"scout", "count": 1})
	plan.ammo.append({"type": &"scout", "count": 1})
	assert_false(plan.is_valid(), "a wire list naming scouts twice is refused: %s" % [plan.validate()])


# ── Targets ─────────────────────────────────────────────────────────────────

func test_any_seen_or_sensed_node_is_a_target_whoever_owns_it() -> void:
	var ctx: Dictionary = await _build()
	for id in ["fog", "mid", "ally", "target", "near"]:
		var plan := _seat_plan(ctx, ctx.nodes[id], {&"scout": 1})
		assert_eq(plan.target, ctx.nodes[id], "%s: the aim sticks" % id)
		assert_eq(plan.validate(), [] as Array[String], "%s: a valid Scout action" % id)
		assert_eq(plan.ap_cost(), 0, "%s: no AP" % id)


func test_a_dark_node_is_refused_on_the_seat_and_accepted_on_the_decode_path() -> void:
	var ctx: Dictionary = await _build()
	var dark: SkillNode = ctx.nodes.dark
	var seat := _seat_plan(ctx, dark, {&"scout": 1})
	assert_null(seat.target, "the seat neither sees nor senses it: the aim does not stick")
	seat.target = dark
	assert_false(seat.is_valid(), "and a plan forced onto it is refused on the seat")
	var decoded := AttackPlanCodec.from_dict(seat.to_dict(ctx.graph), ctx.graph)
	assert_true(decoded is ScoutShotPlan, "the wire form decodes to a Scout action")
	if decoded == null:
		return
	assert_null(decoded.viewer_vision, "a decoded plan has no viewer fog")
	assert_eq(decoded.validate(), [] as Array[String], "the host checks what it can know: stock, shots, reach")


# ── Nothing else lands ──────────────────────────────────────────────────────

func test_on_a_hostile_node_it_lands_scouted_stacks_and_nothing_else() -> void:
	var ctx: Dictionary = await _build()
	var near: SkillNode = ctx.nodes.near
	var attacker: Entity = ctx.attacker
	# Certain crit: a carrier that rolls at all crits.
	attacker.stat_board.get_stat(&"crit_chance").base_value = 1.0
	_prime(near, 1)
	var heat := near.get_combat().terrain_t()
	var life := near.get_combat().get_current_hp()
	var plan := _seat_plan(ctx, near, {&"scout": 2})
	assert_false(plan.set_stacks(&"fire", 2) and not plan.element_bill().is_empty(), "held stacks are never billed")
	assert_true(plan.effective_elements().bill().is_empty(), "a Scout action carries no element")
	watch_signals(Events)
	var command: LaunchAttackCommand = await _launch(ctx, plan, true)
	if command == null or command.record.is_empty():
		return
	var outcome := AttackRecord.rebuild(command.record, ctx.graph, 1.0)
	assert_eq(_statuses(outcome).size(), 2, "one Scouted rider per arrow")
	for hit: HitInstance in outcome.hits:
		assert_eq(hit.crit_tier, 0, "no hit crits: %s" % hit)
		assert_false(hit.is_copy, "no go-off copy: a primed node is not set off: %s" % hit)
		if hit is StatusInstance:
			assert_eq((hit as StatusInstance).def, _SCOUTED as StatusDef, "the only status is Scouted, never an element's")
			assert_eq(hit.amount, 1.0, "one stack, uncrit")
		else:
			assert_eq(hit.amount, 0.0, "no damage amount: %s" % hit)
			assert_eq(hit.effective_amount, 0.0, "none landed: %s" % hit)
	assert_eq(near.get_combat().get_current_hp(), life, "the target's life is unchanged")
	assert_signal_not_emitted(Events, "skill_node_damaged", "no defender on-hit hook fires")
	assert_eq(near.get_combat().terrain_t(), heat, "the primed node kept its Heat: nothing went off")
	assert_eq(_scouted(near, attacker), 2.0, "and the stacks landed")


## The control for the pin above: the same scout arrows on an ordinary volley
## do set a primed hostile node off.
func test_an_ordinary_volley_of_scouts_sets_a_primed_node_off() -> void:
	var ctx: Dictionary = await _build()
	var near: SkillNode = ctx.nodes.near
	_prime(near, 1)
	var heat := near.get_combat().terrain_t()
	await _launch(ctx, _volley(ctx, near, {&"scout": 2}))
	assert_ne(near.get_combat().terrain_t(), heat, "the volley's arrows are gathered: the node went off")


# ── The ordinary volley beside it ───────────────────────────────────────────

func test_a_volley_never_takes_a_sensed_only_node() -> void:
	var ctx: Dictionary = await _build()
	var plan := BattleSystem.mint_plan(BattleSystem.AttackMode.RANGED, ctx.attacker, ctx.vision) as RangedAttackPlan
	plan.ammo = [{"type": &"scout", "count": 2}]
	for id in ["target", "fog"]:
		assert_false(plan.set_target(ctx.nodes[id]), "%s: sensed and not seen, so the aim is refused" % id)
		assert_null(plan.target, "%s: and does not stick" % id)
		assert_false(plan.is_valid(), "%s: scout arrows alone make it no valid volley" % id)
	assert_true(plan.set_target(ctx.nodes.near), "a visible hostile is still a target")


## Sight gates the aim and nothing after it: a target that goes dark is still
## the ordinary volley's it was aimed as, at the ordinary price and count.
func test_an_aimed_target_that_leaves_sight_stays_an_ordinary_volley() -> void:
	var ctx: Dictionary = await _build()
	var leaf: SkillNode = ctx.nodes.leaf
	var vision: VisionSystem = ctx.vision
	_set_local(leaf, &"vision_range", 500.0)
	vision._recompute()
	assert_true(vision.is_visible(ctx.nodes.target), "fixture: the target is seen when aimed at")
	var plan := _volley(ctx, ctx.nodes.target, {&"arrow": 1, &"scout": 1})
	_set_local(leaf, &"range", 500.0)
	_set_local(leaf, &"vision_range", 50.0)
	vision._recompute()
	assert_true(vision.is_sensed(ctx.nodes.target) and not vision.is_visible(ctx.nodes.target), "fixture: and sensed-only now")
	assert_eq(plan.target, ctx.nodes.target, "the aim holds")
	assert_eq(plan.validate(), [] as Array[String], "a mixed volley is still valid")
	assert_eq(plan.ap_cost(), 0, "and still free")
	assert_true(plan.counts_as_volley(), "and still a volley")


## Launch [param plan] down both paths: the seat's own plan and the one the
## host decodes give equal records at no AP, and the count at the
## target rises by [param volleys] each time.
func _assert_both_paths(ctx: Dictionary, plan: RangedAttackPlan, volleys: int, label: String) -> void:
	var bs: BattleSystem = ctx.bs
	var attacker: Entity = ctx.attacker
	var ap: Stat = attacker.stat_board.action_points
	var target := plan.target
	assert_eq(plan.ap_cost(), 0, "%s: no AP" % label)
	var seat := bs.build_launch_command(plan)
	assert_not_null(seat, "%s: launchable: %s" % [label, plan.validate()])
	if seat == null:
		return
	var host := LaunchAttackCommand.from_dict(seat.to_dict())
	host.local_plan = null
	assert_true(bs.prepare_launch_command(seat), "%s: the seat's plan prepares" % label)
	assert_true(bs.prepare_launch_command(host), "%s: the decoded plan prepares" % label)
	assert_eq(_keyless(host.record), _keyless(seat.record), "%s: one launch, one record" % label)
	for command: LaunchAttackCommand in [seat, host]:
		var path := "%s, %s" % [label, "seat" if command == seat else "host"]
		assert_eq(int(command.record.get(AttackRecord.KEY_AP, -1)), 0, "%s: the record carries no AP" % path)
		var ap_before: float = ap.current
		var count_before := attacker.volleys_at(target)
		@warning_ignore("redundant_await")
		assert_true(await bs.apply_launch_command(command), "%s: applies" % path)
		assert_eq(ap.current, ap_before, "%s: the entity pays no AP" % path)
		assert_eq(attacker.volleys_at(target) - count_before, volleys, "%s: volleys counted" % path)


## [param record] without its landing keys: they come off a process-wide
## counter, so two resolves of one launch differ in them and in nothing else.
func _keyless(record: Dictionary) -> Dictionary:
	var out := record.duplicate(true)
	out.erase(AttackRecord.KEY_HIT_STATUS_KEY)
	return out


func test_a_volley_counts_once_and_a_scout_action_never_on_both_paths() -> void:
	var ctx: Dictionary = await _build()
	await _assert_both_paths(ctx, _volley(ctx, ctx.nodes.near, {&"arrow": 1}), 1, "a volley")
	await _assert_both_paths(ctx, _seat_plan(ctx, ctx.nodes.near, {&"scout": 1}), 0, "a Scout action at a hostile")
	await _assert_both_paths(ctx, _seat_plan(ctx, ctx.nodes.target, {&"scout": 1}), 0, "a Scout action into fog")


func test_scouts_still_ride_an_ordinary_volley() -> void:
	var ctx: Dictionary = await _build()
	var near: SkillNode = ctx.nodes.near
	var plan := _volley(ctx, near, {&"arrow": 2, &"scout": 2})
	assert_eq(plan.validate(), [] as Array[String], "a mixed volley at a visible hostile is valid")
	var life := near.get_combat().get_current_hp()
	await _launch(ctx, plan)
	assert_eq(_scouted(near, ctx.attacker), 2.0, "each scout arrow lands its stack")
	assert_lt(near.get_combat().get_current_hp(), life, "beside the damage arrows")


# ── The cap and the elements never reach it ─────────────────────────────────

func test_a_target_that_took_its_volleys_is_still_a_scout_target() -> void:
	var ctx: Dictionary = await _build()
	var near: SkillNode = ctx.nodes.near
	var attacker: Entity = ctx.attacker
	var spent: Dictionary[SkillNode, int] = {near: int(attacker.stat_board.volleys_per_target.value)}
	attacker.restore_volleys_by_target(spent)
	assert_has(_volley(ctx, near, {&"scout": 1}).validate(), String(RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT),
			"fixture: no volley is left at the target")
	assert_eq(_seat_plan(ctx, near, {&"scout": 1}).validate(), [] as Array[String], "the cap never refuses a Scout action")


## Stacks held on the plan stay held: off the bill, off the wire, and no pool
## is asked or paid for them, on the machine that fires or on a peer's replay.
func test_held_stacks_are_never_billed_sent_or_paid() -> void:
	var ctx: Dictionary = await _build()
	var bs: BattleSystem = ctx.bs
	var attacker: Entity = ctx.attacker
	var def := StatRegistry.facet_def(&"ice", StatDef.Role.POOL)
	var pool := attacker.stat_board.get_stat(def.id) as PoolStat
	pool.deplete(pool.current)
	var plan := _seat_plan(ctx, ctx.nodes.target, {&"scout": 2})
	assert_true(plan.set_stacks(&"ice", 2), "fixture: the stacks are held")
	assert_eq(plan.validate(), [] as Array[String], "an empty pool refuses nothing")
	assert_true(plan.element_bill().is_empty(), "nothing is billed")
	assert_false(plan.to_dict(ctx.graph).has("ride"), "nothing rides the wire")
	assert_eq([plan.elements.ride_element, plan.elements.ride_points], [&"ice", 2], "the plan still holds them")
	pool.replenish(5.0)
	var command := bs.build_launch_command(plan)
	assert_true(bs.prepare_launch_command(command), "the launch is accepted")
	var replay := LaunchAttackCommand.from_dict(command.to_dict())
	assert_false(replay.computed_here, "fixture: the wire copy is a replay")
	@warning_ignore("redundant_await")
	assert_true(await bs.apply_launch_command(replay), "the replay applies")
	assert_eq(ElementPool.held(attacker, &"ice"), 5, "a peer pays no pool for a Scout action")
	assert_eq(attacker.volleys_at(ctx.nodes.target), 0, "and counts no volley")
	assert_eq(_scouted(ctx.nodes.target, attacker), 2.0, "and lands the stacks")


# ── Wire ────────────────────────────────────────────────────────────────────

func test_the_kind_rides_the_wire_and_its_absence_is_an_ordinary_volley() -> void:
	var ctx: Dictionary = await _build()
	var graph: Graph = ctx.graph
	var plan := _seat_plan(ctx, ctx.nodes.target, {&"scout": 2})
	plan.resolve_seed = 77
	var d := plan.to_dict(graph)
	assert_eq(int(d.get("mode", -1)), int(BattleSystem.AttackMode.RANGED), "the mode stays ranged")
	assert_eq(str(d.get(ScoutShotPlan.KEY_KIND, "")), ScoutShotPlan.KIND, "the kind is a fact on the wire")
	assert_false(d.has("ride"), "and no element rides it")
	var back := AttackPlanCodec.from_dict(d, graph)
	assert_true(back is ScoutShotPlan, "a round trip returns a Scout action")
	if back is ScoutShotPlan:
		var scout := back as ScoutShotPlan
		assert_eq(scout.target, ctx.nodes.target)
		assert_eq(scout.attacker, ctx.attacker)
		assert_eq(scout.resolve_seed, 77)
		assert_eq(scout.count_of(&"scout"), 2)
		assert_eq(scout.to_dict(graph), d, "and re-encodes to the same dictionary")
	var bare := d.duplicate(true)
	bare.erase(ScoutShotPlan.KEY_KIND)
	var volley := AttackPlanCodec.from_dict(bare, graph)
	assert_true(volley is RangedAttackPlan and not volley is ScoutShotPlan, "no key: an ordinary volley")
	var odd := d.duplicate(true)
	odd[ScoutShotPlan.KEY_KIND] = "no-such-kind"
	assert_null(AttackPlanCodec.from_dict(odd, graph), "an unknown kind is refused, never read as a volley")
	assert_engine_error_count(0)


# ── Roles ───────────────────────────────────────────────────────────────────

func test_every_seen_or_sensed_node_in_reach_reads_one_role() -> void:
	var ctx: Dictionary = await _build()
	var plan := BattleSystem.mint_scout_plan(ctx.attacker, ctx.vision)
	for id in ["mid", "ally", "near", "target", "fog"]:
		assert_eq(plan.get_node_role(ctx.nodes[id]), HighlightProvider.HighlightRole.IN_RANGE,
				"%s is a candidate like any other" % id)
	assert_eq(plan.get_node_role(ctx.nodes.dark), HighlightProvider.HighlightRole.NONE, "a dark node in reach reads nothing")
	assert_eq(plan.get_node_role(ctx.nodes.dcore), HighlightProvider.HighlightRole.NONE, "nor one out of reach")
	assert_eq(plan.get_node_role(ctx.nodes.leaf), HighlightProvider.HighlightRole.CASTER, "the firing leaf keeps its own role")
	for id in ["mid", "ally", "target", "fog"]:
		plan.set_target(ctx.nodes[id])
		assert_eq(plan.get_node_role(ctx.nodes[id]), HighlightProvider.HighlightRole.HOSTILE_TARGET,
				"%s as the target reads the one target role" % id)
		assert_eq(plan.get_node_role(ctx.nodes.leaf), HighlightProvider.HighlightRole.ORIGIN, "and the leaf will fire")
	assert_false(plan.counts_as_volley(), "a Scout action is no volley")
	assert_true(_volley(ctx, ctx.nodes.near, {}).counts_as_volley(), "a ranged volley is")


# ── The fade (characterization: already built) ──────────────────────────────

func test_stacks_on_a_never_owned_node_fade_one_per_world_turn() -> void:
	var ctx: Dictionary = await _build()
	var fog: SkillNode = ctx.nodes.fog
	var attacker: Entity = ctx.attacker
	await _launch(ctx, _seat_plan(ctx, fog, {&"scout": 3}), true)
	assert_eq(_scouted(fog, attacker), 3.0, "three arrows, three stacks")
	for e: Entity in [attacker, ctx.defender, ctx.friend]:
		e.resolve_turn_end()
	assert_eq(_scouted(fog, attacker), 3.0, "no entity's turn end ticks a row nobody owns")
	(ctx.tm as TurnManager).run_world_turn()
	assert_eq(_scouted(fog, attacker), 2.0, "one world turn, one stack")
	(ctx.tm as TurnManager).run_world_turn()
	assert_eq(_scouted(fog, attacker), 1.0, "and one more")


func test_stacks_on_an_owned_node_fade_at_its_owners_turn_end() -> void:
	var ctx: Dictionary = await _build()
	var target: SkillNode = ctx.nodes.target
	var attacker: Entity = ctx.attacker
	await _launch(ctx, _seat_plan(ctx, target, {&"scout": 3}), true)
	assert_eq(_scouted(target, attacker), 3.0, "three arrows, three stacks")
	attacker.resolve_turn_end()
	(ctx.friend as Entity).resolve_turn_end()
	assert_eq(_scouted(target, attacker), 3.0, "another entity's turn end leaves them")
	(ctx.defender as Entity).resolve_turn_end()
	assert_eq(_scouted(target, attacker), 2.0, "the owner's turn end drops one")


# ── The leaves exert ────────────────────────────────────────────────────────

func test_the_firing_leaves_exert_as_an_ordinary_volleys_do() -> void:
	var ctx: Dictionary = await _build()
	var scout := _resolve(_seat_plan(ctx, ctx.nodes.near, {&"scout": 3}))
	var volley := _resolve(_volley(ctx, ctx.nodes.near, {&"scout": 3}))
	assert_eq(_exerts(volley).size(), 1, "fixture: one leaf fires the volley")
	assert_eq(_exerts(scout).size(), _exerts(volley).size(), "one ExertInstance per leaf that fired")
	if _exerts(scout).size() == 1:
		assert_eq((_exerts(scout)[0] as HitInstance).target, ctx.nodes.leaf, "on the firing leaf")
