extends GutTest

## #954 — the ranged command-tray body is the Quiver's view: one notched
## volley bar (N / max, wave boundaries as notches, typed segments), a tall
## ammo card per owned type driven through its signals, base arrows filling
## the room or held at a count (the sticky fill toggle), sticky counts across
## target picks, and the reload row showing the projected yield. No kills text anywhere (owner: "TMI").
##
## Fixture (test_ranged_volley_composition's world): core `_mid`(200,0) with
## three reaching leaves around target T(450,0) — near (400,0), mid_leaf
## (450,150), far (450,-300); shots left 5/5, 5/5, 4/5 (far fired once);
## bins {arrow: 9, poison: 2} → max 11, notches 3, 6, 9. A second hostile
## target T2 sits at (500,0) for the sticky-count case.

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")
const _WATCHTOWER_SCENE := preload("res://skill_node/addons/defs/watchtower_addon.tscn")
const _ROSTER: AmmoTypeRoster = preload("res://attack/ammo/ammo_type_roster.tres")
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _BODY_SCENE := preload("res://ui/hud/command_tray/bodies/ranged_body.tscn")

const _POISON := &"poison"
const _ARROW := &"arrow"

var _world: TestWorld
var _graph: Graph
var _alloc: AllocationSystem
var _tm: TurnManager
var _battle: BattleSystem
var _ctl: PlayerInputController
var _attacker: Entity
var _hostile: Entity
var _mid: SkillNode
var _near: SkillNode
var _mid_leaf: SkillNode
var _far: SkillNode
var _target: SkillNode
var _target2: SkillNode
var _plan: RangedAttackPlan
var _body: RangedBody
var _base_range: float


## ADD_BASE, not SET: a Watchtower's own range bonus must still stack on top.
func _set_stat(node: SkillNode, id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = id
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = value
	node.add_local_modifier(m)


func _node(pos: Vector2) -> SkillNode:
	return _world.add_node(&"", pos)


func _leaf(pos: Vector2) -> SkillNode:
	var leaf := _node(pos)
	_graph.add_edge(leaf, _mid)
	return leaf


func _entity(faction: Resource) -> Entity:
	return _world.add_entity("", null, faction as Faction)


func before_each() -> void:
	_world = TestWorld.create(self)
	_graph = _world.graph
	_mid = _node(Vector2(200, 0))
	_near = _leaf(Vector2(400, 0))
	_mid_leaf = _leaf(Vector2(450, 150))
	_far = _leaf(Vector2(450, -300))
	_target = _node(Vector2(450, 0))
	_target2 = _node(Vector2(500, 0))
	_graph.add_edge(_target, _target2)

	_tm = autofree(TurnManager.new())
	add_child(_tm)
	_attacker = _entity(_PLAYER_FACTION)
	_hostile = _entity(_NPC_FACTION)
	await get_tree().process_frame

	_alloc = _world.allocator_with_turns(_tm)
	_attacker.core_location = _mid
	for n in [_mid, _near, _mid_leaf, _far]:
		_alloc.force_allocate(_attacker, n)
	_hostile.core_location = _target
	_alloc.force_allocate(_hostile, _target)
	_alloc.force_allocate(_hostile, _target2)
	for n in [_near, _mid_leaf, _far]:
		_set_stat(n, &"range", 1000.0)
		_set_stat(n, &"ranged_damage", 3.0)
	_base_range = float(_near.get_local_value(&"range"))
	_far.mark_shot_fired(1)
	_attacker.stat_board.arrows.add(_ARROW, 9)
	_attacker.stat_board.arrows.add(_POISON, 2)
	# Turn start captures the reload producer set (the three leaves ∪ core).
	_tm.start_turn(_attacker)
	_attacker.stat_board.action_points.restore_to_full()

	_battle = autofree(BattleSystem.new())
	_battle.turn_manager = _tm
	_battle.allocation_system = _alloc
	_battle.graph = _graph
	add_child(_battle)
	_ctl = _ArmingCtl.make(self, _graph, _alloc, _battle, _tm, _attacker)
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_plan = _ctl.armed_stack.attack_plan() as RangedAttackPlan

	_body = _BODY_SCENE.instantiate() as RangedBody
	add_child_autofree(_body)
	_body.bind(_attacker, _battle, _ctl)
	_plan.set_target(_target)


## The plan's list flattened to `{type: count}` — for asserts that pin the
## composition, not its order.
func _counts() -> Dictionary:
	var out := {}
	for entry in _plan.ammo:
		out[entry.type] = entry.count
	return out


func _per_leaf() -> int:
	return int(_attacker.stat_board.arrows_per_reload.get_value())


func _bar() -> VolleyBar:
	return _body.get_node("%VolleyBar") as VolleyBar


func _reload_button() -> Button:
	return _body.get_node("%ReloadButton") as Button


func _card(type_id: StringName) -> AmmoCard:
	for c in _body.cards():
		if c.type.id == type_id:
			return c
	return null


func test_bar_max_and_default_n_and_wave_notches() -> void:
	assert_eq(_body.max_n(), 11, "min(stock 11, shots 5+5+4)")
	assert_eq(_body.n(), 11, "N defaults to max, not kill-snapped")
	assert_eq(_bar().max_n, 11)
	assert_eq(_bar().n, 11)
	assert_eq(Array(_bar().notches), [3, 6, 9], "wave boundaries below max")
	assert_eq(_counts(), {_ARROW: 9, _POISON: 2}, "the body writes the explicit composition")


## N = max = stock (11) means every arrow fires, so the default already reads
## {arrow 9, poison 2}. Lowering a special the base bin cannot absorb turns
## fill off at the current base; with fill off the base count is the control
## (the bar moves it), and `M` turns fill back on.
func test_lowering_a_special_and_scrolling_the_bar_move_the_base() -> void:
	_body.set_special(_POISON, 1)
	assert_eq(_counts(), {_ARROW: 9, _POISON: 1}, "base is bin-capped at 9 → fill turns off at 9")
	assert_false(_body.fill())
	assert_eq(_body.n(), 10)
	_card(_POISON).set_requested.emit(_POISON, 2)
	assert_eq(_counts(), {_POISON: 2, _ARROW: 9}, "the poison bar raises poison; the held base stays")
	_body.reset_n_to_max()
	assert_true(_body.fill(), "M is fill on")
	assert_eq(_body.n(), 11)
	assert_eq(_counts(), {_POISON: 2, _ARROW: 9})
	_body.set_n(4)
	assert_eq(_counts(), {_POISON: 2, _ARROW: 2}, "N 4 with 2 poison → base held at 2")
	assert_eq(_body.n(), 4)
	_body.set_n(1)
	assert_eq(_body.n(), 2, "specials exceed N → N grows to fit")
	assert_eq(_counts(), {_POISON: 2})
	_body.reset_n_to_max()
	assert_eq(_counts(), {_POISON: 2, _ARROW: 9}, "max fires everything again")


func test_counts_and_fill_are_sticky_across_target_picks_and_clamp_to_bin() -> void:
	_body.set_special(_POISON, 2)
	_body.set_n(4)
	_plan.set_target(_target2)
	assert_false(_body.fill(), "a new target keeps fill off")
	assert_eq(_counts(), {_POISON: 2, _ARROW: 2}, "and the held base")
	_attacker.stat_board.arrows.take(_POISON, 1)
	_plan.set_target(_target)
	assert_eq(_counts(), {_POISON: 1, _ARROW: 2}, "clamped to the bin once it has 1")


func test_reload_row_shows_projected_yield_and_ap() -> void:
	var base := 4 * _per_leaf()  # three leaves + core, all level 1
	assert_eq(base, 8, "authored arrows_per_reload is 2 → +8")
	var expected := base + _starter_mint(_attacker)
	assert_eq(_reload_button().text, "⟳ Reload  +%d  −1 AP" % expected,
			"the base plus one flat arrow per starter Catalyst and element count")
	assert_false(_reload_button().disabled, "enabled with AP to spend — the stock Button look is not a disabled state")


func test_cards_show_stock_and_gain_per_owned_type() -> void:
	var arrow := _card(_ARROW)
	var poison := _card(_POISON)
	assert_not_null(arrow, "base card")
	assert_not_null(poison, "poison card")
	assert_eq(arrow.stock, 9)
	assert_eq(arrow.gain, 4 * _per_leaf())
	assert_eq(poison.stock, 2)
	assert_eq(poison.gain, int(_attacker.stat_board.facet(&"poison", StatDef.Role.COUNT).get_value()))
	assert_true(arrow.has_fill_toggle, "the base card carries the fill toggle")
	assert_false(poison.has_fill_toggle, "specials do not")


func test_hot_seat_rebind_swaps_the_roster() -> void:
	var other := _entity(_PLAYER_FACTION)
	other.stat_board.arrows.add(_ARROW, 3)
	_body.teardown()
	_body.bind(other, _battle, _ctl)
	var ids: Array = []
	for c in _body.cards():
		ids.append(c.type.id)
	assert_false(ids.has(_POISON), "the attacker's poison card is gone")
	assert_eq(ids, _stock_or_gain_ids(other), "the other player's quiver: base plus its starter gains")


func test_per_leaf_readout_reads_the_plan_not_the_board() -> void:
	var before := _body.leaf_readouts()
	assert_eq(before.size(), 3, "three reaching leaves")
	_near.add_child(_WATCHTOWER_SCENE.instantiate())
	_plan.state_changed.emit()
	var after := _body.leaf_readouts()
	var by_node := {}
	for r in after:
		by_node[r.node] = r
	assert_gt(float(by_node[_near].range), _base_range, "Watchtower extends near's range")
	assert_eq(float(by_node[_far].range), _base_range, "and not far's")
	assert_eq(float(by_node[_mid_leaf].range), _base_range, "nor mid_leaf's")
	assert_eq(int(by_node[_near].shots), 4, "near fires 4 of 11 (waves 0..3)")


func test_no_kill_readout_exists() -> void:
	for label in _body.find_children("*", "Label", true, false):
		var t := (label as Label).text.to_lower()
		assert_false(t.contains("kill"), "no kills text in the body: '%s'" % t)


## The body must fit the tray slot by construction (the #753 lesson): two
## cards, a bar and three buttons stay inside the magic body's budget.
func test_body_stays_inside_the_tray_budget() -> void:
	_body.size = Vector2(930.0, _body.get_combined_minimum_size().y)
	await get_tree().process_frame
	await get_tree().process_frame
	var min_size := _body.get_combined_minimum_size()
	gut.p("ranged body min size = %s" % min_size)
	assert_lt(min_size.x, 891.0, "min width inside the tray slot")
	assert_lt(min_size.y, 231.0, "min height inside the tray budget")


## An override over an earlier SET needs a higher [param priority]: an
## equal-priority SET conflict is an authoring error (ADR 0043).
func _set_local(node: SkillNode, id: StringName, value: float, priority := 0) -> void:
	var m := StatModifier.new()
	m.stat_id = id
	m.operation = StatModifier.Operation.SET
	m.value = value
	m.priority = priority
	node.add_local_modifier(m)


## A viewer fog in which `_target` is sensed and not seen: the plan that reads
## it aims a scout shot.
func _sensed_vision() -> VisionSystem:
	_graph.add_edge(_near, _target)
	for n in [_mid, _near, _mid_leaf, _far]:
		_set_local(n, &"vision_range", 10.0)
		_set_local(n, &"sensor_range", 0.0)
	_set_local(_near, &"sensor_range", 1.0, 1)
	var vision := VisionSystem.new()
	vision.graph = _graph
	vision.viewers = [_attacker]
	add_child_autofree(vision)
	await get_tree().process_frame
	vision._recompute()
	assert_true(vision.is_sensed(_target) and not vision.is_visible(_target), "fixture: target is sensed-only")
	return vision


## #1036: at a sensed-only target only scouts fly, so the composer reads every
## other bin as empty — the default composition is all the scouts in stock and
## validates, rather than opening on the mix error.
func test_a_sensed_target_composes_scouts_only() -> void:
	_attacker.stat_board.arrows.add(&"scout", 2)
	var vision: VisionSystem = await _sensed_vision()
	_body.set_special(_POISON, 1)
	assert_false(_body.fill(), "fixture: lowering poison past the base bin turns fill off")
	assert_true(_counts().has(_POISON) and _counts().has(_ARROW), "control: without the viewer fog poison and base fire")
	_plan.viewer_vision = vision
	_plan.reset()
	_plan.set_target(_target)
	assert_true(_plan.is_scout_shot(), "fixture: the plan sees a scout shot")
	assert_eq(_counts(), {&"scout": 2}, "scouts only, poison and base forced to 0")
	assert_eq(_plan.validate(), [] as Array[String], "the default composition validates")
	_card(_POISON).set_requested.emit(_POISON, 1)
	assert_eq(_counts(), {&"scout": 2}, "a poison step is clamped back to 0 into fog")


## The counts are the entity's [VolleyPreference], not the body's: a tray tab
## switch rebuilds the body, a launch or turn end re-arms a fresh plan, and the
## same entity's special counts are still there.
func test_special_counts_survive_a_rebuild_and_a_fresh_plan() -> void:
	_body.set_special(_POISON, 1)
	_body.teardown()
	_body.free()
	_ctl.arm_attack(BattleSystem.AttackMode.NONE)
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_plan = _ctl.armed_stack.attack_plan() as RangedAttackPlan
	_body = _BODY_SCENE.instantiate() as RangedBody
	add_child_autofree(_body)
	_body.bind(_attacker, _battle, _ctl)
	_plan.set_target(_target2)
	_body.set_n(4)
	assert_eq(_counts(), {_POISON: 1, _ARROW: 3}, "the rebuilt body composes the kept count")
	assert_eq(_ctl.armed_stack.memory_for(_attacker).ranged.special_counts.get(_POISON, 0), 1,
			"held on the entity's seat memory")


func test_the_composed_list_follows_the_preference_order_else_the_roster() -> void:
	_attacker.stat_board.arrows.add(&"curse", 1)
	_attacker.stat_board.arrows.add(&"sunder", 1)
	var pref: VolleyPreference = _ctl.armed_stack.memory_for(_attacker).ranged
	pref.order = [&"curse", &"sunder"] as Array[StringName]
	_body.set_special(&"sunder", 1)
	_body.set_special(&"curse", 1)
	assert_eq(_plan.types().slice(0, 2), [&"curse", &"sunder"] as Array[StringName],
			"card order is firing order")
	pref.order = [] as Array[StringName]
	_body.set_n(4)
	assert_eq(_plan.types(), [&"sunder", &"curse", _ARROW] as Array[StringName],
			"an empty preference falls back to the roster's authored order")


func test_a_bin_clamp_never_writes_back_into_the_preference() -> void:
	_body.set_special(_POISON, 5)
	assert_eq(_plan.count_of(_POISON), 2, "the plan holds the bin-clamped count")
	assert_eq(_ctl.armed_stack.memory_for(_attacker).ranged.special_counts.get(_POISON, 0), 5,
			"the preference keeps what the player chose")


func test_the_bar_segments_follow_the_plan_list_order() -> void:
	_ctl.armed_stack.memory_for(_attacker).ranged.order = [_ARROW, _POISON] as Array[StringName]
	_body.set_special(_POISON, 2)
	var seg_ids: Array[StringName] = []
	for s in _bar().segments:
		seg_ids.append(s.type_id)
	assert_eq(_plan.types(), [_ARROW, _POISON] as Array[StringName], "control: the plan lists arrows first")
	assert_eq(seg_ids, _plan.types(), "the bar reads in firing order")


# --- #1515: fill toggle, count label, card set, capacity hint ---------------

## Acceptance 1, on this fixture's max (14 shots): fill ON gives base the
## room; fill OFF and a bar scroll −1 moves base only; a new target keeps
## fill OFF and the base, clamped to stock.
func test_fill_on_fills_the_room_and_fill_off_holds_the_base_across_targets() -> void:
	_attacker.stat_board.arrows.add(_ARROW, 20)
	_attacker.stat_board.arrows.add(_POISON, 1)
	_attacker.stat_board.arrows.add(&"curse", 2)
	_body.set_special(_POISON, 3)
	_body.set_special(&"curse", 2)
	var cap := _body.max_n()
	assert_eq(cap, 14, "fixture: shots 5+5+4 bound max")
	assert_true(_body.fill())
	assert_eq(_plan.count_of(_ARROW), cap - 5, "fill on: base = remaining room")
	_card(_ARROW).fill_toggled.emit(false)
	assert_false(_body.fill(), "the base card's toggle turns fill off")
	_bar().step_requested.emit(-1, false)
	assert_eq(_plan.count_of(_ARROW), cap - 6, "scroll −1 moves the base")
	var held_pref: VolleyPreference = _ctl.armed_stack.memory_for(_attacker).ranged
	assert_false(held_pref.special_counts.has(_ARROW), "the held base never lives in the specials table")
	assert_eq(_plan.count_of(_POISON), 3, "specials unchanged")
	assert_eq(_plan.count_of(&"curse"), 2, "specials unchanged")
	_plan.set_target(_target2)
	assert_false(_body.fill(), "a new target keeps fill off")
	assert_eq(_plan.count_of(_ARROW), cap - 6, "and the base")
	_attacker.stat_board.arrows.take(_ARROW, _attacker.stat_board.arrows.stock_of(_ARROW) - 5)
	assert_eq(_plan.count_of(_ARROW), 5, "clamped to stock")


## Acceptance 2.
func test_dragging_the_base_bar_turns_fill_off() -> void:
	assert_true(_body.fill())
	_card(_ARROW).set_requested.emit(_ARROW, 5)
	assert_false(_body.fill(), "a base bar drag turns fill off")
	assert_eq(_plan.count_of(_ARROW), 5)


## Acceptance 3: left = min(stock, room), right = 0.
func test_count_label_all_and_none() -> void:
	_attacker.stat_board.arrows.add(_ARROW, 20)
	_body.set_special(_POISON, 2)
	_body.set_n(4)
	assert_eq(_counts(), {_POISON: 2, _ARROW: 2}, "fixture")
	_card(_ARROW).all_requested.emit(_ARROW)
	assert_eq(_plan.count_of(_ARROW), _body.max_n() - 2, "all = the room past the specials, under stock 29")
	_card(_POISON).none_requested.emit(_POISON)
	assert_eq(_plan.count_of(_POISON), 0, "none")
	_card(_POISON).all_requested.emit(_POISON)
	assert_eq(_plan.count_of(_POISON), 2, "all = the bin when the room is larger")
	_card(_ARROW).none_requested.emit(_ARROW)
	assert_eq(_plan.count_of(_ARROW), 0, "none on base")
	assert_false(_body.fill())


## The card set [param entity]'s body should show: stock or gain, the base
## card always, in roster order.
func _stock_or_gain_ids(entity: Entity) -> Array:
	var quiver := entity.stat_board.arrows
	var yields: Dictionary = entity.reload_yield()
	var out: Array = []
	for t in _ROSTER.sorted():
		if t.id == _ARROW or quiver.stock_of(t.id) > 0 or int(yields.get(t.id, 0)) > 0:
			out.append(t.id)
	return out


## The counts that mint one flat arrow per reload: Catalyst and each element.
func _starter_count_ids() -> Array[StringName]:
	var out: Array[StringName] = [&"catalyst_aspect"]
	for element in ElementRoster.shared().elements:
		out.append(element.stat.id)
	return out


func _starter_mint(entity: Entity) -> int:
	var total := 0
	for id in _starter_count_ids():
		total += floori(entity.stat_board.get_value(id))
	return total


## Acceptance 4: a card per type with stock or gain; the base card always.
func test_cards_exist_for_stock_or_gain_and_the_base_card_always() -> void:
	var quiver := _attacker.stat_board.arrows
	quiver.take(_ARROW, quiver.stock_of(_ARROW))
	quiver.take(_POISON, quiver.stock_of(_POISON))
	quiver.add(&"curse", 1)
	var expected := _stock_or_gain_ids(_attacker)
	var ids: Array = []
	for c in _body.cards():
		ids.append(c.type.id)
	assert_true(ids.has(&"curse"), "a stocked special")
	assert_eq(ids, expected, "exactly stock-or-gain, the base card always, in card (roster) order")


## Acceptance 5: a gentle hint while under max, hidden at max.
func test_capacity_hint_shows_only_below_max() -> void:
	var hint := _body.get_node("%CapacityHint") as Label
	assert_eq(_body.n(), _body.max_n(), "fixture: at max")
	assert_false(hint.visible, "hidden at max")
	_body.set_n(4)
	assert_true(hint.visible, "shown below max")
	_body.reset_n_to_max()
	assert_false(hint.visible, "hidden again at max")


func _hint() -> Label:
	return _body.get_node("%Hint") as Label


func _capacity_hint() -> Label:
	return _body.get_node("%CapacityHint") as Label


func _launch_button() -> LaunchAttackButton:
	return _body.get_node("%LaunchButton") as LaunchAttackButton


## `_target` has taken its volleys and is aimed again: the restore moves no
## plan state, so the re-aim is what repaints the tray.
func _spend_target() -> void:
	var limit := int(_attacker.stat_board.volleys_per_target.value)
	assert_gt(limit, 0, "sanity: the cap allows a volley")
	var counts: Dictionary[SkillNode, int] = {_target: limit}
	_attacker.restore_volleys_by_target(counts)
	_plan.set_target(_target2)
	_plan.set_target(_target)
	assert_has(_plan.validate(), RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT, "sanity: the plan refuses")


func test_a_spent_target_says_why() -> void:
	assert_true(_launch_button().enabled, "fixture: a fresh target launches")
	assert_false(_hint().visible, "fixture: no line for a fresh target")
	_spend_target()
	assert_false(_launch_button().enabled, "the launch is refused")
	assert_true(_hint().visible, "the reason shows")
	assert_eq(_hint().text, String(RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT), "in the refusal's own words")
	assert_eq(_body.n(), _body.max_n(), "sanity: at max")
	assert_false(_capacity_hint().visible, "no room line at max")
	_body.set_n(_body.max_n() - 1)
	assert_lt(_body.n(), _body.max_n(), "sanity: below max")
	assert_false(_capacity_hint().visible, "nor below max")
	assert_true(_hint().visible, "the reason stays through a recompose")


func test_a_fresh_target_beside_a_spent_one_shows_no_reason() -> void:
	_spend_target()
	assert_true(_hint().visible, "the spent target's reason shows")
	_plan.set_target(_target2)
	assert_false(_hint().visible, "a fresh target has no reason to show")
	assert_true(_launch_button().enabled, "and launches")
	assert_false(_capacity_hint().visible, "no room line at max")
	_body.set_n(_body.max_n() - 1)
	assert_true(_capacity_hint().visible, "the room line is back below max")


func test_the_prompt_comes_back_once_no_target_is_aimed() -> void:
	var prompt := _hint().text
	var reason := String(RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT)
	assert_ne(prompt, "", "sanity: the scene authors a prompt")
	assert_ne(prompt, reason, "sanity: the two lines differ")
	_spend_target()
	assert_eq(_hint().text, reason, "the reason took the prompt's line")
	_plan.reset()
	assert_true(_hint().visible, "the prompt shows with no target")
	assert_eq(_hint().text, prompt, "and reads as authored")


## Every refusal takes the line, not the spent target's alone.
func test_an_empty_quiver_says_why() -> void:
	_attacker.stat_board.arrows.take(_ARROW, 9)
	_attacker.stat_board.arrows.take(_POISON, 2)
	var errors := _plan.validate()
	assert_has(errors, RangedAttackPlan.ERR_NO_AMMO, "sanity: the plan refuses")
	assert_true(_hint().visible, "the refusal shows")
	assert_eq(_hint().text, errors[0], "in the plan's own words, its first")
	assert_false(_capacity_hint().visible, "and takes the room line's place")
	assert_false(_launch_button().enabled, "nothing launches")


## The launch gate's own refusal: the plan has no objection, the seat no AP.
func test_a_volley_the_seat_cannot_afford_says_why() -> void:
	_attacker.stat_board.arrows.add(&"scout", 2)
	var vision: VisionSystem = await _sensed_vision()
	_plan.viewer_vision = vision
	_plan.reset()
	_plan.set_target(_target)
	assert_eq(_plan.validate(), [] as Array[String], "fixture: the plan itself has no objection")
	assert_gt(_plan.ap_cost(), 0, "fixture: this volley costs AP")
	assert_false(_hint().visible, "affordable: no reason")
	var ap: PoolStat = _attacker.stat_board.action_points
	ap.deplete(ap.current)
	_plan.state_changed.emit()
	assert_false(_ctl.can_afford(_plan), "fixture: the seat cannot pay")
	assert_true(_hint().visible, "the reason shows")
	assert_eq(_hint().text, "Not enough AP")
	assert_false(_launch_button().enabled, "nothing launches")


## The commit counts a volley against its target before the arrows land: the
## line holds while it flies and speaks once control is back.
func test_the_line_holds_while_a_volley_flies() -> void:
	_battle.is_launching = true
	_spend_target()
	assert_false(_hint().visible, "mid-flight the line is as it stood")
	_battle.is_launching = false
	_plan.state_changed.emit()
	assert_true(_hint().visible, "control back: the reason shows")
	assert_eq(_hint().text, String(RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT))


## The reason is the info row's longest line; it must fit the tray slot too.
func test_the_reason_stays_inside_the_tray_budget() -> void:
	_spend_target()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(_hint().visible, "precondition: the reason is on the row being measured")
	assert_lt(_body.get_combined_minimum_size().x, 891.0, "min width inside the tray slot")


## The leaf line grows a term per reaching leaf: its label bounds it, so it
## asks no more width at thirteen leaves than at three. Measured on the label:
## the body's authored floor would hide a growth below it.
func test_many_leaves_stay_inside_the_tray_budget() -> void:
	var leaves := _body.get_node("%LeavesLabel") as Label
	await get_tree().process_frame
	await get_tree().process_frame
	var at_three := leaves.get_combined_minimum_size().x
	for i in 10:
		var leaf := _leaf(Vector2(300.0 + 20.0 * i, 200.0))
		_alloc.force_allocate(_attacker, leaf)
		_set_stat(leaf, &"range", 1000.0)
	_plan.reset()
	_plan.set_target(_target)
	assert_eq(_body.leaf_readouts().size(), 13, "fixture: thirteen leaves reach")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(leaves.get_combined_minimum_size().x, at_three, "the leaf count moves no minimum")
	assert_lt(_body.get_combined_minimum_size().x, 891.0, "min width inside the tray slot")


## Four stocked cards and no gain-only ones: the starter counts would add a
## card per Catalyst and element arrow that the plan never fires.
func _four_types() -> void:
	for id in _starter_count_ids():
		_attacker.stat_board.get_stat(id).base_value = 0.0
	_attacker.stat_board.arrows.add(&"curse", 1)
	_attacker.stat_board.arrows.add(&"sunder", 1)
	_body.set_special(&"sunder", 1)
	_body.set_special(&"curse", 1)
	_body.set_special(_POISON, 1)


func _card_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for c in _body.cards():
		out.append(c.type.id)
	return out


## #1516 acceptance 1: dragging card 3 to slot 1 commits that permutation,
## and the plan's list follows it (the base card moves like any other).
func test_dragging_card_three_to_slot_one_reorders_the_plan() -> void:
	_four_types()
	var row := _body.get_node_or_null("%Roster") as ReorderRow
	assert_not_null(row, "the roster is a ReorderRow")
	if row == null:
		return
	await get_tree().process_frame
	var before := _card_ids()
	assert_eq(before.size(), 4, "four cards")
	var expected: Array[StringName] = [before[2], before[0], before[1], before[3]]
	watch_signals(row)
	var third := row.items()[2]
	row.begin_drag(third, third.position.x + 5.0)
	row.drag_to(-20.0 + 5.0)
	row.end_drag()
	assert_signal_emitted_with_parameters(row, "order_changed", [expected])
	assert_eq(_card_ids(), expected, "the cards read in the new order")
	assert_eq(_ctl.armed_stack.memory_for(_attacker).ranged.order, expected, "the preference holds it")
	assert_eq(_plan.types(), expected, "the plan fires in card order")


## #1516 acceptance 2: restore-default empties the preference and the plan is
## back in roster order.
func test_restore_default_order_empties_the_preference() -> void:
	_four_types()
	var pref: VolleyPreference = _ctl.armed_stack.memory_for(_attacker).ranged
	pref.order = [_ARROW, _POISON, &"curse", &"sunder"] as Array[StringName]
	_body.set_n(_body.max_n())
	assert_eq(_plan.types()[0], _ARROW, "control: the custom order applies")
	var button := _body.get_node_or_null("%DefaultOrderButton") as Button
	assert_not_null(button, "a restore-default button")
	if button == null:
		return
	button.pressed.emit()
	assert_eq(pref.order, [] as Array[StringName], "restore writes an empty order")
	var roster: Array[StringName] = []
	for t in _ROSTER.sorted():
		if _plan.types().has(t.id):
			roster.append(t.id)
	assert_eq(_plan.types(), roster, "the plan is back in roster order")
	assert_eq(_card_ids(), roster, "and so are the cards")


# --- #1517 arrow flights ------------------------------------------------------

func _flights() -> ArrowFlightLayer:
	return _body.get_node("%ArrowFlightLayer") as ArrowFlightLayer


func _requested(type_id: StringName, kind: StringName) -> int:
	return _flights().requested.filter(func(r: Dictionary) -> bool: return r.type == type_id and r.kind == kind).size()


func test_raising_a_special_flies_arrows_up_and_the_plan_is_final_at_once() -> void:
	_attacker.stat_board.arrows.add(_POISON, 3)
	_body.set_special(_POISON, 2)
	_flights().requested.clear()
	_body.set_special(_POISON, 5)
	assert_eq(_counts()[_POISON], 5, "the plan list is the target before any flight lands")
	assert_gt(_flights().in_flight(), 0, "flights are still in the air")
	assert_eq(_requested(_POISON, ArrowFlightLayer.TO_BAR), 3)
	_flights().requested.clear()
	_body.set_special(_POISON, 2)
	assert_eq(_counts()[_POISON], 2)
	assert_eq(_requested(_POISON, ArrowFlightLayer.TO_PILE), 3)


func test_a_stock_gain_flies_onto_its_card_capped() -> void:
	_flights().requested.clear()
	_attacker.stat_board.arrows.add(_POISON, 3)
	assert_eq(_requested(_POISON, ArrowFlightLayer.RELOAD), 3)
	_flights().requested.clear()
	_attacker.stat_board.arrows.add(_POISON, 300)
	assert_eq(_requested(_POISON, ArrowFlightLayer.RELOAD), _flights().max_flights_per_change)


func test_a_rebind_flies_nothing() -> void:
	_body.teardown()
	_plan.ammo = [] as Array[Dictionary]
	_flights().requested.clear()
	_body.bind(_attacker, _battle, _ctl)
	assert_false(_plan.ammo.is_empty(), "the rebind recomposed the list")
	assert_eq(_flights().requested.size(), 0, "no reload, no pile→bar flights from unlaid cards")


## The first refresh after a launch recomposes against the spent quiver: the
## arrows that left must not fly back to the piles.
func test_the_refresh_after_a_launch_flies_nothing_back() -> void:
	var fired := _plan.ammo.duplicate()
	_battle.is_launching = true
	_attacker.stat_board.arrows.take(_ARROW, 4)
	# The plan still lists the volley that fired when control resumes.
	_plan.ammo = fired
	_battle.is_launching = false
	_flights().requested.clear()
	_body.set_fill(true)
	assert_eq(_counts()[_ARROW], 5, "the plan shrank to the spent bin")
	assert_eq(_flights().requested.size(), 0)
	_attacker.stat_board.arrows.take(_ARROW, 1)
	assert_eq(_requested(_ARROW, ArrowFlightLayer.TO_PILE), 1, "outside a launch a shrink flies again")


## #1810 acceptance 4: stocked element bins get one card each, placed by the
## type's authored `order` like any card, and reorder through the row.
func test_element_arrows_get_a_card_each_and_reorder_like_any_card() -> void:
	var elements: Array[StringName] = [&"fire", &"ice", &"lightning"]
	for id in elements:
		assert_not_null(_ROSTER.by_id(id), "%s arrow registered" % id)
		_attacker.stat_board.arrows.add(id, 1)
	for id in elements:
		_body.set_special(id, 1)
	await get_tree().process_frame
	var expected: Array[StringName] = []
	for t in _ROSTER.sorted():
		if _attacker.stat_board.arrows.stock_of(t.id) > 0 or t.id == _ARROW \
				or int(_attacker.reload_yield().get(t.id, 0)) > 0:
			expected.append(t.id)
	var before := _card_ids()
	assert_eq(before, expected, "one card per stocked type, in authored order")
	for id in elements:
		assert_true(before.has(id), "%s has a card" % id)
	var row := _body.get_node_or_null("%Roster") as ReorderRow
	assert_not_null(row)
	if row == null or before.size() < 3:
		return
	var moved: Array[StringName] = [before[2]]
	for i in before.size():
		if i != 2:
			moved.append(before[i])
	watch_signals(row)
	var third := row.items()[2]
	row.begin_drag(third, third.position.x + 5.0)
	row.drag_to(-20.0 + 5.0)
	row.end_drag()
	assert_signal_emitted_with_parameters(row, "order_changed", [moved])
	assert_eq(_ctl.armed_stack.memory_for(_attacker).ranged.order, moved, "the preference holds it")
