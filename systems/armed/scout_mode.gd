class_name ScoutMode
extends AttackArmMode

## Scout armed, no target yet.


func _init(p_ctl: PlayerInputController) -> void:
	super(p_ctl, BattleSystem.AttackMode.RANGED)
