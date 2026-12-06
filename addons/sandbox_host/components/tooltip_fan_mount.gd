@tool
class_name SandboxTooltipFanMount
extends Node
## Puts the real hover tooltip ([TooltipFan]) into a sandbox tab's world: drop
## one into the panel scene, call [method mount] once the world's [Graph]
## exists (again after a rebuild), and [method attach_motion] the container
## that hosts the world's SubViewport with the panel's own hit-test.
##
## The fan lives in a [CanvasLayer] inside the world's SubViewport: it anchors
## at the node's canvas-space position, so it must share the nodes' viewport
## but not their camera. It ignores the global hover Events (every tab's world
## shares them) and is driven only by this mount. Which members show is the
## graph's [ReadoutPolicy]; [method mount] writes the two exports below into it
## once. See docs/domain/sandbox-framework-components.md.

## The [FanUnit]s (by node name in `fan.tscn`) this tab shows; empty = every
## unit. Bridge: [method mount] sets them ON in the graph's policy, the rest OFF.
@export var pinned_units: Array[StringName] = [&"NodeStats", &"EffectReadout"]
## Bridge: the pinned units (and the roots) go ON — shown without Shift, kept up
## after the pointer leaves — rather than AUTO. An editor tab has no Shift.
@export var force_more_info := true

const _FAN_SCENE := preload("res://ui/tooltip_fan/tooltip_fan.tscn")

## The live fan, or null before [method mount].
var fan: TooltipFan = null
var _layer: CanvasLayer = null
var _hovered: SkillNode = null


## (Re)builds the fan under [param world_canvas_parent] — any node inside the
## world's SubViewport — bound to [param graph]. A previous mount is retired.
func mount(world_canvas_parent: Node, graph: Graph) -> TooltipFan:
	_release_node()
	_hovered = null
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
	_layer = CanvasLayer.new()
	_layer.name = "TooltipFanLayer"
	fan = _FAN_SCENE.instantiate() as TooltipFan
	# Before `_ready`, which is where the fan would subscribe to Events.
	fan.listen_to_events = false
	_layer.add_child(fan)
	world_canvas_parent.add_child(_layer)
	fan.bind(graph)
	_write_policy(graph)
	var viewport := _layer.get_viewport()
	fan.usable_rect_source = func() -> Rect2: return viewport.get_visible_rect()
	return fan


## Translates [member pinned_units] / [member force_more_info] into the graph's
## policy, touching only the tooltip ids: roots and pinned units ON (AUTO without
## [member force_more_info]), every other unit OFF.
func _write_policy(graph: Graph) -> void:
	if graph == null:
		return
	var policy := graph.get_readout_policy()
	var shown := ReadoutPolicy.Mode.ON if force_more_info else ReadoutPolicy.Mode.AUTO
	for id in TooltipFan.READOUT_IDS:
		var unit := String(id).trim_prefix("tooltip.")
		var pinned := unit == "Roots" or pinned_units.is_empty() or StringName(unit) in pinned_units
		policy.set_mode(id, shown if pinned else ReadoutPolicy.Mode.OFF)


## Fans out around [param node]; null unhovers. The same node again is a no-op.
func hover(node: SkillNode) -> void:
	if node == null:
		unhover()
		return
	if node == _hovered or fan == null or not is_instance_valid(fan):
		return
	_hovered = node
	node.set_pointer_hover(true)
	fan.show_for(node)


## Whether the pointer's own hit-test is over a node right now — never what a
## code-driven [method hover] set.
func is_pointer_over_node() -> bool:
	return false


func unhover() -> void:
	if _hovered == null:
		return
	_release_node()
	_hovered = null
	if fan != null and is_instance_valid(fan):
		fan.hide_fan()


func _release_node() -> void:
	if _hovered != null and is_instance_valid(_hovered):
		_hovered.set_pointer_hover(false)


## Hovers whatever [param pick] (`func(local_pos: Vector2) -> SkillNode`, null
## for empty space) returns under the pointer as it moves over [param
## container]; leaving the container unhovers.
func attach_motion(container: Control, pick: Callable) -> void:
	container.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			hover(pick.call((event as InputEventMouseMotion).position) as SkillNode))
	container.mouse_exited.connect(unhover)
