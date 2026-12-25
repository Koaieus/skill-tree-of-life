@tool
class_name MeleeBody
extends CommandTrayBodyBase
## Melee tab content (#114): blade-builder hint w/ [CapacityBlips] pips,
## Swing CW/CCW toggle, Launch. Only ever bound while [BattleSystem]'s
## attack mode is MELEE, so [member CommandTrayBodyBase._battle_system]'s
## plan is a [MeleeAttackPlan] whenever this body exists.
##
## %ReachSocket sets the swing's reach: the cast's socket scene and wheel
## (%ElementWheel), driven by one [InfusionSockets.Chooser] through
## [method InfusionChoices.field_of]. The seat remembers what the player last set
## there ([member MeleeMemory.fields]), and while a blade is up every refresh
## carries what the pools pay of it onto the plan ([method _carry_reach]).

## The prompt while the armed plan has no pivot; the scene authors the same text.
const PROMPT_NO_PIVOT := "Left-click one of your nodes to set the pivot."
## The prompt once a pivot is set; takes [method MeleeAttackPlan.max_blades].
const PROMPT_PIVOT := "Left-click connected nodes to grow the blade, up to %d. Right-click drops the pivot."

@onready var _hint: Label = %Hint
## One [CrucibleReadoutLine] per element pool the swing draws on; hidden at none.
@onready var _pool_lines: VBoxContainer = %PoolLines
## Why a picked blade is refused (and so has no ghost); hidden when it is not.
@onready var _reason: Label = %Reason
@onready var _blade_blips: CapacityBlips = %BladeBlips
@onready var _upgrade_blips: CapacityBlips = %UpgradeBlips
@onready var _count_label: Label = %CountLabel
@onready var _quickbar_row: HBoxContainer = %Quickbar
@onready var _swap_fan: CardFan = %SwapFan
@onready var _swing_button: Button = %SwingButton
@onready var _reform_button: Button = %ReformButton
@onready var _reset_button: Button = %ResetButton
@onready var _launch_button: LaunchAttackButton = %LaunchButton
@onready var _fuse_scrubber: FuseScrubber = %FuseScrubber
@onready var _receipt: HFlowContainer = %Receipt
@onready var _detail: AddonItem = %Detail
@onready var _reach_socket: InfusionSocket = %ReachSocket
@onready var _wheel: AspectWheel = %ElementWheel

var _chooser := InfusionSockets.Chooser.new()
var _pool_subs := SubBag.new()
## Held across [method _refresh] and an edit of the reach: a write to the plan
## announces at once, and that announcement must not refresh in the middle.
var _refreshing := false

## Blip tint per addon kind in the battle system's catalog — used for the
## upgrade-spend pips, the addon-outline decoration on blade-region pips and the
## card accent, so one colour means one addon kind everywhere in this panel.
## The colour is the addon scene's own authored [member SkillNodeAddon.tint]; the
## armed-mode badge reads the same field, so card and badge cannot drift apart.
static func _upgrade_color(scene: PackedScene) -> Color:
	return SkillNodeAddon.tint_of(scene)

## Force-hover refcounts, keyed by SkillNode — owned exclusively here, so the
## panel is the only thing that can leave a node forced-hovered. Cleared at the
## top of every _refresh() because a rebuilt grid frees the pip under the cursor
## without firing its mouse_exited (see CapacityBlips._teardown_children()).
##
## A COUNT rather than a single node (#718): a collapsed `◆ × N` chip hovers
## every node in its run at once, the same node can appear in both the blade and
## the spend grid, and a cost-2 upgrade binds its node to two spend pips. Any of
## those means "enter" can arrive twice for one node, and a plain set would let
## the first "exit" un-hover a node the cursor is still over.
var _hover_counts: Dictionary = {}


func _ready() -> void:
	_wheel.visible = false
	_chooser.wheel = _wheel
	_reach_socket.index = InfusionChoices.SHAPE_SOCKET
	var sockets: Array[InfusionSocket] = [_reach_socket]
	_chooser.sockets = sockets
	_reach_socket.toggled.connect(_on_reach_toggled)
	_reach_socket.cleared.connect(_on_reach_cleared)
	_reach_socket.stepped.connect(_on_reach_stepped)
	_wheel.picked.connect(_on_reach_picked)
	_wheel.dismissed.connect(_chooser.dismiss)


func _on_bound() -> void:
	_swing_button.pressed.connect(_on_swing_pressed)
	_reform_button.pressed.connect(_on_reform_pressed)
	_reset_button.pressed.connect(_reset_plan)
	_launch_button.pressed.connect(_on_launch_pressed)
	if _armed_stack != null:
		_armed_stack.attack_plan_state_changed.connect(_refresh)
	if _input_ctl != null:
		_input_ctl.player_can_act_changed.connect(_refresh.unbind(1))
		_input_ctl.temp_upgrade_arm_changed.connect(_refresh.unbind(1))
		# A card arms only on a Blade, which is pushed AFTER the pivot's
		# state_changed — the stack's own change is what re-reads it.
		if _input_ctl.armed_stack != null:
			_input_ctl.armed_stack.changed.connect(_refresh)
	_blade_blips.pip_clicked.connect(_on_pip_clicked)
	_blade_blips.pip_hover_changed.connect(_on_pip_hover_changed)
	_upgrade_blips.pip_hover_changed.connect(_on_pip_hover_changed)
	_fuse_scrubber.edited.connect(_refresh)
	_fuse_scrubber.marker_hovered.connect(_on_fuse_marker_hovered)
	_swap_fan.picked.connect(_on_swap_picked)
	_swap_fan.dismissed.connect(_close_swap_fan)
	_quickbar = _input_ctl.temp_quickbar() if _input_ctl != null else TempQuickbar.new()
	if not _quickbar.changed.is_connected(_on_quickbar_changed):
		_quickbar.changed.connect(_on_quickbar_changed)
	_build_upgrade_buttons()
	_pool_subs.clear()
	InfusionChoices.watch_pools(_player, _pool_subs, _on_pool_changed)
	_refresh()


## An element pool moved: the sockets and an open wheel's offers follow it.
func _on_pool_changed() -> void:
	_refresh()
	_chooser.rebind()


func teardown() -> void:
	_pool_subs.clear()
	if _armed_stack != null and _armed_stack.attack_plan_state_changed.is_connected(_refresh):
		_armed_stack.attack_plan_state_changed.disconnect(_refresh)
	if _input_ctl != null and _input_ctl.player_can_act_changed.is_connected(_refresh.unbind(1)):
		_input_ctl.player_can_act_changed.disconnect(_refresh.unbind(1))
	if _input_ctl != null and _input_ctl.temp_upgrade_arm_changed.is_connected(_refresh.unbind(1)):
		_input_ctl.temp_upgrade_arm_changed.disconnect(_refresh.unbind(1))
	if _input_ctl != null and _input_ctl.armed_stack != null \
			and _input_ctl.armed_stack.changed.is_connected(_refresh):
		_input_ctl.armed_stack.changed.disconnect(_refresh)
	if _blade_blips.pip_clicked.is_connected(_on_pip_clicked):
		_blade_blips.pip_clicked.disconnect(_on_pip_clicked)
	if _blade_blips.pip_hover_changed.is_connected(_on_pip_hover_changed):
		_blade_blips.pip_hover_changed.disconnect(_on_pip_hover_changed)
	if _upgrade_blips.pip_hover_changed.is_connected(_on_pip_hover_changed):
		_upgrade_blips.pip_hover_changed.disconnect(_on_pip_hover_changed)
	if _fuse_scrubber.edited.is_connected(_refresh):
		_fuse_scrubber.edited.disconnect(_refresh)
	if _fuse_scrubber.marker_hovered.is_connected(_on_fuse_marker_hovered):
		_fuse_scrubber.marker_hovered.disconnect(_on_fuse_marker_hovered)
	if _swap_fan.picked.is_connected(_on_swap_picked):
		_swap_fan.picked.disconnect(_on_swap_picked)
	if _swap_fan.dismissed.is_connected(_close_swap_fan):
		_swap_fan.dismissed.disconnect(_close_swap_fan)
	if _quickbar != null and _quickbar.changed.is_connected(_on_quickbar_changed):
		_quickbar.changed.disconnect(_on_quickbar_changed)
	_close_swap_fan()
	_chooser.dismiss()
	_chooser.bind(null, null)
	_push_fuse_stranded([] as Array[SkillNode])
	_clear_hover()


## Click-to-toggle on a blade-region pip (#406 follow-up) — same armed-upgrade
## gating as clicking the node itself in the graph; a no-op with nothing armed.
func _on_pip_clicked(node: SkillNode) -> void:
	if _input_ctl != null:
		_input_ctl.request_temp_upgrade_at(node)


func _on_pip_hover_changed(node: SkillNode, hovering: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	if hovering:
		var depth: int = int(_hover_counts.get(node, 0))
		_hover_counts[node] = depth + 1
		if depth == 0:
			node.set_forced_hover(true)
	elif _hover_counts.has(node):
		var depth: int = int(_hover_counts[node]) - 1
		if depth > 0:
			_hover_counts[node] = depth
		else:
			_hover_counts.erase(node)
			node.set_forced_hover(false)


## A fuse marker stands for its gate's edge: hovering it hovers both ends.
func _on_fuse_marker_hovered(gate: Gate, hovering: bool) -> void:
	if gate == null or not is_instance_valid(gate):
		return
	_on_pip_hover_changed(gate.from, hovering)
	_on_pip_hover_changed(gate.to, hovering)


## Drops EVERY forced hover this panel is holding. The invariant it exists to
## keep: after this (and therefore after every _refresh()), no node anywhere is
## left forced-hovered by the tray, however many pips were over it.
func _clear_hover() -> void:
	for node in _hover_counts:
		if is_instance_valid(node):
			(node as SkillNode).set_forced_hover(false)
	_hover_counts.clear()


## The tray card for one temp upgrade (#465). A real scene rather than the
## `Button.new()` this used to emit — **owner call 2026-08-29:** *"does
## button.new in code → definitely need a scene"*
## (`.claude/rules/scene-composition.md`).
const _UPGRADE_BUTTON := preload("res://ui/hud/command_tray/bodies/temp_upgrade_button.tscn")


## The player's Z–B favourites this row shows ([TempQuickbar]), from their
## seat memory; repainted on its [signal TempQuickbar.changed].
var _quickbar: TempQuickbar
## The slot the open swap picker replaces, or -1 while it is closed.
var _swap_slot := -1


## One fixed slot per arming key ([constant PlayerInputController.TEMP_UPGRADE_HOTKEYS])
## — the row never grows with the catalog. A filled slot is a card for its
## scene; an empty one a same-width placeholder. Cost comes off the scene;
## label and glyph off a throwaway instance of the addon's own scene (#465),
## the same authored [member SkillNodeAddon.icon] [TempUpgradeMode] puts on
## the cursor. Right-click on any slot opens the swap picker.
func _build_upgrade_buttons() -> void:
	for child in _quickbar_row.get_children():
		_quickbar_row.remove_child(child)
		child.queue_free()
	for i in _quickbar.slots.size():
		var upgrade := _quickbar.scene_at(i)
		var slot: Control
		if upgrade == null:
			slot = Control.new()
			slot.custom_minimum_size = Vector2(_SLOT_WIDTH, 0.0)
			slot.mouse_filter = Control.MOUSE_FILTER_STOP
		else:
			var tmp := upgrade.instantiate() as SkillNodeAddon
			var btn := _UPGRADE_BUTTON.instantiate() as TempUpgradeButton
			btn.label_text = tmp.get_tooltip_title()
			btn.icon_texture = tmp.icon
			tmp.free()
			btn.keycap = PlayerInputController.temp_upgrade_keycap(i)
			btn.costs = SkillNodeAddon.temp_costs_of(upgrade)
			btn.accent = _upgrade_color(upgrade)
			if _input_ctl != null:
				btn.pressed.connect(_input_ctl.arm_temp_upgrade.bind(upgrade))
			slot = btn
		slot.gui_input.connect(_on_slot_gui_input.bind(i))
		# A card's own Button stops the mouse, so its right-click never reaches
		# the card's gui_input; listen where it lands.
		var inner := slot.get_node_or_null(^"%Button") as Control
		if inner != null:
			inner.gui_input.connect(_on_slot_gui_input.bind(i))
		if upgrade != null:
			var hover_target := inner if inner != null else slot
			hover_target.mouse_entered.connect(show_detail.bind(upgrade))
			hover_target.mouse_exited.connect(show_detail.bind(null))
		_quickbar_row.add_child(slot)


## An empty slot's width: a [TempUpgradeButton]'s fixed card width.
const _SLOT_WIDTH := 128.0


func _on_quickbar_changed() -> void:
	_close_swap_fan()
	_build_upgrade_buttons()
	_refresh()


func _on_slot_gui_input(event: InputEvent, i: int) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		open_swap_picker(i)


## Opens the [CardFan] swap picker at slot [param i]: every kind the player
## could place ([method PlayerInputController.available_temp_kinds]), the
## slot's current one lit. A pick swaps it in and pins the slot.
func open_swap_picker(i: int) -> void:
	if _input_ctl == null or i < 0 or i >= _quickbar_row.get_child_count():
		return
	_chooser.dismiss()
	_swap_slot = i
	var current := _quickbar.scene_at(i)
	var lit: Array[PackedScene] = []
	if current != null:
		lit.append(current)
	_swap_fan.bind(_input_ctl.available_temp_kinds(), SkillNodeAddon.temp_costs_of, lit)
	var slot := _quickbar_row.get_child(i) as Control
	_swap_fan.global_position = slot.get_global_rect().get_center()
	_swap_fan.visible = true


## The open swap picker's slot, or -1 while it is closed.
func swap_slot() -> int:
	return _swap_slot


func _on_swap_picked(scene: PackedScene) -> void:
	var i := _swap_slot
	_close_swap_fan()
	if i >= 0:
		_quickbar.swap(i, scene)


func _close_swap_fan() -> void:
	_swap_slot = -1
	if _swap_fan != null:
		_swap_fan.visible = false


## Rebuild the last launched blade (#466) — it does NOT launch, so the shape
## can still be re-aimed or carry a temp upgrade before it commits. The button
## is only ever enabled when this will succeed; the R keybind is the same call.
func _on_reform_pressed() -> void:
	if _input_ctl != null:
		_input_ctl.reform_blade()


func _on_swing_pressed() -> void:
	if _armed_stack == null:
		return
	var melee_memory := _armed_stack.memory_for(_player).melee
	melee_memory.next_swing_cw = not melee_memory.next_swing_cw
	var plan := _armed_plan() as MeleeAttackPlan
	if plan != null:
		plan.swing_cw = melee_memory.next_swing_cw
	_refresh()


func _refresh() -> void:
	if _refreshing:
		return
	_refreshing = true
	_clear_hover()
	var plan := _armed_plan() as MeleeAttackPlan
	# First: Launch, the cards and the readouts below all read the carried plan.
	# A swing in flight has paid its bill, so the pool it left trims nothing, nor
	# at its release, while the flown plan still stands.
	if plan != null and plan.source != null and not _is_swing_in_flight() and not _has_flown():
		_carry_reach(plan)
	var max_blades := plan.max_blades() if plan != null else 1
	var count := plan.blade_nodes.size() if plan != null else 0
	var temp_total := plan.temp_upgrade_cost_total() if plan != null else 0
	_hint.text = PROMPT_PIVOT % max_blades if plan != null and plan.source != null \
			else PROMPT_NO_PIVOT

	# Blade-region grid: used (red, bound to blade_nodes[i]) then unused
	# (gray, unbound). Upgrade spend is a SEPARATE row below (#718) — the row
	# break is the separator now, so there is no divider rule to keep in step.
	var blade_region_size: int = max(0, max_blades - temp_total)
	var blade_bound: Array = []
	var outline_a: Array[Color] = []
	var outline_b: Array[Color] = []
	var manual: Array[bool] = []
	for i in blade_region_size:
		if plan != null and i < count:
			var node: SkillNode = plan.blade_nodes[i]
			blade_bound.append(node)
			var colors := _outline_colors_for(node)
			outline_a.append(colors[0] if colors.size() > 0 else Color(0, 0, 0, 0))
			outline_b.append(colors[1] if colors.size() > 1 else Color(0, 0, 0, 0))
			manual.append(_has_manual_upgrade(node))
		else:
			blade_bound.append(null)
			outline_a.append(Color(0, 0, 0, 0))
			outline_b.append(Color(0, 0, 0, 0))
			manual.append(false)
	_blade_blips.max_count = blade_region_size
	_blade_blips.bound_nodes = blade_bound
	_blade_blips.outline_colors_a = outline_a
	_blade_blips.outline_colors_b = outline_b
	_blade_blips.manual_markers = manual
	_blade_blips.count = min(count, blade_region_size)

	# Upgrade-region grid: one pip per is_temporary addon's blade_size cost, colored and
	# bound per the node actually carrying it (also hoverable, per #406).
	var upgrade_bound: Array = []
	var upgrade_colors: Array[Color] = []
	if plan != null:
		var priced := plan.temp_prices()
		for upgrade in _battle_system.temp_upgrade_kinds():
			for entry in priced:
				var a := entry[0] as SkillNodeAddon
				if a.get_kind() == upgrade.resource_path:
					for _j in (entry[1] as Dictionary).get(&"blade_size", 0):
						upgrade_bound.append(a.get_parent() as SkillNode)
						upgrade_colors.append(_upgrade_color(upgrade))
	_upgrade_blips.max_count = upgrade_bound.size()
	_upgrade_blips.bound_nodes = upgrade_bound
	_upgrade_blips.segment_colors = upgrade_colors
	_upgrade_blips.count = upgrade_bound.size()

	_count_label.text = "pivot + %d" % count
	var cw: bool = _armed_stack != null and _armed_stack.memory_for(_player).melee.next_swing_cw
	_swing_button.text = "↻ Swing CW" if cw else "↺ Swing CCW"
	var can_act := _input_ctl == null or (_input_ctl.can_player_act() and _input_ctl.can_afford(plan))
	_launch_button.set_enabled(plan != null and plan.is_valid() and can_act)
	# Greys out rather than half-reforming (#466): can_reform() re-runs the
	# real selection gates against live territory, so a blade whose members
	# have been deallocated (or that no longer fits blade_size) simply reads
	# as unavailable. No extra signal drives this — _refresh already runs on
	# attack_plan_state_changed and player_can_act_changed, and the latter
	# fires whenever a command finishes applying, which covers the territory
	# changes that flip the answer.
	_reform_button.disabled = _input_ctl == null or not _input_ctl.can_reform()
	# Arm and affordability are pushed as two SEPARATE facts (#465), never
	# collapsed into `Button.disabled`: "out of blade budget", "not your turn"
	# and "not selected" are three different sentences and the card paints them
	# as three. Which of them wins visually is TempUpgradeButton.state's call.
	var arm: PackedScene = _input_ctl.temp_upgrade_arm() if _input_ctl != null else null
	for i in mini(_quickbar.slots.size(), _quickbar_row.get_child_count()):
		var upgrade := _quickbar.scene_at(i)
		var btn := _quickbar_row.get_child(i) as TempUpgradeButton
		if upgrade == null or btn == null:
			continue
		btn.armed = arm == upgrade
		# The card shows the NEXT one's price: it escalates with the plan.
		btn.costs = plan.next_temp_costs(upgrade) if plan != null \
				else SkillNodeAddon.temp_costs_of(upgrade)
		# No blade up reads as unavailable: a card arms "Only with a blade"
		# (owner, 2026-09-30).
		btn.affordable = plan != null and can_act and plan.has_temp_upgrade_budget(upgrade) \
				and (_input_ctl == null or _input_ctl.can_arm_temp_upgrade())

	_refresh_reach(plan)
	# None once the launch has paid them.
	ReadoutLines.fill_pool_lines(_pool_lines, null if _is_swing_in_flight() else plan)
	_refresh_reason(plan)
	_rebuild_receipt(plan)
	_fuse_scrubber.sync(plan)
	# _clear_hover() above dropped the marker's hover with everything else.
	_on_fuse_marker_hovered(_fuse_scrubber.hovered_gate(), true)
	# Mid-write the plan is between gates; the scrubber's `edited` lands here
	# once the whole gesture step is in.
	if not _fuse_scrubber.is_editing():
		_refresh_fuse_warning(plan)
	_refreshing = false


## The remembered reach as [param plan] carries it: what the element pools pay
## of it today beside the swing's addons ([method ArmedStack.clamp_fields]).
## Reads the memory, never writes it; with nothing remembered it clears a reach
## somebody else wrote.
func _carry_reach(plan: MeleeAttackPlan) -> void:
	var kept := ArmedStack.clamp_fields(plan.attacker, _remembered(),
			plan.element_bill_beside_reach())
	if kept.shape_points > 0:
		plan.set_reach(kept.shape_element, kept.shape_points)
	else:
		plan.clear_reach()


## The reach the seat remembers, as fresh fields. The shape alone is read: a
## swing's stacks are its addons.
func _remembered() -> ElementFields:
	var out := ElementFields.new()
	if _armed_stack == null:
		return out
	var kept := ElementFields.new()
	kept.read(_armed_stack.memory_for(_player).melee.fields)
	out.set_shape(kept.shape_element, kept.shape_points)
	return out


## A player's edit of the reach: [param edit] is the chooser's pick, step or
## clear, answering whether the plan changed. The refresh is held across it, or
## the plan's own announcement would re-carry the memory as it stood and undo
## the edit. A taken edit then writes the memory ([method ArmedStack.write_wish]);
## a refused one writes nothing. Returns whether it was taken.
func _edit_reach(edit: Callable) -> bool:
	var plan := _armed_plan() as MeleeAttackPlan
	if plan == null or _refreshing:
		return false
	var before := plan.elements.to_dict()
	_refreshing = true
	var taken: bool = edit.call()
	_refreshing = false
	if taken:
		ArmedStack.write_wish(_armed_stack.memory_for(_player).melee.fields, before,
				plan.elements.to_dict())
	_refresh()
	return taken


## The socket shows [param plan]'s reach. It is off while no blade is up, as the
## addon cards are, and while the swing flies: the launch has paid for it. Off
## turn it still shows the reach and only [method _can_edit_reach] stops an edit.
## In both of the last two [method _reach_held_reason] is its tooltip. Against
## the seat's memory a trimmed reach says so, and one the pools pay nothing of
## waits behind the empty socket ([method InfusionSocket.show_field]).
func _refresh_reach(plan: MeleeAttackPlan) -> void:
	_chooser.bind(plan, _armed_stack)
	_reach_socket.disabled = plan == null or plan.source == null or _is_swing_in_flight() \
			or (_input_ctl != null and not _input_ctl.can_arm_temp_upgrade())
	if not _can_edit_reach():
		_chooser.dismiss()
	_reach_socket.held_reason = _reach_held_reason()
	_reach_socket.show_field(InfusionChoices.field_of(plan, _reach_socket.index), _remembered())


func _can_edit_reach() -> bool:
	return not _reach_socket.disabled and _reach_held_reason().is_empty()


## Why a reach that could be set takes no edit now; "" when nothing holds it.
func _reach_held_reason() -> String:
	if _is_swing_in_flight():
		return "The swing is under way: its reach is set"
	if _input_ctl != null and not _input_ctl.can_player_act():
		return "You cannot act right now"
	return ""


func _on_reach_toggled(index: int) -> void:
	if _can_edit_reach():
		_close_swap_fan()
		_chooser.toggle(index)


## A socket showing only a remembered reach has nothing in the plan to clear:
## the memory itself is dropped.
func _on_reach_cleared(index: int) -> void:
	if not _can_edit_reach():
		return
	if not _reach_socket.is_remembered():
		_edit_reach(_chooser.clear.bind(index))
		return
	var wish := _remembered()
	var before := wish.to_dict()
	InfusionChoices.empty_in(wish, index)
	ArmedStack.write_wish(_armed_stack.memory_for(_player).melee.fields, before, wish.to_dict())
	_refresh()


## A scroll. A step up the pools cannot pay beside the swing's addons changes
## nothing and is announced as a refused temp addon is.
func _on_reach_stepped(index: int, direction: int) -> void:
	var plan := _armed_plan() as MeleeAttackPlan
	if plan == null or not _can_edit_reach():
		return
	if not _edit_reach(_chooser.step.bind(index, direction)) and direction > 0 and plan.elements.shape_points > 0:
		_deny_reach(plan)


func _deny_reach(plan: MeleeAttackPlan) -> void:
	if plan.source != null:
		Events.node_action_denied.emit(plan.source, "temp_upgrade_denied_pool")


## The wheel's pick. A refused one is announced as a refused step is; one of
## the element already in the socket moves nothing and is no refusal.
func _on_reach_picked(id: StringName) -> void:
	var plan := _armed_plan() as MeleeAttackPlan
	if plan == null or not _can_edit_reach() or _chooser.open() == null:
		return
	var standing := InfusionChoices.field_of(plan, InfusionChoices.SHAPE_SOCKET).own(id) > 0
	if not _edit_reach(_chooser.pick.bind(id)) and id != InfusionChoices.CLEAR and not standing:
		_deny_reach(plan)


func _input(event: InputEvent) -> void:
	_chooser.outside_click(event)


func _is_swing_in_flight() -> bool:
	return _is_own_launch_in_flight(BattleSystem.AttackMode.MELEE)


## Whether the armed plan has launched and its level has not dropped it yet.
func _has_flown() -> bool:
	var level := _armed_stack.find(AttackArmMode) as AttackArmMode if _armed_stack != null else null
	return level != null and level.has_flown()


## [method MeleeAttackPlan.validate]'s errors, verbatim, once there is a blade to
## refuse: [MeleePreview] draws no ghost for an invalid plan. Before that the
## hint already says what to pick.
func _refresh_reason(plan: MeleeAttackPlan) -> void:
	var errors: Array[String] = []
	if plan != null and plan.source != null and not plan.blade_nodes.is_empty() \
			and not _is_swing_in_flight():
		errors = plan.validate()
	_reason.text = "\n".join(errors)
	_reason.visible = not errors.is_empty()


## The plan-time self-cut warning: the fused swing's predicted stranded union
## feeds the chip and the gate-cut highlight. Resolved whole, here, only while a
## fuse is armed — the warning must match what launching commits, and an
## unfused aim never pays for it (MeleePreview's sliced pump is untouched).
## [method MeleeAttackPlan.refresh_prediction] is idempotent per selection, so
## this and the preview's pump never resolve one selection twice. A swing in
## flight keeps the prediction it launched with.
func _refresh_fuse_warning(plan: MeleeAttackPlan) -> void:
	var stranded: Array[SkillNode] = []
	var in_flight := _is_swing_in_flight()
	if plan != null and not plan.gate_fuses().is_empty() and (in_flight or plan.is_valid()):
		if not in_flight:
			plan.refresh_prediction()
		var p := plan.prediction()
		if p != null:
			stranded = p.predicted_stranded()
	_fuse_scrubber.show_stranded(stranded.size())
	_push_fuse_stranded(stranded)


func _push_fuse_stranded(stranded: Array[SkillNode]) -> void:
	if not is_inside_tree():
		return
	var hc := get_tree().get_first_node_in_group(HighlightController.GROUP) as HighlightController
	if hc != null:
		hc.fuse_stranded = stranded


## Outline colors (up to two, catalog order) for every catalog addon kind
## currently attached to `node` — permanent or temp both count, so the outline
## reflects what the node actually carries, not just player spend (that
## distinction is the separate manual-marker rectangle). Hence a bare KIND
## match (the addon's scene), with no [member SkillNodeAddon.is_temporary] test.
func _outline_colors_for(node: SkillNode) -> Array[Color]:
	var colors: Array[Color] = []
	for a in node.get_addons():
		for upgrade in _battle_system.temp_upgrade_kinds():
			if a.get_kind() == upgrade.resource_path:
				colors.append(_upgrade_color(upgrade))
	return colors


func _has_manual_upgrade(node: SkillNode) -> bool:
	for a in node.get_addons():
		if a.is_temporary:
			return true
	return false


## Binds %Detail to [param scene]'s blueprint — title, modifiers, description
## and icon off a throwaway instance — or collapses it on null. Fed by quickbar
## slot hover and, via [method CommandTray.melee_body], the blade-node fan's
## hover.
func show_detail(scene: PackedScene) -> void:
	if _detail == null:
		return
	if scene == null:
		_detail.visible = false
		return
	var tmp := scene.instantiate() as SkillNodeAddon
	if tmp == null:
		_detail.visible = false
		return
	_detail.bind(tmp.get_tooltip_title(), tmp.get_tooltip_modifiers(), tmp.description, tmp.icon)
	tmp.free()
	_detail.set_progress(1.0)
	_detail.visible = true


## The receipt strip: one small card per temp this swing carries
## ([method MeleeAttackPlan.placed_temp_upgrades], blade order). A click
## refunds it through the same toggle a graph click uses; hovering it
## force-hovers its node like a pip. Rebuilt on every [method _refresh], after
## [method _clear_hover] has dropped any hover a freed entry was holding.
func _rebuild_receipt(plan: MeleeAttackPlan) -> void:
	for child in _receipt.get_children():
		_receipt.remove_child(child)
		child.queue_free()
	if plan == null:
		return
	# Same carrier walk, same order: entry i of each is the same addon, so the
	# card shows what that one was actually charged.
	var prices := plan.temp_prices()
	var placed_list := plan.placed_temp_upgrades()
	for i in placed_list.size():
		var node: SkillNode = placed_list[i].node
		var scene: PackedScene = placed_list[i].scene
		var tmp := scene.instantiate() as SkillNodeAddon
		var btn := _UPGRADE_BUTTON.instantiate() as TempUpgradeButton
		btn.label_text = tmp.get_tooltip_title()
		btn.icon_texture = tmp.icon
		tmp.free()
		btn.accent = _upgrade_color(scene)
		btn.costs = prices[i][1]
		if _input_ctl != null:
			btn.pressed.connect(_input_ctl.request_temp_upgrade_at.bind(node, scene))
		_receipt.add_child(btn)
		var inner := btn.get_node_or_null(^"%Button") as Control
		var hover_target := inner if inner != null else btn
		hover_target.mouse_entered.connect(_on_pip_hover_changed.bind(node, true))
		hover_target.mouse_exited.connect(_on_pip_hover_changed.bind(node, false))


func _on_launch_pressed() -> void:
	_battle_system.launch_attack(_armed_plan())
