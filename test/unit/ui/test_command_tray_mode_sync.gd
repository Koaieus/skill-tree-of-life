extends GutTest
## #464: two CommandTray mode buttons could be lit at once / the wrong one lit.
##
## Root cause (confirmed by repro, not just the original diagnosis): an arm request
## (`PlayerInputController.arm_attack`) silently drops — mid-swing,
## since `is_launching` flips true with no signal of its own
## (`player_input_controller.gd:220-226`) — never fires `attack_plan_changed`,
## so `AttackModeBar.set_active_mode` never runs and the native click's own
## visual is left showing a mode that was never actually armed.
##
## Exercises the REAL [Button]/[ButtonGroup] pair, not a mock: assigning
## `button_pressed` (unlike `set_pressed_no_signal`) goes through Godot's own
## exclusivity pass, same as an actual click.

const _COMMAND_TRAY_SCENE := preload("res://ui/hud/command_tray/command_tray.tscn")

var _world: TestWorld
var _graph: Graph
var _alloc: AllocationSystem
var _battle: BattleSystem
var _tm: TurnManager
var _ctl: PlayerInputController
var _player: Entity
var _tray: CommandTray
var _bar: AttackModeBar


func before_each() -> void:
	var world := TestWorld.create(self)
	_world = world
	_graph = world.graph
	var nodes := world.build([[0, 1], [1, 2]])
	_alloc = world.allocator()

	_tm = autofree(TurnManager.new())
	add_child(_tm)

	_battle = autofree(BattleSystem.new())
	_battle.graph = _graph
	_battle.turn_manager = _tm
	add_child(_battle)

	_player = world.add_entity("Player")

	await get_tree().process_frame

	_player.core_location = nodes[0]
	_alloc.force_allocate(_player, nodes[0])
	_alloc.force_allocate(_player, nodes[1])

	_tm.start_turn(_player)
	_player.stat_board.action_points.restore_to_full()

	_ctl = PlayerInputController.new()
	_ctl.graph = _graph
	_ctl.allocation_system = _alloc
	_ctl.battle_system = _battle
	_ctl.turn_manager = _tm
	_ctl.player = _player
	add_child_autofree(_ctl)

	_tray = _COMMAND_TRAY_SCENE.instantiate()
	add_child_autofree(_tray)
	_tray.bind(_battle, _ctl)
	_tray.set_player(_player)
	_bar = _tray.attack_mode_bar


func _buttons() -> Array[AttackModeButton]:
	var out: Array[AttackModeButton] = []
	for b in _bar.get_children():
		if b is AttackModeButton:
			out.append(b)
	return out


func _pressed_count() -> int:
	var n := 0
	for b in _buttons():
		if b.button_pressed:
			n += 1
	return n


func _by_mode(mode: BattleSystem.AttackMode) -> AttackModeButton:
	for b in _buttons():
		if b.attack_mode == mode:
			return b
	return null


## Real-click stand-in: flips the native `button_pressed` property (enforces
## ButtonGroup exclusivity, unlike `set_pressed_no_signal`) then fires the raw
## `pressed` signal the bar listens to — the same pair a real mouse click
## produces, without needing a SubViewport (`.claude/rules/testing.md`).
func _click(btn: AttackModeButton) -> void:
	btn.button_pressed = true
	btn.pressed.emit()


func _lit_mode() -> BattleSystem.AttackMode:
	for b in _buttons():
		if b.button_pressed:
			return b.attack_mode
	return BattleSystem.AttackMode.NONE


func test_exactly_one_lit_across_a_mix_of_clicks() -> void:
	_click(_by_mode(BattleSystem.AttackMode.MELEE))
	assert_eq(_pressed_count(), 1, "after arming melee")
	assert_eq(_lit_mode(), BattleSystem.AttackMode.MELEE)

	_click(_by_mode(BattleSystem.AttackMode.RANGED))
	assert_eq(_pressed_count(), 1, "after switching to ranged")
	assert_eq(_lit_mode(), BattleSystem.AttackMode.RANGED)

	# Programmatic call (a peer's confirmed state, a hot-seat resync, ...).
	_bar.set_active_mode(BattleSystem.AttackMode.MAGIC)
	assert_eq(_pressed_count(), 1, "after a programmatic set_active_mode")
	assert_eq(_lit_mode(), BattleSystem.AttackMode.MAGIC)


func test_reclick_active_tab_cancels_to_manage_without_double_lighting() -> void:
	_click(_by_mode(BattleSystem.AttackMode.RANGED))
	_click(_by_mode(BattleSystem.AttackMode.RANGED))
	assert_eq(_pressed_count(), 1, "cancel must not leave two lit")
	assert_eq(BattleSystem.AttackMode.NONE, _attack_mode())
	assert_eq(_lit_mode(), BattleSystem.AttackMode.NONE, "Manage reads as mode NONE")


## 0 AP is no longer a flow condition (a volley costs 0 AP, #957): the
## request lands, and the bar lights the mode it landed on. The
## "rejected request leaves the bar on the armed mode" property lives on in
## the is_launching case below.
func test_request_at_zero_ap_lands_and_lights_the_new_mode() -> void:
	_click(_by_mode(BattleSystem.AttackMode.MELEE))
	assert_eq(BattleSystem.AttackMode.MELEE, _attack_mode())

	_player.stat_board.action_points.base_value = 0.0
	_ctl.player_can_act_changed.emit(_ctl.can_player_act())  # HudRoot's real gate path

	_click(_by_mode(BattleSystem.AttackMode.RANGED))

	assert_eq(_pressed_count(), 1)
	assert_eq(BattleSystem.AttackMode.RANGED, _attack_mode(),
			"0 AP does not drop a mode request — ranged is free")
	assert_eq(_lit_mode(), BattleSystem.AttackMode.RANGED)


func test_click_during_is_launching_does_not_desync_the_bar() -> void:
	_click(_by_mode(BattleSystem.AttackMode.MELEE))
	assert_eq(BattleSystem.AttackMode.MELEE, _attack_mode())

	# is_launching flips true with no signal of its own — the exact gap #464
	# lives in — so the bar is deliberately left ENABLED here, same as
	# production for the one frame between launch start and the swing's
	# post-await _reset().
	_battle.is_launching = true
	_click(_by_mode(BattleSystem.AttackMode.RANGED))

	assert_eq(_pressed_count(), 1)
	assert_eq(BattleSystem.AttackMode.MELEE, _attack_mode(),
			"the request must have been silently dropped (is_launching)")
	assert_eq(_lit_mode(), BattleSystem.AttackMode.MELEE,
			"REGRESSION: the bar must not show Ranged lit while Melee is still armed")


## The armed attack level's mode, NONE with no attack level on the branch.
func _attack_mode() -> BattleSystem.AttackMode:
	var level := _ctl.armed_stack.find(AttackArmMode) as AttackArmMode
	return level.mode if level != null else BattleSystem.AttackMode.NONE


# ── Scout: a level and a body of its own, and no tab ────────────────────────

const _MANAGE_BODY := "res://ui/hud/command_tray/bodies/manage_body.tscn"
const _RANGED_BODY := "res://ui/hud/command_tray/bodies/ranged_body.tscn"
const _SCOUT_BODY := "res://ui/hud/command_tray/bodies/scout_body.tscn"


func _hold_a_scout() -> void:
	assert_eq(_player.stat_board.arrows.add(&"scout", 1), 1, "fixture: one scout arrow in the quiver")


func _attack_level() -> AttackArmMode:
	return _ctl.armed_stack.find(AttackArmMode) as AttackArmMode


## The scene the tray's live body was built from.
func _body_scene() -> String:
	return _tray.body().scene_file_path if _tray.body() != null else ""


func _scout_button() -> Button:
	return _tray.body().get_node("%ScoutButton") as Button


## A click on a toggle button: the native flip, then the raw `pressed`.
func _press(btn: Button) -> void:
	btn.button_pressed = not btn.button_pressed
	btn.pressed.emit()


func test_scout_swaps_the_level_and_the_body_and_lights_no_tab() -> void:
	_hold_a_scout()
	_click(_by_mode(BattleSystem.AttackMode.RANGED))
	assert_true(_attack_level() is RangedMode, "Ranged arms the ranged level")
	assert_eq(_body_scene(), _RANGED_BODY)
	assert_eq(_lit_mode(), BattleSystem.AttackMode.RANGED)
	assert_false(_scout_button().disabled, "fixture: Scout can be armed")
	assert_false(_scout_button().button_pressed, "unpressed in the ranged body")

	_press(_scout_button())
	assert_true(_attack_level() is ScoutMode, "the Scout button arms the Scout level")
	assert_eq(_body_scene(), _SCOUT_BODY)
	assert_eq(_pressed_count(), 0, "no tab is lit")
	assert_true(_scout_button().button_pressed, "the pressed Scout button says what is armed")

	_click(_by_mode(BattleSystem.AttackMode.RANGED))
	assert_true(_attack_level() is RangedMode, "a press on the Ranged tab asks for Ranged")
	assert_eq(_body_scene(), _RANGED_BODY)
	assert_eq(_pressed_count(), 1)
	assert_eq(_lit_mode(), BattleSystem.AttackMode.RANGED)


func test_arm_scout_while_scout_is_armed_keeps_the_plan() -> void:
	_hold_a_scout()
	assert_true(_ctl.arm_scout(), "fixture: Scout arms")
	var plan := _ctl.armed_stack.attack_plan()
	var body := _tray.body()
	assert_true(plan is ScoutShotPlan)
	assert_true(_ctl.arm_scout(), "a repeat request stays armed")
	assert_same(_ctl.armed_stack.attack_plan(), plan, "on the same plan object")
	assert_same(_tray.body(), body, "and the same body")


func test_a_second_press_on_the_scout_button_goes_back_to_manage() -> void:
	_hold_a_scout()
	_click(_by_mode(BattleSystem.AttackMode.RANGED))
	_press(_scout_button())
	assert_true(_attack_level() is ScoutMode, "fixture: Scout is armed")
	_press(_scout_button())
	assert_null(_attack_level(), "no attack level is left")
	assert_eq(_body_scene(), _MANAGE_BODY)
	assert_eq(_pressed_count(), 1, "Manage alone is lit")
	assert_eq(_lit_mode(), BattleSystem.AttackMode.NONE)


func test_the_manage_tab_puts_scout_away() -> void:
	_hold_a_scout()
	assert_true(_ctl.arm_scout(), "fixture: Scout arms")
	_click(_by_mode(BattleSystem.AttackMode.NONE))
	assert_null(_attack_level(), "no attack level is left")
	assert_eq(_body_scene(), _MANAGE_BODY)


func test_set_player_while_scout_is_armed_rebuilds_the_scout_body() -> void:
	_hold_a_scout()
	assert_true(_ctl.arm_scout(), "fixture: Scout arms")
	var before := _tray.body()
	assert_eq(_body_scene(), _SCOUT_BODY)
	_tray.set_player(_world.add_entity("Other"))
	assert_ne(_tray.body(), before, "the body is rebuilt for the new player")
	assert_eq(_body_scene(), _SCOUT_BODY, "from the Scout body's scene, not the ranged one")
