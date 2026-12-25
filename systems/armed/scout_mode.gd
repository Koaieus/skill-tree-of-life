class_name ScoutMode
extends AttackArmMode

## Scout armed, no target yet: the seat's door onto the Scout action
## ([ScoutShotPlan]). A click on a seen or sensed node aims it and pushes
## [TargetMode]. The plan keeps `mode == RANGED` (a Scout action is a ranged
## launch of another kind), so this level is told from [RangedMode] by class
## and answers its own icon and tint.
##
## The level owns the one write to [member VisionSystem.pick_sensed], the lever
## that opens sensed outlines to a pick: up while this level holds a plan and
## its attacker's quiver holds a scout arrow, down the moment the last one is
## spent ([signal Quiver.bin_changed]) and when the level pops. VisionSystem
## owns the lever, this level the state; the plan never writes another
## system's state. With no scout arrow nothing is armed, so the re-arm that
## follows the last arrow's launch pops the level.

## The quiver whose [signal Quiver.bin_changed] the lever follows while this
## level stands: the one connected on push, and so the one disconnected on pop.
var _quiver: Quiver = null


func _init(p_ctl: PlayerInputController) -> void:
	super(p_ctl, BattleSystem.AttackMode.RANGED)


func on_pushed() -> bool:
	if not super():
		return false
	_quiver = _quiver_of(ctl.player)
	if _quiver != null:
		_quiver.bin_changed.connect(_on_bin_changed)
	return true


func on_popped() -> void:
	if _quiver != null and _quiver.bin_changed.is_connected(_on_bin_changed):
		_quiver.bin_changed.disconnect(_on_bin_changed)
	_quiver = null
	super()
	_sync_pick_sensed()


## Refused with no scout arrow to fire, before anything is minted.
func _request() -> bool:
	if ctl == null or ScoutShotPlan.scout_stock(_quiver_of(ctl.player)) <= 0:
		return false
	return super()


func _mint() -> AttackPlan:
	return BattleSystem.mint_scout_plan(ctl.player, ctl.vision_system)


func _on_plan_set() -> void:
	_sync_pick_sensed()


func _on_bin_changed(_type_id: StringName) -> void:
	_sync_pick_sensed()


func _sync_pick_sensed() -> void:
	var vision := ctl.vision_system if ctl != null else null
	if vision == null:
		return
	var armed := plan()
	vision.pick_sensed = armed != null \
			and ScoutShotPlan.scout_stock(_quiver_of(armed.attacker)) > 0


static func _quiver_of(entity: Entity) -> Quiver:
	if entity == null or entity.stat_board == null:
		return null
	return entity.stat_board.arrows as Quiver


func handle_left_click(node: SkillNode) -> bool:
	if plan() == null:
		return false
	if set_target(node):
		stack.push(TargetMode.new(self))
	return true


func set_target(node: SkillNode) -> bool:
	var p := plan() as ScoutShotPlan
	return p != null and p.set_target(node)


func reload() -> bool:
	ctl.request_reload()
	return true


## The Scouted status's own colour and glyph ([member
## VisionSystem.scouted_def]): what a scout arrow leaves is what the level
## wears. The ranged arm's with no fog system or no identity on the status.
func tint() -> Color:
	var def := _scouted_def()
	return def.tint if def != null and def.identity != null else super()


func icon() -> Texture2D:
	var def := _scouted_def()
	var glyph := def.icon if def != null else null
	return glyph if glyph != null else super()


func _scouted_def() -> ScoutStatus:
	return ctl.vision_system.scouted_def if ctl != null and ctl.vision_system != null else null
