@tool
class_name CatalystSpread
extends StatusSpread

## The Catalyst status's spread: the removal rule. A node removed by a cause in
## [member triggers] converts its leftover store into terrain on the same node
## ([method converts]): the whole store goes to one element,
## [method CatalystStatus.death_pick]'s, traded at the def's ratio, and lands
## through the terrain settle seat at the flush ([CombatWorld]'s
## `_convert_removed`). Nothing spills onto a neighbour and nothing goes off of
## its own: converted stacks past T leave the node primed for the next hit
## that lands there. Whatever the trade does not spend is released with the
## strip (burned). See docs/domain/catalyst.md § At death.

## Which removal causes convert the row, as [constant StatusSpread.CAUSE_DEATH]
## / [constant StatusSpread.CAUSE_DEALLOC] bits. Default: a kill only.
@export_flags("Death", "Dealloc") var triggers: int = CAUSE_DEATH


## Whether a removal of [param cause] converts the removed node's store.
func converts(cause: int) -> bool:
	return cause & triggers != 0


## No transfers: a converting removal's store is the flush's to convert, and
## any other removal's row is simply released with the strip.
func on_removed(_field: StackField, _removed: Array[NodeCombat], _cause: int) -> Array[StackTransfer]:
	return [] as Array[StackTransfer]


func describe() -> String:
	var when := cause_phrase(triggers)
	if when.is_empty():
		return ""
	return "When the node is %s, its Catalyst becomes Heat, Cold or Charge on the node, whichever it holds most (a tie picks at random); none passes to a neighbour." % when
