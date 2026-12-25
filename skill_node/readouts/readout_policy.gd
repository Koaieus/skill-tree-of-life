@tool
class_name ReadoutPolicy
extends Resource

## One board's say over every on-node readout: off / auto / on per readout id.
## AUTO is the readout's own contextual rule; ON forces it, OFF hides it. Fog
## overrides all three — that rule lives in [ReadoutGate], not here. Knows
## nothing about nodes or layers. A [Graph] holds the board's one policy
## ([method Graph.get_readout_policy]). Presentation only: never saved.
## See docs/domain/node-readouts.md.

enum Mode { OFF, AUTO, ON }

## The on-node readout ids. A new readout declares its id here and lists it in
## [constant ON_NODE_IDS].
const HEALTH_BAR := &"health_bar"
const STATUS_BLIPS := &"status_blips"
const TERRAIN_BARS := &"terrain_bars"
const CATALYST := &"catalyst"
const CORE_HEALTH_BAR := &"core_health_bar"
const SHOT_PIPS := &"shot_pips"
const HP_NUMBERS := &"hp_numbers"
const ELEMENT_GAIN := &"element_gain"
const ON_NODE_IDS: Array[StringName] = [HEALTH_BAR, STATUS_BLIPS, TERRAIN_BARS,
		CATALYST, CORE_HEALTH_BAR, SHOT_PIPS, HP_NUMBERS, ELEMENT_GAIN]

## Readout id → mode. An id absent here reads [constant Mode.AUTO].
@export var modes: Dictionary[StringName, Mode] = {}


func mode_of(id: StringName) -> Mode:
	return modes.get(id, Mode.AUTO)


## Emits [signal Resource.changed] only when the mode actually moved.
func set_mode(id: StringName, mode: Mode) -> void:
	if mode_of(id) == mode:
		return
	modes[id] = mode
	emit_changed()
