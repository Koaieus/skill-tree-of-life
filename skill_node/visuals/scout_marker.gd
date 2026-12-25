class_name ScoutMarker
extends Node2D

## The face of a scouted node, two looks that may draw together:
## [member own], my camp watches this node — a thin ring just outside the rim
## in [member def]'s tint, with its icon (if authored) centred above; and
## [member watched], my camp's node is being watched — four broken brackets
## biting inward, in a tint of their own. The second look says nothing of who
## watches or how strongly, so it takes neither [member def]'s icon nor any
## camp's colour.
## Instanced lazily by [SkillNode] on the node's first mark, so an unscouted
## node — the common case — carries nothing. Plain `_draw`, no material: a
## per-node material would break the node batch (`.claude/rules/rendering-performance.md`).

const _BRACKETS := 4

## The status that owns the look — authored on the scene so face and rules
## are both data; [VisionSystem.scouted_def] is the same def's other door.
@export var def: StatusDef
@export var ring_gap: float = 5.0
@export var ring_width: float = 2.0
## Height the icon is drawn at, whatever the texture's own size. Tentative,
## easy to change.
@export_range(4.0, 64.0, 1.0, "or_greater") var icon_px: float = 22.0:
	set(value):
		icon_px = value
		queue_redraw()

## The watched look. Tentative, easy to change.
@export_group("Watched")
## Unlit: keep every channel at or below 1.0.
@export var watched_tint: Color = Color(1.0, 0.45, 0.75):
	set(value):
		watched_tint = value
		queue_redraw()
## Distance from the node's rim to the brackets, outside the own ring.
@export_range(0.0, 40.0, 0.5, "or_greater") var watched_gap: float = 12.0:
	set(value):
		watched_gap = value
		queue_redraw()
@export_range(0.5, 10.0, 0.5, "or_greater") var watched_width: float = 4.0:
	set(value):
		watched_width = value
		queue_redraw()
## Angle one bracket covers.
@export_range(5.0, 90.0, 1.0, "radians_as_degrees") var watched_arc: float = deg_to_rad(44.0):
	set(value):
		watched_arc = value
		queue_redraw()
## Length of the tick each bracket points at the node.
@export_range(0.0, 20.0, 0.5, "or_greater") var watched_tick: float = 8.0:
	set(value):
		watched_tick = value
		queue_redraw()

## Draw the scouting camp's look: "my camp watches this node".
var own: bool = false:
	set(value):
		own = value
		queue_redraw()
## Draw the scouted side's look: "this node of my camp is being watched".
var watched: bool = false:
	set(value):
		watched = value
		queue_redraw()

var ring_radius: float = 0.0:
	set(value):
		ring_radius = value
		queue_redraw()


func _draw() -> void:
	if own:
		_draw_own()
	if watched:
		_draw_watched()


func _draw_own() -> void:
	var tint: Color = def.tint if def != null else Color.WHITE
	draw_arc(Vector2.ZERO, ring_radius + ring_gap, 0.0, TAU, 48, tint, ring_width, true)
	var icon: Texture2D = def.icon if def != null else null
	if icon != null:
		var size := Vector2(icon_px * icon.get_width() / icon.get_height(), icon_px)
		draw_texture_rect(icon,
				Rect2(Vector2(-size.x * 0.5, -(ring_radius + ring_gap + size.y + 2.0)), size),
				false, tint)


## The brackets sit on the diagonals: straight up belongs to the node's readouts.
func _draw_watched() -> void:
	var r := ring_radius + watched_gap
	for i in _BRACKETS:
		var mid := TAU * (i + 0.5) / _BRACKETS
		draw_arc(Vector2.ZERO, r, mid - watched_arc * 0.5, mid + watched_arc * 0.5, 12,
				watched_tint, watched_width, true)
		var dir := Vector2.from_angle(mid)
		draw_line(dir * r, dir * (r - watched_tick), watched_tint, watched_width, true)
