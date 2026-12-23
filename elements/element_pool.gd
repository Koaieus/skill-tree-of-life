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
static func held(_entity: Entity, _element: StringName) -> int:
	return 0


## Whether every line of [param bill] is within what [param entity] holds. An
## empty bill is payable.
static func can_pay(_entity: Entity, _bill: Dictionary[StringName, int]) -> bool:
	return false


## Deplete each pool [param bill] names by its line. A line naming a pool the
## entity lacks is skipped.
static func pay(_entity: Entity, _bill: Dictionary[StringName, int]) -> void:
	pass
