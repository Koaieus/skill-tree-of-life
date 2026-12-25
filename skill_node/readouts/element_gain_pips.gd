@tool
class_name ElementGainPips
extends Control

## An entity's element gains (points a turn, [member Element.stat]) as pips: one
## group an element in roster order, in its [member Identity.tint], one pip a
## point; an element that gains nothing has no group. The bank
## ([member Element.pool]) is its holder's secret and is never read here.
##
## Two hosts, one drawing. On a core, [SkillNode] hands itself in
## ([method attach_node]): the block stands beside the node and shows under a
## [ReadoutGate] (id [constant ReadoutPolicy.ELEMENT_GAIN], hover never counts).
## With no node (the hero card) there is no gate, and a container lays it out
## by its minimum size. Plain `_draw`, no material.
## See docs/domain/node-readouts.md.

## Drawn in the scene open for editing when nothing is bound, so a knob can be
## judged there. Never reported by a read.
const _PREVIEW_GAINS: Dictionary[StringName, int] = {&"fire": 3, &"ice": 1, &"lightning": 12}

## On a core only: level with the bars of `skill_node.tscn`. Not authored on the
## scene, where the hero card's instance would rise over a modal.
const _CORE_Z := 10

## Every knob here is tentative, easy to change.
@export_range(0.5, 20.0, 0.5, "or_greater") var pip_radius: float = 3.0:
	set(value):
		pip_radius = value
		_relayout()
## Space between two pips of one group.
@export_range(0.0, 20.0, 0.5, "or_greater") var pip_gap: float = 2.0:
	set(value):
		pip_gap = value
		_relayout()
## Space between two groups, along a line and between lines.
@export_range(0.0, 40.0, 0.5, "or_greater") var group_gap: float = 3.0:
	set(value):
		group_gap = value
		_relayout()
@export_range(1, 3, 1, "or_greater") var groups_per_line: int = 1:
	set(value):
		groups_per_line = maxi(value, 1)
		_relayout()
## The most pips one group draws; [member number_past_max] picks what a gain
## above it looks like.
@export_range(1, 30, 1, "or_greater") var max_pips_per_element: int = 10:
	set(value):
		max_pips_per_element = maxi(value, 1)
		_relayout()
## A gain above the most draws one pip and its number, so no group is ever wider
## than a full one; off, it draws the most pips and a small "+".
@export var number_past_max: bool = false:
	set(value):
		number_past_max = value
		_relayout()
## The number's font size. It stands taller than a pip and claims no more height.
@export_range(6, 24, 1, "or_greater") var number_px: int = 10:
	set(value):
		number_px = maxi(value, 6)
		_relayout()
## [constant Emissive.Tier.INERT] gives a mark that does not glow.
@export var tier: Emissive.Tier = Emissive.Tier.LABEL:
	set(value):
		tier = value
		queue_redraw()

@export_group("On a core")
## The side of the node the block stands on; 0 is to the right. Straight up and
## straight down belong to the bars and the other pips.
@export_range(-180.0, 180.0, 1.0) var anchor_bearing_deg: float = 0.0:
	set(value):
		anchor_bearing_deg = value
		_place()
## From the node's centre to the block's near edge, in node radii: past the
## widest addon band (SpikeRing, 1.45).
@export_range(1.0, 4.0, 0.05, "or_greater") var anchor_offset_r: float = 1.6:
	set(value):
		anchor_offset_r = value
		_place()

## The host node's live radius, pushed by [SkillNode].
var node_radius: float = 0.0:
	set(value):
		node_radius = value
		_place()

## The one door the gate's fades come through; a test sets `clock.manual`.
var clock := TweenClock.new()

var _node: SkillNode = null
var _board: StatBoard = null
var _gate: ReadoutGate = null
var _subs := SubBag.new()
## Element id to whole points a turn, uncapped, only those above 0, in roster order.
var _gains: Dictionary[StringName, int] = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_relayout()


## Stand this block beside [param node] and show it under that node's gate. Call
## once, after `add_child`: the gate asks which tree it is in.
func attach_node(node: SkillNode) -> void:
	_node = node
	z_index = _CORE_Z
	_gate = ReadoutGate.new(self, ReadoutPolicy.ELEMENT_GAIN, node, clock,
			ReadoutGate.DEFAULT_FADE_IN, ReadoutGate.DEFAULT_FADE_OUT, false)
	_sync_gate()
	_relayout()


## Follow [param board]'s gains (null detaches), dropping every subscription on
## the last one.
func bind_board(board: StatBoard) -> void:
	if _board == board:
		return
	_subs.clear()
	_board = board
	if _board != null:
		# An entity's count facets are minted at its bring-up, which may come
		# after this bind.
		_subs.on(_board.stat_created, _on_stat_created)
		for element in ElementRoster.shared().elements:
			var stat := _gain_stat(element)
			if stat != null:
				_subs.on(stat.value_changed, _refresh)
	_refresh()


## Element id to the count the mark tells (its pips, or its number), only the
## elements above 0, in roster order. Filled whether or not the fog lets the mark
## show; [method is_shown] answers that.
func shown_counts() -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for id: StringName in _gains:
		out[id] = _gains[id] if number_past_max else mini(_gains[id], max_pips_per_element)
	return out


## Whether the mark is up: its gate's answer on a core, else a board bound.
func is_shown() -> bool:
	return _gate.is_shown() if _gate != null else _board != null


func _gain_stat(element: Element) -> ScalarStat:
	if _board == null or element == null:
		return null
	return _board.facet(element.id(), StatDef.Role.COUNT)


func _on_stat_created(id: StringName, stat: Stat) -> void:
	if ElementRoster.shared().for_stat(id) == null:
		return
	_subs.on(stat.value_changed, _refresh)
	_refresh()


func _refresh() -> void:
	var gains: Dictionary[StringName, int] = {}
	for element in ElementRoster.shared().elements:
		var stat := _gain_stat(element)
		var gain := int(stat.get_value()) if stat != null else 0
		if gain > 0:
			gains[element.id()] = gain
	_gains = gains
	_sync_gate()
	_relayout()


func _sync_gate() -> void:
	if _gate == null:
		return
	_gate.set_has_content(not _gains.is_empty())
	_gate.set_wants(_board != null)


# ── Layout ────────────────────────────────────────────────────────────────────

func _drawn_gains() -> Dictionary[StringName, int]:
	if _board == null and _node == null and is_part_of_edited_scene():
		return _PREVIEW_GAINS
	return _gains


func _is_numbered(gain: int) -> bool:
	return number_past_max and gain > max_pips_per_element


## A group's width: its pips, and one more cell for the "+" of a capped gain; or
## one pip and the number.
func _group_width(gain: int) -> float:
	if _is_numbered(gain):
		return pip_radius * 2.0 + pip_gap + get_theme_default_font().get_string_size(
				str(gain), HORIZONTAL_ALIGNMENT_LEFT, -1, number_px).x
	var cells := mini(gain, max_pips_per_element) + (1 if gain > max_pips_per_element else 0)
	return cells * pip_radius * 2.0 + (cells - 1) * pip_gap


func _get_minimum_size() -> Vector2:
	var gains := _drawn_gains()
	var widest := 0.0
	var line := 0.0
	var index := 0
	for id: StringName in gains:
		line = _group_width(gains[id]) + (0.0 if index % groups_per_line == 0 else line + group_gap)
		widest = maxf(widest, line)
		index += 1
	var lines := ceili(index / float(groups_per_line))
	return Vector2(widest, lines * pip_radius * 2.0 + maxi(lines - 1, 0) * group_gap)


func _relayout() -> void:
	update_minimum_size()
	_place()
	queue_redraw()


## On a core only: a Control under a Node2D keeps its old size when its minimum
## drops, so the block is fitted here before it is placed.
func _place() -> void:
	if _node == null:
		return
	size = get_combined_minimum_size()
	var toward := Vector2.from_angle(deg_to_rad(anchor_bearing_deg))
	var half := size * 0.5
	var reach := anchor_offset_r * node_radius + half.dot(toward.abs())
	position = toward * reach - half


func _draw() -> void:
	var gains := _drawn_gains()
	var at := Vector2(pip_radius, pip_radius)
	var index := 0
	for id: StringName in gains:
		if index > 0 and index % groups_per_line == 0:
			at = Vector2(pip_radius, at.y + pip_radius * 2.0 + group_gap)
		_draw_group(at, gains[id], ElementRoster.shared().by_id(id).identity.tint)
		at.x += _group_width(gains[id]) + group_gap
		index += 1


func _draw_group(at: Vector2, gain: int, tint: Color) -> void:
	var color := Emissive.at(tint, Emissive.stops(tier))
	var step := Vector2(pip_radius * 2.0 + pip_gap, 0.0)
	if _is_numbered(gain):
		draw_circle(at, pip_radius, color, true, -1.0, true)
		var font := get_theme_default_font()
		var baseline := (font.get_ascent(number_px) - font.get_descent(number_px)) * 0.5
		draw_string(font, at + Vector2(pip_radius + pip_gap, baseline), str(gain),
				HORIZONTAL_ALIGNMENT_LEFT, -1, number_px, color)
		return
	var pips := mini(gain, max_pips_per_element)
	for i in pips:
		draw_circle(at + step * i, pip_radius, color, true, -1.0, true)
	if gain > pips:
		var plus := at + step * pips
		var width := maxf(pip_radius * 0.5, 1.0)
		draw_line(plus + Vector2.LEFT * pip_radius, plus + Vector2.RIGHT * pip_radius, color, width, true)
		draw_line(plus + Vector2.UP * pip_radius, plus + Vector2.DOWN * pip_radius, color, width, true)
