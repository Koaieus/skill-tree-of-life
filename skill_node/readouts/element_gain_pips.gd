@tool
class_name ElementGainPips
extends Control

@export_range(1, 3, 1, "or_greater") var groups_per_line: int = 1
@export_range(1, 30, 1, "or_greater") var max_pips_per_element: int = 10
var node_radius: float = 0.0
var clock := TweenClock.new()


func attach_node(_node: SkillNode) -> void:
	pass


func bind_board(_board: StatBoard) -> void:
	pass


func shown_counts() -> Dictionary[StringName, int]:
	return {}


func is_shown() -> bool:
	return false
