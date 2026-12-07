extends GutTest

## Per-node combat [HealthBar] visibility (skill_node/health_bar.gd). The bar
## hides via a `modulate.a` fade, not `visible` — so its show/hide correctness
## is entirely in the fade tween's bookkeeping.
##
## Regression for #147: force-deallocating a node (islanding cascade / death)
## synchronously resets its combat HP to 0 (`_reset_combat_health`), which fires
## `current_changed` and starts a fade-IN — while the bar's own `owner_changed`
## handler is CONNECT_DEFERRED and rebinds to null a frame later. The old
## `_fade_to` guard compared the *momentary* alpha (still 0.0 that frame) to its
## target and early-returned, orphaning the fade-in tween, which then drove the
## empty bar to full opacity and left it stuck until a hover re-triggered a fade.

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _BOARD := preload("res://entity/default_entity_board.tres")

var _graph: Graph
var _alloc: AllocationSystem
var _entity: Entity
var _node: SkillNode
var _bar: HealthBar


func before_each() -> void:
	_graph = TestWorld.create(self, "TestGraph").graph

	_node = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_node.name = "N0"
	_graph.skill_nodes_container.add_child(_node)

	_alloc = TestWorld.around(_graph).allocator()

	_entity = autofree(Entity.new())
	_entity.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	_graph.add_child(_entity)
	await get_tree().process_frame

	_alloc.force_allocate(_entity, _node)
	await get_tree().process_frame
	_bar = _node.get_node("Visuals/HealthBar")
	# Both of the bar's tweens are born paused from here on; a test steps them.
	_bar.clock.manual = true


## An allocated, undamaged node's bar is hidden (nothing to show).
func test_full_hp_bar_starts_hidden() -> void:
	assert_almost_eq(_bar.modulate.a, 0.0, 0.01, "an undamaged node shows no HP bar")


## The #147 case: deallocating a FULL-HP node must not leave an empty bar stuck
## on-screen. Deallocation zeroes combat HP synchronously, but the bar must end
## faded out once the owner rebinds to null.
func test_full_hp_dealloc_hides_the_bar() -> void:
	_alloc.force_deallocate(_node)
	await get_tree().process_frame  # flush deferred owner_changed → rebind to null
	await get_tree().process_frame
	_bar.clock.advance(1.0)         # step past the fade
	assert_almost_eq(_bar.modulate.a, 0.0, 0.05,
			"a deallocated node must not leave a stuck empty HP bar (#147)")


# ── #660 acceptance 7: query + subscription WHILE SHOWN ─────────────────────
#
# The bar's live sources — the node pool's `current_changed`/`value_changed` and
# the owner's `node_health_cap_changed` — are scoped into a `SubBag` bound only
# while the bar is on screen. `Entity.node_health_cap_changed` has exactly one
# production listener in the repo (this bar), so its connection count IS the
# count of bound bars: the O(visible)-not-O(owned) claim is directly assertable.


func _hp() -> PoolStat:
	return _node.node_board.get_stat(&"node_health") as PoolStat


## Bound bars, entity-wide. See the block comment above for why this is exact.
func _bound_bars() -> int:
	return _entity.node_health_cap_changed.get_connections().size()


func _extra_node(nm: String) -> SkillNode:
	var n := _SKILL_NODE_SCENE.instantiate() as SkillNode
	n.name = nm
	_graph.skill_nodes_container.add_child(n)
	return n


## Move the OWNER's `node_health` baseline — the thing whose fan-out #660
## deleted, and the sole source of [signal Entity.node_health_cap_changed].
## Goes through `_entity.stat_board`, not the board handed to it: [Entity]
## duplicates the resource on adopt, so writing the original is a no-op here.
func _boost_cap(amount: float) -> void:
	var m := StatModifier.new()
	m.stat_id = &"node_health"
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = amount
	_entity.stat_board.add_modifier(m)


## An allocated, undamaged, unhovered node holds NO subscription to its owner —
## the whole point of #660. Nothing per-node happens when the owner's CON moves.
func test_undamaged_node_holds_no_subscription() -> void:
	assert_eq(_bound_bars(), 0, "an undamaged, unhovered node subscribes to nothing")


## …and that stays true as the owned count grows. Damage exactly one node out of
## nine; the listener count is 1, not 9. This is the O(visible) assertion.
func test_listener_count_tracks_visible_bars_not_owned_nodes() -> void:
	for i in range(8):
		_alloc.force_allocate(_entity, _extra_node("N%d" % (i + 1)))
	await get_tree().process_frame
	assert_eq(_bound_bars(), 0, "nine owned, none damaged -> zero listeners")

	_node.take_damage(3.0, null)
	assert_eq(_bound_bars(), 1, "nine owned, one damaged -> exactly one listener")


## Damage sprouts the binding; healing back to full releases it.
func test_damage_binds_and_heal_to_full_releases() -> void:
	_node.take_damage(3.0, null)
	assert_lt(float(_hp().current), _hp().value, "the hit must actually land")
	assert_eq(_bound_bars(), 1, "a damaged node's bar is bound")

	_node.heal_damage(999.0, null)
	assert_almost_eq(float(_hp().current), _hp().value, 0.001, "healed to full")
	assert_eq(_bound_bars(), 0, "heal-to-full releases the binding")


## Hover is the other reason a bar is on screen, and it binds the same way.
func test_hover_binds_and_unhover_releases() -> void:
	_node.hover_changed.emit(true)
	assert_eq(_bound_bars(), 1, "a hovered bar is bound even at full HP")
	_node.hover_changed.emit(false)
	assert_eq(_bound_bars(), 0, "unhover releases it again")


## The sandbox path: the tooltip mount hovers the node itself, so the bar reacts
## with no physics picking.
func test_mount_hover_binds_and_unhover_releases() -> void:
	var mount = load("res://addons/sandbox_host/components/tooltip_fan_mount.tscn").instantiate()
	add_child_autofree(mount)
	mount.mount(_graph, _graph)
	mount.hover(_node)
	assert_eq(_bound_bars(), 1, "a mount-hovered bar is bound at full HP")
	_bar.clock.advance(1.0)
	assert_gt(_bar.modulate.a, 0.5, "and fades in")
	mount.unhover()
	assert_eq(_bound_bars(), 0, "unhover releases it")


## A VISIBLE bar hears the entity-level cap move and repaints — both ends of it,
## since the pool stores damage taken and a cap move is therefore also a
## `current` move with no `current_changed` of its own.
func test_visible_bar_updates_on_an_entity_cap_move() -> void:
	_node.take_damage(3.0, null)
	var before_max: float = _bar.max_value
	assert_eq(_bound_bars(), 1)

	_boost_cap(30.0)
	assert_gt(_hp().value, before_max, "the entity baseline really moved")
	assert_almost_eq(_bar.max_value, _hp().value, 0.001,
			"a visible bar tracks the entity cap move")

	_bar.clock.advance(1.0)  # step past the heal tween
	assert_almost_eq(_bar.value, float(_hp().current), 0.5,
			"and its fill follows the derived current")


## No visible pop on bind: the sprout paints from live state BEFORE the fade-in
## starts, so no frame ever shows the stale fill a released bar was left with.
## The strong form — a cap move the released bar could not have heard.
func test_first_paint_after_an_unheard_cap_move_is_not_stale() -> void:
	# Bind then release, so the bar carries a concrete, now-doomed fill.
	_node.hover_changed.emit(true)
	_node.hover_changed.emit(false)
	var stale_max: float = _bar.max_value

	_boost_cap(30.0)
	assert_eq(_bound_bars(), 0, "a released bar heard nothing")
	assert_almost_eq(_bar.max_value, stale_max, 0.001, "…and is now genuinely stale")

	_node.hover_changed.emit(true)
	assert_almost_eq(_bar.max_value, _hp().value, 0.001, "first paint snaps the cap")
	assert_almost_eq(_bar.value, float(_hp().current), 0.001, "first paint snaps the fill")
	assert_almost_eq(_bar.modulate.a, 0.0, 0.001,
			"and it landed before the fade-in stepped: no frame renders the stale fill")


## The same, on the damage path, and with no frame awaited: the value is already
## correct in the same call stack that made the bar visible.
func test_first_paint_on_damage_snaps_rather_than_tweening_from_stale() -> void:
	_node.take_damage(3.0, null)
	assert_almost_eq(_bar.value, float(_hp().current), 0.001,
			"the sprout snapped to live HP rather than tweening down from a stale fill")
	assert_almost_eq(_bar.modulate.a, 0.0, 0.001, "fade-in has not stepped yet")


## Release is invisible too: `clear()` touches no drawing state, so the fade-out
## and the heal tween already in flight run to completion after the unbind.
func test_release_leaves_the_bar_settled_and_faded_out() -> void:
	_node.take_damage(3.0, null)
	await get_tree().process_frame
	_node.heal_damage(999.0, null)
	assert_eq(_bound_bars(), 0, "released on heal-to-full")

	_bar.clock.advance(1.0)
	assert_almost_eq(_bar.modulate.a, 0.0, 0.05, "faded out after release")
	assert_almost_eq(_bar.value, float(_hp().current), 0.5,
			"the in-flight heal tween still finished on the released bar")


# ── The readout policy (ReadoutGate, docs/domain/node-readouts.md) ──────────

func _policy() -> ReadoutPolicy:
	return _graph.get_readout_policy()


func _set_mode(mode: ReadoutPolicy.Mode) -> void:
	_policy().set_mode(ReadoutPolicy.HEALTH_BAR, mode)
	_bar.clock.advance(1.0)


## `ON` is the bench pin: on screen at FULL HP, unhovered — the one state AUTO
## hides — and, being shown, it holds the live binding like any shown bar.
func test_on_shows_and_binds_a_full_hp_unhovered_bar() -> void:
	_set_mode(ReadoutPolicy.Mode.ON)
	assert_almost_eq(float(_hp().current), _hp().value, 0.001, "still at full HP")
	assert_true(_bar.is_shown(), "ON shows a full-HP bar")
	assert_almost_eq(_bar.modulate.a, 1.0, 0.01, "faded in")
	assert_eq(_bound_bars(), 1, "a shown bar is a bound bar")


## Back to AUTO on an undamaged node: hidden and released again.
func test_on_back_to_auto_hides_and_releases_a_full_hp_bar() -> void:
	_set_mode(ReadoutPolicy.Mode.ON)
	_set_mode(ReadoutPolicy.Mode.AUTO)
	assert_false(_bar.is_shown(), "AUTO + full HP + unhovered → hidden")
	assert_almost_eq(_bar.modulate.a, 0.0, 0.01, "faded out")
	assert_eq(_bound_bars(), 0, "and unsubscribed")


func test_off_hides_a_damaged_hovered_bar_and_holds_no_subscription() -> void:
	_node.take_damage(3.0, null)
	_node.hover_changed.emit(true)
	assert_true(_bar.is_shown(), "precondition: AUTO shows it")
	_set_mode(ReadoutPolicy.Mode.OFF)
	assert_false(_bar.is_shown(), "OFF hides a damaged, hovered bar")
	assert_almost_eq(_bar.modulate.a, 0.0, 0.01, "faded out")
	assert_eq(_bound_bars(), 0, "a hidden bar holds no live subscription")


func test_auto_shows_on_hover_or_damage() -> void:
	assert_false(_bar.is_shown(), "AUTO: full HP, unhovered → hidden")
	_node.hover_changed.emit(true)
	assert_true(_bar.is_shown(), "AUTO: hovered → shown")
	_node.hover_changed.emit(false)
	_node.take_damage(3.0, null)
	assert_true(_bar.is_shown(), "AUTO: damaged → shown")


## The fog rule: a damaged node out of sight shows no bar, in every mode.
func test_an_unrevealed_damaged_bar_is_hidden_in_every_mode() -> void:
	_node.take_damage(3.0, null)
	_node.revealed = false
	for mode in [ReadoutPolicy.Mode.OFF, ReadoutPolicy.Mode.AUTO, ReadoutPolicy.Mode.ON]:
		_set_mode(mode)
		assert_false(_bar.is_shown(), "fogged, mode %d → hidden" % mode)
		assert_almost_eq(_bar.modulate.a, 0.0, 0.01, "fogged, mode %d → alpha 0" % mode)
		assert_eq(_bound_bars(), 0, "fogged, mode %d → unsubscribed" % mode)


## A gate never invents content: an unallocated node has no pool to show.
func test_an_unallocated_bar_is_hidden_in_every_mode() -> void:
	var free := _SKILL_NODE_SCENE.instantiate() as SkillNode
	free.name = "N1"
	_graph.skill_nodes_container.add_child(free)
	await get_tree().process_frame
	await get_tree().process_frame
	var bar: HealthBar = free.get_node("Visuals/HealthBar")
	bar.clock.manual = true
	free.hover_changed.emit(true)
	for mode in [ReadoutPolicy.Mode.OFF, ReadoutPolicy.Mode.AUTO, ReadoutPolicy.Mode.ON]:
		_policy().set_mode(ReadoutPolicy.HEALTH_BAR, mode)
		bar.clock.advance(1.0)
		assert_false(bar.is_shown(), "unallocated, mode %d → hidden" % mode)
		assert_false(bar.is_visible_in_tree() and bar.modulate.a > 0.01,
				"unallocated, mode %d → nothing on screen" % mode)


## No pool is a content veto in the gate, never a `visible` write: born under
## ON with no pool, the bar is not shown, stays `visible` (a saved property),
## and sits at alpha 0 at once — no fade-out ghost before the clock runs.
func test_a_poolless_bar_born_under_on_is_hidden_by_alpha_not_visible() -> void:
	_policy().set_mode(ReadoutPolicy.HEALTH_BAR, ReadoutPolicy.Mode.ON)
	var free := _SKILL_NODE_SCENE.instantiate() as SkillNode
	free.name = "N1"
	_graph.skill_nodes_container.add_child(free)
	var bar: HealthBar = free.get_node("Visuals/HealthBar")
	bar.clock.manual = true
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(bar.is_shown(), "no pool → not shown, even under ON")
	assert_true(bar.visible, "hide is alpha only: `visible` is never written")
	assert_almost_eq(bar.modulate.a, 0.0, 0.01, "no pool → alpha 0 with no clock advance")


## STATUS_BLIPS rides the bar: OFF hides the blips, the bar stays.
func test_status_blips_off_hides_the_blips_and_keeps_the_bar() -> void:
	var blips: CanvasItem = _bar.get_node("StatusOverlay")
	_set_mode(ReadoutPolicy.Mode.ON)
	assert_almost_eq(blips.modulate.a, 1.0, 0.01, "AUTO blips ride a shown bar")
	_policy().set_mode(ReadoutPolicy.STATUS_BLIPS, ReadoutPolicy.Mode.OFF)
	_bar.clock.advance(1.0)
	assert_almost_eq(blips.modulate.a, 0.0, 0.01, "STATUS_BLIPS OFF hides the blips")
	assert_true(_bar.is_shown(), "the bar stays")
	assert_almost_eq(_bar.modulate.a, 1.0, 0.01, "still on screen")
	_policy().set_mode(ReadoutPolicy.STATUS_BLIPS, ReadoutPolicy.Mode.ON)
	_bar.clock.advance(1.0)
	assert_almost_eq(blips.modulate.a, 1.0, 0.01, "ON brings them back")


## A board authored at ON: the gate is born shown, before the node has a pool.
## The bar stays off screen until the pool exists, then paints live HP while
## still invisible — it never tweens in from the baked fill in full view.
func test_a_node_joining_an_on_board_paints_before_it_shows() -> void:
	_policy().set_mode(ReadoutPolicy.HEALTH_BAR, ReadoutPolicy.Mode.ON)
	var late := _SKILL_NODE_SCENE.instantiate() as SkillNode
	late.name = "N2"
	_graph.skill_nodes_container.add_child(late)
	var bar: HealthBar = late.get_node("Visuals/HealthBar")
	bar.clock.manual = true
	await get_tree().process_frame
	assert_false(bar.is_shown(), "no pool yet → hidden even at ON")
	assert_almost_eq(bar.modulate.a, 0.0, 0.01, "and off screen")
	_alloc.force_allocate(_entity, late)
	await get_tree().process_frame
	var hp := late.node_board.get_stat(&"node_health") as PoolStat
	assert_true(bar.is_shown(), "allocated at ON → shown")
	assert_almost_eq(bar.max_value, hp.value, 0.001, "first paint snapped the cap")
	assert_almost_eq(bar.value, float(hp.current), 0.001, "first paint snapped the fill")


# ── HP numbers (hp_numbers) ─────────────────────────────────────────────────



func test_numbers_text_reads_current_over_max() -> void:
	assert_eq(HealthBar.numbers_text(42.0, 60.0), "42 / 60")
	assert_eq(HealthBar.numbers_text(60.0, 60.0), "60 / 60")
	assert_eq(HealthBar.numbers_text(59.3, 59.6), "60 / 60", "fractions round up")
	assert_eq(HealthBar.numbers_text(61.0, 60.0), "60 / 60", "never above max")


func test_numbers_hover_on_full_hp_and_not_when_damaged_unhovered() -> void:
	assert_false(_bar.numbers_shown(), "full HP unhovered: none")
	_node.hover_changed.emit(true)
	assert_true(_bar.is_shown() and _bar.numbers_shown(), "hover shows bar and numbers")
	_node.hover_changed.emit(false)
	_bar.clock.advance(1.0)
	_node.take_damage(3.0, null)
	assert_true(_bar.is_shown(), "damaged bar shows")
	assert_false(_bar.numbers_shown(), "damaged unhovered: no numbers by default")
	_bar.numbers_when_damaged = true
	assert_true(_bar.numbers_shown(), "with numbers_when_damaged: numbers")


func test_numbers_policy_modes() -> void:
	_set_mode(ReadoutPolicy.Mode.ON)
	assert_true(_bar.numbers_shown(), "health_bar ON + hp_numbers AUTO: numbers")
	_policy().set_mode(ReadoutPolicy.HP_NUMBERS, ReadoutPolicy.Mode.OFF)
	_node.hover_changed.emit(true)
	assert_false(_bar.numbers_shown(), "hp_numbers OFF: none, hovered or not")
	_policy().set_mode(ReadoutPolicy.HP_NUMBERS, ReadoutPolicy.Mode.ON)
	_set_mode(ReadoutPolicy.Mode.OFF)
	assert_false(_bar.numbers_shown(), "hp_numbers ON with health_bar OFF: none")


func test_numbers_follow_damage_while_shown() -> void:
	_node.hover_changed.emit(true)
	_node.take_damage(3.0, null)
	var cur := ceili(_hp().current)
	assert_eq(_bar.numbers_label(), HealthBar.numbers_text(_hp().current, _hp().value))
	assert_true(cur < ceili(_hp().value), "damage reads below max")


func test_numbers_follow_a_max_change_while_shown() -> void:
	_node.hover_changed.emit(true)
	var before := _bar.numbers_label()
	_boost_cap(10.0)
	assert_ne(_bar.numbers_label(), before, "max change repaints the numbers")
	assert_eq(_bar.numbers_label(), HealthBar.numbers_text(_hp().current, _hp().value))


func test_hidden_bar_leaves_numbers_untouched() -> void:
	_node.hover_changed.emit(true)
	var before := _bar.numbers_label()
	_node.hover_changed.emit(false)
	_bar.clock.advance(1.0)
	_node.take_damage(3.0, null)
	_set_mode(ReadoutPolicy.Mode.OFF)
	_node.take_damage(2.0, null)
	assert_false(_bar.numbers_shown(), "bar off: no numbers")
	assert_eq(_bar.numbers_label(), before, "text untouched while hidden")
