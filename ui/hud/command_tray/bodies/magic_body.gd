@tool
class_name MagicBody
extends CommandTrayBodyBase
## Magic tab content: the crucible. The vessel (%SpellButton, an [ArcaneCircle]
## behind it), its [InfusionSockets] on an arc, a circuit trace per filled socket
## ([method CrucibleTraces.route]) into the always-on [CrucibleReadout], Launch
## bottom-right. The spell picker floats in %PickerPanel, shown iff a
## [SpellPickMode] is on the [ArmedStack] branch; the bounded spell bar scrolls in
## %SpellScroll (`SCROLL_MODE_RESERVE`). See docs/domain/hud-widgets.md

## How many wrapped rows of spell buttons the body shows before %SpellScroll
## starts scrolling instead of growing. Owner call (2026-09-04): "the entire
## Body is to be ~180px, so stacking two rows of 96px elements offers like
## negative margins.. maybe 80px is still fine" — hence two rows, and
## [constant SpellPickerBar.COMPACT_BUTTON_PX] once a second row exists.
const MAX_VISIBLE_ROWS: int = 2

## What the sockets say while a cast flies.
const _HELD := "The cast is under way: its infusion is set"

## Gap between %PickerPanel's bottom edge and the body's top edge.
@export_range(0, 32, 1, "suffix:px") var picker_gap_px: int = 4:
	set(v):
		picker_gap_px = v
		_place_picker()

## %PickerPanel's width. Not the body's full width: the bar's row count is a
## function of its width, and at ~880px a 20-spell book packs into exactly
## [constant MAX_VISIBLE_ROWS] compact rows and stops scrolling.
@export_range(200, 900, 1, "suffix:px") var picker_width_px: int = 640:
	set(v):
		picker_width_px = v
		_place_picker()

## Edge of the vessel, the equipped spell's tile. Tentative.
@export_range(48, 200, 1, "suffix:px") var vessel_px: int = 112:
	set(v):
		vessel_px = v
		_apply_vessel()

## How far the socket arc tucks up beside the vessel's lower corners. Tentative.
@export_range(0, 120, 1, "suffix:px") var arc_tuck_px: int = 40:
	set(v):
		arc_tuck_px = v
		_apply_vessel()

## Vertical offset between adjacent traces' turns under the arc. Tentative.
@export_range(2, 32, 1, "suffix:px") var trace_turn_step_px: int = 8:
	set(v):
		trace_turn_step_px = v
		_queue_traces()

## Gap between the rightmost riser and the readout's left edge. Tentative.
@export_range(0, 64, 1, "suffix:px") var trace_riser_gap_px: int = 10:
	set(v):
		trace_riser_gap_px = v
		_queue_traces()

## Readout column's minimum width. Tentative.
@export_range(120, 600, 1, "suffix:px") var readout_min_width_px: int = 260:
	set(v):
		readout_min_width_px = v
		_apply_vessel()

## Stroke of a trace — fan_trace's line width. Tentative.
@export_range(0.5, 8.0, 0.5, "suffix:px") var trace_width_px: float = 2.5:
	set(v):
		trace_width_px = v
		_queue_traces()

## Glow tier a filled trace lights at, in its aspect's tint.
@export var trace_tier: Emissive.Tier = Emissive.Tier.VALUE:
	set(v):
		trace_tier = v
		_queue_traces()

@onready var _spell_bar: SpellPickerBar = %SpellPickerBar
@onready var _spell_scroll: ScrollContainer = %SpellScroll
@onready var _picker_panel: PanelContainer = %PickerPanel
@onready var _spell_button: SpellPickerButton = %SpellButton
@onready var _reset_button: Button = %ResetButton
@onready var _launch_button: LaunchAttackButton = %LaunchButton
@onready var _infusion_sockets: InfusionSockets = %InfusionSockets
@onready var _readout: CrucibleReadout = %CrucibleReadout
@onready var _readout_scroll: ScrollContainer = %ReadoutScroll
@onready var _crucible: VBoxContainer = %Crucible
@onready var _vessel_slot: Control = %VesselSlot
@onready var _circle: ArcaneCircle = %Circle
@onready var _traces: Control = %Traces
@onready var _trace_room: Control = %TraceRoom
@onready var _tally: Label = %Tally
@onready var _base_cap_reset: Button = %BaseCapReset
@onready var _trim_notice: Label = %TrimNotice
@onready var _pool_notice: Label = %PoolNotice
@onready var _reason: Label = %Reason

# The plan whose [signal MagicAttackPlan.loadout_trimmed] the notice listens to.
var _trim_plan: MagicAttackPlan = null
# What the plan read when it last trimmed — `[target, source, total]`. The
# notice shows while the plan still reads it; any pick, aim or loadout change
# retires it. Empty = no notice.
var _trim_snapshot: Array = []

## Sockets whose hover is already forwarded to the readout, by instance id —
## [InfusionSockets] rebuilds its sockets when the slot count moves.
var _hover_wired: Dictionary = {}


## Wired here rather than in [method _on_bound] because it is pure layout —
## it must hold in the editor and in a test that never calls [method bind].
func _ready() -> void:
	_spell_bar.layout_changed.connect(_on_bar_layout_changed)
	_on_bar_layout_changed(_spell_bar.get_row_count(), _spell_bar.get_button_px())
	_picker_panel.minimum_size_changed.connect(_place_picker)
	item_rect_changed.connect(_place_picker)
	# The vessel's press always opens the picker, castable or not:
	# the caster gate's denial toast belongs to the bar's tiles.
	_spell_button.set_has_caster(true)
	_traces.draw.connect(_draw_traces)
	_readout.anchors_changed.connect(_queue_traces)
	_readout_scroll.get_v_scroll_bar().value_changed.connect(_queue_traces.unbind(1))
	_infusion_sockets.item_rect_changed.connect(_queue_traces)
	_infusion_sockets.wheel().hovered.connect(_on_wedge_hovered)
	_infusion_sockets.repainted.connect(_refresh_pool_notice)
	_apply_vessel()
	_place_picker()


## Push the vessel and column knobs into the scene.
func _apply_vessel() -> void:
	if not is_node_ready():
		return
	var edge := Vector2.ONE * vessel_px
	_vessel_slot.custom_minimum_size = edge
	_spell_button.custom_minimum_size = edge
	_circle.position = edge * 0.5
	_circle.radius = vessel_px * 0.45
	_crucible.add_theme_constant_override(&"separation", -arc_tuck_px)
	_readout_scroll.custom_minimum_size.x = readout_min_width_px
	_queue_traces()


## Under the arc, one turn step per owned socket so every trace's turn fits.
func _queue_traces() -> void:
	if _traces == null:
		return
	_trace_room.custom_minimum_size.y = trace_turn_step_px * _infusion_sockets.socket_count()
	_traces.queue_redraw()


## Each traced socket's polyline, in %Traces' local coordinates, in the order
## of [method _traced_sockets] (socket 0, the rightmost, first — it feeds the
## topmost line).
func trace_polylines() -> Array[PackedVector2Array]:
	var froms := PackedVector2Array()
	var tos := PackedVector2Array()
	var to_local := _traces.get_global_transform().affine_inverse()
	var readout_xf := _readout.get_global_transform()
	for i in _traced_sockets():
		var s := _infusion_sockets.socket(i)
		froms.append(to_local * (s.get_global_transform() * Vector2(s.size.x * 0.5, s.size.y)))
		tos.append(to_local * (readout_xf * _readout.line_anchor(i)))
	return CrucibleTraces.route(froms, tos, trace_turn_step_px, trace_riser_gap_px)


## Filled sockets that have a readout line to feed, in socket order — an
## aspect landing no status has no line, so no trace.
func _traced_sockets() -> Array[int]:
	var out: Array[int] = []
	var plan := _infusion_plan()
	if plan == null or not _infusion_sockets.visible:
		return out
	for i in mini(plan.infusion.points.size(), _infusion_sockets.socket_count()):
		if _infusion_sockets.socket(i) != null and _readout.line_anchor(i) != Vector2.INF:
			out.append(i)
	return out


func _infusion_plan() -> MagicAttackPlan:
	var plan := _armed_plan() as MagicAttackPlan if _armed_stack != null else null
	return plan if plan != null and plan.spell != null else null


## fan_trace's look: a constant-colour line in the aspect's tint at
## [member trace_tier], a solder pad at the socket end.
func _draw_traces() -> void:
	var plan := _infusion_plan()
	if plan == null:
		return
	var ids := plan.infusion.points.keys()
	var sockets := _traced_sockets()
	var traces := trace_polylines()
	for k in traces.size():
		var aspect := AspectRoster.shared().by_id(ids[sockets[k]])
		var base := aspect.identity.tint if aspect != null and aspect.identity != null else Color.WHITE
		var color := Emissive.at(base, Emissive.stops(trace_tier))
		_traces.draw_polyline(traces[k], color, trace_width_px, true)
		_traces.draw_circle(traces[k][0], trace_width_px * 1.4, color)


## Bottom edge [member picker_gap_px] above the body's top edge, growing up.
## `top_level`, so the position is canvas-global.
func _place_picker() -> void:
	if _picker_panel == null:
		return
	_picker_panel.size = Vector2(picker_width_px, 0.0)
	_picker_panel.global_position = global_position \
			- Vector2(0.0, _picker_panel.size.y + picker_gap_px)


## Size the scroll viewport to the rows we actually show, capped at
## [constant MAX_VISIBLE_ROWS]. Growing to a second row lifts the tray a little
## over the graph (it is bottom-anchored), which is fine; a third row must not,
## so past the cap the extra rows scroll.
func _on_bar_layout_changed(row_count: int, button_px: float) -> void:
	var shown := clampi(row_count, 1, MAX_VISIBLE_ROWS)
	var h := shown * button_px + (shown - 1) * SpellPickerBar.V_SEPARATION
	_spell_scroll.custom_minimum_size = Vector2(0.0, h)


func _on_bound() -> void:
	_spell_bar.bind_spellbook(_player.spellbook)
	_spell_bar.spell_selected.connect(_on_spell_selected)
	_reset_button.pressed.connect(_reset_plan)
	_base_cap_reset.pressed.connect(_on_base_cap_reset_pressed)
	_launch_button.pressed.connect(_on_launch_pressed)
	_spell_button.pressed.connect(_on_spell_button_pressed)
	if _armed_stack != null:
		_armed_stack.changed.connect(_clear_stale_preview)
		_armed_stack.attack_plan_state_changed.connect(_refresh)
		_armed_stack.changed.connect(_repaint_picker)
		_armed_stack.selected_spell_changed.connect(_spell_bar.sync_selected)
	if _input_ctl != null:
		_input_ctl.player_can_act_changed.connect(_on_can_act_changed)
		_spell_bar.set_enabled(_input_ctl.can_player_act())
		_spell_button.set_actionable(_input_ctl.can_player_act())
	var picked := _armed_stack.memory_for(_player).magic.selected_spell if _armed_stack != null else null
	if picked != null:
		_spell_bar.sync_selected(picked)
	_repaint_picker()
	_refresh()


func teardown() -> void:
	_watch_trims(null)
	if _base_cap_reset.pressed.is_connected(_on_base_cap_reset_pressed):
		_base_cap_reset.pressed.disconnect(_on_base_cap_reset_pressed)
	_infusion_sockets.bind(null)
	_readout.bind(null)
	if _armed_stack != null and _armed_stack.changed.is_connected(_clear_stale_preview):
		_armed_stack.changed.disconnect(_clear_stale_preview)
	if _armed_stack != null and _armed_stack.selected_spell_changed.is_connected(_spell_bar.sync_selected):
		_armed_stack.selected_spell_changed.disconnect(_spell_bar.sync_selected)
	if _armed_stack != null and _armed_stack.attack_plan_state_changed.is_connected(_refresh):
		_armed_stack.attack_plan_state_changed.disconnect(_refresh)
	if _armed_stack != null and _armed_stack.changed.is_connected(_repaint_picker):
		_armed_stack.changed.disconnect(_repaint_picker)
	if _spell_button.pressed.is_connected(_on_spell_button_pressed):
		_spell_button.pressed.disconnect(_on_spell_button_pressed)
	if _input_ctl != null and _input_ctl.player_can_act_changed.is_connected(_on_can_act_changed):
		_input_ctl.player_can_act_changed.disconnect(_on_can_act_changed)


## A tile press is the open picker's pick — it writes the sticky spell and
## closes. No picker on the branch, nothing to pick for.
func _on_spell_selected(spell: SpellDef) -> void:
	var picker := _armed_stack.find(SpellPickMode) as SpellPickMode if _armed_stack != null else null
	if picker != null:
		picker.pick(spell)


func _on_spell_button_pressed() -> void:
	var magic := _armed_stack.find(MagicMode) as MagicMode if _armed_stack != null else null
	if magic != null:
		magic.toggle_picker()
	_repaint_picker()


## Shown iff the stack holds a [SpellPickMode]. On [signal ArmedStack.changed]
## only — never on `attack_plan_state_changed`, which every hover emits. The
## vessel reads pressed while the picker is open.
func _repaint_picker() -> void:
	var open := _armed_stack != null and _armed_stack.find(SpellPickMode) != null
	_picker_panel.visible = open
	_spell_button.set_selected(open)
	if open:
		_place_picker()


func _on_can_act_changed(can_act: bool) -> void:
	_spell_bar.set_enabled(can_act)
	_spell_button.set_actionable(can_act)
	_refresh()


func _refresh() -> void:
	var plan := _armed_plan() as MagicAttackPlan
	_infusion_sockets.bind(plan, _armed_stack)
	_infusion_sockets.held_reason = _HELD if _is_own_launch_in_flight(BattleSystem.AttackMode.MAGIC) else ""
	_readout.bind(plan)
	_wire_socket_hover()
	_queue_traces()
	if plan != null:
		_spell_bar.update_gating_context(plan.attacker)
	if plan != null and plan.spell != null and _spell_button.spell != plan.spell:
		_spell_button.spell = plan.spell
	_tally.text = tally_text(plan.infusion.total_points(), plan.capacity()) \
			if plan != null and plan.spell != null else ""
	_watch_trims(plan)
	_base_cap_reset.visible = shows_base_cap_reset(plan)
	_base_cap_reset.disabled = _input_ctl != null and not _input_ctl.can_player_act()
	if not _trim_snapshot.is_empty() and _trim_snapshot != _trim_reading(plan):
		_trim_snapshot = []
	_trim_notice.visible = not _trim_snapshot.is_empty()
	var spell_name := plan.spell.name if plan != null and plan.spell != null else "Spell"
	_launch_button.text = "Cast %s" % spell_name
	var can_act := _input_ctl == null or (_input_ctl.can_player_act() and _input_ctl.can_afford(plan))
	_launch_button.set_enabled(plan != null and plan.is_valid() and can_act)
	_refresh_reason(plan)


## Why the cast cannot launch: [method MagicAttackPlan.validate]'s errors,
## verbatim, else the AP it lacks. Nothing before a target or an aim is picked,
## and nothing while this seat's cast flies.
func _refresh_reason(plan: MagicAttackPlan) -> void:
	var paid := _is_own_launch_in_flight(BattleSystem.AttackMode.MAGIC)
	var errors: Array[String] = []
	if plan != null and plan.spell != null and not paid \
			and (not is_nan(plan.aim_angle) if plan.is_aimed() else plan.target != null):
		errors = plan.validate()
		if errors.is_empty() and _input_ctl != null and not _input_ctl.can_afford(plan):
			errors.append(NOT_ENOUGH_AP)
	_reason.text = "\n".join(errors)
	_reason.visible = not errors.is_empty()


## Forward each socket's hover to the readout, once per socket node — the
## aspect sockets and the two element sockets (their ride / shape line).
func _wire_socket_hover() -> void:
	var indices: Array = range(_infusion_sockets.socket_count())
	indices.append_array([InfusionChoices.SHAPE_SOCKET, InfusionChoices.RIDE_SOCKET])
	for i in indices:
		var s := _infusion_sockets.socket(i)
		if s == null or _hover_wired.has(s.get_instance_id()):
			continue
		_hover_wired[s.get_instance_id()] = true
		s.mouse_entered.connect(_readout.set_hovered_socket.bind(s.index))
		s.mouse_exited.connect(_on_socket_unhovered.bind(s.index))


func _on_socket_unhovered(index: int) -> void:
	if _readout.hovered_socket() == index:
		_readout.set_hovered_socket(-1)


## A wheel wedge previews "if you socket this here" on the open socket.
func _on_wedge_hovered(id: StringName) -> void:
	var open := _armed_stack.find(InfusionPickMode) as InfusionPickMode if _armed_stack != null else null
	if open == null or id == &"":
		_readout.clear_preview()
	else:
		_readout.preview_wedge(open.socket, id)


## The wheel closed (every close path is a stack change): drop its preview.
func _clear_stale_preview() -> void:
	if _armed_stack == null or _armed_stack.find(InfusionPickMode) == null:
		_readout.clear_preview()


## The points tally, `used / cap`: [param used] is
## [method Infusion.total_points] (the aspects alone — the shape and the ride
## sit outside the cap), [param cap] the plan's cap in force
## ([method MagicAttackPlan.capacity]), so it shows the real cap once a target
## is picked. The used count alone when uncapped. Refuses nothing at the cap.
static func tally_text(used: int, cap: int) -> String:
	if cap >= SpellDef.UNCAPPED:
		return "%d" % used
	return "%d / %d" % [used, cap]


## The "back to base" control shows while [param plan]'s aspects sit above the
## spell's base cap ([method MagicAttackPlan.base_capacity]) — the player's own
## way back from an overclocked loadout (ADR 0089).
static func shows_base_cap_reset(plan: MagicAttackPlan) -> bool:
	return plan != null and plan.spell != null \
			and plan.infusion.total_points() > plan.base_capacity()


func _on_base_cap_reset_pressed() -> void:
	var plan := _armed_plan() as MagicAttackPlan
	if plan != null:
		plan.reset_to_base_capacity()


## Follow [param plan]'s trims; a plan swap drops the notice with the old plan.
func _watch_trims(plan: MagicAttackPlan) -> void:
	if plan == _trim_plan:
		return
	if _trim_plan != null and _trim_plan.loadout_trimmed.is_connected(_on_loadout_trimmed):
		_trim_plan.loadout_trimmed.disconnect(_on_loadout_trimmed)
	_trim_plan = plan
	_trim_snapshot = []
	if plan != null:
		plan.loadout_trimmed.connect(_on_loadout_trimmed)


func _on_loadout_trimmed(before: int, after: int) -> void:
	_trim_snapshot = _trim_reading(_trim_plan)
	_trim_notice.text = trim_notice_text(before, after)
	_trim_notice.visible = true


static func _trim_reading(plan: MagicAttackPlan) -> Array:
	if plan == null:
		return []
	return [plan.target, plan.source, plan.infusion.total_points()]


## The notice line a forced trim shows: the pick (or the aim's lock) cut the
## aspects from [param before] to [param after] points.
static func trim_notice_text(before: int, after: int) -> String:
	return "Trimmed %d → %d: no caster reaching it carries more" % [before, after]


## Shown while the pools are short of the wished shape or ride, off the
## sockets' own reading; nothing latches.
func _refresh_pool_notice() -> void:
	_pool_notice.text = pool_notice_text(_infusion_sockets.trims())
	_pool_notice.visible = not _pool_notice.text.is_empty()


## The notice over [param trims], a default text: "Lightning shape 3 of 6, Fire
## ride 0 of 3: waiting on the pools". Only a field a pool is still short of
## waits; "" when none does.
static func pool_notice_text(trims: Array[InfusionSocket.Trim]) -> String:
	var waiting := PackedStringArray()
	for t in trims:
		if t.short > 0:
			waiting.append("%s %s %d of %d" % [t.element.identity.noun, t.title.to_lower(),
					t.carried, t.wished])
	return "%s: waiting on the pools" % ", ".join(waiting) if not waiting.is_empty() else ""


## The shown tally.
func tally() -> String:
	return _tally.text


func _on_launch_pressed() -> void:
	_battle_system.launch_attack(_armed_plan())
