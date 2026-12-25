@tool
class_name ScoutBody
extends CommandTrayBodyBase
## The armed Scout action's tray content: the count of scout arrows on the
## volley bar, the pressed Scout button that puts the action away, Reset and
## Launch, and one line each for what is wrong and for the price. A Scout
## action carries no element and counts as no volley, so the body has no
## element socket and no volleys line; its price reads in scout arrows and
## leaf shots, the only two things it spends.
##
## The count is the plan's, never the seat's memory: an empty
## [member RangedAttackPlan.ammo] reads as one arrow, and every refresh writes
## the list back clamped to [method max_n], scout types in roster order. A
## plan the level re-armed after a launch therefore starts at one again. While
## the seat's own shot flies, and at its release, nothing is written: its bill
## is paid, and the bar holds what flew.
##
## The unpressed Scout button of the ranged body is painted from here too
## ([method paint_arm_button]), so both bodies give one answer to "can Scout
## be armed".
##
## Input: scroll on the bar ±1, `M` to max, `Enter` launches.

const _ROSTER: AmmoTypeRoster = preload("res://attack/ammo/ammo_type_roster.tres")
## Why the Scout button cannot arm, tentative texts.
const NO_SCOUTS := "No scout arrows in the quiver"
const NO_SHOTS := "No firing leaf has a shot left"
const ARM_TOOLTIP := "Arm Scout: fire scout arrows at any node you see or sense."
const ARMED_TOOLTIP := "Scout is armed. Press to put it away."
## Scout arrows in the shot, in the quiver; leaf shots it takes, shots left on
## the leaves that could fire it. Tentative text.
const PRICE_LINE := "%d of %d scout arrows · %d of %d leaf shots"

@onready var _volley_bar: VolleyBar = %VolleyBar
@onready var _scout_button: Button = %ScoutButton
@onready var _reset_button: Button = %ResetButton
@onready var _launch_button: LaunchAttackButton = %LaunchButton
@onready var _hint: Label = %Hint
@onready var _price_line: Label = %PriceLine

var _quiver: Quiver = null
var _refreshing := false
## `%Hint`'s authored text: what the line reads while nothing is wrong.
var _prompt := ""


func _ready() -> void:
	_prompt = _hint.text


func _on_bound() -> void:
	_scout_button.pressed.connect(_on_scout_pressed)
	_reset_button.pressed.connect(_reset_plan)
	_launch_button.pressed.connect(_on_launch_pressed)
	_volley_bar.step_requested.connect(_on_bar_step)
	_volley_bar.set_requested.connect(set_n)
	Events.volley_arrow_placed.connect(_volley_bar.on_arrow_placed)
	Events.volley_arrow_released.connect(_volley_bar.on_arrow_released)
	if _armed_stack != null:
		_armed_stack.attack_plan_state_changed.connect(_refresh)
	if _input_ctl != null:
		_input_ctl.player_can_act_changed.connect(_on_can_act_changed)
	_quiver = _player.stat_board.arrows as Quiver if _player != null and _player.stat_board != null else null
	if _quiver != null:
		_quiver.bin_changed.connect(_on_bin_changed)
	_refresh()


func teardown() -> void:
	if _scout_button.pressed.is_connected(_on_scout_pressed):
		_scout_button.pressed.disconnect(_on_scout_pressed)
	if _reset_button.pressed.is_connected(_reset_plan):
		_reset_button.pressed.disconnect(_reset_plan)
	if _launch_button.pressed.is_connected(_on_launch_pressed):
		_launch_button.pressed.disconnect(_on_launch_pressed)
	if _volley_bar.step_requested.is_connected(_on_bar_step):
		_volley_bar.step_requested.disconnect(_on_bar_step)
	if _volley_bar.set_requested.is_connected(set_n):
		_volley_bar.set_requested.disconnect(set_n)
	if Events.volley_arrow_placed.is_connected(_volley_bar.on_arrow_placed):
		Events.volley_arrow_placed.disconnect(_volley_bar.on_arrow_placed)
	if Events.volley_arrow_released.is_connected(_volley_bar.on_arrow_released):
		Events.volley_arrow_released.disconnect(_volley_bar.on_arrow_released)
	if _armed_stack != null and _armed_stack.attack_plan_state_changed.is_connected(_refresh):
		_armed_stack.attack_plan_state_changed.disconnect(_refresh)
	if _input_ctl != null and _input_ctl.player_can_act_changed.is_connected(_on_can_act_changed):
		_input_ctl.player_can_act_changed.disconnect(_on_can_act_changed)
	if _quiver != null and _quiver.bin_changed.is_connected(_on_bin_changed):
		_quiver.bin_changed.disconnect(_on_bin_changed)
	_quiver = null


func _on_can_act_changed(_can: bool) -> void:
	_refresh()


func _on_bin_changed(_type_id: StringName) -> void:
	_refresh()


# --- the arm button ---------------------------------------------------------

## Why Scout cannot be armed by [param plan]'s attacker, "" when it can: no
## scout arrow in its quiver, or no firing leaf with a shot left. [param plan]
## is any ranged plan of the seat's, whose leaves are the Scout action's too.
static func arm_refusal(plan: RangedAttackPlan) -> String:
	if plan == null or plan.attacker == null:
		return ""
	var board := plan.attacker.stat_board
	if ScoutShotPlan.scout_stock(board.arrows as Quiver if board != null else null) <= 0:
		return NO_SCOUTS
	for leaf in plan.get_firing_positions():
		if leaf.shots_left() > 0:
			return ""
	return NO_SHOTS


## Paint [param button] as the unpressed Scout button of a body that is not
## the Scout one: disabled, saying why, while Scout cannot be armed.
static func paint_arm_button(button: Button, plan: RangedAttackPlan, can_act: bool) -> void:
	var refusal := arm_refusal(plan)
	button.set_pressed_no_signal(false)
	button.disabled = plan == null or not can_act or not refusal.is_empty()
	button.tooltip_text = ARM_TOOLTIP if refusal.is_empty() else refusal


## A second press on the pressed button puts Scout away, as a second press on
## a lit tab does.
func _on_scout_pressed() -> void:
	_scout_button.set_pressed_no_signal(true)
	if _input_ctl != null:
		_input_ctl.arm_attack(BattleSystem.AttackMode.NONE)


# --- the count --------------------------------------------------------------

func _plan() -> ScoutShotPlan:
	return _armed_plan() as ScoutShotPlan


## The most arrows the count steps to: the plan's cap at its target
## ([method ScoutShotPlan.max_n]: the scout stock within the shots left on the
## reaching leaves), the scout stock alone while nothing is aimed.
func max_n() -> int:
	var plan := _plan()
	if plan == null:
		return 0
	return plan.max_n() if plan.target != null else ScoutShotPlan.scout_stock(_quiver)


## Scout arrows in the shot as the plan holds it.
func n() -> int:
	var plan := _plan()
	return plan.total() if plan != null else 0


## Set the count, clamped to 1..[method max_n]. Nothing moves while the seat's
## own shot flies.
func set_n(value: int) -> void:
	var plan := _plan()
	if plan == null or _is_own_launch_in_flight(BattleSystem.AttackMode.RANGED):
		return
	_refreshing = true
	_write(plan, value)
	_refreshing = false
	_refresh()


func adjust_n(delta: int) -> void:
	set_n(n() + delta)


## [param wanted] scout arrows as [param plan]'s list, at least one while the
## cap allows any. Written only when it differs, and announced by the plan.
func _write(plan: ScoutShotPlan, wanted: int) -> void:
	var cap := max_n()
	var list := _scouts(clampi(wanted, mini(1, cap), cap))
	if list != plan.ammo:
		plan.ammo = list
		plan.state_changed.emit()


## [param count] scout arrows drawn from the quiver's scout bins in roster
## order. Only scout types are ever listed.
func _scouts(count: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if _quiver == null:
		return list
	for t in _ROSTER.sorted():
		if count <= 0:
			break
		if not t.is_scout():
			continue
		var take := mini(count, _quiver.stock_of(t.id))
		if take > 0:
			list.append({"type": t.id, "count": take})
			count -= take
	return list


func _refresh() -> void:
	if _refreshing:
		return
	_refreshing = true
	var plan := _plan()
	var launching := _is_own_launch_in_flight(BattleSystem.AttackMode.RANGED)
	if plan != null and not launching and not _has_flown():
		_write(plan, maxi(plan.total(), 1))
	_paint(plan, launching)
	_refreshing = false


func _paint(plan: ScoutShotPlan, launching: bool) -> void:
	var has_target := plan != null and plan.target != null
	var count := n()
	var segments: Array[Dictionary] = []
	var leaves: Array[SkillNode] = []
	if plan != null:
		for entry in plan.ammo:
			if int(entry.count) > 0:
				segments.append({"type_id": StringName(entry.type), "count": int(entry.count)})
		if has_target:
			leaves = plan.get_reaching_firing_positions()
		else:
			leaves = plan.get_firing_positions()
	# A shot in flight HOLDS the bar: the drained slices stay until the first
	# refresh after control resumes.
	_volley_bar.set_volley(count, max_n(), PackedInt32Array(), segments, launching)
	_scout_button.set_pressed_no_signal(true)
	_scout_button.tooltip_text = ARMED_TOOLTIP
	var can_act := _input_ctl == null or _input_ctl.can_player_act()
	var errors: Array[String] = []
	if has_target:
		errors = plan.validate()
	_launch_button.set_enabled(has_target and errors.is_empty() and can_act)
	# Held while the shot flies, as the bar is: the armed plan's say against
	# the bins it left is not about the shot in the air.
	if launching:
		return
	var shots := 0
	for leaf in leaves:
		shots += leaf.shots_left()
	_hint.text = _prompt if errors.is_empty() else errors[0]
	_price_line.text = PRICE_LINE % [count, ScoutShotPlan.scout_stock(_quiver), count, shots]
	_price_line.tooltip_text = _price_line.text


# --- input ------------------------------------------------------------------

func _on_bar_step(delta: int, _by_wave: bool) -> void:
	adjust_n(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if _battle_system == null or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var plan := _plan()
	if plan == null:
		return
	match key.physical_keycode:
		KEY_M:
			set_n(max_n())
			get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER:
			if plan.is_valid() and (_input_ctl == null or _input_ctl.can_player_act()):
				_battle_system.launch_attack(plan)
				get_viewport().set_input_as_handled()


func _on_launch_pressed() -> void:
	_battle_system.launch_attack(_armed_plan())
