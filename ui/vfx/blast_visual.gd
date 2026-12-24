@tool
class_name BlastVisual
extends Node2D

## One board blast's ring: centred on the blast's node, sweeping out to the
## sim's own reach ([member radius] — [member BlastMark.reach], never a visual
## guess) and fading, in the [member identity]'s heat. Drawn in [method _draw],
## no particles. The same blast going off again while it plays is one
## [method repulse], never a second ring. Riders are layered by [member companions] — scenes
## instantiated at [method play] and each handed [member riders]; empty = the
## plain ring. Knobs are tentative defaults, easy to change.

signal finished

## The ring's final radius in world px: the blast's real reach.
@export_range(0.0, 2000.0, 1.0) var radius: float = 120.0:
	set(value):
		radius = maxf(value, 0.0)
		for child in get_children():
			if &"radius" in child:
				child.set(&"radius", radius)
		queue_redraw()
## The detonation's power; only [member power_width] reads it.
@export_range(0, 500, 1) var power: int = 0:
	set(value):
		power = maxi(value, 0)
		queue_redraw()
## Seconds from detonation to gone.
@export_range(0.05, 2.0, 0.01) var duration: float = 0.35
## Stroke width in world px before [member power_width].
@export_range(0.5, 24.0, 0.1) var thickness: float = 2.0:
	set(value):
		thickness = value
		queue_redraw()
## Extra stroke px per power unit; 0 = every blast draws one width.
@export_range(0.0, 2.0, 0.01) var power_width: float = 0.0:
	set(value):
		power_width = value
		queue_redraw()
## The glow tier the ring is tinted to ([method Emissive.tint]).
@export var emissive_tier: Emissive.Tier = Emissive.Tier.ALERT:
	set(value):
		emissive_tier = value
		queue_redraw()
## Whose colour the ring carries; null = a neutral white ring (a mark naming
## no go-off), an element's when [BlastVFX] restyles a disc by its go-off.
@export var identity: Identity = null:
	set(value):
		identity = value
		queue_redraw()
## Opacity of a filled disc under the ring, in the ring's colour; 0 = a bare
## ring (a mark naming no go-off). [BlastVFX] raises it for an element's disc (Burning).
## Tentative, easy to change.
@export_range(0.0, 1.0, 0.01) var disc_fill: float = 0.0:
	set(value):
		disc_fill = value
		queue_redraw()
## The least share of [member radius] a re-pulse leaves the ring drawn at, so a
## repeat on the ring's first frames still shows one of readable size.
## Tentative, easy to change.
@export_range(0.0, 1.0, 0.05) var repulse_floor: float = 0.5:
	set(value):
		repulse_floor = value
		queue_redraw()
## How much a re-pulse lifts the disc's opacity and the ring's stroke for a
## moment, as a share of each, so every arrival of a fast volley shows; repeats
## never add up. 0 = the fade starting over is all. Tentative, easy to change.
@export_range(0.0, 1.0, 0.05) var repulse_flash: float = 0.25:
	set(value):
		repulse_flash = value
		queue_redraw()
## Seconds that lift takes to die away. Tentative, easy to change.
@export_range(0.01, 0.5, 0.01, "suffix:s") var repulse_flash_time: float = 0.1:
	set(value):
		repulse_flash_time = value
		queue_redraw()
## Rider layers, instantiated as children at [method play]; each gets
## [member riders], [member radius] and [member duration] if it declares them,
## and companion i also `rider` = riders[i] and `layer` = i ([BlastVFX] lays
## one per rider).
@export var companions: Array[PackedScene] = []

## The blast's rider identities: every non-staged status in the hit's span
## ([member BlastMark.riders]).
var riders: Array[Identity] = []

## The fade: 0 → 1 across [member duration] from the last cue.
var _t: float = 1.0
## The ring's growth: 0 → 1 across [member duration] from the first cue; 1 at
## rest so the editor shows the full ring.
var _sweep_t: float = 1.0
## A re-pulse's flash: 1 at the cue → 0 across [member repulse_flash_time].
var _flash: float = 0.0
var _playing := false
## Set once a sweep ends: a spent ring draws nothing until the next play.
var _spent := false


func _ready() -> void:
	set_process(_playing)


## Set the visual from [param mark] — reach, power, riders.
func setup(mark: BlastMark) -> void:
	radius = mark.reach
	power = mark.power
	riders = mark.riders.duplicate()


## Start the sweep and lay down the companions; [signal finished] at the end.
func play() -> void:
	for i in companions.size():
		var scene := companions[i]
		var companion := scene.instantiate() if scene != null else null
		if companion == null:
			continue
		if &"riders" in companion:
			companion.set(&"riders", riders)
		if &"radius" in companion:
			companion.set(&"radius", radius)
		if &"duration" in companion:
			companion.set(&"duration", duration)
		if &"rider" in companion and i < riders.size():
			companion.set(&"rider", riders[i])
		if &"layer" in companion:
			companion.set(&"layer", i)
		if &"layer_count" in companion:
			companion.set(&"layer_count", companions.size())
		add_child(companion)
	_t = 0.0
	_sweep_t = 0.0
	_flash = 0.0
	_playing = true
	_spent = false
	set_process(true)
	queue_redraw()


## The same blast went off again ([param mark]): the fade starts over, so the
## visual lives one [member duration] more, and the ring flashes. The ring keeps
## the size it has reached (at least [member repulse_floor]) and grows on, to
## [param mark]'s reach if that is larger. Lays no companions; nothing on a
## visual that is not playing.
func repulse(mark: BlastMark) -> void:
	if not _playing:
		return
	var drawn := radius * _sweep()
	radius = maxf(radius, mark.reach)
	power = maxi(power, mark.power)
	var share := maxf(drawn / radius if radius > 0.0 else 0.0, repulse_floor)
	_sweep_t = 1.0 - pow(1.0 - minf(share, 1.0), 1.0 / 3.0)
	_t = 0.0
	_flash = 1.0
	queue_redraw()


## The share of [member radius] the ring is drawn at: an ease-out of its growth.
func _sweep() -> float:
	return 1.0 - pow(1.0 - _sweep_t, 3.0)


func _process(delta: float) -> void:
	if not _playing:
		return
	var step := delta / maxf(duration, 0.001)
	_t = minf(_t + step, 1.0)
	_sweep_t = minf(_sweep_t + step, 1.0)
	_flash = maxf(_flash - delta / maxf(repulse_flash_time, 0.001), 0.0)
	queue_redraw()
	if _t >= 1.0:
		_playing = false
		_spent = true
		set_process(false)
		queue_redraw()
		finished.emit()


func _draw() -> void:
	if radius <= 0.0 or _spent:
		return
	var ring := radius * maxf(_sweep(), 0.02)
	var lift := 1.0 + repulse_flash * _flash
	var fade := 1.0 if _t < 0.5 else 1.0 - (_t - 0.5) * 2.0
	var base := identity.tint if identity != null else Color.WHITE
	var color := Emissive.tint(base, Emissive.stops(emissive_tier))
	color.a *= clampf(fade, 0.0, 1.0) if _playing else 1.0
	if disc_fill > 0.0:
		var fill := color
		fill.a *= minf(disc_fill * lift, 1.0)
		draw_circle(Vector2.ZERO, ring, fill)
	var width := (thickness + power_width * float(power)) * lift
	draw_arc(Vector2.ZERO, ring, 0.0, TAU, 96, color, width, true)
