@tool
class_name SandboxReadoutMenu
extends Button
## The sandbox toolbar's "Readouts" control: one row per readout id — every
## [constant ReadoutPolicy.ON_NODE_IDS] then [constant TooltipFan.READOUT_IDS] —
## with an off / auto / on choice, plus the "Game" (every id AUTO) and "All on"
## presets. Tab-agnostic: it edits whatever [ReadoutPolicy] it is [method bind]ed
## to, and every gate and fan on that board reacts through the policy's
## `changed`. Live-only, never persisted. See
## docs/domain/sandbox-framework-components.md.

const _MODE_LABELS := {
	ReadoutPolicy.Mode.OFF: "Off",
	ReadoutPolicy.Mode.AUTO: "Auto",
	ReadoutPolicy.Mode.ON: "On",
}

@onready var _popup: PopupPanel = %Popup
@onready var _rows: GridContainer = %Rows
@onready var _game: Button = %Game
@onready var _all_on: Button = %AllOn

var _policy: ReadoutPolicy = null
var _options: Dictionary[StringName, OptionButton] = {}


## Every readout id the menu lists, in row order.
static func readout_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.append_array(ReadoutPolicy.ON_NODE_IDS)
	out.append_array(TooltipFan.READOUT_IDS)
	return out


func _ready() -> void:
	pressed.connect(_open)
	_game.pressed.connect(apply_preset.bind(ReadoutPolicy.Mode.AUTO))
	_all_on.pressed.connect(apply_preset.bind(ReadoutPolicy.Mode.ON))
	_build_rows()
	_sync()


## Edits [param policy] from now on; null leaves the rows inert.
func bind(policy: ReadoutPolicy) -> void:
	if policy == _policy:
		return
	if _policy != null and _policy.changed.is_connected(_sync):
		_policy.changed.disconnect(_sync)
	_policy = policy
	if _policy != null:
		_policy.changed.connect(_sync)
	_sync()


func row_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_options.keys())
	return out


## The row's three-way choice; its item ids are [enum ReadoutPolicy.Mode] values.
func option_for(id: StringName) -> OptionButton:
	return _options.get(id)


## Sets every listed id to [param mode]: AUTO is "Game", ON is "All on".
func apply_preset(mode: ReadoutPolicy.Mode) -> void:
	if _policy == null:
		return
	for id in _options:
		_policy.set_mode(id, mode)


func _build_rows() -> void:
	for child in _rows.get_children():
		child.queue_free()
	_options.clear()
	for id in readout_ids():
		var label := Label.new()
		label.text = String(id)
		_rows.add_child(label)
		var option := OptionButton.new()
		for mode: ReadoutPolicy.Mode in _MODE_LABELS:
			option.add_item(_MODE_LABELS[mode], mode)
		option.item_selected.connect(_on_row_selected.bind(id))
		_rows.add_child(option)
		_options[id] = option


func _on_row_selected(index: int, id: StringName) -> void:
	if _policy == null:
		return
	_policy.set_mode(id, _options[id].get_item_id(index) as ReadoutPolicy.Mode)


## Rows show the policy's current modes (`select` does not re-emit).
func _sync() -> void:
	for id in _options:
		var mode := _policy.mode_of(id) if _policy != null else ReadoutPolicy.Mode.AUTO
		var option := _options[id]
		option.select(option.get_item_index(mode))


func _open() -> void:
	_popup.popup(Rect2i(Vector2i(get_screen_position() + Vector2(0.0, size.y)), Vector2i.ZERO))
