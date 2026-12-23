class_name InfusionChoices
extends RefCounted

## The wedges an infusion socket's [AspectWheel] offers — statics over a
## [MagicAttackPlan]; the plan owns what an aspect pick would do
## ([method MagicAttackPlan.socket_order_with] / [method MagicAttackPlan.socket_points]).
## The one write here is [method pick_element], an element socket's pick.

## The shape socket's index: not one of the aspect sockets. Below −1, which
## stays "no socket" everywhere a socket index is read (a hover, a line).
const SHAPE_SOCKET := -2
## The ride socket's index: not one of the aspect sockets.
const RIDE_SOCKET := -3
## The id of an element chooser's "none" wedge: picking it clears the socket.
const CLEAR := &"__clear"


## Pick element [param id] in element socket [param field] ([constant SHAPE_SOCKET]
## or [constant RIDE_SOCKET]): a fresh element forges one point, a re-pick of
## the one already there one more, never past its offer ([method field_entries]'
## `value`). A shape that goes off along edges (Lightning) steps to its next
## level's points instead ([method EdgeGoOff.points_for_level]), and a level past
## the offer is not taken. [constant CLEAR] empties the socket. A greyed entry is
## a no-op. True iff the pick was taken.
static func _cast_pick_element(plan: MagicAttackPlan, field: int, id: StringName) -> bool:
	if plan == null or plan.spell == null:
		return false
	if id == CLEAR:
		if field == SHAPE_SOCKET:
			plan.set_shape(&"", 0)
		else:
			plan.set_ride(&"", 0)
		return true
	var entry: AspectWheelEntry = null
	for e in field_entries(plan, field):
		if e.id == id:
			entry = e
	if entry == null or not entry.is_pickable():
		return false
	var current := _forged(plan.infusion, field)
	var pts := 1
	if current[0] == id:
		if _steps_by_level(field, id):
			pts = _next_level_points(current[1])
			if pts > entry.value:
				return false
		else:
			pts = mini(current[1] + 1, entry.value)
	if field == SHAPE_SOCKET:
		plan.set_shape(id, pts)
	else:
		plan.set_ride(id, pts)
	return true


## The element [param field] forges on [param infusion] and its points, as
## `[id, points]`; `[&"", 0]` when none.
static func _forged(infusion: Infusion, field: int) -> Array:
	if field == SHAPE_SOCKET:
		return [infusion.shape_element, infusion.shape_points] if infusion.shape_points > 0 else [&"", 0]
	return [infusion.ride_element, infusion.ride_points] if infusion.ride_points > 0 else [&"", 0]


## Whether a re-pick of [param id] in element socket [param field] climbs level
## by level: a shape whose go-off runs along edges, whose effect moves only there.
static func _steps_by_level(field: int, id: StringName) -> bool:
	if field != SHAPE_SOCKET:
		return false
	var band := HitGather._shape_band(ElementRoster.shared().by_id(id))
	return band != null and band.go_off is EdgeGoOff


## The points of the level above the one [param points] buys.
static func _next_level_points(points: int) -> int:
	return EdgeGoOff.points_for_level(EdgeGoOff.level_for_points(points) + 1)


## [param spell]'s authored default for element socket [param field] — what an
## unforged infusion answers ([method Infusion.shape_of] / [method Infusion.ride_of]).
static func default_of(spell: SpellDef, field: int) -> StringName:
	var bare := Infusion.innate(spell)
	return bare.shape_of(spell) if field == SHAPE_SOCKET else bare.ride_of(spell)


## The wedges element socket [param field] offers: every [ElementRoster]
## element, in roster order, then a [constant CLEAR] wedge while something is
## forged here. `value` = what the element's pool holds
## ([method ElementPool.held]) less what the OTHER socket spends on it ([method Infusion.spent_on] less this socket's own),
## `checked` = forged here, `mark` = adds / replaces against [method default_of]
## (none against an empty default), `hub_text` = the noun and the value, led by
## the points still missing when the forged shape's next level is past the value,
## `disabled_reason` = the ride refused by the
## spell (rate 0; the ride socket only), or an Ice shape its concentrate row
## refuses (concentrate-kind rate 0; the shape socket only), else nothing left
## in the pool.
static func _cast_field_entries(plan: MagicAttackPlan, field: int) -> Array[AspectWheelEntry]:
	var out: Array[AspectWheelEntry] = []
	if plan == null or plan.spell == null:
		return out
	var spell := plan.spell
	var forged := _forged(plan.infusion, field)
	var default_id := default_of(spell, field)
	var default_element := ElementRoster.shared().by_id(default_id)
	for element in ElementRoster.shared().elements:
		if element == null:
			continue
		var id := element.id()
		var own: int = forged[1] if forged[0] == id else 0
		var held := ElementPool.held(plan.attacker, id)
		var entry := AspectWheelEntry.new(id, element.identity,
				maxi(0, held - (plan.infusion.spent_on(id) - own)))
		entry.checked = own > 0
		var mark_text := ""
		if default_element != null:
			var adds := id == default_id
			entry.mark = AspectWheelEntry.MARK_ADDS if adds else AspectWheelEntry.MARK_REPLACES
			mark_text = " · %s %s" % ["adds to" if adds else "replaces",
					default_element.identity.noun]
		entry.hub_text = "%s: %d%s" % [element.identity.noun, entry.value, mark_text]
		if own > 0 and _steps_by_level(field, id):
			var next := _next_level_points(own)
			if next > entry.value:
				# First: the wheel's hub cuts a long line off at its end.
				entry.hub_text = "%d more for level %d · %s" % [next - own,
						EdgeGoOff.level_for_points(next), entry.hub_text]
		if field == RIDE_SOCKET and Infusion.rate_of(spell, id) <= 0.0:
			entry.disabled_reason = "refused by %s" % spell.name
		elif field == SHAPE_SOCKET and id == Infusion.ICE \
				and Infusion.rate_of(spell, id, Infusion.RowKind.CONCENTRATE) <= 0.0:
			entry.disabled_reason = "refused by %s" % spell.name
		elif entry.value <= 0:
			entry.disabled_reason = "no %s left" % element.identity.noun
		out.append(entry)
	if forged[1] > 0:
		var none := AspectWheelEntry.new(CLEAR, null, 0)
		none.hub_text = "clear" if default_element == null else "clear (back to %s)" % default_element.identity.noun
		out.append(none)
	return out


## Every aspect [param plan]'s caster holds above zero, in [AspectRoster] order,
## as offered to socket [param socket]: `value` = held, `checked` = sits in
## another socket, `disabled_reason` = refused by the spell or no capacity left,
## `hub_text` = the [InfusionExchange] line were it socketed here. A negative
## [param socket] is an element socket: [method field_entries].
static func _cast_entries(plan: MagicAttackPlan, socket: int) -> Array[AspectWheelEntry]:
	if socket < 0:
		return field_entries(plan, socket)
	var out: Array[AspectWheelEntry] = []
	if plan == null or plan.spell == null:
		return out
	var spell := plan.spell
	var order := plan.infusion.points.keys()
	for aspect in AspectRoster.shared().aspects:
		if aspect == null or aspect.stat == null:
			continue
		var held := AspectCurrency.cap_of(plan.attacker, aspect.stat.id)
		if held <= 0:
			continue
		var id := aspect.id()
		var entry := AspectWheelEntry.new(id, aspect.identity, held)
		var at := order.find(id)
		entry.checked = at >= 0 and at != socket
		var pts: int = plan.socket_points(plan.socket_order_with(socket, id)).get(id, 0)
		entry.hub_text = InfusionExchange.line(spell, id, pts)
		if Infusion.rate_of(spell, id) <= 0.0:
			entry.disabled_reason = "refused by %s" % spell.name
		elif pts <= 0:
			entry.disabled_reason = "At %s's infusion capacity (%d points)" \
					% [spell.name, maxi(0, plan.capacity())]
		out.append(entry)
	out.append_array(_element_entries(plan))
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


# STUB: the seam's names, inert, so the red tests parse.
class Field extends RefCounted:
	func forged() -> Array:
		return [&"", 0]
	func budget(_id: StringName) -> int:
		return 0
	func over(_id: StringName) -> int:
		return 0


static func field_of(_plan: AttackPlan, _field: int) -> Field:
	return null


static func pick_element(plan: AttackPlan, field: int, id: StringName) -> bool:
	return _cast_pick_element(plan as MagicAttackPlan, field, id)


static func field_entries(plan: AttackPlan, field: int) -> Array[AspectWheelEntry]:
	return _cast_field_entries(plan as MagicAttackPlan, field)


static func entries(plan: AttackPlan, socket: int) -> Array[AspectWheelEntry]:
	return _cast_entries(plan as MagicAttackPlan, socket)
