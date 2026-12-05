extends GutTest

## #795 — characterization test for BladePopResolver's reachability BFS and
## kill cascade, written against the CURRENT (pre-refactor) O(V x E) rescan
## implementation and left unmodified across the refactor. If this file needed
## to change to stay green, the refactor changed behaviour, not just
## complexity — see .claude/rules/testing.md and the #795 issue.
##
## Graph: a spine (0-1-2-3-4), a branch off 2 (2-5-6), and a SECOND path from
## 2 to 4 via 7-8-9 (2-7-8-9-4) that, together with the spine's 2-3-4, forms a
## genuine cycle. Deliberately not a tree, so a wrong adjacency map (an edge
## only recorded in one direction, or a vertex's second incident edge
## dropped) is actually observable:
##
##   - vertex 3 sits ON the cycle but is otherwise redundant — removing it
##     alone leaves 4/7/8/9 reachable via the 2-7-8-9-4 detour. A one-directional
##     adjacency bug (only registering (2,3) under vertex 2, say, and not also
##     under vertex 3, or vice versa) would get this wrong.
##   - vertex 2 is the actual cut vertex for everything past it — both the
##     branch (5-6) AND the cycle (3-4-7-8-9) hang off it alone, since both of
##     the cycle's entry edges (2,3) and (2,7) are incident to 2.
##
##    0 - 1 - 2 --- 3
##            |\      \
##            5 7      4
##            |  \    /
##            6   8 - 9
##
## (2 has edges to 1, 3, 5, 7; 4 has edges to 3 and 9.) ~10 vertices.

const _BOARD := preload("res://entity/default_entity_board.tres")
const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")


func _spawn_node(graph: Node, nm: String) -> SkillNode:
    var node := _SKILL_NODE_SCENE.instantiate() as SkillNode
    node.name = nm
    graph.skill_nodes_container.add_child(node)
    return node


func _make_entity(graph: Node) -> Entity:
    var board: EntityStatBoard = _BOARD.duplicate(true)
    var entity: Entity = autofree(Entity.new())
    entity.stat_board = board
    graph.add_child(entity)
    return entity


## Attacker owns nothing here that the resolver reads; defender owns one
## plain node used as the contact target for both kills in the cascade test;
## the pops come from the one-shot vertices, not from the node.
func _setup() -> Dictionary:
    var graph := TestWorld.create(self).graph
    var attacker := _make_entity(graph)
    var defender := _make_entity(graph)

    var struck := _spawn_node(graph, "Struck")
    await get_tree().process_frame

    var alloc := TestWorld.allocator_for(graph)
    alloc.force_allocate(defender, struck)

    return {"graph": graph, "attacker": attacker, "defender": defender, "struck": struck}


## The branchy-cycle blade described in the file header. Positions are
## arbitrary and distinct; only `edges` and `pivot_index` matter to the BFS.
func _branchy_cycle_state() -> BladeState:
    var positions: Array[Vector2] = []
    var radii: Array[float] = []
    for i in range(10):
        positions.append(Vector2(float(i) * 40.0, 0.0))
        radii.append(16.0)
    var edges: Array[Vector2i] = [
        Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 3), Vector2i(3, 4),
        Vector2i(2, 5), Vector2i(5, 6),
        Vector2i(2, 7), Vector2i(7, 8), Vector2i(8, 9), Vector2i(9, 4),
    ]
    return BladeState.build(positions, 0, edges, radii)


func _ev(t: float, particle_idx: int, target: SkillNode) -> BladeHitEvent:
    return BladeHitEvent.new(t, particle_idx, -1, target)


func _sorted_keys(d: Dictionary) -> Array:
    var keys := d.keys()
    keys.sort()
    return keys


# ── _reachable_from_pivot: exact reachable set, pinned directly ──────────────

func test_reachable_from_pivot_nothing_removed_reaches_everyone() -> void:
    var state := _branchy_cycle_state()
    var reach := BladePopResolver._reachable_from_pivot(state, {})
    assert_eq(_sorted_keys(reach), [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
            "whole graph reachable with nothing removed")


func test_reachable_from_pivot_removing_branch_root_orphans_only_its_tail() -> void:
    var state := _branchy_cycle_state()
    var reach := BladePopResolver._reachable_from_pivot(state, {5: true})
    assert_eq(_sorted_keys(reach), [0, 1, 2, 3, 4, 7, 8, 9],
            "6 was only reachable through 5; the rest — including the cycle — stands")


func test_reachable_from_pivot_a_redundant_cycle_vertex_disconnects_nothing() -> void:
    var state := _branchy_cycle_state()
    # 3 sits on the cycle but the 2-7-8-9-4 detour still reaches everything
    # past it once 3 alone is gone.
    var reach := BladePopResolver._reachable_from_pivot(state, {3: true})
    assert_eq(_sorted_keys(reach), [0, 1, 2, 4, 5, 6, 7, 8, 9],
            "the cycle's alternate path keeps 4/7/8/9 reachable without 3")


func test_reachable_from_pivot_removing_the_cut_vertex_orphans_everything_downstream() -> void:
    var state := _branchy_cycle_state()
    # 2 is the sole gateway to BOTH the branch (5-6) and the cycle (3-4-7-8-9):
    # both of the cycle's entry edges, (2,3) and (2,7), are incident to it.
    var reach := BladePopResolver._reachable_from_pivot(state, {2: true})
    assert_eq(_sorted_keys(reach), [0, 1],
            "removing the true cut vertex takes the branch AND the whole cycle with it")


# ── _kill via LiveGate.admit: exact dead_at contents + severance cascade ─────

## Two sequential pops in one swing: first the branch root (5), then the true
## cut vertex (2). Pins the exact `dead_at` map (DESTROYED vertices — the two
## popped ones and nothing else) and the exact severance sets alongside it,
## including the cycle fragment {3,4,7,8,9} coming away together once its sole
## gateway is gone — despite forming a cycle among themselves.
##
## Since #801 the two are separate facts: a pop destroys what it touches, and
## whatever loses its path to the handle keeps coasting. Both popping vertices
## are one-shot (`vertex_one_shot`): each pops on its first admitted contact.
func test_kill_cascade_pins_dead_at_and_severances_across_two_pops() -> void:
    var ctx: Dictionary = await _setup()
    var state := _branchy_cycle_state()
    state.vertex_one_shot[5] = 1
    state.vertex_one_shot[2] = 1
    var gate := BladePopResolver.LiveGate.new(state, ctx.attacker)

    # Pop 1: vertex 5 (branch root, one-shot) at t=0.3. Kills 5, severs 6.
    gate.admit(_ev(0.3, 5, ctx.struck), CombatWorld.live())
    assert_eq(gate.result.dead_at, {5: 0.3},
            "vertex 5 is destroyed — and only it")
    assert_eq(gate.result.severances.size(), 1, "one severance")
    assert_eq(Array(gate.result.severances[0].vertices), [6],
            "its only downstream vertex 6 comes away coasting, not dead")
    assert_eq(gate.result.pops.size(), 1, "one killing contact so far")

    # Pop 2: vertex 2 (the true cut vertex) at t=0.6. Cuts off the branch's
    # already-dead remainder AND the entire cycle fragment {3,4,7,8,9} in one
    # stroke, since both of the cycle's attachment edges are incident to 2.
    gate.admit(_ev(0.6, 2, ctx.struck), CombatWorld.live())
    assert_eq(gate.result.dead_at, {5: 0.3, 2: 0.6},
            "still only the two vertices the pops actually destroyed")
    assert_eq(gate.result.severances.size(), 2, "a second severance")
    assert_eq(Array(gate.result.severances[1].vertices), [3, 4, 7, 8, 9],
            "cutting vertex 2 takes the whole downstream cycle away, coasting")
    assert_eq(gate.result.pops.size(), 2, "two killing contacts")

    # Only the pivot and the one spine vertex ahead of the cut stay attached.
    for v in [0, 1]:
        assert_false(gate.result.dead_at.has(v), "vertex %d survives both pops" % v)
        for sev in gate.result.severances:
            assert_false(v in Array(sev.vertices),
                    "vertex %d never comes away from the handle" % v)


# ── A Spike Ring is no pop trigger: there is no pop budget ──────────────────

## A vertex contact on a hostile, allocated node carrying a permanent Spike Ring
## at full allocation is admitted and pops nothing: the vertex pop is the
## one-shot kill and the Frozen snap, never the defender's addon.
func test_a_spiked_hostile_node_admits_the_contact_and_pops_nothing() -> void:
    var ctx: Dictionary = await _setup()
    var spiked: SkillNode = _spawn_node(ctx.graph, "Spiked")
    await get_tree().process_frame
    TestWorld.allocator_for(ctx.graph).force_allocate(ctx.defender, spiked)
    spiked.stake_level = 3
    spiked.allocation_level = 3
    spiked.add_child(preload("res://skill_node/addons/defs/spike_ring_addon.tscn").instantiate())
    var gate := BladePopResolver.LiveGate.new(_branchy_cycle_state(), ctx.attacker)
    assert_true(gate.admit(_ev(0.3, 1, spiked), CombatWorld.live()),
            "the contact is admitted: its damage lands")
    assert_null(gate.last_pop(), "the contact carries no pop")
    assert_eq(gate.result.pops.size(), 0, "no Pop is minted")
    assert_true(gate.result.dead_at.is_empty(), "no vertex dies")
