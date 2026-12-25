class_name ScoutShotPlan
extends RangedAttackPlan

## The Scout action: a ranged launch of its own kind, whose arrows light their
## target and do nothing else. It shares the volley's leaves, firing schedule
## and quiver draw, and answers five things itself:
##
## - Target: any node, whoever owns it, allocated or not. A seat's plan (one
##   with [member AttackPlan.viewer_vision]) asks that the node be visible or
##   sensed; a decoded plan has no fog and skips that check (ADR 0035).
## - Reach: each leaf's `range` × [member ScoutStatus.shot_range_factor].
## - Price: no AP. At least one arrow, scout arrows only, within the scout
##   stock and the shots left on the reaching leaves. No element.
## - Volley count: none ([method counts_as_volley]), so `volleys_per_target`
##   neither counts nor refuses it.
## - Landing: each arrow lands its type's own rider and nothing else
##   ([method RangedDamageFormula.scout_arrow]); the one gate is that the firing
##   leaf is still allocated.
##
## The kind rides the wire ([constant KEY_KIND]), never a fog read: the host
## rebuilds this class from the dictionary and prices the launch the seat
## armed. See docs/domain/attack_plan_system.md, "The Scout action".

## The plan-dictionary key naming a ranged launch's kind. Absent on an
## ordinary volley.
const KEY_KIND := "kind"
const KIND := "scout"

## No scout arrow to fire: none in the quiver, or none in the arrow list. An
## empty list is never filled with base arrows.
const ERR_NO_SCOUTS := &'No scout arrows to fire'
## An arrow of another type in the list; one refusal, however many there are.
const ERR_NOT_SCOUTS := &'A Scout action fires scout arrows only'
const ERR_UNSEEN := &'Target is neither seen nor sensed'


func to_dict(graph: Graph) -> Dictionary:
	var d := super(graph)
	d[KEY_KIND] = KIND
	return d


static func from_dict(d: Dictionary, graph: Graph) -> ScoutShotPlan:
	var plan := ScoutShotPlan.new()
	plan._read_volley(d, graph)
	return plan


## The most scout arrows this action can fire at its target: the scout stock,
## within the shots left on the reaching leaves. 0 with no target.
func max_n() -> int:
	return mini(scout_stock(_quiver()), _shots_available())


## The arrow list as written: a Scout action has no bare default.
func effective_ammo() -> Array[Dictionary]:
	return ammo


## Nothing: stacks held on the plan never ride a Scout action, so its bill and
## its wire form carry none.
func effective_elements() -> ElementFields:
	return ElementFields.new()


func ap_cost() -> int:
	return 0


func counts_as_volley() -> bool:
	return false


## The multiple of a leaf's `range` a Scout action reaches: the knob on the
## scout arrow type's own status ([member ScoutStatus.shot_range_factor]). 1
## on a roster with no scout type, where nothing can fire anyway.
static func reach_factor() -> float:
	for type in _roster().types:
		if type == null:
			continue
		for effect in type.on_hit_effects:
			var def := effect.status_def() as ScoutStatus if effect != null else null
			if def != null:
				return def.shot_range_factor
	return 1.0


## The scout arrows [param quiver] holds, over every scout type.
static func scout_stock(quiver: Quiver) -> int:
	var stock := 0
	if quiver == null:
		return stock
	for type in _roster().types:
		if type != null and type.is_scout():
			stock += quiver.stock_of(type.id)
	return stock


## The one read the reaching leaves, the firing schedule and the range circles
## all follow.
func _leaf_range(node: SkillNode) -> float:
	return super(node) * reach_factor()


## Any node the viewing seat sees or senses; any node at all with no fog.
## Ownership is never read.
func _is_valid_target(node: SkillNode) -> bool:
	if node == null or attacker == null:
		return false
	return viewer_vision == null or viewer_vision.is_visible(node) \
			or viewer_vision.is_sensed(node)


func validate() -> Array[String]:
	var errors: Array[String] = []
	if target == null:
		errors.append(&'No target')
		return errors
	if not _is_valid_target(target):
		errors.append(ERR_UNSEEN)
	if get_reaching_firing_positions().is_empty():
		errors.append(&'No firing position can reach target')
		return errors
	if _shots_available() <= 0:
		errors.append(ERR_NO_SHOTS)
	var quiver := _quiver()
	if scout_stock(quiver) <= 0 or total() <= 0:
		errors.append(ERR_NO_SCOUTS)
	if not errors.is_empty():
		return errors
	errors.append_array(_composition_errors(quiver))
	if not _all_scouts():
		errors.append(ERR_NOT_SCOUTS)
	return errors


## Whether every type on the arrow list is a scout type.
func _all_scouts() -> bool:
	for entry in effective_ammo():
		if not _is_scout_type(StringName(entry.type)):
			return false
	return true


static func _is_scout_type(id: StringName) -> bool:
	var type := _roster().by_id(id)
	return type != null and type.is_scout()


## The target reads one role whoever owns it, and so does every candidate: a
## seen or sensed node some firing leaf's scout shot reaches is
## [code]IN_RANGE[/code], own, allied, hostile or unowned alike, so a mark
## never tells whose node it is. The firing leaves keep the volley's roles
## ([code]ORIGIN[/code] will fire, [code]CASTER[/code] could).
func get_node_role(node: SkillNode) -> HighlightRole:
	if node == null or attacker == null:
		return HighlightRole.NONE
	if target != null and node == target:
		return HighlightRole.HOSTILE_TARGET
	# The leaf list is rebuilt per call, so only an own node or a candidate
	# pays for it: an unseen node costs two fog reads and no walk.
	if node.owned_by == attacker and get_firing_positions().has(node):
		return HighlightRole.ORIGIN if _fires(node) else HighlightRole.CASTER
	if not _is_valid_target(node):
		return HighlightRole.NONE
	for leaf in get_firing_positions():
		if leaf.global_position.distance_to(node.global_position) <= _leaf_range(leaf):
			return HighlightRole.IN_RANGE
	return HighlightRole.NONE


## None: a Scout action counts toward no target's volleys.
func get_node_marks(_node: SkillNode) -> Vector2i:
	return Vector2i.ZERO


## A zero carrier and the scout type's own rider: no damage, no crit, no
## stacks rider, no gather.
func _loose(shot: FiringShot, key: float, hits: Array[HitInstance],
		_gather_cache: Dictionary, _pierce_cache: Dictionary, _stacks: OnHitEffect) -> void:
	var hit := RangedDamageFormula.scout_arrow(attacker, shot.firing_node, shot.target, shot.ammo_type)
	hit.source = self
	hit.structural_key = key
	hits.append(hit)
	RangedDamageFormula.ride_scout(hit, hits)
