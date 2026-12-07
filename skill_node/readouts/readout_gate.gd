@tool
class_name ReadoutGate
extends RefCounted

## The one show rule every on-node readout composes, one gate per layer:
##
##   shown = live AND has content AND look revealed AND (mode == ON OR
##           (mode == AUTO AND ((hover_counts AND hovered) OR wants)))
##
## The gate is the layer's only show/hide owner, and hide is alpha 0 only: the
## layer's `visible` is never written. "Live" is false in the scene open for
## editing ([method Node.is_part_of_edited_scene]), where the gate writes no
## alpha at all — an editor save must store nothing from live state.
##
## "Look revealed" is [method SkillNode.is_look_revealed]; the mode is the
## board's [ReadoutPolicy] for this gate's id ([method Graph.get_readout_policy];
## a node in no graph reads AUTO). The layer supplies only its own contextual
## reason through [method set_wants]. The gate fades the layer's `modulate.a`
## through the layer's [TweenClock] and emits [signal shown_changed] on each
## real flip — never at construction, which snaps the alpha silently; read
## [method is_shown] for the starting state. See docs/domain/node-readouts.md.

signal shown_changed(shown: bool)

## Shared fade defaults (the health bar's). Tentative, easy to change: a layer
## passes its own from its own `@export`s.
const DEFAULT_FADE_IN := 0.12
const DEFAULT_FADE_OUT := 0.45

var _layer: CanvasItem
var _id: StringName
var _node: SkillNode
var _clock: TweenClock
var _fade_in: float
var _fade_out: float
var _hover_counts: bool

var _hovered: bool = false
var _wants: bool = false
var _shown: bool = false
var _tween: Tween
# Bound so the old ones can be disconnected on a rebind.
var _graph: Graph
var _policy: ReadoutPolicy
var _has_content: bool = true
## False for a layer in the scene open for editing: a `@tool` readout there
## writes nothing a save would store, so it never shows and never touches alpha.
var _live: bool = true


func _init(layer: CanvasItem, id: StringName, node: SkillNode, clock: TweenClock,
		fade_in: float = DEFAULT_FADE_IN, fade_out: float = DEFAULT_FADE_OUT,
		hover_counts: bool = true) -> void:
	_layer = layer
	_id = id
	_node = node
	_clock = clock
	_fade_in = fade_in
	_fade_out = fade_out
	_hover_counts = hover_counts
	_hovered = node.is_mouse_hovered()
	node.hover_changed.connect(_on_hover_changed)
	node.sensed_changed.connect(_evaluate)
	node.tree_entered.connect(_on_node_entered_tree)
	_bind_graph()
	_live = not layer.is_part_of_edited_scene()
	_shown = _compute()
	if _live:
		_layer.modulate.a = 1.0 if _shown else 0.0


## The layer's own contextual reason to show under AUTO.
func set_wants(wants: bool) -> void:
	if _wants == wants:
		return
	_wants = wants
	_evaluate()


## The layer's content veto, beside the fog veto: no content, never shown.
## Losing content snaps to alpha 0 (no fade-out ghost of a bar with nothing to
## show); regaining it fades in as usual.
func set_has_content(has: bool) -> void:
	if _has_content == has:
		return
	_has_content = has
	if has or not _shown:
		_evaluate()
		return
	_kill_tween()
	_shown = false
	if _live:
		_layer.modulate.a = 0.0
	shown_changed.emit(false)


func is_shown() -> bool:
	return _shown


func _compute() -> bool:
	if not _live or not _has_content or not _node.is_look_revealed():
		return false
	var mode := _policy.mode_of(_id) if _policy != null else ReadoutPolicy.Mode.AUTO
	match mode:
		ReadoutPolicy.Mode.ON:
			return true
		ReadoutPolicy.Mode.AUTO:
			return (_hover_counts and _hovered) or _wants
	return false


func _evaluate() -> void:
	var shown := _compute()
	if shown == _shown:
		return
	_shown = shown
	_fade_to(1.0 if shown else 0.0)
	shown_changed.emit(shown)


func _kill_tween() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null


func _fade_to(alpha: float) -> void:
	_kill_tween()
	# Entering the tree, the node's tree_entered fires before its children
	# join: a layer outside the tree cannot tween, so it snaps.
	if not _layer.is_inside_tree():
		_layer.modulate.a = alpha
		return
	_tween = _clock.tween(_layer)
	_tween.tween_property(_layer, "modulate:a", alpha, _fade_in if alpha > 0.0 else _fade_out) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _on_hover_changed(hovered: bool) -> void:
	_hovered = hovered
	_evaluate()


func _on_node_entered_tree() -> void:
	_bind_graph()
	_evaluate()


func _on_policy_swapped() -> void:
	_bind_policy()
	_evaluate()


func _bind_graph() -> void:
	var graph := _node.get_graph()
	if graph != _graph:
		if _graph != null and _graph.readout_policy_changed.is_connected(_on_policy_swapped):
			_graph.readout_policy_changed.disconnect(_on_policy_swapped)
		_graph = graph
		if _graph != null:
			_graph.readout_policy_changed.connect(_on_policy_swapped)
	_bind_policy()


func _bind_policy() -> void:
	var policy := _graph.get_readout_policy() if _graph != null else null
	if policy == _policy:
		return
	if _policy != null and _policy.changed.is_connected(_evaluate):
		_policy.changed.disconnect(_evaluate)
	_policy = policy
	if _policy != null:
		_policy.changed.connect(_evaluate)
