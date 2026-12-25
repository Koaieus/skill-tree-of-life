class_name AttackPlanCodec
extends RefCounted

## Mode -> concrete type dispatch for [AttackPlan] deserialization (#511).
##
## Separate from [AttackPlan] for the same reason [CommandCodec] is separate
## from [Command]: `MeleeAttackPlan extends AttackPlan` while `AttackPlan`
## names `MeleeAttackPlan` is a parse-time cycle in GDScript. The per-type
## `static from_dict` stays on each plan where it belongs. If you see "Could
## not find type MeleeAttackPlan" here, that is the cycle talking, not a stale
## class cache — do not reach for `mise run refresh`.
##
## Encoding needs no dispatch at all: `plan.to_dict(graph)`.
##
## [param graph] is not optional anywhere here. A plan's wire form is nothing
## but ids, and only a [Graph] can turn those back into the live
## [SkillNode]s / [Entity] the rebuilt plan needs. [param catalog] resolves a
## melee plan's temp-upgrade kinds and [param spell_catalog] a magic plan's
## spell — pass the composing scene's.


## Rebuild a plan from its wire form. Returns null on an unknown or missing
## mode rather than half-building something a launch would then act on.
static func from_dict(d: Dictionary, graph: Graph,
		catalog: TempUpgradeCatalog = null, spell_catalog: SpellCatalog = null) -> AttackPlan:
	if d.is_empty():
		return null
	match int(d.get("mode", BattleSystem.AttackMode.NONE)):
		BattleSystem.AttackMode.MELEE:
			return MeleeAttackPlan.from_dict(d, graph, catalog)
		BattleSystem.AttackMode.RANGED:
			return _ranged_from_dict(d, graph)
		BattleSystem.AttackMode.MAGIC:
			return MagicAttackPlan.from_dict(d, graph, spell_catalog)
	push_warning("AttackPlanCodec: unknown attack mode %s" % d.get("mode"))
	return null


## A ranged launch by its kind ([constant ScoutShotPlan.KEY_KIND]): no key is
## an ordinary volley, so a plan dictionary written before the key existed
## still decodes. A kind nobody knows is refused like an unknown mode, never
## read as a volley.
static func _ranged_from_dict(d: Dictionary, graph: Graph) -> AttackPlan:
	if not d.has(ScoutShotPlan.KEY_KIND):
		return RangedAttackPlan.from_dict(d, graph)
	var kind := str(d[ScoutShotPlan.KEY_KIND])
	if kind == ScoutShotPlan.KIND:
		return ScoutShotPlan.from_dict(d, graph)
	push_warning("AttackPlanCodec: unknown ranged kind %s" % kind)
	return null
