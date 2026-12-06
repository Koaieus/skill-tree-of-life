@tool
class_name ReadoutPolicy
extends Resource

enum Mode { OFF, AUTO, ON }

const HEALTH_BAR := &"health_bar"
const STATUS_BLIPS := &"status_blips"
const TERRAIN_BARS := &"terrain_bars"
const ON_NODE_IDS: Array[StringName] = [HEALTH_BAR, STATUS_BLIPS, TERRAIN_BARS]

@export var modes: Dictionary[StringName, Mode] = {}


func mode_of(_id: StringName) -> Mode:
	return Mode.OFF


func set_mode(_id: StringName, _mode: Mode) -> void:
	pass
