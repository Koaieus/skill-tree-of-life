@tool
class_name InfusionSocket
extends Control

## One infusion socket — an aspect socket on an [InfusionSockets] arc, or an
## element socket a tray hosts on its own — housed in the aspect badge's
## own frame ([BadgeFrames], so a socket reads as an empty aspect chip), in one
## of three states: [b]empty[/b] — a grey frame, over a dimmed icon when a
## setting waits behind it ([method show_remembered]); [b]filled[/b] — the frame
## washed in the aspect's tint with its icon inside, the tinted edge tracing
## points / held of the perimeter, and the exchange line under it;
## [b]locked[/b] — a dim ghost labelled with the INT that unlocks it. Pure
## view: its host paints it ([method show_field] for an element socket) and
## routes its signals; it never writes the plan. A host may switch it off
## ([member disabled]).

## Left-click on an owned socket.
signal toggled(index: int)
## Right-click on a filled socket, or on an empty one with a setting waiting
## behind it ([method is_remembered]).
signal cleared(index: int)
## A wheel tick on an element socket ([constant InfusionChoices.SHAPE_SOCKET] /
## [constant InfusionChoices.RIDE_SOCKET]): [param direction] is +1 up, −1 down.
## Whether a step is taken is the host's and the rule's.
signal stepped(index: int, direction: int)
## The socket moved on screen, by itself or with any ancestor.
signal moved
## Left-click on a locked ghost; it has already flashed its threshold label.
signal locked_tapped(index: int)

enum State { EMPTY, FILLED, LOCKED }

## Edge of the ring. Tentative.
@export_range(16, 96, 1, "suffix:px") var socket_px: int = 44:
	set(v):
		socket_px = v
		update_minimum_size()
		queue_redraw()
## Height reserved under the ring for the exchange line. Tentative.
@export_range(0, 32, 1, "suffix:px") var line_px: int = 14:
	set(v):
		line_px = v
		update_minimum_size()
		queue_redraw()
## Alpha of a locked ghost, and of a waiting setting's icon. Tentative.
@export_range(0.0, 1.0, 0.05) var ghost_alpha: float = 0.35:
	set(v):
		ghost_alpha = v
		queue_redraw()
## Alpha of a locked ghost's label, and of a waiting setting's line: the ring
## stays dim, the text stays legible.
@export_range(0.0, 1.0, 0.05) var ghost_label_alpha: float = 0.7:
	set(v):
		ghost_label_alpha = v
		queue_redraw()
## Alpha of the recessed fill inside the frame: a locked ghost's, then an owned socket's.
@export_range(0.0, 1.0, 0.01) var disc_alpha_locked: float = 0.1:
	set(v):
		disc_alpha_locked = v
		queue_redraw()
@export_range(0.0, 1.0, 0.01) var disc_alpha_open: float = 0.22:
	set(v):
		disc_alpha_open = v
		queue_redraw()
## Alpha of a filled socket's tint wash inside the frame.
@export_range(0.0, 1.0, 0.01) var fill_alpha_filled: float = 0.3:
	set(v):
		fill_alpha_filled = v
		queue_redraw()
## Alpha of the run tracing the wished points behind the lit one, on a socket
## carrying less than was wished. Tentative.
@export_range(0.0, 1.0, 0.01) var wish_alpha: float = 0.35:
	set(v):
		wish_alpha = v
		queue_redraw()
## The icon's size as a fraction of the socket.
@export_range(0.2, 1.0, 0.01) var glyph_scale: float = 0.62:
	set(v):
		glyph_scale = v
		queue_redraw()
## Seconds a tapped ghost's label takes to fade from full back to its resting alpha.
@export_range(0.1, 3.0, 0.1, "suffix:s") var flash_seconds: float = 0.8
## Draw the wand's crystal — a diamond around the frame — so the forge's shape
## socket reads apart from the ride socket at a glance, without a label.
@export var crystal: bool = false:
	set(v):
		crystal = v
		queue_redraw()
## How far the crystal's points stand off the frame. Tentative.
@export_range(0.0, 16.0, 0.5, "suffix:px") var crystal_reach_px: float = 5.0:
	set(v):
		crystal_reach_px = v
		queue_redraw()
## What an empty socket's tooltip invites.
@export var empty_tooltip: String = "Click to socket an aspect"
## Inert while true: it reads empty whatever it is told to show and neither
## click nor scroll leaves it. Its host sets it; showing again after it is the host's too.
@export var disabled: bool = false:
	set(v):
		if v != disabled:
			disabled = v
			_paint(State.EMPTY, null, 0.0, "")
## The tooltip while [member disabled].
@export var disabled_tooltip: String = ""
## Why the host takes no click just now, "" when it does: said in place of every
## other tooltip, over whatever the socket still shows. It gates nothing: the
## host ignores the click.
var held_reason: String = "":
	set(v):
		if v != held_reason:
			held_reason = v
			_sync_pointer()
## How lit a filled socket's tint reads.
@export var emissive_tier: Emissive.Tier = Emissive.Tier.LABEL:
	set(v):
		emissive_tier = v
		queue_redraw()

const _RING_WIDTH := 2.0
const _FONT_PX := 10

## Its position on the arc; what the signals report.
var index: int = 0
var state: State = State.EMPTY
## The concept shown, `&""` when none; a waiting setting's while [member state]
## is EMPTY.
var shown_id: StringName = &""
## Its aspect chooser is open.
var is_open: bool = false:
	set(v):
		if v != is_open:
			is_open = v
			queue_redraw()

var _identity: Identity = null
var _fill: float = 0.0
var _line: String = ""
## Why the waiting setting is not in the socket; "" when none waits.
var _waiting_reason: String = ""
## The wished run's share of the edge, 0 for none. Every paint clears it.
var _wish_fill: float = 0.0
## What a filled or a waiting socket says of itself in place of its line; ""
## for the line. Every paint sets it, so no other state keeps it.
var _own_tooltip: String = ""
## Extra alpha of the ghost label above its resting alpha, 1 at the tap, 0 at rest.
var _flash: float = 0.0:
	set(v):
		_flash = v
		queue_redraw()
var _flash_tween: Tween = null
var _hint: String = ""


func _init() -> void:
	set_notify_transform(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		# Reading it re-arms the notification: an unread transform is not
		# announced a second time.
		get_global_transform()
		moved.emit()


func _get_minimum_size() -> Vector2:
	return Vector2(socket_px, socket_px + line_px)


## An element socket carrying less than the player last set there.
class Trim extends RefCounted:
	## The socket's name in its tray ([method InfusionChoices.Field.title]).
	var title: String
	var element: Element
	var carried: int
	var wished: int
	## What the payer's pool holds of [member element].
	var held: int
	## What the pool must still gain to pay it whole ([method ArmedStack.short_of]);
	## 0 or less when it pays it today and the plan only has to be armed again.
	var short: int

	## The line under the socket: "3 of 6 · 4 banked".
	func line() -> String:
		return "%d of %d · %d banked" % [carried, wished, held]

	## The tooltip's sentence, a default text.
	func sentence() -> String:
		if short > 0:
			return "Set to %d; the pool pays %d now and is %d short of the rest." % [wished, carried, short]
		return "Set to %d; the pool pays it now, arm again to take it." % wished


## What [param field] carries short of [param wish], the pair of fields the
## player last set, or null when it carries it whole, nothing is wished there,
## another element sits there, or the wished one is refused. The one judge of a
## trimmed socket: its line, its tooltip and a tray's notice all read it.
static func trim_of(field: InfusionChoices.Field, wish: ElementFields) -> Trim:
	if field == null or wish == null:
		return null
	var wanted := InfusionChoices.held_in(wish, field.socket)
	var mine := field.forged()
	if wanted[1] <= mine[1] or (mine[1] > 0 and mine[0] != wanted[0]) \
			or not field.refusal(wanted[0]).is_empty():
		return null
	var out := Trim.new()
	out.title = field.title()
	out.element = ElementRoster.shared().by_id(wanted[0])
	out.carried = mine[1]
	out.wished = wanted[1]
	out.held = ElementPool.held(field.payer(), wanted[0])
	out.short = ArmedStack.short_of(field.payer(), wish,
			field.socket == InfusionChoices.RIDE_SOCKET, field.spent_beside_fields())
	return out


## Show element socket [param field]: its element and points over
## [method InfusionChoices.Field.over], an empty socket's default as "innate",
## else empty (a null [param field] too). With points in it the tooltip names
## it ([method field_tooltip]). Carrying less than [param wish] (null: no wish)
## it reads [method Trim.line] with a dim run to the wished points, and a wish
## given up whole waits behind the socket ([method show_remembered]).
func show_field(field: InfusionChoices.Field, wish: ElementFields = null) -> void:
	var trim := trim_of(field, wish)
	if trim != null and trim.carried <= 0:
		show_remembered(trim.element.identity, trim.line(), trim.sentence(),
				"%s: %s. %s Click to change, right-click to forget it" % [
				trim.title, trim.element.identity.noun, trim.sentence()])
		return
	var element := ElementRoster.shared().by_id(field.shown()) if field != null else null
	if element == null:
		show_empty()
		return
	var id := element.id()
	var mine := field.forged()
	var points: int = mine[1] if mine[0] == id else 0
	var over := field.over(id)
	if points <= 0:
		show_filled(element.identity, 0, over, "innate")
		return
	show_filled(element.identity, points, over,
			trim.line() if trim != null else "%d/%d" % [points, over],
			field_tooltip(field, element, points, trim))
	if trim != null and not disabled:
		_wish_fill = clampf(float(trim.wished) / maxf(over, 1.0), 0.0, 1.0)


## What a filled element socket says of itself, a default text: "Shape:
## Lightning, 6 points (level 3), 10 banked. Scroll to step, click to change,
## right-click to empty". The field's name is its tray's word ([method InfusionChoices.Field.title]),
## the level a shape's that climbs by level ([method InfusionChoices.Field.climbs]),
## and "banked" what the payer's pool holds ([method ElementPool.held]) — the
## pool, not what the socket's line reads its points over. [param trim] adds
## its sentence.
static func field_tooltip(field: InfusionChoices.Field, element: Element, points: int,
		trim: Trim = null) -> String:
	var id := element.id()
	var level := " (level %d)" % EdgeGoOff.level_for_points(points) if field.climbs(id) else ""
	return "%s: %s, %d %s%s, %d banked. %sScroll to step, click to change, right-click to empty" % [
			field.title(), element.identity.noun, points, "point" if points == 1 else "points", level,
			ElementPool.held(field.payer(), id), trim.sentence() + " " if trim != null else ""]


## The share of the edge the wished run traces, 0 when none shows.
func wished_run() -> float:
	return _wish_fill


func show_empty() -> void:
	_paint(State.EMPTY, null, 0.0, "")


## Empty, with a setting waiting behind it: [param identity] dimmed over
## [param line], and [param reason] (never empty) why it is not in the socket.
## A right-click still reports [signal cleared], so the host can drop it. A
## non-empty [param tooltip] is said in place of the two.
func show_remembered(identity: Identity, line: String, reason: String,
		tooltip: String = "") -> void:
	_paint(State.EMPTY, identity, 0.0, line, reason, tooltip)


## Whether an empty socket shows a setting waiting behind it.
func is_remembered() -> bool:
	return not _waiting_reason.is_empty()


## [param points] of [param over] socketed, reading [param line]. A non-empty
## [param tooltip] is what the socket says of itself in place of its line.
func show_filled(identity: Identity, points: int, over: int, line: String,
		tooltip: String = "") -> void:
	_paint(State.FILLED, identity, clampf(float(points) / maxf(over, 1.0), 0.0, 1.0), line, "", tooltip)


## A ghost labelled [param label] (e.g. "INT 1000").
func show_locked(label: String) -> void:
	_paint(State.LOCKED, null, 0.0, label)


## The text under the ring: the exchange line when filled, the unlock label when locked.
func line_text() -> String:
	return _line


func _paint(p_state: State, identity: Identity, fill: float, line: String,
		waiting_reason: String = "", own_tooltip: String = "") -> void:
	if disabled:
		p_state = State.EMPTY
		identity = null
		fill = 0.0
		line = ""
		waiting_reason = ""
		own_tooltip = ""
	state = p_state
	_identity = identity
	shown_id = identity.id if identity != null else &""
	_fill = fill
	_line = line
	_waiting_reason = waiting_reason
	_own_tooltip = own_tooltip
	_wish_fill = 0.0
	_sync_pointer()
	queue_redraw()


## What the pointer is told here: the tooltip, and a hand only where a click does something.
func _sync_pointer() -> void:
	tooltip_text = _tooltip()
	mouse_default_cursor_shape = CURSOR_ARROW if state == State.LOCKED or disabled \
			or not held_reason.is_empty() else CURSOR_POINTING_HAND


func _tooltip() -> String:
	if not held_reason.is_empty():
		return held_reason
	if disabled:
		return disabled_tooltip
	match state:
		State.LOCKED:
			return "Another infusion socket at %s" % _line
		State.FILLED:
			if not _own_tooltip.is_empty():
				return _own_tooltip
			return "%s — click to change, right-click to empty" % _line
	if is_remembered():
		if not _own_tooltip.is_empty():
			return _own_tooltip
		return "%s: %s still set — click to change, right-click to forget it" % [_waiting_reason, _line]
	return empty_tooltip


## Say [param text] under the ring for [member flash_seconds], fading out.
func flash_hint(text: String) -> void:
	_hint = text
	flash_label()


## The last hint flashed.
func hint_text() -> String:
	return _hint


## Fade the label from full alpha to its resting alpha; a re-tap restarts it.
func flash_label() -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	_flash = 1.0
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, ^"_flash", 0.0, flash_seconds)


## The locked label's current alpha.
func label_alpha() -> float:
	return lerpf(ghost_label_alpha, 1.0, _flash)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	# An element socket owns the scroll whatever its state: a tick nobody
	# accepts zooms the board.
	if (index == InfusionChoices.SHAPE_SOCKET or index == InfusionChoices.RIDE_SOCKET) \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		accept_event()
		if not disabled:
			stepped.emit(index, 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return
	if disabled:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
		return
	if state == State.LOCKED:
		if event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			flash_label()
			locked_tapped.emit(index)
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		toggled.emit(index)
	elif event.button_index == MOUSE_BUTTON_RIGHT and (state == State.FILLED or is_remembered()):
		accept_event()
		cleared.emit(index)


## What [method _draw] writes under the ring: nothing while this socket's wheel
## is open over it, else the hint while it flashes, else the line.
func drawn_line() -> String:
	if is_open:
		return ""
	return _hint if _is_hinting() else _line


func _is_hinting() -> bool:
	return state != State.LOCKED and not _hint.is_empty() and _flash > 0.0


func _draw() -> void:
	var r := socket_px * 0.5 - _RING_WIDTH
	var center := Vector2(size.x * 0.5, socket_px * 0.5)
	var grey := Emissive.neutral(Emissive.stops(Emissive.Tier.INERT))
	var tint := grey
	if state == State.FILLED and _identity != null:
		tint = Emissive.at(_identity.tint, Emissive.stops(emissive_tier))
	elif is_remembered():
		tint = Emissive.at(_identity.tint, Emissive.stops(Emissive.Tier.INERT))
	var track_alpha := ghost_alpha if state == State.LOCKED or disabled else (0.9 if is_open else 0.5)
	var frame := BadgeFrames.shared().frame_for(Identity.Kind.ASPECT).vertices(center, r)
	var loop := frame.duplicate()
	loop.append(frame[0])
	draw_colored_polygon(frame, Color(grey, disc_alpha_locked if state == State.LOCKED or disabled else disc_alpha_open))
	if state == State.FILLED:
		draw_colored_polygon(frame, Color(tint, fill_alpha_filled))
	draw_polyline(loop, Color(grey, track_alpha), _RING_WIDTH, true)
	if crystal:
		var d := r + crystal_reach_px
		var gem := PackedVector2Array([center + Vector2(0, -d), center + Vector2(d, 0),
				center + Vector2(0, d), center + Vector2(-d, 0), center + Vector2(0, -d)])
		draw_polyline(gem, Color(tint if state == State.FILLED else grey, track_alpha), 1.0, true)
	if state == State.FILLED:
		if _wish_fill > 0.0:
			draw_polyline(perimeter_run(frame, _wish_fill), Color(tint, wish_alpha), _RING_WIDTH, true)
		if _fill > 0.0:
			draw_polyline(perimeter_run(frame, _fill), tint, _RING_WIDTH, true)
	if state == State.FILLED or is_remembered():
		var glyph_px := int(socket_px * glyph_scale)
		var glyph := IdentityBadge.glyph(_identity, glyph_px)
		if glyph != null:
			draw_texture_rect(glyph, Rect2(center - Vector2.ONE * glyph_px * 0.5, Vector2.ONE * glyph_px), false,
					Color(tint, ghost_alpha) if is_remembered() else tint)
	var hinting := _is_hinting()
	var line := drawn_line()
	if line.is_empty() or line_px <= 0:
		return
	var font := get_theme_default_font()
	var text_color := Color(grey, label_alpha()) if state == State.LOCKED else Color(tint, 0.9)
	if is_remembered():
		text_color = Color(tint, ghost_label_alpha)
	if hinting:
		text_color = Color(grey, _flash)
	var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, _FONT_PX).x
	var at := Vector2(size.x * 0.5 - width * 0.5, socket_px + line_px - 2.0)
	draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, _FONT_PX, text_color)



## The run along closed polygon [param vertices] (in screen order, clockwise
## with y down) covering [param fraction] of its perimeter, from the midpoint of
## its topmost edge; empty at 0, the whole closed loop at 1.
static func perimeter_run(vertices: PackedVector2Array, fraction: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := vertices.size()
	if n < 2 or fraction <= 0.0:
		return out
	var top := 0
	for i in n:
		if (vertices[i] + vertices[(i + 1) % n]).y < (vertices[top] + vertices[(top + 1) % n]).y:
			top = i
	var perimeter := 0.0
	for i in n:
		perimeter += vertices[i].distance_to(vertices[(i + 1) % n])
	var left := perimeter * minf(fraction, 1.0)
	var at := (vertices[top] + vertices[(top + 1) % n]) * 0.5
	out.append(at)
	var k := (top + 1) % n
	for _step in n + 1:
		var next := vertices[k]
		var leg := at.distance_to(next)
		if leg >= left:
			out.append(at.move_toward(next, left))
			return out
		left -= leg
		out.append(next)
		at = next
		k = (k + 1) % n
	return out
