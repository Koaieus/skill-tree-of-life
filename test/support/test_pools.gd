class_name TestPools
extends RefCounted
## Test fixture: sets what an entity's element pools hold, through the pool's
## own verbs. The one writer of an element pool in an arrange step; read back
## with [method ElementPool.held].

const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]


## [param entity]'s [param element] pool holds exactly [param points]; asserted
## on [param host], so a board without the pool fails the fixture by name.
static func hold(host: GutTest, entity: Entity, element: StringName, points: int) -> void:
	var pool := entity.stat_board.facet(element, StatDef.Role.POOL) as PoolStat
	host.assert_not_null(pool, "fixture: the entity has a %s pool" % element)
	if pool == null:
		return
	pool.deplete(pool.current)
	pool.replenish(float(points))
	host.assert_eq(ElementPool.held(entity, element), points,
			"fixture: the %s pool holds %d" % [element, points])


## [method hold] for all three pools at once.
static func hold_all(host: GutTest, entity: Entity, fire: int, ice: int, lightning: int) -> void:
	var points: Array[int] = [fire, ice, lightning]
	for i in _ELEMENTS.size():
		hold(host, entity, _ELEMENTS[i], points[i])
