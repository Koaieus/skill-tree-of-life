extends GutTest

## The melee tray's pool readout: per element the armed swing draws on, the
## points it holds back (reach plus addons) and what the pool keeps; the reason
## an unpayable blade is refused; and an element addon card's price in pool
## points. Driven through the plan's own verbs and the real launch.
##
## Board (all the attacker's, core = Pivot): Pivot – B1 =G1= B2 – B3, so a G1
## fuse strands B2 and B3.

const _CATALOG := preload("res://attack/melee/temp_upgrade_catalog.tres")
const _MELEE_BODY := preload("res://ui/hud/command_tray/bodies/melee_body.tscn")
const _HEAT := preload("res://skill_node/addons/defs/heat_addon.tscn")
const _MAX_TRAY_WIDTH := 890.0
const _SPACING := 150.0

var _bs: BattleSystem
var _ctl: PlayerInputController
var _attacker: Entity
var _pivot: SkillNode
var _members: Array[SkillNode] = []
var _gate: Gate
var _body: MeleeBody


func before_each() -> void:
	var world := TestWorld.create(self)
	var graph := world.graph
	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)
	var alloc := world.allocator_with_turns(tm)
	_bs = autofree(BattleSystem.new())
	FastPresentation.on_battle_system(_bs)
	_bs.temp_upgrade_catalog = _CATALOG
	_bs.spell_catalog = TestSpells.CATALOG
	_bs.graph = graph
	_bs.allocation_system = alloc
	_bs.turn_manager = tm
	_bs.instant_mutation = true
	add_child(_bs)

	_attacker = world.add_entity("Player")
	_attacker.turns_taken = 1
	_attacker.stat_board.blade_size.base_value = 8.0
	_attacker.stat_board.action_points.base_value = 4.0
	_attacker.stat_board.action_points.current = 4.0
	tm.start_turn(_attacker)

	_pivot = world.add_node(&"Pivot", Vector2.ZERO)
	_members = []
	for i in 3:
		_members.append(world.add_node(StringName("B%d" % (i + 1)),
				Vector2(_SPACING * (i + 1), 0.0)))
	graph.add_edge(_pivot, _members[0])
	_gate = graph.add_gate(_members[0], _members[1], true)
	graph.add_edge(_members[1], _members[2])
	await get_tree().process_frame
	await get_tree().physics_frame
	alloc.force_allocate(_attacker, _pivot)
	for m in _members:
		alloc.force_allocate(_attacker, m)
	_attacker.core_location = _pivot

	_ctl = PlayerInputController.new()
	_ctl.graph = graph
	_ctl.allocation_system = alloc
	_ctl.battle_system = _bs
	_ctl.turn_manager = tm
	_ctl.player = _attacker
	add_child_autofree(_ctl)

	_ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	_body = _MELEE_BODY.instantiate() as MeleeBody
	add_child_autofree(_body)
	_body.bind(_attacker, _bs, _ctl)
	_ctl.temp_quickbar().swap(0, _HEAT)


## Make the attacker's [param element] pool hold exactly [param points].
func _fund(element: StringName, points: int) -> void:
	var pool := _attacker.stat_board.get_stat(
			StatRegistry.facet_def(element, StatDef.Role.POOL).id) as PoolStat
	pool.deplete(pool.current)
	pool.replenish(float(points))
	assert_eq(ElementPool.held(_attacker, element), points, "fixture: %s points" % element)


func _plan() -> MeleeAttackPlan:
	return _ctl.armed_stack.attack_plan() as MeleeAttackPlan


## The whole chain picked by clicks: a card arms only once the blade level is up.
func _blade() -> MeleeAttackPlan:
	_ctl.route_left_click(_pivot)
	for m in _members:
		_ctl.route_left_click(m)
	var plan := _plan()
	assert_eq(plan.blade_nodes.size(), 3, "fixture: the whole chain is the blade")
	return plan


## The tray's pool lines as printed; empty while the strip is hidden.
func _lines() -> Array[String]:
	var out: Array[String] = []
	var box := _body.get_node_or_null(^"%PoolLines") as Control
	assert_not_null(box, "melee_body.tscn carries %PoolLines")
	if box == null or not box.visible:
		return out
	for child in box.get_children():
		out.append((child as CrucibleReadoutLine).main_text())
	return out


## The refusal shown, "" while hidden.
func _reason() -> String:
	var label := _body.get_node_or_null(^"%Reason") as Label
	assert_not_null(label, "melee_body.tscn carries %Reason")
	return label.text if label != null and label.visible else ""


func _heat_card() -> TempUpgradeButton:
	var card := _body.get_node(^"%Quickbar").get_child(0) as TempUpgradeButton
	assert_not_null(card, "fixture: Heat is on slot 1")
	return card


# ── The readout ──────────────────────────────────────────────────────────────

func test_a_swing_that_draws_on_no_pool_shows_no_line() -> void:
	_fund(&"fire", 3)
	_blade()
	assert_eq(_lines(), [] as Array[String])


func test_the_lines_follow_a_reach_an_addon_and_a_reset_without_a_frame() -> void:
	_fund(&"fire", 5)
	_fund(&"lightning", 3)
	var plan := _blade()
	plan.set_reach(&"fire", 2)
	assert_eq(_lines(), ["Fire: 2 points held back, 3 left in the pool"] as Array[String],
			"a reach pick")
	assert_true(plan.toggle_temp_upgrade(_members[0], _HEAT), "fixture: Heat goes on")
	assert_eq(_lines(), ["Fire: 3 points held back, 2 left in the pool"] as Array[String],
			"an addon adds to the reach's points")
	plan.set_reach(&"lightning", 1)
	assert_eq(_lines().size(), 2, "one line per element drawn on")
	assert_has(_lines(), "Lightning: 1 point held back, 2 left in the pool")
	assert_has(_lines(), "Fire: 1 point held back, 4 left in the pool")
	plan.toggle_temp_upgrade(_members[0], _HEAT)
	assert_eq(_lines().size(), 1, "the refund gives the Fire point back")
	plan.reset()
	assert_eq(_lines(), [] as Array[String], "a reset")


func test_an_unpayable_reach_says_why_the_blade_is_gone() -> void:
	_fund(&"fire", 1)
	var plan := _blade()
	assert_eq(_reason(), "", "a payable blade says nothing")
	plan.set_reach(&"fire", 3)
	assert_eq(_lines(), ["Fire: 3 points held back, 2 short"] as Array[String])
	assert_eq(_reason(), "\n".join(plan.validate()), "the plan's own reason, verbatim")
	assert_ne(_reason(), "")
	plan.set_reach(&"fire", 1)
	assert_eq(_reason(), "", "payable again")


func test_a_plan_with_no_blade_yet_gives_no_reason() -> void:
	_fund(&"fire", 0)
	_plan().set_pivot(_pivot)
	_plan().set_reach(&"fire", 1)
	assert_eq(_reason(), "", "the hint already says what to pick")


func test_the_tray_stays_bounded_with_every_line_and_a_reason_up() -> void:
	_fund(&"lightning", 0)
	var plan := _blade()
	plan.toggle_temp_upgrade(_members[0], _HEAT)
	plan.set_reach(&"lightning", 10)
	assert_ne(_reason(), "", "fixture: a reason is up")
	await get_tree().process_frame
	assert_lte(_body.get_combined_minimum_size().x, _MAX_TRAY_WIDTH)


# ── The card's price ─────────────────────────────────────────────────────────

func test_a_heat_card_is_priced_in_fire_pool_points() -> void:
	_fund(&"fire", 2)
	_blade()
	var card := _heat_card()
	var fire := ElementRoster.shared().by_id(&"fire").identity
	var badge: PriceBadge = card.price_badges().back()
	assert_eq(badge.count_text(), "1")
	assert_eq(badge.icon, fire.icon, "the badge wears Fire's glyph")
	assert_eq(badge.tint, fire.tint, "and Fire's hue")
	assert_string_contains(card.tooltip_text, "1 Fire pool point")


func test_a_heat_card_is_disabled_once_the_pool_is_all_held_back() -> void:
	_fund(&"fire", 2)
	var plan := _blade()
	assert_eq(_heat_card().state, TempUpgradeButton.State.AVAILABLE, "2 free")
	plan.toggle_temp_upgrade(_members[0], _HEAT)
	assert_eq(_heat_card().state, TempUpgradeButton.State.AVAILABLE, "1 free beside an addon")
	plan.set_reach(&"fire", 1)
	assert_eq(_heat_card().state, TempUpgradeButton.State.UNAFFORDABLE,
			"reach and addon hold the whole pool")


# ── Mid-swing ────────────────────────────────────────────────────────────────

func test_a_paid_launch_keeps_the_stranded_chip_and_holds_nothing_back() -> void:
	_fund(&"fire", 1)
	var plan := _blade()
	plan.set_reach(&"fire", 1)
	var scrubber := _body.get_node(^"%FuseScrubber") as FuseScrubber
	scrubber.drag(_gate, 0.5)
	assert_eq(scrubber.stranded_count(), 2, "fixture: the fuse strands B2 and B3")

	var seen: Array = []
	_bs.attack_committed.connect(func(_outcome: AttackOutcome, _by: Entity) -> void:
		_ctl.player_can_act_changed.emit(false)
		seen.append([plan.is_valid(), scrubber.stranded_count(), _lines(), _reason()]))
	_bs.launch_attack(plan)
	await wait_until(func() -> bool: return not _bs.is_launching, 5.0)
	assert_eq(seen.size(), 1, "fixture: the swing committed")
	if seen.is_empty():
		return
	assert_false(seen[0][0], "fixture: the payment left the pool under the bill")
	assert_eq(seen[0][1], 2, "the launched swing still strands them")
	assert_eq(seen[0][2], [] as Array[String], "paid points are no longer held back")
	assert_eq(seen[0][3], "", "a swing in flight is not refused")
	assert_eq(scrubber.stranded_count(), 0, "the next blade starts clean")
