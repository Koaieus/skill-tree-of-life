@tool
class_name InfusionSockets
extends Control

## The cast's infusion sockets, fanned along an arc that hugs the vessel's
## bottom edge: one [InfusionSocket] per `infusion_slots` the caster owns, in
## the plan's socket order ([member Infusion.points]' insertion order, compact),
## plus one locked ghost for the next tier labelled with its INT threshold
## ([method EntityStatBoard.next_threshold]); none at the cap.
##
## Left-click on a socket is [method InfusionPickMode.toggle]; right-click on a
## filled one is `set_socket(i, &"")`. The [AspectWheel] (%Wheel) floats
## `top_level`, centred on the open socket, outside this control's rect and
## minimum size. The STACK decides its visibility — shown iff an
## [InfusionPickMode] is on the branch, repainted on [signal ArmedStack.changed]
## — so every close path (a pick, Esc, right-click, a launch, a graph click)
## hides it for free. Its `picked` is [method InfusionPickMode.pick] (an
## pick closes it, an element pick too); its `dismissed` pops the mode, as does a
## left-click outside the wheel that lands on no socket (a socket's own click
## toggles or switches the chooser itself). An element chooser also offers a
## "none" wedge ([constant InfusionChoices.CLEAR]) while its field is forged.
## The wheel's driving is an [InfusionSockets.Chooser], which any host of
## element sockets shares; this arc, its ghost and the memory of an edit
## ([method ArmedStack.remember_fields]) are the cast's.
##
## Flanking the arc stand the forge's two element sockets — %ShapeSocket (the
## crystal) left of it, %RideSocket right of it, so the arc keeps its centre
## under the vessel. Neither is an aspect socket —
## not in [method socket_count], reached as [method socket] of
## [constant InfusionChoices.SHAPE_SOCKET] / [constant InfusionChoices.RIDE_SOCKET]
## — so both take a pick at 0 `infusion_slots` and with every aspect socket full.
## Each shows its field ([method Infusion.shape_of] / [method Infusion.ride_of]):
## the forged points over what the element's pool holds, or "innate" for the spell's
## authored default; and, where the pools paid less than the wish
## ([method ArmedStack.wish_of]), what was wished beside what is carried
## ([method trims]).
##
## Positioned children report no minimum size, so [method _get_minimum_size]
## is the arc's bounding box.

## A locked ghost was tapped; [param threshold_line] is its unlock label ("INT 100").
signal locked_tapped(threshold_line: String)
## The sockets were painted anew, or hid: [method trims] is current.
signal repainted

## Edge of each socket's ring. Tentative.
@export_range(16, 96, 1, "suffix:px") var socket_px: int = 44:
	set(v):
		socket_px = v
		_layout()
## The arc the sockets fan along, in degrees. Tentative.
@export_range(0.0, 180.0, 1.0, "suffix:°") var socket_arc_deg: float = 100.0:
	set(v):
		socket_arc_deg = v
		_layout()
## Radius of that arc. Tentative.
@export_range(40.0, 400.0, 1.0, "suffix:px") var arc_radius_px: float = 90.0:
	set(v):
		arc_radius_px = v
		_layout()
## Width each socket's slot reserves, so neighbouring exchange lines don't
## collide. Tentative.
@export_range(16, 160, 1, "suffix:px") var slot_width_px: int = 76:
	set(v):
		slot_width_px = v
		_layout()
## Socket 0 at the arc's right end, the ghost at its left. The crucible's
## readout lists socket 0's line topmost and its traces run down then right,
## so the rightmost socket must feed the top line or the traces cross.
@export var right_to_left := true:
	set(v):
		right_to_left = v
		_layout()

## Edge of the shape and the ride sockets' rings (one size for both). Tentative.
@export_range(16, 96, 1, "suffix:px") var element_socket_px: int = 44:
	set(v):
		element_socket_px = v
		_layout()
## Width each element socket's slot reserves — its line is short ("2/3",
## "innate"), so narrower than [member slot_width_px]. Tentative.
@export_range(16, 160, 1, "suffix:px") var element_slot_px: int = 48:
	set(v):
		element_slot_px = v
		_layout()
## Gap between the arc's end and the element sockets. Tentative.
@export_range(0, 64, 1, "suffix:px") var element_gap_px: int = 8:
	set(v):
		element_gap_px = v
		_layout()

## Why no socket takes an edit just now, "" when they do: every socket but the
## locked ghost says it ([member InfusionSocket.held_reason]) and no click on one
## opens a chooser or empties it. Set while the cast flies, when a pool that moves
## is this cast's own payment: the sockets keep the line they showed at the launch
## and read the pool again once it clears.
var held_reason: String = "":
	set(v):
		var let_go := v.is_empty() and not held_reason.is_empty()
		held_reason = v
		_sync_held()
		if let_go:
			_refresh()

const _SOCKET_SCENE := preload("res://ui/hud/command_tray/bodies/infusion_socket.tscn")
const _NO_ASPECTS_HINT := "no aspects held"
const _SLOTS_STAT := &"infusion_slots"

@onready var _wheel: AspectWheel = %Wheel
@onready var _shape_socket: InfusionSocket = %ShapeSocket
@onready var _ride_socket: InfusionSocket = %RideSocket

var _plan: MagicAttackPlan = null
var _stack: ArmedStack = null
var _chooser := Chooser.new()
var _pool_subs := SubBag.new()
var _trims: Array[InfusionSocket.Trim] = []
var _sockets: Array[InfusionSocket] = []
var _owned: int = 0
var _ghost: String = ""


func _ready() -> void:
	_wheel.visible = false
	_chooser.wheel = _wheel
	_wheel.picked.connect(_on_wheel_picked)
	_wheel.dismissed.connect(_chooser.dismiss)
	_shape_socket.index = InfusionChoices.SHAPE_SOCKET
	_ride_socket.index = InfusionChoices.RIDE_SOCKET
	for s in [_shape_socket, _ride_socket]:
		s.toggled.connect(_on_socket_toggled)
		s.cleared.connect(_on_socket_cleared)
		s.stepped.connect(_on_socket_stepped)
	_sync_chooser()
	_refresh()
	_chooser.repaint()


## Show and drive [param plan]'s sockets; the choosers open on [param stack]
## (none: the sockets show, but clicks open nothing). Null unbinds. Re-binding
## the bound pair is free — the tray re-binds on every hover.
func bind(plan: MagicAttackPlan, stack: ArmedStack = null) -> void:
	if plan == _plan and stack == _stack:
		return
	if plan != _plan:
		if _plan != null and _plan.state_changed.is_connected(_refresh):
			_plan.state_changed.disconnect(_refresh)
		_plan = plan
		if _plan != null:
			_plan.state_changed.connect(_refresh)
		_pool_subs.clear()
		InfusionChoices.watch_pools(_caster(), _pool_subs, _on_pool_moved)
	_stack = stack
	_refresh()
	_chooser.bind(_plan, _stack)


## Owned sockets (the ghost excluded).
func socket_count() -> int:
	return _owned


## The element sockets carrying less than was wished, the shape's first.
func trims() -> Array[InfusionSocket.Trim]:
	return _trims


## The ghost's label, "" when there is none.
func ghost_text() -> String:
	return _ghost


## Socket [param i]; the ghost, when shown, is index [method socket_count];
## [constant InfusionChoices.SHAPE_SOCKET] / [constant InfusionChoices.RIDE_SOCKET]
## are the element sockets.
func socket(i: int) -> InfusionSocket:
	match i:
		InfusionChoices.SHAPE_SOCKET:
			return _shape_socket
		InfusionChoices.RIDE_SOCKET:
			return _ride_socket
	return _sockets[i] if i >= 0 and i < _sockets.size() else null


func wheel() -> AspectWheel:
	return _wheel


func _caster() -> Entity:
	return _plan.attacker if _plan != null else null


func _on_pool_moved() -> void:
	if held_reason.is_empty():
		_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	var caster := _caster()
	visible = _plan != null and _plan.spell != null and caster != null
	_owned = AspectCurrency.cap_of(caster, _SLOTS_STAT) if visible else 0
	_ghost = ""
	if visible and caster.stat_board != null:
		var next := caster.stat_board.next_threshold(_SLOTS_STAT)
		if not is_inf(next):
			_ghost = "INT %d" % int(next)
	var count := _owned + (0 if _ghost.is_empty() else 1)
	if count != _sockets.size():
		_rebuild(count)
	_trims.clear()
	if not visible:
		repainted.emit()
		return
	var wish := _stack.wish_of(_plan) if _stack != null else null
	for s: InfusionSocket in [_shape_socket, _ride_socket]:
		var field := InfusionChoices.field_of(_plan, s.index)
		s.show_field(field, wish)
		var trim := InfusionSocket.trim_of(field, wish)
		if trim != null:
			_trims.append(trim)
	var order := _plan.infusion.points.keys()
	for i in _owned:
		var s := _sockets[i]
		if i < order.size():
			var id: StringName = order[i]
			var pts: int = _plan.infusion.points[id]
			var aspect := AspectRoster.shared().by_id(id)
			s.show_filled(aspect.identity if aspect != null else null, pts,
					AspectCurrency.cap_of(caster, AspectCurrency.stat_of(id)),
					InfusionExchange.line(_plan.spell, id, pts))
		else:
			s.show_empty()
	if not _ghost.is_empty():
		_sockets[_owned].show_locked(_ghost)
	_sync_held()
	_chooser.mark_open()
	repainted.emit()


func _sync_held() -> void:
	if not is_node_ready():
		return
	_shape_socket.held_reason = held_reason
	_ride_socket.held_reason = held_reason
	for i in _sockets.size():
		_sockets[i].held_reason = held_reason if i < _owned else ""


func _rebuild(count: int) -> void:
	for s in _sockets:
		s.queue_free()
	_sockets.clear()
	for i in count:
		var s: InfusionSocket = _SOCKET_SCENE.instantiate()
		s.name = "Socket%d" % i
		s.index = i
		s.toggled.connect(_on_socket_toggled)
		s.cleared.connect(_on_socket_cleared)
		s.locked_tapped.connect(_on_socket_locked_tapped)
		add_child(s)
		_sockets.append(s)
	_sync_chooser()
	_layout()


## Socket i at angle θ_i across [member socket_arc_deg] (mirrored by
## [member right_to_left]), measured from straight down off a centre
## [member arc_radius_px] above; the box is the arc's extent. A lone socket
## hangs at the apex, where a fan's middle socket would, on the vessel's rim.
func _layout() -> void:
	if not is_node_ready():
		return
	var n := _sockets.size()
	var element_w := maxi(element_slot_px, element_socket_px)
	var left := element_w + (element_gap_px if n > 0 else 0)
	var half := deg_to_rad(socket_arc_deg) * 0.5
	var slot := Vector2(maxi(slot_width_px, socket_px), 0.0)
	for i in n:
		var s := _sockets[i]
		s.socket_px = socket_px
		slot.y = s.get_combined_minimum_size().y
		var t := float(i) / (n - 1) if n > 1 else 0.5
		var theta := lerpf(-half, half, 1.0 - t if right_to_left else t) if n > 1 else 0.0
		var x := arc_radius_px * (sin(theta) + sin(half)) if n > 1 else 0.0
		var y := arc_radius_px * (cos(theta) - cos(half))
		s.size = slot
		s.position = Vector2(left + x, y)
	for s in [_shape_socket, _ride_socket]:
		s.socket_px = element_socket_px
		s.size = Vector2(element_w, s.get_combined_minimum_size().y)
	_shape_socket.position = Vector2.ZERO
	_ride_socket.position = Vector2(left + _arc_width() + (element_gap_px if n > 0 else 0), 0.0)
	update_minimum_size()
	if _wheel.visible:
		_chooser.place()


## The aspect arc's width alone; 0 with no aspect socket.
func _arc_width() -> float:
	if _sockets.is_empty():
		return 0.0
	var half := deg_to_rad(socket_arc_deg) * 0.5
	var span := 2.0 * arc_radius_px * sin(half) if _sockets.size() > 1 else 0.0
	return span + maxi(slot_width_px, socket_px)


func _get_minimum_size() -> Vector2:
	if not is_node_ready():
		return Vector2.ZERO
	var element_w := 2 * maxi(element_slot_px, element_socket_px)
	var element_h := _ride_socket.get_combined_minimum_size().y
	if _sockets.is_empty():
		return Vector2(element_w, element_h)
	var half := deg_to_rad(socket_arc_deg) * 0.5
	var slot_h := _sockets[0].get_combined_minimum_size().y
	return Vector2(_arc_width() + 2 * element_gap_px + element_w,
			maxf(arc_radius_px * (1.0 - cos(half)) + slot_h, element_h))


## Every socket a chooser may open on: the arc's, then the two element sockets.
func _sync_chooser() -> void:
	var all: Array[InfusionSocket] = []
	all.append_array(_sockets)
	all.append(_shape_socket)
	all.append(_ride_socket)
	_chooser.sockets = all


## A socket with nothing to offer opens no chooser: it says so instead.
func _on_socket_toggled(index: int) -> void:
	if not held_reason.is_empty():
		return
	if index >= 0 and _plan != null and not InfusionChoices.entries(_plan, index).any(
			func(e: AspectWheelEntry) -> bool: return ElementRoster.shared().by_id(e.id) == null):
		_sockets[index].flash_hint(_NO_ASPECTS_HINT)
		return
	_chooser.toggle(index)


func _on_socket_locked_tapped(index: int) -> void:
	locked_tapped.emit(_sockets[index].line_text())


func _on_socket_cleared(index: int) -> void:
	if _plan == null or not held_reason.is_empty():
		return
	if index < 0 and socket(index).is_remembered():
		# Only the wish is there: the plan has no field to clear.
		_stack.forget_field(_plan, index == InfusionChoices.RIDE_SOCKET)
		_refresh()
		return
	var before := _plan.infusion.fields_to_dict()
	if index < 0:
		_chooser.clear(index)
	else:
		_plan.set_socket(index, &"")
	_remember_edit(_plan, before)


## A socket showing only a waiting wish has nothing in the plan to step.
func _on_socket_stepped(index: int, direction: int) -> void:
	if _plan == null or not held_reason.is_empty() or socket(index).is_remembered():
		return
	var before := _plan.infusion.fields_to_dict()
	_chooser.step(index, direction)
	_remember_edit(_plan, before)


func _on_wheel_picked(id: StringName) -> void:
	var plan := _plan
	var before := plan.infusion.fields_to_dict() if plan != null else {}
	_chooser.pick(id)
	_remember_edit(plan, before)


## The player's edit is what the seat remembers of a shape and a ride
## ([method ArmedStack.remember_fields]); an aspect edit moves neither. The plan
## announced the edit before the wish was written, so the sockets paint again.
func _remember_edit(plan: MagicAttackPlan, before: Dictionary) -> void:
	if _stack != null and plan != null:
		_stack.remember_fields(plan, before)
		_refresh()


func _input(event: InputEvent) -> void:
	_chooser.outside_click(event)


## The chooser half of a socket host: one [AspectWheel] shown over whichever of
## [member sockets] has an [InfusionPickMode] open on the stack for this plan.
## The STACK decides its visibility, so every close path hides it for free.
## The host authors the wheel and the sockets in its scene, forwards their
## signals and its `_input` here, and keeps its own memory of an edit: a
## chooser never names one. A plan is any [AttackPlan] with an element socket
## ([method InfusionChoices.field_of]).
class Chooser extends RefCounted:
	## The wheel driven: the host's authored node, `top_level` and hidden.
	var wheel: AspectWheel = null
	## The sockets a chooser may open on, each found by its
	## [member InfusionSocket.index]. The host keeps it current.
	## An open chooser's wheel follows its socket ([signal InfusionSocket.moved]).
	var sockets: Array[InfusionSocket] = []:
		set(v):
			for s in sockets:
				if is_instance_valid(s) and s.moved.is_connected(place):
					s.moved.disconnect(place)
			sockets = v
			for s in sockets:
				if s != null and not s.moved.is_connected(place):
					s.moved.connect(place)

	var _plan: AttackPlan = null
	var _stack: ArmedStack = null

	func _init(p_wheel: AspectWheel = null) -> void:
		wheel = p_wheel

	## Drive [param plan]'s choosers, opened on [param stack] (none: nothing
	## opens). Null unbinds. Re-binding the bound pair is free — a tray
	## re-binds on every hover.
	func bind(plan: AttackPlan, stack: ArmedStack) -> void:
		if plan == _plan and stack == _stack:
			return
		_plan = plan
		if stack != _stack:
			if _stack != null and _stack.changed.is_connected(repaint):
				_stack.changed.disconnect(repaint)
			_stack = stack
			if _stack != null:
				_stack.changed.connect(repaint)
		repaint()

	## The one of [member sockets] at [param index], or null.
	func socket_at(index: int) -> InfusionSocket:
		for s in sockets:
			if s != null and s.index == index:
				return s
		return null

	## The chooser open on the stack when it is one of ours — on this plan, over
	## one of [member sockets] — else null. Two hosts on one stack each see only
	## their own.
	func open() -> InfusionPickMode:
		var mode := _stack.find(InfusionPickMode) as InfusionPickMode if _stack != null else null
		if mode == null or _plan == null or mode.arm == null or mode.arm.plan() != _plan:
			return null
		return mode if socket_at(mode.socket) != null else null

	## Show the wheel iff a chooser of ours is open, bound to what its socket
	## offers and placed over it, and mark the open socket. Runs on
	## [signal ArmedStack.changed] — never on every plan hover.
	func repaint() -> void:
		if wheel == null:
			return
		var mode := open()
		wheel.visible = mode != null
		if mode != null:
			wheel.bind(InfusionChoices.entries(_plan, mode.socket))
			wheel.size = wheel.get_combined_minimum_size()
			place()
		mark_open()

	## Put the wheel centred on the open socket, then slid to stay inside the
	## viewport: a tray is bottom-anchored, so a centred wheel would lose its
	## lower wedges off-screen. Runs again whenever a socket moves.
	func place() -> void:
		var mode := open()
		var s := socket_at(mode.socket) if mode != null else null
		if s == null or wheel == null or not wheel.is_inside_tree():
			return
		var centre := s.global_position + Vector2(s.size.x * 0.5, s.socket_px * 0.5)
		var at := centre - wheel.size * 0.5
		var limit := wheel.get_viewport().get_visible_rect()
		at.x = clampf(at.x, limit.position.x, limit.end.x - wheel.size.x)
		at.y = clampf(at.y, limit.position.y, limit.end.y - wheel.size.y)
		wheel.global_position = at

	func mark_open() -> void:
		var mode := open()
		for s in sockets:
			if s != null:
				s.is_open = mode != null and mode.socket == s.index

	## Open the chooser on socket [param index], close it when that socket's is
	## open, or move an open one there ([method InfusionPickMode.toggle] over
	## the level holding this plan). True iff one is open afterwards.
	func toggle(index: int) -> bool:
		var level := _stack.find(AttackArmMode) as AttackArmMode if _stack != null else null
		if level == null or _plan == null or level.plan() != _plan:
			return false
		return InfusionPickMode.toggle(level, index)

	## Take the open chooser's pick of [param id]; it closes either way. True
	## iff the pick was taken ([method InfusionPickMode.pick]).
	func pick(id: StringName) -> bool:
		var mode := open()
		var taken := mode != null and mode.pick(id)
		rebind()
		return taken

	## Empty element socket [param index], as its right-click does. True iff it
	## held something.
	func clear(index: int) -> bool:
		var cleared := InfusionChoices.pick_element(_plan, index, InfusionChoices.CLEAR)
		rebind()
		return cleared

	## Step the element in element socket [param index] up or down by one, as a
	## scroll on it does ([method InfusionChoices.step_element]). True iff the
	## plan changed.
	func step(index: int, direction: int) -> bool:
		var stepped := InfusionChoices.step_element(_plan, index, direction)
		rebind()
		return stepped

	## Rebind an open element chooser's wedges to what a write left of the
	## pools (a clear or a step on a socket while a chooser is open).
	func rebind() -> void:
		var mode := open()
		if mode != null and mode.socket < 0 and wheel != null and wheel.visible:
			wheel.bind(InfusionChoices.entries(_plan, mode.socket))

	## A left press outside the open wheel and off every socket closes the
	## chooser — never consumed, so it still reaches what is under it. A
	## socket's own click is left to its toggle. The host's `_input` forwards here.
	func outside_click(event: InputEvent) -> void:
		if not (event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT) or wheel == null or not wheel.visible:
			return
		var mode := open()
		if mode == null:
			return
		var at: Vector2 = event.global_position
		if at.distance_to(wheel.get_global_rect().get_center()) <= wheel.radius_px:
			return
		for s in sockets:
			if s != null and s.get_global_rect().has_point(at):
				return
		mode.pop_self()

	## The wheel's own dismissal closes the chooser.
	func dismiss() -> void:
		var mode := open()
		if mode != null:
			mode.pop_self()
