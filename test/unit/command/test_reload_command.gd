extends GutTest

## ReloadCommand (#955): 1 AP, yield = Σ node-local arrows_per_reload over the
## turn-start leaf set ∪ core, specials flat, and the same on a mirror.
##
## World: a star — core A with leaves B, C, D — plus E hanging off B, which
## is allocated only AFTER the turn starts (the "pump closed" case). Every
## node sits at allocation level 1, so with the board's authored
## `arrows_per_reload` the expected yield is `4 * per_leaf` — the tests read
## the stat rather than pin the .tres number (owner tunes, agents test).

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _BOARD := preload("res://entity/default_entity_board.tres")
const _GRAPH_SCENE := preload("res://graph/graph.tscn")


class World:
	var graph: Graph
	var alloc: AllocationSystem
	var tm: TurnManager
	var applier: CommandApplier
	var player: Entity
	var nodes: Dictionary = {}

	func n(id: String) -> SkillNode:
		return nodes[id]

	func per_leaf() -> int:
		return int(player.stat_board.arrows_per_reload.get_value())

	func ap() -> int:
		return player.stat_board.action_points.available()

	func quiver() -> Quiver:
		return player.stat_board.arrows


func _build_world(poison_per_reload: float, extra_aspects: Dictionary = {}) -> World:
	var w := World.new()
	w.graph = _GRAPH_SCENE.instantiate()
	add_child_autofree(w.graph)
	for id in ["A", "B", "C", "D", "E"]:
		var sn := _SKILL_NODE_SCENE.instantiate() as SkillNode
		sn.name = id
		w.graph.add_skill_node(sn)
		w.nodes[id] = sn
	w.graph.add_edge(w.n("A"), w.n("B"))
	w.graph.add_edge(w.n("A"), w.n("C"))
	w.graph.add_edge(w.n("A"), w.n("D"))
	w.graph.add_edge(w.n("B"), w.n("E"))

	w.tm = autofree(TurnManager.new())
	add_child(w.tm)
	w.alloc = AllocationSystem.new()
	w.alloc.graph = w.graph
	w.alloc.navigator = w.graph.navigator
	w.alloc.turn_manager = w.tm
	add_child_autofree(w.alloc)

	w.player = autofree(Entity.new())
	w.player.display_name = "Archer"
	w.player.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	w.player.stat_board.mint_facets()
	w.player.stat_board.facet(&"poison", StatDef.Role.COUNT).base_value = poison_per_reload
	for stat_id in extra_aspects:
		(w.player.stat_board.get_stat(stat_id) as ScalarStat).base_value = extra_aspects[stat_id]
	w.graph.entities_container.add_child(w.player)
	await get_tree().process_frame

	w.player.core_location = w.n("A")
	for id in ["A", "B", "C", "D"]:
		w.alloc.force_allocate(w.player, w.n(id))
	w.tm.start_turn(w.player)
	w.player.stat_board.skill_points.grant(5)
	w.player.stat_board.action_points.restore_to_full()

	w.applier = CommandApplier.new()
	w.applier.graph = w.graph
	w.applier.allocation_system = w.alloc
	w.applier.turn_manager = w.tm
	add_child_autofree(w.applier)
	return w


func _reload(w: World) -> ReloadCommand:
	return ReloadCommand.new(w.player.entity_id)


func test_reload_costs_one_ap_and_adds_arrows_per_reload_per_turn_start_leaf() -> void:
	var w: World = await _build_world(0.0)
	var ap_before := w.ap()
	assert_eq(w.quiver().stock_of(&"arrow"), 0, "starts empty")
	w.applier.submit(_reload(w))
	assert_eq(w.ap(), ap_before - 1, "reload costs 1 AP")
	assert_eq(w.quiver().stock_of(&"arrow"), 4 * w.per_leaf(),
			"three turn-start leaves + the core, each minting arrows_per_reload")
	assert_eq(roundi(w.quiver().current), 4 * w.per_leaf())


func test_leaves_allocated_this_turn_do_not_count_toward_the_reload() -> void:
	var w: World = await _build_world(0.0)
	assert_true(w.alloc.allocate(w.n("E"), w.player), "E allocated after turn start")
	w.applier.submit(_reload(w))
	# B is no longer a leaf and E is a fresh one — the SET is the turn-start
	# one, so B still produces and E does not: the count does not move.
	assert_eq(w.quiver().stock_of(&"arrow"), 4 * w.per_leaf(),
			"the producer set was fixed at turn start")


## #954: the tray's reload row shows the projected yield BEFORE the command —
## the same producer set reload() will sum, per type, pre-capacity, so the
## row never promises arrows the reload does not mint.
func test_reload_yield_projects_the_turn_start_set_per_type() -> void:
	var w: World = await _build_world(1.0)
	assert_true(w.alloc.allocate(w.n("E"), w.player), "E allocated after turn start")
	var y: Dictionary = w.player.reload_yield()
	assert_eq(int(y.get(&"arrow", 0)), 4 * w.per_leaf(), "turn-start leaves ∪ core, E excluded")
	assert_eq(int(y.get(&"poison", 0)), 1, "special: flat")
	w.applier.submit(_reload(w))
	assert_eq(w.quiver().stock_of(&"arrow"), int(y[&"arrow"]), "reload mints exactly the projection")


func test_special_arrows_are_flat_never_times_leaves() -> void:
	var w: World = await _build_world(1.0)
	w.applier.submit(_reload(w))
	assert_eq(w.quiver().stock_of(&"poison"), 1, "one poison arrow, not one per leaf")
	assert_eq(w.quiver().stock_of(&"arrow"), 4 * w.per_leaf())
	var catalyst := floori(w.player.stat_board.get_value(&"catalyst_aspect"))
	assert_eq(w.quiver().stock_of(&"catalyst"), catalyst, "the starter Catalyst, flat too")
	assert_eq(w.quiver().total_stock(), 4 * w.per_leaf() + 1 + catalyst)
	assert_eq(roundi(w.quiver().current), 4 * w.per_leaf(), "current is the plain bin alone")


func test_a_special_bin_fills_to_its_types_max_stock() -> void:
	const MINT := 4
	var max_stock := (load("res://attack/ammo/types/curse.tres") as AmmoType).max_stock
	assert_lt(MINT, max_stock, "fixture: one reload fits")
	assert_gt(MINT * 2, max_stock, "fixture: two reloads do not")
	var w: World = await _build_world(0.0, {&"curse_aspect": float(MINT)})
	assert_gte(w.ap(), 2, "fixture: AP for two reloads")
	w.applier.submit(_reload(w))
	assert_eq(w.quiver().stock_of(&"curse"), MINT, "the whole mint banks")
	w.applier.submit(_reload(w))
	assert_eq(w.quiver().stock_of(&"curse"), max_stock, "then the bin is full")


## An element's count pays its pool and never the quiver, however high it is.
func test_an_element_count_mints_no_arrow() -> void:
	var elements := ElementRoster.shared().elements
	var counts: Dictionary = {}
	for element in elements:
		counts[element.stat.id] = 3.0
	var w: World = await _build_world(1.0, counts)
	for element in elements:
		assert_eq(int(w.player.stat_board.get_value(element.stat.id)), 3, "fixture: %s reads 3" % element.stat.id)
	var y: Dictionary = w.player.reload_yield()
	w.applier.submit(_reload(w))
	for element in elements:
		assert_false(y.has(element.id()), "the yield has no %s key" % element.id())
		assert_eq(w.quiver().stock_of(element.id()), 0, "no %s arrow enters the quiver" % element.id())
	assert_eq(w.quiver().stock_of(&"arrow"), 4 * w.per_leaf(), "the base arrow mints as before")
	assert_eq(w.quiver().stock_of(&"poison"), 1, "and so does an aspect arrow")


func test_reload_is_refused_without_ap() -> void:
	var w: World = await _build_world(0.0)
	w.player.stat_board.action_points.set_current(0.0)
	w.applier.submit(_reload(w))
	assert_eq(w.quiver().stock_of(&"arrow"), 0, "no AP, no reload")
	assert_false(w.player.can_reload())


func test_reload_replays_identically_on_a_mirror() -> void:
	var host: World = await _build_world(1.0)
	# Entity binds to the FIRST TurnManager in the group; take the host's out
	# so the mirror's entity finds its own (two worlds, one scene tree).
	host.tm.remove_from_group(TurnManager.GROUP)
	var mirror: World = await _build_world(1.0)
	var ap_before := host.ap()
	var cmd := _reload(host)
	var wire := cmd.to_dict()
	host.applier.submit(cmd)
	mirror.applier.submit(CommandCodec.from_dict(wire))
	assert_eq(host.quiver().stock_of(&"arrow"), 4 * host.per_leaf(), "the host's reload minted")
	assert_eq(host.ap(), ap_before - 1, "and cost it 1 AP")
	assert_eq(mirror.quiver().to_dict(), host.quiver().to_dict(),
			"the same dict yields the same quiver on both peers")
	assert_eq(mirror.ap(), host.ap())


## The aspect arrows (#1349) ride the same flat-special path as poison.
func test_aspect_arrows_yield_stock_and_replay_on_a_mirror() -> void:
	var aspects := {&"corruption_aspect": 2.0, &"curse_aspect": 1.0}
	var host: World = await _build_world(0.0, aspects)
	host.tm.remove_from_group(TurnManager.GROUP)
	var mirror: World = await _build_world(0.0, aspects)
	var y: Dictionary = host.player.reload_yield()
	assert_eq(int(y.get(&"corruption", 0)), 2)
	assert_eq(int(y.get(&"curse", 0)), 1)
	var cmd := _reload(host)
	var wire := cmd.to_dict()
	host.applier.submit(cmd)
	mirror.applier.submit(CommandCodec.from_dict(wire))
	assert_eq(host.quiver().stock_of(&"corruption"), 2)
	assert_eq(host.quiver().stock_of(&"curse"), 1)
	assert_eq(mirror.quiver().to_dict(), host.quiver().to_dict())
