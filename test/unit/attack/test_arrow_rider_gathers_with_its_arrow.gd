extends GutTest

## A compiled ranged outcome puts each hit on its own `schedule_index`, so an
## arrow and its riders sit in different queue groups. The gather still takes
## the arrow's whole landing ([method HitQueue.group]): the Heat a volley's
## stacks ride on a poison arrow lands in stage one, where it converts the node's Catalyst
## (`docs/domain/catalyst.md` § At land), never as a stage-two status.

const _POISON_ARROW := preload("res://attack/ammo/types/poison.tres")
const _CATALYST := preload("res://effects/status/catalyst.tres")

var _w: TestWorld
var _red: Entity
var _blue: Entity


func before_each() -> void:
	CombatWorld.reset_live()
	_w = TestWorld.create(self)
	_red = _w.add_entity("Red")
	_blue = _w.add_entity("Blue")
	await get_tree().process_frame


func after_each() -> void:
	CombatWorld.reset_live()


## Red's N on five far anchors (T leaves room), Blue's firing leaf F beside it.
func _board() -> Array[SkillNode]:
	var n := _w.add_node(&"N", Vector2.ZERO)
	var anchors: Array[SkillNode] = []
	for i in 5:
		anchors.append(_w.add_node(StringName("N_anchor%d" % i), Vector2(5000.0 * i, 20000.0)))
		_w.link(n, anchors[i])
	var f := _w.add_node(&"F", Vector2(200.0, 0.0))
	_w.allocate(_red, [anchors[0], n] + anchors.slice(1))
	_w.allocate(_blue, [f])
	await get_tree().process_frame
	return [n, f]


## One poison arrow from [param f] onto [param n] with one point of Fire stacks
## riding it, compiled as a volley is.
func _heated_arrow(f: SkillNode, n: SkillNode) -> AttackOutcome:
	var outcome := AttackOutcome.new()
	var arrow := RangedDamageFormula.compute(_blue, f, n, _POISON_ARROW, {})
	arrow.structural_key = 0.0
	outcome.hits.append(arrow)
	RangedDamageFormula.ride(arrow, outcome.hits, {},
			RangedDamageFormula.stacks_rider(ElementRoster.shared().by_id(&"fire"), 1))
	outcome.schedule = OutcomeSchedule.compile(outcome)
	return outcome


func _heat_rider(outcome: AttackOutcome) -> StatusInstance:
	var heat := ElementRoster.shared().by_id(&"fire").terrain
	for h in outcome.hits:
		if h is StatusInstance and (h as StatusInstance).def == heat:
			return h
	return null


func test_an_arrows_heat_rider_converts_the_nodes_catalyst() -> void:
	var board: Array[SkillNode] = await _board()
	var n := board[0]
	var nc := CombatWorld.live().combat_for(n)
	nc.apply_status(_CATALYST, 2.0)
	assert_eq(int(nc.get_status_power(_CATALYST.id)), 2, "fixture: two Catalyst planted")
	var outcome := _heated_arrow(board[1], n)
	var rider := _heat_rider(outcome)
	assert_not_null(rider, "fixture: the arrow carries a Heat rider")
	assert_ne(rider.schedule_index, outcome.hits[0].schedule_index,
			"fixture: the compiled schedule splits the arrow from its rider")
	OutcomeApplier.apply(outcome, CombatWorld.live())
	assert_true(rider.staged, "the Heat rider landed in the gather, not stage two")
	assert_eq(int(nc.get_status_power(_CATALYST.id)), 0, "the Heat took the whole store")
	assert_eq(nc.terrain_t(), 2 + int(rider.power), "the arrow's Heat plus the 2 converted")
	assert_lte(nc.terrain_t(), nc.terrain_threshold(), "fixture: the node stays inert")
