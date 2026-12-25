class_name MeleeMemory
extends RefCounted

## An entity's melee "last choice" (see [SeatMemory]).

## The last blade this entity successfully launched, in the plan's own wire
## form ([method MeleeAttackPlan.to_dict]) so there is no second representation
## of a blade; only the stable ids and `swing_cw` are read back out, and a
## member gone from the board refuses the reform rather than shrinking the
## blade. Empty until a launch. Reform is not a command: it expands into an
## ordinary [MeleeAttackPlan] that launches through the normal path, so it adds
## no wire surface (docs/domain/multiplayer-sync-model.md).
var reform_slot: Dictionary = {}

## Sticky swing direction for the next [MeleeAttackPlan]
## ([member MeleeAttackPlan.swing_cw]); survives resets and re-arms.
var next_swing_cw: bool = false

## The Z–B favourites ([TempQuickbar]) — kept for the run, seat-local like the
## rest of this memory.
var quickbar := TempQuickbar.new()

## The wanted reach, in [method ElementFields.to_dict]'s form (as
## [member VolleyPreference.fields] keeps a volley's stacks): what the player
## last set in the tray's reach socket, so the shape entry alone; a swing's
## stacks are its addons. Only a pick, a scroll step or a clear there writes it
## ([method ArmedStack.write_wish]); a trim, a cleared pivot, a reset and a
## launch leave it alone. Every blade carries what the pools can pay of it
## beside its addons ([method ArmedStack.clamp_fields]).
static var fields: Dictionary = {}
