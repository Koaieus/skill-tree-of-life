@tool
class_name RangedBody
extends CommandTrayBodyBase
## Ranged tab content — the Quiver's view (#954), as the magic body is the
## [SpellBook]'s: the volley bar full width on top with Reload / Reset /
## Launch at its end, and below it the inventory — one tall [AmmoCard] per
## type with stock or reload gain, in a [ReorderRow]: dragging a card sets the
## volley's FIRING order ([member VolleyPreference.order]); "Default order"
## empties it. The base card is baked into the scene and carries the fill
## toggle, but reorders like any other; special cards are instanced. Right of
## the cards stand the volley's two element sockets, %ReachSocket and
## %StacksSocket: the cast's socket scene and wheel (%ElementWheel), driven by
## one [InfusionSockets.Chooser] through [method InfusionChoices.field_of].
##
## Composition rule: the player sets each SPECIAL's count; base arrows either
## FILL the remaining room (fill ON — the volley sits at max) or hold an
## explicit count (fill OFF — the bar and the base card move it). Every choice
## is sticky for the run in the entity's [VolleyPreference] (fill, the
## per-type counts) and survives a new target; the body owns no sticky state.
## The clamp to the bins and to max lives in the plan only, never written back.
## The body writes two things into the plan, both read from the preference on
## every refresh — [member RangedAttackPlan.ammo], listed in the preference's
## card order, and the reach and stacks ([member VolleyPreference.fields]
## trimmed to what the element pools hold, [method ArmedStack.clamp_fields]) —
## and submits one command, [ReloadCommand] via
## [method PlayerInputController.request_reload].
## The sockets' memory, carry, scout state and the hold while a volley flies:
## `docs/domain/hud-widgets.md`, RangedBody.
##
## Readouts: `N / max` on the bar with the typed segments, notches at the wave
## boundaries, the per-leaf contribution ("2+2+1") read from the PLAN, each
## card's count / stock / `+gain`, a gentle "room for k more" while the volley
## is below max, and the reload button's `⟳ Reload +yield −1 AP`. A volley
## that cannot launch says why on the line that otherwise prompts for a target
## — the plan's first [method RangedAttackPlan.validate] error, else the AP it
## lacks — and that reason replaces the "room" line. Each socket reads its
## points over what the other setting leaves of its pool. No kills text
## anywhere (owner: "TMI").
##
## Input: scroll on the bar ±1 (Shift = ±wave), `M` back to max (fill ON),
## `ui_volley_fill` toggles fill, `Enter` launches; `R` (`ui_reload`) reloads.
## No per-frame work: one rebuild per plan state change / adjustment.

const _AMMO_CARD_SCENE := preload("res://ui/hud/command_tray/bodies/ammo_card.tscn")
const _ROSTER: AmmoTypeRoster = preload("res://attack/ammo/ammo_type_roster.tres")
const _BASE := AmmoTypeRoster.BASE_ID
## What the sockets say while a volley flies.
const _HELD := "The volley is under way: its reach and stacks are set"
## The readout's lines, tentative texts. A name goes in as its [BadgeText] token.
## Element, level, hops: a reach that climbs by level.
const REACH_LEVEL_LINE := "%s reach: level %d, %s from the target"
## Element, points: any other reach; the ring on the board carries its size.
const REACH_POINTS_LINE := "%s reach: %s"
## Stacks an arrow with the status, arrows, stacks in all.
const STACKS_LINE := "%s on each of %s (%d in all)"
## This volley, the target's limit.
const VOLLEYS_LINE := "volley %d of %d at this target"

@onready var _hint: Label = %Hint
@onready var _leaves_label: Label = %LeavesLabel
@onready var _capacity_hint: Label = %CapacityHint
@onready var _volley_bar: VolleyBar = %VolleyBar
@onready var _base_card: AmmoCard = %BaseCard
@onready var _row: ReorderRow = %Roster
@onready var _default_order_button: Button = %DefaultOrderButton
@onready var _reload_button: Button = %ReloadButton
@onready var _reset_button: Button = %ResetButton
@onready var _launch_button: LaunchAttackButton = %LaunchButton
@onready var _flight_layer: ArrowFlightLayer = %ArrowFlightLayer
@onready var _reach_socket: InfusionSocket = %ReachSocket
@onready var _stacks_socket: InfusionSocket = %StacksSocket
@onready var _wheel: AspectWheel = %ElementWheel
@onready var _readout: VBoxContainer = %Readout
@onready var _reach_line: BadgeLabel = %ReachLine
@onready var _stacks_line: BadgeLabel = %StacksLine
@onready var _pool_lines: VBoxContainer = %PoolLines
@onready var _pool_notice: Label = %PoolNotice
@onready var _volleys_line: BadgeLabel = %VolleysLine

var _special_cards: Array[AmmoCard] = []
var _quiver: Quiver = null
var _refreshing := false
var _orphan_pref: VolleyPreference = null
## Each carded type's bin as last painted — a rise flies the gain onto its
## pile. A type missing here (first paint after a bind, a card instanced this
## paint, the first paint after a launch) flies nothing: its card has no
## layout yet, or its drop is the volley that just left.
var _stock_seen: Dictionary = {}
var _was_launching := false
## `%Hint`'s authored text: what the line reads while no target is aimed.
var _prompt := ""
var _chooser := InfusionSockets.Chooser.new()
var _pool_subs := SubBag.new()


func _ready() -> void:
	_prompt = _hint.text
	_base_card.setup(_ROSTER.base_type())
	_base_card.set_meta(&"reorder_key", _BASE)
	_wheel.visible = false
	_chooser.wheel = _wheel
	_reach_socket.index = InfusionChoices.SHAPE_SOCKET
	_stacks_socket.index = InfusionChoices.RIDE_SOCKET
	var sockets: Array[InfusionSocket] = [_reach_socket, _stacks_socket]
	_chooser.sockets = sockets
	for s in sockets:
		s.toggled.connect(_on_socket_toggled)
		s.cleared.connect(_on_socket_cleared)
	_wheel.picked.connect(_on_wheel_picked)
	_wheel.dismissed.connect(_chooser.dismiss)


func _on_bound() -> void:
	_stock_seen.clear()
	_was_launching = false
	_reset_button.pressed.connect(_reset_plan)
	_launch_button.pressed.connect(_on_launch_pressed)
	_reload_button.pressed.connect(_on_reload_pressed)
	_default_order_button.pressed.connect(restore_default_order)
	_row.order_changed.connect(_on_order_changed)
	_volley_bar.step_requested.connect(_on_bar_step)
	_volley_bar.set_requested.connect(set_n)
	_connect_card(_base_card)
	if _armed_stack != null:
		_armed_stack.attack_plan_state_changed.connect(_refresh)
	Events.volley_arrow_placed.connect(_volley_bar.on_arrow_placed)
	Events.volley_arrow_released.connect(_volley_bar.on_arrow_released)
	if _input_ctl != null:
		_input_ctl.player_can_act_changed.connect(_on_can_act_changed)
	_quiver = _player.stat_board.arrows as Quiver if _player != null and _player.stat_board != null else null
	if _quiver != null:
		_quiver.bin_changed.connect(_on_bin_changed)
	_pool_subs.clear()
	InfusionChoices.watch_pools(_player, _pool_subs, _on_pool_changed)
	_refresh()


## The bound player's sticky ranged choices — its [VolleyPreference] on the
## [ArmedStack], so they survive a tray rebuild, a launch and a turn end. A
## body with no stack keeps a throwaway one.
func _pref() -> VolleyPreference:
	if _armed_stack != null:
		return _armed_stack.memory_for(_player).ranged
	if _orphan_pref == null:
		_orphan_pref = VolleyPreference.new()
	return _orphan_pref


func teardown() -> void:
	if Events.volley_arrow_placed.is_connected(_volley_bar.on_arrow_placed):
		Events.volley_arrow_placed.disconnect(_volley_bar.on_arrow_placed)
	if Events.volley_arrow_released.is_connected(_volley_bar.on_arrow_released):
		Events.volley_arrow_released.disconnect(_volley_bar.on_arrow_released)
	if _armed_stack != null and _armed_stack.attack_plan_state_changed.is_connected(_refresh):
		_armed_stack.attack_plan_state_changed.disconnect(_refresh)
	if _reset_button.pressed.is_connected(_reset_plan):
		_reset_button.pressed.disconnect(_reset_plan)
	if _launch_button.pressed.is_connected(_on_launch_pressed):
		_launch_button.pressed.disconnect(_on_launch_pressed)
	if _input_ctl != null and _input_ctl.player_can_act_changed.is_connected(_on_can_act_changed):
		_input_ctl.player_can_act_changed.disconnect(_on_can_act_changed)
	if _quiver != null and _quiver.bin_changed.is_connected(_on_bin_changed):
		_quiver.bin_changed.disconnect(_on_bin_changed)
	_quiver = null
	_pool_subs.clear()
	if _reload_button.pressed.is_connected(_on_reload_pressed):
		_reload_button.pressed.disconnect(_on_reload_pressed)
	if _volley_bar.step_requested.is_connected(_on_bar_step):
		_volley_bar.step_requested.disconnect(_on_bar_step)
	if _volley_bar.set_requested.is_connected(set_n):
		_volley_bar.set_requested.disconnect(set_n)
	if _default_order_button.pressed.is_connected(restore_default_order):
		_default_order_button.pressed.disconnect(restore_default_order)
	if _row.order_changed.is_connected(_on_order_changed):
		_row.order_changed.disconnect(_on_order_changed)
	_disconnect_card(_base_card)
	_chooser.dismiss()
	_chooser.bind(null, null)
	_flight_layer.clear()
	_stock_seen.clear()
	_was_launching = false
	for card in _special_cards:
		_row.remove_child(card)
		card.queue_free()
	_special_cards.clear()


func _on_can_act_changed(_can: bool) -> void:
	_refresh()


func _on_bin_changed(_type_id: StringName) -> void:
	_refresh()


## An element pool moved: the sockets and an open wheel's offers follow it.
func _on_pool_changed() -> void:
	_refresh()
	_chooser.rebind()


func _connect_card(card: AmmoCard) -> void:
	card.set_requested.connect(_on_card_set)
	card.all_requested.connect(set_all)
	card.none_requested.connect(set_none)
	card.fill_toggled.connect(set_fill)


func _disconnect_card(card: AmmoCard) -> void:
	if card.set_requested.is_connected(_on_card_set):
		card.set_requested.disconnect(_on_card_set)
		card.all_requested.disconnect(set_all)
		card.none_requested.disconnect(set_none)
		card.fill_toggled.disconnect(set_fill)


# --- composition controls -------------------------------------------------

func _plan() -> RangedAttackPlan:
	return _armed_plan() as RangedAttackPlan


func _aimed() -> RangedAttackPlan:
	var plan := _plan()
	return plan if plan != null and plan.target != null else null


func max_n() -> int:
	var plan := _aimed()
	return plan.max_n() if plan != null else 0


## Arrows in the volley as currently composed (Σ of the plan's counts).
func n() -> int:
	var plan := _aimed()
	return plan.n() if plan != null else 0


func fill() -> bool:
	return _pref().fill


## Bar set / scroll: N as a volley size. Turns fill off and holds the base
## at `N − Σ specials` (never below 0 — specials past N grow N to fit).
func set_n(value: int) -> void:
	var pref := _pref()
	pref.fill = false
	var plan := _aimed()
	var specials := 0
	if plan != null:
		for c in _clamped_specials(plan.max_n(), plan.is_scout_shot()).values():
			specials += int(c)
	pref.base_count = maxi(0, value - specials)
	_refresh()


func adjust_n(delta: int) -> void:
	set_n(n() + delta)


## `M`: back to max, which is fill on.
func reset_n_to_max() -> void:
	set_fill(true)


## Turning fill off holds the base at what it fires now, so the volley does
## not jump on the toggle.
func set_fill(on: bool) -> void:
	var pref := _pref()
	if pref.fill != on:
		var plan := _aimed()
		if not on and plan != null:
			pref.base_count = plan.count_of(_BASE)
		pref.fill = on
	_refresh()


func toggle_fill() -> void:
	set_fill(not _pref().fill)


## The base card's bar: an explicit base count, so fill turns off.
func set_base(value: int) -> void:
	var pref := _pref()
	pref.fill = false
	pref.base_count = maxi(0, value)
	_refresh()


## Under fill, lowering a special by more than the base bin can absorb would
## be topped straight back up, so fill turns off with the base held where it
## is: the volley then shrinks instead.
func set_special(type_id: StringName, value: int) -> void:
	if type_id == _BASE:
		set_base(value)
		return
	value = maxi(0, value)
	var pref := _pref()
	var plan := _aimed()
	if plan != null and pref.fill:
		var before := plan.count_of(type_id)
		var base_now := plan.count_of(_BASE)
		var base_room := _stock_for(_ROSTER.base_type(), plan.is_scout_shot()) - base_now
		if before - value > base_room:
			pref.fill = false
			pref.base_count = base_now
	pref.special_counts[type_id] = value
	_refresh()


## The count label's left click: min(bin, room).
func set_all(type_id: StringName) -> void:
	var plan := _aimed()
	if plan == null:
		return
	var t := _ROSTER.by_id(type_id)
	var counts := _counts_of(plan)
	var v := mini(_stock_for(t, plan.is_scout_shot()), _room_for(type_id, counts, plan.max_n()))
	set_special(type_id, maxi(v, 0))


## The count label's right click.
func set_none(type_id: StringName) -> void:
	set_special(type_id, 0)


func _on_card_set(type_id: StringName, value: int) -> void:
	if type_id == _BASE:
		set_base(value)
	else:
		set_special(type_id, value)


## The cards in row (card) order, the base card among them.
func cards() -> Array[AmmoCard]:
	var out: Array[AmmoCard] = []
	for c in _row.items():
		if c is AmmoCard:
			out.append(c)
	return out


## Per reaching leaf, in firing rank: `{node, shots, range, damage}`, the
## range and damage node-local as the plan reads them.
func leaf_readouts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan := _plan()
	if plan == null or plan.target == null:
		return out
	var shots: Dictionary[SkillNode, int] = {}
	var order: Array[SkillNode] = []
	for shot in plan.get_firing_schedule():
		if not shots.has(shot.firing_node):
			order.append(shot.firing_node)
		shots[shot.firing_node] = shots.get(shot.firing_node, 0) + 1
	for leaf in plan.get_reaching_firing_positions():
		if not shots.has(leaf):
			order.append(leaf)
	for leaf in order:
		var dmg: Variant = leaf.get_local_value(&"ranged_damage")
		out.append({
			"node": leaf,
			"shots": shots.get(leaf, 0),
			"range": plan.get_node_range(leaf),
			"damage": float(dmg) if dmg != null else 0.0,
		})
	return out


## Cumulative wave sizes strictly below [param cap]: with wave-major fill,
## wave w holds every reaching leaf with more than w shots left.
static func wave_notches(shots_left: Array[int], cap: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var total := 0
	var wave := 0
	while true:
		var size := 0
		for s in shots_left:
			if s > wave:
				size += 1
		if size == 0:
			break
		total += size
		if total >= cap:
			break
		out.append(total)
		wave += 1
	return out


# --- rebuild ----------------------------------------------------------------

## The card order: [member VolleyPreference.order], then every roster type it
## misses in the roster's authored order. An empty preference is the roster.
func _type_order() -> Array[AmmoType]:
	var out: Array[AmmoType] = []
	for id in _pref().order:
		var t := _ROSTER.by_id(id)
		if t != null and not out.has(t):
			out.append(t)
	for t in _ROSTER.sorted():
		if not out.has(t):
			out.append(t)
	return out


## Each special's sticky count clamped, in card order, to its bin and to what
## [param cap] still holds — earlier cards win. Specials only, `{id: n > 0}`.
func _clamped_specials(cap: int, scout_shot: bool) -> Dictionary:
	var counts: Dictionary = {}
	var sum_special := 0
	var special_counts := _pref().special_counts
	for t in _type_order():
		if t.id == _BASE:
			continue
		var c := clampi(special_counts.get(t.id, 0), 0, mini(_stock_for(t, scout_shot), cap - sum_special))
		if c > 0:
			counts[t.id] = c
		sum_special += c
	return counts


## The explicit composition as the plan's ordered list, in card order. Reads
## the preference, never writes it: every clamp lives in the plan only.
## Fill ON: base takes the room the specials leave. Fill OFF: base is the
## held count in `base_count` (read only while fill is off),
## clamped to its bin and to the room — specials win the room.
func _compose(plan: RangedAttackPlan) -> Array[Dictionary]:
	var cap := plan.max_n()
	# A scout shot (#1036, a sensed-only target): only scout arrows fly into
	# fog, so every other bin reads as empty here.
	var scout_shot := plan.is_scout_shot()
	var pref := _pref()
	var order := _type_order()
	var counts := _clamped_specials(cap, scout_shot)
	var sum_special := 0
	for c in counts.values():
		sum_special += int(c)
	var base_stock := _stock_for(_ROSTER.base_type(), scout_shot)
	var base := 0
	if pref.fill:
		base = mini(cap - sum_special, base_stock)
	else:
		base = clampi(pref.base_count, 0, mini(base_stock, cap - sum_special))
	# The base bin cannot fill the room: top up the specials in card order
	# (at max = stock this is "every arrow fires"). Into fog there is no base
	# to hold, so a scout shot tops up whatever fill says: its default
	# composition is all the scouts.
	if pref.fill or scout_shot:
		var shortfall := cap - sum_special - base
		for t in order:
			if shortfall <= 0:
				break
			if t.id == _BASE:
				continue
			var have := int(counts.get(t.id, 0))
			var extra := mini(shortfall, _stock_for(t, scout_shot) - have)
			if extra > 0:
				counts[t.id] = have + extra
				shortfall -= extra
	if base > 0:
		counts[_BASE] = base
	var list: Array[Dictionary] = []
	for t in order:
		if counts.has(t.id):
			list.append({"type": t.id, "count": int(counts[t.id])})
	return list


## The remembered reach and stacks as [param plan] carries them: what the
## element pools pay of [member VolleyPreference.fields] today, the stacks
## given up first ([method ArmedStack.clamp_fields]). Reads the preference,
## never writes it. A scout shot's plan holds them too and carries none
## ([method RangedAttackPlan.effective_elements]).
func _carry_elements(plan: RangedAttackPlan) -> void:
	var kept := ArmedStack.clamp_fields(plan.attacker, _remembered())
	if kept.shape_points > 0 and plan.can_reach_with(kept.shape_element):
		plan.set_reach(kept.shape_element, kept.shape_points)
	else:
		plan.clear_reach()
	if kept.ride_points > 0:
		plan.set_stacks(kept.ride_element, kept.ride_points)
	else:
		plan.clear_stacks()


## Each socket shows its field of [param plan]; on a scout shot both are
## disabled and an open chooser closes. A remembered setting the pool pays
## nothing of leaves its socket empty and shows behind it, dimmed. Null reads
## empty.
func _paint_sockets(plan: RangedAttackPlan) -> void:
	var scout := plan != null and plan.is_scout_shot()
	if scout:
		_chooser.dismiss()
	for s in _chooser.sockets:
		s.disabled = scout
		var field := InfusionChoices.field_of(plan, s.index)
		s.show_field(field)
		if field == null or s.state != InfusionSocket.State.EMPTY:
			continue
		var wanted := InfusionChoices.held_in(_remembered(), s.index)
		var element := ElementRoster.shared().by_id(wanted[0])
		if element != null:
			s.show_remembered(element.identity, "%d/%d" % [wanted[1], field.over(wanted[0])],
					InfusionChoices.none_left(element))


## The reach and stacks the seat remembers, as a fresh copy.
func _remembered() -> ElementFields:
	var out := ElementFields.new()
	out.read(_pref().fields)
	return out


## A player's edit of a socket — [param edit] is the chooser's pick or clear,
## answering whether the plan changed. The refresh is held across it: the
## plan's own announcement would otherwise re-carry the preference as it stood
## and undo the edit. A taken edit then writes the preference, for the field
## that moved alone ([method ArmedStack.write_wish]); a refused one writes
## nothing.
func _edit_elements(edit: Callable) -> void:
	var plan := _plan()
	if plan == null or _refreshing:
		return
	var before := plan.elements.to_dict()
	_refreshing = true
	var taken: bool = edit.call()
	_refreshing = false
	if taken:
		ArmedStack.write_wish(_pref().fields, before, plan.elements.to_dict())
	_refresh()


func _on_wheel_picked(id: StringName) -> void:
	_edit_elements(_chooser.pick.bind(id))


## A volley in flight takes no edit: its sockets are held.
func _on_socket_toggled(index: int) -> void:
	if not _is_own_launch_in_flight(BattleSystem.AttackMode.RANGED):
		_chooser.toggle(index)


## A socket showing only a remembered setting has nothing in the plan to clear:
## the setting itself is dropped, for that field alone.
func _on_socket_cleared(index: int) -> void:
	if _is_own_launch_in_flight(BattleSystem.AttackMode.RANGED):
		return
	if not _chooser.socket_at(index).is_remembered():
		_edit_elements(_chooser.clear.bind(index))
		return
	var wish := _remembered()
	var before := wish.to_dict()
	InfusionChoices.empty_in(wish, index)
	ArmedStack.write_wish(_pref().fields, before, wish.to_dict())
	_refresh()


func _input(event: InputEvent) -> void:
	_chooser.outside_click(event)


func _counts_of(plan: RangedAttackPlan) -> Dictionary:
	var out: Dictionary = {}
	for entry in plan.ammo:
		out[StringName(entry.type)] = int(entry.count)
	return out


## The bin the composer may draw on: the quiver's stock, or 0 for a non-scout
## type while the target is a sensed-only node.
func _stock_for(t: AmmoType, scout_shot: bool) -> int:
	if _quiver == null or t == null:
		return 0
	if scout_shot and not t.is_scout():
		return 0
	return _quiver.stock_of(t.id)


func _refresh() -> void:
	if _refreshing:
		return
	_refreshing = true
	var launching := _is_own_launch_in_flight(BattleSystem.AttackMode.RANGED)
	if _was_launching and not launching:
		# The volley's arrows went into the enemy: reseed, fly nothing back.
		_stock_seen.clear()
	_was_launching = launching
	var seen_before := _stock_seen.duplicate()
	var armed := _plan()
	_chooser.bind(armed, _armed_stack)
	for s in _chooser.sockets:
		s.held_reason = _HELD if launching else ""
	# A volley in flight has paid its bill: the pool it left trims nothing, and
	# the sockets hold what they showed, as the bar holds its slices.
	if not launching:
		if armed != null:
			_carry_elements(armed)
		_paint_sockets(armed)
	var plan := _aimed()
	var old_list: Array[Dictionary] = []
	var changed := false
	if plan != null:
		var list := _compose(plan)
		if list != plan.ammo:
			old_list = plan.ammo.duplicate()
			plan.ammo = list
			changed = true
			plan.state_changed.emit()
	_paint(_plan(), plan != null)
	# After the paint: `set_volley` clears the bar's strips, so a landing must
	# not be requested before it. The plan is already final here.
	if changed and not launching:
		_fly_diff(old_list, plan.ammo, seen_before)
	_refreshing = false


## Presentation of a plan-list change: each added arrow flies from its card's
## pile into its bar slot, each removed one back; capped per type. Only types
## in [param seen] fly — their cards were laid out before this paint.
func _fly_diff(old_list: Array, new_list: Array, seen: Dictionary) -> void:
	var batch: Dictionary = {}
	for r in ArrowFlightLayer.diff(old_list, new_list, _flight_layer.max_flights_per_change):
		var card := _card_for(r.type)
		if card == null or not seen.has(r.type):
			continue
		var k: int = batch.get(r.type, 0)
		batch[r.type] = k + 1
		var delay := float(k) * _flight_layer.stagger_secs
		var slot := _volley_bar.segment_rect(r.index)
		if r.dir == ArrowFlightLayer.TO_BAR:
			_flight_layer.fly(r.type, r.dir, card.pile_anchor(), slot,
					_volley_bar.on_arrow_placed.bind(r.index, r.total), delay)
		else:
			_flight_layer.fly(r.type, r.dir, slot.get_center(), Rect2(card.pile_anchor(), Vector2.ZERO),
					_volley_bar.on_arrow_released.bind(r.index, r.total), delay)


func _card_for(type_id: StringName) -> AmmoCard:
	for card in cards():
		if card.type != null and card.type.id == type_id:
			return card
	return null


func _paint(plan: RangedAttackPlan, has_target: bool) -> void:
	var yield_by_type: Dictionary = _player.reload_yield() if _player != null else {}
	var cap := plan.max_n() if has_target else 0
	var counts: Dictionary = {}
	var n_now := 0
	if has_target:
		for entry in plan.ammo:
			counts[StringName(entry.type)] = int(entry.count)
			n_now += int(entry.count)
	_sync_cards(yield_by_type, counts)

	var segments: Array[Dictionary] = []
	var notches := PackedInt32Array()
	if has_target:
		# Plan-list order: the bar reads left to right as the volley fires.
		for entry in plan.ammo:
			if int(entry.count) > 0:
				segments.append({"type_id": StringName(entry.type), "count": int(entry.count)})
		var shots: Array[int] = []
		for leaf in plan.get_reaching_firing_positions():
			shots.append(leaf.shots_left())
		notches = wave_notches(shots, cap)
	# A launching plan HOLDS the bar: the drained slices stay until the first
	# refresh after control resumes.
	var launching := _is_own_launch_in_flight(BattleSystem.AttackMode.RANGED)
	_volley_bar.set_volley(n_now, cap, notches, segments, launching)

	var parts: PackedStringArray = []
	for r in leaf_readouts():
		parts.append("%d" % int(r.shots))
	_leaves_label.text = ("%s · %d leaves in range" % [" + ".join(parts), parts.size()]) if has_target else "—"
	# The row bounds the line (it clips): the whole of it is a hover away.
	_leaves_label.tooltip_text = _leaves_label.text if has_target else ""
	var errors: Array[String] = []
	if has_target:
		errors = plan.validate()
	# No AP term in the plan's own say on purpose: `can_afford` is the gate
	# that reads the plan's AP cost.
	var affordable := _input_ctl == null or _input_ctl.can_afford(plan)
	# Why the volley cannot launch: the plan's first refusal, else the AP it
	# lacks. Held while a volley flies — its bill is paid, so the armed plan's
	# say against the pool it left is not about it.
	if not launching:
		var reason := ""
		if not errors.is_empty():
			reason = errors[0]
		elif has_target and not affordable:
			reason = NOT_ENOUGH_AP
		_hint.visible = not reason.is_empty() or not has_target
		_hint.text = _prompt if reason.is_empty() else reason
		# Informative only (owner: "0 pressure"): no colour, no blocking.
		_capacity_hint.visible = has_target and reason.is_empty() and n_now < cap
	_capacity_hint.text = "room for %d more" % maxi(cap - n_now, 0)

	var total_yield := 0
	for v in yield_by_type.values():
		total_yield += int(v)
	var can_act := _input_ctl == null or _input_ctl.can_player_act()
	_reload_button.text = "⟳ Reload  +%d  −1 AP" % total_yield
	_reload_button.disabled = not (can_act and _player != null and _player.can_reload())
	_launch_button.set_enabled(has_target and errors.is_empty() and can_act and affordable)


## What the volley's load does, in words: the reach, the stacks, each pool's
## bill, a setting the pools cut short, the volleys left at the target. A line
## with nothing to say is gone, and all are on a scout shot. While a volley
## flies the lines hold as the sockets do, but the pools' go: the bill is paid.
func _paint_readout(plan: RangedAttackPlan, launching: bool) -> void:
	var speaks := plan != null and not plan.is_scout_shot()
	ReadoutLines.fill_pool_lines(_pool_lines, plan if speaks and not launching else null)
	if not launching:
		_say(_reach_line, _reach_text(plan) if speaks else "")
		_say(_stacks_line, _stacks_text(plan) if speaks else "")
		var trims: Array[InfusionSocket.Trim] = []
		if speaks:
			trims = _trims(plan)
		_pool_notice.text = ReadoutLines.pool_notice_text(trims)
		_pool_notice.tooltip_text = _pool_notice.text
		_pool_notice.visible = not _pool_notice.text.is_empty()
		_say(_volleys_line, _volleys_text(plan) if speaks else "")
	_readout.visible = _readout.get_children().any(func(c: Control) -> bool: return c.visible)


## [param line] is one row and clips: the whole of it is a hover away.
func _say(line: BadgeLabel, text: String) -> void:
	line.badge_text = text
	line.tooltip_text = line.plain_text()
	line.visible = not text.is_empty()


func _reach_text(plan: RangedAttackPlan) -> String:
	var carried := plan.effective_elements()
	if carried.shape_points <= 0:
		return ""
	var token := "{%s}" % carried.shape_element
	if not ArmedStack.climbs_by_level(carried.shape_element):
		return REACH_POINTS_LINE % [token, ReadoutLines.counted(carried.shape_points, "point")]
	var level := EdgeGoOff.level_for_points(carried.shape_points)
	return REACH_LEVEL_LINE % [token, level, ReadoutLines.counted(level, "hop")]


func _stacks_text(plan: RangedAttackPlan) -> String:
	var stacks := ReadoutLines.volley_stacks(plan)
	if stacks == null:
		return ""
	return STACKS_LINE % ["{%s:%d}" % [stacks.status.identity.id, stacks.per_arrow],
			ReadoutLines.counted(stacks.arrows, "arrow"), stacks.total()]


## Which volley the next one is at the target, once one was spent there and
## until none is left: from there `%Hint` carries the plan's refusal.
func _volleys_text(plan: RangedAttackPlan) -> String:
	var board := plan.attacker.stat_board if plan.attacker != null else null
	if plan.target == null or board == null or board.volleys_per_target == null:
		return ""
	var taken := plan.attacker.volleys_at(plan.target)
	var limit := int(board.volleys_per_target.value)
	return VOLLEYS_LINE % [taken + 1, limit] if taken > 0 and taken < limit else ""


## What the sockets carry short of the seat's memory, the reach first.
func _trims(plan: RangedAttackPlan) -> Array[InfusionSocket.Trim]:
	var out: Array[InfusionSocket.Trim] = []
	for s in _chooser.sockets:
		var trim := InfusionSocket.trim_of(InfusionChoices.field_of(plan, s.index), _remembered())
		if trim != null:
			out.append(trim)
	return out


## The base card always; a special card per type with stock or reload gain.
## Cards are diffed by type — a gone type's card is freed, a new type's
## instanced — and the row is put in card order without a glide (a restore
## glides through [method restore_default_order] first).
func _sync_cards(yield_by_type: Dictionary, counts: Dictionary) -> void:
	var order_ids: Array[StringName] = []
	var wanted: Array[AmmoType] = []
	for t in _type_order():
		if t.id == _BASE:
			order_ids.append(t.id)
		elif _bin(t.id) > 0 or int(yield_by_type.get(t.id, 0)) > 0:
			wanted.append(t)
			order_ids.append(t.id)
	for card in _special_cards.duplicate():
		if not wanted.has(card.type):
			_special_cards.erase(card)
			_disconnect_card(card)
			_row.remove_child(card)
			card.queue_free()
	for t in wanted:
		if _special_cards.any(func(c: AmmoCard) -> bool: return c.type == t):
			continue
		var card := _AMMO_CARD_SCENE.instantiate() as AmmoCard
		card.setup(t)
		card.set_meta(&"reorder_key", t.id)
		_connect_card(card)
		_row.add_child(card)
		_special_cards.append(card)
	_row.set_order(order_ids, false)
	_base_card.set_fill(_pref().fill)
	var source := _reload_button.get_global_rect().get_center()
	for card in cards():
		var id := card.type.id
		var bin := _bin(id)
		var had := _stock_seen.has(id)
		var gained := bin - int(_stock_seen[id]) if had else 0
		for k in mini(gained, _flight_layer.max_flights_per_change):
			_flight_layer.fly(id, ArrowFlightLayer.RELOAD, source, Rect2(card.pile_anchor(), Vector2.ZERO),
					Callable(), float(k) * _flight_layer.stagger_secs)
		card.set_stock(bin, int(yield_by_type.get(id, 0)), _flight_layer.counter_tween_secs if had else 0.0)
		_stock_seen[id] = bin
		card.set_count(int(counts.get(id, 0)))


## The row's drop: its order is the firing order. Types not on the row follow
## in roster order through [method _type_order].
func _on_order_changed(ids: Array[StringName]) -> void:
	_pref().order = ids.duplicate()
	_refresh()


## Back to the roster's order: an empty preference, the cards gliding home.
func restore_default_order() -> void:
	_pref().order = [] as Array[StringName]
	var ids: Array[StringName] = []
	for t in _type_order():
		ids.append(t.id)
	_row.set_order(ids, true)
	_refresh()


func _bin(type_id: StringName) -> int:
	return _quiver.stock_of(type_id) if _quiver != null else 0


## What "all" may give a type: the base takes the room past every special; a
## special the room past the OTHER specials (the base yields to it).
func _room_for(type_id: StringName, counts: Dictionary, cap: int) -> int:
	var others := 0
	for id in counts:
		if id != _BASE and id != type_id:
			others += int(counts[id])
	return maxi(cap - others, 0)


# --- input ------------------------------------------------------------------

func _on_bar_step(delta: int, by_wave: bool) -> void:
	var plan := _plan()
	if plan == null or plan.target == null:
		return
	if by_wave:
		var leaves := plan.get_reaching_firing_positions().size()
		delta *= maxi(1, leaves)
	adjust_n(delta)


func _on_reload_pressed() -> void:
	if _input_ctl != null:
		_input_ctl.request_reload()


func _unhandled_key_input(event: InputEvent) -> void:
	if _battle_system == null or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.is_action_pressed(&"ui_volley_fill"):
		toggle_fill()
		get_viewport().set_input_as_handled()
		return
	var plan := _plan()
	if plan == null or plan.target == null:
		return
	match key.physical_keycode:
		KEY_M:
			reset_n_to_max()
			get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER:
			if plan.is_valid() and (_input_ctl == null or (_input_ctl.can_player_act() and _input_ctl.can_afford(plan))):
				_battle_system.launch_attack(_armed_plan())
				get_viewport().set_input_as_handled()


func _on_launch_pressed() -> void:
	_battle_system.launch_attack(_armed_plan())
