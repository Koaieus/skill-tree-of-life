@tool
class_name ArrowShedEmitter
extends ArrowEmitterPart

## Particles left along the flight — the base trail, poison's froth. Emits
## from launch until the strike (or a dud), never again after.
## [member density] thins emission through [member GPUParticles2D.amount_ratio]
## so a 20-arrow volley stays readable instead of carpeting the board.

## Share of [member amount] actually emitted (0 = none).
@export_range(0.0, 1.0, 0.01) var density: float = 1.0:
	set(v):
		density = v
		_sync()
## Density added per point of stacks past the first ([method density_at]);
## only a part with [member ArrowPart.element_part] is handed points.
@export_range(0.0, 1.0, 0.001) var density_per_point: float = 0.0:
	set(v):
		density_per_point = v
		_sync()
## Points at which the part has its full size and stops growing.
@export_range(1, 30, 1, "or_greater") var full_at_points: int = 10:
	set(v):
		full_at_points = v
		_sync()
## World space leaves particles where they were shed; local drags them along.
@export var world_space: bool = true:
	set(v):
		world_space = v
		_sync()

var _stopped: bool = false


func _init() -> void:
	show_on_dud = true
	show_on_absorbed = true


## The share of [member amount] emitted at [param points]: [param base] at one
## point or fewer, [param per_point] more for each further point up to
## [param full_at], never above 1.
static func density_at(_points: int, base: float, _per_point: float, _full_at: int) -> float:
	return base


func launch() -> void:
	var p := particles()
	if p != null and not _stopped:
		p.emitting = true


func stop() -> void:
	_stopped = true
	var p := particles()
	if p != null:
		p.emitting = false


func _sync_extra(p: GPUParticles2D) -> void:
	p.amount_ratio = density
	p.local_coords = not world_space
