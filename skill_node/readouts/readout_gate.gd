class_name ReadoutGate
extends RefCounted

signal shown_changed(shown: bool)


func _init(_layer: CanvasItem, _id: StringName, _node: SkillNode, _clock: TweenClock,
		_fade_in: float = 0.12, _fade_out: float = 0.45, _hover_counts: bool = true) -> void:
	pass


func set_wants(_wants: bool) -> void:
	pass


func is_shown() -> bool:
	return false
