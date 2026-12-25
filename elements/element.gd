@tool
class_name Element
extends Resource

## One element as data (`docs/domain/elements.md`): a second axis beside
## [Aspect] — one count stat and a family of member statuses with fixed roles
## (the terrain stack, the movers) plus the ordered bands its terrain stack
## primes into. Authored as `elements/defs/<element>.tres` and listed on
## [ElementRoster]. The fields it shares with [Aspect] keep [Aspect]'s names;
## an element is not a parent of aspects and an aspect is not a member.

## The element — name, tint, icon ([code]Kind.ELEMENT[/code]). [method id] reads through it.
@export var identity: Identity = null
## The `<element>_element` count stat: its COUNT facet, no family parent.
@export var stat: StatDef = null
## The `<element>_pool` banked pool [member stat] pays into at turn start: its
## POOL facet. Read and spent through [ElementPool], never directly.
@export var pool: StatDef = null
## The one terrain stack (Heat, Cold, Charge) — side-less, read per node.
@export var terrain: StatusDef = null
## The element's sided movers (Frostbite joins Ice with #1444). Empty in v1.
@export var movers: Array[StatusDef] = []
## The attribute whose pool rolls this count ([code]Kind.ATTRIBUTE[/code]).
@export var school: Identity = null
## The look of an arrow that has none of its own (the base arrow) while its
## volley carries this element's stacks, in the [member terrain] stack's tint.
## Read by [ArrowVolleyCoordinator].
@export var arrow_look: PackedScene = null
## The one part this element adds to an arrow that keeps its type's own look
## under stacks: a scene whose root is an [ArrowPart] with
## [member ArrowPart.element_part] set, in the [member terrain] stack's tint.
## [member arrow_look] holds an instance of the same scene.
@export var arrow_part: PackedScene = null
## The element's [SkillNodeAddon] scene. Null until its addon cell lands (#1804).
@export var addon_scene: PackedScene = null
## Spells expressing the element. Empty until its spell cells land.
@export var spells: Array[SpellDef] = []
## Terrain decay per world turn below the first band (a knob; read by #1795).
@export_range(0, 100, 1, "or_greater") var decay_per_world_turn: int = 1
## The bands the terrain stack primes into, ascending. Nothing stores a band:
## #1794's band function reads this list against (count, T, k).
@export var bands: Array[ElementBand] = []
## Blast power per point of a cast's shape in this element, when its shape is
## a disc (Fire's; ADR 0084 §2): the shape's power is points × this, fed to
## [method DiscGoOff.shape_disc_radius]. Read by no other element. Tentative
## knob: 5 is a ballpark, not a fit. Editor feedback: the sandbox host's blast tab.
@export_range(0.5, 20.0, 0.25) var shape_power_per_point := 5.0


## A cast shape of [param points] in this element as disc power
## ([member shape_power_per_point] × points; 0 for no points).
func shape_power(points: int) -> float:
	return shape_power_per_point * maxi(points, 0)


func id() -> StringName:
	return identity.id if identity != null else &""
