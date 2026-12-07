@tool
extends PanelContainer

## Live tab panel for terrain (#1796): the authored board
## `scenes/dev/terrain_sandbox_graph.tscn` — a hub and three leaves, owned by one
## entity so each node's health bar stands beside its terrain bars — showing the
## hub's heat spreading to the leaves on a world turn and the terrain bars' flash
## and overflow flicker. The knobs write terrain through
## [method NodeCombat.add_terrain], step [method CombatWorld.flow_temperature],
## and tune the bars' timing and the view's zoom; whether the bars show is the
## tab's readout policy (its toolbar menu).

const _BOARD_SCENE: PackedScene = preload("res://scenes/dev/terrain_sandbox_graph.tscn")
## The OptionButton's item order, by node name on the board.
const _NODE_NAMES: Array[StringName] = [&"Hub", &"Leaf 1", &"Leaf 2", &"Leaf 3"]

@onready var _node: OptionButton = %Node
@onready var _t: HSlider = %T
@onready var _charge: HSlider = %Charge
@onready var _apply_button: Button = %Apply
@onready var _steps: SpinBox = %Steps
@onready var _step_turn: Button = %StepTurn
@onready var _flicker: HSlider = %Flicker
@onready var _flash: HSlider = %Flash
@onready var _zoom: HSlider = %Zoom
@onready var _reset_button: Button = %Reset
@onready var _readout: Label = %Readout
@onready var _stage: Node2D = %Stage
@onready var _world: SubViewport = %World

var _combat: CombatWorld = null
var _graph: Graph = null
var _hub: SkillNode = null
## Hub first, then the three leaves: the OptionButton's item order.
var _nodes: Array[SkillNode] = []


func noop(_obj: Object) -> void:
	pass


func _ready() -> void:
	_build_world()
	_connect_knobs()
	_world.size_changed.connect(_centre)
	_centre()
	_on_knob()
	await get_tree().process_frame
	_apply()


func _connect_knobs() -> void:
	for slider: HSlider in [_t, _charge, _flicker, _flash, _zoom]:
		slider.value_changed.connect(_on_knob.unbind(1))
	_apply_button.pressed.connect(_apply)
	_step_turn.pressed.connect(_step_world_turn)
	_reset_button.pressed.connect(_reset)


## Fresh live combat world, then the authored board under `%Stage`: the board's
## nodes register their combat with the live world as they enter the tree.
func _build_world() -> void:
	CombatWorld.reset_live()
	_combat = CombatWorld.live()
	_combat.terrain_settled.connect(_on_terrain_settled)
	_graph = _BOARD_SCENE.instantiate() as Graph
	_stage.add_child(_graph)
	_nodes.clear()
	for node_name in _NODE_NAMES:
		_nodes.append(_graph.get_node("Nodes/" + String(node_name)) as SkillNode)
	_hub = _nodes[0]


func _release_combat() -> void:
	if _combat != null:
		if _combat.terrain_settled.is_connected(_on_terrain_settled):
			_combat.terrain_settled.disconnect(_on_terrain_settled)
		_combat = null
	CombatWorld.reset_live()


## The board leaves the tree before the live world is dropped, so its nodes
## unregister from the world they joined.
func _teardown_world() -> void:
	if _graph != null:
		_stage.remove_child(_graph)
		_graph.queue_free()
		_graph = null
	_nodes.clear()
	_hub = null
	_release_combat()


func _centre() -> void:
	_stage.position = Vector2(_world.size) * 0.5


func _on_knob() -> void:
	_stage.scale = Vector2.ONE * _zoom.value
	for node in _nodes:
		node.terrain_bars.flicker_period = _flicker.value
		node.terrain_bars.flash_hold_s = _flash.value


func _selected_node() -> SkillNode:
	var index := _node.selected
	return _nodes[index] if index >= 0 and index < _nodes.size() else _hub


func _apply() -> void:
	var node := _selected_node()
	if node == null:
		return
	var c := node.get_combat()
	var fire := ElementRoster.shared().by_id(&"fire")
	var lightning := ElementRoster.shared().by_id(&"lightning")
	c.add_terrain(fire, int(_t.value) - c.terrain_t())
	c.add_terrain(lightning, int(_charge.value) - c.charge())
	_refresh_readout()


func _step_world_turn() -> void:
	CombatWorld.live().flow_temperature(int(_steps.value))
	_refresh_readout()


## Re-instance the authored board: terrain, HP and ownership all back to as authored.
func _reset() -> void:
	_teardown_world()
	_build_world()
	_on_knob()
	_refresh_readout()


func _refresh_readout() -> void:
	var lines := PackedStringArray()
	for node in _nodes:
		var c := node.get_combat()
		lines.append("%s · t %d · charge %d" % [node.name, c.terrain_t(), c.charge()])
	_readout.text = "\n".join(lines)


func _on_terrain_settled(_changed: Array[NodeCombat]) -> void:
	_refresh_readout()


func _exit_tree() -> void:
	_release_combat()
