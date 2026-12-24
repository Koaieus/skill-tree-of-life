class_name ElementPool
extends RefCounted

## The one reader and writer of an entity's element pools (`fire_pool`,
## `ice_pool`, `lightning_pool`): the banked points each element count pays
## into at turn start (`docs/domain/elements.md`, The counts). Static, no state.
##
## An element is named by its id (`&"fire"`, `&"ice"`, `&"lightning"`); a bill
## is element id to whole points. Callers ask [method can_pay] before
## [method pay]: paying is not a gate.


## What [param entity]'s [param element] pool holds, in whole points. 0 for an
## entity with no board, or a board with no such pool.
static func held(entity: Entity, element: StringName) -> int:
	var pool := _pool(entity, element)
	return pool.available() if pool != null else 0


## The most [param entity]'s [param element] pool can bank, in whole points. 0
## where [method held] has no pool to read.
static func cap(entity: Entity, element: StringName) -> int:
	var pool := _pool(entity, element)
	return int(pool.get_value()) if pool != null else 0


## Whether every line of [param bill] is within what [param entity] holds. An
## empty bill is payable.
static func can_pay(entity: Entity, bill: Dictionary[StringName, int]) -> bool:
	for element in bill:
		if bill[element] > held(entity, element):
			return false
	return true


## Deplete each pool [param bill] names by its line. A line naming a pool the
## entity lacks is skipped.
static func pay(entity: Entity, bill: Dictionary[StringName, int]) -> void:
	for element in bill:
		var pool := _pool(entity, element)
		if pool != null and bill[element] > 0:
			pool.deplete(float(bill[element]))


## Fill every element pool [param entity] has to its cap — for a harness that
## runs no turn start to bank the counts.
static func fill(entity: Entity) -> void:
	for element in ElementRoster.shared().elements:
		if element == null:
			continue
		var pool := _pool(entity, element.id())
		if pool != null:
			pool.restore_to_full()


## [param entity]'s pool for [param element]: its identity's POOL facet, or
## null without a board or a pool.
static func _pool(entity: Entity, element: StringName) -> PoolStat:
	if entity == null or entity.stat_board == null:
		return null
	var def := StatRegistry.facet_def(element, StatDef.Role.POOL)
	if def == null:
		return null
	return entity.stat_board.get_stat(def.id) as PoolStat
