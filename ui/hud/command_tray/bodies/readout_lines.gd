class_name ReadoutLines
extends RefCounted

## The tray readouts' lines. A cast's ([method lines]) are one per aspect it lands, phrased as a
## behaviour change: `+ applies 95 poison stacks per hit (15 innate + 80
## infused)`. Socketed aspects first, in socket order (the insertion order of
## [member Infusion.points]), then the spell's innate-only aspects in authored
## order, then the shape line, then the ride line. Pure statics: the plan owns
## the points, [method Infusion.load_of] the load, [method
## StatusDef.stacks_per_hit] the per-hit fold and [InfusionExchange] the
## exchange text — nothing here derives a second number.
##
## Any plan's pool lines ([method pool_lines]) are one per element its bill
## draws on: the points held back and what the pool keeps. [method
## fill_pool_lines] shows them in a tray.


## What a line reads: an aspect, the cast's ride (an element's load, named by
## the terrain it plants), or its shape (the element, its points and the reach
## they buy: [method shape_reach]), or an element pool the plan draws on
## ([method pool_lines]).
enum Kind { ASPECT, RIDE, SHAPE, POOL }

## Loaded at the call, never preloaded: its script reads this class.
const _LINE_SCENE := "res://ui/hud/command_tray/bodies/crucible_readout_line.tscn"

## The ride line, tentative text: terrain token, stacks a landing plants, where
## they come from. Only a landing plants them, never a node the shape adds.
const RIDE_LINE := "+ plants {%s:%s} stacks on each node the cast lands on (%s)"
## Ends the line of a shape that covers nodes ([method ReadoutLine.covers_nodes]),
## tentative text: what those nodes take.
const COVERED_CLAUSE := ". Carries damage and aspect stacks, not the ride's"


## One aspect, the ride, the shape or a drawn pool in play.
class ReadoutLine extends RefCounted:
	var kind: Kind = Kind.ASPECT
	## The concept id (`&"poison"`); the element's for a ride, shape or pool line.
	var aspect_id: StringName = &""
	## Index of the socket holding this aspect, −1 for an innate-only aspect.
	var socket: int = -1
	## Points the cast spends on this aspect, or on the forged ride or shape
	## (0 when innate-only); a POOL line's are the points held back.
	var points: int = 0
	## What a POOL line's pool keeps past [member points]; negative when the
	## pool is short by that much. 0 else.
	var pool_left: int = 0
	## The spell's innate load of the concept, summed over its listed rows.
	var innate: int = 0
	## The load the spent points add: [method Infusion.gained].
	var infused: int = 0
	## Stacks one hit lands: `innate + infused` through the status's fold.
	var per_hit: float = 0.0
	## The status the concept lands: a ride's terrain; null for a shape.
	var status: StatusDef = null
	## A Lightning shape's level ([method EdgeGoOff.level_for_points]); 0 else.
	var shape_level: int = 0
	## Points a Lightning shape needs on top of [member points] for the next
	## level; 0 else, and at the last level its caster's pool can bank at its current cap.
	var shape_next_points: int = 0
	## A Fire shape's disc radius in node radii ([method
	## DiscGoOff.shape_disc_radius] of the shape alone at node radius 1); 0 else.
	var shape_radius: float = 0.0
	## An Ice shape's walk: the spell's `max_hops` and what the cut leaves of
	## it ([method LoadBag.hops_removed]); 0 else.
	var shape_hops_from: float = 0.0
	var shape_hops_to: int = 0
	## An Ice shape's payload multiplier ([method LoadBag.multiplier]); 1 else.
	var shape_multiplier: float = 1.0
	## Why the spell refuses its Ice shape; "" when it takes it.
	var shape_refused: String = ""
	## The shape's reach as prose, appended to the line, before [constant
	## COVERED_CLAUSE] when it [method covers_nodes]; "" for no reach.
	var shape_effect: String = ""

	## `innate + infused` — the plan's [method Infusion.load_of] entry.
	func total() -> int:
		return innate + infused

	## Whether the shape adds nodes around a landing (Fire's disc, Lightning's
	## level); an Ice shape cuts the walk and adds none.
	func covers_nodes() -> bool:
		return shape_level > 0 or shape_radius > 0.0

	## The behaviour-change line, as [BadgeText] (`{poison:4}` is the hoverable
	## concept token).
	func text() -> String:
		if kind == Kind.POOL:
			return "{%s}: %s held back, %s" % [aspect_id, ReadoutLines.counted(points, "point"),
					"%d left in the pool" % pool_left if pool_left >= 0 else "%d short" % -pool_left]
		if kind == Kind.SHAPE:
			if not shape_refused.is_empty():
				return "+ {%s} shape refused (%s): %s" % [aspect_id, ReadoutLines.counted(points, "point"), shape_refused]
			var head := "+ shapes the cast with {%s} (%s)" % [aspect_id, ReadoutLines.counted(points, "point")]
			if shape_effect.is_empty():
				return head
			return "%s: %s%s" % [head, shape_effect, COVERED_CLAUSE if covers_nodes() else ""]
		var parts: PackedStringArray = []
		if innate > 0:
			parts.append("%d innate" % innate)
		if kind == Kind.ASPECT and (infused > 0 or socket >= 0):
			parts.append("%d infused" % infused)
		if kind == Kind.RIDE:
			if infused > 0 or points > 0:
				parts.append("%d forged" % infused)
			return RIDE_LINE % [_token_of_status(),
					NumFmt.num(per_hit), " + ".join(parts)]
		return "+ applies {%s:%s} stacks per hit (%s)" % [aspect_id, NumFmt.num(per_hit),
				" + ".join(parts)]

	## The socket's or forged ride's exchange line ([method
	## InfusionExchange.line]); "" innate-only, for a shape (no shape row) and for
	## a pool.
	func exchange(spell: SpellDef) -> String:
		if kind == Kind.SHAPE or kind == Kind.POOL:
			return ""
		if kind == Kind.RIDE:
			return InfusionExchange.line(spell, aspect_id, points) if points > 0 else ""
		if socket < 0:
			return ""
		return InfusionExchange.line(spell, aspect_id, points)

	## The listed [AspectIntake] of [param spell] for this concept, or null;
	## an Ice shape line's is the concentrate row. Null for a pool line.
	func intake_of(spell: SpellDef) -> AspectIntake:
		if kind == Kind.POOL:
			return null
		if kind == Kind.SHAPE and aspect_id == Infusion.ICE:
			return Infusion.intake_of(spell, aspect_id, Infusion.RowKind.CONCENTRATE)
		return Infusion.intake_of(spell, aspect_id)

	## A ride names the terrain it plants: the status's identity token.
	func _token_of_status() -> StringName:
		if status != null and status.identity != null:
			return status.identity.id
		return aspect_id


## [param plan]'s lines as configured.
static func lines(plan: MagicAttackPlan) -> Array[ReadoutLine]:
	if plan == null or plan.spell == null:
		return for_infusion(null, null, null)
	return for_infusion(plan.spell, _board_of(plan), plan.infusion, plan.attacker)


## [param plan]'s lines were [param aspect_id] socketed at [param socket] —
## the write [method MagicAttackPlan.set_socket] would make, displacement and
## depth re-walk included, without making it.
static func preview(plan: MagicAttackPlan, socket: int, aspect_id: StringName) -> Array[ReadoutLine]:
	if plan == null or plan.spell == null:
		return for_infusion(null, null, null)
	var points := plan.socket_points(plan.socket_order_with(socket, aspect_id))
	return for_infusion(plan.spell, _board_of(plan), plan.infusion.rebuilt(plan.spell, points),
			plan.attacker)


## [param plan]'s lines were element [param id] picked in element socket
## [param field] ([constant InfusionChoices.SHAPE_SOCKET] or
## [constant InfusionChoices.RIDE_SOCKET]) — the write
## [method InfusionChoices.pick_element] would make
## ([method InfusionChoices.held_after]), on a copy of the infusion and never
## on the plan. A pick that is a no-op reads the plan as configured.
static func preview_field(plan: MagicAttackPlan, field: int, id: StringName) -> Array[ReadoutLine]:
	if plan == null or plan.spell == null:
		return for_infusion(null, null, null)
	if InfusionChoices.field_of(plan, field) == null:
		return lines(plan)
	var after := InfusionChoices.held_after(plan, field, id)
	var next := plan.infusion.rebuilt(plan.spell, plan.infusion.points)
	if field == InfusionChoices.SHAPE_SOCKET:
		next.set_shape(after[0], after[1])
	else:
		next.set_ride(after[0], after[1])
	return for_infusion(plan.spell, _board_of(plan), next, plan.attacker)


## One line per element [param plan]'s launch would take points from
## ([method AttackPlan.element_bill]), in bill order: held back, and
## [method ElementPool.held] less that. Read it before the launch pays — after,
## the bill is out of the pool already.
static func pool_lines(plan: AttackPlan) -> Array[ReadoutLine]:
	var out: Array[ReadoutLine] = []
	if plan == null or plan.attacker == null:
		return out
	var bill := plan.element_bill()
	for element in bill:
		var line := ReadoutLine.new()
		line.kind = Kind.POOL
		line.aspect_id = element
		line.points = bill[element]
		line.pool_left = ElementPool.held(plan.attacker, element) - bill[element]
		out.append(line)
	return out


## Show [param plan]'s [method pool_lines] in [param box], one row a line,
## replacing what it held; no line, or a null plan, hides it.
static func fill_pool_lines(box: Container, plan: AttackPlan) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for line in pool_lines(plan):
		var row := (load(_LINE_SCENE) as PackedScene).instantiate() as CrucibleReadoutLine
		box.add_child(row)
		row.bind(line, null, null)
	box.visible = box.get_child_count() > 0


## The notice over [param trims], a default text: "Lightning shape 3 of 6, Fire
## ride 0 of 3: waiting on the pools". Only a field a pool is still short of
## waits; "" when none does.
static func pool_notice_text(trims: Array[InfusionSocket.Trim]) -> String:
	var waiting := PackedStringArray()
	for t in trims:
		if t.short > 0:
			waiting.append("%s %s %d of %d" % [t.element.identity.noun, t.title.to_lower(),
					t.carried, t.wished])
	return "%s: waiting on the pools" % ", ".join(waiting) if not waiting.is_empty() else ""


## What a volley's stacks plant.
class VolleyStacks extends RefCounted:
	var status: StatusDef = null
	var per_arrow: int = 0
	var arrows: int = 0

	func total() -> int:
		return per_arrow * arrows


## What [param plan]'s stacks plant as composed: a point is one stack on every
## arrow. Null with no stacks carried (a scout shot carries none), no target aimed
## or no arrow, and with too few points for one stack ([method volley_too_few]).
static func volley_stacks(plan: RangedAttackPlan) -> VolleyStacks:
	var status := _volley_status(plan)
	if status == null or plan.stacks_per_arrow() <= 0:
		return null
	var out := VolleyStacks.new()
	out.status = status
	out.per_arrow = plan.stacks_per_arrow()
	out.arrows = plan.n()
	return out


## The status [param plan]'s points are for when they buy no stack of it
## ([method RangedAttackPlan.stacks_per_arrow] is 0), though the launch bills
## them. Null when they buy one, and wherever the volley carries nothing.
static func volley_too_few(plan: RangedAttackPlan) -> StatusDef:
	var status := _volley_status(plan)
	return status if status != null and plan.stacks_per_arrow() <= 0 else null


## The status of the element a composed volley at a target carries points of,
## or null.
static func _volley_status(plan: RangedAttackPlan) -> StatusDef:
	if plan == null or plan.target == null or plan.n() <= 0:
		return null
	var carried := plan.effective_elements()
	return status_of(null, carried.ride_element) if carried.ride_points > 0 else null


## "1 point", "3 points".
static func counted(count: int, noun: String) -> String:
	return "%d %s" % [count, noun if count == 1 else noun + "s"]


## The lines [param infusion] lands for [param spell] on [param board]'s fold.
## Aspects landing nothing, or with no status, are dropped; the ride's element
## (forged, else innate — a replaced one lands nothing) reads as one RIDE line,
## the forged shape as one SHAPE line, bounded by [param caster]'s pools
## ([method shape_reach]).
static func for_infusion(spell: SpellDef, board: StatBoard, infusion: Infusion,
		caster: Entity = null) -> Array[ReadoutLine]:
	var out: Array[ReadoutLine] = []
	if spell == null:
		return out
	if infusion == null:
		infusion = Infusion.innate(spell)
	var counts := infusion.load_of(spell)
	var innate_of: Dictionary[StringName, int] = {}
	for intake in spell.intakes:
		if intake != null and intake.identity != null:
			var id := intake.aspect_id()
			innate_of[id] = innate_of.get(id, 0) + intake.innate
	var order: Array[StringName] = []
	order.assign(infusion.points.keys())
	for id in counts:
		if not order.has(id):
			order.append(id)
	var sockets := infusion.points.keys()
	var ride: ReadoutLine = null
	for id in order:
		var total: int = counts.get(id, 0)
		var status := status_of(spell, id)
		if total <= 0 or status == null:
			continue
		var line := ReadoutLine.new()
		line.aspect_id = id
		line.socket = sockets.find(id)
		line.points = infusion.points.get(id, 0)
		line.innate = innate_of.get(id, 0)
		line.infused = total - line.innate
		line.status = status
		line.per_hit = status.stacks_per_hit(board, float(total))
		if Infusion.is_element(id):
			line.kind = Kind.RIDE
			line.points = infusion.ride_points if infusion.ride_element == id else 0
			ride = line
			continue
		out.append(line)
	var shape := infusion.shape_of(spell)
	if not shape.is_empty():
		var line := ReadoutLine.new()
		line.kind = Kind.SHAPE
		line.aspect_id = shape
		line.points = infusion.shape_points
		shape_reach(line, spell, infusion, caster)
		out.append(line)
	if ride != null:
		out.append(ride)
	return out


## Fill [param line]'s (a SHAPE line's) reach off the pure functions the gather
## reads, by element — the one place a shape's effect is phrased: Lightning's
## level ([method EdgeGoOff.level_for_points]) and the points to the next, unless
## [param caster]'s pool cannot bank them at its current cap ([method ElementPool.cap]);
## Fire's disc ([method DiscGoOff.shape_disc_radius] of the shape alone, at node
## radius 1, so in node radii — the seed's own radius scales it); Ice's cut and
## multiplier ([method LoadBag.hops_removed], [method LoadBag.multiplier] on
## [param infusion]'s bag — what [SpellResolver] reads), or why [param spell]
## refuses it. Any other element leaves the line at element and points.
static func shape_reach(line: ReadoutLine, spell: SpellDef = null, infusion: Infusion = null,
		caster: Entity = null) -> void:
	var element := ElementRoster.shared().by_id(line.aspect_id)
	if element == null:
		return
	match line.aspect_id:
		&"lightning":
			line.shape_level = EdgeGoOff.level_for_points(line.points)
			line.shape_effect = "level %d, every node within %d %s" % [
					line.shape_level, line.shape_level, "hop" if line.shape_level == 1 else "hops"]
			var next := EdgeGoOff.points_for_level(line.shape_level + 1)
			if caster == null or next <= ElementPool.cap(caster, line.aspect_id):
				line.shape_next_points = next - line.points
				line.shape_effect += " (%d more for level %d)" % [line.shape_next_points, line.shape_level + 1]
		&"fire":
			var disc := _disc_of(element)
			if disc == null:
				return
			line.shape_radius = disc.shape_disc_radius(element.shape_power(line.points), 0.0, 1.0)
			line.shape_effect = "a disc reaching %s node radii out" % NumFmt.num(snappedf(line.shape_radius, 0.1))
		&"ice":
			_ice_reach(line, spell, infusion)


## The Ice shape's walk: "6 hops → 3, seed ×2.5", or [member
## ReadoutLine.shape_refused] when [param spell] has nothing to cut or its
## concentrate row refuses (gain 0) and its innate cuts nothing either. No
## spell or walk, no reach.
static func _ice_reach(line: ReadoutLine, spell: SpellDef, infusion: Infusion) -> void:
	if spell == null or spell.propagation == null:
		return
	var hops := spell.propagation.max_hops
	line.shape_hops_from = hops
	var bag := infusion.bag(spell) if infusion != null else LoadBag.new()
	if hops <= 0.0:
		line.shape_refused = "%s has no hops to cut" % spell.name
	elif is_inf(hops):
		line.shape_refused = "%s walks unbounded" % spell.name
	elif Infusion.rate_of(spell, Infusion.ICE, Infusion.RowKind.CONCENTRATE) <= 0.0 \
			and bag.hops_removed(hops) == 0:
		line.shape_refused = "%s takes no Ice shape" % spell.name
	if not line.shape_refused.is_empty() or infusion == null:
		return
	line.shape_hops_to = int(hops) - bag.hops_removed(hops)
	line.shape_multiplier = bag.multiplier(hops)
	line.shape_effect = "%d %s → %d, seed ×%s" % [int(hops), "hop" if int(hops) == 1 else "hops",
			line.shape_hops_to, NumFmt.num(line.shape_multiplier)]


## [param element]'s first band [DiscGoOff] (Fire's Burning disc), or null —
## the band the gather's Fire shape answers through.
static func _disc_of(element: Element) -> DiscGoOff:
	for band in element.bands:
		if band != null and band.go_off is DiscGoOff:
			return band.go_off
	return null


## The status concept [param id] lands as on [param spell] — [method
## Infusion.status_of], so a ride row keyed by element resolves its `plants`
## (or its element's terrain status), not a lookup by [param id].
static func status_of(spell: SpellDef, id: StringName) -> StatusDef:
	return Infusion.status_of(spell, id)


static func _board_of(plan: MagicAttackPlan) -> StatBoard:
	return plan.attacker.stat_board if plan.attacker != null else null
