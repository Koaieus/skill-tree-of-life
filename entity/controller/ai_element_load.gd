class_name AiElementLoad
extends RefCounted

## The AI's element call: the load an attacker's pools afford on one plan, as
## the [ElementFields] its caller writes through the plan's own doors. Greedy
## and unscored: it reads what the pools hold now, what a swing's addons take of
## them and, for a cast, the spell; it reads no geometry and plays no part in
## choosing the attack. Tier-blind: whether a tier spends at all is
## [AIController]'s call.
##
## Reach first, stacks from what is left ([method ArmedStack.clamp_fields]'s
## order):[br]
## - [b]The reach[/b] is the element that spends the most points on a rung that
##   does something, the earlier [ElementRoster] element on a tie. Never Ice. A
##   cast takes none when its spell is built with a shape, or when its filter
##   may pick a node of the caster's own side
##   ([method _reach_lands_on_hostiles_only]).[br]
## - [b]The stacks[/b] go to the element with the most points left once the
##   reach is paid, the earlier roster element on a tie. A swing takes none. A
##   cast takes them in its spell's built-in ride element only
##   ([method Infusion.innate_ride_of]: another element would suppress the
##   built-in load), never in an element whose points buy no load on the spell,
##   and cut to the fewest points that buy the same load.

## More than any pool holds: asks the shared trim for the most the pool pays.
const _WHOLE_POOL := 1 << 20


## The load [param attacker]'s pools afford on [param plan]: its
## [method ElementFields.bill] is payable as the pools stand, beside the addons
## a swing already carries. The pick replaces the fields the plan carries, so
## those never count against it. Empty for a plan that forges no elements, a
## cast with no spell, or pools with nothing left. Spends nothing and writes
## nothing.
static func pick(attacker: Entity, plan: AttackPlan) -> ElementFields:
	var wish := ElementFields.new()
	if attacker == null or plan == null:
		return wish
	var spell: SpellDef = null
	if plan is MagicAttackPlan:
		spell = (plan as MagicAttackPlan).spell
		if spell == null:
			return wish
	elif not (plan is RangedAttackPlan or plan is MeleeAttackPlan):
		return wish
	var ids: Array[StringName] = []
	for element in ElementRoster.shared().elements:
		if element != null:
			ids.append(element.id())
	var elsewhere := _spent_elsewhere(plan)
	for id in ids:
		if not _takes_reach(plan, spell, id):
			continue
		var whole := ElementFields.new()
		whole.set_shape(id, _WHOLE_POOL)
		var points := ArmedStack.clamp_fields(attacker, whole, elsewhere).shape_points
		if points > wish.shape_points:
			wish.set_shape(id, points)
	if not plan is MeleeAttackPlan:
		var most := 0
		for id in ids:
			var left := ElementPool.held(attacker, id) - wish.spent_on(id)
			if left <= most or not _takes_stacks(spell, id, left):
				continue
			most = left
			wish.set_ride(id, _fewest_for_the_same_load(spell, id, left))
	return ArmedStack.clamp_fields(attacker, wish, elsewhere)


## What [param plan] bills per element outside the fields a pick replaces: on a
## swing its whole [method MeleeAttackPlan.element_bill] less its reach, as the
## tray's reach socket counts it. Nothing on a volley or a cast, whose bill is
## those fields alone.
static func _spent_elsewhere(plan: AttackPlan) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	var swing := plan as MeleeAttackPlan
	if swing == null:
		return out
	out = swing.element_bill()
	var reach := swing.elements
	if reach.shape_points > 0:
		out[reach.shape_element] -= reach.shape_points
	return out


## Whether [param id] may be [param plan]'s reach. A volley and a swing answer
## through their own door; a cast ([param spell] set) refuses Ice, a spell
## built with a shape and a filter that may pick a friend.
static func _takes_reach(plan: AttackPlan, spell: SpellDef, id: StringName) -> bool:
	if plan is RangedAttackPlan:
		return (plan as RangedAttackPlan).can_reach_with(id)
	if plan is MeleeAttackPlan:
		return (plan as MeleeAttackPlan).can_reach_with(id)
	return id != Infusion.ICE \
			and Infusion.innate(spell).shape_of(spell).is_empty() \
			and _reach_lands_on_hostiles_only(spell)


## Whether a reach on a cast of [param spell] can copy its hit onto hostile
## nodes only: a reach's copies land on whatever the spell's
## `targeting.ownership_filter` admits, so a filter holding the `MINE` or
## `ALLY` bit, an empty one or no targeting at all says no.
static func _reach_lands_on_hostiles_only(spell: SpellDef) -> bool:
	if spell.targeting == null:
		return false
	var filter := spell.targeting.ownership_filter
	var friends := SkillNode.Ownership.MINE | SkillNode.Ownership.ALLY
	return filter != 0 and filter & friends == 0


## Whether [param left] points of [param id] buy stacks. Off a cast
## ([param spell] null) any point does. On one, only the built-in ride's
## element when the spell has one, and only points that buy a load.
static func _takes_stacks(spell: SpellDef, id: StringName, left: int) -> bool:
	if left <= 0:
		return false
	if spell == null:
		return true
	var built_in := Infusion.innate_ride_of(spell)
	if not built_in.is_empty() and built_in != id:
		return false
	return Infusion.rate_of(spell, id) > 0.0 and Infusion.gained(spell, id, left) > 0


## The fewest of [param left] points of [param id] that load what all of them
## would on [param spell] ([method Infusion.gained]); [param left] off a cast.
static func _fewest_for_the_same_load(spell: SpellDef, id: StringName, left: int) -> int:
	if spell == null:
		return left
	var load := Infusion.gained(spell, id, left)
	var points := left
	while points > 1 and Infusion.gained(spell, id, points - 1) == load:
		points -= 1
	return points
