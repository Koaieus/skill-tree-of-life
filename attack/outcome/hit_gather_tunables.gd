@tool
class_name HitGatherTunables
extends Resource

## The land-time gather's tunables ([HitGather], #1798). One default
## (`hit_gather_tunables.tres`) is what the gather preloads; a test hands the
## gather its own instance through [member HitGather.tunables].


## The dual-reach dedupe (ADR 0084 §5, ADR 0086 §3; the owner's tentative
## option 2 is `false`). Off, a node two reaches of one hit gather takes one
## entry per reach (concatenate). On, a reached node's entries of one hit and
## one generation merge into one entry at the sum of their shares: damage × Σs
## plus the summed own damages, riders ceil(r × Σs); a copy plants none of the
## hit's element stacks, merged or not. It never merges the hit node's landings
## (the head and its centre copies). It runs over every reach list, whatever
## produced it, so it also decides a cast's shape against another element's
## go-off (#1812). Tentative: entries of different generations stay separate,
## the own damages sum, a merged entry keeps the first list's mark. An
## inspector bool, no editor feedback (no live go-off yet).
@export var dedupe_dual_reach := false

## What a swing's reach adds, as a share (tentative, easy to change): a copy
## made by a go-off that a vertex contact's stamped reach took part in, one
## summed with a primed vertex's copy included, lands at the go-off's own
## [member GoOff.share] times this, its riders rounded up as every copy's are.
## A second factor beside that export, never the export itself: 1.0 leaves the
## go-off's share alone. [SwingResolve] stamps it on every vertex contact of a
## swing with a reach ([member HitInstance.cast_shape_share]) at resolve, on
## the authority, so there is nothing to redraw. It never scales the contact's
## own landing, a go-off's own damage, or a cast's shape.
@export_range(0.0, 1.0, 0.05) var swing_shape_share := 1.0

## The stacks one point of a volley's stacks plants with every arrow (tentative,
## easy to change): an arrow plants floor(points × this) of the stack element's
## terrain where it lands ([method RangedAttackPlan.stacks_per_arrow]). The
## bill is the points whatever this says. 1.0 is a stack a point; under it the
## last odd points plant nothing. Read at resolve, on the authority, so there
## is nothing to redraw.
@export_range(0.0, 4.0, 0.25) var volley_stacks_per_point := 1.0
