class_name InfusionChoices
extends RefCounted

## The wedges an infusion socket's [AspectWheel] offers — statics over an
## [AttackPlan]. An aspect socket is a cast's alone: the [MagicAttackPlan] owns
## what an aspect pick would do ([method MagicAttackPlan.socket_order_with] /
## [method MagicAttackPlan.socket_points]). An element socket is any plan's that
## has one, read and written through its [InfusionChoices.Field]
## ([method field_of]). The writes here are [method pick_element] and
## [method step_element].

## The shape socket's index: not one of the aspect sockets. Below −1, which
## stays "no socket" everywhere a socket index is read (a hover, a line). A
## swing's reach sits here; a volley has none.
const SHAPE_SOCKET := -2
## The ride socket's index: not one of the aspect sockets. A volley's stacks
## sit here.
const RIDE_SOCKET := -3
## The id of an element chooser's "none" wedge: picking it clears the socket.
const CLEAR := &"__clear"


## One element socket of one plan, as the picker sees it: the elements it
## offers, what it holds, what a pick may still cost, and the write. A plan
## kind subclasses it with its own verbs and nothing else and joins
## [method InfusionChoices.field_of]; the stepping and the pools' say are
## [method InfusionChoices.pick_element]'s and
## [method InfusionChoices.field_entries]', the same for every plan.
class Field extends RefCounted:
	## [constant SHAPE_SOCKET] or [constant RIDE_SOCKET].
	var socket: int = InfusionChoices.SHAPE_SOCKET

	## What the plan's tray captions this socket: a swing's word for its reach,
	## a volley's for its stacks.
	func title() -> String:
		return "Reach" if socket == InfusionChoices.SHAPE_SOCKET else "Stacks"

	## The plan's element fields as they stand; never written here.
	func fields() -> ElementFields:
		return null

	## Whose element pools pay.
	func payer() -> Entity:
		return null

	## Put [param _points] of [param _id] in this socket, 0 emptying it,
	## through the plan's own verb. True iff the plan changed.
	func write(_id: StringName, _points: int) -> bool:
		return false

	## Whether the socket offers [param _id] at all.
	func offers(_id: StringName) -> bool:
		return true

	## Why an offered [param _id] cannot be taken whatever the pools hold; ""
	## when it can.
	func refusal(_id: StringName) -> String:
		return ""

	## The element the socket shows with nothing in it; `&""` for none.
	func default_id() -> StringName:
		return &""

	## What the socket shows its points over.
	func over(id: StringName) -> int:
		return ElementPool.held(payer(), id)

	## The element in this socket and its points, as `[id, points]`;
	## `[&"", 0]` when empty.
	func forged() -> Array:
		var f := fields()
		return InfusionChoices.held_in(f, socket) if f != null else [&"", 0]

	## The element the socket shows: the one in it, else [method default_id].
	func shown() -> StringName:
		var mine := forged()
		return mine[0] if mine[1] > 0 else default_id()

	## The points of [param id] in this socket.
	func own(id: StringName) -> int:
		var mine := forged()
		return mine[1] if mine[0] == id else 0

	## What the plan spends of [param id] outside this socket: its other field.
	func spent_elsewhere(id: StringName) -> int:
		var f := fields()
		return f.spent_on(id) - own(id) if f != null else 0

	## What the plan spends per element beside both its fields: a swing's addons.
	func spent_beside_fields() -> Dictionary[StringName, int]:
		return {}

	## The most this socket may hold of [param id]: what its pool holds
	## ([method ElementPool.held]) less [method spent_elsewhere].
	func budget(id: StringName) -> int:
		return maxi(0, ElementPool.held(payer(), id) - spent_elsewhere(id))

	## Whether the pool, at its current cap, could bank [param points] of [param id]
	## ([method ElementPool.cap]), whatever it holds now.
	func reachable(id: StringName, points: int) -> bool:
		return points <= ElementPool.cap(payer(), id)

	## Whether a scroll step of [param id] climbs level by level: the shape socket,
	## on an element [method ArmedStack.climbs_by_level] says walks edges.
	func climbs(id: StringName) -> bool:
		return socket == InfusionChoices.SHAPE_SOCKET and ArmedStack.climbs_by_level(id)


## A cast's shape or ride: [member Infusion.fields], written by
## [method MagicAttackPlan.set_shape] / [method MagicAttackPlan.set_ride].
class _CastField extends Field:
	var _plan: MagicAttackPlan

	func _init(plan: MagicAttackPlan, p_socket: int) -> void:
		_plan = plan
		socket = p_socket

	func title() -> String:
		return "Shape" if socket == InfusionChoices.SHAPE_SOCKET else "Ride"

	func fields() -> ElementFields:
		return _plan.infusion.fields

	func payer() -> Entity:
		return _plan.attacker

	func write(id: StringName, points: int) -> bool:
		var before := forged()
		if socket == InfusionChoices.SHAPE_SOCKET:
			_plan.set_shape(id, points)
		else:
			_plan.set_ride(id, points)
		return forged() != before

	## A ride the spell refuses (rate 0), or an Ice shape its concentrate row
	## refuses (concentrate-kind rate 0).
	func refusal(id: StringName) -> String:
		var spell := _plan.spell
		var refused := Infusion.rate_of(spell, id) <= 0.0
		if socket == InfusionChoices.SHAPE_SOCKET:
			refused = id == Infusion.ICE \
					and Infusion.rate_of(spell, id, Infusion.RowKind.CONCENTRATE) <= 0.0
		return "refused by %s" % spell.name if refused else ""

	func default_id() -> StringName:
		return InfusionChoices.default_of(_plan.spell, socket)


## A volley's stacks, the ride socket:
## [method RangedAttackPlan.effective_elements], written by
## [method RangedAttackPlan.set_stacks] / [method RangedAttackPlan.clear_stacks].
## A volley has no reach, so it has no shape socket.
class _VolleyField extends Field:
	var _plan: RangedAttackPlan

	func _init(plan: RangedAttackPlan) -> void:
		_plan = plan
		socket = InfusionChoices.RIDE_SOCKET

	func fields() -> ElementFields:
		return _plan.effective_elements()

	func payer() -> Entity:
		return _plan.attacker

	func write(id: StringName, points: int) -> bool:
		return _plan.set_stacks(id, points) if points > 0 else _plan.clear_stacks()


## A swing's reach, the shape socket: [member MeleeAttackPlan.elements]. The
## swing's addons draw on the same pools, so it reads what they leave.
class _SwingField extends Field:
	var _plan: MeleeAttackPlan

	func _init(plan: MeleeAttackPlan) -> void:
		_plan = plan
		socket = InfusionChoices.SHAPE_SOCKET

	func fields() -> ElementFields:
		return _plan.elements

	func payer() -> Entity:
		return _plan.attacker

	func write(id: StringName, points: int) -> bool:
		return _plan.set_reach(id, points) if points > 0 else _plan.clear_reach()

	func offers(id: StringName) -> bool:
		return _plan.can_reach_with(id)

	func over(id: StringName) -> int:
		return budget(id)

	func spent_elsewhere(id: StringName) -> int:
		return spent_beside_fields().get(id, 0)

	func spent_beside_fields() -> Dictionary[StringName, int]:
		return _plan.element_bill_beside_reach()


## What [param fields] keeps for element socket [param socket], as
## `[id, points]`; `[&"", 0]` when nothing.
static func held_in(fields: ElementFields, socket: int) -> Array:
	if socket == SHAPE_SOCKET:
		return [fields.shape_element, fields.shape_points] if fields.shape_points > 0 else [&"", 0]
	return [fields.ride_element, fields.ride_points] if fields.ride_points > 0 else [&"", 0]


## Empty what [param fields] keeps for element socket [param socket].
static func empty_in(fields: ElementFields, socket: int) -> void:
	if socket == SHAPE_SOCKET:
		fields.set_shape(&"", 0)
	else:
		fields.set_ride(&"", 0)


## Why an element whose pool has nothing left for a socket is not taken.
static func none_left(element: Element) -> String:
	return "no %s left" % element.identity.noun


## Call [param fn] (no arguments) whenever one of [param payer]'s element pools
## moves, a snapshot's restore included, until [param subs] is cleared.
static func watch_pools(payer: Entity, subs: SubBag, fn: Callable) -> void:
	if payer == null or payer.stat_board == null:
		return
	for element in ElementRoster.shared().elements:
		if element == null or element.pool == null:
			continue
		var pool := payer.stat_board.get_stat(element.pool.id)
		if pool != null:
			subs.on(pool.value_changed, fn)


## Element socket [param field] ([constant SHAPE_SOCKET] or
## [constant RIDE_SOCKET]) of [param plan], or null when the plan has none
## there. A cast with a spell has both; a volley has the ride socket alone
## (its stacks) and a swing the shape socket alone (its reach). The one place
## a plan kind joins the picker.
static func field_of(plan: AttackPlan, field: int) -> Field:
	if field != SHAPE_SOCKET and field != RIDE_SOCKET:
		return null
	var cast := plan as MagicAttackPlan
	if cast != null:
		return _CastField.new(cast, field) if cast.spell != null else null
	var volley := plan as RangedAttackPlan
	if volley != null:
		return _VolleyField.new(volley) if field == RIDE_SOCKET else null
	var swing := plan as MeleeAttackPlan
	if swing != null and field == SHAPE_SOCKET:
		return _SwingField.new(swing)
	return null


## Pick element [param id] in element socket [param field] of [param plan]:
## write what [method held_after] answers, so the pick previewed is the pick
## taken. A greyed or missing entry, and the element already in the socket, are
## no-ops: its points move by [method step_element]. True iff the plan changed.
static func pick_element(plan: AttackPlan, field: int, id: StringName) -> bool:
	var f := field_of(plan, field)
	if f == null:
		return false
	var after := held_after(plan, field, id)
	if after == f.forged():
		return false
	return f.write(after[0], after[1])


## What element socket [param field] of [param plan] would hold after a pick of
## [param id], as `[id, points]` — what it holds now when the pick is a no-op
## (a greyed or missing entry, the element already there), `[&"", 0]` for
## [constant CLEAR] and for a plan with no such field. The rule is
## [method _picked].
static func held_after(plan: AttackPlan, field: int, id: StringName) -> Array:
	var f := field_of(plan, field)
	if f == null:
		return [&"", 0]
	if id == CLEAR:
		return [&"", 0]
	for e in field_entries(plan, field):
		if e.id == id:
			return _picked(f, id, e.value, e.is_pickable())
	return f.forged()


## The points element socket [param field] of [param plan] would hold after a
## pick of [param id]: [method held_after]'s. A no-op answers the socket's
## present points.
static func step_of(plan: AttackPlan, field: int, id: StringName) -> int:
	return held_after(plan, field, id)[1]


## What [param f]'s socket holds, as `[id, points]`, after a pick of element
## [param id]: as it stands for the element already in it, else [method _step].
static func _picked(f: Field, id: StringName, value: int, pickable: bool) -> Array:
	return f.forged() if f.own(id) > 0 else _step(f, id, value, pickable)


## The step up, the one place it is ruled: what [param f]'s socket holds, as
## `[id, points]`, after one step of element [param id] offered at
## [param value] points. A fresh element (a first pick) takes one point, the one
## already there (a scroll) one more. A shape that goes off along edges
## (Lightning) steps to its next level's points instead
## ([method EdgeGoOff.points_for_level]). A step past [param value], or not
## [param pickable]: the socket as it stands.
static func _step(f: Field, id: StringName, value: int, pickable: bool) -> Array:
	var current := f.forged()
	if not pickable:
		return current
	if current[0] != id:
		return [id, 1]
	var next: int = _next_level_points(current[1]) if f.climbs(id) else current[1] + 1
	return [id, next] if next <= value else current


## What element socket [param field] of [param plan] would hold after one step
## of the element in it, as `[id, points]`: up ([method _step]) for a
## [param direction] above 0, else one down, a point or a climbing shape's whole
## level, to `[&"", 0]` from the lowest. An empty socket takes no step, and a
## step up the wedge's offer does not pay leaves the socket as it stands; a step
## down is never refused. `[&"", 0]` for a plan with no such field.
static func stepped_after(plan: AttackPlan, field: int, direction: int) -> Array:
	var f := field_of(plan, field)
	if f == null:
		return [&"", 0]
	var current := f.forged()
	var id: StringName = current[0]
	var points: int = current[1]
	if points <= 0:
		return current
	if direction > 0:
		for e in field_entries(plan, field):
			if e.id == id:
				return _step(f, id, e.value, e.is_pickable())
		return current
	var below := EdgeGoOff.points_for_level(EdgeGoOff.level_for_points(points) - 1) \
			if f.climbs(id) else points - 1
	return [id, below] if below > 0 else [&"", 0]


## Step the element in element socket [param field] of [param plan] up or down
## by one: write what [method stepped_after] answers. True iff the plan changed.
static func step_element(plan: AttackPlan, field: int, direction: int) -> bool:
	var f := field_of(plan, field)
	if f == null:
		return false
	var after := stepped_after(plan, field, direction)
	if after == f.forged():
		return false
	return f.write(after[0], after[1])


## The points of the level above the one [param points] buys.
static func _next_level_points(points: int) -> int:
	return EdgeGoOff.points_for_level(EdgeGoOff.level_for_points(points) + 1)


## [param spell]'s authored default for element socket [param field] — what an
## unforged infusion answers ([method Infusion.shape_of] / [method Infusion.ride_of]).
static func default_of(spell: SpellDef, field: int) -> StringName:
	var bare := Infusion.innate(spell)
	return bare.shape_of(spell) if field == SHAPE_SOCKET else bare.ride_of(spell)


## The wedges element socket [param field] of [param plan] offers: every
## [ElementRoster] element the field offers ([method Field.offers]), in roster
## order, then a [constant CLEAR] wedge while something sits here. `value` =
## [method Field.budget] (the pool less what the plan spends on it elsewhere),
## `checked` = in this socket, `mark` = adds / replaces against
## [method Field.default_id] (none against an empty default),
## `disabled_reason` = [method Field.refusal], else nothing left in the pool,
## `hub_text` = what a pick would do ([method _hub_line]). Empty for a
## plan with no such field.
static func field_entries(plan: AttackPlan, field: int) -> Array[AspectWheelEntry]:
	var out: Array[AspectWheelEntry] = []
	var f := field_of(plan, field)
	if f == null:
		return out
	var forged := f.forged()
	var default_id := f.default_id()
	var default_element := ElementRoster.shared().by_id(default_id)
	for element in ElementRoster.shared().elements:
		if element == null or not f.offers(element.id()):
			continue
		var id := element.id()
		var entry := AspectWheelEntry.new(id, element.identity, f.budget(id))
		entry.checked = forged[0] == id and forged[1] > 0
		if default_element != null:
			entry.mark = AspectWheelEntry.MARK_ADDS if id == default_id \
					else AspectWheelEntry.MARK_REPLACES
		var refusal := f.refusal(id)
		if not refusal.is_empty():
			entry.disabled_reason = refusal
		elif entry.value <= 0:
			entry.disabled_reason = none_left(element)
		entry.hub_text = _hub_line(f, element, entry)
		out.append(entry)
	if forged[1] > 0:
		var none := AspectWheelEntry.new(CLEAR, null, 0)
		none.hub_text = "clear" if default_element == null else "clear (back to %s)" % default_element.identity.noun
		none.glyph = AspectWheelEntry.GLYPH_CLEAR
		out.append(none)
	return out


## What the hub says over [param element]'s wedge [param entry] of [param f]'s
## socket — the pick ([method _picked]) in a few words, each a default text:
## "Fire 0 → 1 · 6 left" for a pick that would be taken (the socket's points of
## it now and after, and what the offer keeps past it), so never for the element
## already in the socket. For that one:
## "4 more for level 4" for a climbing shape whose next level is past the offer
## but within the pool's cap ([method Field.reachable]); "Fire 7 · all 7 in"
## with the whole offer in the socket; else the points in and what is left,
## "Lightning 6 · 2 left".
static func _hub_line(f: Field, element: Element, entry: AspectWheelEntry) -> String:
	var id := element.id()
	var noun := element.identity.noun
	var own := f.own(id)
	var after: Array = _picked(f, id, entry.value, entry.is_pickable())
	if after[0] == id and after[1] != own:
		return "%s %d → %d · %d left" % [noun, own, after[1], entry.value - after[1]]
	if own > 0 and f.climbs(id):
		var next := _next_level_points(own)
		if next > entry.value and f.reachable(id, next):
			return "%d more for level %d" % [next - own, EdgeGoOff.level_for_points(next)]
	if own > 0 and own >= entry.value:
		return "%s %d · all %d in" % [noun, own, own]
	return "%s %d · %d left" % [noun, own, maxi(0, entry.value - own)]


## Every aspect [param plan]'s caster holds above zero, in [AspectRoster] order,
## as offered to socket [param socket]: `value` = held, `checked` = sits in
## another socket, `disabled_reason` = refused by the spell or no capacity left,
## `hub_text` = the [InfusionExchange] line were it socketed here. A negative
## [param socket] is an element socket: [method field_entries]. An aspect
## socket is a cast's alone: any other plan offers none.
static func entries(plan: AttackPlan, socket: int) -> Array[AspectWheelEntry]:
	if socket < 0:
		return field_entries(plan, socket)
	var out: Array[AspectWheelEntry] = []
	var cast := plan as MagicAttackPlan
	if cast == null or cast.spell == null:
		return out
	var spell := cast.spell
	var order := cast.infusion.points.keys()
	for aspect in AspectRoster.shared().aspects:
		if aspect == null or aspect.stat == null:
			continue
		var held := AspectCurrency.cap_of(cast.attacker, aspect.stat.id)
		if held <= 0:
			continue
		var id := aspect.id()
		var entry := AspectWheelEntry.new(id, aspect.identity, held)
		var at := order.find(id)
		entry.checked = at >= 0 and at != socket
		var pts: int = cast.socket_points(cast.socket_order_with(socket, id)).get(id, 0)
		entry.hub_text = InfusionExchange.line(spell, id, pts)
		if Infusion.rate_of(spell, id) <= 0.0:
			entry.disabled_reason = "refused by %s" % spell.name
		elif pts <= 0:
			entry.disabled_reason = "At %s's infusion capacity (%d points)" \
					% [spell.name, maxi(0, cast.capacity())]
		out.append(entry)
	out.append_array(_element_entries(cast))
	return out


## Every [ElementRoster] count the caster holds (a default entity reads its `default_value`, even 0), after the aspects, in
## roster order: `identity` tints and badges the wedge, `hub_text` reads
## "Fire attunement: N". An element count is no infusion currency, so the wedge
## is shown but never pickable.
static func _element_entries(plan: MagicAttackPlan) -> Array[AspectWheelEntry]:
	var out: Array[AspectWheelEntry] = []
	for element in ElementRoster.shared().elements:
		if element == null or element.stat == null:
			continue
		var held := AspectCurrency.cap_of(plan.attacker, element.stat.id)
		var entry := AspectWheelEntry.new(element.id(), element.identity, held)
		entry.hub_text = "%s: %d" % [element.stat.display_name, held]
		entry.disabled_reason = "%s is not infusable" % element.stat.display_name
		out.append(entry)
	return out
